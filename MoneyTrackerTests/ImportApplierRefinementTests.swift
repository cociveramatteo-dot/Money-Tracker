import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("ImportApplier Refinements (S-71c1)", .serialized)
@MainActor
struct ImportApplierRefinementTests {

    // MARK: - Helpers

    private final class FakeSyncRemote: SyncRemote, @unchecked Sendable {
        var accounts: [UUID: SBAccount] = [:]
        var transactions: [UUID: SBTransaction] = [:]
        var budgets: [UUID: SBBudget] = [:]
        var goals: [UUID: SBGoal] = [:]
        var rules: [UUID: SBRecurringRule] = [:]
        var splits: [UUID: SBSplit] = [:]
        var splitPayments: [UUID: SBSplitPayment] = [:]

        var fetchIdsCount = 0
        var selectCount = 0
        var upsertCount = 0
        var upsertedTransactionIds: [UUID] = []

        func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
            fetchIdsCount += 1
            switch table {
            case .accounts: return Set(accounts.keys)
            case .transactions: return Set(transactions.keys)
            case .budgets: return Set(budgets.keys)
            case .goals: return Set(goals.keys)
            case .recurringRules: return Set(rules.keys)
            case .splits: return Set(splits.keys)
            case .splitPayments: return Set(splitPayments.keys)
            }
        }

        func select<Row: SyncRow>(table: SyncTable, userId: UUID) async throws -> [Row] {
            selectCount += 1
            switch table {
            case .accounts: return (Array(accounts.values) as? [Row]) ?? []
            case .transactions: return (Array(transactions.values) as? [Row]) ?? []
            case .budgets: return (Array(budgets.values) as? [Row]) ?? []
            case .goals: return (Array(goals.values) as? [Row]) ?? []
            case .recurringRules: return (Array(rules.values) as? [Row]) ?? []
            case .splits: return (Array(splits.values) as? [Row]) ?? []
            case .splitPayments: return (Array(splitPayments.values) as? [Row]) ?? []
            }
        }

        func upsert<Row: SyncRow>(_ rows: [Row], table: SyncTable, userId: UUID) async throws {
            upsertCount += 1
            switch table {
            case .accounts:
                for row in rows as? [SBAccount] ?? [] { accounts[row.id] = row }
            case .transactions:
                for row in rows as? [SBTransaction] ?? [] {
                    transactions[row.id] = row
                    upsertedTransactionIds.append(row.id)
                }
            case .budgets:
                for row in rows as? [SBBudget] ?? [] { budgets[row.id] = row }
            case .goals:
                for row in rows as? [SBGoal] ?? [] { goals[row.id] = row }
            case .recurringRules:
                for row in rows as? [SBRecurringRule] ?? [] { rules[row.id] = row }
            case .splits:
                for row in rows as? [SBSplit] ?? [] { splits[row.id] = row }
            case .splitPayments:
                for row in rows as? [SBSplitPayment] ?? [] { splitPayments[row.id] = row }
            }
        }

        func delete(ids: [UUID], table: SyncTable, userId: UUID) async throws {
            switch table {
            case .accounts:
                for id in ids { accounts.removeValue(forKey: id) }
            case .transactions:
                for id in ids { transactions.removeValue(forKey: id) }
            case .budgets:
                for id in ids { budgets.removeValue(forKey: id) }
            case .goals:
                for id in ids { goals.removeValue(forKey: id) }
            case .recurringRules:
                for id in ids { rules.removeValue(forKey: id) }
            case .splits:
                for id in ids { splits.removeValue(forKey: id) }
            case .splitPayments:
                for id in ids { splitPayments.removeValue(forKey: id) }
            }
        }

