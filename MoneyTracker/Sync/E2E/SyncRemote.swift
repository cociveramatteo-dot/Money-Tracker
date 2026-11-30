import Foundation
import OSLog
import Supabase

enum SyncTable: String, CaseIterable {
    case accounts = "mt_accounts"
    case transactions = "mt_transactions"
    case budgets = "mt_budgets"
    case goals = "mt_goals"
    case recurringRules = "mt_recurring_rules"
    // S-80e: spese divise. Sempre dopo `transactions` (ordine di allCases = ordine di sync).
    case splits = "mt_splits"
    case splitPayments = "mt_split_payments"

    var kind: String {
        switch self {
        case .accounts: "account"
        case .transactions: "transaction"
        case .budgets: "budget"
        case .goals: "goal"
        case .recurringRules: "rule"
        case .splits: "split"
        case .splitPayments: "split_payment"
        }
    }

    /// Tabelle facoltative (A15): un server senza lo script S-80d le salta senza fermare la sync.
    var isSplitTable: Bool { self == .splits || self == .splitPayments }

    /// A15: tabella assente (PostgREST 404 `PGRST205`, Postgres `42P01`) o `kind` rifiutato dal
    /// check del vault (`23514`, solo scritture nel vault: `VaultRemote.Failure.splitKindRejected`).
    /// Un `23514` sulle tabelle in chiaro è una riga fuori limite: errore normale della sync (S-80f1).
    /// Vale solo per le tabelle delle spese divise.
    static func isUnavailableSplitTable(_ error: any Error, table: SyncTable) -> Bool {
        guard table.isSplitTable else { return false }
        if case .splitKindRejected? = error as? VaultRemote.Failure { return true }
        if let code = (error as? PostgrestError)?.code {
            return code == "PGRST205" || code == "42P01"
        }
        return (error as? HTTPError)?.response.statusCode == 404
    }
}


nonisolated protocol SyncRow: Codable, Sendable {
    var id: UUID { get }
}

enum AccountSyncError: LocalizedError {
    case stillReferenced

    var errorDescription: String? { "A transaction still refers to an account selected for deletion." }
}

@MainActor
protocol SyncRemote {
    func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID>
    func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row]
    func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws
    func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws
    func repairAccountLinks(_ links: [UUID: UUID], userId: UUID) async throws
}

extension SyncRemote {
    func repairAccountLinks(_ links: [UUID: UUID], userId: UUID) async throws {}

    /// IDs of a table; a split table missing on the server (A15) counts as empty.
    func fetchIdsOrEmpty(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
        do {
            return try await fetchIds(table: table, userId: userId)
        } catch where SyncTable.isUnavailableSplitTable(error, table: table) {
            Logger.persistence.warning("SyncService: \(table.rawValue, privacy: .public) unavailable, skipped")
            return []
        }
    }

    /// Rows of a split table, or nil when the server does not have it yet (A15).
    func selectIfAvailable<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row]? {
        do {
            return try await select(table: table, userId: userId)
        } catch where SyncTable.isUnavailableSplitTable(error, table: table) {
            Logger.persistence.warning("SyncService: \(table.rawValue, privacy: .public) unavailable, skipped")
            return nil
        }
    }
}

struct PlainRemote: SyncRemote {
    let client: SupabaseClient
    var forMigration = false

    private struct IDRow: Decodable { let id: UUID }

    private func readAll<Row: Decodable>(_ columns: String, table: SyncTable, userId: UUID,
                                         id: KeyPath<Row, UUID>) async throws -> [Row] {
        var result: [Row] = []
        var cursor: UUID?
        repeat {
            try Task.checkCancellation()
            let query = client.from(table.rawValue).select(columns).eq("user_id", value: userId.uuidString)
            if let cursor { _ = query.gt("id", value: cursor.uuidString) }
            let page: [Row] = try await query.order("id").limit(200).execute().value
            result.append(contentsOf: page)
            cursor = page.count == 200 ? page.last?[keyPath: id] : nil
        } while cursor != nil
        return result
    }

    /// Recupera gli UUID di tutti i record di un utente in una tabella.
    func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
        let rows: [IDRow] = try await readAll("id", table: table, userId: userId, id: \.id)
        return Set(rows.map(\.id))
    }

    func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row] {
        try await readAll("*", table: table, userId: userId, id: \.id)
    }

    private nonisolated struct TransactionWrite: Encodable, Sendable {
        let row: SBTransaction

        func encode(to encoder: Encoder) throws {
            try row.encode(to: encoder, explicitNullAccount: true)
        }
    }

    func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws {
        func send<Payload: Encodable & Sendable>(_ rows: [Payload]) async throws {
            if forMigration {
                for offset in stride(from: 0, to: rows.count, by: 200) {
                    try Task.checkCancellation()
                    try await client.from(table.rawValue).upsert(Array(rows[offset..<min(offset + 200, rows.count)]))
                        .execute()
                }
            } else {
                try await client.from(table.rawValue).upsert(rows).execute()
            }
        }

        // PostgREST needs an explicit JSON null to unlink an existing transaction.
        if table == .transactions, let transactions = rows as? [SBTransaction] {
            try await send(transactions.map { TransactionWrite(row: $0) })
        } else {
            try await send(rows)
        }
    }

    func repairAccountLinks(_ links: [UUID: UUID], userId: UUID) async throws {
        let entries = links.map { ($0.key.uuidString, $0.value.uuidString) }
        for offset in stride(from: 0, to: entries.count, by: 200) {
            let batch = Dictionary(uniqueKeysWithValues: entries[offset..<min(offset + 200, entries.count)])
            try await client.rpc("mt_repair_transaction_accounts", params: ["links": batch]).execute()
        }
    }

    func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws {
        // The id list travels in the URL: batches of 100 (as on Android) stay under proxy URL limits.
        for offset in stride(from: 0, to: ids.count, by: 100) {
            try Task.checkCancellation()
            try await client.from(table.rawValue)
                .delete()
                .in("id", values: ids[offset..<min(offset + 100, ids.count)].map { $0.uuidString })
                .eq("user_id", value: userId.uuidString)
                .execute()
        }
    }
}
