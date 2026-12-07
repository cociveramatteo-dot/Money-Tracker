package com.bucktrail.android.banknotif.engine

import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.math.abs

/**
 * Motore puro condiviso iOS/Android per parsing notifiche bancarie (S-83a + S-83n).
 * Zero rete, zero DB, zero orologio implicito, zero `Double`.
 */
object BankNotificationEngine {
    private val inRules: List<Pair<MovementKind, List<String>>> = listOf(
        MovementKind.TRANSFER_IN to listOf("ricevuto un bonifico", "bonifico ricevuto", "bonifico in entrata", "accredito", "accreditat", "a tuo favore", "received", "credited", "money in"),
        MovementKind.TOP_UP to listOf("ricarica ricevuta", "ricarica di", "ricarica completata", "ricarica conto", "top-up of", "top up of", "topped up", "added money"),
        MovementKind.INCOME_OTHER to listOf("stipendio", "pensione", "hai ricevuto", "ti ha inviato", "you received", "sent you"),
        MovementKind.REFUND to listOf("storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit")
    )

    private val outRules: List<Pair<MovementKind, List<String>>> = listOf(
        MovementKind.TRANSFER_OUT to listOf("giroconto", "ordine di bonifico", "bonifico disposto", "disposto", "bonifico inviato", "hai inviato", "you sent", "transfer sent"),
        MovementKind.WITHDRAWAL to listOf("prelievo", "prelevat", "atm", "bancomat", "withdrawal", "cash withdrawal"),
        MovementKind.DIRECT_DEBIT to listOf("addebito diretto", "sdd", "domiciliazione", "direct debit"),
        MovementKind.CARD_PAYMENT to listOf("pagamento", "pagato", "acquisto", "autorizzat", "utilizzo carta", "speso", "spesa di", "addebit", "you spent", "you paid", "payment", "purchase", "card transaction")
    )

    private val preauthMerchantTokens = listOf(
        "eni", "q8", "tamoil", "esso", "ip ", "agip", "carburant", "distribut", "self",
        "hotel", "albergo", "autonoleggio", "rent", "hertz", "avis", "europcar", "noleggio"
    )
    private val preauthTextTokens = listOf(
        "preautorizz", "pre-autorizz", "blocco", "bloccat", "hold", "pending"
    )
    private val paymentVerb = Regex("""\b(?:paid|spent)\b""")

    private val amountUpdateTokens = listOf("aggiornat", "updated", "importo definitivo", "final amount")

    private val last4Regex = Regex(
        """(?i)(?:\*{2,}|xx|•{2,}|…|\*|carta\s*\*?|card\s*\*?|c/c\s*n\.?\s*(?:xx)?|conto\s*\*?|ending\s*(?:in\s*)?|terminante\s+con\s*|finale\s*)(\d{3,4})(?!\d)"""
    )
    private val merchantRegex = Regex(
        """(?i)(?:\b(?:presso|per:|a favore di|verso|beneficiario|ben\.|ordinante|at|from|to|per|da)\s+|(?:€|eur|usd|gbp|chf)\s+a\s+)([^\n]+)"""
    )
    private val dateTimeRegex = Regex("""\b(\d{1,2})[/.](\d{1,2})[/.](\d{2,4})\s*[, ]*\s*(?:alle\s*(?:ore\s*)?)?(\d{1,2})[:.](\d{2})\b""")
    private val timeOnlyRegex = Regex("""(?i)(?:alle\s*(?:ore\s*)?|ore\s+)(\d{1,2})[:.](\d{2})\b""")

