package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.TextNormalizer
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Categories
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.memory.MemoryNode
import com.bucktrail.android.memory.MemoryTransferPairRecord
import java.math.BigDecimal
import java.math.RoundingMode
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import kotlin.math.abs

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

    private val instantPattern = Regex(
        """\b(?:istantane[oa]|instant|immediat[oa]|sofort|inmediat[oa]|ricarica|top[- ]?up|topup)\b"""
    )
    private val feeOrFxPattern = Regex(
        """\b(?:commission[ei]?|fee|fees|gebuehr|gebuhr|comision|frais|tasso di cambio|exchange rate|cambio)\b"""
    )
    private val declaredFeeAmountPattern = Regex(
        """\b(?:commission[ei]?|fee|gebuehr|gebuhr|comision|frais)[ \t]*[:=-]?[ \t]*(?:[€$£]|eur|usd|gbp|chf)?[ \t]*(\d{1,6}(?:[.,]\d{1,2})?)\b"""
    )
    private val selfPhrasePattern = Regex(
        """\b(?:a te stess[oa]|to yourself|own account|mio conto|tuo conto|proprio conto|stesso intestatario)\b"""
    )

    data class ExtendedSignals(
        val explicit: Boolean,
        val referenceHash: String?,
        val isInstant: Boolean,
        val hasFeeOrFxMarker: Boolean,
        val declaredFeeCents: Long?,
        val selfTransferPhrase: Boolean,
    )

    fun extendedSignals(text: String): ExtendedSignals {
        val (exp, refHash) = signals(text)
        val folded = operationText(text)
        val isInstant = instantPattern.containsMatchIn(folded)
        val hasFeeOrFx = feeOrFxPattern.containsMatchIn(folded)
        val selfPhrase = selfPhrasePattern.containsMatchIn(folded)
        val declaredFee = declaredFeeAmountPattern.find(folded)?.groupValues?.getOrNull(1)
            ?.replace(",", ".")
            ?.let { raw ->
                runCatching { BigDecimal(raw) }.getOrNull()
                    ?.takeIf { it > BigDecimal.ZERO }
                    ?.multiply(BigDecimal(100))
                    ?.setScale(0, RoundingMode.HALF_UP)
                    ?.longValueExact()
            }
        return ExtendedSignals(
            explicit = exp,
            referenceHash = refHash,
            isInstant = isInstant,
            hasFeeOrFxMarker = hasFeeOrFx,
            declaredFeeCents = declaredFee,
            selfTransferPhrase = selfPhrase,
        )
    }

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

    fun stableId(value: String): String {
        val bytes = digest(value)
        bytes[6] = ((bytes[6].toInt() and 15) or 128).toByte()
        bytes[8] = ((bytes[8].toInt() and 63) or 128).toByte()
        val uuid = ByteBuffer.wrap(bytes)
        return UUID(uuid.long, uuid.long).toString()
    }
}

// MARK: - Strato 4 · Abbinamento Trasferimenti (§28, §31, S-83g2)

enum class BankTransferPairTier(val wire: String) {
    FUSED("fused"),
    SUGGESTED("suggested");

    companion object {
        fun fromWire(raw: String?) = entries.firstOrNull { it.wire == raw } ?: SUGGESTED
    }
}

enum class BankTransferPairState(val wire: String) {
    PROPOSED("proposed"),
    FUSED("fused"),
    REJECTED("rejected"),
    CONFIRMED("confirmed");

    companion object {
        fun fromWire(raw: String?) = entries.firstOrNull { it.wire == raw } ?: PROPOSED
    }
}

enum class BankTransferPairReason(val wire: String) {
    SAME_REFERENCE("sameReference"),
    SELF_COUNTERPARTY("selfCounterparty"),
    INSTITUTION_MATCH("institutionMatch"),
    COUNTERPARTY_IDENTIFIER("counterpartyIdentifier"),
    LEARNED_PAIR("learnedPair"),
    AMOUNT_AND_TIME("amountAndTime"),
    APPROX_WITH_FEE("approxWithFee"),
    USER_PROMOTED("userPromoted");

    companion object {
        fun fromWire(raw: String?) = entries.firstOrNull { it.wire == raw } ?: AMOUNT_AND_TIME
    }
}

data class BankTransferPair(
    val id: String,
    val debitDraftId: String,
    val creditDraftId: String,
    val tier: BankTransferPairTier,
    val reason: BankTransferPairReason,
    val state: BankTransferPairState,
    val createdAtEpochSeconds: Long,
    val feeCents: Long? = null,
    val reasonDetail: String? = null,
    val rejectedCounterpartyKey: String? = null,
    val rejectedAtEpochSeconds: Long? = null,
)

data class BankTransferAmbiguousChoice(
    val anchorDraftId: String,
    val candidateDraftIds: List<String>,
)

sealed interface BankSingleTransferHint {
    data class LearnedPair(val debitAccountId: String, val creditAccountId: String, val counterpartyLabel: String) : BankSingleTransferHint
    data class CardSettlement(val creditCardAccountId: String) : BankSingleTransferHint
}

data class BankTransferSideAccount(
    val accountId: String?,
    val isVerified: Boolean,
    val scopeAccountIds: Set<String>,
)

