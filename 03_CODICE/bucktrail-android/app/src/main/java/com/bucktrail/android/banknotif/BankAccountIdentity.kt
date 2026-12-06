package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.engine.TextNormalizer
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import java.util.Locale
import java.util.UUID

enum class BankIdentifierKind(val wire: String) {
    CARD("card"), ACCOUNT("account"), SOURCE_ONLY("sourceOnly");

    companion object {
        fun fromWire(value: String?) = entries.firstOrNull { it.wire == value }
    }

    fun suffix(value: String?): String? {
        val candidate = value?.trim()?.uppercase(Locale.ROOT) ?: return null
        return candidate.takeIf {
            when (this) {
                CARD -> it.matches(Regex("[0-9]{4}"))
                ACCOUNT -> it.matches(Regex("[A-Z0-9]{4}"))
                SOURCE_ONLY -> false
            }
        }
    }
}

data class BankIdentifier(val kind: BankIdentifierKind, val suffix: String)

data class BankAccountEvidence(
    val local: BankIdentifier? = null,
    val debit: BankIdentifier? = null,
    val credit: BankIdentifier? = null,
    val ambiguous: Boolean = false,
    val cardPayment: Boolean = false,
    val settlement: Boolean = false,
)

data class BankAccountLink(
    val id: String = UUID.randomUUID().toString(),
    val sourceId: String,
    val kind: BankIdentifierKind,
    val suffix: String?,
    val accountId: String,
    val label: String? = null,
    val verified: Boolean = false,
    val enabled: Boolean = true,
    val updatedAtEpochSeconds: Long = 0,
    val suspended: Boolean = false,
    val lastSeenAtEpochSeconds: Long? = null,
) {
    fun validated(): BankAccountLink? {
        val source = BankAccountIdentity.sourceKey(sourceId)
        if (source.isBlank() || source.length > 200 || accountId.isBlank()) return null
        val normalized = kind.suffix(suffix)
        if (kind != BankIdentifierKind.SOURCE_ONLY && normalized == null) return null
        val safeAlias = label?.let(BankAccountIdentity::safeAlias)
        return copy(sourceId = source, suffix = normalized, label = safeAlias)
    }
}

enum class BankAccountMatchState { MATCHED, UNKNOWN, CONFLICT }

data class BankAccountMatch(
    val state: BankAccountMatchState = BankAccountMatchState.UNKNOWN,
    val link: BankAccountLink? = null,
)

data class BankTransferAccountMatch(
    val debit: BankAccountMatch = BankAccountMatch(),
    val credit: BankAccountMatch = BankAccountMatch(),
) {
    val hasConflict: Boolean
        get() = debit.state == BankAccountMatchState.CONFLICT || credit.state == BankAccountMatchState.CONFLICT

    fun permits(debitId: String, creditId: String, debitWasLocked: Boolean, creditWasLocked: Boolean): Boolean =
        !hasConflict && permitsSide(debit, debitId, debitWasLocked) && permitsSide(credit, creditId, creditWasLocked)

    private fun permitsSide(match: BankAccountMatch, accountId: String, wasLocked: Boolean): Boolean =
        match.link?.accountId?.let { it == accountId } ?: !wasLocked
}

