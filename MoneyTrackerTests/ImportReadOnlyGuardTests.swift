import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Cintura interna: in sola lettura (prova scaduta) ImportApplier non scrive e non annulla, anche se la UI fosse aggirata.
@Suite("Import read-only guard (collaudo notte S-92)", .serialized)
@MainActor
struct ImportReadOnlyGuardTests {
    private final class StubCoordinator: ImportSyncCoordinating {
        var isSyncInProgress: Bool { false }
        var touched = 0
        func checkEligibility() throws { touched += 1 }
        func pauseSync() throws { touched += 1 }
        func resumeSync() {}
        func notifyLocalImportApplied(dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>, createdAccountIds: Set<UUID>, hasChanges: Bool) {}
    }

    @Test("apply and undo throw readOnlyAccess and leave the store empty when expired")
    func importBlockedInReadOnly() async throws {
        #if DEBUG
        let dir = FileManager.default.temporaryDirectory.appending(path: "import-ro-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: dir.appending(path: "s.sqlite"))])
        let storage = ImportBackupStorage(baseDirectory: dir.appending(path: "b"), diskSpaceProvider: { _ in 500 * 1_048_576 })
        let sync = StubCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/import/backup-v2-full.json")
        let parsed = try ImportReader.read(data: try Data(contentsOf: url))
        let snap = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: snap, options: ImportOptions(mode: .add))

        let shared = EntitlementStore.shared
        FullAccessGate.enforceInTests = true
        defer {
            FullAccessGate.enforceInTests = false
            shared.setDebugForceAccess(nil)
            shared.presentedPaywallContext = nil
        }
        shared.setDebugForceAccess("expired")
        await #expect(throws: ImportApplyError.readOnlyAccess) {
            _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        await #expect(throws: ImportApplyError.readOnlyAccess) {
            _ = try await applier.undoLastImport()
        }
        #expect(sync.touched == 0)
        #expect(try container.mainContext.fetch(FetchDescriptor<Account>()).isEmpty)
        #expect(try container.mainContext.fetch(FetchDescriptor<Transaction>()).isEmpty)
        #endif
    }
}
