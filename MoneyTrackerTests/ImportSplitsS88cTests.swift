import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-88c: rifiniture import spese divise (conteggio incassi nell'Annulla, incassi scartati con «tieni l'app»,
/// tetto di righe separato). Usa la fixture `backup-v2-splits.json`, identica su Android (ImportSplitsS88cTest.kt).
@Suite("Import spese divise (S-88c)", .serialized) @MainActor
struct ImportSplitsS88cTests {

    @MainActor
    private final class NoopSync: ImportSyncCoordinating {
        var isSyncInProgress: Bool { false }
        func checkEligibility() throws {}
        func pauseSync() throws {}
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>, createdAccountIds: Set<UUID>, hasChanges: Bool
        ) {}
    }

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private static let now = ISO8601DateFormatter().date(from: "2026-11-30T12:00:00Z")!
    private static let e1 = UUID(uuidString: "E0000000-0000-4000-8000-000000000001")!
    private static let s1 = UUID(uuidString: "5A000000-0000-4000-8000-000000000001")!
    private static let s2 = UUID(uuidString: "5A000000-0000-4000-8000-000000000002")!

    private func read(_ name: String) throws -> ImportFile {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/import/\(name)")
        return try ImportReader.read(data: try Data(contentsOf: url), timeZone: TimeZone(identifier: "UTC")!)
    }

    /// S1 con «includi me» diverso dal file: un conflitto sulla divisione.
    private static func changed(_ split: SplitSnapshot) -> SplitSnapshot {
        SplitSnapshot(id: split.id, expenseTransactionId: split.expenseTransactionId, includeMe: !split.includeMe,
                      participantsJSON: split.participantsJSON, createdAt: split.createdAt)
    }

    // MARK: - Annulla conta anche gli incassi

    @Test("Annulla Aggiungi: conta gli incassi tolti, anche quelli registrati dopo l'import")
    func undoCountsSplitPayments() async throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let dir = FileManager.default.temporaryDirectory.appending(path: "s88c-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let applier = ImportApplier(
            modelContainer: container,
            storage: ImportBackupStorage(baseDirectory: dir, diskSpaceProvider: { _ in nil }),
            syncCoordinator: NoopSync()
        )
        func importFile(_ file: ImportFile, mode: ImportMode, resolution: ImportConflictResolution) async throws {
            let app = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
            let plan = try ImportPlanner.plan(file: file, app: app,
                                              options: ImportOptions(mode: mode, conflictResolution: resolution), calendar: Self.utc)
            _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: Self.now)
        }

        let file = try read("backup-v2-splits.json")
        let seed = ImportFile(
            format: .backupV2, formatVersion: 2, platform: nil, exportedAt: nil, userEmail: nil, currencyCode: "EUR",
            accounts: file.accounts, categories: [], transactions: file.transactions.filter { $0.id == Self.e1 },
            recurringRules: [], budgets: [], goals: [], invalidRows: [], warnings: [],
            splits: file.splits.filter { $0.id == Self.s1 }.map(Self.changed)
        )
        try await importFile(seed, mode: .replace, resolution: .keepApp)
        // «Aggiungi» con «usa il file»: S1 aggiornata, S2–S4 create, i 3 incassi del file su S1 creati.
        try await importFile(file, mode: .add, resolution: .useFile)

        // Dopo l'import l'utente registra un incasso sulla divisione importata S2: lo toglie la cascata.
        let context = ModelContext(container)
        context.insert(SplitPayment(splitId: Self.s2, kind: SplitLimits.paymentKindOffset, amount: 5))
        try context.save()

        let preview = try #require(try await applier.inspectUndo(now: Self.now))
        #expect(preview.removedSplitsCount == 3)
        #expect(preview.removedSplitPaymentsCount == 4)

        // La riga c'è solo con almeno un incasso da togliere.
        let line = String(format: NSLocalizedString("Incassi delle spese divise che verranno rimossi: %lld.", comment: ""), 4)
        let message = ImportFlowModel.undoConfirmationMessage(for: preview)
        #expect(message.contains(line))
        var none = preview
        none.removedSplitPaymentsCount = 0
        #expect(ImportFlowModel.undoConfirmationMessage(for: none) == message.replacingOccurrences(of: "\n\n" + line, with: ""))

        _ = try await applier.undoLastImport(now: Self.now)
        let after = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(after.splitPayments.isEmpty)
    }

    // MARK: - Incassi scartati con «tieni l'app»

    @Test("Aggiungi con «tieni l'app»: gli incassi del file sulla divisione in conflitto si scartano e si contano")
    func keepAppDiscardsFilePayments() throws {
        let file = try read("backup-v2-splits.json")
        let full = ImportPlanner.applying(
            try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utc),
            to: ImportAppSnapshot()
        )
        // App: stessi movimenti e divisioni, S1 diversa dal file, nessun incasso.
        let app = ImportAppSnapshot(
            accounts: full.accounts, categories: full.categories, transactions: full.transactions,
            splits: full.splits.map { $0.id == Self.s1 ? Self.changed($0) : $0 },
            splitPayments: []
        )

        let keep = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .add), calendar: Self.utc)
        #expect(keep.conflictsKeptApp.splits == 1)
        #expect(keep.splitPaymentsToCreate.isEmpty)
        #expect(keep.warnings.contains(.splitPaymentsSkipped(count: 3)))

        let use = try ImportPlanner.plan(file: file, app: app,
                                         options: ImportOptions(mode: .add, conflictResolution: .useFile), calendar: Self.utc)
        #expect(use.splitPaymentsToCreate.count == 3)
        #expect(!use.warnings.contains { if case .splitPaymentsSkipped = $0 { return true }; return false })
    }

    // MARK: - Tetto di righe separato

    private static func id(_ prefix: String, _ i: Int) -> String {
        "\(prefix)-0000-4000-8000-\(String(format: "%012d", i))"
    }

    @Test("50.000 movimenti più qualche centinaio di righe di spese divise: letto senza errore")
    func readsMaxTransactionsPlusSplits() throws {
        let txs = (1...ImportLimits.maxTotalRows).map { i in
            #"{"id":"\#(Self.id("99999999", i))","name":"R\#(i)","amount":1,"type":"Uscita","category":"Cibo","date":"2026-11-29T10:00:00Z"}"#
        }
        let splits = (1...300).map { i in
            #"{"id":"\#(Self.id("5A000000", i))","expenseTransactionId":"\#(Self.id("99999999", i))","mode":"equal","includeMe":true,"direction":"credit","schemaVersion":1,"createdAt":"2026-11-29T10:00:00Z","participants":[{"id":"\#(Self.id("BA000000", i))","name":"P","order":0}]}"#
        }
        let payments = (1...100).map { i in
            #"{"id":"\#(Self.id("CA000000", i))","splitId":"\#(Self.id("5A000000", i))","participantId":"\#(Self.id("BA000000", i))","kind":"offset","amount":0.5,"date":"2026-11-29T10:00:00Z","createdAt":"2026-11-29T10:00:00Z"}"#
        }
        let json = #"{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":["# + txs.joined(separator: ",")
            + #"],"splits":["# + splits.joined(separator: ",") + #"],"splitPayments":["# + payments.joined(separator: ",") + "]}"
        let file = try ImportReader.read(data: Data(json.utf8))
        #expect(file.transactions.count == ImportLimits.maxTotalRows)
        #expect(file.splits.count == 300)
        #expect(file.splitPayments.count == 100)
    }

    @Test("Oltre 50.000 righe di spese divise (divisioni + incassi): troppe righe")
    func rejectsTooManySplitRows() {
        #expect(ImportLimits.maxSplitRows == 50_000)
        let splitCount = 25_000
        let paymentCount = ImportLimits.maxSplitRows + 1 - splitCount
        let json = #"{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[],"splits":["#
            + Array(repeating: "{}", count: splitCount).joined(separator: ",") + #"],"splitPayments":["#
            + Array(repeating: "{}", count: paymentCount).joined(separator: ",") + "]}"
        // Stesso lettore (senza limite di byte) usato per il backup automatico dell'Annulla di «Sostituisci».
        #expect(throws: ImportReadError.tooManyRows(rows: ImportLimits.maxSplitRows + 1, limit: ImportLimits.maxSplitRows)) {
            _ = try ImportReader.read(data: Data(json.utf8), maxBytes: .max)
        }
    }
}
