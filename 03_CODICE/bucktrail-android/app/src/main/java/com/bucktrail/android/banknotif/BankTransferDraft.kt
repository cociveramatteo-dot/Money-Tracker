package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.TextNormalizer
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID

internal object BankTransferDraft {
    private val reference = Regex(
        """\b(trn|cro|end[- ]to[- ]end (?:id|reference))(?:[ \t]*[:#][ \t]*|[ \t]+)([a-z0-9][a-z0-9-]{9,39})(?![a-z0-9-])"""
    )
    private val explicit = Regex(
        """(?m)(?:^|[.;])[ \t]*(?:giroconto|(?:trasferimento[ \t]+)?tra[ \t]+(?:i[ \t]+tuoi[ \t]+conti|conti[ \t]+propri)|(?:transfer[ \t]+)?between[ \t]+your[ \t]+(?:own[ \t]+)?accounts|entre tus cuentas|entre vos comptes|zwischen ihren eigenen konten)\b"""
    )
    private val narration = Regex(
        """\b(?:causale|payment description|payment purpose|memo|verwendungszweck|motif|objet du virement|concepto)\b[ \t]*(?:[:=][ \t]*)?(?:\r?\n[ \t]*)?[^\r\n;|]*"""
    )

    fun operationText(text: String): String = narration.replace(TextNormalizer.foldForMatch(text), "")

    fun signals(text: String): Pair<Boolean, String?> {
        val folded = operationText(text)
        val references = reference.findAll(folded).mapNotNull { match ->
            val (label, value) = match.destructured
            if (value.none(Char::isDigit) || value.toSet().size < 5) null
            else (if (label.startsWith("end")) "e2e" else label) + "|" + value
        }.toSet()
        return explicit.containsMatchIn(folded) to references.singleOrNull()?.let { value ->
            digest(value).joinToString("") { "%02x".format(it) }
        }
    }

    fun relatedNotices(draft: BankDraftItem, drafts: List<BankDraftItem>): List<BankDraftItem> {
        val reference = draft.transferReferenceHash ?: return emptyList()
        return drafts.filter { other ->
            other.id != draft.id && other.status != BankDraftStatus.DISMISSED && !other.awaitsSettlement &&
                other.possibleDuplicateOfId == null &&
                other.transferReferenceHash == reference &&
                areNear(other.eventAtEpochSeconds, draft.eventAtEpochSeconds)
        }
    }

    fun counterpart(draft: BankDraftItem, drafts: List<BankDraftItem>): BankDraftItem? {
        if (draft.direction !in setOf("in", "out")) return null
        val account = draft.suggestedAccountId ?: return null
        val amount = draft.amountCents ?: return null
        val opposite = if (draft.direction == "in") "out" else "in"
        val other = relatedNotices(draft, drafts).singleOrNull { it.direction == opposite } ?: return null
        return other.takeIf { amount > 0 && it.amountCents == amount && it.currency.equals(draft.currency, ignoreCase = true) &&
            it.suggestedAccountId != null && !it.suggestedAccountId.equals(account, ignoreCase = true) }
    }

    fun recordedTransfer(
        draft: BankDraftItem,
        drafts: List<BankDraftItem>,
        transactions: List<TransactionEntity>,
    ): Pair<TransactionEntity, TransactionEntity>? {
        val links = relatedNotices(draft, drafts).filter { it.status == BankDraftStatus.CONFIRMED }
            .map { it.linkedTransactionId?.lowercase(Locale.ROOT) }.toSet()
        val linked = links.singleOrNull() ?: return null
        val debit = transactions.firstOrNull {
            it.id.equals(linked, ignoreCase = true) && it.isTransfer && it.isDone && it.type == Amounts.TYPE_EXPENSE
        } ?: return null
        if (debit.transferGroupId.isBlank() || debit.accountId == null) return null
        val rows = transactions.filter { it.transferGroupId.equals(debit.transferGroupId, ignoreCase = true) }
        if (rows.size != 2) return null
        val credit = rows.firstOrNull {
            it.id != debit.id && it.isTransfer && it.isDone && it.type == Amounts.TYPE_INCOME &&
                it.amountCents == debit.amountCents && it.accountId != null &&
                !it.accountId.equals(debit.accountId, ignoreCase = true)
        } ?: return null
        return debit to credit
    }

    fun hasCompatibleRecordedAmount(draft: BankDraftItem, recordedCents: Long, currency: String): Boolean =
        recordedCents > 0 && draft.currency.equals(currency, ignoreCase = true) && draft.amountCents == recordedCents

    fun areNear(first: Long, second: Long): Boolean =
        runCatching { Math.subtractExact(first, second) in -604800L..604800L }.getOrDefault(false)

    fun groupId(draft: BankDraftItem, debit: String, credit: String): String {
        if (draft.transferReferenceHash != null) {
            return stableId("bank-transfer|${draft.transferReferenceHash}|${debit.lowercase(Locale.ROOT)}|${credit.lowercase(Locale.ROOT)}")
        }
        return draft.id
    }

    fun legId(groupId: String, credit: Boolean): String =
        stableId("bank-transfer-leg|${groupId.lowercase(Locale.ROOT)}|${if (credit) "credit" else "debit"}")

    private fun digest(value: String): ByteArray = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))

    private fun stableId(value: String): String {
        val bytes = digest(value)
        bytes[6] = ((bytes[6].toInt() and 15) or 128).toByte()
        bytes[8] = ((bytes[8].toInt() and 63) or 128).toByte()
        val uuid = ByteBuffer.wrap(bytes)
        return UUID(uuid.long, uuid.long).toString()
    }
}
