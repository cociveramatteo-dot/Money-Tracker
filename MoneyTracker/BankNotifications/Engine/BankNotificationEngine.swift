import Foundation

/// Motore puro condiviso iOS/Android per parsing notifiche bancarie (S-83a + S-83n).
/// Zero rete, zero DB, zero orologio implicito, zero `Double`.
nonisolated enum BankNotificationEngine {
    private static let inRules: [(BankMovementKind, [String])] = [
        (.transferIn, ["ricevuto un bonifico", "bonifico ricevuto", "bonifico in entrata", "accredito", "accreditat", "a tuo favore", "received", "credited", "money in"]),
        (.topUp, ["ricarica ricevuta", "ricarica di", "ricarica completata", "ricarica conto", "top-up of", "top up of", "topped up", "added money"]),
        (.incomeOther, ["stipendio", "pensione", "hai ricevuto", "ti ha inviato", "you received", "sent you"]),
        (.refund, ["storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit"])
    ]

    private static let outRules: [(BankMovementKind, [String])] = [
        (.transferOut, ["giroconto", "ordine di bonifico", "bonifico disposto", "disposto", "bonifico inviato", "hai inviato", "you sent", "transfer sent"]),
        (.withdrawal, ["prelievo", "prelevat", "atm", "bancomat", "withdrawal", "cash withdrawal"]),
        (.directDebit, ["addebito diretto", "sdd", "domiciliazione", "direct debit"]),
        (.cardPayment, ["pagamento", "pagato", "acquisto", "autorizzat", "utilizzo carta", "speso", "spesa di", "addebit", "you spent", "you paid", "payment", "purchase", "card transaction"])
    ]

    private static let preauthMerchantTokens = [
        "eni", "q8", "tamoil", "esso", "ip ", "agip", "carburant", "distribut", "self",
        "hotel", "albergo", "autonoleggio", "rent", "hertz", "avis", "europcar", "noleggio"
    ]
    private static let preauthTextTokens = [
        "preautorizz", "pre-autorizz", "blocco", "bloccat", "hold", "pending"
    ]
    private static let paymentVerb = try! NSRegularExpression(pattern: #"\b(?:paid|spent)\b"#)

    private static let amountUpdateTokens = ["aggiornat", "updated", "importo definitivo", "final amount"]

    private static let last4Regex = try! NSRegularExpression(
        pattern: "(?:\\*{2,}|xx|•{2,}|…|\\*|carta\\s*\\*?|card\\s*\\*?|c/c\\s*n\\.?\\s*(?:xx)?|conto\\s*\\*?|ending\\s*(?:in\\s*)?|terminante\\s+con\\s*|finale\\s*)(\\d{3,4})(?!\\d)",
        options: .caseInsensitive
    )
    private static let merchantRegex = try! NSRegularExpression(
        pattern: "(?:\\b(?:presso|per:|a favore di|verso|beneficiario|ben\\.|ordinante|at|from|to|per|da)\\s+|(?:€|eur|usd|gbp|chf)\\s+a\\s+)([^\\n]+)",
        options: .caseInsensitive
    )
    private static let merchantAfterAmountRegex = try! NSRegularExpression(
        pattern: #"\d(?:[ \t]*(?:€|EUR|eur|euro))[ \t]+([A-Z][A-Z&'.\- ]{2,}[A-Z])[ \t]*$"#,
        options: [.anchorsMatchLines]
    )
    private static let dateTimeRegex = try! NSRegularExpression(
        pattern: "\\b(\\d{1,2})[/.](\\d{1,2})[/.](\\d{2,4})\\s*[, ]*\\s*(?:alle\\s*(?:ore\\s*)?)?(\\d{1,2})[:.](\\d{2})\\b"
    )
    private static let timeOnlyRegex = try! NSRegularExpression(
        pattern: "(?:alle\\s*(?:ore\\s*)?|ore\\s+)(\\d{1,2})[:.](\\d{2})\\b",
        options: .caseInsensitive
    )
    private static let instrumentOnlyTitle = try! NSRegularExpression(
        pattern: #"^(?:conto|carta|account|card|iban)[ \t]*[:.]*[ \t]*(?:[*.•x… ]*\d)"#, options: .caseInsensitive
    )
    private static let merchantStops: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: "\\b\\d{1,2}[/.]\\d{1,2}(?:[/.]\\d{2,4})?\\b"),
        try! NSRegularExpression(pattern: "\\b\\d{1,2}[:.]\\d{2}\\b"),
        try! NSRegularExpression(pattern: "[;|]|\\.\\s"),
        try! NSRegularExpression(pattern: #"(?:\b(?:carta|card)\s*)?\[card\]|\bIBAN\s*:"#, options: .caseInsensitive),
        try! NSRegularExpression(pattern: "\\b(?:per info|info|alle|saldo|disponibile|plafond|riferimento(?: operazione)?|id operazione|transaction id|trn|cro|end[- ]to[- ]end (?:id|reference)|codice (?:operazione|autorizzazione)|commissione|reference|has been (?:successfully )?processed|(?:available )?balance)\\b", options: .caseInsensitive)
    ]

    private static let waitingPattern = try! NSRegularExpression(
        pattern: #"\b(?:pre[- ]?autorizzazione|importo bloccat[oa]|in attesa di contabilizzazione|pre[- ]?authorisation|pre[- ]?authorization|pending card payment|authorization hold)\b"#
    )
    private static let releasedPattern = try! NSRegularExpression(
        pattern: #"\b(?:pre[- ]?autorizzazione (?:e stata )?(?:rilasciata|sbloccata|revocata|annullata|scaduta)|rilascio (?:della )?pre[- ]?autorizzazione|(?:pre[- ]?authori[sz]ation|authorization hold) (?:was )?(?:released|expired|reversed))\b"#
    )
    private static let settlementPattern = try! NSRegularExpression(
        pattern: #"\b(?:importo (?:definitivo|contabilizzato)|addebito contabilizzato|pagamento contabilizzato|final amount|posted amount|payment posted)\b"#
    )

    static func loadBundledProfiles() -> [BankProfile] {
        guard let url = Bundle.main.url(forResource: "bank-profiles-v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(BankProfilesFile.self, from: data) else {
            return []
        }
        return file.profiles
    }

    static func parse(
        envelope: BankNotificationEnvelope,
        profiles: [BankProfile] = [],
        userRules: [UserBankRule] = [],
        merchantMemory: [MerchantMemoryRule] = [],
        appCurrency: String = "EUR",
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0)!,
        ignoredSignatures: Set<String> = [],
        lexicon: BankLexicon = .shared,
        learnedFormats: [BankFormatCandidate] = []
    ) -> BankParseResult {
        let working = BankTextNormalizer.normalizeWorkingText(
            title: envelope.title,
            subtitle: envelope.subtitle,
            body: envelope.body
        )
        let folded = BankTextNormalizer.foldForMatch(working)
        let foldedTitle = BankTextNormalizer.foldForMatch(
            BankTextNormalizer.normalizeWorkingText(title: envelope.title, subtitle: "", body: "")
        )
        let foldedBody = BankTextNormalizer.foldForMatch(
            BankTextNormalizer.normalizeWorkingText(title: "", subtitle: envelope.subtitle, body: envelope.body)
        )

        if BankNotificationClassifier.isSecurity(folded, lexicon: lexicon) {
            return BankParseResult(outcome: .drop, messageClass: .security)
        }
        let reference = BankFingerprint.operationHash(folded, envelope: envelope)
        let explicitSettlement = settlementPattern.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) != nil
        let awaitsSettlement = !explicitSettlement && waitingPattern.firstMatch(
            in: folded, range: NSRange(folded.startIndex..., in: folded)
        ) != nil
        let releasesAuthorization = releasedPattern.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) != nil
        if releasesAuthorization && !explicitSettlement && !BankNoiseFilter.containsAuthenticationCode(folded) {
            let instrument = extractInstrument(text: working, afterAnchor: nil)
            return BankParseResult(outcome: .drop, last4: instrument.last4, releasesAuthorization: true,
                                   operationHash: instrument.ambiguous ? nil : reference)
        }

        // 1. Classificazione (§25.2): sicurezza, rifiuti, richieste, «ignora», scarti, poi movimenti.
        let matchedProfile = matchProfile(
            envelope: envelope,
            foldedTitle: foldedTitle,
            foldedBody: foldedBody,
            profiles: profiles
        )
        let matchedRule = userRules.first { rule in
            rule.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
            folded.contains(BankTextNormalizer.foldForMatch(rule.containsKeyword))
        }
        let signature = BankNotificationClassifier.ignoreSignature(envelope: envelope)
        var amountOutcome = BankAmountParser.extract(
            normalizedText: working,
            afterAnchor: matchedProfile?.amount?.after
        )
        let hasAmount = amountOutcome != .none
        let hasMovementWord = BankNoiseFilter.movementKeywords.contains(where: { folded.contains($0) }) ||
            lexicon.movementKinds.contains(where: { folded.contains($0.term) }) ||
            lexicon.contains("fee", in: folded) || lexicon.contains("interest", in: folded) ||
            BankTransferDraft.signals(in: working).explicit || hasPaymentVerb(folded)
        var messageClass = BankNotificationClassifier.classify(
            folded: folded,
            hasAmount: hasAmount,
            hasMovementWord: hasMovementWord,
            learnedIgnore: signature.map(ignoredSignatures.contains) ?? false,
            lexicon: lexicon
        )
        let isWallet = BankAccountDirectory.isWalletSource(envelope.sourceId, channel: envelope.channel)
        if messageClass == .unknown, !lexicon.contains("document", in: folded),
           matchedProfile != nil || matchedRule != nil || isWallet { messageClass = .movement }
        switch messageClass {
        case .security:
            return BankParseResult(outcome: .drop, messageClass: .security)
        case .declined, .request, .reminder, .balance, .document, .marketing, .noise, .learnedIgnore:
            return BankParseResult(outcome: .drop, messageClass: messageClass, ignoreSignature: signature)
        case .internal, .unknown:
            return BankParseResult(
                outcome: .teach,
                eventAtEpochSeconds: envelope.postedAtEpochSeconds,
                maskedTextForTeach: BankTextNormalizer.maskForTeach(working),
                messageClass: messageClass,
                ignoreSignature: signature
            )
        case .status, .movement:
            break
        }
        let declaredPending = messageClass == .status

        let titleKey = BankNotificationClassifier.titleKey(envelope)
        let candidates = learnedFormats.compactMap { candidate -> (BankFormatCandidate, BankParsedAmount)? in
            guard matchedProfile == nil, !candidate.amountDisabled, candidate.titleKey == titleKey,
                  let amount = candidate.spec.amount(in: working) else { return nil }
            return (candidate, amount)
        }
        var template: BankFormatCandidate?
        if amountOutcome == .none, let first = candidates.first {
            if candidates.allSatisfy({ $0.1 == first.1 }) {
                amountOutcome = .found(first.1)
                template = first.0
            } else {
                amountOutcome = .ambiguous
            }
        }

        // L'aggiornamento deve riportare la coppia precedente/nuovo nella stessa valuta.
        let update = amountUpdateTokens.contains(where: { folded.contains($0) }) ? updatedAmounts(in: working) : nil
        if let update { amountOutcome = .found(update.new) }
        var parsedAmount: BankParsedAmount?
        switch amountOutcome {
        case .found(let amt):
            parsedAmount = amt
        case .invalidValue:
            return BankParseResult(
                outcome: .teach,
                eventAtEpochSeconds: envelope.postedAtEpochSeconds,
                maskedTextForTeach: BankTextNormalizer.maskForTeach(working),
                messageClass: .unknown,
                ignoreSignature: signature
            )
        case .none, .ambiguous:
            parsedAmount = nil
        }

        // 3. Direzione & Tipo
        var (direction, kind) = resolveDirectionAndKind(
            foldedTitle: foldedTitle,
            foldedBody: foldedBody,
            explicitSign: parsedAmount?.explicitSign ?? 0,
            profile: matchedProfile,
            rule: matchedRule,
            lexicon: lexicon
        )
        if direction == .unknown, let template,
           let learnedDirection = BankMovementDirection(rawValue: template.spec.direction) {
            direction = learnedDirection
            kind = BankMovementKind(rawValue: template.spec.kind) ?? .unknown
        }
        // Commissioni: l'importo della commissione è il movimento stesso.
        if kind == .fee, parsedAmount == nil, amountOutcome == .none,
           case .found(let fee) = BankAmountParser.extract(normalizedText: working, feeIsMovement: true) {
            parsedAmount = fee
        }
        let amountAmbiguous = parsedAmount == nil && amountOutcome == .ambiguous

        // 6. Last4
        let instrument = extractInstrument(text: working, afterAnchor: matchedProfile?.last4?.after)
        let last4 = instrument.last4
        let operationHash = instrument.ambiguous ? nil : reference

        // 7. Merchant + Cleaner + S-83n Merchant Memory
        let merchantText = update?.merchantText ?? working
        let rawMerchant = extractMerchant(text: merchantText, profile: matchedProfile) ??
            revolutMerchantTitle(envelope, hasPayment: hasPaymentVerb(folded) || update != nil)
        let cleaned = rawMerchant.map(BankMerchantNameCleaner.clean).flatMap { $0.isEmpty ? nil : $0 }
        let mKey = cleaned.flatMap(BankMerchantNameCleaner.memoryKey)
        let memRule = mKey.flatMap { key in merchantMemory.first { $0.merchantKey == key } }

        let displayName: String
        if let memRule {
            displayName = memRule.customName
        } else if let cleaned {
            let title = BankNotificationClassifier.shortTitle(raw: rawMerchant, cleaned: cleaned)
            displayName = (kind == .refund) ? "Storno · \(title)" : title
        } else {
            displayName = fallbackDisplayName(kind: kind, sourceLabel: envelope.sourceLabel)
        }

        // 8. Data evento
        let eventAt = extractEventTimestamp(text: working, postedAt: envelope.postedAtEpochSeconds, timeZone: timeZone)

        let role: BankCounterpartyRole? = cleaned == nil ? nil : {
            switch kind {
            case .transferOut: return .payee
            case .transferIn, .incomeOther: return .payer
            default: return .merchant
            }
        }()
        let pending = awaitsSettlement || declaredPending

        guard let parsedAmount else {
            guard direction != .unknown || matchedProfile != nil || pending || hasMovementWord else {
                return BankParseResult(
                    outcome: .teach,
                    eventAtEpochSeconds: envelope.postedAtEpochSeconds,
                    maskedTextForTeach: BankTextNormalizer.maskForTeach(working),
                    messageClass: .unknown,
                    ignoreSignature: signature
                )
            }
            return BankParseResult(
                outcome: .incomplete,
                direction: direction,
                kind: kind,
                last4: last4,
                rawMerchant: rawMerchant,
                cleanedMerchant: cleaned,
                merchantKey: mKey,
                displayName: displayName,
                memoryAppliedName: memRule?.customName,
                memoryAppliedCategory: memRule?.categoryName,
                ruleAppliedCategory: matchedRule?.categoryName,
                eventAtEpochSeconds: eventAt,
                preauthSuspect: awaitsSettlement,
                matchedProfileId: matchedProfile?.id,
                awaitsSettlement: pending,
                explicitSettlement: explicitSettlement,
                operationHash: operationHash,
                messageClass: messageClass,
                ignoreSignature: signature,
                amountAmbiguous: amountAmbiguous,
                counterpartyRole: role
            )
        }

        // 9. Preauth & Amount update
        let foldedMerchant = BankTextNormalizer.foldForMatch(cleaned ?? "")
        let preauth = awaitsSettlement || (!explicitSettlement && kind == .cardPayment && (
            preauthMerchantTokens.contains(where: { foldedMerchant.contains($0) }) ||
            preauthTextTokens.contains(where: { folded.contains($0) })
        ))
        let isAmountUpdate = amountUpdateTokens.contains(where: { folded.contains($0) })

        // 10. Fingerprint
        let fp = BankFingerprint.compute(
            channel: envelope.channel,
            sourceId: envelope.sourceId,
            direction: direction,
            amountCents: parsedAmount.cents,
            currency: parsedAmount.currency,
            last4: last4,
            normalizedMerchant: mKey ?? "",
            eventAtEpochSeconds: eventAt
        )

        // 11. Valuta estera -> incomplete (§8.6)
        let isForeign = parsedAmount.currency.caseInsensitiveCompare(appCurrency) != .orderedSame
        let outcome: BankParseOutcome = isForeign || direction == .unknown || pending || update != nil ? .incomplete : .draft
        let foreignNotice = isForeign ? "\(parsedAmount.value) \(parsedAmount.currency)" : nil

        return BankParseResult(
            outcome: outcome,
            direction: direction,
            kind: kind,
            amount: parsedAmount,
            last4: last4,
            rawMerchant: rawMerchant,
            cleanedMerchant: cleaned,
            merchantKey: mKey,
            displayName: displayName,
            memoryAppliedName: memRule?.customName,
            memoryAppliedCategory: memRule?.categoryName,
            ruleAppliedCategory: matchedRule?.categoryName,
            eventAtEpochSeconds: eventAt,
            preauthSuspect: preauth,
            isAmountUpdate: isAmountUpdate,
            matchedProfileId: matchedProfile?.id,
            fingerprint: fp,
            foreignCurrencyNotice: foreignNotice,
            awaitsSettlement: pending,
            explicitSettlement: explicitSettlement,
            operationHash: operationHash,
            messageClass: messageClass,
            ignoreSignature: signature,
            counterpartyRole: role,
            templateId: template?.id,
            templateProvisional: template?.consolidated == false,
            amountFromTemplate: template != nil,
            previousAmountCents: update?.previous.cents
        )
    }

    private static let amountUpdateRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(?:from|da)\b([^\n]+?)\b(?:to|a)\b([^\n]+)"#
    )

    private static func updatedAmounts(in text: String) -> (previous: BankParsedAmount, new: BankParsedAmount, merchantText: String)? {
        guard let match = amountUpdateRegex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let oldRange = Range(match.range(at: 1), in: text),
              let newRange = Range(match.range(at: 2), in: text),
              let range = Range(match.range, in: text),
              case .found(let previous) = BankAmountParser.extract(normalizedText: String(text[oldRange])),
              case .found(let new) = BankAmountParser.extract(normalizedText: String(text[newRange])),
              previous.currency == new.currency else { return nil }
        return (previous, new, String(text[..<range.lowerBound]) + " " + text[newRange])
    }

    /// «Payment updated from 1 € to 4 €»: vale l'importo dopo «to/a», se è uno solo.
    private static func updatedAmount(in working: String) -> BankParsedAmount? {
        let ns = working as NSString
        guard let m = amountUpdateRegex.firstMatch(in: working, range: NSRange(location: 0, length: ns.length)),
              case .found(let amount) = BankAmountParser.extract(normalizedText: ns.substring(with: m.range(at: 1)))
        else { return nil }
        return amount
    }

    static func findCrossSourceDuplicate(
        candidate: DraftSnapshotForDedup,
        existingPending: [DraftSnapshotForDedup]
    ) -> String? {
        for other in existingPending {
            if other.id == candidate.id { continue }
            if other.sourceId.caseInsensitiveCompare(candidate.sourceId) == .orderedSame { continue }
            if other.direction != candidate.direction { continue }
            if other.amountCents != candidate.amountCents { continue }
            if other.currency.caseInsensitiveCompare(candidate.currency) != .orderedSame { continue }
            if let l1 = candidate.last4, let l2 = other.last4, l1 != l2 { continue }
            let isWalletPair = candidate.channel == .iosWallet || other.channel == .iosWallet
            let window: Int64 = isWalletPair ? 6 * 3600 : 30 * 60
            if abs(candidate.eventAtEpochSeconds - other.eventAtEpochSeconds) <= window {
                return other.id
            }
        }
        return nil
    }

    static func findExistingTransactionMatches(
        direction: BankMovementDirection,
        amountCents: Int64,
        eventAtEpochSeconds: Int64,
        accountId: String?,
        cleanedMerchant: String?,
        transactions: [ExistingTxForDedup]
    ) -> [ExistingTxForDedup] {
        let merchTokens = Set(
            BankTextNormalizer.foldForMatch(cleanedMerchant ?? "")
                .split(separator: " ").map(String.init).filter { $0.count >= 3 }
        )
        let matching = transactions.filter { tx in
            if tx.isTransfer { return false }
            if tx.direction != direction { return false }
            if tx.amountCents != amountCents { return false }
            if let a1 = accountId, let a2 = tx.accountId, a1 != a2 { return false }
            let maxDays: Int64 = tx.isDone ? 2 : 7
            return abs(tx.dateEpochSeconds - eventAtEpochSeconds) <= maxDays * 86_400
        }
        return Array(matching.sorted { lhs, rhs in
            let dL = abs(lhs.dateEpochSeconds - eventAtEpochSeconds) / 86_400
            let dR = abs(rhs.dateEpochSeconds - eventAtEpochSeconds) / 86_400
            if dL != dR { return dL < dR }
            let tL = Set(BankTextNormalizer.foldForMatch(BankMerchantNameCleaner.clean(lhs.name)).split(separator: " ").map(String.init).filter { $0.count >= 3 })
            let tR = Set(BankTextNormalizer.foldForMatch(BankMerchantNameCleaner.clean(rhs.name)).split(separator: " ").map(String.init).filter { $0.count >= 3 })
            return merchTokens.intersection(tL).count > merchTokens.intersection(tR).count
        }.prefix(3))
    }

    // MARK: - Internals

    private static func matchProfile(
        envelope: BankNotificationEnvelope,
        foldedTitle: String,
        foldedBody: String,
        profiles: [BankProfile]
    ) -> BankProfile? {
        let src = BankTextNormalizer.foldForMatch(envelope.sourceId)
        let lbl = BankTextNormalizer.foldForMatch(envelope.sourceLabel)
        return profiles.first { p in
            let sourceOk = p.sources.androidPackages.contains(where: { BankTextNormalizer.foldForMatch($0) == src }) ||
                p.sources.iosAppNames.contains(where: {
                    let f = BankTextNormalizer.foldForMatch($0)
                    return f == src || f == lbl
                })
            guard sourceOk else { return false }
            let titleOk = (p.match.titleContainsAll ?? []).allSatisfy { foldedTitle.contains(BankTextNormalizer.foldForMatch($0)) }
            let bodyOk = (p.match.bodyContainsAll ?? []).allSatisfy { foldedBody.contains(BankTextNormalizer.foldForMatch($0)) }
            return titleOk && bodyOk
        }
    }

    private static func revolutMerchantTitle(_ envelope: BankNotificationEnvelope, hasPayment: Bool) -> String? {
        let source = BankTextNormalizer.foldForMatch(envelope.sourceId)
        let title = envelope.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasPayment, source == "revolut" || source == "com.revolut.revolut",
              !title.isEmpty, title.count <= 80,
              BankTextNormalizer.foldForMatch(title) != "revolut",
              !BankAccountDirectory.containsSensitiveIdentifier(title) else { return nil }
        return BankTextNormalizer.maskForTeach(title)
    }

    private static func hasPaymentVerb(_ folded: String) -> Bool {
        paymentVerb.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) != nil
    }

    private static func resolveDirectionAndKind(
        foldedTitle: String,
        foldedBody: String,
        explicitSign: Int,
        profile: BankProfile?,
        rule: UserBankRule?,
        lexicon: BankLexicon
    ) -> (BankMovementDirection, BankMovementKind) {
        if let profile { return (profile.direction, profile.kind) }
        if let rule { return (rule.direction, rule.kind) }

        let combined = "\(foldedTitle)\n\(foldedBody)"
        let inMatch = inRules.first { _, words in words.contains { combined.contains($0) } }?.0 ??
            lexicon.movementKinds.first { $0.incoming && combined.contains($0.term) }?.kind
        let outMatch = outRules.first { _, words in words.contains { combined.contains($0) } }?.0 ??
            lexicon.movementKinds.first { !$0.incoming && combined.contains($0.term) }?.kind ??
            (hasPaymentVerb(combined) ? .cardPayment : nil)

        // Interessi e commissioni (§26.3): solo se nessun altro verbo indica un movimento diverso.
        let outIsGenericDebit = outMatch == nil || (outMatch == .cardPayment &&
            !outRules.last!.1.contains { $0 != "addebit" && combined.contains($0) } &&
            !lexicon.movementKinds.contains { !$0.incoming && combined.contains($0.term) })
        if explicitSign <= 0, lexicon.contains("fee", in: combined), inMatch == nil, outIsGenericDebit {
            return (.out, .fee)
        }
        if explicitSign >= 0, lexicon.contains("interest", in: combined), outIsGenericDebit {
            return (.in, .interest)
        }

        if explicitSign > 0 { return (.in, inMatch ?? .incomeOther) }
        if explicitSign < 0 { return (.out, outMatch ?? .cardPayment) }

        let titleIn = inRules.first { _, words in words.contains { foldedTitle.contains($0) } }?.0
        let titleOut = outRules.first { _, words in words.contains { foldedTitle.contains($0) } }?.0
        if let titleIn, titleOut == nil, outMatch == nil { return (.in, titleIn) }
        if let titleOut, titleIn == nil, inMatch == nil { return (.out, titleOut) }

        if inMatch != nil && outMatch != nil { return (.unknown, .unknown) }
        if let inMatch { return (.in, inMatch) }
        if let outMatch { return (.out, outMatch) }
        return (.unknown, .unknown)
    }

    private static func extractInstrument(text: String, afterAnchor: String?) -> (last4: String?, ambiguous: Bool) {
        let ns = text as NSString
        let matches = last4Regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        let distinct = Set(matches.map { ns.substring(with: $0.range(at: 1)) })
        guard distinct.count == 1, let last4 = distinct.first else { return (nil, distinct.count > 1) }
        let target: String
        if let anchor = afterAnchor, !anchor.isEmpty {
            let folded = BankTextNormalizer.foldForMatch(text)
            if let r = folded.range(of: BankTextNormalizer.foldForMatch(anchor)) {
                let offset = folded.distance(from: folded.startIndex, to: r.lowerBound)
                target = offset < text.count ? String(text[text.index(text.startIndex, offsetBy: offset)...]) : text
            } else {
                target = text
            }
        } else {
            target = text
        }
        let recognized = last4Regex.firstMatch(in: target, range: NSRange(target.startIndex..., in: target)) != nil
        return (recognized ? last4 : nil, false)
    }

    private static func extractMerchant(text: String, profile: BankProfile?) -> String? {
        if let anchor = profile?.merchant?.after, !anchor.isEmpty {
            let folded = BankTextNormalizer.foldForMatch(text)
            let foldedAnchor = BankTextNormalizer.foldForMatch(anchor)
            if let r = folded.range(of: foldedAnchor) {
                let offset = folded.distance(from: folded.startIndex, to: r.upperBound)
                if offset < text.count {
                    let tail = String(text[text.index(text.startIndex, offsetBy: offset)...])
                        .trimmingCharacters(in: .whitespaces)
                    return trimMerchantTail(tail, extraUntil: profile?.merchant?.until ?? [])
                }
            }
        }
        let ns = text as NSString
        guard let m = merchantRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            // «Addebito SDD 45,00 € ENEL ENERGIA»: nome in maiuscolo subito dopo l'importo, in fondo alla riga.
            guard let tail = merchantAfterAmountRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
            else { return nil }
            return trimMerchantTail(ns.substring(with: tail.range(at: 1)), extraUntil: [])
        }
        return trimMerchantTail(ns.substring(with: m.range(at: 1)), extraUntil: [])
    }

    private static func trimMerchantTail(_ rawTail: String, extraUntil: [String]) -> String? {
        let ns = rawTail as NSString
        var cut = rawTail.rangeOfCharacter(from: .newlines).map { NSRange($0, in: rawTail).location } ?? ns.length
        let full = NSRange(location: 0, length: ns.length)
        for rx in merchantStops {
            if let m = rx.firstMatch(in: rawTail, range: full), m.range.location < cut {
                cut = m.range.location
            }
        }
        let folded = BankTextNormalizer.foldForMatch(rawTail)
        for u in extraUntil where u != "<date>" && u != "<time>" && u != "<eol>" {
            if let r = folded.range(of: BankTextNormalizer.foldForMatch(u)) {
                let off = folded.distance(from: folded.startIndex, to: r.lowerBound)
                if off < cut { cut = off }
            }
        }
        let sub = ns.substring(with: NSRange(location: 0, length: cut))
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:|–—"))
        guard !sub.isEmpty,
              instrumentOnlyTitle.firstMatch(in: sub, range: NSRange(sub.startIndex..., in: sub)) == nil else { return nil }
        return sub
    }

    private static func extractEventTimestamp(text: String, postedAt: Int64, timeZone: TimeZone) -> Int64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        if let m = dateTimeRegex.firstMatch(in: text, range: full),
           let d = Int(ns.substring(with: m.range(at: 1))),
           let mo = Int(ns.substring(with: m.range(at: 2))),
           let yRaw = Int(ns.substring(with: m.range(at: 3))),
           let hh = Int(ns.substring(with: m.range(at: 4))),
           let mm = Int(ns.substring(with: m.range(at: 5))) {
            let year = yRaw < 100 ? 2000 + yRaw : yRaw
            var comps = DateComponents(year: year, month: mo, day: d, hour: hh, minute: mm)
            comps.timeZone = timeZone
            if let date = cal.date(from: comps) {
                let candidate = Int64(date.timeIntervalSince1970)
                if candidate >= postedAt - 3 * 86_400 && candidate <= postedAt + 300 {
                    return candidate
                }
            }
        }
        if let m = timeOnlyRegex.firstMatch(in: text, range: full),
           let hh = Int(ns.substring(with: m.range(at: 1))),
           let mm = Int(ns.substring(with: m.range(at: 2))),
           (0...23).contains(hh), (0...59).contains(mm) {
            let postedDate = Date(timeIntervalSince1970: TimeInterval(postedAt))
            var comps = cal.dateComponents([.year, .month, .day], from: postedDate)
            comps.hour = hh
            comps.minute = mm
            comps.timeZone = timeZone
            if let date = cal.date(from: comps) {
                let candidate = Int64(date.timeIntervalSince1970)
                if candidate >= postedAt - 12 * 3600 && candidate <= postedAt + 300 {
                    return candidate
                }
            }
        }
        return postedAt
    }

    private static func fallbackDisplayName(kind: BankMovementKind, sourceLabel: String) -> String {
        let base: String
        switch kind {
        case .cardPayment: base = "Pagamento con carta"
        case .transferIn: base = "Bonifico ricevuto"
        case .transferOut: base = "Bonifico inviato"
        case .withdrawal: base = "Prelievo"
        case .refund: base = "Rimborso"
        case .fee: base = "Commissione"
        case .interest: base = "Interessi"
        default: base = "Movimento"
        }
        return sourceLabel.isEmpty ? base : "\(base) · \(sourceLabel)"
    }
}