object BankAccountIdentity {
    private const val MASKED = """(?:[*•…x]{2,}[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]{4})(?![a-z0-9])"""
    private const val OWN_ACCOUNT = """(?:tuo[ \t]+(?:conto(?:[ \t]+corrente)?|iban)|your[ \t]+(?:account|iban)|votre[ \t]+compte|tu[ \t]+cuenta|ihr(?:em|en)?[ \t]+konto)"""
    private val debit = Regex("""\b(?:dal|da|from|depuis|desde|von)[ \t]+$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val credit = Regex("""\b(?:al|sul|su|to|into|sur|a|auf)[ \t]+$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val ownAccount = Regex("""\b$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val card = Regex("""\b(?:carta|card)[ \t]*(?:(?:di debito|di credito|virtuale|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*$MASKED""")
    private val cardPayment = Regex("""\b(?:pagamento (?:con )?(?:la )?carta|pagamento pos|card (?:payment|purchase)|paiement (?:par )?carte|pago con tarjeta|kartenzahlung)\b""")
    private val paymentWord = Regex("""\b(?:pagamento|acquisto|payment|purchase|paiement|pago|zahlung)\b""")
    private val statement = Regex("""\b(?:saldo carta di credito|addebito (?:cumulativo|mensile)(?: della)? carta|addebito (?:estratto conto|saldo) (?:della )?carta|estratto conto carta|credit card statement|credit card (?:bill|balance) payment|releve de carte|liquidacion de tarjeta|kreditkartenabrechnung)\b""")
    private val wallet = Regex("""\b(?:paypal|wallet|apple pay|google pay|samsung pay|portafoglio digitale)\b""")
    private val accountToken = Regex("""\b(?:conto|iban|account|cuenta|compte|konto)[ \t]*[:#]?[ \t]*(?:[*•…x]{2,}|[0-9]{3,}|[a-z]{2}[0-9]{2})""")
    private val hiddenInstrument = Regex("""(?:[*•…x]{2,}[ \t]*[a-z0-9]{3,}|\[card\])""")
    private val labeledCardCandidate = Regex(
        """\b(?:carta|card)[ \t]*(?:(?:di debito|di credito|virtuale|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*(?:[*•…x]{2,}[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]+)"""
    )
    private val ownAccountCandidate = Regex(
        """\b$OWN_ACCOUNT[ \t]*[:#]?[ \t]*(?:[*•…x]{2,}[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]+)"""
    )
    private val malformedCard = Regex("""\b(?:carta|card)[ \t]*(?:(?:di debito|di credito|virtuale|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*(?:[*•…x]{2,}|[0-9]{3,})""")

    private val ibanInLabel = Regex("""(?i)\b[a-z]{2}[ \t]*[0-9]{2}(?:[ \t-]*[a-z0-9]){10,30}\b""")

    fun safeAlias(label: String): String? {
        val normalized = TextNormalizer.normalizeWorkingText("", "", label)
        return TextNormalizer.maskForTeach(normalized.replace(ibanInLabel, "[IBAN]"))
            .trim().take(60).takeIf(String::isNotEmpty)
    }

    fun sourceKey(source: String): String = source.trim().lowercase(Locale.ROOT)

    fun capture(
        envelope: NotificationEnvelope,
        kind: String,
        direction: String,
        ownTransfer: Boolean,
    ): BankAccountEvidence {
        if (envelope.title.length.toLong() + envelope.subtitle.length + envelope.body.length >= TextNormalizer.MAX_LENGTH) {
            return BankAccountEvidence(ambiguous = true)
        }
        val text = BankTransferDraft.operationText(
            TextNormalizer.normalizeWorkingText(envelope.title, envelope.subtitle, envelope.body)
        )
        val outbound = debit.suffixes(text)
        val inbound = credit.suffixes(text)
        val owned = ownAccount.suffixes(text)
        val cards = card.suffixes(text).filter { BankIdentifierKind.CARD.suffix(it) != null }.toSet()
        val settlement = statement.containsMatchIn(text)
        val explicitCardPayment = cardPayment.containsMatchIn(text) ||
            (cards.isNotEmpty() && paymentWord.containsMatchIn(text))
        val isWallet = wallet.containsMatchIn(text)
        val accountContext = kind in setOf("transferIn", "transferOut", "incomeOther", "directDebit") || ownTransfer
        val localAccount = when {
            ownTransfer && direction == "out" -> outbound.singleOrNull()
            ownTransfer && direction == "in" -> inbound.singleOrNull()
            kind == "transferOut" -> outbound.singleOrNull()
            kind == "transferIn" -> inbound.singleOrNull()
            accountContext && !ownTransfer -> owned.singleOrNull()
            else -> null
        }
        val accountKey = localAccount?.let { BankIdentifier(BankIdentifierKind.ACCOUNT, it) }
        val cardKey = cards.singleOrNull()?.let { BankIdentifier(BankIdentifierKind.CARD, it) }
            ?.takeIf { !accountContext && direction != "unknown" &&
                (explicitCardPayment || kind in setOf("withdrawal", "refund")) }
        val unknownNumber = (hiddenInstrument.containsMatchIn(text) || accountToken.containsMatchIn(text) ||
            malformedCard.containsMatchIn(text)) && accountKey == null && cardKey == null &&
            !(ownTransfer && (outbound.isNotEmpty() || inbound.isNotEmpty()))
        val ambiguous = outbound.size > 1 || inbound.size > 1 ||
            (owned.size > 1 && !ownTransfer) || cards.size > 1 || (cards.isNotEmpty() && accountContext) ||
            unknownNumber || isWallet || text.contains("[card]") ||
            labeledCardCandidate.suffixes(text).any { BankIdentifierKind.CARD.suffix(it) == null } ||
            ownAccountCandidate.suffixes(text).any { BankIdentifierKind.ACCOUNT.suffix(it) == null }
        if (settlement || ambiguous) return BankAccountEvidence(
            ambiguous = ambiguous, cardPayment = explicitCardPayment, settlement = settlement,
        )
        return BankAccountEvidence(
            local = accountKey ?: cardKey,
            debit = outbound.singleOrNull()?.takeIf { ownTransfer }?.let { BankIdentifier(BankIdentifierKind.ACCOUNT, it) },
            credit = inbound.singleOrNull()?.takeIf { ownTransfer }?.let { BankIdentifier(BankIdentifierKind.ACCOUNT, it) },
            cardPayment = explicitCardPayment,
        )
    }

    private fun Regex.suffixes(text: String): Set<String> =
        findAll(text).map { it.groupValues[1].uppercase(Locale.ROOT) }.toSet()

    fun eligible(accounts: List<AccountEntity>): List<AccountEntity> =
        accounts.filter { AccountType.from(it.type) != AccountType.Cash }

    fun catalogLinks(snapshot: BankInboxSnapshot, accounts: List<AccountEntity>): List<BankAccountLink> {
        val ids = eligible(accounts).map { it.id.lowercase(Locale.ROOT) }.toSet()
        val links = snapshot.accountLinks.filter { it.accountId.lowercase(Locale.ROOT) in ids }
        val legacy = snapshot.cardLinks.mapNotNull {
            val suffix = BankIdentifierKind.CARD.suffix(it.last4) ?: return@mapNotNull null
            val source = sourceKey(it.sourceId)
            if (source.isBlank() || it.accountId.lowercase(Locale.ROOT) !in ids) return@mapNotNull null
            val legacyId = "legacy:$source:$suffix:${it.accountId}"
            if (snapshot.accountLinks.any { row -> row.id == legacyId } ||
                links.any { row -> row.sourceId == source && row.kind == BankIdentifierKind.CARD &&
                    row.suffix == suffix && row.accountId.equals(it.accountId, ignoreCase = true) }) return@mapNotNull null
            BankAccountLink(legacyId, source, BankIdentifierKind.CARD, suffix, it.accountId)
        }
        return links + legacy
    }

    fun resolve(draft: BankDraftItem, links: List<BankAccountLink>, accounts: List<AccountEntity>): BankAccountMatch {
        val evidence = draft.accountEvidence ?: return BankAccountMatch()
        if (evidence.ambiguous) return BankAccountMatch(BankAccountMatchState.CONFLICT)
        if (evidence.settlement) return BankAccountMatch()
        val key = evidence.local
        if (key != null) return exact(draft.sourceId, key, links, accounts)
        if (!evidence.cardPayment || draft.kind != "cardPayment" || draft.direction != "out" ||
            draft.suggestsOwnTransfer || draft.transferReferenceHash != null) return BankAccountMatch()
        return exact(draft.sourceId, null, links, accounts)
    }

    private fun exact(
        source: String, key: BankIdentifier?, links: List<BankAccountLink>, accounts: List<AccountEntity>,
    ): BankAccountMatch {
        val validAccounts = eligible(accounts)
        val rows = links.filter { row ->
            row.enabled && row.verified && !row.suspended && row.sourceId == sourceKey(source) &&
                row.kind == (key?.kind ?: BankIdentifierKind.SOURCE_ONLY) && row.suffix == key?.suffix &&
                validAccounts.any { it.id.equals(row.accountId, ignoreCase = true) }
        }
        val distinctIds = rows.map { it.accountId.lowercase(Locale.ROOT) }.toSet()
        if (distinctIds.size > 1) return BankAccountMatch(BankAccountMatchState.CONFLICT)
        val link = rows.firstOrNull() ?: return BankAccountMatch()
        val account = validAccounts.first { it.id.equals(link.accountId, ignoreCase = true) }
        if (account.isArchived) return BankAccountMatch(BankAccountMatchState.CONFLICT)
        return BankAccountMatch(BankAccountMatchState.MATCHED, link.copy(accountId = account.id))
    }

    fun transfer(
        draft: BankDraftItem, snapshot: BankInboxSnapshot, accounts: List<AccountEntity>,
    ): BankTransferAccountMatch {
        val evidence = draft.accountEvidence ?: return BankTransferAccountMatch()
        if (evidence.ambiguous || evidence.settlement) return BankTransferAccountMatch()
        val activeLinks = snapshot.activeAccountLinks
        val directDebit = evidence.debit?.let { exact(draft.sourceId, it, activeLinks, accounts) }
        val directCredit = evidence.credit?.let { exact(draft.sourceId, it, activeLinks, accounts) }
        val local = resolve(draft, activeLinks, accounts)
            .takeIf { evidence.local != null }
        val reciprocal = reciprocal(draft, snapshot, accounts)
        val other = reciprocal?.let { resolve(it, activeLinks, accounts) }
        val debitMatch = when (draft.direction) {
            "out" -> combine(directDebit, local)
            "in" -> combine(directDebit, other)
            else -> directDebit ?: BankAccountMatch()
        }
        val creditMatch = when (draft.direction) {
            "in" -> combine(directCredit, local)
            "out" -> combine(directCredit, other)
            else -> directCredit ?: BankAccountMatch()
        }
        if (debitMatch.link != null && debitMatch.link.accountId == creditMatch.link?.accountId) {
            val conflict = BankAccountMatch(BankAccountMatchState.CONFLICT)
            return BankTransferAccountMatch(conflict, conflict)
        }
        return BankTransferAccountMatch(debitMatch, creditMatch)
    }

    private fun combine(first: BankAccountMatch?, second: BankAccountMatch?): BankAccountMatch {
        if (first?.state == BankAccountMatchState.CONFLICT || second?.state == BankAccountMatchState.CONFLICT ||
            (first?.link != null && second?.link != null && first.link.accountId != second.link.accountId)
        ) return BankAccountMatch(BankAccountMatchState.CONFLICT)

        return first?.takeUnless { it.state == BankAccountMatchState.UNKNOWN } ?: second ?: BankAccountMatch()
    }

    /** Existing transfers must agree with every verified identifier from the notice. */
    fun agreesWithRoute(
        draft: BankDraftItem, snapshot: BankInboxSnapshot, accounts: List<AccountEntity>,
        debitId: String, creditId: String, requiresVerifiedEvidence: Boolean = true,
    ): Boolean {
        val evidence = draft.accountEvidence ?: return !requiresVerifiedEvidence
        if (evidence.ambiguous || evidence.settlement) return false
        val activeLinks = snapshot.activeAccountLinks
        val debit = listOfNotNull(evidence.debit, evidence.local.takeIf { draft.direction == "out" }).distinct()
        val credit = listOfNotNull(evidence.credit, evidence.local.takeIf { draft.direction == "in" }).distinct()
        return listOf(debit to debitId, credit to creditId).all { (identifiers, expected) ->
            identifiers.all { identifier ->
                val match = exact(draft.sourceId, identifier, activeLinks, accounts)
                when (match.state) {
                    BankAccountMatchState.MATCHED -> match.link?.accountId == expected
                    BankAccountMatchState.UNKNOWN -> !requiresVerifiedEvidence
                    BankAccountMatchState.CONFLICT -> false
                }
            }
        }
    }

    fun reciprocal(draft: BankDraftItem, snapshot: BankInboxSnapshot, accounts: List<AccountEntity>): BankDraftItem? {
        if (draft.direction !in setOf("in", "out") || draft.amountCents == null || draft.amountCents <= 0 ||
            draft.accountEvidence?.local == null || draft.accountEvidence.settlement) return null
        val opposite = if (draft.direction == "in") "out" else "in"
        val counterpart = BankTransferDraft.relatedNotices(draft, snapshot.drafts)
            .singleOrNull { it.direction == opposite } ?: return null
        if (counterpart.amountCents != draft.amountCents || !counterpart.currency.equals(draft.currency, ignoreCase = true) ||
            counterpart.accountEvidence?.local == null || counterpart.accountEvidence.settlement) return null
        val activeLinks = snapshot.activeAccountLinks
        val left = resolve(draft, activeLinks, accounts).link?.accountId ?: return null
        val right = resolve(counterpart, activeLinks, accounts).link?.accountId ?: return null
        if (left == right) return null
        val (debit, credit) = if (draft.direction == "out") left to right else right to left
        if (!agreesWithRoute(draft, snapshot, accounts, debit, credit) ||
            !agreesWithRoute(counterpart, snapshot, accounts, debit, credit)) return null
        return counterpart
    }
}