data class BankTransferPairingResult(
    val pairs: List<BankTransferPair>,
    val ambiguousChoices: List<BankTransferAmbiguousChoice>,
) {
    val activePairs: List<BankTransferPair>
        get() = pairs.filter { it.state == BankTransferPairState.FUSED || it.state == BankTransferPairState.PROPOSED }
    val fusedPairs: List<BankTransferPair>
        get() = pairs.filter { it.state == BankTransferPairState.FUSED }
    val suggestedPairs: List<BankTransferPair>
        get() = pairs.filter { it.state == BankTransferPairState.PROPOSED }
    val hiddenBehindFusedDraftIds: Set<String>
        get() = fusedPairs.flatMap { listOf(it.debitDraftId, it.creditDraftId) }.toSet()
    val pairedDraftIds: Set<String>
        get() = activePairs.flatMap { listOf(it.debitDraftId, it.creditDraftId) }.toSet()
    val excludedFromConfirmAllDraftIds: Set<String>
        get() = buildSet {
            addAll(pairedDraftIds)
            ambiguousChoices.forEach {
                add(it.anchorDraftId)
                addAll(it.candidateDraftIds)
            }
        }
}

data class BankExistingSingleSideTransferMatch(
    val transaction: TransactionEntity,
    val blockReason: BlockReason?,
) {
    enum class BlockReason { SPLIT, RECURRING, ATTACHMENTS, MODIFIED_REMOTELY }
    val canConvert: Boolean get() = blockReason == null
}

data class BankTransferConversionUndoToken(
    val draftId: String,
    val memoryEventId: String,
    val debitLegId: String,
    val creditLegId: String,
    val originalTransaction: TransactionEntity,
)

internal object BankTransferPairing {
    const val INSTANT_WINDOW_SECONDS: Long = 1_800L
    const val ORDINARY_PAST_GRACE_SECONDS: Long = 1_800L
    const val ORDINARY_FUTURE_WINDOW_SECONDS: Long = 345_600L
    const val REJECTED_COUNTERPARTY_COOLDOWN_SECONDS: Long = 90L * 86_400L

    private val institutionStopWords = setOf(
        "com", "app", "bank", "banca", "conto", "card", "carta", "mobile", "italia", "italy",
        "android", "ios", "pay", "wallet", "topup", "top", "srl", "spa", "ltd", "gmbh",
        "group", "europe", "eu", "net", "org", "co", "uk", "de", "it", "fr", "es"
    )

    fun pairId(first: String, second: String): String {
        val a = first.lowercase(Locale.ROOT)
        val b = second.lowercase(Locale.ROOT)
        val lo = minOf(a, b)
        val hi = maxOf(a, b)
        return BankTransferDraft.stableId("bank-pair|$lo|$hi").lowercase(Locale.ROOT)
    }

    fun pairGroupId(
        pair: BankTransferPair,
        debitDraft: BankDraftItem,
        creditDraft: BankDraftItem,
        debitAccountId: String,
        creditAccountId: String,
    ): String {
        val debitRef = debitDraft.transferReferenceHash
        val creditRef = creditDraft.transferReferenceHash
        val ref = debitRef ?: creditRef
        if (ref != null && (debitRef == null || creditRef == null || debitRef == creditRef)) {
            return BankTransferDraft.stableId(
                "bank-transfer|$ref|${debitAccountId.lowercase(Locale.ROOT)}|${creditAccountId.lowercase(Locale.ROOT)}"
            )
        }
        return BankTransferDraft.stableId(
            "bank-transfer-pair|${pair.id.lowercase(Locale.ROOT)}|${debitAccountId.lowercase(Locale.ROOT)}|${creditAccountId.lowercase(Locale.ROOT)}"
        )
    }

    fun feeTransactionId(groupId: String): String =
        BankTransferDraft.stableId("bank-transfer-fee|${groupId.lowercase(Locale.ROOT)}")

    fun isWithinTransferWindow(debitEpoch: Long, creditEpoch: Long, isInstant: Boolean): Boolean {
        val delta = runCatching { Math.subtractExact(creditEpoch, debitEpoch) }.getOrNull() ?: return false
        return if (isInstant) {
            delta in -INSTANT_WINDOW_SECONDS..INSTANT_WINDOW_SECONDS
        } else {
            delta in -ORDINARY_PAST_GRACE_SECONDS..ORDINARY_FUTURE_WINDOW_SECONDS
        }
    }

    fun normalizedCounterparty(draft: BankDraftItem): String {
        val raw = draft.cleanedMerchant?.trim()?.takeIf { it.isNotEmpty() }
            ?: draft.rawMerchant?.trim().orEmpty()
        if (raw.isEmpty()) return ""
        return MemoryNode.normalizedKey(raw)
    }

    fun primaryCounterpartyKey(debit: BankDraftItem, credit: BankDraftItem): String? {
        val d = normalizedCounterparty(debit)
        if (d.isNotEmpty()) return d
        return normalizedCounterparty(credit).takeIf { it.isNotEmpty() }
    }

