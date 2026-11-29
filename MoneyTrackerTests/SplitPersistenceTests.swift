import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("S-80b — Modelli Split/SplitPayment, adattatore, clearLocalStore e migrazione V3→V4", .serialized)
@MainActor
struct SplitPersistenceTests {

    private func dec(_ s: String) throws -> Decimal {
        try #require(Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")))
    }

    private func makeTempStoreDir(prefix: String) throws -> (dir: URL, storeURL: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent("test.store"))
    }

    // MARK: - 1. Disk Migration V3 → V4 (Lightweight, Additive Only)

    @Test("Migrazione lightweight su disco V3 → V4 mantiene conteggi e importi identici")
    func migratesV3DiskStoreToV4Lightweight() throws {
        let (dir, url) = try makeTempStoreDir(prefix: "MigrationV3V4")
        defer { try? FileManager.default.removeItem(at: dir) }

        let t0 = Date(timeIntervalSince1970: 1_760_000_000)
        let t1 = Date(timeIntervalSince1970: 1_760_086_400)
        let t2 = Date(timeIntervalSince1970: 1_760_172_800)

        struct SeededIDs {
            let accountMain: UUID
            let accountCash: UUID
            let txExpense: UUID
            let txIncome: UUID
            let txPlanned: UUID
            let txTransfer: UUID
            let rule: UUID
            let budget: UUID
            let goal: UUID
            let category: UUID
        }

        func seedV3() throws -> SeededIDs {
            let schema = Schema(versionedSchema: SchemaV3.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url)
            )
            let ctx = container.mainContext

            let accMain = Account(name: "Principale", type: .conto, initialBalance: try dec("1234.56"))
            let accCash = Account(name: "Contanti", type: .contanti, initialBalance: try dec("75.10"), isExcludedFromTotal: true)
            ctx.insert(accMain)
            ctx.insert(accCash)

            let txExpense = Transaction(
                name: "Cena pizzeria",
                amount: try dec("80.00"),
                type: .uscita,
                category: "Cibo",
                categoryIcon: "fork.knife",
                date: t0,
                isDone: true,
                isFixed: false,
                notes: "Con amici",
                account: accMain
            )
            let txIncome = Transaction(
                name: "Stipendio",
                amount: try dec("2150.75"),
                type: .entrata,
                category: "Lavoro",
                categoryIcon: "briefcase",
                date: t1,
                isDone: true,
                account: accMain
            )
            let txPlanned = Transaction(
                name: "Affitto",
                amount: try dec("650.01"),
                type: .uscita,
                category: "Casa",
                categoryIcon: "house",
                date: t2,
                isDone: false,
                isFixed: true,
                recurringFrequency: "mensile",
                templateId: UUID().uuidString,
                account: accMain
            )
            let txTransfer = Transaction(
                name: "Prelievo",
                amount: try dec("50.00"),
                type: .uscita,
                category: "Trasferimento",
                categoryIcon: "arrow.left.arrow.right",
                date: t1,
                isDone: true,
                isTransfer: true,
                transferGroupId: UUID().uuidString,
                account: accMain
            )
            ctx.insert(txExpense)
            ctx.insert(txIncome)
            ctx.insert(txPlanned)
            ctx.insert(txTransfer)

            let rule = RecurringRule(
                name: "Abbonamento",
                amount: try dec("12.99"),
                type: "Uscita",
                category: "Svago",
                categoryIcon: "tv",
                isFixed: true,
                accountId: accMain.id,
                frequency: "mensile",
                startDate: t0
            )
            ctx.insert(rule)

            let budget = Budget(
                category: "Cibo",
                categoryIcon: "fork.knife",
                monthlyLimit: try dec("300.05"),
                month: 11,
                year: 2026,
                account: accMain
            )
            ctx.insert(budget)

            let goal = Goal(
                name: "Fondo",
                targetAmount: try dec("5000.50"),
                currentAmount: try dec("1250.25"),
                emoji: "star"
            )
            ctx.insert(goal)

            let category = MoneyTracker.Category(name: "ExtraV3", icon: "sparkles", isDefault: false, sortOrder: 99)
            ctx.insert(category)

            try ctx.save()
            return SeededIDs(
                accountMain: accMain.id,
                accountCash: accCash.id,
                txExpense: txExpense.id,
                txIncome: txIncome.id,
                txPlanned: txPlanned.id,
                txTransfer: txTransfer.id,
                rule: rule.id,
                budget: budget.id,
                goal: goal.id,
                category: category.id
            )
        }

        let ids = try seedV3()

        // Riapre lo stesso store su disco con SchemaV4 + MoneyTrackerMigrationPlan
        do {
            let v4Schema = Schema(versionedSchema: SchemaV4.self)
            let v4Container = try ModelContainer(
                for: v4Schema,
                migrationPlan: MoneyTrackerMigrationPlan.self,
                configurations: ModelConfiguration(schema: v4Schema, url: url)
            )
            let ctx = v4Container.mainContext

            let accounts = try ctx.fetch(FetchDescriptor<Account>())
            #expect(accounts.count == 2)
            let main = try #require(accounts.first { $0.id == ids.accountMain })
            #expect(main.name == "Principale")
            #expect(main.initialBalance == (try dec("1234.56")))
            #expect(main.transactions.count == 4)
            let cash = try #require(accounts.first { $0.id == ids.accountCash })
            #expect(cash.initialBalance == (try dec("75.10")))
            #expect(cash.isExcludedFromTotal == true)

            let txs = try ctx.fetch(FetchDescriptor<Transaction>())
            #expect(txs.count == 4)
            #expect(txs.first { $0.id == ids.txExpense }?.amount == (try dec("80.00")))
            #expect(txs.first { $0.id == ids.txIncome }?.amount == (try dec("2150.75")))
            #expect(txs.first { $0.id == ids.txPlanned }?.amount == (try dec("650.01")))
            #expect(txs.first { $0.id == ids.txPlanned }?.isDone == false)
            #expect(txs.first { $0.id == ids.txTransfer }?.amount == (try dec("50.00")))
            #expect(txs.first { $0.id == ids.txTransfer }?.isTransfer == true)

            let rules = try ctx.fetch(FetchDescriptor<RecurringRule>())
            #expect(rules.count == 1)
            #expect(rules.first?.id == ids.rule)
            #expect(rules.first?.amount == (try dec("12.99")))

            let budgets = try ctx.fetch(FetchDescriptor<Budget>())
            #expect(budgets.count == 1)
            #expect(budgets.first?.id == ids.budget)
            #expect(budgets.first?.monthlyLimit == (try dec("300.05")))

            let goals = try ctx.fetch(FetchDescriptor<Goal>())
            #expect(goals.count == 1)
            #expect(goals.first?.id == ids.goal)
            #expect(goals.first?.targetAmount == (try dec("5000.50")))
            #expect(goals.first?.currentAmount == (try dec("1250.25")))

            let categories = try ctx.fetch(FetchDescriptor<MoneyTracker.Category>())
            #expect(categories.count == 1)
            #expect(categories.first?.id == ids.category)

            // Tabelle nuove vuote subito dopo migrazione additiva
            #expect(try ctx.fetchCount(FetchDescriptor<Split>()) == 0)
            #expect(try ctx.fetchCount(FetchDescriptor<SplitPayment>()) == 0)

            // Scrittura dei nuovi modelli nello store migrato
            let pMarco = SplitParticipant(name: "Marco", order: 0)
            let pAnna = SplitParticipant(name: "Anna", order: 1)
            let split = Split(
                expenseTransactionId: ids.txExpense,
                mode: SplitLimits.modeEqual,
                includeMe: true,
                participants: [pMarco, pAnna],
                createdAt: t0
            )
            let payment = SplitPayment(
                splitId: split.id,
                participantId: pMarco.id,
                kind: SplitLimits.paymentKindOffset,
                amount: try dec("26.66"),
                date: t1,
                createdAt: t1
            )
            ctx.insert(split)
            ctx.insert(payment)
            try ctx.save()
        }

        // Seconda riapertura da disco: i dati esistenti e i nuovi split persistono intatti
        let reopenedSchema = Schema(versionedSchema: SchemaV4.self)
        let reopened = try ModelContainer(
            for: reopenedSchema,
            migrationPlan: MoneyTrackerMigrationPlan.self,
            configurations: ModelConfiguration(schema: reopenedSchema, url: url)
        )
        let rCtx = reopened.mainContext
        #expect(try rCtx.fetchCount(FetchDescriptor<Transaction>()) == 4)
        #expect(try rCtx.fetchCount(FetchDescriptor<Split>()) == 1)
        #expect(try rCtx.fetchCount(FetchDescriptor<SplitPayment>()) == 1)
        #expect(try rCtx.fetch(FetchDescriptor<SplitPayment>()).first?.amount == (try dec("26.66")))
    }

    @Test("Migrazione completa V1 → V2 → V3 → V4 su disco preserva importi Double→Decimal")
    func migratesV1ThroughV4OnDisk() throws {
        let (dir, url) = try makeTempStoreDir(prefix: "MigrationV1V4")
        defer { try? FileManager.default.removeItem(at: dir) }

        do {
            let v1Schema = Schema(versionedSchema: SchemaV1.self)
            let v1Container = try ModelContainer(
                for: v1Schema,
                configurations: ModelConfiguration(schema: v1Schema, url: url)
            )
            let ctx = v1Container.mainContext
            let acc = SchemaV1.Account(
                name: "Legacy",
                type: "Conto Bancario",
                initialBalance: 199.95,
                colorHex: "000000",
                isArchived: false,
                isExcludedFromTotal: false
            )
            ctx.insert(acc)
            ctx.insert(SchemaV1.Transaction(
                name: "Spesa V1",
                amount: 19.99,
                type: "Uscita",
                category: "Cibo",
                categoryIcon: "fork.knife",
                date: Date(timeIntervalSince1970: 1_750_000_000),
                isDone: true,
                isFixed: false,
                isTransfer: false,
                transferGroupId: "",
                notes: "",
                recurringFrequency: "",
                templateId: "",
                account: acc
            ))
            try ctx.save()
        }

        let v4Schema = Schema(versionedSchema: SchemaV4.self)
        let v4Container = try ModelContainer(
            for: v4Schema,
            migrationPlan: MoneyTrackerMigrationPlan.self,
            configurations: ModelConfiguration(schema: v4Schema, url: url)
        )
        let ctx = v4Container.mainContext
        let accounts = try ctx.fetch(FetchDescriptor<Account>())
        let txs = try ctx.fetch(FetchDescriptor<Transaction>())
        #expect(accounts.count == 1)
        #expect(accounts.first?.initialBalance == (try dec("199.95")))
        #expect(txs.count == 1)
        #expect(txs.first?.amount == (try dec("19.99")))
        #expect(try ctx.fetchCount(FetchDescriptor<Split>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SplitPayment>()) == 0)
    }

    // MARK: - 2. Persistence Round-Trip (Decimal, createdAt, SplitParticipantCodec)

    @Test("Split e SplitPayment persistono Decimal esatti, createdAt e participantsJSON via SplitParticipantCodec")
    func persistsSplitAndSplitPaymentWithExactDecimalAndCreatedAt() throws {
        let (dir, url) = try makeTempStoreDir(prefix: "SplitRoundTrip")
        defer { try? FileManager.default.removeItem(at: dir) }

        let splitId = UUID()
        let expenseId = UUID()
        let payId = UUID()
        let reimbTxId = UUID()
        let splitCreated = Date(timeIntervalSince1970: 1_764_000_123)
        let payDate = Date(timeIntervalSince1970: 1_764_050_000)
        let payCreated = Date(timeIntervalSince1970: 1_764_050_456)
        let settledDate = Date(timeIntervalSince1970: 1_764_060_000)
        let archivedDate = Date(timeIntervalSince1970: 1_764_070_000)

        let p1 = SplitParticipant(name: "Marco", owed: try dec("123456789.12"), settledAt: settledDate, order: 0)
        let p2 = SplitParticipant(name: "Anna", owed: try dec("0.1"), settledAt: nil, order: 1)
        let expectedJSON = SplitParticipantCodec.encode([p1.snapshot, p2.snapshot])

        do {
            let schema = Schema(versionedSchema: SchemaV4.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url)
            )
            let split = Split(
                id: splitId,
                expenseTransactionId: expenseId,
                mode: SplitLimits.modeCustom,
                includeMe: true,
                participants: [p1],
                archivedAt: archivedDate,
                createdAt: splitCreated
            )
            split.setParticipants([p1, p2])
            #expect(split.participantsJSON == expectedJSON)

            let payment = SplitPayment(
                id: payId,
                splitId: splitId,
                participantId: p1.id,
                kind: SplitLimits.paymentKindMoney,
                amount: try dec("98765432.19"),
                transactionId: reimbTxId,
                date: payDate,
                createdAt: payCreated
            )
            container.mainContext.insert(split)
            container.mainContext.insert(payment)
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: MoneyTrackerMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        let splits = try container.mainContext.fetch(FetchDescriptor<Split>())
        let payments = try container.mainContext.fetch(FetchDescriptor<SplitPayment>())
        #expect(splits.count == 1)
        #expect(payments.count == 1)

        let s = try #require(splits.first)
        #expect(s.id == splitId)
        #expect(s.expenseTransactionId == expenseId)
        #expect(s.direction == SplitLimits.creditDirection)
        #expect(s.schemaVersion == SplitLimits.supportedSchemaVersion)
        #expect(s.mode == SplitLimits.modeCustom)
        #expect(s.includeMe == true)
        #expect(s.participantsJSON == expectedJSON)
        #expect(s.decodedParticipants == [p1, p2])
        #expect(s.archivedAt == archivedDate)
        #expect(s.ruleId == nil)
        #expect(s.createdAt == splitCreated)

        let pay = try #require(payments.first)
        #expect(pay.id == payId)
        #expect(pay.splitId == splitId)
        #expect(pay.participantId == p1.id)
        #expect(pay.kind == SplitLimits.paymentKindMoney)
        #expect(pay.amount == (try dec("98765432.19")))
        #expect(pay.transactionId == reimbTxId)
        #expect(pay.date == payDate)
        #expect(pay.createdAt == payCreated)
    }

    // MARK: - 3. Model → Snapshot Adapter & Tie-Breaking

    @Test("SplitSnapshotAdapter mappa esattamente tutti i campi di Transaction, Split e SplitPayment")
    func snapshotAdapterMapsAllFieldsAndFeedsSplitIndex() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        let ctx = container.mainContext

        let accMain = Account(name: "Principale", type: .conto, initialBalance: try dec("1000.00"))
        let accRevolut = Account(name: "Revolut", type: .conto, initialBalance: try dec("100.00"))
        ctx.insert(accMain)
        ctx.insert(accRevolut)

        let baseDate = Date(timeIntervalSince1970: 1_764_300_000)

        let txExpense = Transaction(
            name: "Cena pizzeria",
            amount: try dec("80.00"),
            type: .uscita,
            date: baseDate,
            isDone: true,
            isTransfer: false,
            recurringFrequency: "",
            templateId: "",
            account: accMain
        )
        let txReimb = Transaction(
            name: "Rimborso · Cena · Marco",
            amount: try dec("30.00"),
            type: .entrata,
            date: baseDate.addingTimeInterval(3600),
            isDone: true,
            isTransfer: false,
            account: accRevolut
        )
        let txRecurring = Transaction(
            name: "Affitto",
            amount: try dec("500.00"),
            type: .uscita,
            date: baseDate,
            isDone: false,
            isTransfer: false,
            recurringFrequency: "mensile",
            templateId: "tpl-123",
            account: nil
        )
        let txTransfer = Transaction(
            name: "Giroconto",
            amount: try dec("100.00"),
            type: .uscita,
            date: baseDate,
            isDone: true,
            isTransfer: true,
            transferGroupId: "grp-1",
            account: accMain
        )
        ctx.insert(txExpense)
        ctx.insert(txReimb)
        ctx.insert(txRecurring)
        ctx.insert(txTransfer)

        // Verifica esatta dei campi mappati dall'adattatore
        let snapExpense = SplitSnapshotAdapter.snapshot(of: txExpense)
        #expect(snapExpense.type == "Uscita")
        #expect(snapExpense.amount == (try dec("80.00")))
        #expect(snapExpense.isDone == true)
        #expect(snapExpense.isTransfer == false)
        #expect(snapExpense.templateId == "")
        #expect(snapExpense.recurringFrequency == "")
        #expect(snapExpense.accountId == accMain.id)

        let snapReimb = SplitSnapshotAdapter.snapshot(of: txReimb)
        #expect(snapReimb.type == "Entrata")
        #expect(snapReimb.accountId == accRevolut.id)

        let snapRecurring = SplitSnapshotAdapter.snapshot(of: txRecurring)
        #expect(snapRecurring.type == "Uscita")
        #expect(snapRecurring.isDone == false)
        #expect(snapRecurring.templateId == "tpl-123")
        #expect(snapRecurring.recurringFrequency == "mensile")
        #expect(snapRecurring.accountId == nil)

        let snapTransfer = SplitSnapshotAdapter.snapshot(of: txTransfer)
        #expect(snapTransfer.isTransfer == true)

        // Verifica integrazione completa con SplitIndex + spareggio su createdAt
        let pMarco = SplitParticipant(name: "Marco", order: 0)
        let pAnna = SplitParticipant(name: "Anna", order: 1)

        let splitWinner = Split(
            expenseTransactionId: txExpense.id,
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [pMarco, pAnna],
            createdAt: baseDate // più vecchio → vince (caso 51)
        )
        let splitDuplicate = Split(
            expenseTransactionId: txExpense.id,
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [pMarco, pAnna],
            createdAt: baseDate.addingTimeInterval(60) // più recente → duplicato
        )
        let splitOnRecurring = Split(
            expenseTransactionId: txRecurring.id,
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [pMarco],
            createdAt: baseDate
        )
        let splitOnTransfer = Split(
            expenseTransactionId: txTransfer.id,
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [pMarco],
            createdAt: baseDate
        )

        let payment = SplitPayment(
            splitId: splitWinner.id,
            participantId: pMarco.id,
            kind: SplitLimits.paymentKindMoney,
            amount: try dec("30.00"),
            transactionId: txReimb.id,
            date: txReimb.date,
            createdAt: txReimb.date
        )

        ctx.insert(splitWinner)
        ctx.insert(splitDuplicate)
        ctx.insert(splitOnRecurring)
        ctx.insert(splitOnTransfer)
        ctx.insert(payment)
        try ctx.save()

        let index = SplitSnapshotAdapter.buildIndex(
            splits: [splitDuplicate, splitWinner, splitOnRecurring, splitOnTransfer],
            payments: [payment],
            transactions: [txExpense, txReimb, txRecurring, txTransfer],
            currencyCode: "EUR"
        )

        let winnerRes = try #require(index.result(for: splitWinner.id))
        #expect(winnerRes.isValid == true)
        #expect(winnerRes.totalOwed == (try dec("53.32")))
        #expect(winnerRes.userShare == (try dec("26.68")))
        #expect(winnerRes.totalReceived == (try dec("26.66")))
        #expect(winnerRes.totalExcess == (try dec("3.34")))
        #expect(winnerRes.openCredit == (try dec("26.66")))
        #expect(index.statsAmount(of: snapExpense) == (try dec("26.68")))
        #expect(index.statsAmount(of: snapReimb) == (try dec("3.34")))

        #expect(index.result(for: splitDuplicate.id)?.invalidReason == .duplicateSplitForExpense)
        #expect(index.result(for: splitOnRecurring.id)?.invalidReason == .ineligibleExpense)
        #expect(index.result(for: splitOnTransfer.id)?.invalidReason == .ineligibleExpense)
    }

    // MARK: - 4. clearLocalStore Deletes Split & SplitPayment

    @Test("clearLocalStore elimina anche Split e SplitPayment nello store V4")
    func clearLocalStoreDeletesSplitsAndSplitPayments() throws {
        let suiteName = "SplitPersistenceTests.clear.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        let ctx = container.mainContext

        let acc = Account(name: "Conto", type: .conto, initialBalance: try dec("500.00"))
        let tx = Transaction(name: "Cena", amount: try dec("80.00"), type: .uscita, account: acc)
        let rule = RecurringRule(name: "Affitto", amount: try dec("500.00"), type: "Uscita", frequency: "mensile", startDate: Date())
        let budget = Budget(category: "Cibo", monthlyLimit: try dec("200.00"), month: 11, year: 2026, account: acc)
        let goal = Goal(name: "Meta", targetAmount: try dec("1000.00"), currentAmount: try dec("100.00"))
        let split = Split(expenseTransactionId: tx.id, participants: [SplitParticipant(name: "Marco", order: 0)])
        let payment = SplitPayment(splitId: split.id, kind: SplitLimits.paymentKindOffset, amount: try dec("40.00"))

        ctx.insert(acc)
        ctx.insert(tx)
        ctx.insert(rule)
        ctx.insert(budget)
        ctx.insert(goal)
        ctx.insert(split)
        ctx.insert(payment)
        try ctx.save()

        #expect(try ctx.fetchCount(FetchDescriptor<Split>()) == 1)
        #expect(try ctx.fetchCount(FetchDescriptor<SplitPayment>()) == 1)

        let service = SyncService(remote: InMemoryRemote(), userId: UUID(), defaults: defaults)
        #expect(service.clearLocalStore(context: ctx) == true)
        #expect(service.clearLocalStoreFallbackCount == 0)

        #expect(try ctx.fetchCount(FetchDescriptor<Account>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<RecurringRule>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Budget>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Goal>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Split>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SplitPayment>()) == 0)

        // Verifica anche il percorso con inserimenti non ancora salvati (può attivare il fallback per istanza)
        let unsavedSplit = Split(expenseTransactionId: UUID(), participants: [SplitParticipant(name: "Anna", order: 0)])
        let unsavedPayment = SplitPayment(splitId: unsavedSplit.id, kind: SplitLimits.paymentKindOffset, amount: try dec("10.00"))
        ctx.insert(unsavedSplit)
        ctx.insert(unsavedPayment)

        #expect(service.clearLocalStore(context: ctx) == true)
        #expect(try ctx.fetchCount(FetchDescriptor<Split>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SplitPayment>()) == 0)
    }
}
