import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-80o3: a movement deleted while `upload` waits on the network must not crash the push.
@Suite(.serialized)
@MainActor
struct SyncUploadDeletedModelTests {
    /// Forwards to `InMemoryRemote`, but the first `fetchIds(.accounts)` waits until `release()`.
    @MainActor
    final class GatedRemote: SyncRemote {
        let memory = InMemoryRemote()
        private var gate: CheckedContinuation<Void, Never>?
        private var armed = true
        private(set) var isBlocked = false

        func release() {
            isBlocked = false
            gate?.resume()
            gate = nil
        }

        func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
            if table == .accounts, armed {
                armed = false
                await withCheckedContinuation { continuation in
                    gate = continuation
                    isBlocked = true
                }
            }
            return try await memory.fetchIds(table: table, userId: userId)
        }

        func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row] {
            try await memory.select(table: table, userId: userId)
        }

        func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws {
            try await memory.upsert(rows, table: table, userId: userId)
        }

        func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws {
            try await memory.delete(ids: ids, table: table, userId: userId)
        }
    }

    /// `clearStore`: the whole store is wiped by `clearLocalStore` while `upload` waits;
    /// otherwise the user deletes one movement (delete + save).
    @Test(arguments: [false, true])
    func movementDeletedDuringUploadDoesNotCrash(clearStore: Bool) async throws {
        let user = UUID()
        let suite = "SyncUploadDeletedModelTests.\(user)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(user.uuidString, forKey: "syncService.lastUserId")
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let account = Account(name: "Conto", type: .conto)
        let tx = Transaction(name: "Caffè", amount: 2, type: .uscita, account: account)
        context.insert(account)
        context.insert(tx)
        try context.save()
        let txId = tx.id

        let remote = GatedRemote()
        let service = SyncService(remote: remote, userId: user, defaults: defaults)
        service.markTransactionDirty(txId)

        let upload = Task { try await service.upload(context: context, remote: remote, userId: user) }
        for _ in 0..<1000 where !remote.isBlocked { await Task.yield() }
        try #require(remote.isBlocked)

        if clearStore {
            #expect(service.clearLocalStore(context: context))
        } else {
            context.delete(tx)
            try context.save()
        }
        remote.release()
        try await upload.value
        guard !clearStore else {
            #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
            return
        }

        // The snapshot taken before the wait may still send the row once; the next push removes it.
        try await service.upload(context: context, remote: remote, userId: user)
        #expect(try await remote.memory.fetchIds(table: .transactions, userId: user).isEmpty)
        #expect(try await remote.memory.fetchIds(table: .accounts, userId: user) == [account.id])
    }
}
