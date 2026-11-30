import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-71s1 · Il collegamento in blocco movimento→conto deve dare lo stesso risultato del setter diretto:
/// conto giusto, inversa `Account.transactions` coerente, nil resta nil, Annulla ripristina esattamente.
@Suite("Import S-71s1 collegamento conti", .serialized)
@MainActor
struct ImportAccountLinkS71s1Tests {

    @MainActor
    private final class RecordingSync: ImportSyncCoordinating {
        var dirty: [Set<UUID>] = []
        func checkEligibility() throws {}
        var isSyncInProgress: Bool { false }
        func pauseSync() throws {}
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>, hasChanges: Bool
        ) { dirty.append(dirtyTransactionIds) }
    }

    private static let accA = UUID(uuidString: "A1000000-0000-4000-8000-0000000000AA")!
    private static let accB = UUID(uuidString: "A1000000-0000-4000-8000-0000000000BB")!
    private static let accC = UUID(uuidString: "A1000000-0000-4000-8000-0000000000CC")!
    private static func tx(_ n: Int) -> UUID { UUID(uuidString: String(format: "D1000000-0000-4000-8000-%012d", n))! }

    /// Stato: movimento → conto, e per ogni conto l'insieme dei movimenti dell'inversa.
    private struct State: Equatable {
        var txAccount: [UUID: UUID?]
        var accountTxs: [UUID: Set<UUID>]
    }

    private func state(_ container: ModelContainer) throws -> State {
        let ctx = ModelContext(container)
        let txs = try ctx.fetch(FetchDescriptor<Transaction>())
        let accs = try ctx.fetch(FetchDescriptor<Account>())
        let s = State(
            txAccount: Dictionary(uniqueKeysWithValues: txs.map { ($0.id, $0.account?.id) }),
            accountTxs: Dictionary(uniqueKeysWithValues: accs.map { ($0.id, Set($0.transactions.map(\.id))) })
        )
        // Inversa coerente: ogni movimento con conto sta nell'elenco di quel conto, e solo lì.
        for (txId, accId) in s.txAccount {
            for (aId, set) in s.accountTxs {
                #expect(set.contains(txId) == (aId == accId), "inversa incoerente per \(txId)")
            }
            if let accId { #expect(s.accountTxs[accId] != nil, "movimento orfano \(txId)") }
        }
        return s
    }

    private func txJSON(_ n: Int, account: UUID?, name: String) -> String {
        let acc = account.map { "\"\($0.uuidString)\"" } ?? "null"
        return """
        {"accountId": \(acc), "amount": \(n), "category": "Cibo", "categoryIcon": "fork.knife",
         "createdAt": "2026-11-20T18:31:00Z", "date": "2026-11-\(10 + n)T18:30:00Z", "id": "\(Self.tx(n).uuidString)",
         "isDone": true, "isFixed": false, "isTransfer": false, "name": "\(name)", "notes": "",
         "recurringFrequency": "", "templateId": "", "transferGroupId": "", "type": "Uscita"}
        """
    }

    private func accJSON(_ id: UUID, _ name: String) -> String {
        """
        {"colorHex": "1F7A4D", "createdAt": "2026-01-01T08:00:00Z", "id": "\(id.uuidString)", "initialBalance": 0,
         "isArchived": false, "isExcludedFromTotal": false, "name": "\(name)", "sortOrder": 0, "type": "Conto Bancario"}
        """
    }

    private func file(accounts: [String], txs: [String]) throws -> ImportFile {
        let json = """
        {"accounts": [\(accounts.joined(separator: ","))], "app": "Bucktrail", "budgets": [], "categories": [],
         "currencyCode": "EUR", "exportedAt": "2026-11-29T10:00:00Z", "formatVersion": 2, "goals": [],
         "platform": "ios", "recurringRules": [], "transactions": [\(txs.joined(separator: ","))], "userEmail": null}
        """
        return try ImportReader.read(data: Data(json.utf8))
    }

    private func makeStore() throws -> (URL, ModelContainer, ImportApplier, RecordingSync) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "s71s1-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: dir.appending(path: "s.sqlite"))])
        let storage = ImportBackupStorage(baseDirectory: dir.appending(path: "import"), diskSpaceProvider: { _ in 5_000_000_000 })
        let sync = RecordingSync()
        return (dir, container, ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync), sync)
    }

    /// Seme: A{1,2}, B{3}, movimenti 4 e 5 senza conto (inseriti a mano, non da import).
    private func seed(_ container: ModelContainer) throws {
        let ctx = ModelContext(container)
        let a = Account(name: "A", type: .conto); a.id = Self.accA
        let b = Account(name: "B", type: .conto); b.id = Self.accB
        ctx.insert(a); ctx.insert(b)
        for (n, acc) in [(1, a), (2, a), (3, b), (4, nil), (5, nil)] as [(Int, Account?)] {
            let t = Transaction(name: "t\(n)", amount: Decimal(n), type: .uscita, account: acc)
            t.id = Self.tx(n)
            ctx.insert(t)
        }
        try ctx.save()
    }

    @Test func addThenUndoKeepsLinksAndInverseExact() async throws {
        let (dir, container, applier, sync) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        try seed(container)
        let before = try state(container)

        // 1 A→B, 3 B→A, 4 nil→C (nuovo), 5 resta nil, 6 nuovo su A, 7 nuovo su C, 8 nuovo senza conto.
        let f = try file(
            accounts: [accJSON(Self.accA, "A"), accJSON(Self.accB, "B"), accJSON(Self.accC, "C")],
            txs: [txJSON(1, account: Self.accB, name: "t1x"), txJSON(3, account: Self.accA, name: "t3x"),
                  txJSON(4, account: Self.accC, name: "t4x"), txJSON(5, account: nil, name: "t5x"),
                  txJSON(6, account: Self.accA, name: "t6"), txJSON(7, account: Self.accC, name: "t7"),
                  txJSON(8, account: nil, name: "t8")]
        )
        let plan = try ImportPlanner.plan(
            file: f, app: try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR"),
            options: ImportOptions(mode: .add, conflictResolution: .useFile, importPossibleDuplicates: true)
        )
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        let after = try state(container)
        #expect(after.txAccount[Self.tx(1)] == Self.accB)
        #expect(after.txAccount[Self.tx(3)] == Self.accA)
        #expect(after.txAccount[Self.tx(2)] == Self.accA)
        #expect(after.txAccount[Self.tx(6)] == Self.accA)
        #expect(after.txAccount[Self.tx(4)] == Self.accC && after.txAccount[Self.tx(7)] == Self.accC)
        #expect(sync.dirty.last == Set([1, 3, 4, 5, 6, 7, 8].map(Self.tx)))

        _ = try await applier.undoLastImport()
        let undone = try state(container)
        #expect(sync.dirty.last == Set([1, 3, 4, 5].map(Self.tx)))
        #expect(undone == before)
    }

    @Test func replaceThenUndoKeepsLinksAndInverseExact() async throws {
        let (dir, container, applier, sync) = try makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        try seed(container)
        let before = try state(container)

        // Sostituisci: B sparisce, 1 e 4 eliminati, 3 passa ad A, 5 resta senza conto, 9 nuovo su A.
        let f = try file(
            accounts: [accJSON(Self.accA, "A")],
            txs: [txJSON(2, account: Self.accA, name: "t2x"), txJSON(3, account: Self.accA, name: "t3x"),
                  txJSON(5, account: nil, name: "t5x"), txJSON(9, account: Self.accA, name: "t9")]
        )
        let plan = try ImportPlanner.plan(
            file: f, app: try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR"),
            options: ImportOptions(mode: .replace)
        )
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        let after = try state(container)
        #expect(after.txAccount[Self.tx(1)] == nil && after.txAccount.keys.contains(Self.tx(1)) == false)
        #expect(after.txAccount[Self.tx(3)] == Self.accA)
        #expect(after.accountTxs[Self.accB] == nil)
        #expect(sync.dirty.last == Set([2, 3, 5, 9].map(Self.tx)))

        _ = try await applier.undoLastImport()
        let undone = try state(container)
        #expect(sync.dirty.last == Set([1, 2, 3, 4, 5].map(Self.tx)))
        // Conti non nil ripristinati esattamente.
        for (id, acc) in before.txAccount where acc != nil { #expect(undone.txAccount[id] == acc) }
        // S-71s6: i movimenti senza conto (4 e 5) tornano senza conto, non sul conto di ripiego.
        #expect(undone.txAccount[Self.tx(4)] == .some(nil))
        #expect(undone.txAccount[Self.tx(5)] == .some(nil))
        #expect(undone == before)
    }
    /// S-71s6: solo il ripristino conserva i movimenti senza conto; l'import normale usa ancora il ripiego.
    @Test func plannerKeepsMissingAccountsOnlyForRestore() throws {
        let f = try file(
            accounts: [accJSON(Self.accA, "A")],
            txs: [txJSON(1, account: Self.accA, name: "t1"), txJSON(2, account: nil, name: "t2")]
        )
        let empty = ImportAppSnapshot()
        let restore = try ImportPlanner.plan(
            file: f, app: empty, options: ImportOptions(mode: .replace, preservesMissingTransactionAccounts: true)
        )
        let restored = Dictionary(uniqueKeysWithValues: restore.transactionsToCreate.map { ($0.id, $0.accountId) })
        #expect(restored[Self.tx(1)] == .some(Self.accA))
        #expect(restored[Self.tx(2)] == .some(nil))

        let normal = try ImportPlanner.plan(file: f, app: empty, options: ImportOptions(mode: .replace))
        let imported = Dictionary(uniqueKeysWithValues: normal.transactionsToCreate.map { ($0.id, $0.accountId) })
        #expect(imported[Self.tx(2)] == .some(Self.accA))
    }
}
