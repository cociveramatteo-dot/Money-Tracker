import Foundation

nonisolated enum BankDraftStatus: String, Codable, Equatable, Sendable {
    case pending
    case incomplete
    case confirmed
    case dismissed
}

nonisolated struct BankDraftItem: Codable, Equatable, Sendable, Identifiable {
    let id: String
    var status: BankDraftStatus
    let channel: BankNotificationChannel
    let sourceId: String
    let sourceLabel: String
    var direction: BankMovementDirection
    let kind: BankMovementKind
    var amountCents: Int64?
    var currency: String
    let last4: String?
    var rawMerchant: String?
    var cleanedMerchant: String?
    var merchantKey: String?
    var displayName: String
    var suggestedCategory: String?
    var suggestedAccountId: String?
    var eventAtEpochSeconds: Int64
    let createdAtEpochSeconds: Int64
    var resolvedAtEpochSeconds: Int64?
    var preauthSuspect: Bool
    let isFromSms: Bool
    let foreignCurrencyNotice: String?
    let fingerprint: String?
    var deliveryHash: String? = nil
    var operationHash: String? = nil
    var suggestsOwnTransfer: Bool? = nil
    var transferReferenceHash: String? = nil
    var accountEvidence: BankAccountEvidence? = nil
    var awaitsSettlement: Bool? = nil
    var settledAuthorization: Bool? = nil
    var duplicateCount: Int
    var possibleDuplicateOfId: String?
    var duplicateOfId: String? = nil
    var walletPairDismissed: Bool? = nil
    var merchantInheritedFromWallet: Bool? = nil
    var amountUpdated: Bool? = nil
    var linkedTransactionId: String?
    /// `true` quando l'utente ha risposto «È un altro» al sospetto doppione con un movimento già registrato.
    /// Opzionale per restare compatibile con i file già su disco.
    var existingMatchDismissed: Bool?
    /// Timestamp epoch dell'avvenuto apprendimento in `MemoryService` (§29.4.2, §31).
    var learnedAt: Int64? = nil
    /// Payload minimo non sensibile per il recupero dell'apprendimento in caso di crash (§29.4.2).
    var pendingLearning: BankDraftLearningPayload? = nil
    var maskedText: String? = nil
    var formatTitleKey: String? = nil
    var ignoreSignature: String? = nil
    var templateId: Int64? = nil
    var templateProvisional: Bool? = nil
    var fieldOrigins: [String: String]? = nil
    var counterpartyRole: BankCounterpartyRole? = nil
    var amountAmbiguous: Bool? = nil
    /// Strato 4 (§28, §31): abbinamento trasferimenti tra conti propri
    var pairId: String? = nil
    var rejectedPairIds: [String]? = nil
    var isInstantTransfer: Bool? = nil
    var hasFeeOrFxMarker: Bool? = nil
    var declaredFeeCents: Int64? = nil
    var selfTransferPhrase: Bool? = nil

    var parsedWithProvisionalFormat: Bool { templateProvisional == true }

    func formatFeedback(for confirmation: BankFormatConfirmation, at: Int64) -> BankFormatFeedback? {
        guard let maskedText, let formatTitleKey, at - createdAtEpochSeconds <= 604_800,
              confirmation.cents > 0 else { return nil }
        let spec = BankLearnedFormat.learn(text: maskedText, cents: confirmation.cents, currency: confirmation.currency,
                                            direction: confirmation.direction, kind: kind)
        let amountApplied = fieldOrigins?["amount"] == "template"
        guard templateId != nil || spec != nil else { return nil }
        return BankFormatFeedback(templateId: templateId, titleKey: formatTitleKey, spec: spec,
                                  correctedAmount: amountApplied && (amountCents != confirmation.cents ||
                                    currency != confirmation.currency || direction != confirmation.direction),
                                  amountApplied: amountApplied)
    }

    func foreignAmount(in currencyCode: String) -> String? {
        guard currency.caseInsensitiveCompare(currencyCode) != .orderedSame, let decimalAmount else { return nil }
        return "\(decimalAmount) \(currency)"
    }

    var decimalAmount: Decimal? {
        guard let amountCents else { return nil }
        return Decimal(amountCents) / Decimal(100)
    }
}