    fun isInstantDraft(draft: BankDraftItem): Boolean =
        draft.isInstantTransfer || draft.kind == "topUp"

    private sealed interface AmountMatch {
        data object Exact : AmountMatch
        data class Approx(val feeCents: Long) : AmountMatch
    }

    private data class CandidateEdge(
        val debit: BankDraftItem,
        val credit: BankDraftItem,
        val pairId: String,
        val amountMatch: AmountMatch,
    )

    fun evaluate(
        activeDrafts: List<BankDraftItem>,
        existingPairs: List<BankTransferPair>,
        resolvedAccounts: Map<String, BankTransferSideAccount>,
        verifiedLinks: List<BankAssociationEdge>,
        selfNames: Set<String>,
        personAliases: Set<String>,
        normalHistoryCounterparties: Set<String>,
        learnedTransferPairs: List<MemoryTransferPairRecord>,
        walletPairedDraftIds: Set<String>,
        nowEpochSeconds: Long,
    ): BankTransferPairingResult {
        val activeById = activeDrafts.associateBy { it.id }
        val existingById = existingPairs.associateBy { it.id }

        val preservedPairs = existingPairs.filter { pair ->
            when (pair.state) {
                BankTransferPairState.CONFIRMED -> true
                BankTransferPairState.REJECTED -> {
                    val eitherActive = activeById.containsKey(pair.debitDraftId) || activeById.containsKey(pair.creditDraftId)
                    val refTime = pair.rejectedAtEpochSeconds ?: pair.createdAtEpochSeconds
                    val withinCooldown = !pair.rejectedCounterpartyKey.isNullOrEmpty() &&
                        (nowEpochSeconds - refTime) <= REJECTED_COUNTERPARTY_COOLDOWN_SECONDS
                    eitherActive || withinCooldown
                }
                BankTransferPairState.PROPOSED, BankTransferPairState.FUSED -> false
            }
        }.toMutableList()

        val confirmedDraftIds = preservedPairs
            .filter { it.state == BankTransferPairState.CONFIRMED }
            .flatMap { listOf(it.debitDraftId, it.creditDraftId) }
            .toSet()
        val rejectedPairIds = preservedPairs
            .filter { it.state == BankTransferPairState.REJECTED }
            .map { it.id }
            .toSet()
        val rejectedCounterparties = preservedPairs.mapNotNull { pair ->
            if (pair.state != BankTransferPairState.REJECTED) return@mapNotNull null
            val key = pair.rejectedCounterpartyKey?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val refTime = pair.rejectedAtEpochSeconds ?: pair.createdAtEpochSeconds
            key.takeIf { (nowEpochSeconds - refTime) <= REJECTED_COUNTERPARTY_COOLDOWN_SECONDS }
        }.toSet()

        val normalizedSelfNames = selfNames.map(MemoryNode::normalizedKey).filter { it.isNotEmpty() }.toSet()
        val normalizedPersonAliases = personAliases.map(MemoryNode::normalizedKey).filter { it.isNotEmpty() }.toSet()
        val normalizedHistory = normalHistoryCounterparties.map(MemoryNode::normalizedKey).filter { it.isNotEmpty() }.toSet()

        fun isBaseEligible(d: BankDraftItem): Boolean {
            if (d.status != BankDraftStatus.PENDING && d.status != BankDraftStatus.INCOMPLETE) return false
            if (BankAccountIdentity.isWalletSource(d.sourceId, NotificationChannel.fromWire(d.channel))) return false
            if (d.awaitsSettlement || d.preauthSuspect) return false
            if (d.possibleDuplicateOfId != null || d.duplicateOfId != null) return false
            if (d.id in walletPairedDraftIds) return false
            if (d.suggestsOwnTransfer) return false
            if (d.id in confirmedDraftIds) return false
            return true
        }

        fun isDebitEligible(d: BankDraftItem): Boolean {
            if (!isBaseEligible(d) || d.direction != "out") return false
            return when (d.kind) {
                "transferOut", "cardPayment" -> true
                "unknown" -> normalizedCounterparty(d).isNotEmpty()
                else -> false
            }
        }

        fun isCreditEligible(d: BankDraftItem): Boolean {
            if (!isBaseEligible(d) || d.direction != "in") return false
            return when (d.kind) {
                "transferIn", "incomeOther", "topUp" -> true
                "unknown" -> normalizedCounterparty(d).isNotEmpty()
                else -> false
            }
        }

        // B1: preserva le coppie promosse manualmente dall'utente (T02 / T05 «Quale di questi?»)
        // finché entrambe le bozze sono ancora attive e idonee; le esclude dagli archi prima di contare l'unicità.
        val userPromotedDraftIds = mutableSetOf<String>()
        for (pair in existingPairs) {
            if (pair.state != BankTransferPairState.FUSED || pair.reason != BankTransferPairReason.USER_PROMOTED) continue
            val debit = activeById[pair.debitDraftId] ?: continue
            val credit = activeById[pair.creditDraftId] ?: continue
            if (debit.id == credit.id) continue
            if (!isDebitEligible(debit) || !isCreditEligible(credit)) continue
            if (pair.id in rejectedPairIds || pair.id in debit.rejectedPairIds || pair.id in credit.rejectedPairIds) continue
            if (debit.id in userPromotedDraftIds || credit.id in userPromotedDraftIds) continue
            val acc1 = resolvedAccounts[debit.id]?.accountId?.lowercase(Locale.ROOT)
            val acc2 = resolvedAccounts[credit.id]?.accountId?.lowercase(Locale.ROOT)
            if (acc1 != null && acc2 != null && acc1 == acc2) continue
            userPromotedDraftIds += debit.id
            userPromotedDraftIds += credit.id
            preservedPairs += pair
        }

        val debitCandidates = activeDrafts.filter { d ->
            isDebitEligible(d) && d.id !in userPromotedDraftIds
        }

        val creditCandidates = activeDrafts.filter { d ->
            isCreditEligible(d) && d.id !in userPromotedDraftIds
        }

        val edges = mutableListOf<CandidateEdge>()
        for (d1 in debitCandidates) {
            val src1 = BankAccountIdentity.sourceKey(d1.sourceId)
            val side1 = resolvedAccounts[d1.id]
            val acc1 = side1?.accountId?.lowercase(Locale.ROOT)
            val scope1 = (side1?.scopeAccountIds ?: emptySet()).map { it.lowercase(Locale.ROOT) }.toSet()
            val cp1 = normalizedCounterparty(d1)

            for (d2 in creditCandidates) {
                if (d1.id == d2.id) continue
                val pid = pairId(d1.id, d2.id)
                if (pid in rejectedPairIds) continue
                if (pid in d1.rejectedPairIds || pid in d2.rejectedPairIds) continue

                val src2 = BankAccountIdentity.sourceKey(d2.sourceId)
                val side2 = resolvedAccounts[d2.id]
                val acc2 = side2?.accountId?.lowercase(Locale.ROOT)
                val scope2 = (side2?.scopeAccountIds ?: emptySet()).map { it.lowercase(Locale.ROOT) }.toSet()

                if (acc1 != null && acc2 != null) {
                    if (acc1 == acc2) continue
                } else {
                    if (src1 == src2) continue
                    if (acc1 == null && scope1.isEmpty()) continue
                    if (acc2 == null && scope2.isEmpty()) continue
                    if (acc1 != null && acc2 == null && scope2 == setOf(acc1)) continue
                    if (acc2 != null && acc1 == null && scope1 == setOf(acc2)) continue
                    if (acc1 == null && acc2 == null && (scope1 + scope2).size < 2) continue
                }

                if (!d1.currency.equals(d2.currency, ignoreCase = true)) continue
                val sameRef = !d1.transferReferenceHash.isNullOrEmpty() && d1.transferReferenceHash == d2.transferReferenceHash
                val c1 = d1.amountCents
                val c2 = d2.amountCents
                val amountMatch: AmountMatch = when {
                    c1 != null && c1 > 0L && c2 != null && c2 > 0L -> when {
                        c1 == c2 -> AmountMatch.Exact
                        d1.hasFeeOrFxMarker || d2.hasFeeOrFxMarker || d1.declaredFeeCents != null || d2.declaredFeeCents != null -> {
                            val diff = abs(c1 - c2)
                            val base = maxOf(c1, c2)
                            val tolerance = maxOf(200L, (base * 2L) / 100L)
                            if (diff <= tolerance && c1 >= c2) AmountMatch.Approx(c1 - c2) else continue
                        }
                        else -> continue
                    }
                    sameRef -> AmountMatch.Exact
                    else -> continue
                }

                val isInstant = isInstantDraft(d1) || isInstantDraft(d2)
                if (!isWithinTransferWindow(d1.eventAtEpochSeconds, d2.eventAtEpochSeconds, isInstant)) continue

                val cp2 = normalizedCounterparty(d2)
                if (hasContraryClue(
                        d1 = d1, d2 = d2, cp1 = cp1, cp2 = cp2,
                        acc1 = acc1, acc2 = acc2,
                        selfNames = normalizedSelfNames,
                        personAliases = normalizedPersonAliases,
                        normalHistory = normalizedHistory,
                        rejectedCounterparties = rejectedCounterparties,
                        learnedTransferPairs = learnedTransferPairs,
                    )
                ) continue

                edges += CandidateEdge(d1, d2, pid, amountMatch)
            }
        }

        val byDebit = edges.groupBy { it.debit.id }
        val byCredit = edges.groupBy { it.credit.id }

        val activePairs = mutableListOf<BankTransferPair>()
        val ambiguousChoices = mutableListOf<BankTransferAmbiguousChoice>()
        val ambiguousAnchorSeen = mutableSetOf<String>()

        for (edge in edges) {
            if ((byDebit[edge.debit.id]?.size ?: 0) != 1 || (byCredit[edge.credit.id]?.size ?: 0) != 1) continue
            val acc1 = resolvedAccounts[edge.debit.id]?.accountId?.lowercase(Locale.ROOT)
            val acc2 = resolvedAccounts[edge.credit.id]?.accountId?.lowercase(Locale.ROOT)
            val existing = existingById[edge.pairId]

            val clue = positiveClue(
                d1 = edge.debit, d2 = edge.credit,
                acc1 = acc1, acc2 = acc2,
                verifiedLinks = verifiedLinks,
                selfNames = normalizedSelfNames,
                learnedTransferPairs = learnedTransferPairs,
            )

            val feeCents = when (val m = edge.amountMatch) {
                is AmountMatch.Exact -> null
                is AmountMatch.Approx -> m.feeCents
            }

            val tier: BankTransferPairTier
            val state: BankTransferPairState
            val reason: BankTransferPairReason
            val detail: String?

            if (edge.amountMatch is AmountMatch.Exact && clue != null) {
                tier = BankTransferPairTier.FUSED
                state = BankTransferPairState.FUSED
                reason = clue.first
                detail = clue.second
            } else if (edge.amountMatch is AmountMatch.Approx) {
                tier = BankTransferPairTier.SUGGESTED
                state = BankTransferPairState.PROPOSED
                reason = BankTransferPairReason.APPROX_WITH_FEE
                detail = null
            } else {
                tier = BankTransferPairTier.SUGGESTED
                state = BankTransferPairState.PROPOSED
                reason = BankTransferPairReason.AMOUNT_AND_TIME
                detail = null
            }

            activePairs += BankTransferPair(
                id = edge.pairId,
                debitDraftId = edge.debit.id,
                creditDraftId = edge.credit.id,
                tier = tier,
                reason = reason,
                state = state,
                createdAtEpochSeconds = existing?.createdAtEpochSeconds ?: nowEpochSeconds,
                feeCents = feeCents,
                reasonDetail = detail,
            )
        }

        for ((creditId, list) in byCredit) {
            if (list.size > 1 && ambiguousAnchorSeen.add(creditId)) {
                val sorted = list.sortedWith(compareBy<CandidateEdge> { it.debit.eventAtEpochSeconds }.thenBy { it.debit.id })
                ambiguousChoices += BankTransferAmbiguousChoice(creditId, sorted.map { it.debit.id })
            }
        }
        for ((debitId, list) in byDebit) {
            if (list.size > 1 && ambiguousAnchorSeen.add(debitId)) {
                val sorted = list.sortedWith(compareBy<CandidateEdge> { it.credit.eventAtEpochSeconds }.thenBy { it.credit.id })
                ambiguousChoices += BankTransferAmbiguousChoice(debitId, sorted.map { it.credit.id })
            }
        }

        activePairs.sortWith(
            compareByDescending<BankTransferPair> { activeById[it.debitDraftId]?.eventAtEpochSeconds ?: 0L }
                .thenBy { it.id }
        )
        ambiguousChoices.sortBy { it.anchorDraftId }
        preservedPairs.addAll(activePairs)
        return BankTransferPairingResult(preservedPairs, ambiguousChoices)
    }