    private val waitingPattern = Regex(
        """\b(?:pre[- ]?autorizzazione|importo bloccat[oa]|in attesa di contabilizzazione|pre[- ]?authorisation|pre[- ]?authorization|pending card payment|authorization hold)\b"""
    )
    private val releasedPattern = Regex(
        """\b(?:pre[- ]?autorizzazione (?:e stata )?(?:rilasciata|sbloccata|revocata|annullata|scaduta)|rilascio (?:della )?pre[- ]?autorizzazione|(?:pre[- ]?authori[sz]ation|authorization hold) (?:was )?(?:released|expired|reversed))\b"""
    )
    private val settlementPattern = Regex(
        """\b(?:importo (?:definitivo|contabilizzato)|addebito contabilizzato|pagamento contabilizzato|final amount|posted amount|payment posted)\b"""
    )

    fun parse(
        envelope: NotificationEnvelope,
        profiles: List<BankProfile> = emptyList(),
        userRules: List<UserBankRule> = emptyList(),
        merchantMemory: List<MerchantMemoryRule> = emptyList(),
        appCurrency: String = "EUR",
        zone: ZoneId = ZoneId.of("UTC"),
        ignoredSignatures: Set<String> = emptySet(),
        lexicon: BankLexicon = BankLexicon.shared,
        learnedFormats: List<BankFormatCandidate> = emptyList(),
    ): ParseResult {
        val working = TextNormalizer.normalizeWorkingText(envelope.title, envelope.subtitle, envelope.body)
        val folded = TextNormalizer.foldForMatch(working)
        val foldedTitle = TextNormalizer.foldForMatch(TextNormalizer.normalizeWorkingText(envelope.title, "", ""))
        val foldedBody = TextNormalizer.foldForMatch(TextNormalizer.normalizeWorkingText("", envelope.subtitle, envelope.body))

        // 1. NoiseFilter SEMPRE per primo (§7.1)
        if (BankNotificationClassifier.isSecurity(folded, lexicon)) {
            return ParseResult(outcome = ParseOutcome.DROP, messageClass = MessageClass.SECURITY)
        }
        val reference = Fingerprint.operationHash(folded, envelope)
        val explicitSettlement = settlementPattern.containsMatchIn(folded)
        val awaitsSettlement = !explicitSettlement && waitingPattern.containsMatchIn(folded)
        val releasesAuthorization = releasedPattern.containsMatchIn(folded)
        if (releasesAuthorization && !explicitSettlement && !NoiseFilter.containsAuthenticationCode(folded)) {
            val instrument = extractInstrument(working, null)
            return ParseResult(outcome = ParseOutcome.DROP, last4 = instrument.last4,
                releasesAuthorization = true, operationHash = reference?.takeUnless { instrument.ambiguous })
        }

        // 1. Classificazione (§25.2): sicurezza, rifiuti, richieste, «ignora», scarti, poi movimenti.
        val matchedProfile = matchProfile(envelope, foldedTitle, foldedBody, profiles)
        val matchedRule = userRules.firstOrNull { rule ->
            rule.sourceId.equals(envelope.sourceId, ignoreCase = true) &&
                folded.contains(TextNormalizer.foldForMatch(rule.containsKeyword))
        }
        val signature = BankNotificationClassifier.ignoreSignature(envelope)
        var amountOutcome = AmountParser.extract(working, afterAnchor = matchedProfile?.amountAfter)
        val hasAmount = amountOutcome != AmountExtractionResult.None
        val hasMovementWord = NoiseFilter.movementKeywords.any { folded.contains(it) } ||
            lexicon.movementKinds.any { folded.contains(it.term) } ||
            lexicon.contains("fee", folded) || lexicon.contains("interest", folded) ||
            com.bucktrail.android.banknotif.BankTransferDraft.signals(working).first || paymentVerb.containsMatchIn(folded)
        var messageClass = BankNotificationClassifier.classify(
            folded = folded,
            hasAmount = hasAmount,
            hasMovementWord = hasMovementWord,
            learnedIgnore = signature != null && signature in ignoredSignatures,
            lexicon = lexicon,
        )
        val isWallet = com.bucktrail.android.banknotif.BankAccountIdentity.isWalletSource(envelope.sourceId, envelope.channel)
        if (messageClass == MessageClass.UNKNOWN && !lexicon.contains("document", folded) &&
            (matchedProfile != null || matchedRule != null || isWallet)) {
            messageClass = MessageClass.MOVEMENT
        }
        when (messageClass) {
            MessageClass.SECURITY -> return ParseResult(outcome = ParseOutcome.DROP, messageClass = MessageClass.SECURITY)
            MessageClass.DECLINED, MessageClass.REQUEST, MessageClass.REMINDER, MessageClass.BALANCE,
            MessageClass.DOCUMENT, MessageClass.MARKETING, MessageClass.NOISE, MessageClass.LEARNED_IGNORE ->
                return ParseResult(outcome = ParseOutcome.DROP, messageClass = messageClass, ignoreSignature = signature)
            MessageClass.INTERNAL, MessageClass.UNKNOWN -> return ParseResult(
                outcome = ParseOutcome.TEACH,
                eventAtEpochSeconds = envelope.postedAtEpochSeconds,
                maskedTextForTeach = TextNormalizer.maskForTeach(working),
                messageClass = messageClass,
                ignoreSignature = signature,
            )
            MessageClass.STATUS, MessageClass.MOVEMENT -> Unit
        }
        val declaredPending = messageClass == MessageClass.STATUS

        val titleKey = BankNotificationClassifier.titleKey(envelope)
        val candidates = learnedFormats.mapNotNull { candidate ->
            if (matchedProfile != null || candidate.amountDisabled || candidate.titleKey != titleKey) null
            else candidate.spec.amount(working)?.let { candidate to it }
        }
        var template: BankFormatCandidate? = null
        if (amountOutcome == AmountExtractionResult.None && candidates.isNotEmpty()) {
            val (candidate, amount) = candidates.first()
            if (candidates.all { it.second == amount }) {
                amountOutcome = AmountExtractionResult.Found(amount)
                template = candidate
            } else {
                amountOutcome = AmountExtractionResult.Ambiguous
            }
        }

        val update = if (amountUpdateTokens.any { folded.contains(it) }) updatedAmounts(working) else null
        if (update != null) amountOutcome = AmountExtractionResult.Found(update.new)
        var parsedAmount = when (val outcome = amountOutcome) {
            is AmountExtractionResult.Found -> outcome.amount
            AmountExtractionResult.InvalidValue -> {
                return ParseResult(
                    outcome = ParseOutcome.TEACH,
                    eventAtEpochSeconds = envelope.postedAtEpochSeconds,
                    maskedTextForTeach = TextNormalizer.maskForTeach(working),
                    messageClass = MessageClass.UNKNOWN,
                    ignoreSignature = signature,
                )
            }
            AmountExtractionResult.None, AmountExtractionResult.Ambiguous -> null
        }

        // 3. Direzione & Tipo
        val (genericDirection, genericKind) = resolveDirectionAndKind(
            foldedTitle = foldedTitle,
            foldedBody = foldedBody,
            explicitSign = parsedAmount?.explicitSign ?: 0,
            profile = matchedProfile,
            rule = matchedRule,
            lexicon = lexicon,
        )
        val learnedDirection = template?.spec?.direction?.let { raw ->
            MovementDirection.entries.firstOrNull { it.wireName == raw }
        }.takeIf { genericDirection == MovementDirection.UNKNOWN }
        val direction = learnedDirection ?: genericDirection
        val kind = if (learnedDirection == null) genericKind else MovementKind.entries.firstOrNull {
            it.wireName == template?.spec?.kind
        } ?: MovementKind.UNKNOWN
        // Commissioni: l'importo della commissione è il movimento stesso.
        if (kind == MovementKind.FEE && parsedAmount == null && amountOutcome == AmountExtractionResult.None) {
            (AmountParser.extract(working, feeIsMovement = true) as? AmountExtractionResult.Found)?.let {
                parsedAmount = it.amount
            }
        }
        val amountAmbiguous = parsedAmount == null && amountOutcome == AmountExtractionResult.Ambiguous

        // 6. Last4 (mai PAN >= 12 cifre)
        val instrument = extractInstrument(working, matchedProfile?.last4After)
        val last4 = instrument.last4
        val operationHash = reference?.takeUnless { instrument.ambiguous }

        // 7. Merchant + Cleaner + S-83n Merchant Memory
        val rawMerchant = extractMerchant(update?.merchantText ?: working, matchedProfile) ?:
            revolutMerchantTitle(envelope, paymentVerb.containsMatchIn(folded) || update != null)
        val cleaned = rawMerchant?.let { MerchantNameCleaner.clean(it) }?.takeIf { it.isNotBlank() }
        val mKey = cleaned?.let { MerchantNameCleaner.memoryKey(it) }
        val memRule = mKey?.let { key -> merchantMemory.firstOrNull { it.merchantKey == key } }

        val baseDisplayName = when {
            memRule != null -> memRule.customName
            cleaned != null -> BankNotificationClassifier.shortTitle(rawMerchant, cleaned).let { title ->
                if (kind == MovementKind.REFUND) "Storno · $title" else title
            }
            else -> fallbackDisplayName(kind, envelope.sourceLabel)
        }

        // 8. Event Date (§7.5)
        val eventAt = extractEventTimestamp(working, envelope.postedAtEpochSeconds, zone)

        val role = if (cleaned == null) null else when (kind) {
            MovementKind.TRANSFER_OUT -> CounterpartyRole.PAYEE
            MovementKind.TRANSFER_IN, MovementKind.INCOME_OTHER -> CounterpartyRole.PAYER
            else -> CounterpartyRole.MERCHANT
        }
        val pending = awaitsSettlement || declaredPending
        val amount = parsedAmount
        if (amount == null) {
            val hasMovement = direction != MovementDirection.UNKNOWN || matchedProfile != null || pending || hasMovementWord
            return if (hasMovement) {
                ParseResult(
                    outcome = ParseOutcome.INCOMPLETE,
                    direction = direction,
                    kind = kind,
                    last4 = last4,
                    rawMerchant = rawMerchant,
                    cleanedMerchant = cleaned,
                    merchantKey = mKey,
                    displayName = baseDisplayName,
                    memoryAppliedName = memRule?.customName,
                    memoryAppliedCategory = memRule?.categoryName,
                    ruleAppliedCategory = matchedRule?.categoryName,
                    eventAtEpochSeconds = eventAt,
                    preauthSuspect = awaitsSettlement,
                    matchedProfileId = matchedProfile?.id,
                    awaitsSettlement = pending,
                    explicitSettlement = explicitSettlement,
                    operationHash = operationHash,
                    messageClass = messageClass,
                    ignoreSignature = signature,
                    amountAmbiguous = amountAmbiguous,
                    counterpartyRole = role,
                )
            } else {
                ParseResult(
                    outcome = ParseOutcome.TEACH,
                    eventAtEpochSeconds = envelope.postedAtEpochSeconds,
                    maskedTextForTeach = TextNormalizer.maskForTeach(working),
                    messageClass = MessageClass.UNKNOWN,
                    ignoreSignature = signature,
                )
            }
        }

        // 9. Preauth & Amount update (§8.4)
        val foldedMerchant = TextNormalizer.foldForMatch(cleaned.orEmpty())
        val preauth = awaitsSettlement || (!explicitSettlement && kind == MovementKind.CARD_PAYMENT && (
            preauthMerchantTokens.any { foldedMerchant.contains(it) } ||
                preauthTextTokens.any { folded.contains(it) }
            ))
        val isAmountUpdate = amountUpdateTokens.any { folded.contains(it) }

        // 10. Fingerprint (§6.4)
        val fp = Fingerprint.compute(
            channel = envelope.channel,
            sourceId = envelope.sourceId,
            direction = direction,
            amountCents = amount.cents,
            currency = amount.currency,
            last4 = last4,
            normalizedMerchant = mKey.orEmpty(),
            eventAtEpochSeconds = eventAt
        )

        // 11. Foreign currency -> incomplete (§8.6)
        val isForeign = !amount.currency.equals(appCurrency, ignoreCase = true)
        val outcome = if (isForeign || direction == MovementDirection.UNKNOWN || pending || update != null) ParseOutcome.INCOMPLETE else ParseOutcome.DRAFT
        val foreignNotice = if (isForeign) "${amount.value.toPlainString()} ${amount.currency}" else null

        return ParseResult(
            outcome = outcome,
            direction = direction,
            kind = kind,
            amount = amount,
            last4 = last4,
            rawMerchant = rawMerchant,
            cleanedMerchant = cleaned,
            merchantKey = mKey,
            displayName = baseDisplayName,
            memoryAppliedName = memRule?.customName,
            memoryAppliedCategory = memRule?.categoryName,
            ruleAppliedCategory = matchedRule?.categoryName,
            eventAtEpochSeconds = eventAt,
            preauthSuspect = preauth,
            isAmountUpdate = isAmountUpdate,
            matchedProfileId = matchedProfile?.id,
            fingerprint = fp,
            foreignCurrencyNotice = foreignNotice,
            awaitsSettlement = pending,
            explicitSettlement = explicitSettlement,
            operationHash = operationHash,
            messageClass = messageClass,
            ignoreSignature = signature,
            counterpartyRole = role,
            templateId = template?.id,
            templateProvisional = template?.consolidated == false,
            amountFromTemplate = template != null,
            previousAmountCents = update?.previous?.cents,
        )
    }

