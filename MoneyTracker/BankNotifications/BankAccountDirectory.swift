import Foundation

nonisolated enum BankAccountIdentifierKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case card
    case account
    case walletCard
    case alias
    case sourceOnly

    var id: String { rawValue }

    func normalizedSuffix(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .card, .walletCard:
            let cleaned = trimmed.uppercased()
            return cleaned.range(of: #"^[0-9]{4}$"#, options: .regularExpression) == nil ? nil : cleaned
        case .account:
            let cleaned = trimmed.uppercased()
            return cleaned.range(of: #"^[A-Z0-9]{4}$"#, options: .regularExpression) == nil ? nil : cleaned
        case .alias:
            guard !trimmed.isEmpty, !BankAccountDirectory.containsSensitiveIdentifier(trimmed) else { return nil }
            var folded = BankTextNormalizer.foldForMatch(trimmed)
            while folded.contains("  ") { folded = folded.replacingOccurrences(of: "  ", with: " ") }
            let canonical = folded.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !canonical.isEmpty, canonical.count <= 40 else { return nil }
            return canonical
        case .sourceOnly:
            return trimmed.isEmpty ? "" : nil
        }
    }
}

nonisolated struct BankOwnedIdentifier: Codable, Hashable, Sendable {
    let kind: BankAccountIdentifierKind
    let suffix: String
}