    fun singleDraftHint(
        draft: BankDraftItem,
        resolvedAccountId: String?,
        activeAccounts: List<AccountEntity>,
        learnedTransferPairs: List<MemoryTransferPairRecord>,
    ): BankSingleTransferHint? {
        if (draft.status != BankDraftStatus.PENDING && draft.status != BankDraftStatus.INCOMPLETE) return null
        if (BankAccountIdentity.isWalletSource(draft.sourceId, NotificationChannel.fromWire(draft.channel))) return null
        if (draft.suggestsOwnTransfer || draft.possibleDuplicateOfId != null) return null

        val digitalActive = activeAccounts.filter { !it.isArchived && it.type != AccountType.Cash.raw }
        if (draft.accountEvidence?.settlement == true) {
            val cards = digitalActive.filter {
                it.type == AccountType.Card.raw && !it.id.equals(resolvedAccountId, ignoreCase = true)
            }
            if (cards.size == 1) {
                return BankSingleTransferHint.CardSettlement(cards.first().id)
            }
        }

        if (draft.direction == "out" && resolvedAccountId != null) {
            val cp = normalizedCounterparty(draft)
            if (cp.isEmpty()) return null
            val activeIds = digitalActive.map { it.id.lowercase(Locale.ROOT) }.toSet()
            val debitLower = resolvedAccountId.lowercase(Locale.ROOT)
            val learned = learnedTransferPairs.firstOrNull {
                it.debitAccountId.lowercase(Locale.ROOT) == debitLower &&
                    it.counterpartyKey.isNotEmpty() &&
                    it.counterpartyKey == cp &&
                    it.creditAccountId.lowercase(Locale.ROOT) in activeIds &&
                    !it.creditAccountId.equals(resolvedAccountId, ignoreCase = true)
            } ?: return null
            val target = digitalActive.firstOrNull { it.id.equals(learned.creditAccountId, ignoreCase = true) } ?: return null
            val label = draft.cleanedMerchant ?: draft.rawMerchant ?: cp
            return BankSingleTransferHint.LearnedPair(resolvedAccountId, target.id, label)
        }
        return null
    }