    private val amountUpdateRegex = Regex("""(?i)\b(?:from|da)\b([^\n]+?)\b(?:to|a)\b([^\n]+)""")

    private data class AmountUpdate(val previous: ParsedAmount, val new: ParsedAmount, val merchantText: String)

    private fun updatedAmounts(text: String): AmountUpdate? {
        val match = amountUpdateRegex.find(text) ?: return null
        val previous = (AmountParser.extract(match.groupValues[1]) as? AmountExtractionResult.Found)?.amount ?: return null
        val new = (AmountParser.extract(match.groupValues[2]) as? AmountExtractionResult.Found)?.amount ?: return null
        if (previous.currency != new.currency) return null
        return AmountUpdate(previous, new, text.substring(0, match.range.first) + " " + match.groupValues[2])
    }

    /** Doppione tra sorgenti diverse in cassetta (§8.2). */
    fun findCrossSourceDuplicate(
        candidate: DraftSnapshotForDedup,
        existingPending: List<DraftSnapshotForDedup>
    ): String? {
        for (other in existingPending) {
            if (other.id == candidate.id) continue
            if (other.sourceId.equals(candidate.sourceId, ignoreCase = true)) continue
            if (other.direction != candidate.direction) continue
            if (other.amountCents != candidate.amountCents) continue
            if (!other.currency.equals(candidate.currency, ignoreCase = true)) continue
            if (candidate.last4 != null && other.last4 != null && candidate.last4 != other.last4) continue
            val isWalletPair = candidate.channel == NotificationChannel.IOS_WALLET ||
                other.channel == NotificationChannel.IOS_WALLET
            val windowSec = if (isWalletPair) 6L * 3600L else 30L * 60L
            if (abs(candidate.eventAtEpochSeconds - other.eventAtEpochSeconds) <= windowSec) {
                return other.id
            }
        }
        return null
    }

