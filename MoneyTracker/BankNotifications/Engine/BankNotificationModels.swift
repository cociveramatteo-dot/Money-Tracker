import Foundation

nonisolated enum BankNotificationChannel: String, Codable, Equatable, Sendable {
    case iosNotification
    case iosWallet
    case iosSms
    case androidNotification
}

nonisolated enum BankMovementDirection: String, Codable, Equatable, Sendable {
    case `in`
    case out
    case unknown
}

nonisolated enum BankMovementKind: String, Codable, Equatable, Sendable {
    case cardPayment
    case transferIn
    case transferOut
    case withdrawal
    case directDebit
    case refund
    case incomeOther
    case fee
    case interest
    case topUp
    case unknown

    /// Decodifica tollerante (§26.3): un valore sconosciuto (versione più nuova) diventa `unknown`.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = BankMovementKind(rawValue: raw) ?? .unknown
    }
}

nonisolated enum BankParseOutcome: String, Codable, Equatable, Sendable {
    case drop
    case draft
    case incomplete
    case teach
}

nonisolated struct BankNotificationEnvelope: Codable, Equatable, Sendable {
    let channel: BankNotificationChannel
    let sourceId: String
    let sourceLabel: String
    let title: String
    let subtitle: String
    let body: String
    let postedAtEpochSeconds: Int64
    var deliveryIdentity: String? = nil
    var instrumentHint: String? = nil
}

/// Importo rigorosamente in `Decimal` + centesimi `Int64` (mai `Double`, §7.2).
nonisolated struct BankParsedAmount: Codable, Equatable, Sendable {
    let value: Decimal
    let cents: Int64
    let currency: String
    let explicitSign: Int
}

nonisolated struct BankProfile: Codable, Equatable, Sendable {
    struct Sources: Codable, Equatable, Sendable {
        let iosAppNames: [String]
        let androidPackages: [String]
    }
    struct Match: Codable, Equatable, Sendable {
        let titleContainsAll: [String]?
        let bodyContainsAll: [String]?
    }
    struct Anchor: Codable, Equatable, Sendable {
        let after: String
        let until: [String]?
    }

    let id: String
    let sources: Sources
    let match: Match
    let kind: BankMovementKind
    let direction: BankMovementDirection
    let amount: Anchor?
    let merchant: Anchor?
    let last4: Anchor?
    let samples: [String]
}

nonisolated struct BankProfilesFile: Codable, Equatable, Sendable {
    let version: Int
    let profiles: [BankProfile]
}

nonisolated struct UserBankRule: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let sourceId: String
    let containsKeyword: String
    let direction: BankMovementDirection
    let kind: BankMovementKind
    let categoryName: String?
}

/// S-83n: memoria esercente pulito -> nome personalizzato + categoria (riutilizzabile da PSD2).
nonisolated struct MerchantMemoryRule: Codable, Equatable, Sendable, Identifiable {
    var id: String { merchantKey }
    let merchantKey: String
    let rawExample: String
    let customName: String
    let categoryName: String?
    let updatedAtEpochSeconds: Int64
}

nonisolated struct BankParseResult: Equatable, Sendable {
    let outcome: BankParseOutcome
    var direction: BankMovementDirection = .unknown
    var kind: BankMovementKind = .unknown
    var amount: BankParsedAmount? = nil
    var last4: String? = nil
    var rawMerchant: String? = nil
    var cleanedMerchant: String? = nil
    var merchantKey: String? = nil
    var displayName: String = ""
    var memoryAppliedName: String? = nil
    var memoryAppliedCategory: String? = nil
    var ruleAppliedCategory: String? = nil
    var eventAtEpochSeconds: Int64 = 0
    var preauthSuspect: Bool = false
    var isAmountUpdate: Bool = false
    var matchedProfileId: String? = nil
    var fingerprint: String? = nil
    var foreignCurrencyNotice: String? = nil
    var maskedTextForTeach: String? = nil
    var awaitsSettlement = false
    var releasesAuthorization = false
    var explicitSettlement = false
    var operationHash: String? = nil
    /// S-83f1: classe del messaggio (§25.1) e segnatura per «Ignora messaggi come questo» (§25.4).
    var messageClass: BankMessageClass = .movement
    var ignoreSignature: String? = nil
    /// Due importi in valute diverse senza ancora «addebitato»: l'importo va chiesto (§26.3).
    var amountAmbiguous = false
    /// Ruolo della controparte: merchant, payee (beneficiario), payer (ordinante) (§26.3).
    var counterpartyRole: BankCounterpartyRole? = nil
    var templateId: Int64? = nil
    var templateProvisional = false
    var amountFromTemplate = false
    var previousAmountCents: Int64? = nil
    var suggestsInternalTransfer: Bool { messageClass == .internal }
}

nonisolated enum BankCounterpartyRole: String, Codable, Equatable, Sendable {
    case merchant, payee, payer
}

nonisolated struct DraftSnapshotForDedup: Equatable, Sendable {
    let id: String
    let sourceId: String
    let channel: BankNotificationChannel
    let direction: BankMovementDirection
    let amountCents: Int64
    let currency: String
    let last4: String?
    let eventAtEpochSeconds: Int64
}

nonisolated struct ExistingTxForDedup: Equatable, Sendable {
    let id: String
    let name: String
    let direction: BankMovementDirection
    let amountCents: Int64
    let accountId: String?
    let dateEpochSeconds: Int64
    let isDone: Bool
    let isTransfer: Bool
}