    fun singleSideTransferMatch(
        draft: BankDraftItem,
        resolvedAccountId: String?,
        appCurrency: String,
        transactions: List<TransactionEntity>,
        accounts: List<AccountEntity>,
        splitIndex: SplitIndex = SplitIndex.EMPTY,
        modifiedRemotelyIds: Set<String> = emptySet(),
        attachmentTransactionIds: Set<String> = emptySet(),
    ): BankExistingSingleSideTransferMatch? {
        if (draft.status != BankDraftStatus.PENDING && draft.status != BankDraftStatus.INCOMPLETE) return null
        if (draft.txMatchDismissed) return null
        if (BankAccountIdentity.isWalletSource(draft.sourceId, NotificationChannel.fromWire(draft.channel))) return null
        if (draft.suggestsOwnTransfer || draft.possibleDuplicateOfId != null || draft.awaitsSettlement) return null
        if (draft.direction != "in" && draft.direction != "out") return null
        if (!draft.currency.equals(appCurrency, ignoreCase = true)) return null
        val draftCents = draft.amountCents?.takeIf { it > 0L } ?: return null

        val accountsById = accounts.associateBy { it.id }
        val isInstant = isInstantDraft(draft)
        val expectedTxType = if (draft.direction == "in") Amounts.TYPE_EXPENSE else Amounts.TYPE_INCOME

        val candidates = transactions.filter { tx ->
            if (tx.isTransfer || !tx.isDone || tx.type != expectedTxType || tx.amountCents != draftCents) return@filter false
            val accId = tx.accountId ?: return@filter false
            val acc = accountsById[accId] ?: return@filter false
            if (acc.isArchived || acc.type == AccountType.Cash.raw) return@filter false
            if (resolvedAccountId != null && acc.id.equals(resolvedAccountId, ignoreCase = true)) return@filter false
            val txEpoch = tx.date / 1000L
            val debitEpoch = if (draft.direction == "in") txEpoch else draft.eventAtEpochSeconds
            val creditEpoch = if (draft.direction == "in") draft.eventAtEpochSeconds else txEpoch
            isWithinTransferWindow(debitEpoch, creditEpoch, isInstant)
        }
        if (candidates.size != 1) return null
        val match = candidates.first()
        val isReimb = runCatching { UUID.fromString(match.id) }.getOrNull()?.let { splitIndex.isReimbursement(it) } == true
        val blockReason = when {
            splitIndex.isSplitExpense(match.id) || isReimb ->
                BankExistingSingleSideTransferMatch.BlockReason.SPLIT
            match.templateId.isNotBlank() || match.recurringFrequency.isNotBlank() ->
                BankExistingSingleSideTransferMatch.BlockReason.RECURRING
            match.id in attachmentTransactionIds ->
                BankExistingSingleSideTransferMatch.BlockReason.ATTACHMENTS
            match.id in modifiedRemotelyIds ->
                BankExistingSingleSideTransferMatch.BlockReason.MODIFIED_REMOTELY
            else -> null
        }
        return BankExistingSingleSideTransferMatch(match, blockReason)
    }