    /** Doppione con movimenti già presenti nel DB (§8.3). */
    fun findExistingTransactionMatches(
        direction: MovementDirection,
        amountCents: Long,
        eventAtEpochSeconds: Long,
        accountId: String?,
        cleanedMerchant: String?,
        transactions: List<ExistingTxForDedup>
    ): List<ExistingTxForDedup> {
        val merchTokens = TextNormalizer.foldForMatch(cleanedMerchant.orEmpty())
            .split(' ').filter { it.length >= 3 }.toSet()
        return transactions.filter { tx ->
            if (tx.isTransfer) return@filter false
            if (tx.direction != direction) return@filter false
            if (tx.amountCents != amountCents) return@filter false
            if (accountId != null && tx.accountId != null && tx.accountId != accountId) return@filter false
            val maxDays = if (tx.isDone) 2L else 7L
            abs(tx.dateEpochSeconds - eventAtEpochSeconds) <= maxDays * 86_400L
        }.sortedWith(
            compareBy<ExistingTxForDedup> { abs(it.dateEpochSeconds - eventAtEpochSeconds) / 86_400L }
                .thenByDescending { tx ->
                    val txTokens = TextNormalizer.foldForMatch(MerchantNameCleaner.clean(tx.name))
                        .split(' ').filter { it.length >= 3 }.toSet()
                    merchTokens.intersect(txTokens).size
                }
        ).take(3)
    }