nonisolated struct BankTeachItem: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let sourceId: String
    let sourceLabel: String
    let maskedText: String
    let createdAtEpochSeconds: Int64
    var ignoreSignature: String? = nil
    var suggestsInternalTransfer: Bool? = nil
}

nonisolated struct BankCardLink: Codable, Equatable, Sendable {
    let sourceId: String
    let last4: String?
    let accountId: String
}

nonisolated struct BankSourceHealth: Codable, Equatable, Sendable, Identifiable {
    var id: String { sourceId }
    let sourceId: String
    let sourceLabel: String
    var lastReceivedEpochSeconds: Int64
    var errorCount: Int
    /// Voci scartate perché la sorgente ha superato il limite orario/giornaliero (§12.4).
    var ignoredCount: Int = 0

    init(sourceId: String, sourceLabel: String, lastReceivedEpochSeconds: Int64, errorCount: Int, ignoredCount: Int = 0) {
        self.sourceId = sourceId
        self.sourceLabel = sourceLabel
        self.lastReceivedEpochSeconds = lastReceivedEpochSeconds
        self.errorCount = errorCount
        self.ignoredCount = ignoredCount
    }

    private enum CodingKeys: String, CodingKey {
        case sourceId, sourceLabel, lastReceivedEpochSeconds, errorCount, ignoredCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceId = try c.decode(String.self, forKey: .sourceId)
        sourceLabel = try c.decode(String.self, forKey: .sourceLabel)
        lastReceivedEpochSeconds = try c.decode(Int64.self, forKey: .lastReceivedEpochSeconds)
        errorCount = try c.decode(Int.self, forKey: .errorCount)
        ignoredCount = try c.decodeIfPresent(Int.self, forKey: .ignoredCount) ?? 0
    }
}

nonisolated struct BankIgnoreHit: Codable, Equatable, Sendable {
    let id: String
    let scope: String
    let source: String
    let signature: String
    let at: Int64
}

nonisolated struct WalletAccountConfig: Codable, Equatable, Sendable {
    var enabled: Bool = false
    var digits: [String] = []
}

