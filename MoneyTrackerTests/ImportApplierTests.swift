import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("ImportApplier (S-71c)", .serialized)
@MainActor
struct ImportApplierTests {

    // MARK: - Test Doubles & Helpers

    @MainActor
    private final class MockSyncCoordinator: ImportSyncCoordinating {
        var eligibilityError: Error? = nil
        var isSyncInProgress: Bool = false
        private(set) var pauseCount = 0
        private(set) var resumeCount = 0
        private(set) var isCurrentlyPaused = false
        private(set) var notifiedDirtyTransactionIds: Set<UUID> = []
        private(set) var notifiedDeletedAccountIds: Set<UUID> = []
        private(set) var notifiedCreatedAccountIds: Set<UUID> = []
        private(set) var notifyCallCount = 0

        func checkEligibility() throws {
            if let eligibilityError { throw eligibilityError }
        }

        func pauseSync() throws {
            try checkEligibility()
            pauseCount += 1
            isCurrentlyPaused = true
        }

        func resumeSync() {
            if isCurrentlyPaused {
                isCurrentlyPaused = false
                resumeCount += 1
            }
        }

        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>,
            deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>,
            hasChanges: Bool
        ) {
            guard hasChanges else { return }
            notifyCallCount += 1
            notifiedDirtyTransactionIds.formUnion(dirtyTransactionIds)
            notifiedDeletedAccountIds.formUnion(deletedAccountIds)
            notifiedCreatedAccountIds.formUnion(createdAccountIds)
        }
    }

    private final class FakeSyncRemote: SyncRemote, @unchecked Sendable {
        var accounts: [UUID: SBAccount] = [:]
        var transactions: [UUID: SBTransaction] = [:]
        var budgets: [UUID: SBBudget] = [:]
        var goals: [UUID: SBGoal] = [:]
        var rules: [UUID: SBRecurringRule] = [:]
        var splits: [UUID: SBSplit] = [:]
        var splitPayments: [UUID: SBSplitPayment] = [:]

        var upsertedTransactions: [UUID] = []
        var deletedAccounts: [UUID] = []
        var deletedTransactions: [UUID] = []

        func fetchIds(table: SyncTable, userId: UUID) async throws -> Set<UUID> {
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
            switch table {
            case .accounts:
                for row in rows as? [SBAccount] ?? [] { accounts[row.id] = row }
            case .transactions:
                for row in rows as? [SBTransaction] ?? [] {
                    transactions[row.id] = row
                    upsertedTransactions.append(row.id)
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
                deletedAccounts.append(contentsOf: ids)
            case .transactions:
                for id in ids { transactions.removeValue(forKey: id) }
                deletedTransactions.append(contentsOf: ids)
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

    private struct SyntheticFailure: Error {}

    private func makeContainer(in tempDir: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let storeURL = tempDir.appending(path: "store-\(UUID().uuidString).sqlite")
        let schema = Schema(versionedSchema: SchemaV3.self)
        let config = ModelConfiguration(schema: schema, url: storeURL)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeTempStorage(
        diskSpaceProvider: @escaping ImportBackupStorage.DiskSpaceProvider = { _ in 500 * 1_048_576 }
    ) throws -> (ImportBackupStorage, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "import-applier-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        return (ImportBackupStorage(baseDirectory: dir, diskSpaceProvider: diskSpaceProvider), dir)
    }

    private func cleanup(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suite = "import.applier.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private func fixtureData(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)")
        return try Data(contentsOf: url)
    }

    private func isoDate(_ value: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: value))
    }

    private func decimal(_ value: String) throws -> Decimal {
        try #require(Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")))
    }

    // MARK: - I9 & §11.1: Atomic Apply, Single Save, Round-Trip & Idempotency

    @Test func applyV2BackupIntoEmptyStoreIsSingleSaveAndRoundTripsIdentically() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let fixture = try fixtureData("backup-v2-full.json")
        let parsed = try ImportReader.read(data: fixture)
        let appBefore = try await applier.snapshotApp(userEmail: "backup@example.test", currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        let now = try isoDate("2026-11-29T10:00:00Z")
        let result = try await applier.apply(
            plan: plan,
            userEmail: "backup@example.test",
            currencyCode: "EUR",
            now: now
        )

        #expect(result.saveCount == 1)
        #expect(result.counts.created.accounts == 1)
        #expect(result.counts.created.categories == 1)
        #expect(result.counts.created.transactions == 1)
        #expect(result.counts.created.recurringRules == 1)
        #expect(result.counts.created.budgets == 1)
        #expect(result.counts.created.goals == 1)
        #expect(result.backupFileName != nil)
        #expect(result.journal != nil)
        #expect(sync.pauseCount == 1)
        #expect(sync.resumeCount == 1)
        #expect(!sync.isCurrentlyPaused)
        #expect(sync.notifyCallCount == 1)

        // Account balance computed via AccountBalanceCache matches 1234.56 - 12.34 = 1222.22
        let fetchedAccounts = try container.mainContext.fetch(FetchDescriptor<Account>())
        #expect(fetchedAccounts.count == 1)
        #expect(fetchedAccounts[0].currentBalance == (try decimal("1222.22")))

        // Case 2/3: Importing the exact same backup again (on a store matching its own export) is a no-op
        let appAfter = try await applier.snapshotApp(userEmail: "backup@example.test", currencyCode: "EUR")
        let ownExport = try BackupExport.encodeData(BackupExport(snapshot: appAfter, exportedAt: now))
        let reparsedOwn = try ImportReader.read(data: ownExport)
        let secondPlan = try ImportPlanner.plan(file: reparsedOwn, app: appAfter, options: ImportOptions(mode: .add))
        let secondResult = try await applier.apply(
            plan: secondPlan,
            userEmail: "backup@example.test",
            currencyCode: "EUR",
            now: now.addingTimeInterval(60)
        )
        #expect(secondResult.saveCount == 0)
        #expect(!secondResult.counts.hasAnyChanges)
        #expect(sync.notifyCallCount == 1)
    }

    @Test func fullDatasetExportImportIntoEmptyStoreReExportMatchesByteForByteAndPreservesPrecision() async throws {
        // §11.1: dati completi → export v2 → import in app vuota → export v2 identico (salvo exportedAt)
        // Verifica anche precisione Decimal: 123456789.12, 0.1, 1500
        let sourceStorage = try makeTempStorage()
        defer { cleanup(sourceStorage.1) }
        let sourceContainer = try makeContainer(in: sourceStorage.1)
        let srcCtx = sourceContainer.mainContext
        Category.seedIfNeeded(context: srcCtx)
        DemoDataSeeder.seedIfNeeded(context: srcCtx)

        let srcAccounts = try srcCtx.fetch(FetchDescriptor<Account>())
            .sorted { $0.id.uuidString < $1.id.uuidString }
        let baseCreatedAt = try isoDate("2026-01-01T00:00:00Z")
        for (idx, acc) in srcAccounts.enumerated() {
            acc.createdAt = baseCreatedAt.addingTimeInterval(TimeInterval(idx * 60))
        }
        let firstAcc = try #require(srcAccounts.first)
        let highPrecisionTx = Transaction(
            name: "Precisione",
            amount: try decimal("123456789.12"),
            type: .entrata,
            category: "Lavoro",
            categoryIcon: "briefcase.fill",
            date: try isoDate("2026-11-10T09:00:00Z"),
            account: firstAcc
        )
        highPrecisionTx.createdAt = try isoDate("2026-11-10T09:00:00Z")
        let tenthTx = Transaction(
            name: "Decimo",
            amount: try decimal("0.1"),
            type: .uscita,
            category: "Cibo",
            categoryIcon: "fork.knife",
            date: try isoDate("2026-11-11T09:00:00Z"),
            account: firstAcc
        )
        tenthTx.createdAt = try isoDate("2026-11-11T09:00:00Z")
        let jpyTx = Transaction(
            name: "Ramen",
            amount: try decimal("1500"),
            type: .uscita,
            category: "Cibo",
            categoryIcon: "fork.knife",
            date: try isoDate("2026-11-12T09:00:00Z"),
            account: firstAcc
        )
        jpyTx.createdAt = try isoDate("2026-11-12T09:00:00Z")
        let rule = RecurringRule(
            name: "Abbonamento",
            amount: try decimal("9.99"),
            type: "Uscita",
            category: "Abbonamenti",
            categoryIcon: "repeat.circle.fill",
            accountId: firstAcc.id,
            frequency: "mensile",
            startDate: try isoDate("2026-01-15T12:00:00Z"),
            materializedThrough: try isoDate("2026-11-15T12:00:00Z"),
            createdAt: try isoDate("2026-01-01T00:00:00Z")
        )
        rule.startDate = try isoDate("2026-01-15T12:00:00Z")
        rule.materializedThrough = try isoDate("2026-11-15T12:00:00Z")
        srcCtx.insert(highPrecisionTx)
        srcCtx.insert(tenthTx)
        srcCtx.insert(jpyTx)
        srcCtx.insert(rule)
        try srcCtx.save()

        let balancesBefore = Dictionary(
            try srcCtx.fetch(FetchDescriptor<Account>()).map { ($0.id, ($0.currentBalance, $0.futureBalance)) },
            uniquingKeysWith: { first, _ in first }
        )

        let exportTime = try isoDate("2026-11-29T10:00:00Z")
        let sourceApplier = ImportApplier(
            modelContainer: sourceContainer,
            storage: sourceStorage.0,
            syncCoordinator: MockSyncCoordinator()
        )
        let sourceSnap = try await sourceApplier.snapshotApp(userEmail: "user@example.test", currencyCode: "EUR")
        let exportedJSON = try BackupExport.encode(BackupExport(snapshot: sourceSnap, exportedAt: exportTime))

        // Import into a brand-new empty container
        let destStorage = try makeTempStorage()
        defer { cleanup(destStorage.1) }
        let destContainer = try makeContainer(in: destStorage.1)
        let destApplier = ImportApplier(
            modelContainer: destContainer,
            storage: destStorage.0,
            syncCoordinator: MockSyncCoordinator()
        )
        let parsed = try ImportReader.read(data: Data(exportedJSON.utf8))
        let destBefore = try await destApplier.snapshotApp(userEmail: "user@example.test", currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: destBefore, options: ImportOptions(mode: .add))
        let applyResult = try await destApplier.apply(
            plan: plan,
            userEmail: "user@example.test",
            currencyCode: "EUR",
            now: exportTime
        )
        #expect(applyResult.saveCount == 1)

        // Re-export and compare JSON files byte-for-byte (with deterministic id order for non-account arrays)
        let destAfter = try await destApplier.snapshotApp(userEmail: "user@example.test", currencyCode: "EUR")
        func canonicalJSON(from snapshot: ImportAppSnapshot) throws -> String {
            let sorted = ImportAppSnapshot(
                accounts: snapshot.accounts,
                categories: snapshot.categories.sorted { $0.id.uuidString < $1.id.uuidString },
                transactions: snapshot.transactions.sorted { $0.id.uuidString < $1.id.uuidString },
                recurringRules: snapshot.recurringRules.sorted { $0.id.uuidString < $1.id.uuidString },
                budgets: snapshot.budgets.sorted { $0.id.uuidString < $1.id.uuidString },
                goals: snapshot.goals.sorted { $0.id.uuidString < $1.id.uuidString },
                userEmail: snapshot.userEmail,
                currencyCode: snapshot.currencyCode
            )
            return try BackupExport.encode(BackupExport(snapshot: sorted, exportedAt: exportTime))
        }
        #expect(try canonicalJSON(from: destAfter) == canonicalJSON(from: sourceSnap))

        // Verify exact Decimal amounts and exact balances for every account
        let destTxs = try destContainer.mainContext.fetch(FetchDescriptor<Transaction>())
        #expect(destTxs.first(where: { $0.id == highPrecisionTx.id })?.amount == (try decimal("123456789.12")))
        #expect(destTxs.first(where: { $0.id == tenthTx.id })?.amount == (try decimal("0.1")))
        #expect(destTxs.first(where: { $0.id == jpyTx.id })?.amount == (try decimal("1500")))

        let destAccounts = try destContainer.mainContext.fetch(FetchDescriptor<Account>())
        for acc in destAccounts {
            let expected = try #require(balancesBefore[acc.id])
            #expect(acc.currentBalance == expected.0)
            #expect(acc.futureBalance == expected.1)
        }
    }

    @Test func atomicRollbackLeavesStoreUntouchedAndWritesNoJournalOnSaveFailure() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()

        // Seed initial state
        let ctx = container.mainContext
        let initialAccount = Account(name: "Originale", type: .conto, initialBalance: 500)
        ctx.insert(initialAccount)
        try ctx.save()

        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: sync,
            beforeSaveHook: { throw SyntheticFailure() }
        )

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .replace))

        await #expect(throws: ImportApplyError.persistenceFailed) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }

        // Sync lock MUST be released even on failure
        #expect(sync.pauseCount == 1)
        #expect(sync.resumeCount == 1)
        #expect(!sync.isCurrentlyPaused)
        #expect(sync.notifyCallCount == 0)

        // Store is completely unchanged, no journal written, temporary backup cleaned up
        let appAfter = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(appAfter.accounts.map(\.id) == [initialAccount.id])
        #expect(appAfter.transactions.isEmpty)
        #expect(storage.loadJournal() == nil)
        #expect(storage.listBackupFileNames().isEmpty)
    }

    // MARK: - I12: Respect materializedThrough without rematerializing

    @Test func preservesRecurringRuleMaterializedThroughWithoutRematerializing() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")

        let rules = try container.mainContext.fetch(FetchDescriptor<RecurringRule>())
        let txs = try container.mainContext.fetch(FetchDescriptor<Transaction>())

        #expect(rules.count == 1)
        #expect(rules[0].materializedThrough == (try isoDate("2026-11-22T12:00:00Z")))
        #expect(rules[0].startDate == (try isoDate("2026-11-01T12:00:00Z")))
        #expect(rules[0].endDate == (try isoDate("2027-11-01T12:00:00Z")))
        // Only the 1 transaction from the file exists — zero extra rematerialized occurrences
        #expect(txs.count == 1)
    }

    // MARK: - Collaudo rule: Replace NEVER deletes default categories, even if in categoriesToDelete

    @Test func replaceNeverDeletesDefaultCategoriesEvenWhenListedInCategoriesToDelete() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let ctx = container.mainContext
        Category.seedIfNeeded(context: ctx)
        let customCat = Category(name: "Hobby Speciale", icon: "star.fill", isDefault: false, sortOrder: 99)
        ctx.insert(customCat)
        try ctx.save()

        let allCategoriesBefore = try ctx.fetch(FetchDescriptor<MoneyTracker.Category>())
        let defaultIds = allCategoriesBefore.filter(\.isDefault).map(\.id)
        #expect(defaultIds.count == Category.defaults.count)

        // Deliberately put EVERY default category ID + custom category ID into categoriesToDelete
        let maliciousPlan = ImportPlan(
            mode: .replace,
            format: .backupV2,
            isAppEmpty: false,
            accountMappings: [],
            fallbackAccountId: nil,
            accountsToCreate: [],
            accountsToUpdate: [],
            accountsToDelete: [],
            categoriesToCreate: [],
            categoriesToUpdate: [],
            categoriesToDelete: defaultIds + [customCat.id],
            transactionsToCreate: [],
            transactionsToUpdate: [],
            transactionsToDelete: [],
            recurringRulesToCreate: [],
            recurringRulesToUpdate: [],
            recurringRulesToDelete: [],
            budgetsToCreate: [],
            budgetsToUpdate: [],
            budgetsToDelete: [],
            goalsToCreate: [],
            goalsToUpdate: [],
            goalsToDelete: [],
            alreadyPresent: ImportEntityCounts(),
            possibleDuplicates: ImportEntityCounts(),
            conflictsKeptApp: ImportEntityCounts(),
            invalidRows: [],
            warnings: []
        )

        let result = try await applier.apply(plan: maliciousPlan, userEmail: nil, currencyCode: "EUR")
        #expect(result.counts.deleted.categories == 1)

        let remaining = try ctx.fetch(FetchDescriptor<MoneyTracker.Category>())
        #expect(remaining.count == Category.defaults.count)
        #expect(!remaining.contains(where: { $0.id == customCat.id }))
        for defaultId in defaultIds {
            #expect(remaining.contains(where: { $0.id == defaultId }))
        }
    }

    // MARK: - I6 Cascade Safety: Deleting an account does not cascade-delete reassigned transactions

    @Test func replaceDeletingAccountPreservesTransactionsReassignedToSurvivingAccount() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let ctx = container.mainContext
        let oldAcc = Account(name: "Vecchio", type: .conto, initialBalance: 100)
        let keepAcc = Account(name: "Nuovo", type: .conto, initialBalance: 200)
        let movedTx = Transaction(name: "Spostato", amount: 25, type: .uscita, category: "Cibo", account: oldAcc)
        ctx.insert(oldAcc)
        ctx.insert(keepAcc)
        ctx.insert(movedTx)
        try ctx.save()

        let updatedTxSnap = ImportTransactionSnapshot(
            id: movedTx.id,
            name: movedTx.name,
            amount: movedTx.amount,
            type: movedTx.type,
            category: movedTx.category,
            categoryIcon: movedTx.categoryIcon,
            date: movedTx.date,
            isDone: true,
            accountId: keepAcc.id,
            accountName: keepAcc.name,
            createdAt: movedTx.createdAt
        )

        let plan = ImportPlan(
            mode: .replace,
            format: .backupV2,
            isAppEmpty: false,
            accountMappings: [],
            fallbackAccountId: nil,
            accountsToCreate: [],
            accountsToUpdate: [],
            accountsToDelete: [oldAcc.id],
            categoriesToCreate: [],
            categoriesToUpdate: [],
            categoriesToDelete: [],
            transactionsToCreate: [],
            transactionsToUpdate: [updatedTxSnap],
            transactionsToDelete: [],
            recurringRulesToCreate: [],
            recurringRulesToUpdate: [],
            recurringRulesToDelete: [],
            budgetsToCreate: [],
            budgetsToUpdate: [],
            budgetsToDelete: [],
            goalsToCreate: [],
            goalsToUpdate: [],
            goalsToDelete: [],
            alreadyPresent: ImportEntityCounts(),
            possibleDuplicates: ImportEntityCounts(),
            conflictsKeptApp: ImportEntityCounts(),
            invalidRows: [],
            warnings: []
        )

        let result = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        #expect(result.saveCount == 1)
        #expect(result.counts.deleted.accounts == 1)

        let finalAccounts = try ctx.fetch(FetchDescriptor<Account>())
        let finalTxs = try ctx.fetch(FetchDescriptor<Transaction>())
        #expect(finalAccounts.map(\.id) == [keepAcc.id])
        #expect(finalTxs.count == 1)
        #expect(finalTxs[0].id == movedTx.id)
        #expect(finalTxs[0].account?.id == keepAcc.id)
        #expect(finalAccounts[0].currentBalance == 175)
    }

    // MARK: - Localized «Importato» account & «Altro» category in all 7 languages

    @Test func localizesFallbackAccountAndAltroCategoryAcrossAllSevenLanguages() async throws {
        let expected: [(lang: String, accountName: String, altroName: String)] = [
            ("it", "Importato", "Altro"),
            ("en", "Imported", "Other"),
            ("de", "Importiert", "Sonstiges"),
            ("es", "Importado", "Otro"),
            ("fr", "Importé", "Autre"),
            ("ja", "インポート済み", "その他"),
            ("zh-Hans", "已导入", "其他"),
        ]

        let appBundle = Bundle(for: SyncService.self)
        for entry in expected {
            let lprojPath = try #require(appBundle.path(forResource: entry.lang, ofType: "lproj"))
            let langBundle = try #require(Bundle(path: lprojPath))
            #expect(ImportLocalization.fallbackAccountName(bundle: langBundle) == entry.accountName)
            #expect(ImportLocalization.defaultCategoryDisplayName(bundle: langBundle) == entry.altroName)
        }

        // Apply a file with 0 accounts and an uncategorized transaction using German bundle
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let dePath = try #require(appBundle.path(forResource: "de", ofType: "lproj"))
        let deBundle = try #require(Bundle(path: dePath))

        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: sync,
            localizationBundle: deBundle
        )

        let json = """
        {
          "exportedAt": "2026-11-29T10:00:00Z",
          "transactions": [
            {
              "id": "AA000000-0000-4000-8000-000000000001",
              "name": "Caffè",
              "amount": 2.50,
              "type": "Uscita",
              "category": "",
              "date": "2026-11-29T09:00:00Z",
              "isDone": true,
              "isFixed": false,
              "isTransfer": false,
              "notes": ""
            }
          ]
        }
        """
        let file = try ImportReader.read(data: Data(json.utf8))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: file, app: appBefore, options: ImportOptions(mode: .add))

        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")

        let accounts = try container.mainContext.fetch(FetchDescriptor<Account>())
        let categories = try container.mainContext.fetch(FetchDescriptor<MoneyTracker.Category>())
        #expect(accounts.count == 1)
        #expect(accounts[0].id == ImportPlanner.fallbackAccountId)
        #expect(accounts[0].name == "Importiert")
        #expect(categories.contains(where: { $0.name == "Altro" && $0.isDefault && $0.icon == "tray.fill" }))
    }

    // MARK: - I7, Q4 & Case 27: Private Backup, Retention (max 3 & 30d), Low Disk Space

    @Test func automaticBackupEnforcesRetentionLimitAnd30DayExpiryAndPrivateExclusion() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }

        let day0 = try isoDate("2026-10-01T10:00:00Z")
        let payload = Data("{\"formatVersion\":2}".utf8)

        let b1 = try storage.writeAutomaticBackup(data: payload, now: day0)
        let b2 = try storage.writeAutomaticBackup(data: payload, now: day0.addingTimeInterval(3_600))
        let b3 = try storage.writeAutomaticBackup(data: payload, now: day0.addingTimeInterval(7_200))
        let b4 = try storage.writeAutomaticBackup(data: payload, now: day0.addingTimeInterval(10_800))

        // Verify private backup file is excluded from iCloud/system backup
        let b4URL = try #require(storage.backupURL(named: b4))
        let resourceValues = try b4URL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(resourceValues.isExcludedFromBackup == true)

        // Retain max 3 backups
        storage.pruneBackups(now: day0.addingTimeInterval(11_000), keeping: b4)
        let afterCountPrune = storage.listBackupFileNames()
        #expect(afterCountPrune.count == 3)
        #expect(!afterCountPrune.contains(b1))
        #expect(afterCountPrune.contains(b2))
        #expect(afterCountPrune.contains(b3))
        #expect(afterCountPrune.contains(b4))

        // After 31 days, old backups are purged when a new backup is pruned
        let day31 = day0.addingTimeInterval(31 * 86_400)
        let b5 = try storage.writeAutomaticBackup(data: payload, now: day31)
        storage.pruneBackups(now: day31, keeping: b5)
        #expect(storage.listBackupFileNames() == [b5])
    }

    @Test func blocksImportWhenDiskSpaceIsInsufficientForBackupCase27() async throws {
        let (storage, tempDir) = try makeTempStorage(diskSpaceProvider: { _ in 512_000 }) // 500 KB < 2 MB
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        await #expect(throws: ImportApplyError.insufficientDiskSpace) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }

        #expect(sync.resumeCount == 1)
        #expect(!sync.isCurrentlyPaused)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Account>()) == 0)
        #expect(storage.loadJournal() == nil)
    }

    // MARK: - I8, Q1, Cases 25 & 26: Undo Add, Modified Detection, Undo Replace, 7-day Expiry

    @Test func undoAddDeletesCreatedRestoresUpdatedAndDetectsModifiedImportedTransactionsCase25() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        // Seed existing account + transaction that will be UPDATED by the import
        let ctx = container.mainContext
        let accId = try #require(UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
        let existingAcc = Account(name: "Vecchio Nome", type: .conto, initialBalance: 100, colorHex: "111111")
        existingAcc.id = accId
        existingAcc.createdAt = try isoDate("2026-01-02T03:04:05Z")

        let txId = try #require(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))
        let existingTx = Transaction(
            name: "Originale", amount: 50, type: .uscita,
            category: "Cibo", categoryIcon: "fork.knife",
            date: try isoDate("2026-11-23T09:30:00Z"), account: existingAcc
        )
        existingTx.id = txId
        existingTx.createdAt = try isoDate("2026-11-23T10:00:00Z")

        ctx.insert(existingAcc)
        ctx.insert(existingTx)
        try ctx.save()

        // Import backup-v2-full.json in .add + .useFile mode: updates existingAcc & existingTx, creates goal/budget/rule/category
        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(
            file: parsed,
            app: appBefore,
            options: ImportOptions(mode: .add, conflictResolution: .useFile)
        )
        let now = try isoDate("2026-11-29T12:00:00Z")
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: now)

        // Confirm update took place
        let updatedTx = try #require(try ctx.fetch(FetchDescriptor<Transaction>()).first(where: { $0.id == txId }))
        #expect(updatedTx.name == "Giroconto")
        #expect(try ctx.fetchCount(FetchDescriptor<Goal>()) == 1)

        // Case 25: User modifies the imported/updated transaction after import
        updatedTx.name = "Modificato dall'utente"
        updatedTx.amount = 99
        try ctx.save()

        let preview = try #require(try await applier.inspectUndo(now: now.addingTimeInterval(3_600)))
        #expect(preview.modifiedImportedTransactionsCount == 1)

        // Undo restores original values and removes newly created entities
        let undoResult = try await applier.undoLastImport(now: now.addingTimeInterval(3_600))
        #expect(undoResult.undoneMode == .add)
        #expect(undoResult.saveCount == 1)

        let restoredAcc = try #require(try ctx.fetch(FetchDescriptor<Account>()).first(where: { $0.id == accId }))
        #expect(restoredAcc.name == "Vecchio Nome")
        #expect(restoredAcc.initialBalance == 100)

        let restoredTx = try #require(try ctx.fetch(FetchDescriptor<Transaction>()).first(where: { $0.id == txId }))
        #expect(restoredTx.name == "Originale")
        #expect(restoredTx.amount == 50)

        #expect(try ctx.fetchCount(FetchDescriptor<Goal>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Budget>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<RecurringRule>()) == 0)

        // Journal consumed: second undo fails with .noUndoAvailable
        await #expect(throws: ImportApplyError.noUndoAvailable) {
            try await applier.undoLastImport(now: now.addingTimeInterval(3_700))
        }
    }

    @Test func undoReplaceReimportsAutomaticBackupAndRestoresExactStateCase26() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        // Seed initial state
        let ctx = container.mainContext
        Category.seedIfNeeded(context: ctx)
        let origAcc = Account(name: "Fineco", type: .conto, initialBalance: 1_000, colorHex: "123456")
        origAcc.createdAt = try isoDate("2026-01-01T00:00:00Z")
        let origTx = Transaction(
            name: "Affitto", amount: 750, type: .uscita,
            category: "Casa", categoryIcon: "house.fill",
            date: try isoDate("2026-11-05T12:00:00Z"), account: origAcc
        )
        origTx.createdAt = try isoDate("2026-11-05T12:00:00Z")
        let origRule = RecurringRule(
            name: "Affitto", amount: 750, type: "Uscita",
            category: "Casa", categoryIcon: "house.fill",
            accountId: origAcc.id, frequency: "mensile",
            startDate: try isoDate("2026-01-05T12:00:00Z"),
            materializedThrough: try isoDate("2026-11-05T12:00:00Z"),
            createdAt: try isoDate("2026-01-01T00:00:00Z")
        )
        origRule.startDate = try isoDate("2026-01-05T12:00:00Z")
        origRule.materializedThrough = try isoDate("2026-11-05T12:00:00Z")

        ctx.insert(origAcc)
        ctx.insert(origTx)
        ctx.insert(origRule)
        try ctx.save()

        let balanceBefore = origAcc.currentBalance
        #expect(balanceBefore == 250)

        // Replace everything with backup-v2-full.json
        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let replacePlan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .replace))
        let t0 = try isoDate("2026-11-29T12:00:00Z")
        _ = try await applier.apply(plan: replacePlan, userEmail: nil, currencyCode: "EUR", now: t0)

        #expect(try ctx.fetch(FetchDescriptor<Account>()).map(\.name) == ["Conto"])

        // Undo Replace -> reimports automatic backup in Replace mode (case 26)
        let undoResult = try await applier.undoLastImport(now: t0.addingTimeInterval(300))
        #expect(undoResult.undoneMode == .replace)
        #expect(undoResult.saveCount == 1)

        let restoredAccounts = try ctx.fetch(FetchDescriptor<Account>())
        let restoredTxs = try ctx.fetch(FetchDescriptor<Transaction>())
        let restoredRules = try ctx.fetch(FetchDescriptor<RecurringRule>())
        #expect(restoredAccounts.count == 1)
        #expect(restoredAccounts[0].id == origAcc.id)
        #expect(restoredAccounts[0].name == "Fineco")
        #expect(restoredAccounts[0].currentBalance == 250)
        #expect(restoredTxs.count == 1)
        #expect(restoredTxs[0].id == origTx.id)
        #expect(restoredRules.count == 1)
        #expect(restoredRules[0].id == origRule.id)
        #expect(restoredRules[0].materializedThrough == (try isoDate("2026-11-05T12:00:00Z")))
    }

    @Test func undoExpiresAfterSevenDaysWhileAutomaticBackupRemainsAvailableQ1() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        let t0 = try isoDate("2026-11-01T10:00:00Z")
        let applyResult = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: t0)
        let backupName = try #require(applyResult.backupFileName)

        // Day 6: still valid
        #expect(applier.activeJournal(now: t0.addingTimeInterval(6 * 86_400)) != nil)

        // Day 7 + 1 second: expired
        let after7Days = t0.addingTimeInterval(7 * 86_400 + 1)
        await #expect(throws: ImportApplyError.undoExpired) {
            try await applier.undoLastImport(now: after7Days)
        }
        #expect(storage.loadJournal() == nil)
        // Automatic backup file still remains on disk for recovery up to 30 days (Q1)
        #expect(storage.listBackupFileNames().contains(backupName))
    }

    // MARK: - I10 & Cases 21–24: Demo Mode, E2E Lock/Transition, Offline, Sync Timeout

    @Test func blocksImportInDemoModeCase22AndE2ELockedOrMigratingCase21() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let userId = UUID()
        let fakeRemote = FakeSyncRemote()
        let syncService = SyncService(
            remote: fakeRemote,
            userId: userId,
            defaults: defaults,
            e2eLaunchArguments: ["-E2EEnabled", "YES"],
            e2eBackupDirectory: tempDir.appending(path: "e2e-backup", directoryHint: .isDirectory)
        )
        let coordinator = LiveImportSyncCoordinator(syncService: syncService, mainContext: container.mainContext)
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: coordinator)

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let appBefore = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        // Case 22: Demo mode blocked
        defaults.set(true, forKey: SyncService.demoModeKey)
        await #expect(throws: ImportApplyError.demoModeNotAllowed) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        defaults.set(false, forKey: SyncService.demoModeKey)

        // Case 21a: E2E locked
        syncService.e2eLockReason = .needsSecret
        await #expect(throws: ImportApplyError.advancedProtectionLocked) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        syncService.e2eLockReason = nil

        // Case 21b: E2E activating / migrating
        syncService.isMigrating = true
        await #expect(throws: ImportApplyError.advancedProtectionTransitionInProgress) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        syncService.isMigrating = false

        // Case 21c: E2E migration marker persisted in defaults
        let marker = E2EMigrationMarker(
            direction: .enable,
            userId: userId,
            keyId: "key-1",
            startedAt: 1_700_000_000_000
        )
        defaults.set(try JSONEncoder().encode(marker), forKey: E2EMigrationMarker.defaultsKey)
        await #expect(throws: ImportApplyError.advancedProtectionTransitionInProgress) {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        defaults.removeObject(forKey: E2EMigrationMarker.defaultsKey)

        // Case 23: Offline succeeds and flags pending changes for later sync
        syncService.status = .offline
        let result = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        #expect(result.saveCount == 1)
        #expect(syncService.hasPendingChanges == true)
        #expect(!syncService.dirtyTransactionIds.isEmpty)
        #expect(!syncService.isMigrating)
    }

    @Test func waitsForActiveSyncAndTimesOutIfSyncDoesNotFinishCase24() async throws {
        let (storage, tempDir) = try makeTempStorage()
        defer { cleanup(tempDir) }
        let container = try makeContainer(in: tempDir)
        let sync = MockSyncCoordinator()
        sync.isSyncInProgress = true

        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let shortTimeoutApplier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: sync,
            syncWaitTimeout: 0.08,
            syncPollInterval: .milliseconds(15)
        )
        let appBefore = try await shortTimeoutApplier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: appBefore, options: ImportOptions(mode: .add))

        // 1. Timeout case (sync stays busy)
        await #expect(throws: ImportApplyError.syncInProgressTimeout) {
            try await shortTimeoutApplier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        #expect(sync.pauseCount == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Account>()) == 0)

        // 2. Sync completes before timeout -> apply proceeds cleanly
        let waitingApplier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: sync,
            syncWaitTimeout: 1.0,
            syncPollInterval: .milliseconds(15)
        )
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            sync.isSyncInProgress = false
        }
        let result = try await waitingApplier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        #expect(result.saveCount == 1)
        #expect(sync.pauseCount == 1)
        #expect(sync.resumeCount == 1)
    }

    // MARK: - §11.3: Sync integration (Add uploads new; Replace propagates deletions)

    @Test func syncIntegrationAddUploadsNewAndReplacePropagatesDeletions() async throws {
        let (storage, tempDir) = try makeTempStorage()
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
        let coordinator = LiveImportSyncCoordinator(syncService: syncService, mainContext: container.mainContext)
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: coordinator)

        // Seed initial account + tx and push to fake remote so baseline knows them
        let ctx = container.mainContext
        let oldAcc = Account(name: "Vecchio", type: .conto, initialBalance: 50)
        let oldTx = Transaction(name: "Vecchia spesa", amount: 10, type: .uscita, category: "Cibo", account: oldAcc)
        ctx.insert(oldAcc)
        ctx.insert(oldTx)
        try ctx.save()
        syncService.markTransactionDirty(oldTx.id)
        #expect(await syncService.push(context: ctx))
        #expect(fakeRemote.accounts.keys.contains(oldAcc.id))
        #expect(fakeRemote.transactions.keys.contains(oldTx.id))

        // 1. Add import -> only new transaction uploaded on push
        fakeRemote.upsertedTransactions.removeAll()
        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let snapshot1 = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let addPlan = try ImportPlanner.plan(file: parsed, app: snapshot1, options: ImportOptions(mode: .add))
        _ = try await applier.apply(plan: addPlan, userEmail: nil, currencyCode: "EUR")

        syncService.debounceTask?.cancel()
        #expect(await syncService.push(context: ctx))
        let importedTxId = try #require(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))
        #expect(fakeRemote.upsertedTransactions == [importedTxId])
        #expect(fakeRemote.accounts.count == 2)

        // 2. Replace import (only fixture remains) -> oldTx and oldAcc deletions propagate to fake remote
        let snapshot2 = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let replacePlan = try ImportPlanner.plan(file: parsed, app: snapshot2, options: ImportOptions(mode: .replace))
        _ = try await applier.apply(plan: replacePlan, userEmail: nil, currencyCode: "EUR")

        syncService.debounceTask?.cancel()
        #expect(await syncService.push(context: ctx))
        #expect(fakeRemote.deletedTransactions.contains(oldTx.id))
        #expect(fakeRemote.deletedAccounts.contains(oldAcc.id))
        #expect(fakeRemote.accounts.count == 1)
        #expect(fakeRemote.transactions.count == 1)
    }
}