    private fun revolutMerchantTitle(envelope: NotificationEnvelope, hasPayment: Boolean): String? {
        val source = TextNormalizer.foldForMatch(envelope.sourceId)
        val title = envelope.title.trim()
        if (!hasPayment || source !in setOf("revolut", "com.revolut.revolut") ||
            title.isEmpty() || title.length > 80 || TextNormalizer.foldForMatch(title) == "revolut" ||
            com.bucktrail.android.banknotif.BankAccountIdentity.containsSensitiveIdentifier(title)) return null
        return TextNormalizer.maskForTeach(title)
    }

    private fun matchProfile(
        envelope: NotificationEnvelope,
        foldedTitle: String,
        foldedBody: String,
        profiles: List<BankProfile>
    ): BankProfile? {
        val src = TextNormalizer.foldForMatch(envelope.sourceId)
        val lbl = TextNormalizer.foldForMatch(envelope.sourceLabel)
        return profiles.firstOrNull { p ->
            val sourceOk = p.androidPackages.any { TextNormalizer.foldForMatch(it) == src } ||
                p.iosAppNames.any { TextNormalizer.foldForMatch(it) == src || TextNormalizer.foldForMatch(it) == lbl }
            if (!sourceOk) return@firstOrNull false
            val titleOk = p.titleContainsAll.all { foldedTitle.contains(TextNormalizer.foldForMatch(it)) }
            val bodyOk = p.bodyContainsAll.all { foldedBody.contains(TextNormalizer.foldForMatch(it)) }
            titleOk && bodyOk
        }
    }