    fun manualTransferMatch(
        draft: BankDraftItem,
        resolvedAccountId: String?,
        appCurrency: String,
        transactions: List<TransactionEntity>,
        accounts: List<AccountEntity>,
        snapshot: BankInboxSnapshot? = null,
    ): Pair<TransactionEntity, TransactionEntity>? {
        if (draft.status != BankDraftStatus.PENDING && draft.status != BankDraftStatus.INCOMPLETE) return null
        if (draft.txMatchDismissed) return null
        if (BankAccountIdentity.isWalletSource(draft.sourceId, NotificationChannel.fromWire(draft.channel))) return null
        if (draft.possibleDuplicateOfId != null || draft.awaitsSettlement) return null
        if (draft.direction != "in" && draft.direction != "out") return null
        if (!draft.currency.equals(appCurrency, ignoreCase = true)) return null
        val draftCents = draft.amountCents?.takeIf { it > 0L } ?: return null

        val accountsById = accounts.associateBy { it.id }
        val isInstant = isInstantDraft(draft)
        val grouped = transactions
            .filter { it.isTransfer && it.isDone && it.transferGroupId.isNotBlank() }
            .groupBy { it.transferGroupId.lowercase(Locale.ROOT) }

        val matches = mutableListOf<Pair<TransactionEntity, TransactionEntity>>()
        for ((_, rows) in grouped) {
            if (rows.size != 2) continue
            val debit = rows.firstOrNull { it.type == Amounts.TYPE_EXPENSE } ?: continue
            val credit = rows.firstOrNull { it.type == Amounts.TYPE_INCOME } ?: continue
            if (debit.amountCents != draftCents || credit.amountCents != draftCents) continue
            val fromId = debit.accountId ?: continue
            val toId = credit.accountId ?: continue
            if (fromId.equals(toId, ignoreCase = true)) continue
            val from = accountsById[fromId] ?: continue
            val to = accountsById[toId] ?: continue
            if (from.isArchived || to.isArchived) continue

            if (resolvedAccountId != null) {
                if (draft.direction == "out" && !fromId.equals(resolvedAccountId, ignoreCase = true)) continue
                if (draft.direction == "in" && !toId.equals(resolvedAccountId, ignoreCase = true)) continue
            }
            if (snapshot != null && !BankAccountIdentity.agreesWithRoute(
                    draft, snapshot, accounts, fromId, toId, requiresVerifiedEvidence = false
                )
            ) continue

            val transferEpoch = debit.date / 1000L
            val draftEpoch = draft.eventAtEpochSeconds
            val inWindow = isWithinTransferWindow(transferEpoch, draftEpoch, isInstant) ||
                isWithinTransferWindow(draftEpoch, transferEpoch, isInstant)
            if (!inWindow) continue
            matches += debit to credit
        }
        return matches.singleOrNull()
    }