nonisolated struct BankAccountEvidence: Codable, Equatable, Sendable {
    var local: [BankOwnedIdentifier] = []
    var debit: [BankOwnedIdentifier] = []
    var credit: [BankOwnedIdentifier] = []
    var counterparty: [BankOwnedIdentifier]? = nil
    var ambiguous = false
    var cardPayment = false
    var settlement = false

    enum Role: Sendable { case local, debit, credit }

    func identifiers(for role: Role) -> [BankOwnedIdentifier] {
        switch role {
        case .local: local
        case .debit: debit
        case .credit: credit
        }
    }

    /// The caller passes only an accepted financial notification. Full numbers are never retained.
    static func parse(
        _ text: String,
        kind: BankMovementKind,
        direction: BankMovementDirection,
        ownTransfer: Bool,
        instrumentHint: String? = nil,
        sourceId: String? = nil,
        channel: BankNotificationChannel? = nil
    ) -> Self {
        if BankAccountDirectory.isWalletSource(sourceId ?? "", channel: channel) {
            return parseWallet(text: text, instrumentHint: instrumentHint)
        }

        let text = BankTransferDraft.operationText(text)
        var evidence = Self()
        evidence.settlement = text.range(
            of: #"\b(?:(?:addebito|pagamento|saldo) (?:dell['’]?)?(?:estratto conto|saldo mensile) (?:della )?carta|addebito mensile (?:della )?carta|credit card statement (?:payment|settlement)|statement balance payment)\b"#,
            options: .regularExpression
        ) != nil
        let cardContext = text.range(of: #"\b(?:carta|card|bancomat)\b"#, options: .regularExpression) != nil
        let walletContext = text.range(of: #"\b(?:paypal|wallet|apple pay|google pay)\b"#, options: .regularExpression) != nil
        evidence.cardPayment = kind == .cardPayment && cardContext && !ownTransfer && !walletContext && !evidence.settlement

        let cardIDs = identifiers(in: text, pattern: cardPattern, kind: .card)
        if !ownTransfer, !evidence.settlement, !walletContext || text.range(
            of: #"\b(?:addebitat[oa] su|charged to) (?:la )?(?:carta|card)\b"#, options: .regularExpression
        ) != nil {
            switch kind {
            case .cardPayment, .withdrawal, .refund:
                evidence.local = cardIDs
            default:
                break
            }
        }

        var ownFrom = identifiers(in: text, pattern: ownFromPattern, kind: .account)
        if kind == .transferOut, direction == .out {
            ownFrom = unique(ownFrom + identifiers(in: text, pattern: accountBeforeTransfer, kind: .account))
        }
        let ownTo = identifiers(in: text, pattern: ownToPattern, kind: .account)
        if ownTransfer {
            evidence.debit = ownFrom
            evidence.credit = ownTo
        } else {
            if direction == .out { evidence.local = unique(evidence.local + ownFrom) }
            if direction == .in { evidence.local = unique(evidence.local + ownTo) }
            var cpIds: [BankOwnedIdentifier] = []
            if kind == .transferOut || kind == .transferIn {
                cpIds += identifiers(in: text, pattern: counterpartyAccountPattern, kind: .account)
            }
            if kind == .topUp {
                cpIds += identifiers(in: text, pattern: topUpSourceCardPattern, kind: .card)
            }
            let ownSet = Set(evidence.local)
            let filteredCp = unique(cpIds.filter { !ownSet.contains($0) })
            if !filteredCp.isEmpty {
                evidence.counterparty = filteredCp
            }
        }
        let instrumentUnclear = cardContext && cardIDs.isEmpty && text.range(
            of: cardPrefix + #"[ \t]*(?:[:#][ \t]*)?(?:\*|[x•…][x•…]|termina|ending|finale|(?:n\.?|numero|no\.?)\s+[0-9]|(?:[0-9][ -]?){4,}(?![0-9]|[,.][0-9]|[ \t]*(?:eur|usd|gbp|chf|cad|aud|jpy|€|\$|£)))"#, options: .regularExpression
        ) != nil
        let unscopedAccount = text.range(of: #"\b(?:iban|conto|account)[ \t]*(?:[:#]|[*.x•…][*.x•…]|[0-9])"#,
                                         options: .regularExpression) != nil
        evidence.ambiguous = instrumentUnclear || (unscopedAccount && evidence.cardPayment) ||
            (walletContext && !cardIDs.isEmpty && evidence.local.isEmpty)
        return evidence
    }

    private static func parseWallet(text: String, instrumentHint: String?) -> Self {
        var evidence = Self()
        evidence.cardPayment = true
        if let hint = instrumentHint?.trimmingCharacters(in: .whitespacesAndNewlines), !hint.isEmpty {
            if let identifier = BankAccountDirectory.walletIdentifier(from: hint) {
                evidence.local = [identifier]
            } else {
                evidence.ambiguous = BankAccountDirectory.containsSensitiveIdentifier(hint)
            }
            return evidence
        }
        let folded = BankTransferDraft.operationText(text)
        let walletIDs = identifiers(in: folded, pattern: walletMaskedPattern, kind: .walletCard)
        if walletIDs.count == 1 {
            evidence.local = walletIDs
        } else if walletIDs.count > 1 {
            evidence.ambiguous = true
        }
        return evidence
    }

    private static let maskedSuffix = #"[ \t]*(?:[:#][ \t]*)?(?:[*.x•…]+[ \t]*|(?:termina(?:nte)? (?:con|in|per)|finale|ending (?:in|with))[ \t]+)([a-z0-9]{4})(?![a-z0-9])"#
    private static let walletMaskedPattern = #"(?:[*•…x]{2,}[ \t]*)([0-9]{4})(?![0-9])"#
    private static let cardPrefix = #"\b(?:(?:carta|card|bancomat)(?: (?:di debito|di credito|virtuale|prepagata|debit|credit))?)"#
    private static let cardPattern = cardPrefix + maskedSuffix
    private static let ownFromPattern = #"\b(?:(?:(?:dal|da)|addebitat[oa] sul) (?:tuo|mio|proprio) (?:conto(?: corrente)?|iban)|from your (?:account|iban))"# + maskedSuffix
    private static let accountBeforeTransfer = #"\bc/c[ \t]+n\.?"# + maskedSuffix + #"(?=[ \t]+bonifico\b)"#
    private static let ownToPattern = #"\b(?:(?:al|a|sul|su|nel|in) (?:tuo|mio|proprio) (?:conto(?: corrente)?|iban)|to your (?:account|iban))"# + maskedSuffix
    private static let counterpartyAccountPattern = #"\b(?:(?:a favore di|beneficiario|ben\.?|verso|ordinante|da|dal)[^,\n;]{0,30}?\b(?:iban|conto(?: corrente)?|account)|(?:iban|conto(?: corrente)?|account)[ \t]+(?:beneficiario|ordinante|destinatario))"# + maskedSuffix
    private static let topUpSourceCardPattern = #"\b(?:da|from)[ \t]+(?:la[ \t]+)?(?:carta|card)"# + maskedSuffix

    private static func identifiers(in text: String, pattern: String, kind: BankAccountIdentifierKind) -> [BankOwnedIdentifier] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return unique(regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            kind.normalizedSuffix(ns.substring(with: match.range(at: 1))).map {
                BankOwnedIdentifier(kind: kind, suffix: $0)
            }
        })
    }

    private static func unique(_ ids: [BankOwnedIdentifier]) -> [BankOwnedIdentifier] {
        var seen = Set<BankOwnedIdentifier>()
        return ids.filter { seen.insert($0).inserted }
    }
}

nonisolated struct BankAccountLink: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var sourceId: String
    var kind: BankAccountIdentifierKind
    var suffix: String
    var accountId: UUID
    var label: String?
    var verified: Bool
    var enabled: Bool
    var updatedAtEpochSeconds: Int64

    var identifier: BankOwnedIdentifier { BankOwnedIdentifier(kind: kind, suffix: suffix) }
}

nonisolated struct BankAccountObservation: Sendable {
    let accountId: UUID
    let role: BankAccountEvidence.Role
}