    private fun resolveDirectionAndKind(
        foldedTitle: String,
        foldedBody: String,
        explicitSign: Int,
        profile: BankProfile?,
        rule: UserBankRule?,
        lexicon: BankLexicon,
    ): Pair<MovementDirection, MovementKind> {
        if (profile != null) return profile.direction to profile.kind
        if (rule != null) return rule.direction to rule.kind

        val combined = "$foldedTitle\n$foldedBody"
        val inMatch = inRules.firstOrNull { (_, words) -> words.any { combined.contains(it) } }?.first
            ?: lexicon.movementKinds.firstOrNull { it.incoming && combined.contains(it.term) }?.kind
        val outMatch = outRules.firstOrNull { (_, words) -> words.any { combined.contains(it) } }?.first
            ?: lexicon.movementKinds.firstOrNull { !it.incoming && combined.contains(it.term) }?.kind ?:
            MovementKind.CARD_PAYMENT.takeIf { paymentVerb.containsMatchIn(combined) }

        // Interessi e commissioni (§26.3): solo se nessun altro verbo indica un movimento diverso.
        val outIsGenericDebit = outMatch == null || (outMatch == MovementKind.CARD_PAYMENT &&
            outRules.last().second.none { it != "addebit" && combined.contains(it) } &&
            lexicon.movementKinds.none { !it.incoming && combined.contains(it.term) })
        if (explicitSign <= 0 && lexicon.contains("fee", combined) && inMatch == null && outIsGenericDebit) {
            return MovementDirection.OUT to MovementKind.FEE
        }
        if (explicitSign >= 0 && lexicon.contains("interest", combined) && outIsGenericDebit) {
            return MovementDirection.IN to MovementKind.INTEREST
        }

        if (explicitSign > 0) return MovementDirection.IN to (inMatch ?: MovementKind.INCOME_OTHER)
        if (explicitSign < 0) return MovementDirection.OUT to (outMatch ?: MovementKind.CARD_PAYMENT)

        // Priorità al titolo se decide in modo univoco
        val titleIn = inRules.firstOrNull { (_, words) -> words.any { foldedTitle.contains(it) } }?.first
        val titleOut = outRules.firstOrNull { (_, words) -> words.any { foldedTitle.contains(it) } }?.first
        if (titleIn != null && titleOut == null && outMatch == null) return MovementDirection.IN to titleIn
        if (titleOut != null && titleIn == null && inMatch == null) return MovementDirection.OUT to titleOut

        return when {
            inMatch != null && outMatch != null -> MovementDirection.UNKNOWN to MovementKind.UNKNOWN
            inMatch != null -> MovementDirection.IN to inMatch
            outMatch != null -> MovementDirection.OUT to outMatch
            else -> MovementDirection.UNKNOWN to MovementKind.UNKNOWN
        }
    }

