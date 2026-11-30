import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-86: a plain push can complete while a pull is still reading. The pull's snapshot then lacks the
/// row just uploaded (no longer dirty) and must not delete it locally.
@MainActor
struct SyncPullPushRaceTests {
    @Test func pushDuringPullReadKeepsTheNewTransaction() async throws {
        let user = UUID()
        let defaultsName = "SyncPullPushRaceTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        defaults.set(user.uuidString, forKey: SyncService.lastUserKey)
        let schema = Schema(versionedSchema: SchemaV3.self)
        let store = try ModelContainer(for: schema,
                                       configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        let context = store.mainContext
        let inner = InMemoryRemote()
        let remote = PausingRemote(inner: inner)
        let service = SyncService(remote: remote, userId: user, defaults: defaults,
                                  e2eLaunchArguments: ["-E2EEnabled", "NO"])
        defer { service.debounceTask?.cancel(); service.retryTask?.cancel() }

        let account = Account(name: "Conto", type: .conto)
        context.insert(account)
        try context.save()
        inner.seed([SBAccount(account, userId: user)], table: .accounts, userId: user)
        await service.pull(context: context)

        var newId: UUID?
        remote.duringTransactionRead = {
            let tx = Transaction(name: "Appena salvato", amount: 3, type: .uscita, account: account)
            context.insert(tx)
            try? context.save()
            service.markTransactionDirty(tx.id)
            newId = tx.id
            #expect(await service.push(context: context))
        }
        await service.pull(context: context)

        let id = try #require(newId)
        #expect(try context.fetch(FetchDescriptor<Transaction>()).map(\.id) == [id])
        #expect(try await inner.fetchIds(table: .transactions, userId: user) == [id])

        // The next pull sees the uploaded row and keeps it.
        await service.pull(context: context)
        #expect(try context.fetch(FetchDescriptor<Transaction>()).map(\.id) == [id])
        #expect(SyncBaseline.load(from: defaults, user: user).tables[SyncTable.transactions.kind] == [id])
    }
}

/// Returns the transaction rows read before running `duringTransactionRead`, like a slow network read.
@MainActor
private final class PausingRemote: SyncRemote {
    let inner: InMemoryRemote
    var duringTransactionRead: (@MainActor () async -> Void)?

    init(inner: InMemoryRemote) { self.inner = inner }

    func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
        try await inner.fetchIds(table: table, userId: userId)
    }

    func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row] {
        let rows: [Row] = try await inner.select(table: table, userId: userId)
        if table == .transactions, let hook = duringTransactionRead {
            duringTransactionRead = nil
            await hook()
        }
        return rows
    }

    func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws {
        try await inner.upsert(rows, table: table, userId: userId)
    }

    func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws {
        try await inner.delete(ids: ids, table: table, userId: userId)
    }
}
