import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-71s · Regressioni trovate dallo stress test.
@Suite("Import S-71s regressions", .serialized)
@MainActor
struct ImportS71sRegressionTests {

    @MainActor
    private final class QuietSync: ImportSyncCoordinating {
        func checkEligibility() throws {}
        var isSyncInProgress: Bool { false }
        func pauseSync() throws {}
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>, hasChanges: Bool
        ) {}
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)"))
    }

    /// Con molti movimenti l'export iOS (pretty) supera i 50 MB dei file scelti dall'utente:
    /// l'Annulla di un Sostituisci deve comunque rileggere il backup automatico.
    @Test func undoReplaceReadsAutomaticBackupLargerThanUserFileLimit() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "s71s-reg-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: dir.appending(path: "s.sqlite"))])
        let storage = ImportBackupStorage(baseDirectory: dir.appending(path: "import"), diskSpaceProvider: { _ in 5_000_000_000 })
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: QuietSync())

        let full = try ImportReader.read(data: try fixture("backup-v2-full.json"))
        _ = try await applier.apply(
            plan: try ImportPlanner.plan(file: full, app: try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR"), options: ImportOptions(mode: .add)),
            userEmail: nil, currencyCode: "EUR"
        )
        let small = try ImportReader.read(data: try fixture("backup-v2-demo-roundtrip.json"))
        let replaced = try await applier.apply(
            plan: try ImportPlanner.plan(file: small, app: try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR"), options: ImportOptions(mode: .replace)),
            userEmail: nil, currencyCode: "EUR"
        )
        // Backup valido ma più grande del limite (spazi in coda = JSON ancora valido).
        let backupName = try #require(replaced.backupFileName)
        let url = try #require(storage.backupURL(named: backupName))
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(repeating: 0x20, count: ImportLimits.maxFileBytes))
        try handle.close()

        let undone = try await applier.undoLastImport()
        #expect(undone.counts.created.transactions == 1)
    }
}