nonisolated struct BankInboxSnapshot: Codable, Equatable, Sendable {
    var version: Int = 1
    var enabled: Bool = false
    var drafts: [BankDraftItem] = []
    var teachItems: [BankTeachItem] = []
    var cardLinks: [BankCardLink] = []
    var accountLinks: [BankAccountLink]? = nil
    var associationEdges: [BankAssociationEdge]? = nil
    var sourceScopes: [String: Set<String>]? = nil
    var sourceUsage: [String: [BankSourceUsageEdge]]? = nil
    var suspendedAccountRules: Set<UUID>? = nil
    var userRules: [UserBankRule] = []
    var merchantMemory: [MerchantMemoryRule] = []
    var sourceHealth: [BankSourceHealth] = []
    var authorizationReleases: [String: Int64]? = nil
    var pendingIgnoreHits: [BankIgnoreHit]? = nil
    var accountConnections: [String: BankNotificationConnection]? = nil
    var automaticNotificationSources: Set<String>? = nil
    var transferPairs: [BankTransferPair]? = nil
    var memorySelfNames: Set<String>? = nil
    var memoryPersonAliases: Set<String>? = nil
    var memoryTransferPairs: [MemoryTransferPairRecord]? = nil
    var memoryNormalHistoryCounterparties: Set<String>? = nil
    /// S-93a: configurazione Wallet (acceso/spento + ultime 4 cifre) per conto.
    var walletAccounts: [String: WalletAccountConfig]? = nil
    /// Nome della carta scritto nella notifica di Wallet (es. «buddy») → conto scelto alla conferma.
    var walletCardNames: [String: String]? = nil
    /// S-93a: versione migrazione una tantum delle associazioni 4 cifre esistenti.
    var walletMigrationVersion: Int? = nil

    var activeTransferPairs: [BankTransferPair] {
        (transferPairs ?? []).filter { $0.state == .fused || $0.state == .proposed }
    }

    var activeDrafts: [BankDraftItem] {
        drafts
            .filter { $0.status == .pending || $0.status == .incomplete }
            .sorted { $0.eventAtEpochSeconds > $1.eventAtEpochSeconds }
    }

    /// Bozze visibili nella UI: quando le notifiche generiche sono archiviate (`!genericNotificationsEnabled`),
    /// mostra solo le bozze provenienti da Wallet.
    var visibleActiveDrafts: [BankDraftItem] {
        if BankFeatureFlags.genericNotificationsEnabled { return activeDrafts }
        return activeDrafts.filter { BankWalletPairing.isWalletDraft($0) }
    }

    func walletConfig(for accountId: UUID) -> WalletAccountConfig {
        if let direct = walletAccounts?[accountId.uuidString] { return direct }
        if let match = walletAccounts?.first(where: { $0.key.caseInsensitiveCompare(accountId.uuidString) == .orderedSame }) {
            return match.value
        }
        return WalletAccountConfig(enabled: false, digits: [])
    }

    func isWalletEnabled(for accountId: UUID) -> Bool {
        walletConfig(for: accountId).enabled
    }

    func walletNames(for accountId: UUID) -> [String] {
        (walletCardNames ?? [:])
            .filter { $0.value.caseInsensitiveCompare(accountId.uuidString) == .orderedSame }
            .keys.sorted()
    }

    /// Nome di carta valido, come arriva dalla notifica: `nil` se è vuoto, sono solo cifre o un numero sensibile.
    static func walletCardName(from raw: String) -> String? {
        guard let id = BankAccountDirectory.walletIdentifier(from: raw), id.kind == .alias else { return nil }
        return id.suffix
    }

    /// I nomi del conto diventano questi. Un nome sta su un conto solo, e Wallet resta acceso
    /// soltanto sui conti che ne hanno almeno uno.
    mutating func setWalletNames(_ names: [String], for accountId: UUID) {
        var map = walletCardNames ?? [:]
        let id = accountId.uuidString
        let previousOwners = names.compactMap { map[$0] }
        map = map.filter { $0.value.caseInsensitiveCompare(id) != .orderedSame && !names.contains($0.key) }
        for name in names { map[name] = id }
        walletCardNames = map

        var configs = walletAccounts ?? [:]
        for owner in Set(previousOwners + [id]) {
            let key = configs.keys.first { $0.caseInsensitiveCompare(owner) == .orderedSame } ?? owner
            var config = configs[key] ?? WalletAccountConfig()
            config.enabled = map.values.contains { $0.caseInsensitiveCompare(owner) == .orderedSame }
            configs[key] = config
        }
        walletAccounts = configs
    }

    func walletActiveDigits(for accountId: UUID) -> [String] {
        let cfg = walletConfig(for: accountId)
        return cfg.enabled ? cfg.digits : []
    }

    func walletOwnerAccountId(
        for digits: String,
        excluding: UUID? = nil,
        activeAccountIds: Set<UUID>? = nil
    ) -> UUID? {
        guard let normalized = BankAccountIdentifierKind.walletCard.normalizedSuffix(digits) else { return nil }
        for (rawId, config) in walletAccounts ?? [:] {
            guard config.enabled,
                  let uuid = UUID(uuidString: rawId),
                  uuid != excluding,
                  activeAccountIds == nil || activeAccountIds?.contains(uuid) == true,
                  config.digits.contains(normalized) else { continue }
            return uuid
        }
        return nil
    }
}
