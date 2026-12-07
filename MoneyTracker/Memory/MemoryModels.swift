import CryptoKit
import Foundation

// MARK: - Graph & State Enums

nonisolated enum MemoryNodeKind: String, Codable, Hashable, Sendable {
    case source
    case identifier
    case counterparty
    case selfIdentity = "self"
    case ledgerAccount = "ledger_account"
    case category
    case person
    case recurring
    case phrase
}

nonisolated enum MemoryRelation: String, Codable, Hashable, Sendable {
    case identifies
    case usesAccount = "uses_account"
    case titled
    case categorized
    case paysWith = "pays_with"
    case selfRelation = "self"
    case transferPair = "transfer_pair"
    case aliasOfPerson = "alias_of_person"
    case expectedAs = "expected_as"
    case phraseFor = "phrase_for"
}

nonisolated enum MemoryEdgeState: String, Codable, Hashable, Sendable {
    case assumed
    case observed
    case verified
    case suspended
    case revoked
    case void
}

nonisolated enum MemoryConfidence: String, Codable, Hashable, Sendable {
    case verified
    case consolidated
    case assumed
    case observed
    case history

    var rank: Int {
        switch self {
        case .verified: 4
        case .consolidated: 3
        case .assumed: 2
        case .observed: 1
        case .history: 0
        }
    }
}

nonisolated enum MemoryEvidenceKind: String, Codable, Hashable, Sendable {
    case confirm
    case correct
    case contradict
    case revoke
    case legacy
}

nonisolated enum MemoryIdentifierKind: String, Codable, Hashable, Sendable {
    case card
    case account
    case walletCard
    case alias
    case sourceOnly

    init(_ bankKind: BankAccountIdentifierKind) {
        switch bankKind {
        case .card: self = .card
        case .account: self = .account
        case .walletCard: self = .walletCard
        case .alias: self = .alias
        case .sourceOnly: self = .sourceOnly
        }
    }

    var bankAccountIdentifierKind: BankAccountIdentifierKind? {
        switch self {
        case .card: .card
        case .account: .account
        case .walletCard: .walletCard
        case .alias: .alias
        case .sourceOnly: .sourceOnly
        }
    }
}

nonisolated enum MemoryAccessMode: Equatable, Sendable {
    case readWrite
    case readOnly
}

nonisolated enum MemoryStoreStatus: Equatable, Sendable {
    case ready
    case corruptRecovered
    case disabledFutureVersion(Int)
    case readOnlyUnavailable
    case disabledDemo
}

// MARK: - Scope & Limits