    private fun hasContraryClue(
        d1: BankDraftItem,
        d2: BankDraftItem,
        cp1: String,
        cp2: String,
        acc1: String?,
        acc2: String?,
        selfNames: Set<String>,
        personAliases: Set<String>,
        normalHistory: Set<String>,
        rejectedCounterparties: Set<String>,
        learnedTransferPairs: List<MemoryTransferPairRecord>,
    ): Boolean {
        val cps = listOf(cp1, cp2).filter { it.isNotEmpty() }
        if (cps.isEmpty()) return false
        for (cp in cps) {
            if (cp !in selfNames && cp in personAliases) return true
        }
        for (cp in cps) {
            if (cp in rejectedCounterparties) return true
        }
        for (cp in cps) {
            if (cp !in selfNames && cp in normalHistory) {
                val isInst = matchesInstitution(cp, d2.sourceId, d2.sourceLabel) ||
                    matchesInstitution(cp, d1.sourceId, d1.sourceLabel)
                val isLearned = isLearnedPair(acc1, acc2, cp, learnedTransferPairs)
                if (!isInst && !isLearned) return true
            }
        }
        return false
    }

    private fun positiveClue(
        d1: BankDraftItem,
        d2: BankDraftItem,
        acc1: String?,
        acc2: String?,
        verifiedLinks: List<BankAssociationEdge>,
        selfNames: Set<String>,
        learnedTransferPairs: List<MemoryTransferPairRecord>,
    ): Pair<BankTransferPairReason, String?>? {
        if (!d1.transferReferenceHash.isNullOrEmpty() && d1.transferReferenceHash == d2.transferReferenceHash) {
            return BankTransferPairReason.SAME_REFERENCE to null
        }

        val cp1 = normalizedCounterparty(d1)
        val cp2 = normalizedCounterparty(d2)

        if (d1.selfTransferPhrase || d2.selfTransferPhrase ||
            (cp1.isNotEmpty() && cp1 in selfNames) ||
            (cp2.isNotEmpty() && cp2 in selfNames)
        ) {
            val label = when {
                cp1.isNotEmpty() && cp1 in selfNames -> d1.cleanedMerchant ?: cp1
                cp2.isNotEmpty() && cp2 in selfNames -> d2.cleanedMerchant ?: cp2
                else -> null
            }
            return BankTransferPairReason.SELF_COUNTERPARTY to label
        }

        if (cp1.isNotEmpty() && matchesInstitution(cp1, d2.sourceId, d2.sourceLabel)) {
            return BankTransferPairReason.INSTITUTION_MATCH to d2.sourceLabel
        }
        if (cp2.isNotEmpty() && matchesInstitution(cp2, d1.sourceId, d1.sourceLabel)) {
            return BankTransferPairReason.INSTITUTION_MATCH to d1.sourceLabel
        }

        val activeVerified = verifiedLinks.filter { it.state == "verified" && it.enabled }
        val cpIds1 = d1.accountEvidence?.counterparty.orEmpty()
        if (acc2 != null && cpIds1.isNotEmpty()) {
            if (cpIds1.any { cpId ->
                    activeVerified.any { it.accountId.equals(acc2, ignoreCase = true) && it.identifier == cpId }
                }
            ) return BankTransferPairReason.COUNTERPARTY_IDENTIFIER to null
        }
        val cpIds2 = d2.accountEvidence?.counterparty.orEmpty()
        if (acc1 != null && cpIds2.isNotEmpty()) {
            if (cpIds2.any { cpId ->
                    activeVerified.any { it.accountId.equals(acc1, ignoreCase = true) && it.identifier == cpId }
                }
            ) return BankTransferPairReason.COUNTERPARTY_IDENTIFIER to null
        }

        if (cp1.isNotEmpty() && isLearnedPair(acc1, acc2, cp1, learnedTransferPairs)) {
            return BankTransferPairReason.LEARNED_PAIR to (d1.cleanedMerchant ?: cp1)
        }
        if (cp2.isNotEmpty() && isLearnedPair(acc1, acc2, cp2, learnedTransferPairs)) {
            return BankTransferPairReason.LEARNED_PAIR to (d2.cleanedMerchant ?: cp2)
        }
        return null
    }

    private fun isLearnedPair(
        acc1: String?,
        acc2: String?,
        cp: String,
        learnedTransferPairs: List<MemoryTransferPairRecord>,
    ): Boolean {
        if (acc1 == null || acc2 == null || cp.isEmpty()) return false
        return learnedTransferPairs.any {
            it.debitAccountId.equals(acc1, ignoreCase = true) &&
                it.creditAccountId.equals(acc2, ignoreCase = true) &&
                it.counterpartyKey == cp
        }
    }