    private data class InstrumentEvidence(val last4: String?, val ambiguous: Boolean)

    private fun extractInstrument(text: String, afterAnchor: String?): InstrumentEvidence {
        val distinct = last4Regex.findAll(text).map { it.groupValues[1] }.toSet()
        val last4 = distinct.singleOrNull() ?: return InstrumentEvidence(null, distinct.size > 1)
        val target = if (!afterAnchor.isNullOrBlank()) {
            val idx = TextNormalizer.foldForMatch(text).indexOf(TextNormalizer.foldForMatch(afterAnchor))
            if (idx >= 0) text.substring(idx) else text
        } else text
        return InstrumentEvidence(last4.takeIf { last4Regex.containsMatchIn(target) }, false)
    }

    private fun extractMerchant(text: String, profile: BankProfile?): String? {
        if (profile?.merchantAfter != null) {
            val folded = TextNormalizer.foldForMatch(text)
            val anchor = TextNormalizer.foldForMatch(profile.merchantAfter)
            val idx = folded.indexOf(anchor)
            if (idx >= 0) {
                val tail = text.substring(minOf(idx + anchor.length, text.length)).trimStart()
                return trimMerchantTail(tail, profile.merchantUntil)
            }
        }
        val m = merchantRegex.find(text)
            // «Addebito SDD 45,00 € ENEL ENERGIA»: nome in maiuscolo subito dopo l'importo, in fondo alla riga.
            ?: return merchantAfterAmountRegex.find(text)?.let { trimMerchantTail(it.groupValues[1], emptyList()) }
        return trimMerchantTail(m.groupValues[1], emptyList())
    }

    private val merchantAfterAmountRegex = Regex(
        """(?m)\d(?:[ \t]*(?:€|EUR|eur|euro))[ \t]+([A-Z][A-Z&'.\- ]{2,}[A-Z])[ \t]*$"""
    )

    private val instrumentOnlyTitle = Regex(
        """^(?:conto|carta|account|card|iban)[ \t]*[:.]*[ \t]*(?:[*.•x… ]*\d)""", RegexOption.IGNORE_CASE,
    )

