import Foundation

nonisolated enum BankAccountIdentifierKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case card
    case account
    case sourceOnly

    var id: String { rawValue }

    func normalizedSuffix(_ value: String) -> String? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch self {
        case .card:
            return cleaned.range(of: #"^[0-9]{4}$"#, options: .regularExpression) == nil ? nil : cleaned
        case .account:
            return cleaned.range(of: #"^[A-Z0-9]{4}$"#, options: .regularExpression) == nil ? nil : cleaned
        case .sourceOnly:
            return cleaned.isEmpty ? "" : nil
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
    static func parse(_ text: String, kind: BankMovementKind, direction: BankMovementDirection, ownTransfer: Bool) -> Self {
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

        let ownFrom = identifiers(in: text, pattern: ownFromPattern, kind: .account)
        let ownTo = identifiers(in: text, pattern: ownToPattern, kind: .account)
        if ownTransfer {
            evidence.debit = ownFrom
            evidence.credit = ownTo
        } else {
            if direction == .out { evidence.local = unique(evidence.local + ownFrom) }
            if direction == .in { evidence.local = unique(evidence.local + ownTo) }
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

    private static let maskedSuffix = #"[ \t]*(?:[:#][ \t]*)?(?:[*.x•…]+[ \t]*|(?:termina(?:nte)? (?:con|in|per)|finale|ending (?:in|with))[ \t]+)([a-z0-9]{4})(?![a-z0-9])"#
    private static let cardPrefix = #"\b(?:(?:carta|card|bancomat)(?: (?:di debito|di credito|virtuale|prepagata|debit|credit))?)"#
    private static let cardPattern = cardPrefix + maskedSuffix
    private static let ownFromPattern = #"\b(?:(?:(?:dal|da)|addebitat[oa] sul) (?:tuo|mio|proprio) (?:conto(?: corrente)?|iban)|from your (?:account|iban))"# + maskedSuffix
    private static let ownToPattern = #"\b(?:(?:al|a|sul|su|nel|in) (?:tuo|mio|proprio) (?:conto(?: corrente)?|iban)|to your (?:account|iban))"# + maskedSuffix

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

        // Two different suffixes of the same kind for one side cannot both identify this movement.
        if Dictionary(grouping: ids, by: \.kind).values.contains(where: { $0.count > 1 }) { return .conflict }
        let typed = sameSource.filter { ids.contains($0.identifier) }
        if typed.isEmpty { return .unknown }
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
