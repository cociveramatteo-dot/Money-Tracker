import Foundation
import Testing
@testable import MoneyTracker

@Suite("ImportPlanner — I2–I6, I11–I13, casi limite e invarianti")
struct ImportPlannerTests {
    private static let fixturesDir: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/import")

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func fixtureData(_ name: String) throws -> Data {
        try Data(contentsOf: Self.fixturesDir.appendingPathComponent(name))
    }

    private func dec(_ s: String) throws -> Decimal {
        try #require(Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")))
    }

    private func iso(_ s: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: s))
    }

    @Test func emptyAppImportsEverythingAndReimportingIsIdempotent() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-demo-roundtrip.json"))
        let emptyApp = ImportAppSnapshot(userEmail: "matteo@example.test", currencyCode: "EUR")

        let plan1 = try ImportPlanner.plan(file: file, app: emptyApp, options: ImportOptions(mode: .add), calendar: Self.utcCalendar)
        #expect(plan1.isAppEmpty == true)
        #expect(plan1.accountsToCreate.count == 2)
        #expect(plan1.categoriesToCreate.count == 4)
        #expect(plan1.transactionsToCreate.count == 4)
        #expect(plan1.recurringRulesToCreate.count == 1)
        #expect(plan1.budgetsToCreate.count == 1)
        #expect(plan1.goalsToCreate.count == 1)
        #expect(plan1.warnings.isEmpty)

        // Apply in memory, then re-import the exact same backup (cases 2 & 3, I3)
        let afterFirst = ImportPlanner.applying(plan1, to: emptyApp)
        let plan2 = try ImportPlanner.plan(file: file, app: afterFirst, options: ImportOptions(mode: .add), calendar: Self.utcCalendar)
        #expect(plan2.isAppEmpty == false)
        #expect(plan2.hasAnyChanges == false)
        #expect(plan2.totalToCreate == 0)
        #expect(plan2.totalToUpdate == 0)
        #expect(plan2.totalToDelete == 0)
        #expect(plan2.alreadyPresent.accounts == 2)
        #expect(plan2.alreadyPresent.transactions == 4)
        #expect(plan2.alreadyPresent.recurringRules == 1)
        #expect(plan2.alreadyPresent.budgets == 1)
        #expect(plan2.alreadyPresent.goals == 1)
    }

    @Test func rejectsReplaceModeForCSV() throws {
        let file = try ImportReader.read(data: try fixtureData("csv-it.csv"), timeZone: TimeZone(secondsFromGMT: 0)!)
        #expect(throws: ImportPlanError.replaceNotSupportedForCSV) {
            _ = try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .replace), calendar: Self.utcCalendar)
        }
    }

    @Test func handlesConflictsContentDuplicatesArchivedAccountAndWarnings() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-conflicts-and-duplicates.json"))
        let accId = try #require(UUID(uuidString: "A6000000-0000-4000-8000-000000000001"))
        let conflictTxId = try #require(UUID(uuidString: "D6000000-0000-4000-8000-000000000001"))
        let appDupTxId = try #require(UUID(uuidString: "D6000000-0000-4000-8000-000000000002"))
        let appBudgetId = try #require(UUID(uuidString: "B6000000-0000-4000-8000-000000000001"))

        let app = ImportAppSnapshot(
            accounts: [
                // Archived account with same ID as file (case 16)
                ImportAccountSnapshot(
                    id: accId, name: "Conto Principale", type: "Conto Bancario",
                    initialBalance: 1000, colorHex: "1F7A4D", isArchived: true,
                    createdAt: try iso("2026-01-01T00:00:00Z")
                )
            ],
            categories: [],
            transactions: [
                // Same ID as file, different amount (I5 conflict)
                ImportTransactionSnapshot(
                    id: conflictTxId, name: "Affitto", amount: 800, type: "Uscita",
                    category: "Casa", categoryIcon: "house.fill",
                    date: try iso("2026-11-01T10:00:00Z"), isDone: true, isFixed: true,
                    notes: "Nell'app", accountId: accId, createdAt: try iso("2026-01-01T00:00:00Z")
                ),
                // Different ID, same calendar day / type / amount / normalized name / account (I4 duplicate)
                ImportTransactionSnapshot(
                    id: appDupTxId, name: "Caffe al bar", amount: try dec("2.5"), type: "Uscita",
                    category: "Cibo", categoryIcon: "fork.knife",
                    date: try iso("2026-11-15T08:10:00Z"), isDone: true,
                    accountId: accId, createdAt: try iso("2026-11-15T08:10:00Z")
                )
            ],
            budgets: [
                // Different ID, same category+month+year+account (case 31)
                ImportBudgetSnapshot(
                    id: appBudgetId, category: "Cibo", categoryIcon: "fork.knife",
                    monthlyLimit: 300, month: 11, year: 2026,
                    accountId: accId, accountName: "Conto Principale",
                    createdAt: try iso("2026-11-01T00:00:00Z")
                )
            ],
            userEmail: "mio@example.test",
            currencyCode: "EUR"
        )

        // Default options: keepApp (I5), skip duplicates (I4)
        let defaultPlan = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(), calendar: Self.utcCalendar)
        #expect(defaultPlan.warnings.contains(.differentAccount(fileEmail: "altro@example.test", currentEmail: "mio@example.test")))
        #expect(defaultPlan.warnings.contains(.differentCurrency(fileCurrency: "USD", currentCurrency: "EUR")))
        #expect(defaultPlan.accountsToUpdate.isEmpty) // Archived account stays archived (case 16)
        #expect(defaultPlan.conflictsKeptApp.accounts == 1)
        #expect(defaultPlan.conflictsKeptApp.transactions == 1)
        #expect(defaultPlan.possibleDuplicates.transactions == 1)
        #expect(defaultPlan.possibleDuplicates.budgets == 1)
        #expect(defaultPlan.transactionsToCreate.count == 1)
        #expect(defaultPlan.transactionsToCreate[0].name == "Libro Swift")
        #expect(defaultPlan.budgetsToCreate.isEmpty)

        // With useFile + importPossibleDuplicates
        let overrideOptions = ImportOptions(
            mode: .add,
            conflictResolution: .useFile,
            importPossibleDuplicates: true
        )
        let overridePlan = try ImportPlanner.plan(file: file, app: app, options: overrideOptions, calendar: Self.utcCalendar)
        #expect(overridePlan.accountsToUpdate.count == 1)
        #expect(overridePlan.accountsToUpdate[0].isArchived == false)
        #expect(overridePlan.transactionsToUpdate.count == 1)
        #expect(overridePlan.transactionsToUpdate[0].amount == 850)
        #expect(overridePlan.transactionsToCreate.count == 2) // Duplicate + new
        #expect(overridePlan.budgetsToCreate.count == 1)
        #expect(overridePlan.possibleDuplicates.total == 0)
    }

    @Test func replaceModeAlignsByIdPreservesDefaultCategoriesAndSupportsUndoInvariant() throws {
        let originalFile = try ImportReader.read(data: try fixtureData("backup-v2-demo-roundtrip.json"))
        let emptyApp = ImportAppSnapshot(userEmail: "matteo@example.test", currencyCode: "EUR")
        let initialPlan = try ImportPlanner.plan(file: originalFile, app: emptyApp, calendar: Self.utcCalendar)
        let originalApp = ImportPlanner.applying(initialPlan, to: emptyApp)

        // Replace with a smaller file containing only 1 different account and 1 custom category
        let smallerFile = try ImportReader.read(data: try fixtureData("backup-v2-recurring-with-occurrences.json"))
        let replacePlan = try ImportPlanner.plan(file: smallerFile, app: originalApp, options: ImportOptions(mode: .replace), calendar: Self.utcCalendar)

        // All 2 original accounts deleted, 1 new account created
        #expect(replacePlan.accountsToDelete.count == 2)
        #expect(replacePlan.accountsToCreate.count == 1)
        // Custom category "Sport" deleted, but default categories (Cibo, Casa, Giroconto) MUST NEVER be deleted (§5.5)
        let sportId = try #require(UUID(uuidString: "C1000000-0000-4000-8000-000000000004"))
        #expect(replacePlan.categoriesToDelete == [sportId])
        #expect(replacePlan.transactionsToDelete.count == 4)
        #expect(replacePlan.transactionsToCreate.count == 2)
        #expect(replacePlan.recurringRulesToDelete.count == 1)
        #expect(replacePlan.recurringRulesToCreate.count == 1)
        #expect(replacePlan.budgetsToDelete.count == 1)
        #expect(replacePlan.goalsToDelete.count == 1)

        // Apply replace, then simulate Undo (I8: reimport original backup in Replace mode)
        let replacedApp = ImportPlanner.applying(replacePlan, to: originalApp)
        let undoPlan = try ImportPlanner.plan(file: originalFile, app: replacedApp, options: ImportOptions(mode: .replace), calendar: Self.utcCalendar)
        let restoredApp = ImportPlanner.applying(undoPlan, to: replacedApp)

        // Restored app has identical accounts, transactions, rules, budgets, goals and account balances (§11.1)
        #expect(Set(restoredApp.accounts.map(\.id)) == Set(originalApp.accounts.map(\.id)))
        #expect(Set(restoredApp.transactions.map(\.id)) == Set(originalApp.transactions.map(\.id)))
        #expect(Set(restoredApp.recurringRules.map(\.id)) == Set(originalApp.recurringRules.map(\.id)))
        #expect(Set(restoredApp.budgets.map(\.id)) == Set(originalApp.budgets.map(\.id)))
        #expect(Set(restoredApp.goals.map(\.id)) == Set(originalApp.goals.map(\.id)))

        for acc in originalApp.accounts {
            let beforeBal = accountBalance(acc.id, in: originalApp)
            let afterBal = accountBalance(acc.id, in: restoredApp)
            #expect(beforeBal == afterBal)
        }
    }

    @Test func skipsExistingRecurringRuleAndItsOccurrencesInAddMode() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-recurring-with-occurrences.json"))
        let acc = file.accounts[0]
        let existingRule = file.recurringRules[0]
        // App already has the rule, even if occurrences differ or aren't matched by ID yet (case 18)
        let app = ImportAppSnapshot(accounts: [acc], recurringRules: [existingRule])

        let plan = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .add), calendar: Self.utcCalendar)
        #expect(plan.recurringRulesToCreate.isEmpty)
        #expect(plan.alreadyPresent.recurringRules == 1)
        #expect(plan.transactionsToCreate.isEmpty)
        #expect(plan.alreadyPresent.transactions == 2)
    }

    @Test func recomposesV1TransfersAndDowngradesOrphanLegs() throws {
        let file = try ImportReader.read(data: try fixtureData("legacy-v1-transfers-recompose.json"))
        let plan = try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utcCalendar)

        let byId = Dictionary(uniqueKeysWithValues: plan.transactionsToCreate.map { ($0.id.uuidString, $0) })
        let leg1 = try #require(byId["21000000-0000-4000-8000-000000000001"])
        let leg2 = try #require(byId["21000000-0000-4000-8000-000000000002"])
        #expect(leg1.isTransfer == true)
        #expect(leg2.isTransfer == true)
        #expect(!leg1.transferGroupId.isEmpty)
        #expect(leg1.transferGroupId == leg2.transferGroupId)

        // Pair > 5s apart and single leg become non-transfer movements with orphan warnings
        let slow1 = try #require(byId["21000000-0000-4000-8000-000000000003"])
        let slow2 = try #require(byId["21000000-0000-4000-8000-000000000004"])
        let orphan = try #require(byId["21000000-0000-4000-8000-000000000005"])
        #expect(slow1.isTransfer == false)
        #expect(slow2.isTransfer == false)
        #expect(orphan.isTransfer == false)
        #expect(plan.warnings.contains(.orphanTransferLeg(transactionId: slow1.id, name: "Trasf lento")))
        #expect(plan.warnings.contains(.orphanTransferLeg(transactionId: slow2.id, name: "Trasf lento")))
        #expect(plan.warnings.contains(.orphanTransferLeg(transactionId: orphan.id, name: "Gamba sola")))
    }

    @Test func downgradesV2OrphanTransferLegWithWarning() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-orphan-transfer.json"))
        let plan = try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utcCalendar)
        #expect(plan.transactionsToCreate.count == 1)
        let tx = plan.transactionsToCreate[0]
        #expect(tx.isTransfer == false)
        #expect(tx.transferGroupId == "")
        #expect(plan.warnings.contains(.orphanTransferLeg(transactionId: tx.id, name: "Giroconto orfano")))
    }

    @Test func handlesAmbiguousV1AccountsNullAccountAndSyntheticFallbackAccount() throws {
        let file = try ImportReader.read(data: try fixtureData("legacy-v1-ambiguous-accounts-and-null.json"))
        let plan = try ImportPlanner.plan(file: file, app: ImportAppSnapshot(), options: ImportOptions(mode: .add), calendar: Self.utcCalendar)

        #expect(plan.warnings.contains(.ambiguousAccountName(name: "Carta")))
        let firstCartaId = try #require(UUID(uuidString: "12000000-0000-4000-8000-000000000001"))
        let byName = Dictionary(uniqueKeysWithValues: plan.transactionsToCreate.map { ($0.name, $0) })
        // Ambiguous name maps to first matching account (case 14)
        #expect(byName["Ambiguo"]?.accountId == firstCartaId)
        // Null account falls back to first non-archived account (case 15)
        #expect(byName["Senza conto"]?.accountId == firstCartaId)

        // When BOTH app and file have 0 accounts, planner synthesizes "Importato" account (§5.1)
        let noAccountsJSON = """
        {
          "exportedAt": "2026-11-29T10:00:00Z",
          "accounts": [],
          "transactions": [{
            "id": "22000000-0000-4000-8000-000000000099",
            "name": "Contanti sparsi",
            "amount": 12,
            "type": "Uscita",
            "category": "Cibo",
            "date": "2026-11-20T10:00:00Z",
            "isDone": true,
            "accountName": null
          }]
        }
        """
        let noAccFile = try ImportReader.read(data: Data(noAccountsJSON.utf8))
        let fallbackPlan = try ImportPlanner.plan(file: noAccFile, app: ImportAppSnapshot(), calendar: Self.utcCalendar)
        #expect(fallbackPlan.accountsToCreate.count == 1)
        #expect(fallbackPlan.accountsToCreate[0].name == "Importato")
        #expect(fallbackPlan.transactionsToCreate[0].accountId == fallbackPlan.accountsToCreate[0].id)
    }

    @Test func honorsPreviewAccountMappingOverrides() throws {
        let file = try ImportReader.read(data: try fixtureData("csv-it.csv"), timeZone: TimeZone(secondsFromGMT: 0)!)
        let existingAccId = try #require(UUID(uuidString: "99000000-0000-4000-8000-000000000001"))
        let app = ImportAppSnapshot(accounts: [
            ImportAccountSnapshot(
                id: existingAccId, name: "Banca Mia", type: "Conto Bancario",
                initialBalance: 500, createdAt: try iso("2026-01-01T00:00:00Z")
            )
        ])

        let csvMainAcc = try #require(file.accounts.first { $0.name == "Conto Principale" })
        let options = ImportOptions(
            mode: .add,
            accountMappingOverrides: [csvMainAcc.id: .existing(existingAccId)]
        )
        let plan = try ImportPlanner.plan(file: file, app: app, options: options, calendar: Self.utcCalendar)
        #expect(plan.accountsToCreate.map(\.name) == ["Contanti"])
        let bonus = try #require(plan.transactionsToCreate.first { $0.name == "=Bonus, trimestrale" })
        #expect(bonus.accountId == existingAccId)
    }

    @Test func csvDuplicateDetectionMatchesExistingAppTransactionsByContent() throws {
        let utc = TimeZone(secondsFromGMT: 0)!
        let file = try ImportReader.read(data: try fixtureData("csv-en.csv"), timeZone: utc)
        let accId = try #require(UUID(uuidString: "88000000-0000-4000-8000-000000000001"))
        let app = ImportAppSnapshot(
            accounts: [
                ImportAccountSnapshot(
                    id: accId, name: "Main Account", type: "Conto Bancario",
                    initialBalance: 1000, createdAt: try iso("2026-01-01T00:00:00Z")
                )
            ],
            transactions: [
                ImportTransactionSnapshot(
                    id: try #require(UUID(uuidString: "88000000-0000-4000-8000-000000000010")),
                    name: "groceries", amount: try dec("54.30"), type: "Uscita",
                    category: "Cibo", date: try iso("2026-11-28T15:00:00Z"),
                    accountId: accId, createdAt: try iso("2026-11-28T15:00:00Z")
                )
            ]
        )

        let plan = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .add), calendar: Self.utcCalendar)
        #expect(plan.possibleDuplicates.transactions == 1)
        #expect(plan.transactionsToCreate.count == 1)
        #expect(plan.transactionsToCreate[0].name == "Salary")
    }

    @Test @MainActor func backupV2RoundTripProducesIdenticalExportJSONExceptTimestamp() throws {
        let originalData = try fixtureData("backup-v2-demo-roundtrip.json")
        let parsed = try ImportReader.read(data: originalData)
        let plan = try ImportPlanner.plan(file: parsed, app: ImportAppSnapshot(), calendar: Self.utcCalendar)
        let restored = ImportPlanner.applying(plan, to: ImportAppSnapshot(userEmail: parsed.userEmail, currencyCode: parsed.currencyCode ?? "EUR"))

        // Re-encode restored snapshot through real BackupExport (same path as S-71a)
        var accountsById: [UUID: Account] = [:]
        let accounts: [Account] = restored.accounts.map { snap in
            let acc = Account(
                name: snap.name,
                type: AccountType(rawValue: snap.type) ?? .conto,
                initialBalance: snap.initialBalance,
                colorHex: snap.colorHex,
                isExcludedFromTotal: snap.isExcludedFromTotal
            )
            acc.id = snap.id
            acc.isArchived = snap.isArchived
            acc.createdAt = snap.createdAt
            accountsById[snap.id] = acc
            return acc
        }
        let categories: [MoneyTracker.Category] = restored.categories.map { snap in
            let cat = MoneyTracker.Category(name: snap.name, icon: snap.icon, isDefault: snap.isDefault, sortOrder: snap.sortOrder)
            cat.id = snap.id
            cat.createdAt = snap.createdAt
            return cat
        }
        let transactions: [Transaction] = restored.transactions.map { snap in
            let tx = Transaction(
                name: snap.name,
                amount: snap.amount,
                type: TransactionType(rawValue: snap.type) ?? .uscita,
                category: snap.category,
                categoryIcon: snap.categoryIcon,
                date: snap.date,
                isDone: snap.isDone,
                isFixed: snap.isFixed,
                isTransfer: snap.isTransfer,
                transferGroupId: snap.transferGroupId,
                notes: snap.notes,
                recurringFrequency: snap.recurringFrequency,
                templateId: snap.templateId,
                account: snap.accountId.flatMap { accountsById[$0] }
            )
            tx.id = snap.id
            tx.createdAt = snap.createdAt
            return tx
        }
        let rules: [RecurringRule] = restored.recurringRules.map { snap in
            let rule = RecurringRule(
                id: snap.id, name: snap.name, amount: snap.amount, type: snap.type,
                category: snap.category, categoryIcon: snap.categoryIcon, notes: snap.notes,
                isFixed: snap.isFixed, accountId: snap.accountId, frequency: snap.frequency,
                startDate: snap.startDate, endDate: snap.endDate,
                exceptionsJSON: snap.exceptionsJSON, materializedThrough: snap.materializedThrough,
                createdAt: snap.createdAt
            )
            rule.startDate = snap.startDate
            rule.endDate = snap.endDate
            rule.materializedThrough = snap.materializedThrough
            return rule
        }
        let budgets: [Budget] = restored.budgets.map { snap in
            let b = Budget(
                category: snap.category, categoryIcon: snap.categoryIcon,
                monthlyLimit: snap.monthlyLimit, month: snap.month, year: snap.year,
                account: snap.accountId.flatMap { accountsById[$0] }
            )
            b.id = snap.id
            b.createdAt = snap.createdAt
            return b
        }
        let goals: [Goal] = restored.goals.map { snap in
            let g = Goal(
                name: snap.name, targetAmount: snap.targetAmount, currentAmount: snap.currentAmount,
                emoji: snap.emoji, deadline: snap.deadline
            )
            g.id = snap.id
            g.isCompleted = snap.isCompleted
            g.createdAt = snap.createdAt
            return g
        }

        let reencoded = BackupExport(
            accounts: accounts, categories: categories, transactions: transactions,
            recurringRules: rules, budgets: budgets, goals: goals,
            exportedAt: try #require(parsed.exportedAt),
            userEmail: restored.userEmail,
            currencyCode: restored.currencyCode,
            platform: parsed.platform ?? "ios"
        )
        let reencodedJSON = try BackupExport.encode(reencoded)
        let reparsed = try ImportReader.read(data: Data(reencodedJSON.utf8))
        #expect(reparsed == parsed)
    }

    private func accountBalance(_ accountId: UUID, in app: ImportAppSnapshot) -> Decimal {
        let initial = app.accounts.first { $0.id == accountId }?.initialBalance ?? 0
        let delta = app.transactions
            .filter { $0.accountId == accountId && $0.isDone }
            .reduce(Decimal(0)) { acc, tx in
                acc + (tx.type == "Entrata" ? tx.amount : -tx.amount)
            }
        return initial + delta
    }
}