        func repairAccountLinks(_ links: [UUID: UUID], userId: UUID) async throws {}
    }

    /// Decoratore leggero attorno a `LiveImportSyncCoordinator` per osservare/simulare
    /// eventi sul main actor durante la pausa dell'import senza bloccare thread cooperativi.
    @MainActor
    private final class SpyLiveSyncCoordinator: ImportSyncCoordinating {
        let inner: LiveImportSyncCoordinator
        var onAfterPause: (@MainActor () -> Void)?
        var onBeforeApply: (@MainActor (_ dirtyIds: Set<UUID>) -> Void)?
        var onAfterCommitBeforeResume: (@MainActor () -> Void)?

        init(_ inner: LiveImportSyncCoordinator) {
            self.inner = inner
        }

        var isSyncInProgress: Bool { inner.isSyncInProgress }

        func checkEligibility() throws {
            try inner.checkEligibility()
        }

        func pauseSync() throws {
            try inner.pauseSync()
            onAfterPause?()
        }

        func prepareDirtyTransactionsBeforeApply(_ dirtyTransactionIds: Set<UUID>) {
            inner.prepareDirtyTransactionsBeforeApply(dirtyTransactionIds)
            onBeforeApply?(dirtyTransactionIds)
        }

        func recordPostApplySyncState(
            dirtyTransactionIds: Set<UUID>,
            deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>,
            hasChanges: Bool
        ) {
            inner.recordPostApplySyncState(
                dirtyTransactionIds: dirtyTransactionIds,
                deletedAccountIds: deletedAccountIds,
                createdAccountIds: createdAccountIds,
                hasChanges: hasChanges
            )
            onAfterCommitBeforeResume?()
        }

        func resumeSync() {
            inner.resumeSync()
        }

        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>,
            deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>,
            hasChanges: Bool
        ) {
            inner.notifyLocalImportApplied(
                dirtyTransactionIds: dirtyTransactionIds,
                deletedAccountIds: deletedAccountIds,
                createdAccountIds: createdAccountIds,
                hasChanges: hasChanges
            )
        }
    }

    private struct SyntheticSaveFailure: Error {}

    private final class LockedBox<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: Value

        nonisolated init(_ initial: Value) {
            self.storage = initial
        }

        nonisolated var value: Value {
            get {
                lock.lock()
                defer { lock.unlock() }
                return storage
            }
            set {
                lock.lock()
                storage = newValue
                lock.unlock()
            }
        }
    }

    private func makeContainer(in tempDir: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let storeURL = tempDir.appending(path: "store-\(UUID().uuidString).sqlite")
        let schema = Schema(versionedSchema: SchemaV3.self)
        let config = ModelConfiguration(schema: schema, url: storeURL)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeTempStorage(
        diskSpaceProvider: @escaping ImportBackupStorage.DiskSpaceProvider = { _ in 500 * 1_048_576 }
    ) -> (ImportBackupStorage, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "import-s71c1-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        return (ImportBackupStorage(baseDirectory: dir, diskSpaceProvider: diskSpaceProvider), dir)
    }

    private func cleanup(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suite = "import.s71c1.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private func fixtureData(_ name: String) throws -> Data {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let fixtureURL = testFileURL
            .deletingLastPathComponent()
            .appending(path: "Fixtures/import/\(name)")
        return try Data(contentsOf: fixtureURL)
    }

    private func isoDate(_ raw: String) throws -> Date {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        guard let date = fmt.date(from: raw) else {
            throw NSError(domain: "ImportApplierRefinementTests", code: 1)
        }
        return date
    }

    // MARK: - Point (1): Skip plain sync (syncOnForeground, background push, network return) & recurrences during import, then replay after resumeSync

    @Test func syncOnForegroundAndRecurrencesSkippedDuringImportAndReplayedAfterResume() async throws {
        let (storage, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let userId = UUID()
        defaults.set(userId.uuidString, forKey: SyncService.lastUserKey)

        let fakeRemote = FakeSyncRemote()
        let syncService = SyncService(
            remote: fakeRemote,
            userId: userId,
            defaults: defaults,
            e2eLaunchArguments: []
        )
        syncService.lastContext = container.mainContext

        let lifecycle = AppSyncLifecycleCoordinator()
        var foregroundSyncCount = 0
        var materializationCount = 0
        var backgroundPushCount = 0
        var replayTask: Task<Void, Never>?

        let runForeground: @MainActor (Bool) -> Task<Void, Never> = { afterLogin in
            Task { @MainActor in
                _ = await lifecycle.runForegroundSyncAndRecurrenceIfAllowed(
                    syncService: syncService,
                    afterLogin: afterLogin,
                    performSync: {
                        foregroundSyncCount += 1
                        await syncService.syncOnForeground(context: container.mainContext)
                    },
                    performMaterialization: {
                        materializationCount += 1
                    }
                )
            }
        }
        lifecycle.onReplayForegroundRefresh = { afterLogin in
            replayTask = runForeground(afterLogin)
        }

        let liveCoordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: container.mainContext,
            lifecycleCoordinator: lifecycle
        )
        let spy = SpyLiveSyncCoordinator(liveCoordinator)

        var sawMigratingWhilePaused = false
        var sawNilLastContextWhilePaused = false
        var foregroundSkippedDuringImport = false
        var backgroundSkippedDuringImport = false
        var remoteCallsDuringImport = -1

        // Simula syncOnForeground + ricalcolo ricorrenze + push in background che arrivano
        // mentre l'import è in corso (isMigrating == true).
        spy.onAfterPause = {
            sawMigratingWhilePaused = syncService.isMigrating
            sawNilLastContextWhilePaused = (syncService.lastContext == nil)

            Task { @MainActor in
                let ranForeground = await lifecycle.runForegroundSyncAndRecurrenceIfAllowed(
                    syncService: syncService,
                    afterLogin: false,
                    performSync: {
                        foregroundSyncCount += 1
                        await syncService.syncOnForeground(context: container.mainContext)
                    },
                    performMaterialization: {
                        materializationCount += 1
                    }
                )
                foregroundSkippedDuringImport = !ranForeground

                let ranBackground = await lifecycle.runBackgroundPushIfAllowed(syncService: syncService) {
                    backgroundPushCount += 1
                    _ = await syncService.pushResilient(context: container.mainContext)
                }
                backgroundSkippedDuringImport = !ranBackground
            }
        }
        spy.onAfterCommitBeforeResume = {
            remoteCallsDuringImport = fakeRemote.fetchIdsCount + fakeRemote.selectCount + fakeRemote.upsertCount
        }

        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: spy
        )

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))
        let importedTxId = try #require(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))

        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")

        #expect(sawMigratingWhilePaused == true)
        #expect(sawNilLastContextWhilePaused == true)
        #expect(foregroundSkippedDuringImport == true)
        #expect(backgroundSkippedDuringImport == true)
        #expect(remoteCallsDuringImport == 0)
        #expect(backgroundPushCount == 0)

        // Dopo resumeSync(): lucchetto rilasciato, lastContext ripristinato e syncOnForeground rilanciata.
        #expect(syncService.isMigrating == false)
        #expect(syncService.lastContext === container.mainContext)
        #expect(replayTask != nil)

        await replayTask?.value

        #expect(foregroundSyncCount == 1)
        #expect(materializationCount == 1)
        #expect(fakeRemote.upsertedTransactionIds.contains(importedTxId))
    }

    @Test func plainPullInProgressBlocksImportUntilFinishedCase24() async throws {
        let (storage, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let userId = UUID()
        let syncService = SyncService(
            remote: FakeSyncRemote(),
            userId: userId,
            defaults: defaults,
            e2eLaunchArguments: []
        )
        let lifecycle = AppSyncLifecycleCoordinator()
        let coordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: container.mainContext,
            lifecycleCoordinator: lifecycle
        )

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: coordinator,
            syncWaitTimeout: 0.08,
            syncPollInterval: .milliseconds(15)
        )
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        // Simula pull in chiaro attivo: SyncService.status resta .idle, ma lifecycle traccia l'operazione
        let pullTask = Task { @MainActor in
            _ = await lifecycle.runForegroundSyncAndRecurrenceIfAllowed(
                syncService: syncService,
                afterLogin: false,
                performSync: {
                    try? await Task.sleep(for: .milliseconds(250))
                },
                performMaterialization: {}
            )
        }
        await Task.yield()

        #expect(syncService.status == .idle)
        #expect(coordinator.isSyncInProgress == true)

        await #expect(throws: ImportApplyError.syncInProgressTimeout) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }

        await pullTask.value
        #expect(coordinator.isSyncInProgress == false)

        let result = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        syncService.debounceTask?.cancel()
        #expect(result.saveCount == 1)
    }

    @Test func networkReturnDuringPausedImportIsDeferredAndReplayedOnResume() throws {
        let (_, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let syncService = SyncService(
            remote: FakeSyncRemote(),
            userId: UUID(),
            defaults: defaults,
            e2eLaunchArguments: []
        )
        let lifecycle = AppSyncLifecycleCoordinator()
        var networkReturnReplayCount = 0
        lifecycle.onReplayNetworkReturnPush = {
            networkReturnReplayCount += 1
        }

        syncService.lastContext = container.mainContext
        syncService.status = .offline
        syncService.hasPendingChanges = true

        let coordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: container.mainContext,
            lifecycleCoordinator: lifecycle
        )

        try coordinator.pauseSync()
        #expect(syncService.isMigrating == true)
        // lastContext svuotato: il pathUpdateHandler di NWPathMonitor non può lanciare pushResilient durante la pausa
        #expect(syncService.lastContext == nil)

        // Simula il ritorno della rete mentre l'import è in corso
        syncService.status = .idle
        #expect(networkReturnReplayCount == 0)

        coordinator.resumeSync()
        #expect(syncService.isMigrating == false)
        #expect(syncService.lastContext === container.mainContext)
        #expect(networkReturnReplayCount == 1)
    }

    // MARK: - Point (2): dirtyTransactionIds merged BEFORE applyPlan

    @Test func dirtyTransactionIdsMergedBeforeApplyPlan() async throws {
        let (storage, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let userId = UUID()
        let syncService = SyncService(
            remote: FakeSyncRemote(),
            userId: userId,
            defaults: defaults,
            e2eLaunchArguments: []
        )
        let lifecycle = AppSyncLifecycleCoordinator()
        let coordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: container.mainContext,
            lifecycleCoordinator: lifecycle
        )

        let expectedTxId = try #require(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))
        let dirtyDuringApplySave = LockedBox<Set<UUID>>([])

        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: coordinator,
            beforeSaveHook: {
                if let isolated = UserDefaults(suiteName: suite),
                   let data = isolated.data(forKey: "syncService.dirtyTransactionIds"),
                   let ids = try? JSONDecoder().decode(Set<UUID>.self, from: data) {
                    dirtyDuringApplySave.value = ids
                }
            }
        )

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        #expect(syncService.dirtyTransactionIds.isEmpty)
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        syncService.debounceTask?.cancel()

        // Gli ID erano già uniti a dirtyTransactionIds PRIMA del commit SwiftData dentro applyPlan.
        #expect(dirtyDuringApplySave.value.contains(expectedTxId))
    }

    // MARK: - Point (4): AccountBalanceCache invalidated on MainActor after await of apply & undo

    @Test func balanceCacheInvalidatedOnMainActorAfterApplyAndUndo() async throws {
        let (storage, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let ctx = container.mainContext
        let accountId = try #require(UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
        let account = Account(name: "Conto", type: .conto, initialBalance: 1_000, colorHex: "1F7A5A")
        account.id = accountId
        ctx.insert(account)
        try ctx.save()

        AccountBalanceCache.shared.invalidateAll()
        #expect(account.currentBalance == 1_000)

        let syncService = SyncService(
            remote: FakeSyncRemote(),
            userId: UUID(),
            defaults: defaults,
            e2eLaunchArguments: []
        )
        let liveCoordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: ctx,
            lifecycleCoordinator: AppSyncLifecycleCoordinator()
        )
        let spy = SpyLiveSyncCoordinator(liveCoordinator)
        var cachedBeforeApply: Decimal?
        spy.onBeforeApply = { _ in
            cachedBeforeApply = AccountBalanceCache.shared.currentBalance(for: account)
        }

        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: spy
        )

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(
            file: parsed,
            app: appBefore,
            options: ImportOptions(mode: .add, conflictResolution: .useFile)
        )

        let t0 = try isoDate("2026-11-29T12:00:00Z")
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: t0)
        syncService.debounceTask?.cancel()

        #expect(cachedBeforeApply == 1_000)

        // La fixture aggiorna initialBalance a 1234.56 e aggiunge spesa 12.34 su Conto -> 1222.22
        let expectedAfterApply = Decimal(string: "1234.56")! - Decimal(string: "12.34")!
        let fetchedAfterApply = try #require(try ctx.fetch(FetchDescriptor<Account>()).first { $0.id == accountId })
        #expect(fetchedAfterApply.currentBalance == expectedAfterApply)

        _ = try await applier.undoLastImport(now: t0.addingTimeInterval(60))
        syncService.debounceTask?.cancel()

        let fetchedAfterUndo = try #require(try ctx.fetch(FetchDescriptor<Account>()).first { $0.id == accountId })
        #expect(fetchedAfterUndo.currentBalance == 1_000)
    }

    // MARK: - Point (3) & (5): Automatic backup BEFORE undoing Replace (+ cleanup on failure / low disk space)

    @Test func undoReplaceWritesAutomaticSafetyBackupPreservingPostImportData() async throws {
        let (storage, tempDir) = makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let ctx = container.mainContext
        Category.seedIfNeeded(context: ctx)
        let origAcc = Account(name: "Fineco", type: .conto, initialBalance: 1_000, colorHex: "123456")
        origAcc.createdAt = try isoDate("2026-01-01T00:00:00Z")
        let origTx = Transaction(
            name: "Affitto", amount: 750, type: .uscita,
            category: "Casa", categoryIcon: "house.fill",
            date: try isoDate("2026-11-05T12:00:00Z"), account: origAcc
        )
        ctx.insert(origAcc)
        ctx.insert(origTx)
        try ctx.save()

        let syncService = SyncService(
            remote: FakeSyncRemote(),
            userId: UUID(),
            defaults: defaults,
            e2eLaunchArguments: []
        )
        let coordinator = LiveImportSyncCoordinator(
            syncService: syncService,
            mainContext: ctx,
            lifecycleCoordinator: AppSyncLifecycleCoordinator()
        )
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: coordinator)

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let replacePlan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .replace))
        let t0 = try isoDate("2026-11-29T12:00:00Z")
        let applyResult = try await applier.apply(plan: replacePlan, userEmail: nil, currencyCode: "EUR", now: t0)
        syncService.debounceTask?.cancel()
        let preImportBackupName = try #require(applyResult.backupFileName)

        // L'utente crea un nuovo movimento DOPO l'import Sostituisci.
        let replacedAccount = try #require(try ctx.fetch(FetchDescriptor<Account>()).first)
        let postImportTx = Transaction(
            name: "Spesa creata dopo import",
            amount: Decimal(string: "42.50")!,
            type: .uscita,
            category: "Cibo",
            categoryIcon: "fork.knife",
            date: try isoDate("2026-11-29T13:00:00Z"),
            account: replacedAccount
        )
        ctx.insert(postImportTx)
        try ctx.save()

        // 1. Se manca spazio disco prima dell'Annulla Sostituisci → errore e nessun dato perso
        let lowSpaceStorage = ImportBackupStorage(
            baseDirectory: tempDir,
            diskSpaceProvider: { _ in 512 }
        )
        let lowSpaceApplier = ImportApplier(modelContainer: container, storage: lowSpaceStorage, syncCoordinator: coordinator)
        await #expect(throws: ImportApplyError.insufficientDiskSpace) {
            try await lowSpaceApplier.undoLastImport(now: t0.addingTimeInterval(3_600))
        }
        #expect(storage.loadJournal() != nil)
        #expect(try ctx.fetch(FetchDescriptor<Transaction>()).contains { $0.id == postImportTx.id })

        // 2. Se il salvataggio dell'Annulla fallisce → rollback e rimozione del backup pre-undo inutile
        let failingApplier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: coordinator,
            beforeSaveHook: { throw SyntheticSaveFailure() }
        )
        let backupsBeforeFailure = Set(storage.listBackupFileNames())
        await #expect(throws: ImportApplyError.persistenceFailed) {
            try await failingApplier.undoLastImport(now: t0.addingTimeInterval(3_700))
        }
        #expect(Set(storage.listBackupFileNames()) == backupsBeforeFailure)
        #expect(storage.loadJournal() != nil)

        // 3. Annulla Sostituisci riuscito → salva prima un backup automatico dello stato corrente
        //    (che conserva "Spesa creata dopo import") e ripristina lo stato pre-import.
        let undoResult = try await applier.undoLastImport(now: t0.addingTimeInterval(7_200))
        syncService.debounceTask?.cancel()

        #expect(undoResult.undoneMode == .replace)
        #expect(undoResult.saveCount == 1)
        let preUndoBackupName = try #require(undoResult.backupFileName)
        #expect(preUndoBackupName != preImportBackupName)

        let allBackups = storage.listBackupFileNames()
        #expect(allBackups.contains(preImportBackupName))
        #expect(allBackups.contains(preUndoBackupName))

        // Il DB live è tornato allo stato pre-import (Fineco + Affitto)
        let liveTxs = try ctx.fetch(FetchDescriptor<Transaction>())
        #expect(liveTxs.map(\.id) == [origTx.id])

        // Il backup pre-undo conserva integralmente il movimento creato dopo l'import!
        let safetyBackupData = try storage.readBackupData(named: preUndoBackupName)
        let safetyFile = try ImportReader.read(data: safetyBackupData)
        let preservedTx = try #require(safetyFile.transactions.first { $0.id == postImportTx.id })
        #expect(preservedTx.name == "Spesa creata dopo import")
        #expect(preservedTx.amount == Decimal(string: "42.50")!)
    }
}