nonisolated enum BankAccountDirectory {
    static let appleWalletSourceId = "wallet"
    static let googleWalletSourceId = "com.google.android.apps.walletnfcrel"

    enum Resolution: Equatable, Sendable {
        case unknown
        case conflict
        case verified(UUID, BankAccountIdentifierKind)

        var accountID: UUID? {
            guard case .verified(let id, _) = self else { return nil }
            return id
        }
    }

    static func sourceKey(_ source: String) -> String {
        BankTextNormalizer.foldForMatch(source.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func isConcreteSource(_ source: String) -> Bool {
        !["", "generic", "banca", "bank"].contains(sourceKey(source))
    }

    static func isWalletSource(_ source: String, channel: BankNotificationChannel? = nil) -> Bool {
        if channel == .iosWallet { return true }
        let key = sourceKey(source)
        return key == appleWalletSourceId || key == googleWalletSourceId
    }

    /// §27.4: se `instrumentHint` contiene/termina con 4 cifre -> `walletCard`, altrimenti `alias` normalizzato (<= 40 char).
    static func walletIdentifier(from instrumentHint: String) -> BankOwnedIdentifier? {
        let trimmed = instrumentHint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsSensitiveIdentifier(trimmed) else { return nil }
        if let range = trimmed.range(of: #"(?<![0-9])[0-9]{4}$"#, options: .regularExpression) {
            let digits = String(trimmed[range])
            if let suffix = BankAccountIdentifierKind.walletCard.normalizedSuffix(digits) {
                return BankOwnedIdentifier(kind: .walletCard, suffix: suffix)
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"(?:[*•…x]{2,}|termina(?:nte)?\s+(?:con|in)|ending\s+(?:in|with))[ \t]*([0-9]{4})(?![0-9])"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)) {
            let digits = (trimmed as NSString).substring(with: match.range(at: 1))
            if let suffix = BankAccountIdentifierKind.walletCard.normalizedSuffix(digits) {
                return BankOwnedIdentifier(kind: .walletCard, suffix: suffix)
            }
        }
        if let alias = BankAccountIdentifierKind.alias.normalizedSuffix(trimmed) {
            return BankOwnedIdentifier(kind: .alias, suffix: alias)
        }
        return nil
    }

    static func containsSensitiveIdentifier(_ value: String) -> Bool {
        value.range(
            of: #"(?i)\b(?:[a-z]{2}[0-9]{2}(?:[ -]?[a-z0-9]){11,30}|[0-9](?:[ -]?[0-9]){11,}|(?:cvv|cvc|otp|pin)[ :#-]*[0-9]{3,})\b"#,
            options: .regularExpression
        ) != nil
    }

    static func resolve(
        _ draft: BankDraftItem, role: BankAccountEvidence.Role = .local,
        links: [BankAccountLink], activeAccounts: Set<UUID>, suspendedRules: Set<UUID> = []
    ) -> Resolution {
        guard let evidence = draft.accountEvidence, isConcreteSource(draft.sourceId) else { return .unknown }
        if evidence.ambiguous { return .conflict }

        let sameSource = links.filter {
            $0.verified && $0.enabled && sourceKey($0.sourceId) == sourceKey(draft.sourceId)
        }
        let ids = evidence.identifiers(for: role)
        if ids.isEmpty {
            guard role == .local, evidence.cardPayment, !evidence.settlement else { return .unknown }
            let scoped = sameSource.filter { $0.kind == .sourceOnly }
            if scoped.contains(where: { suspendedRules.contains($0.id) }) { return .conflict }
            return uniqueAccount(scoped, activeAccounts: activeAccounts)
        }

        let typed = sameSource.filter { ids.contains($0.identifier) }
        if typed.isEmpty { return .unknown }
        // §27.3: più suffissi dello stesso tipo sono verificati solo se TUTTI puntano allo stesso conto attivo.
        guard ids.allSatisfy({ candidate in typed.contains { $0.identifier == candidate } }) else { return .conflict }
        return uniqueAccount(typed, activeAccounts: activeAccounts)
    }

    static func conflicts(_ link: BankAccountLink, with links: [BankAccountLink], activeAccounts: Set<UUID>) -> Bool {
        link.enabled && link.verified && links.contains {
            $0.id != link.id && $0.enabled && $0.verified && activeAccounts.contains($0.accountId) &&
                $0.accountId != link.accountId && sourceKey($0.sourceId) == sourceKey(link.sourceId) && $0.identifier == link.identifier
        }
    }

    private static func uniqueAccount(_ matches: [BankAccountLink], activeAccounts: Set<UUID>) -> Resolution {
        let accounts = Set(matches.map(\.accountId))
        guard !accounts.isEmpty else { return .unknown }
        guard accounts.count == 1, let id = accounts.first, activeAccounts.contains(id),
              let first = matches.first else { return .conflict }
        return .verified(id, first.kind)
    }
}

// MARK: - Strato 3 · Associazione fonte -> conto -> identificativo (§27.1-27.5, S-83w1)

nonisolated enum BankAssociationState: String, Equatable, Sendable {
    case verified
    case probable
    case choose
    case conflict
}

nonisolated enum BankProbableReason: String, Equatable, Sendable {
    case uniqueAccountForSource
    case uniqueAccountForSourceWithUnknownIdentifier
    case observedIdentifier
    case assumedWalletCard
    case partialVerifiedIdentifiers
}

nonisolated struct BankInlineCardQuestion: Equatable, Sendable {
    let identifier: BankOwnedIdentifier
    let accountId: UUID
}

nonisolated struct BankAccountAssociation: Equatable, Sendable {
    let state: BankAssociationState
    let accountId: UUID?
    let locked: Bool
    let consolidated: Bool
    let reason: BankProbableReason?
    let candidates: [UUID]
    let scopeEmpty: Bool
    let suggestLinkToSource: Bool
    let defaultRememberIdentifier: Bool
    let inlineQuestion: BankInlineCardQuestion?
    let unknownIdentifiers: [BankOwnedIdentifier]
    let confirmationsCount: Int

    /// §24.1, §29.5: ammesso in «Conferma tutti» solo se verificato oppure probabile consolidato (mai con domande/conflitti).
    var eligibleForConfirmAll: Bool {
        switch state {
        case .verified:
            return accountId != nil
        case .probable:
            return accountId != nil && consolidated && inlineQuestion == nil
        case .choose, .conflict:
            return false
        }
    }
}

nonisolated struct BankAccountSummary: Equatable, Sendable {
    let id: UUID
    let name: String
}

nonisolated enum BankAccountAssociationResolver {
    static let consolidatedMinConfirmations = 3
    static let consolidatedWindowSeconds: Int64 = 180 * 86_400

    static func resolve(
        draft: BankDraftItem,
        role: BankAccountEvidence.Role = .local,
        edges: [BankAssociationEdge],
        activeAccounts: [BankAccountSummary],
        scopeAccountIds: Set<UUID>,
        sourceUsage: [BankSourceUsageEdge],
        suspendedSourceOnlyRules: Set<UUID> = [],
        walletConflict: Bool = false,
        nowEpochSeconds: Int64
    ) -> BankAccountAssociation {
        let activeIDs = Set(activeAccounts.map(\.id))
        let nameByID = Dictionary(activeAccounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let activeScope = scopeAccountIds.intersection(activeIDs)
        let usageByAccount = Dictionary(sourceUsage.map { ($0.accountId, $0) }, uniquingKeysWith: { first, _ in first })

        func orderAccounts(_ pool: Set<UUID>) -> [UUID] {
            pool.sorted { lhs, rhs in
                let lu = usageByAccount[lhs]
                let ru = usageByAccount[rhs]
                let lCons = isUsageConsolidated(lu, now: nowEpochSeconds)
                let rCons = isUsageConsolidated(ru, now: nowEpochSeconds)
                if lCons != rCons { return lCons }
                let lHas = (lu?.confirmations ?? 0) > 0
                let rHas = (ru?.confirmations ?? 0) > 0
                if lHas != rHas { return lHas }
                if let lu, let ru {
                    if lu.lastAtEpochSeconds != ru.lastAtEpochSeconds { return lu.lastAtEpochSeconds > ru.lastAtEpochSeconds }
                    if lu.confirmations != ru.confirmations { return lu.confirmations > ru.confirmations }
                }
                let ln = nameByID[lhs] ?? ""
                let rn = nameByID[rhs] ?? ""
                let cmp = ln.localizedStandardCompare(rn)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.uuidString < rhs.uuidString
            }
        }

        let scopeOrdered = orderAccounts(activeScope)
        let allOrdered = orderAccounts(activeIDs)
        let fallbackCandidates = scopeOrdered.isEmpty ? allOrdered : scopeOrdered

        if walletConflict {
            return BankAccountAssociation(
                state: .conflict, accountId: nil, locked: false, consolidated: false, reason: nil,
                candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                suggestLinkToSource: activeScope.isEmpty, defaultRememberIdentifier: false,
                inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
            )
        }

        let src = BankAccountDirectory.sourceKey(draft.sourceId)
        let concreteSource = BankAccountDirectory.isConcreteSource(draft.sourceId)
        guard concreteSource else {
            return BankAccountAssociation(
                state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                candidates: allOrdered, scopeEmpty: true, suggestLinkToSource: false,
                defaultRememberIdentifier: false, inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
            )
        }

        // §27.2.1: prove ambigue -> conflict
        if draft.accountEvidence?.ambiguous == true {
            return BankAccountAssociation(
                state: .conflict, accountId: nil, locked: false, consolidated: false, reason: nil,
                candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                suggestLinkToSource: activeScope.isEmpty, defaultRememberIdentifier: false,
                inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
            )
        }

        let sameSource = edges.filter { BankAccountDirectory.sourceKey($0.sourceId) == src && $0.enabled }
        let ids = draft.accountEvidence?.identifiers(for: role) ?? []

        // §27.2.2, §27.2.3, §27.3: identificativi nel testo con ruolo proprio
        if !ids.isEmpty {
            var verifiedAccountsById: [BankOwnedIdentifier: Set<UUID>] = [:]
            var archivedVerifiedIds: Set<BankOwnedIdentifier> = []
            var suspendedIds: Set<BankOwnedIdentifier> = []
            var softEdgesById: [BankOwnedIdentifier: [BankAssociationEdge]] = [:]

            for id in ids {
                let matching = sameSource.filter { $0.identifier == id }
                let verifiedActive = Set(matching.filter { $0.state == .verified && activeIDs.contains($0.accountId) }.map(\.accountId))
                let hasVerifiedArchived = matching.contains { $0.state == .verified && !activeIDs.contains($0.accountId) }
                let hasSuspended = matching.contains { $0.state == .suspended }
                let softActive = matching.filter { ($0.state == .observed || $0.state == .assumed) && activeIDs.contains($0.accountId) }

                if !verifiedActive.isEmpty { verifiedAccountsById[id] = verifiedActive }
                if hasVerifiedArchived && verifiedActive.isEmpty { archivedVerifiedIds.insert(id) }
                if hasSuspended && verifiedActive.isEmpty { suspendedIds.insert(id) }
                if !softActive.isEmpty { softEdgesById[id] = softActive }
            }

            // Conflitto se un identificativo ha >1 conti verificati o identificativi diversi puntano a conti verificati diversi
            if verifiedAccountsById.values.contains(where: { $0.count > 1 }) {
                return conflictResult(candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty)
            }
            let allVerifiedAccounts = Set(verifiedAccountsById.values.flatMap { $0 })
            if allVerifiedAccounts.count > 1 {
                return conflictResult(candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty)
            }

            if let verifiedAccount = allVerifiedAccounts.first {
                if verifiedAccountsById.count == ids.count {
                    // Tutti gli identificativi risolvono verified allo stesso conto (A04, A08)
                    return BankAccountAssociation(
                        state: .verified, accountId: verifiedAccount, locked: true, consolidated: true,
                        reason: nil, candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                        suggestLinkToSource: false, defaultRememberIdentifier: false,
                        inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
                    )
                }
                // §27.3: alcuni verificati verso X, altri sconosciuti -> probabile verso X + proposta «Ricorda anche»
                let unknown = ids.filter { verifiedAccountsById[$0] == nil }
                let conflictingSoft = unknown.contains { id in
                    (softEdgesById[id] ?? []).contains { $0.accountId != verifiedAccount }
                }
                if conflictingSoft {
                    return conflictResult(candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty)
                }
                return BankAccountAssociation(
                    state: .probable, accountId: verifiedAccount, locked: false, consolidated: false,
                    reason: .partialVerifiedIdentifiers, candidates: fallbackCandidates,
                    scopeEmpty: activeScope.isEmpty, suggestLinkToSource: false,
                    defaultRememberIdentifier: true,
                    inlineQuestion: unknown.first.map { BankInlineCardQuestion(identifier: $0, accountId: verifiedAccount) },
                    unknownIdentifiers: unknown, confirmationsCount: 0
                )
            }

            // §27.2.8 (A12): collegamento sospeso -> chiede di nuovo senza preselezione
            if !suspendedIds.isEmpty {
                let pool = activeScope.count > 1 ? scopeOrdered : allOrdered
                return BankAccountAssociation(
                    state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                    candidates: pool, scopeEmpty: activeScope.isEmpty,
                    suggestLinkToSource: activeScope.isEmpty, defaultRememberIdentifier: true,
                    inlineQuestion: nil, unknownIdentifiers: ids, confirmationsCount: 0
                )
            }

            // §27.2.6 (A10): collegamento verificato verso conto archiviato -> mai proposto; scelta tra attivi
            if !archivedVerifiedIds.isEmpty {
                return BankAccountAssociation(
                    state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                    candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                    suggestLinkToSource: activeScope.isEmpty, defaultRememberIdentifier: true,
                    inlineQuestion: nil, unknownIdentifiers: ids, confirmationsCount: 0
                )
            }

            // §27.2.3 bullet 1: un solo collegamento observed/assumed attivo -> probabile (non bloccato)
            let allSoftEdges = ids.flatMap { softEdgesById[$0] ?? [] }
            let softAccounts = Set(allSoftEdges.map(\.accountId))
            if softEdgesById.count == ids.count, softAccounts.count == 1, let softAccount = softAccounts.first {
                let hasAssumed = allSoftEdges.contains { $0.state == .assumed }
                let reason: BankProbableReason = hasAssumed ? .assumedWalletCard : .observedIdentifier
                let minConf = allSoftEdges.map(\.confirmations).min() ?? 0
                let consolidated = !hasAssumed && allSoftEdges.allSatisfy { edge in
                    edge.confirmations >= consolidatedMinConfirmations &&
                        edge.contradictions == 0 &&
                        (nowEpochSeconds - edge.lastAtEpochSeconds) <= consolidatedWindowSeconds
                }
                return BankAccountAssociation(
                    state: .probable, accountId: softAccount, locked: false, consolidated: consolidated,
                    reason: reason, candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                    suggestLinkToSource: false, defaultRememberIdentifier: true,
                    inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: minConf
                )
            }

            // §27.2.3 bullets 2-4: identificativo sconosciuto + scope(source)
            if activeScope.count == 1, let onlyAccount = activeScope.first, !probablePreselectionBlocked(sourceUsage) {
                return BankAccountAssociation(
                    state: .probable, accountId: onlyAccount, locked: false, consolidated: false,
                    reason: .uniqueAccountForSourceWithUnknownIdentifier, candidates: scopeOrdered,
                    scopeEmpty: false, suggestLinkToSource: false, defaultRememberIdentifier: true,
                    inlineQuestion: BankInlineCardQuestion(identifier: ids[0], accountId: onlyAccount),
                    unknownIdentifiers: ids, confirmationsCount: 0
                )
            }
            if activeScope.count > 1 {
                return BankAccountAssociation(
                    state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                    candidates: scopeOrdered, scopeEmpty: false, suggestLinkToSource: false,
                    defaultRememberIdentifier: true, inlineQuestion: nil, unknownIdentifiers: ids, confirmationsCount: 0
                )
            }
            return BankAccountAssociation(
                state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                candidates: allOrdered, scopeEmpty: true, suggestLinkToSource: true,
                defaultRememberIdentifier: true, inlineQuestion: nil, unknownIdentifiers: ids, confirmationsCount: 0
            )
        }

        // §27.2.4: nessun identificativo
        if role == .local, draft.accountEvidence?.cardPayment == true, draft.accountEvidence?.settlement != true {
            let sourceOnly = sameSource.filter { $0.kind == .sourceOnly && $0.state == .verified }
            if sourceOnly.contains(where: { edge in edge.linkId.map { suspendedSourceOnlyRules.contains($0) } == true }) {
                return conflictResult(candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty)
            }
            let activeSourceOnly = Set(sourceOnly.filter { activeIDs.contains($0.accountId) }.map(\.accountId))
            if activeSourceOnly.count > 1 {
                return conflictResult(candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty)
            }
            if let verifiedAccount = activeSourceOnly.first {
                return BankAccountAssociation(
                    state: .verified, accountId: verifiedAccount, locked: true, consolidated: true,
                    reason: nil, candidates: fallbackCandidates, scopeEmpty: activeScope.isEmpty,
                    suggestLinkToSource: false, defaultRememberIdentifier: false,
                    inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
                )
            }
        }

        if activeScope.count == 1, let onlyAccount = activeScope.first, !probablePreselectionBlocked(sourceUsage) {
            let usage = usageByAccount[onlyAccount]
            let consolidated = isUsageConsolidated(usage, now: nowEpochSeconds)
            return BankAccountAssociation(
                state: .probable, accountId: onlyAccount, locked: false, consolidated: consolidated,
                reason: .uniqueAccountForSource, candidates: scopeOrdered,
                scopeEmpty: false, suggestLinkToSource: false, defaultRememberIdentifier: false,
                inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: usage?.confirmations ?? 0
            )
        }

        if activeScope.count > 1 {
            return BankAccountAssociation(
                state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
                candidates: scopeOrdered, scopeEmpty: false, suggestLinkToSource: false,
                defaultRememberIdentifier: false, inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
            )
        }

        return BankAccountAssociation(
            state: .choose, accountId: nil, locked: false, consolidated: false, reason: nil,
            candidates: allOrdered, scopeEmpty: true, suggestLinkToSource: true,
            defaultRememberIdentifier: false, inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
        )
    }

    private static func isUsageConsolidated(_ usage: BankSourceUsageEdge?, now: Int64) -> Bool {
        guard let usage else { return false }
        return usage.confirmations >= consolidatedMinConfirmations &&
            usage.contradictions == 0 &&
            (now - usage.lastAtEpochSeconds) <= consolidatedWindowSeconds
    }

    /// §33: se le correzioni su «probabile» superano 1 su 10 per una fonte, la fonte smette di preselezionare.
    private static func probablePreselectionBlocked(_ usage: [BankSourceUsageEdge]) -> Bool {
        let totalContradictions = usage.reduce(0) { $0 + $1.contradictions }
        let totalConfirmations = usage.reduce(0) { $0 + $1.confirmations }
        let total = totalConfirmations + totalContradictions
        return totalContradictions >= 2 && totalContradictions * 10 > max(total, 10)
    }

    private static func conflictResult(candidates: [UUID], scopeEmpty: Bool) -> BankAccountAssociation {
        BankAccountAssociation(
            state: .conflict, accountId: nil, locked: false, consolidated: false, reason: nil,
            candidates: candidates, scopeEmpty: scopeEmpty, suggestLinkToSource: scopeEmpty,
            defaultRememberIdentifier: false, inlineQuestion: nil, unknownIdentifiers: [], confirmationsCount: 0
        )
    }
}

// MARK: - Wallet + Banca Pairing (§27.4, W03, W04, W06, W08, W11)

nonisolated enum BankWalletPairKind: String, Equatable, Sendable {
    case exact
    case possible
}

nonisolated struct BankWalletDeviceQuestion: Equatable, Sendable {
    let walletSourceId: String
    let walletSuffix: String
    let bankSuffix: String
    let bankAccountId: UUID
}

nonisolated struct BankWalletPairMatch: Equatable, Identifiable, Sendable {
    var id: String { "\(walletDraftId)|\(bankDraftId)" }
    let walletDraftId: String
    let bankDraftId: String
    let kind: BankWalletPairKind
    let bankAccountId: UUID?
    let autoVerifyWalletSuffix: String?
    let deviceCardQuestion: BankWalletDeviceQuestion?
    let conflictOnBoth: Bool
    let inheritsMerchantFromWallet: Bool
}

nonisolated enum BankWalletPairing {
    static let windowSeconds: Int64 = 6 * 3600

    static func isWalletDraft(_ draft: BankDraftItem) -> Bool {
        BankAccountDirectory.isWalletSource(draft.sourceId, channel: draft.channel)
    }

    static func pairs(
        in activeDrafts: [BankDraftItem],
        edges: [BankAssociationEdge],
        activeAccountIDs: Set<UUID>,
        suspendedSourceOnlyRules: Set<UUID> = []
    ) -> [BankWalletPairMatch] {
        let walletDrafts = activeDrafts.filter { isWalletDraft($0) && $0.walletPairDismissed != true && $0.awaitsSettlement != true }
        let bankDrafts = activeDrafts.filter { !isWalletDraft($0) && $0.walletPairDismissed != true && $0.awaitsSettlement != true }

        var results: [BankWalletPairMatch] = []
        var usedBankIds = Set<String>()

        for wallet in walletDrafts {
            guard wallet.direction != .unknown, let wCents = wallet.amountCents, wCents > 0 else { continue }
            var bestBank: (BankDraftItem, BankWalletPairKind, Int64)?
            for bank in bankDrafts where !usedBankIds.contains(bank.id) {
                guard bank.direction == wallet.direction,
                      bank.currency.caseInsensitiveCompare(wallet.currency) == .orderedSame,
                      let bCents = bank.amountCents, bCents > 0 else { continue }
                let (delta, overflow) = wallet.eventAtEpochSeconds.subtractingReportingOverflow(bank.eventAtEpochSeconds)
                guard !overflow, abs(delta) <= windowSeconds else { continue }

                let kind: BankWalletPairKind
                if wCents == bCents {
                    kind = .exact
                } else if merchantsMatch(wallet, bank) && suffixesMatch(wallet, bank) {
                    // §27.4 / W06: importi diversi (preautorizzazione carburante) -> solo «possibile doppione» se esercente e suffisso coincidono
                    kind = .possible
                } else {
                    continue
                }
                if let current = bestBank {
                    if (kind == .exact && current.1 == .possible) || (kind == current.1 && abs(delta) < current.2) {
                        bestBank = (bank, kind, abs(delta))
                    }
                } else {
                    bestBank = (bank, kind, abs(delta))
                }
            }

            guard let (bank, pairKind, _) = bestBank else { continue }
            usedBankIds.insert(bank.id)

            let bankVerified = verifiedBankAccount(for: bank, edges: edges, activeAccountIDs: activeAccountIDs, suspendedSourceOnlyRules: suspendedSourceOnlyRules)
            let walletSuffix = walletCardSuffix(of: wallet)
            let bankCardSuffix = bank.accountEvidence?.local.first(where: { $0.kind == .card })?.suffix ?? bank.last4
            let walletSrc = BankAccountDirectory.sourceKey(wallet.sourceId)

            var autoVerifySuffix: String? = nil
            var question: BankWalletDeviceQuestion? = nil
            var conflictOnBoth = false

            if pairKind == .exact, let bankAccountId = bankVerified, let wSuffix = walletSuffix {
                let walletEdges = edges.filter {
                    BankAccountDirectory.sourceKey($0.sourceId) == walletSrc &&
                        $0.kind == .walletCard && $0.suffix == wSuffix && $0.enabled &&
                        activeAccountIDs.contains($0.accountId)
                }
                let assumedOther = walletEdges.first { $0.state == .assumed && $0.accountId != bankAccountId }
                let verifiedOther = walletEdges.first { $0.state == .verified && $0.accountId != bankAccountId }
                let assumedSame = walletEdges.first { $0.state == .assumed && $0.accountId == bankAccountId }
                let verifiedSame = walletEdges.first { $0.state == .verified && $0.accountId == bankAccountId }

                if assumedOther != nil || verifiedOther != nil {
                    // §27.4 / W11: assumed verso Y != X -> conflitto su entrambe le bozze
                    conflictOnBoth = true
                } else if assumedSame != nil {
                    // §27.4 / W03: assumed verso X -> diventa verified (nessuna domanda)
                    autoVerifySuffix = wSuffix
                } else if verifiedSame == nil, let bSuffix = bankCardSuffix, bSuffix != wSuffix {
                    // §27.4 / W04: suffisso Wallet diverso da carta banca -> domanda in linea
                    question = BankWalletDeviceQuestion(
                        walletSourceId: wallet.sourceId,
                        walletSuffix: wSuffix,
                        bankSuffix: bSuffix,
                        bankAccountId: bankAccountId
                    )
                }
            }

            let bankHasNoMerchant = (bank.cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let walletHasMerchant = !(wallet.cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

            results.append(BankWalletPairMatch(
                walletDraftId: wallet.id,
                bankDraftId: bank.id,
                kind: pairKind,
                bankAccountId: bankVerified,
                autoVerifyWalletSuffix: autoVerifySuffix,
                deviceCardQuestion: question,
                conflictOnBoth: conflictOnBoth,
                inheritsMerchantFromWallet: bankHasNoMerchant && walletHasMerchant
            ))
        }
        return results
    }

    private static func verifiedBankAccount(
        for bank: BankDraftItem,
        edges: [BankAssociationEdge],
        activeAccountIDs: Set<UUID>,
        suspendedSourceOnlyRules: Set<UUID>
    ) -> UUID? {
        guard let evidence = bank.accountEvidence, !evidence.ambiguous, BankAccountDirectory.isConcreteSource(bank.sourceId) else { return nil }
        let src = BankAccountDirectory.sourceKey(bank.sourceId)
        let sameSource = edges.filter { $0.state == .verified && $0.enabled && BankAccountDirectory.sourceKey($0.sourceId) == src }
        let ids = evidence.local
        if ids.isEmpty {
            guard evidence.cardPayment, !evidence.settlement else { return nil }
            let scoped = sameSource.filter { $0.kind == .sourceOnly }
            if scoped.contains(where: { edge in edge.linkId.map { suspendedSourceOnlyRules.contains($0) } == true }) { return nil }
            let accounts = Set(scoped.filter { activeAccountIDs.contains($0.accountId) }.map(\.accountId))
            return accounts.count == 1 ? accounts.first : nil
        }
        let typed = sameSource.filter { ids.contains($0.identifier) }
        guard ids.allSatisfy({ id in typed.contains { $0.identifier == id } }) else { return nil }
        let accounts = Set(typed.filter { activeAccountIDs.contains($0.accountId) }.map(\.accountId))
        return accounts.count == 1 ? accounts.first : nil
    }

    private static func walletCardSuffix(of draft: BankDraftItem) -> String? {
        draft.accountEvidence?.local.first(where: { $0.kind == .walletCard })?.suffix ?? draft.last4
    }

    private static func suffixesMatch(_ wallet: BankDraftItem, _ bank: BankDraftItem) -> Bool {
        guard let w = walletCardSuffix(of: wallet),
              let b = bank.accountEvidence?.local.first(where: { $0.kind == .card })?.suffix ?? bank.last4 else { return false }
        return w == b
    }

    private static func merchantsMatch(_ wallet: BankDraftItem, _ bank: BankDraftItem) -> Bool {
        if let wk = wallet.merchantKey, !wk.isEmpty, let bk = bank.merchantKey, !bk.isEmpty {
            return wk == bk || wk.contains(bk) || bk.contains(wk)
        }
        let wn = BankTextNormalizer.foldForMatch(wallet.cleanedMerchant ?? "")
        let bn = BankTextNormalizer.foldForMatch(bank.cleanedMerchant ?? "")
        return !wn.isEmpty && !bn.isEmpty && (wn == bn || wn.contains(bn) || bn.contains(wn))
    }
}
