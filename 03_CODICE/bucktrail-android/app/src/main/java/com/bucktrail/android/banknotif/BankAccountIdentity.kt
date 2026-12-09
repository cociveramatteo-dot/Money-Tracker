package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.engine.TextNormalizer
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import java.util.Locale
import java.util.UUID

enum class BankIdentifierKind(val wire: String) {
    CARD("card"),
    ACCOUNT("account"),
    WALLET_CARD("walletCard"),
    ALIAS("alias"),
    SOURCE_ONLY("sourceOnly");

    companion object {
        fun fromWire(value: String?) = entries.firstOrNull { it.wire == value }
    }

    fun suffix(value: String?): String? {
        val trimmed = value?.trim() ?: return null
        return when (this) {
            CARD, WALLET_CARD -> trimmed.uppercase(Locale.ROOT).takeIf { it.matches(Regex("[0-9]{4}")) }
            ACCOUNT -> trimmed.uppercase(Locale.ROOT).takeIf { it.matches(Regex("[A-Z0-9]{4}")) }
            ALIAS -> {
                if (trimmed.isEmpty() || BankAccountIdentity.containsSensitiveIdentifier(trimmed)) return null
                val folded = TextNormalizer.foldForMatch(trimmed).replace(Regex(" +"), " ").trim().uppercase(Locale.ROOT)
                folded.takeIf { it.isNotEmpty() && it.length <= 40 }
            }
            SOURCE_ONLY -> null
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
    val localExtra: List<BankIdentifier> = emptyList(),
    val counterparty: List<BankIdentifier> = emptyList(),
) {
    val localIdentifiers: List<BankIdentifier>
        get() = (listOfNotNull(local) + localExtra).distinct()

    fun identifiers(role: Role): List<BankIdentifier> = when (role) {
        Role.LOCAL -> localIdentifiers
        Role.DEBIT -> listOfNotNull(debit)
        Role.CREDIT -> listOfNotNull(credit)
    }

    enum class Role { LOCAL, DEBIT, CREDIT }
}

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

/** Arco ricco di associazione identificativo -> conto letto da MemoryService (§27, S-83w2). */
data class BankAssociationEdge(
    val sourceId: String,
    val kind: BankIdentifierKind,
    val suffix: String,
    val accountId: String,
    val state: String, // "verified" | "observed" | "assumed" | "suspended"
    val enabled: Boolean,
    val confirmations: Int,
    val contradictions: Int,
    val lastAtEpochSeconds: Long,
    val linkId: String? = null,
    val label: String? = null,
) {
    val identifier: BankIdentifier get() = BankIdentifier(kind, suffix)
}

/** Uso fonte -> conto (senza identificativo) per consolidamento probabile e ordinamento (§27.2.4, §27.5). */
data class BankSourceUsageEdge(
    val sourceId: String,
    val accountId: String,
    val confirmations: Int,
    val contradictions: Int,
    val lastAtEpochSeconds: Long,
)

enum class BankAssociationState(val wire: String) {
    VERIFIED("verified"),
    PROBABLE("probable"),
    CHOOSE("choose"),
    CONFLICT("conflict"),
}

enum class BankProbableReason(val wire: String) {
    UNIQUE_ACCOUNT_FOR_SOURCE("uniqueAccountForSource"),
    UNIQUE_ACCOUNT_FOR_SOURCE_WITH_UNKNOWN_IDENTIFIER("uniqueAccountForSourceWithUnknownIdentifier"),
    OBSERVED_IDENTIFIER("observedIdentifier"),
    ASSUMED_WALLET_CARD("assumedWalletCard"),
    PARTIAL_VERIFIED_IDENTIFIERS("partialVerifiedIdentifiers"),
}

data class BankInlineCardQuestion(
    val identifier: BankIdentifier,
    val accountId: String,
)

data class BankAccountAssociation(
    val state: BankAssociationState,
    val accountId: String?,
    val locked: Boolean,
    val consolidated: Boolean,
    val reason: BankProbableReason?,
    val candidates: List<String>,
    val scopeEmpty: Boolean,
    val suggestLinkToSource: Boolean,
    val defaultRememberIdentifier: Boolean,
    val inlineQuestion: BankInlineCardQuestion?,
    val unknownIdentifiers: List<BankIdentifier>,
    val confirmationsCount: Int,
) {
    /** §24.1, §29.5: ammesso in «Conferma tutti» solo se verificato oppure probabile consolidato (mai con domande/conflitti). */
    val eligibleForConfirmAll: Boolean
        get() = when (state) {
            BankAssociationState.VERIFIED -> accountId != null
            BankAssociationState.PROBABLE -> accountId != null && consolidated && inlineQuestion == null
            BankAssociationState.CHOOSE, BankAssociationState.CONFLICT -> false
        }
}

enum class BankWalletPairKind(val wire: String) {
    EXACT("exact"),
    POSSIBLE("possible"),
}

data class BankWalletDeviceQuestion(
    val walletSourceId: String,
    val walletSuffix: String,
    val bankSuffix: String,
    val bankAccountId: String,
)

data class BankWalletPairMatch(
    val walletDraftId: String,
    val bankDraftId: String,
    val kind: BankWalletPairKind,
    val bankAccountId: String?,
    val autoVerifyWalletSuffix: String?,
    val deviceCardQuestion: BankWalletDeviceQuestion?,
    val conflictOnBoth: Boolean,
    val inheritsMerchantFromWallet: Boolean,
) {
    val id: String get() = "$walletDraftId|$bankDraftId"
}

object BankAccountIdentity {
    const val APPLE_WALLET_SOURCE_ID = "wallet"
    const val GOOGLE_WALLET_SOURCE_ID = "com.google.android.apps.walletnfcrel"

    private const val MASKED = """(?:(?:[*•…]+|x{2,})[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]{4})(?![a-z0-9])"""
    private const val OWN_ACCOUNT = """(?:tuo[ \t]+(?:conto(?:[ \t]+corrente)?|iban)|your[ \t]+(?:account|iban)|votre[ \t]+compte|tu[ \t]+cuenta|ihr(?:em|en)?[ \t]+konto)"""
    private val debit = Regex("""\b(?:dal|da|from|depuis|desde|von)[ \t]+$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val accountBeforeTransfer = Regex("""\bc/c[ \t]+n\.?[ \t]*$MASKED(?=[ \t]+bonifico\b)""")
    private val counterpartyAccount = Regex("""\b(?:(?:a favore di|beneficiario|ben\.?|verso|ordinante|da|dal)[^,\n;]{0,30}?\b(?:iban|conto(?: corrente)?|account)|(?:iban|conto(?: corrente)?|account)[ \t]+(?:beneficiario|ordinante|destinatario))[ \t]*$MASKED""")
    private val topUpSourceCard = Regex("""\b(?:da|from)[ \t]+(?:la[ \t]+)?(?:carta|card)[ \t]*$MASKED""")
    private val credit = Regex("""\b(?:al|sul|su|to|into|sur|a|auf)[ \t]+$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val ownAccount = Regex("""\b$OWN_ACCOUNT[ \t]*[:#]?[ \t]*$MASKED""")
    private val card = Regex("""\b(?:carta|card|bancomat)[ \t]*(?:(?:di debito|di credito|virtuale|prepagata|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*$MASKED""")
    private val walletMasked = Regex("""(?:[*•…x]{2,}[ \t]*)([0-9]{4})(?![0-9])""")
    private val cardPayment = Regex("""\b(?:pagamento (?:con )?(?:la )?carta|pagamento pos|card (?:payment|purchase)|paiement (?:par )?carte|pago con tarjeta|kartenzahlung)\b""")
    private val paymentWord = Regex("""\b(?:pagamento|pagat[oa]|acquisto|payment|purchase|paiement|pago|zahlung)\b""")
    private val statement = Regex("""\b(?:saldo carta di credito|addebito (?:cumulativo|mensile)(?: della)? carta|addebito (?:estratto conto|saldo) (?:della )?carta|estratto conto carta|credit card statement|credit card (?:bill|balance) payment|releve de carte|liquidacion de tarjeta|kreditkartenabrechnung)\b""")
    private val wallet = Regex("""\b(?:paypal|wallet|apple pay|google pay|samsung pay|portafoglio digitale)\b""")
    private val accountToken = Regex("""\b(?:conto|iban|account|cuenta|compte|konto)[ \t]*[:#]?[ \t]*(?:[*•…x]{2,}|[0-9]{3,}|[a-z]{2}[0-9]{2})""")
    private val hiddenInstrument = Regex("""(?:[*•…x]{2,}[ \t]*[a-z0-9]{3,}|\[card\])""")
    private val labeledCardCandidate = Regex(
        """\b(?:carta|card|bancomat)[ \t]*(?:(?:di debito|di credito|virtuale|prepagata|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*(?:(?:[*•…]+|x{2,})[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]+)"""
    )
    private val ownAccountCandidate = Regex(
        """\b$OWN_ACCOUNT[ \t]*[:#]?[ \t]*(?:(?:[*•…]+|x{2,})[ \t]*|(?:terminante con|termina con|finale|ending in)[ \t]+)([a-z0-9]+)"""
    )
    private val malformedCard = Regex("""\b(?:carta|card|bancomat)[ \t]*(?:(?:di debito|di credito|virtuale|prepagata|debit|credit|virtual)\b[ \t]*)?[:#]?[ \t]*(?:[*•…x]{2,}|[0-9]{3,})""")
    private val ibanInLabel = Regex("""(?i)\b[a-z]{2}[ \t]*[0-9]{2}(?:[ \t-]*[a-z0-9]){10,30}\b""")
    private val sensitivePattern = Regex("""(?i)\b(?:[a-z]{2}[0-9]{2}(?:[ -]?[a-z0-9]){11,30}|[0-9](?:[ -]?[0-9]){11,}|(?:cvv|cvc|otp|pin)[ :#-]*[0-9]{3,})\b""")
    private val trailing4Digits = Regex("""(?<![0-9])[0-9]{4}$""")
    private val embeddedWallet4Digits = Regex("""(?i)(?:[*•…x]{2,}|termina(?:nte)?\s+(?:con|in)|ending\s+(?:in|with))[ \t]*([0-9]{4})(?![0-9])""")

    fun safeAlias(label: String): String? {
        val normalized = TextNormalizer.normalizeWorkingText("", "", label)
        return TextNormalizer.maskForTeach(normalized.replace(ibanInLabel, "[IBAN]"))
            .trim().take(60).takeIf(String::isNotEmpty)
    }

    fun sourceKey(source: String): String =
        TextNormalizer.foldForMatch(source.trim()).lowercase(Locale.ROOT)

    fun isConcreteSource(source: String): Boolean =
        sourceKey(source) !in setOf("", "generic", "banca", "bank")

    fun isWalletSource(source: String, channel: NotificationChannel? = null): Boolean {
        if (channel == NotificationChannel.IOS_WALLET) return true
        val key = sourceKey(source)
        return key == APPLE_WALLET_SOURCE_ID || key == GOOGLE_WALLET_SOURCE_ID
    }

    fun isWalletSource(source: String, channelWire: String?): Boolean {
        if (channelWire == NotificationChannel.IOS_WALLET.wireName) return true
        return isWalletSource(source, channel = null)
    }

    fun containsSensitiveIdentifier(value: String): Boolean =
        sensitivePattern.containsMatchIn(value)

    /** §27.4: se `instrumentHint` contiene/termina con 4 cifre -> `walletCard`, altrimenti `alias` normalizzato (<= 40 char). */
    fun walletIdentifier(instrumentHint: String): BankIdentifier? {
        val trimmed = instrumentHint.trim()
        if (trimmed.isEmpty() || containsSensitiveIdentifier(trimmed)) return null
        val match = trailing4Digits.find(trimmed)
        if (match != null) {
            val suffix = BankIdentifierKind.WALLET_CARD.suffix(match.value)
            if (suffix != null) return BankIdentifier(BankIdentifierKind.WALLET_CARD, suffix)
        }
        val embedded = embeddedWallet4Digits.find(trimmed)
        if (embedded != null) {
            val suffix = BankIdentifierKind.WALLET_CARD.suffix(embedded.groupValues[1])
            if (suffix != null) return BankIdentifier(BankIdentifierKind.WALLET_CARD, suffix)
        }
        val alias = BankIdentifierKind.ALIAS.suffix(trimmed)
        return alias?.let { BankIdentifier(BankIdentifierKind.ALIAS, it) }
    }

    fun capture(
        envelope: NotificationEnvelope,
        kind: String,
        direction: String,
        ownTransfer: Boolean,
    ): BankAccountEvidence {
        if (envelope.title.length.toLong() + envelope.subtitle.length + envelope.body.length >= TextNormalizer.MAX_LENGTH) {
            return BankAccountEvidence(ambiguous = true)
        }
        if (isWalletSource(envelope.sourceId, envelope.channel)) {
            return captureWallet(envelope)
        }
        val text = BankTransferDraft.operationText(
            TextNormalizer.normalizeWorkingText(envelope.title, envelope.subtitle, envelope.body)
        )
        val transferAccount = if (kind == "transferOut" && direction == "out") accountBeforeTransfer.suffixes(text) else emptyList()
        val outbound = (debit.suffixes(text) + transferAccount).distinct()
        val inbound = credit.suffixes(text)
        val owned = ownAccount.suffixes(text)
        val cardList = card.suffixesOrdered(text).filter { BankIdentifierKind.CARD.suffix(it) != null }.distinct()
        val settlement = statement.containsMatchIn(text)
        val explicitCardPayment = cardPayment.containsMatchIn(text) ||
            (cardList.isNotEmpty() && paymentWord.containsMatchIn(text))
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
        val cardKeys = if (!accountContext && direction != "unknown" &&
            (explicitCardPayment || kind in setOf("cardPayment", "withdrawal", "refund"))
        ) {
            cardList.map { BankIdentifier(BankIdentifierKind.CARD, it) }
        } else emptyList()

        // §27.2.7 (A13): per i bonifici un IBAN senza prefisso «dal/al tuo conto» è della controparte, non ambiguo.
        val isTransferContext = kind in setOf("transferIn", "transferOut") && !ownTransfer
        val unknownNumber = (
            malformedCard.containsMatchIn(text) ||
                (!isTransferContext && (hiddenInstrument.containsMatchIn(text) || accountToken.containsMatchIn(text)))
            ) && accountKey == null && cardKeys.isEmpty() &&
            !(ownTransfer && (outbound.isNotEmpty() || inbound.isNotEmpty()))

        // §27.3 / §34.6: più carte valide nella stessa notifica (es. Intesa *5071 e *5605) NON sono ambigue.
        val ambiguous = outbound.size > 1 || inbound.size > 1 ||
            (owned.size > 1 && !ownTransfer) || (cardList.isNotEmpty() && accountContext) ||
            unknownNumber || isWallet || text.contains("[card]") ||
            labeledCardCandidate.suffixes(text).any { BankIdentifierKind.CARD.suffix(it) == null } ||
            ownAccountCandidate.suffixes(text).any { BankIdentifierKind.ACCOUNT.suffix(it) == null }
        if (settlement || ambiguous) return BankAccountEvidence(
            ambiguous = ambiguous, cardPayment = explicitCardPayment, settlement = settlement,
        )
        val localAll = buildList {
            accountKey?.let(::add)
            addAll(cardKeys)
        }.distinct()
        val counterpartyIds = if (!ownTransfer) {
            buildList {
                if (kind == "transferOut" || kind == "transferIn") {
                    counterpartyAccount.suffixes(text).forEach { s ->
                        BankIdentifierKind.ACCOUNT.suffix(s)?.let { add(BankIdentifier(BankIdentifierKind.ACCOUNT, it)) }
                    }
                }
                if (kind == "topUp") {
                    topUpSourceCard.suffixes(text).forEach { s ->
                        BankIdentifierKind.CARD.suffix(s)?.let { add(BankIdentifier(BankIdentifierKind.CARD, it)) }
                    }
                }
            }.distinct().filterNot { it in localAll }
        } else emptyList()
        return BankAccountEvidence(
            local = localAll.firstOrNull(),
            debit = outbound.singleOrNull()?.takeIf { ownTransfer }?.let { BankIdentifier(BankIdentifierKind.ACCOUNT, it) },
            credit = inbound.singleOrNull()?.takeIf { ownTransfer }?.let { BankIdentifier(BankIdentifierKind.ACCOUNT, it) },
            cardPayment = explicitCardPayment,
            localExtra = localAll.drop(1),
            counterparty = counterpartyIds,
        )
    }

    private fun captureWallet(envelope: NotificationEnvelope): BankAccountEvidence {
        val hint = envelope.instrumentHint?.trim()
        if (!hint.isNullOrEmpty()) {
            val id = walletIdentifier(hint)
            return if (id != null) {
                BankAccountEvidence(local = id, cardPayment = true)
            } else {
                BankAccountEvidence(ambiguous = containsSensitiveIdentifier(hint), cardPayment = true)
            }
        }
        val folded = BankTransferDraft.operationText(
            TextNormalizer.normalizeWorkingText(envelope.title, envelope.subtitle, envelope.body)
        )
        val ids = walletMasked.suffixesOrdered(folded)
            .mapNotNull { BankIdentifierKind.WALLET_CARD.suffix(it)?.let { s -> BankIdentifier(BankIdentifierKind.WALLET_CARD, s) } }
            .distinct()
        return when {
            ids.size == 1 -> BankAccountEvidence(local = ids.first(), cardPayment = true)
            ids.size > 1 -> BankAccountEvidence(ambiguous = true, cardPayment = true)
            else -> BankAccountEvidence(cardPayment = true)
        }
    }

    private fun Regex.suffixes(text: String): Set<String> =
        findAll(text).map { it.groupValues[1].uppercase(Locale.ROOT) }.toSet()

    private fun Regex.suffixesOrdered(text: String): List<String> =
        findAll(text).map { it.groupValues[1].uppercase(Locale.ROOT) }.toList()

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
        val keys = evidence.localIdentifiers
        if (keys.isNotEmpty()) {
            val matches = keys.map { exact(draft.sourceId, it, links, accounts) }
            if (matches.any { it.state == BankAccountMatchState.CONFLICT }) return BankAccountMatch(BankAccountMatchState.CONFLICT)
            if (matches.any { it.state == BankAccountMatchState.UNKNOWN }) {
                return if (matches.any { it.state == BankAccountMatchState.MATCHED }) BankAccountMatch(BankAccountMatchState.CONFLICT)
                else BankAccountMatch()
            }
            val accountIds = matches.mapNotNull { it.link?.accountId?.lowercase(Locale.ROOT) }.toSet()
            return if (accountIds.size == 1) matches.first() else BankAccountMatch(BankAccountMatchState.CONFLICT)
        }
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
        if (BankWalletPairing.isWalletDraft(draft)) return BankTransferAccountMatch()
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
        val debit = (listOfNotNull(evidence.debit) + if (draft.direction == "out") evidence.localIdentifiers else emptyList()).distinct()
        val credit = (listOfNotNull(evidence.credit) + if (draft.direction == "in") evidence.localIdentifiers else emptyList()).distinct()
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
        // §27.4: le bozze Wallet non partecipano mai all'abbinamento dei trasferimenti.
        if (BankWalletPairing.isWalletDraft(draft)) return null
        if (draft.direction !in setOf("in", "out") || draft.amountCents == null || draft.amountCents <= 0 ||
            draft.accountEvidence?.local == null || draft.accountEvidence.settlement) return null
        val opposite = if (draft.direction == "in") "out" else "in"
        val counterpart = BankTransferDraft.relatedNotices(draft, snapshot.drafts)
            .singleOrNull { !BankWalletPairing.isWalletDraft(it) && it.direction == opposite } ?: return null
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

// MARK: - Strato 3 · Associazione fonte -> conto -> identificativo (§27.1-27.5, S-83w2)

object BankAccountAssociationResolver {
    const val CONSOLIDATED_MIN_CONFIRMATIONS = 3
    const val CONSOLIDATED_WINDOW_SECONDS = 180L * 86_400L

    fun resolve(
        draft: BankDraftItem,
        role: BankAccountEvidence.Role = BankAccountEvidence.Role.LOCAL,
        edges: List<BankAssociationEdge>,
        activeAccounts: List<AccountEntity>,
        scopeAccountIds: Set<String>,
        sourceUsage: List<BankSourceUsageEdge>,
        walletConflict: Boolean = false,
        nowEpochSeconds: Long,
    ): BankAccountAssociation {
        val activeByLower = activeAccounts.associateBy { it.id.lowercase(Locale.ROOT) }
        val activeIds = activeByLower.keys
        val canonicalId: (String) -> String = { raw -> activeByLower[raw.lowercase(Locale.ROOT)]?.id ?: raw }
        val activeScope = scopeAccountIds.map { it.lowercase(Locale.ROOT) }.filter { it in activeIds }.toSet()
        val usageByLower = sourceUsage.associateBy { it.accountId.lowercase(Locale.ROOT) }

        fun orderAccounts(pool: Set<String>): List<String> =
            pool.sortedWith(
                compareByDescending<String> { isUsageConsolidated(usageByLower[it], nowEpochSeconds) }
                    .thenByDescending { (usageByLower[it]?.confirmations ?: 0) > 0 }
                    .thenByDescending { usageByLower[it]?.lastAtEpochSeconds ?: Long.MIN_VALUE }
                    .thenByDescending { usageByLower[it]?.confirmations ?: 0 }
                    .thenBy { activeByLower[it]?.name?.lowercase(Locale.ROOT).orEmpty() }
                    .thenBy { canonicalId(it) }
            ).map(canonicalId)

        val scopeOrdered = orderAccounts(activeScope)
        val allOrdered = orderAccounts(activeIds)
        val fallbackCandidates = scopeOrdered.ifEmpty { allOrdered }

        if (walletConflict) {
            return conflictResult(fallbackCandidates, activeScope.isEmpty())
        }

        val src = BankAccountIdentity.sourceKey(draft.sourceId)
        if (!BankAccountIdentity.isConcreteSource(draft.sourceId)) {
            return BankAccountAssociation(
                state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                reason = null, candidates = allOrdered, scopeEmpty = true, suggestLinkToSource = false,
                defaultRememberIdentifier = false, inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
            )
        }

        // §27.2.1: prove ambigue -> conflict
        if (draft.accountEvidence?.ambiguous == true) {
            return conflictResult(fallbackCandidates, activeScope.isEmpty())
        }

        val sameSource = edges.filter { BankAccountIdentity.sourceKey(it.sourceId) == src && it.enabled }
        val ids = draft.accountEvidence?.identifiers(role).orEmpty()

        // §27.2.2, §27.2.3, §27.3: identificativi nel testo con ruolo proprio
        if (ids.isNotEmpty()) {
            val verifiedAccountsById = linkedMapOf<BankIdentifier, Set<String>>()
            val archivedVerifiedIds = linkedSetOf<BankIdentifier>()
            val suspendedIds = linkedSetOf<BankIdentifier>()
            val softEdgesById = linkedMapOf<BankIdentifier, List<BankAssociationEdge>>()

            for (id in ids) {
                val matching = sameSource.filter { it.identifier == id }
                val verifiedActive = matching
                    .filter { it.state == "verified" && it.accountId.lowercase(Locale.ROOT) in activeIds }
                    .map { canonicalId(it.accountId) }.toSet()
                val hasVerifiedArchived = matching.any { it.state == "verified" && it.accountId.lowercase(Locale.ROOT) !in activeIds }
                val hasSuspended = matching.any { it.state == "suspended" }
                val softActive = matching.filter { it.state in setOf("observed", "assumed") && it.accountId.lowercase(Locale.ROOT) in activeIds }

                if (verifiedActive.isNotEmpty()) verifiedAccountsById[id] = verifiedActive
                if (hasVerifiedArchived && verifiedActive.isEmpty()) archivedVerifiedIds.add(id)
                if (hasSuspended && verifiedActive.isEmpty()) suspendedIds.add(id)
                if (softActive.isNotEmpty()) softEdgesById[id] = softActive
            }

            if (verifiedAccountsById.values.any { it.size > 1 }) {
                return conflictResult(fallbackCandidates, activeScope.isEmpty())
            }
            val allVerifiedAccounts = verifiedAccountsById.values.flatten().toSet()
            if (allVerifiedAccounts.size > 1) {
                return conflictResult(fallbackCandidates, activeScope.isEmpty())
            }

            val verifiedAccount = allVerifiedAccounts.firstOrNull()
            if (verifiedAccount != null) {
                if (verifiedAccountsById.size == ids.size) {
                    return BankAccountAssociation(
                        state = BankAssociationState.VERIFIED, accountId = verifiedAccount, locked = true, consolidated = true,
                        reason = null, candidates = fallbackCandidates, scopeEmpty = activeScope.isEmpty(),
                        suggestLinkToSource = false, defaultRememberIdentifier = false,
                        inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
                    )
                }
                val unknown = ids.filter { it !in verifiedAccountsById }
                val conflictingSoft = unknown.any { id ->
                    softEdgesById[id].orEmpty().any { !it.accountId.equals(verifiedAccount, ignoreCase = true) }
                }
                if (conflictingSoft) {
                    return conflictResult(fallbackCandidates, activeScope.isEmpty())
                }
                return BankAccountAssociation(
                    state = BankAssociationState.PROBABLE, accountId = verifiedAccount, locked = false, consolidated = false,
                    reason = BankProbableReason.PARTIAL_VERIFIED_IDENTIFIERS, candidates = fallbackCandidates,
                    scopeEmpty = activeScope.isEmpty(), suggestLinkToSource = false,
                    defaultRememberIdentifier = true,
                    inlineQuestion = unknown.firstOrNull()?.let { BankInlineCardQuestion(it, verifiedAccount) },
                    unknownIdentifiers = unknown, confirmationsCount = 0,
                )
            }

            // §27.2.8 (A12): collegamento sospeso -> chiede di nuovo senza preselezione
            if (suspendedIds.isNotEmpty()) {
                val pool = if (activeScope.size > 1) scopeOrdered else allOrdered
                return BankAccountAssociation(
                    state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                    reason = null, candidates = pool, scopeEmpty = activeScope.isEmpty(),
                    suggestLinkToSource = activeScope.isEmpty(), defaultRememberIdentifier = true,
                    inlineQuestion = null, unknownIdentifiers = ids, confirmationsCount = 0,
                )
            }

            // §27.2.6 (A10): collegamento verificato verso conto archiviato -> mai proposto; scelta tra attivi
            if (archivedVerifiedIds.isNotEmpty()) {
                return BankAccountAssociation(
                    state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                    reason = null, candidates = fallbackCandidates, scopeEmpty = activeScope.isEmpty(),
                    suggestLinkToSource = activeScope.isEmpty(), defaultRememberIdentifier = true,
                    inlineQuestion = null, unknownIdentifiers = ids, confirmationsCount = 0,
                )
            }

            // §27.2.3 bullet 1: un solo collegamento observed/assumed attivo -> probabile (non bloccato)
            val allSoftEdges = ids.flatMap { softEdgesById[it].orEmpty() }
            val softAccounts = allSoftEdges.map { canonicalId(it.accountId) }.toSet()
            if (softEdgesById.size == ids.size && softAccounts.size == 1) {
                val softAccount = softAccounts.first()
                val hasAssumed = allSoftEdges.any { it.state == "assumed" }
                val reason = if (hasAssumed) BankProbableReason.ASSUMED_WALLET_CARD else BankProbableReason.OBSERVED_IDENTIFIER
                val minConf = allSoftEdges.minOfOrNull { it.confirmations } ?: 0
                val consolidated = !hasAssumed && allSoftEdges.all { edge ->
                    edge.confirmations >= CONSOLIDATED_MIN_CONFIRMATIONS &&
                        edge.contradictions == 0 &&
                        (nowEpochSeconds - edge.lastAtEpochSeconds) <= CONSOLIDATED_WINDOW_SECONDS
                }
                return BankAccountAssociation(
                    state = BankAssociationState.PROBABLE, accountId = softAccount, locked = false, consolidated = consolidated,
                    reason = reason, candidates = fallbackCandidates, scopeEmpty = activeScope.isEmpty(),
                    suggestLinkToSource = false, defaultRememberIdentifier = true,
                    inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = minConf,
                )
            }

            // §27.2.3 bullets 2-4: identificativo sconosciuto + scope(source)
            if (activeScope.size == 1 && !probablePreselectionBlocked(sourceUsage)) {
                val onlyAccount = canonicalId(activeScope.first())
                return BankAccountAssociation(
                    state = BankAssociationState.PROBABLE, accountId = onlyAccount, locked = false, consolidated = false,
                    reason = BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE_WITH_UNKNOWN_IDENTIFIER, candidates = scopeOrdered,
                    scopeEmpty = false, suggestLinkToSource = false, defaultRememberIdentifier = true,
                    inlineQuestion = BankInlineCardQuestion(ids.first(), onlyAccount),
                    unknownIdentifiers = ids, confirmationsCount = 0,
                )
            }
            if (activeScope.size > 1) {
                return BankAccountAssociation(
                    state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                    reason = null, candidates = scopeOrdered, scopeEmpty = false, suggestLinkToSource = false,
                    defaultRememberIdentifier = true, inlineQuestion = null, unknownIdentifiers = ids, confirmationsCount = 0,
                )
            }
            return BankAccountAssociation(
                state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                reason = null, candidates = allOrdered, scopeEmpty = true, suggestLinkToSource = true,
                defaultRememberIdentifier = true, inlineQuestion = null, unknownIdentifiers = ids, confirmationsCount = 0,
            )
        }

        // §27.2.4: nessun identificativo
        if (role == BankAccountEvidence.Role.LOCAL && draft.accountEvidence?.cardPayment == true &&
            draft.accountEvidence.settlement != true
        ) {
            val sourceOnlyAll = sameSource.filter { it.kind == BankIdentifierKind.SOURCE_ONLY }
            if (sourceOnlyAll.any { it.state == "suspended" }) {
                return conflictResult(fallbackCandidates, activeScope.isEmpty())
            }
            val activeSourceOnly = sourceOnlyAll
                .filter { it.state == "verified" && it.accountId.lowercase(Locale.ROOT) in activeIds }
                .map { canonicalId(it.accountId) }.toSet()
            if (activeSourceOnly.size > 1) {
                return conflictResult(fallbackCandidates, activeScope.isEmpty())
            }
            val verifiedAccount = activeSourceOnly.firstOrNull()
            if (verifiedAccount != null) {
                return BankAccountAssociation(
                    state = BankAssociationState.VERIFIED, accountId = verifiedAccount, locked = true, consolidated = true,
                    reason = null, candidates = fallbackCandidates, scopeEmpty = activeScope.isEmpty(),
                    suggestLinkToSource = false, defaultRememberIdentifier = false,
                    inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
                )
            }
        }

        if (activeScope.size == 1 && !probablePreselectionBlocked(sourceUsage)) {
            val onlyLower = activeScope.first()
            val onlyAccount = canonicalId(onlyLower)
            val usage = usageByLower[onlyLower]
            val consolidated = isUsageConsolidated(usage, nowEpochSeconds)
            return BankAccountAssociation(
                state = BankAssociationState.PROBABLE, accountId = onlyAccount, locked = false, consolidated = consolidated,
                reason = BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE, candidates = scopeOrdered,
                scopeEmpty = false, suggestLinkToSource = false, defaultRememberIdentifier = false,
                inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = usage?.confirmations ?: 0,
            )
        }

        if (activeScope.size > 1) {
            return BankAccountAssociation(
                state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
                reason = null, candidates = scopeOrdered, scopeEmpty = false, suggestLinkToSource = false,
                defaultRememberIdentifier = false, inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
            )
        }

        return BankAccountAssociation(
            state = BankAssociationState.CHOOSE, accountId = null, locked = false, consolidated = false,
            reason = null, candidates = allOrdered, scopeEmpty = true, suggestLinkToSource = true,
            defaultRememberIdentifier = false, inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
        )
    }

    private fun isUsageConsolidated(usage: BankSourceUsageEdge?, now: Long): Boolean {
        if (usage == null) return false
        return usage.confirmations >= CONSOLIDATED_MIN_CONFIRMATIONS &&
            usage.contradictions == 0 &&
            (now - usage.lastAtEpochSeconds) <= CONSOLIDATED_WINDOW_SECONDS
    }

    /** §33: se le correzioni su «probabile» superano 1 su 10 per una fonte, la fonte smette di preselezionare. */
    private fun probablePreselectionBlocked(usage: List<BankSourceUsageEdge>): Boolean {
        val totalContradictions = usage.sumOf { it.contradictions }
        val totalConfirmations = usage.sumOf { it.confirmations }
        val total = totalConfirmations + totalContradictions
        return totalContradictions >= 2 && totalContradictions * 10 > maxOf(total, 10)
    }

    private fun conflictResult(candidates: List<String>, scopeEmpty: Boolean) = BankAccountAssociation(
        state = BankAssociationState.CONFLICT, accountId = null, locked = false, consolidated = false,
        reason = null, candidates = candidates, scopeEmpty = scopeEmpty, suggestLinkToSource = scopeEmpty,
        defaultRememberIdentifier = false, inlineQuestion = null, unknownIdentifiers = emptyList(), confirmationsCount = 0,
    )
}

// MARK: - Wallet + Banca Pairing (§27.4, W03, W04, W06, W08, W11)

object BankWalletPairing {
    const val WINDOW_SECONDS = 6L * 3600L

    fun isWalletDraft(draft: BankDraftItem): Boolean =
        BankAccountIdentity.isWalletSource(draft.sourceId, draft.channel)

    fun pairs(
        activeDrafts: List<BankDraftItem>,
        edges: List<BankAssociationEdge>,
        activeAccountIds: Set<String>,
    ): List<BankWalletPairMatch> {
        val activeLower = activeAccountIds.map { it.lowercase(Locale.ROOT) }.toSet()
        val canonicalByLower = activeAccountIds.associateBy { it.lowercase(Locale.ROOT) }
        val walletDrafts = activeDrafts.filter { isWalletDraft(it) && !it.walletPairDismissed && !it.awaitsSettlement }
        val bankDrafts = activeDrafts.filter { !isWalletDraft(it) && !it.walletPairDismissed && !it.awaitsSettlement }

        val results = mutableListOf<BankWalletPairMatch>()
        val usedBankIds = mutableSetOf<String>()

        for (wallet in walletDrafts) {
            val wCents = wallet.amountCents ?: continue
            if (wallet.direction == "unknown" || wCents <= 0L) continue
            var bestBank: Triple<BankDraftItem, BankWalletPairKind, Long>? = null
            for (bank in bankDrafts) {
                if (bank.id in usedBankIds) continue
                val bCents = bank.amountCents ?: continue
                if (bank.direction != wallet.direction ||
                    !bank.currency.equals(wallet.currency, ignoreCase = true) || bCents <= 0L
                ) continue
                val delta = runCatching { Math.abs(Math.subtractExact(wallet.eventAtEpochSeconds, bank.eventAtEpochSeconds)) }
                    .getOrNull() ?: continue
                if (delta > WINDOW_SECONDS) continue

                val kind = when {
                    wCents == bCents -> BankWalletPairKind.EXACT
                    merchantsMatch(wallet, bank) && suffixesMatch(wallet, bank) -> BankWalletPairKind.POSSIBLE
                    else -> continue
                }
                val current = bestBank
                if (current == null ||
                    (kind == BankWalletPairKind.EXACT && current.second == BankWalletPairKind.POSSIBLE) ||
                    (kind == current.second && delta < current.third)
                ) {
                    bestBank = Triple(bank, kind, delta)
                }
            }

            val (bank, pairKind, _) = bestBank ?: continue
            usedBankIds.add(bank.id)

            val bankVerified = verifiedBankAccount(bank, edges, activeLower, canonicalByLower)
            val walletSuffix = walletCardSuffix(wallet)
            val bankCardSuffix = bank.accountEvidence?.localIdentifiers
                ?.firstOrNull { it.kind == BankIdentifierKind.CARD }?.suffix ?: bank.last4
            val walletSrc = BankAccountIdentity.sourceKey(wallet.sourceId)

            var autoVerifySuffix: String? = null
            var question: BankWalletDeviceQuestion? = null
            var conflictOnBoth = false

            if (pairKind == BankWalletPairKind.EXACT && bankVerified != null && walletSuffix != null) {
                val walletEdges = edges.filter {
                    BankAccountIdentity.sourceKey(it.sourceId) == walletSrc &&
                        it.kind == BankIdentifierKind.WALLET_CARD && it.suffix == walletSuffix &&
                        it.enabled && it.accountId.lowercase(Locale.ROOT) in activeLower
                }
                val assumedOther = walletEdges.firstOrNull { it.state == "assumed" && !it.accountId.equals(bankVerified, ignoreCase = true) }
                val verifiedOther = walletEdges.firstOrNull { it.state == "verified" && !it.accountId.equals(bankVerified, ignoreCase = true) }
                val assumedSame = walletEdges.firstOrNull { it.state == "assumed" && it.accountId.equals(bankVerified, ignoreCase = true) }
                val verifiedSame = walletEdges.firstOrNull { it.state == "verified" && it.accountId.equals(bankVerified, ignoreCase = true) }

                when {
                    assumedOther != null || verifiedOther != null -> conflictOnBoth = true
                    assumedSame != null -> autoVerifySuffix = walletSuffix
                    verifiedSame == null && bankCardSuffix != null && bankCardSuffix != walletSuffix -> {
                        question = BankWalletDeviceQuestion(
                            walletSourceId = wallet.sourceId,
                            walletSuffix = walletSuffix,
                            bankSuffix = bankCardSuffix,
                            bankAccountId = bankVerified,
                        )
                    }
                }
            }

            val bankHasNoMerchant = bank.cleanedMerchant.isNullOrBlank()
            val walletHasMerchant = !wallet.cleanedMerchant.isNullOrBlank()

            results.add(
                BankWalletPairMatch(
                    walletDraftId = wallet.id,
                    bankDraftId = bank.id,
                    kind = pairKind,
                    bankAccountId = bankVerified,
                    autoVerifyWalletSuffix = autoVerifySuffix,
                    deviceCardQuestion = question,
                    conflictOnBoth = conflictOnBoth,
                    inheritsMerchantFromWallet = bankHasNoMerchant && walletHasMerchant,
                )
            )
        }
        return results
    }

    private fun verifiedBankAccount(
        bank: BankDraftItem,
        edges: List<BankAssociationEdge>,
        activeLower: Set<String>,
        canonicalByLower: Map<String, String>,
    ): String? {
        val evidence = bank.accountEvidence ?: return null
        if (evidence.ambiguous || !BankAccountIdentity.isConcreteSource(bank.sourceId)) return null
        val src = BankAccountIdentity.sourceKey(bank.sourceId)
        val sameSource = edges.filter { it.enabled && BankAccountIdentity.sourceKey(it.sourceId) == src }
        val ids = evidence.localIdentifiers
        if (ids.isEmpty()) {
            if (!evidence.cardPayment || evidence.settlement) return null
            val scoped = sameSource.filter { it.kind == BankIdentifierKind.SOURCE_ONLY }
            if (scoped.any { it.state == "suspended" }) return null
            val accounts = scoped.filter { it.state == "verified" && it.accountId.lowercase(Locale.ROOT) in activeLower }
                .map { canonicalByLower[it.accountId.lowercase(Locale.ROOT)] ?: it.accountId }.toSet()
            return accounts.singleOrNull()
        }
        val verified = sameSource.filter { it.state == "verified" && it.identifier in ids }
        if (!ids.all { id -> verified.any { it.identifier == id } }) return null
        val accounts = verified.filter { it.accountId.lowercase(Locale.ROOT) in activeLower }
            .map { canonicalByLower[it.accountId.lowercase(Locale.ROOT)] ?: it.accountId }.toSet()
        return accounts.singleOrNull()
    }

    private fun walletCardSuffix(draft: BankDraftItem): String? =
        draft.accountEvidence?.localIdentifiers?.firstOrNull { it.kind == BankIdentifierKind.WALLET_CARD }?.suffix
            ?: draft.last4

    private fun suffixesMatch(wallet: BankDraftItem, bank: BankDraftItem): Boolean {
        val w = walletCardSuffix(wallet) ?: return false
        val b = bank.accountEvidence?.localIdentifiers?.firstOrNull { it.kind == BankIdentifierKind.CARD }?.suffix
            ?: bank.last4 ?: return false
        return w == b
    }

    private fun merchantsMatch(wallet: BankDraftItem, bank: BankDraftItem): Boolean {
        val wk = wallet.merchantKey
        val bk = bank.merchantKey
        if (!wk.isNullOrEmpty() && !bk.isNullOrEmpty()) {
            return wk == bk || wk.contains(bk) || bk.contains(wk)
        }
        val wn = TextNormalizer.foldForMatch(wallet.cleanedMerchant.orEmpty())
        val bn = TextNormalizer.foldForMatch(bank.cleanedMerchant.orEmpty())
        return wn.isNotEmpty() && bn.isNotEmpty() && (wn == bn || wn.contains(bn) || bn.contains(wn))
    }
}

/** Valutazione unificata Strato 3 + Wallet per le viste e i test (parità con iOS `BankDraftAccounts`). */
class BankDraftAccounts(
    accounts: List<AccountEntity>,
    val snapshot: BankInboxSnapshot,
) {
    private val digitalAccounts = BankAccountIdentity.eligible(accounts)
    private val profileIds = digitalAccounts.map { it.id.lowercase(Locale.ROOT) }.toSet()
    private val activeAccounts = digitalAccounts.filterNot { it.isArchived }
    private val activeIds = activeAccounts.map { it.id }.toSet()
    private val associationEdges: List<BankAssociationEdge> = run {
        val base = if (snapshot.activeAssociationEdges.isNotEmpty()) {
            snapshot.activeAssociationEdges.filter { it.accountId.lowercase(Locale.ROOT) in profileIds }
        } else {
            snapshot.activeAccountLinks.filter { it.accountId.lowercase(Locale.ROOT) in profileIds }.map { link ->
                BankAssociationEdge(
                    sourceId = BankAccountIdentity.sourceKey(link.sourceId),
                    kind = link.kind,
                    suffix = link.suffix.orEmpty(),
                    accountId = link.accountId,
                    state = when {
                        link.suspended -> "suspended"
                        link.verified -> "verified"
                        else -> "observed"
                    },
                    enabled = link.enabled,
                    confirmations = if (link.verified) 0 else 1,
                    contradictions = 0,
                    lastAtEpochSeconds = link.updatedAtEpochSeconds,
                    linkId = link.id,
                    label = link.label,
                )
            }
        }
        // S-93a: quando le notifiche generiche sono archiviate e `walletAccounts` è presente,
        // Wallet risolve SOLO sui conti con interruttore acceso e sulle loro ultime 4 cifre attive.
        if (!BankFeatureFlags.genericNotificationsEnabled && snapshot.walletAccounts.isNotEmpty()) {
            val walletSources = listOf(BankAccountIdentity.APPLE_WALLET_SOURCE_ID, BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID)
            val nonWallet = base.filterNot { BankAccountIdentity.isWalletSource(it.sourceId) }
            val walletEdges = buildList {
                for ((rawId, cfg) in snapshot.walletAccounts) {
                    if (!cfg.enabled || rawId.lowercase(Locale.ROOT) !in profileIds) continue
                    for (digits in cfg.digits) {
                        for (src in walletSources) {
                            add(BankAssociationEdge(
                                sourceId = src,
                                kind = BankIdentifierKind.WALLET_CARD,
                                suffix = digits,
                                accountId = rawId,
                                state = "verified",
                                enabled = true,
                                confirmations = 1,
                                contradictions = 0,
                                lastAtEpochSeconds = 0L,
                            ))
                        }
                    }
                }
            }
            nonWallet + walletEdges
        } else base
    }

    fun scopeAccountIds(sourceId: String): Set<String> {
        val src = BankAccountIdentity.sourceKey(sourceId)
        if (!BankAccountIdentity.isConcreteSource(src)) return emptySet()
        // S-93a: per Wallet (con configurazione 4 cifre attiva) nessuna preselezione «unico conto della fonte»; conta solo il match sulle 4 cifre.
        if (!BankFeatureFlags.genericNotificationsEnabled &&
            BankAccountIdentity.isWalletSource(src) &&
            snapshot.walletAccounts.isNotEmpty()
        ) {
            return emptySet()
        }
        val activeByLower = activeAccounts.associateBy { it.id.lowercase(Locale.ROOT) }
        val result = linkedSetOf<String>()
        for ((rawId, conn) in snapshot.accountConnections) {
            if (!conn.enabled || BankAccountIdentity.sourceKey(conn.source) != src) continue
            activeByLower[rawId.lowercase(Locale.ROOT)]?.let { result.add(it.id) }
        }
        for (rawId in snapshot.sourceScopes[src].orEmpty()) {
            activeByLower[rawId.lowercase(Locale.ROOT)]?.let { result.add(it.id) }
        }
        return result
    }

    fun walletPairs(): List<BankWalletPairMatch> =
        BankWalletPairing.pairs(snapshot.activeDrafts, associationEdges, activeIds)

    fun walletPair(draft: BankDraftItem): BankWalletPairMatch? =
        walletPairs().firstOrNull { it.walletDraftId == draft.id || it.bankDraftId == draft.id }

    fun resolveAssociation(
        draft: BankDraftItem,
        role: BankAccountEvidence.Role = BankAccountEvidence.Role.LOCAL,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankAccountAssociation {
        val src = BankAccountIdentity.sourceKey(draft.sourceId)
        val pair = walletPair(draft)
        return BankAccountAssociationResolver.resolve(
            draft = draft,
            role = role,
            edges = associationEdges,
            activeAccounts = activeAccounts,
            scopeAccountIds = scopeAccountIds(draft.sourceId),
            sourceUsage = snapshot.sourceUsage[src].orEmpty(),
            walletConflict = pair?.conflictOnBoth == true,
            nowEpochSeconds = nowEpochSeconds,
        )
    }

    fun isExcludedFromConfirmAll(
        draft: BankDraftItem,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean {
        if (walletPair(draft) != null) return true
        return draft.templateProvisional || !resolveAssociation(draft, nowEpochSeconds = nowEpochSeconds).eligibleForConfirmAll
    }
}