nonisolated enum MemoryScope {
    private static let salt = "bucktrail-memory|"
    static let localScope = "local"

    /// Primi 16 caratteri esadecimali minuscoli di SHA-256("bucktrail-memory|" + userId),
    /// oppure "local" se assente o vuoto (§29.1). Identico ad Android.
    static func scope(for userId: String?) -> String {
        let trimmed = userId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return localScope }
        let digest = SHA256.hash(data: Data((salt + trimmed).utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(16))
    }

    static func fileName(for scope: String) -> String {
        "memory-v1-\(scope).sqlite"
    }

    static func normalizedKey(_ raw: String) -> String {
        var folded = BankTextNormalizer.foldForMatch(raw)
        while folded.contains("  ") { folded = folded.replacingOccurrences(of: "  ", with: " ") }
        return folded.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func identifierNodeKey(kind: MemoryIdentifierKind, suffix: String) -> String {
        let normalizedSuffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return "\(kind.rawValue):\(normalizedSuffix)"
    }
}

/// Persiste nel container App Group solo lo scope non sensibile (hash 16 hex o "local")
/// e il flag demo, cosi gli App Intent aprono in sola lettura il file dell'account corrente.
nonisolated enum MemoryScopeDefaults {
    static let appGroupSuite = "group.com.bucktrail.app"
    private static let scopeKey = "memory.activeScope.v1"
    private static let demoKey = "memory.demoMode.v1"

    static func save(scope: String, demoMode: Bool, suiteName: String? = appGroupSuite) {
        let defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        defaults.set(scope, forKey: scopeKey)
        defaults.set(demoMode, forKey: demoKey)
    }

    static func load(suiteName: String? = appGroupSuite) -> (scope: String, demoMode: Bool) {
        let defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        let scope = defaults.string(forKey: scopeKey) ?? MemoryScope.localScope
        let demo = defaults.bool(forKey: demoKey)
        return (scope.isEmpty ? MemoryScope.localScope : scope, demo)
    }
}

nonisolated struct MemoryLimits: Equatable, Sendable {
    var consolidatedMinConfirmations: Int = 3
    var consolidatedWindowSeconds: Int64 = 180 * 86_400
    var staleObservedSeconds: Int64 = 540 * 86_400
    var maxNodes: Int = 20_000
    var maxEdges: Int = 50_000
    var maxEvidencesPerEdge: Int = 20
    /// Ultimi ID di evento compattati ricordati per arco (idempotenza), oltre cadono i più vecchi (S-83n5).
    var maxCompactedEventsPerEdge: Int = 200
    var maxFormats: Int = 300
    var maxIgnoreSignatures: Int = 500
    var readOnlyBusyTimeoutMs: Int32 = 200
}

// MARK: - Edge Payload (Internal Metadata)

nonisolated struct MemoryEvidenceTotal: Codable, Equatable, Sendable {
    var count: Int
    var at: Int64
    var id: Int64

    var position: (Int64, Int64) { (at, id) }
}

nonisolated struct MemoryEdgePayload: Codable, Equatable, Sendable {
    var linkId: String? = nil
    var label: String? = nil
    var enabled: Bool? = nil
    var wasVerified: Bool? = nil
    var compactedEvents: [String]? = nil
    var evidenceBaseline: [String: MemoryEvidenceTotal]? = nil
    // Older v1 files retained only these three counts.
    var compactedConfirmations: Int? = nil
    var compactedCorrections: Int? = nil
    var compactedContradictions: Int? = nil
    var identifierKind: String? = nil
    var identifierSuffix: String? = nil
    var sourceId: String? = nil

    func compactedCount(_ kind: MemoryEvidenceKind) -> Int {
        let oldCount: Int?
        switch kind {
        case .confirm: oldCount = compactedConfirmations
        case .correct: oldCount = compactedCorrections
        case .contradict: oldCount = compactedContradictions
        default: oldCount = nil
        }
        return (oldCount ?? 0) + (evidenceBaseline?[kind.rawValue]?.count ?? 0)
    }

    static func decode(_ json: String?) -> MemoryEdgePayload {
        guard let json, !json.isEmpty, let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(MemoryEdgePayload.self, from: data) else {
            return MemoryEdgePayload()
        }
        return decoded
    }

    func encode() -> String? {
        if self == MemoryEdgePayload() { return nil }
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Query Suggestions

nonisolated struct MemoryAccountSuggestion: Equatable, Sendable {
    let topAccountId: String?
    let topState: MemoryConfidence?
    let conflict: Bool
    let orderedAccountIds: [String]

    static let empty = MemoryAccountSuggestion(topAccountId: nil, topState: nil, conflict: false, orderedAccountIds: [])
}

nonisolated struct MemoryCategorySuggestion: Equatable, Sendable {
    let topCategoryId: String?
    let topState: MemoryConfidence?
    let orderedCategoryIds: [String]

    static let empty = MemoryCategorySuggestion(topCategoryId: nil, topState: nil, orderedCategoryIds: [])
}

nonisolated struct MemoryTitleSuggestion: Equatable, Sendable {
    let topTitle: String?
    let topState: MemoryConfidence?

    static let empty = MemoryTitleSuggestion(topTitle: nil, topState: nil)
}

nonisolated struct MemoryTransferPairSuggestion: Equatable, Sendable {
    let topCreditAccountId: String?
    let topState: MemoryConfidence?
    let orderedCreditAccountIds: [String]

    static let empty = MemoryTransferPairSuggestion(topCreditAccountId: nil, topState: nil, orderedCreditAccountIds: [])
}

// MARK: - S12 History Index & Templates/Signatures

nonisolated struct MemoryHistoryEntry: Equatable, Sendable {
    let counterpartyKey: String
    let direction: BankMovementDirection
    let categoryId: String
    let accountId: String
    let amountCents: Int64
    let at: Int64
    var isTransfer: Bool = false
    var isDone: Bool = true
}

nonisolated struct MemoryHistorySummary: Equatable, Sendable {
    let counterpartyKey: String
    let direction: String
    let categoryId: String
    let accountId: String
    let count: Int
    let lastAt: Int64
    let amountModeCents: Int64?
}

nonisolated struct MemoryFormatTemplate: Equatable, Sendable {
    let id: Int64
    let sourceKey: String
    let titleKey: String
    let spec: String
    let state: String
    let confirmations: Int
    let corrections: Int
    let lastAppliedAt: Int64?
    let createdAt: Int64
}

nonisolated struct MemoryIgnoreSignature: Equatable, Sendable {
    let sourceKey: String
    let signature: String
    let hits: Int
    let createdAt: Int64
}

// MARK: - Legacy Import & Counts

nonisolated struct MemoryLegacySnapshot: Sendable {
    var accountLinks: [BankAccountLink] = []
    var legacyCardLinks: [BankCardLink] = []
    var merchantMemory: [MerchantMemoryRule] = []
    var userRules: [UserBankRule] = []
    var importedAt: Int64 = Int64(Date().timeIntervalSince1970)
}

nonisolated struct MemoryStoreCounts: Equatable, Sendable {
    let nodes: Int
    let edges: Int
    let evidences: Int
    let historyRows: Int
    let formats: Int
    let ignores: Int
}

// MARK: - Draft Recovery Payload

/// Dati minimi e non sensibili salvati sulla bozza confermata finche `learnedAt == nil` (§29.4.2).
/// Nessun testo grezzo della notifica, nessun codice OTP o numero completo.
nonisolated struct BankDraftLearningPayload: Codable, Equatable, Sendable {
    var accountId: String?
    var accountObservations: [BankAccountObservationRecord] = []
    var counterpartyKey: String?
    var customName: String?
    var categoryId: String?
    var categoryLabel: String?
    var changedName: Bool = false
    var changedCategory: Bool = false
    var changedAccount: Bool = false
    var contradictedAccount: Bool = false
    var rememberIdentifier: Bool = false
    var linkAccountToSource: Bool = false
    var reinforcedProbableAccount: Bool = false
    var contradictedProbableAccount: Bool = false
    var expectedProbableAccountId: String? = nil
    var formatFeedback: BankFormatFeedback? = nil
}

/// Arco ricco di associazione fonte/identificativo -> conto letto da `MemoryService` (§27, S-83w1).
nonisolated struct BankAssociationEdge: Codable, Equatable, Sendable {
    let sourceId: String
    let kind: BankAccountIdentifierKind
    let suffix: String
    let accountId: UUID
    let state: MemoryEdgeState
    let enabled: Bool
    let confirmations: Int
    let contradictions: Int
    let lastAtEpochSeconds: Int64
    let linkId: UUID?
    let label: String?

    var identifier: BankOwnedIdentifier { BankOwnedIdentifier(kind: kind, suffix: suffix) }
}

/// Uso fonte -> conto (senza identificativo) per consolidamento probabile e ordinamento (§27.2.4, §27.5).
nonisolated struct BankSourceUsageEdge: Codable, Equatable, Sendable {
    let sourceId: String
    let accountId: UUID
    let confirmations: Int
    let contradictions: Int
    let lastAtEpochSeconds: Int64
}

/// Coppia di trasferimento appresa (S9) letta da `MemoryService` per Strato 4 (§28.3, §28.6, S-83g1).
nonisolated struct MemoryTransferPairRecord: Codable, Equatable, Sendable {
    let debitAccountId: String
    let creditAccountId: String
    let counterpartyKey: String
    let state: MemoryEdgeState
    let confirmations: Int
    let lastAtEpochSeconds: Int64
}

nonisolated struct BankAccountObservationRecord: Codable, Equatable, Sendable {
    let accountId: UUID
    let role: String // "local" | "debit" | "credit"

    init(_ observation: BankAccountObservation) {
        self.accountId = observation.accountId
        switch observation.role {
        case .local: self.role = "local"
        case .debit: self.role = "debit"
        case .credit: self.role = "credit"
        }
    }

    var evidenceRole: BankAccountEvidence.Role {
        switch role {
        case "debit": .debit
        case "credit": .credit
        default: .local
        }
    }
}
