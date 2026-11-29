import Foundation
import SwiftData

// MARK: - Spese divise: righe Supabase / vault (S-80e, progetto §3.3)
//
// Stesse colonne snake_case in chiaro (`mt_splits`, `mt_split_payments`) e nel payload cifrato
// (`kind` "split" / "split_payment"). Nessuna relazione: i collegamenti sono UUID (A1, A10),
// quindi una riga può arrivare prima della spesa o dello split a cui si riferisce (caso 37).

nonisolated struct SBSplit: SyncRow {
    let id: UUID
    let userId: UUID
    let expenseTransactionId: UUID
    let direction: String
    let schemaVersion: Int
    let mode: String
    let includeMe: Bool
    /// Testo dell'encoder, inviato e ricevuto byte per byte: mai ricodificato (Q1, nota S-80f).
    let participants: String
    let archivedAt: Date?
    let ruleId: UUID?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case expenseTransactionId = "expense_transaction_id"
        case direction
        case schemaVersion = "schema_version"
        case mode
        case includeMe = "include_me"
        case participants
        case archivedAt = "archived_at"
        case ruleId = "rule_id"
        case createdAt = "created_at"
    }

    @MainActor
    init(_ split: Split, userId: UUID) {
        id = split.id
        self.userId = userId
        expenseTransactionId = split.expenseTransactionId
        direction = split.direction
        schemaVersion = split.schemaVersion
        mode = split.mode
        includeMe = split.includeMe
        participants = split.participantsJSON
        archivedAt = split.archivedAt
        ruleId = split.ruleId
        createdAt = split.createdAt
    }

    // Explicit NULL: a full upsert must be able to restore an archived split.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(userId, forKey: .userId)
        try container.encode(expenseTransactionId, forKey: .expenseTransactionId)
        try container.encode(direction, forKey: .direction)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(mode, forKey: .mode)
        try container.encode(includeMe, forKey: .includeMe)
        try container.encode(participants, forKey: .participants)
        try container.encode(archivedAt, forKey: .archivedAt)
        try container.encode(ruleId, forKey: .ruleId)
        try container.encode(createdAt, forKey: .createdAt)
    }

    /// Remote fields win (riga intera, caso 35). The JSON text is copied as is.
    @MainActor
    func apply(to split: Split) {
        if split.expenseTransactionId != expenseTransactionId { split.expenseTransactionId = expenseTransactionId }
        if split.direction != direction { split.direction = direction }
        if split.schemaVersion != schemaVersion { split.schemaVersion = schemaVersion }
        if split.mode != mode { split.mode = mode }
        if split.includeMe != includeMe { split.includeMe = includeMe }
        if split.participantsJSON != participants { split.participantsJSON = participants }
        if split.archivedAt != archivedAt { split.archivedAt = archivedAt }
        if split.ruleId != ruleId { split.ruleId = ruleId }
        if split.createdAt != createdAt { split.createdAt = createdAt }
    }

    /// Hydration only through `init(rawParticipantsJSON:)` (nota collaudo S-80b).
    @MainActor
    func makeModel() -> Split {
        Split(id: id, expenseTransactionId: expenseTransactionId, direction: direction,
              schemaVersion: schemaVersion, mode: mode, includeMe: includeMe,
              rawParticipantsJSON: participants, archivedAt: archivedAt, ruleId: ruleId,
              createdAt: createdAt)
    }
}

nonisolated struct SBSplitPayment: SyncRow {
    let id: UUID
    let userId: UUID
    let splitId: UUID
    let participantId: UUID?
    let kind: String
    let amount: Decimal
    let transactionId: UUID?
    let date: Date
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case splitId = "split_id"
        case participantId = "participant_id"
        case kind
        case amount
        case transactionId = "transaction_id"
        case date
        case createdAt = "created_at"
    }

    @MainActor
    init(_ payment: SplitPayment, userId: UUID) {
        id = payment.id
        self.userId = userId
        splitId = payment.splitId
        participantId = payment.participantId
        kind = payment.kind
        amount = payment.amount
        transactionId = payment.transactionId
        date = payment.date
        createdAt = payment.createdAt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(userId, forKey: .userId)
        try container.encode(splitId, forKey: .splitId)
        try container.encode(participantId, forKey: .participantId)
        try container.encode(kind, forKey: .kind)
        try container.encode(amount, forKey: .amount)
        try container.encode(transactionId, forKey: .transactionId)
        try container.encode(date, forKey: .date)
        try container.encode(createdAt, forKey: .createdAt)
    }

    @MainActor
    func apply(to payment: SplitPayment) {
        if payment.splitId != splitId { payment.splitId = splitId }
        if payment.participantId != participantId { payment.participantId = participantId }
        if payment.kind != kind { payment.kind = kind }
        if payment.amount != amount { payment.amount = amount }
        if payment.transactionId != transactionId { payment.transactionId = transactionId }
        if payment.date != date { payment.date = date }
        if payment.createdAt != createdAt { payment.createdAt = createdAt }
    }

    @MainActor
    func makeModel() -> SplitPayment {
        SplitPayment(id: id, splitId: splitId, participantId: participantId, kind: kind, amount: amount,
                     transactionId: transactionId, date: date, createdAt: createdAt)
    }
}

extension ModelContext {
    /// Containers built for older schemas (tests, widgets) do not register the split models.
    var supportsSplits: Bool {
        let names = Set(container.schema.entities.map(\.name))
        return SplitSyncMerge.entityNames.isSubset(of: names)
    }
}

@MainActor
enum SplitSyncMerge {
    static let entityNames: Set<String> = Set(Schema([Split.self, SplitPayment.self]).entities.map(\.name))

    /// Pull merge. A local row missing from the server is deleted only if it was already known
    /// (base S-51d): a row awaiting its first push survives, a row deleted elsewhere goes away.
    static func mergeSplits(_ rows: [SBSplit], context: ModelContext, knownIds: Set<UUID>) throws {
        let locals = try context.fetch(FetchDescriptor<Split>())
        let byId = Dictionary(locals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for row in rows {
            if let existing = byId[row.id] { row.apply(to: existing) } else { context.insert(row.makeModel()) }
        }
        let remoteIds = Set(rows.map(\.id))
        for local in locals where !remoteIds.contains(local.id) && knownIds.contains(local.id) {
            context.delete(local)
        }
    }

    static func mergeSplitPayments(_ rows: [SBSplitPayment], context: ModelContext, knownIds: Set<UUID>) throws {
        let locals = try context.fetch(FetchDescriptor<SplitPayment>())
        let byId = Dictionary(locals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for row in rows {
            if let existing = byId[row.id] { row.apply(to: existing) } else { context.insert(row.makeModel()) }
        }
        let remoteIds = Set(rows.map(\.id))
        for local in locals where !remoteIds.contains(local.id) && knownIds.contains(local.id) {
            context.delete(local)
        }
    }
}
