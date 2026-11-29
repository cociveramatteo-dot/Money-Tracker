import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Import dirty transaction rollback (S-71c2)")
@MainActor
struct ImportDirtyRollbackTests {
    private struct SaveFailure: Error {}

    @MainActor
    private struct Scenario {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "import-dirty-rollback-\(UUID())", directoryHint: .isDirectory)
        let defaultsSuite = "import.dirty.rollback.\(UUID())"
        let defaults: UserDefaults
        let container: ModelContainer
        let syncService: SyncService
        let coordinator: LiveImportSyncCoordinator
        let storage: ImportBackupStorage
        let file: ImportFile

        init() throws {
            defaults = try #require(UserDefaults(suiteName: defaultsSuite))
            let schema = Schema(versionedSchema: SchemaV3.self)
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            container = try ModelContainer(for: schema, configurations: [configuration])
            syncService = SyncService(
                remote: InMemoryRemote(), userId: UUID(), defaults: defaults, e2eLaunchArguments: []
            )
            coordinator = LiveImportSyncCoordinator(
                syncService: syncService,
                lifecycleCoordinator: AppSyncLifecycleCoordinator()
            )
            storage = ImportBackupStorage(baseDirectory: directory, diskSpaceProvider: { _ in 500 * 1_048_576 })
            let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appending(path: "Fixtures/import/backup-v2-full.json")
            file = try ImportReader.read(data: Data(contentsOf: fixture))
        }

        func applier(beforeSaveHook: (@Sendable () throws -> Void)? = nil) -> ImportApplier {
            ImportApplier(
                modelContainer: container,
                storage: storage,
                syncCoordinator: coordinator,
                beforeSaveHook: beforeSaveHook
            )
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: defaultsSuite)
            try? FileManager.default.removeItem(at: directory)
        }
    }

    @Test func failedApplyPreservesPreviousDirtyIds() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let applier = scenario.applier(beforeSaveHook: { throw SaveFailure() })
        let snapshot = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: scenario.file, app: snapshot, options: ImportOptions(mode: .add))
        try #require(!plan.transactionsToCreate.isEmpty)
        let dirtyBefore: Set<UUID> = [UUID()]
        scenario.syncService.dirtyTransactionIds = dirtyBefore

        await #expect(throws: ImportApplyError.persistenceFailed) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }

        #expect(scenario.syncService.dirtyTransactionIds == dirtyBefore)
    }

    @Test func failedUndoReplacePreservesPreviousDirtyIdsIncludingRestoredIds() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let context = scenario.container.mainContext
        let account = Account(name: "Fineco", type: .conto, initialBalance: 100, colorHex: "123456")
        let alreadyDirty = Transaction(name: "Affitto", amount: 10, type: .uscita, account: account)
        let clean = Transaction(name: "Spesa", amount: 20, type: .uscita, account: account)
        let alreadyDirtyId = alreadyDirty.id
        let cleanId = clean.id
        context.insert(account)
        context.insert(alreadyDirty)
        context.insert(clean)
        try context.save()

        let applier = scenario.applier()
        let snapshot = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: scenario.file, app: snapshot, options: ImportOptions(mode: .replace))
        let now = Date()
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: now)

        var dirtyBefore = scenario.syncService.dirtyTransactionIds
        dirtyBefore.insert(alreadyDirtyId)
        dirtyBefore.remove(cleanId)
        scenario.syncService.dirtyTransactionIds = dirtyBefore
        let failingApplier = scenario.applier(beforeSaveHook: { throw SaveFailure() })

        await #expect(throws: ImportApplyError.persistenceFailed) {
            try await failingApplier.undoLastImport(now: now.addingTimeInterval(60))
        }

        #expect(scenario.syncService.dirtyTransactionIds == dirtyBefore)
    }
}