    fun matchesInstitution(counterparty: String, otherSourceId: String, otherSourceLabel: String): Boolean {
        val cpTokens = significantTokens(counterparty)
        if (cpTokens.isEmpty()) return false
        val labelTokens = significantTokens(otherSourceLabel)
        val sourceTokens = significantTokens(otherSourceId)
        if (labelTokens.isNotEmpty() && tokensMatch(labelTokens, cpTokens)) return true
        if (sourceTokens.isNotEmpty() && tokensMatch(sourceTokens, cpTokens)) return true
        return false
    }

    private fun significantTokens(raw: String): List<String> {
        val folded = TextNormalizer.foldForMatch(raw)
        val cleaned = buildString(folded.length) {
            for (ch in folded) {
                append(if (ch.isLetterOrDigit()) ch else ' ')
            }
        }
        return cleaned.split(' ').filter { it.length >= 3 && it !in institutionStopWords }
    }

    private fun tokensMatch(brandTokens: List<String>, cpTokens: List<String>): Boolean {
        if (brandTokens.isEmpty()) return false
        return brandTokens.all { brand ->
            cpTokens.any { cp ->
                cp == brand ||
                    (brand.length >= 5 && cp.length >= 5 && (cp.startsWith(brand) || brand.startsWith(cp))) ||
                    (brand.length >= 6 && cp.length >= 6 && editDistanceAtMostOne(brand, cp))
            }
        }
    }

    private fun editDistanceAtMostOne(a: String, b: String): Boolean {
        if (abs(a.length - b.length) > 1) return false
        var i = 0
        var j = 0
        var edits = 0
        while (i < a.length && j < b.length) {
            if (a[i] == b[j]) {
                i++
                j++
            } else {
                edits++
                if (edits > 1) return false
                when {
                    a.length > b.length -> i++
                    b.length > a.length -> j++
                    else -> {
                        i++
                        j++
                    }
                }
            }
        }
        if (i < a.length || j < b.length) edits++
        return edits <= 1
    }

    /** m5: restituisce la coppia corrente nello snapshot se confermabile (presente e non `REJECTED`). */
    fun pairForConfirmation(
        snapshot: BankInboxSnapshot,
        pair: BankTransferPair,
        hasExistingLegs: Boolean,
    ): BankTransferPair? {
        val current = snapshot.transferPairs.firstOrNull {
            it.id == pair.id &&
                it.debitDraftId == pair.debitDraftId &&
                it.creditDraftId == pair.creditDraftId
        } ?: return null
        if (current.state == BankTransferPairState.REJECTED) return null
        if (!hasExistingLegs &&
            current.state != BankTransferPairState.FUSED &&
            current.state != BankTransferPairState.PROPOSED
        ) return null
        return current
    }

    /** m3: risolve la categoria della spesa commissione restando coerente con le categorie esistenti. */
    fun resolveFeeCategory(
        categories: List<CategoryEntity>,
        preferredCategory: String = "Commissioni",
        localizedCategory: String = preferredCategory,
    ): Pair<String, String> {
        val candidates = listOf(preferredCategory, localizedCategory, "Commissioni")
        val matched = candidates.firstNotNullOfOrNull { cand ->
            categories.firstOrNull { it.name.equals(cand, ignoreCase = true) }
        }
        val catName = matched?.name ?: "Altro"
        val catIcon = matched?.icon
            ?: categories.firstOrNull { it.name == catName }?.icon
            ?: Categories.iconFor(catName)
        return catName to catIcon
    }

    /** m2: verifica che tipo e conto di E siano coerenti con direction/debit/credit prima della conversione T10. */
    fun isSingleSideConversionConsistent(
        draft: BankDraftItem,
        existingTransaction: TransactionEntity,
        debitAccountId: String,
        creditAccountId: String,
    ): Boolean {
        val expectedTxType = when (draft.direction) {
            "in" -> Amounts.TYPE_EXPENSE
            "out" -> Amounts.TYPE_INCOME
            else -> return false
        }
        val expectedAccountId = if (draft.direction == "in") debitAccountId else creditAccountId
        val actualAccountId = existingTransaction.accountId ?: return false
        return existingTransaction.type == expectedTxType &&
            actualAccountId.equals(expectedAccountId, ignoreCase = true)
    }

    /** B2: verifica che Annulla conversione sia idempotente (entrambi i lati presenti e originalId non già ripristinato). */
    fun canUndoTransferConversion(
        token: BankTransferConversionUndoToken,
        transactions: List<TransactionEntity>,
    ): Boolean {
        if (token.debitLegId.equals(token.creditLegId, ignoreCase = true)) return false
        val legs = transactions.filter {
            it.id.equals(token.debitLegId, ignoreCase = true) ||
                it.id.equals(token.creditLegId, ignoreCase = true)
        }
        val hasDebit = legs.any { it.id.equals(token.debitLegId, ignoreCase = true) }
        val hasCredit = legs.any { it.id.equals(token.creditLegId, ignoreCase = true) }
        if (legs.size != 2 || !hasDebit || !hasCredit) return false
        if (transactions.any { it.id.equals(token.originalTransaction.id, ignoreCase = true) }) return false
        return true
    }
}