    private fun trimMerchantTail(rawTail: String, extraUntil: List<String>): String? {
        var cut = rawTail.indexOfFirst { it == '\n' }.takeIf { it >= 0 } ?: rawTail.length
        val stops = listOf(
            Regex("""\b\d{1,2}[/.]\d{1,2}(?:[/.]\d{2,4})?\b"""),
            Regex("""\b\d{1,2}[:.]\d{2}\b"""),
            Regex("""[;|]|\.\s"""),
            Regex("""(?i)(?:\b(?:carta|card)\s*)?\[card\]|\bIBAN\s*:"""),
            Regex("""(?i)\b(?:per info|info|alle|saldo|disponibile|plafond|riferimento(?: operazione)?|id operazione|transaction id|trn|cro|end[- ]to[- ]end (?:id|reference)|codice (?:operazione|autorizzazione)|commissione|reference|has been (?:successfully )?processed|(?:available )?balance)\b""")
        )
        for (rx in stops) {
            rx.find(rawTail)?.range?.first?.let { if (it < cut) cut = it }
        }
        for (u in extraUntil) {
            if (u == "<date>" || u == "<time>" || u == "<eol>") continue
            val idx = TextNormalizer.foldForMatch(rawTail).indexOf(TextNormalizer.foldForMatch(u))
            if (idx >= 0 && idx < cut) cut = idx
        }
        return rawTail.substring(0, cut).trim(' ', '.', ',', ';', ':', '|', '–', '—')
            .takeIf { it.isNotBlank() && !instrumentOnlyTitle.containsMatchIn(it) }
    }

    private fun extractEventTimestamp(text: String, postedAt: Long, zone: ZoneId): Long {
        val postedInstant = Instant.ofEpochSecond(postedAt)
        val dtMatch = dateTimeRegex.find(text)
        if (dtMatch != null) {
            val d = dtMatch.groupValues[1].toIntOrNull()
            val m = dtMatch.groupValues[2].toIntOrNull()
            val yRaw = dtMatch.groupValues[3].toIntOrNull()
            val hh = dtMatch.groupValues[4].toIntOrNull()
            val mm = dtMatch.groupValues[5].toIntOrNull()
            if (d != null && m != null && yRaw != null && hh != null && mm != null) {
                val year = if (yRaw < 100) 2000 + yRaw else yRaw
                val candidate = runCatching {
                    LocalDateTime.of(year, m, d, hh, mm).atZone(zone).toEpochSecond()
                }.getOrNull()
                if (candidate != null && candidate >= postedAt - 3L * 86_400L && candidate <= postedAt + 300L) {
                    return candidate
                }
            }
        }
        val tMatch = timeOnlyRegex.find(text)
        if (tMatch != null) {
            val hh = tMatch.groupValues[1].toIntOrNull()
            val mm = tMatch.groupValues[2].toIntOrNull()
            if (hh != null && mm != null && hh in 0..23 && mm in 0..59) {
                val date: LocalDate = postedInstant.atZone(zone).toLocalDate()
                val candidate = runCatching {
                    date.atTime(hh, mm).atZone(zone).toEpochSecond()
                }.getOrNull()
                if (candidate != null && candidate >= postedAt - 12L * 3600L && candidate <= postedAt + 300L) {
                    return candidate
                }
            }
        }
        return postedAt
    }

    private fun fallbackDisplayName(kind: MovementKind, sourceLabel: String): String {
        val base = when (kind) {
            MovementKind.CARD_PAYMENT -> "Pagamento con carta"
            MovementKind.TRANSFER_IN -> "Bonifico ricevuto"
            MovementKind.TRANSFER_OUT -> "Bonifico inviato"
            MovementKind.WITHDRAWAL -> "Prelievo"
            MovementKind.REFUND -> "Rimborso"
            MovementKind.FEE -> "Commissione"
            MovementKind.INTEREST -> "Interessi"
            else -> "Movimento"
        }
        return if (sourceLabel.isNotBlank()) "$base · $sourceLabel" else base
    }
}
