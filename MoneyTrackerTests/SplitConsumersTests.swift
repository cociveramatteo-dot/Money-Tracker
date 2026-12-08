import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Split consumers iOS (S-80g)", .serialized)
struct SplitConsumersTests {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeV4Container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration.isolatedInMemory(schema: schema)
        )
    }

    // MARK: - Golden Test I5 (zero split = dataset demo identico prima e dopo)

    @Test("I5 Golden: dataset demo con zero split produce numeri identici in ogni consumatore")
    func goldenDemoDatasetIdenticalWithZeroSplits() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let savedSeedVersion = UserDefaults.standard.object(forKey: "demoSeedVersion")
        defer {
            if let savedSeedVersion { UserDefaults.standard.set(savedSeedVersion, forKey: "demoSeedVersion") }
            else { UserDefaults.standard.removeObject(forKey: "demoSeedVersion") }
        }

        DemoDataSeeder.forceReset(context: context)

        let accounts = try context.fetch(FetchDescriptor<Account>())
        let transactions = try context.fetch(FetchDescriptor<Transaction>())
        let budgets = try context.fetch(FetchDescriptor<Budget>())
        let splits = try context.fetch(FetchDescriptor<Split>())
        let payments = try context.fetch(FetchDescriptor<SplitPayment>())

        #expect(splits.isEmpty)
        #expect(payments.isEmpty)
        #expect(!transactions.isEmpty)

        let cache = SplitIndexCache()
        let splitIndex = cache.index(splits: splits, payments: payments, transactions: transactions, currencyCode: "EUR")
        #expect(splitIndex == .empty)
        #expect(cache.buildCount == 0)

        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)

        // 1. Statistiche (tutti gli 8 mesi demo: uscite, entrate, netto, categorie, trend 6M/12M, mese precedente)
        var byMonth: [Date: [Transaction]] = [:]
        for t in transactions where t.isDone && !t.isTransfer {
            let key = cal.dateInterval(of: .month, for: t.date)?.start ?? t.date
            byMonth[key, default: []].append(t)
        }

        for offset in -7...0 {
            let month = try #require(cal.date(byAdding: .month, value: offset, to: now))
            var expectedExpenses = Decimal.zero
            var expectedIncome = Decimal.zero
            var expectedByCategory: [String: Decimal] = [:]
            for t in transactions where t.isDone && !t.isTransfer && cal.isDate(t.date, equalTo: month, toGranularity: .month) {
                if t.transactionType == .uscita {
                    expectedExpenses += t.amount
                    expectedByCategory[t.category, default: 0] += t.amount
                } else {
                    expectedIncome += t.amount
                }
            }

            let summary = SplitConsumers.monthStatistics(transactions: transactions, month: month, splitIndex: splitIndex, calendar: cal)
            #expect(summary.expenses == expectedExpenses)
            #expect(summary.income == expectedIncome)
            #expect(summary.net == expectedIncome - expectedExpenses)
            let actualByCategory = Dictionary(uniqueKeysWithValues: summary.categories.map { ($0.name, $0.amount) })
            #expect(actualByCategory == expectedByCategory)

            let rawPrevSpent: Decimal = {
                guard let prev = cal.date(byAdding: .month, value: -1, to: month) else { return 0 }
                let key = cal.dateInterval(of: .month, for: prev)?.start ?? prev
                return (byMonth[key] ?? []).filter { $0.transactionType == .uscita }.reduce(Decimal.zero) { $0 + $1.amount }
            }()
            #expect(SplitConsumers.prevMonthSpent(byMonth: byMonth, selectedMonth: month, splitIndex: splitIndex, calendar: cal) == rawPrevSpent)
        }

        for monthsCount in [6, 12] {
            let trend = SplitConsumers.monthlyTrendDecimals(byMonth: byMonth, selectedMonth: now, monthsCount: monthsCount, splitIndex: splitIndex, calendar: cal)
            #expect(trend.count == monthsCount)
            for point in trend {
                let ts = byMonth[point.monthStart] ?? []
                let rawExp = ts.filter { $0.transactionType == .uscita }.reduce(Decimal.zero) { $0 + $1.amount }
                let rawInc = ts.filter { $0.transactionType == .entrata }.reduce(Decimal.zero) { $0 + $1.amount }
                #expect(point.expenses == rawExp)
                #expect(point.income == rawInc)
            }
        }

        // 2. Budget (tutti i budget di tutti i mesi + NotificationManager.budgetAlerts)
        for budget in budgets {
            let anchor = try #require(cal.date(from: DateComponents(year: budget.year, month: budget.month, day: 15)))
            let outflows = transactions.filter {
                $0.isDone && !$0.isTransfer && $0.transactionType == .uscita
                    && cal.isDate($0.date, equalTo: anchor, toGranularity: .month)
            }
            let cats: Set<String> = budget.category == "Tutti" ? [] : Set(budget.category.split(separator: ",").map(String.init))
            let rawSpent = outflows.filter {
                (cats.isEmpty || cats.contains($0.category))
                    && (budget.account == nil || $0.account?.id == budget.account?.id)
            }.reduce(Decimal.zero) { $0 + $1.amount }
            #expect(SplitConsumers.budgetSpent(for: budget, outflows: outflows, splitIndex: splitIndex) == rawSpent)
        }

        let currentMonth = cal.component(.month, from: now)
        let currentYear = cal.component(.year, from: now)
        let currentOutflows = transactions.filter {
            $0.isDone && !$0.isTransfer && $0.transactionType == .uscita
                && cal.isDate($0.date, equalTo: now, toGranularity: .month)
        }
        let expectedAlertIds = Set(budgets.filter { $0.month == currentMonth && $0.year == currentYear }.compactMap { b -> UUID? in
            let cats: Set<String> = b.category == "Tutti" ? [] : Set(b.category.split(separator: ",").map(String.init))
            let spent = currentOutflows.filter {
                (cats.isEmpty || cats.contains($0.category)) && (b.account == nil || $0.account?.id == b.account?.id)
            }.reduce(Decimal.zero) { $0 + $1.amount }
            return b.monthlyLimit > 0 && (spent / b.monthlyLimit) >= Decimal(string: "0.8")! ? b.id : nil
        })
        let actualAlerts = SystemNotificationManager.budgetAlerts(context: context, forMonth: now)
        #expect(Set(actualAlerts.map(\.budgetId)) == expectedAlertIds)

        // 3. Totali Movimenti e intestazioni giornaliere
        let rawTotals = MovementSectionTotals.compute(real: transactions, virtual: [])
        let splitTotals = MovementSectionTotals.compute(real: transactions, virtual: [], splitIndex: splitIndex)
        #expect(splitTotals == rawTotals)
        for t in transactions {
            let item = MovementListItem.real(t)
            #expect(item.signedStatsAmount(using: splitIndex) == item.signedAmount)
        }

        // 4. Fisse del mese in Home
        let rawFixedExp = transactions
            .filter { $0.isFixed && !$0.isTransfer && $0.transactionType == .uscita && cal.isDate($0.date, equalTo: today, toGranularity: .month) }
            .reduce(Decimal.zero) { $0 + $1.amount }
        let rawFixedInc = transactions
            .filter { $0.isFixed && !$0.isTransfer && $0.transactionType == .entrata && cal.isDate($0.date, equalTo: today, toGranularity: .month) }
            .reduce(Decimal.zero) { $0 + $1.amount }
        let fixedTotals = SplitConsumers.monthlyFixedTotals(transactions: transactions, referenceDate: today, splitIndex: splitIndex, calendar: cal)
        #expect(fixedTotals.expenses == rawFixedExp)
        #expect(fixedTotals.income == rawFixedInc)

        // 5. Abitudini
        let rawHabits = RecurringSeriesDetector.detect(from: transactions)
        let splitHabits = SplitConsumers.habits(from: transactions, splitIndex: splitIndex)
        #expect(splitHabits.count == rawHabits.count)
        for (lhs, rhs) in zip(splitHabits, rawHabits) {
            #expect(lhs.id == rhs.id)
            #expect(lhs.count == rhs.count)
            #expect(lhs.totalAmount == rhs.totalAmount)
            #expect(lhs.average == rhs.average)
            #expect(lhs.lastAmount == rhs.lastAmount)
            #expect(lhs.isVariableAmount == rhs.isVariableAmount)
        }

        // 6. Previsione Home / Conti / E se
        let includedAccounts = accounts.filter { !$0.isArchived && !$0.isExcludedFromTotal }
        let includedIds = Set(includedAccounts.map(\.id))
        let baseExpected = includedAccounts.reduce(Decimal.zero) { $0 + MonthlyPlannedBalance.expected(for: $1, day: today, calendar: cal) }
        let forecastOn = SplitConsumers.forecastWithCredits(
            baseExpected: baseExpected,
            splitIndex: splitIndex,
            includedAccountIds: includedIds,
            projectionDay: today,
            includeInForecast: true,
            calendar: cal
        )
        #expect(forecastOn.appliedCredits == 0)
        #expect(forecastOn.totalExpected == baseExpected)
    }

    // MARK: - Invariante I6 (previsioni, impostazione, conti esclusi, pianificati, saldo e curva intatti)

    @Test("I6 Previsione: impostazione accesa/spenta, conto escluso (A8), pianificato mese futuro (caso 25), saldo/curva/→ intatti")
    func forecastInvariantI6AndPreferences() throws {
        let container = try makeV4Container()
        let ctx = container.mainContext

        let mainAcc = Account(name: "Conto Principale", type: .conto, initialBalance: 2000)
        let exclAcc = Account(name: "Fondo Escluso", type: .risparmio, initialBalance: 500, isExcludedFromTotal: true)
        ctx.insert(mainAcc)
        ctx.insert(exclAcc)

        let nov28 = date(2026, 11, 28)

        // Spesa divisa fatta sul conto incluso: cena 80 / 3 → O = 53.32, Marco paga 30 → C = 26.66
        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, category: "Cibo", date: date(2026, 11, 20), isDone: true, account: mainAcc)
        let rimbMarco = Transaction(name: "Rimborso Marco", amount: 30, type: .entrata, category: "Cibo", date: date(2026, 11, 22), isDone: true, account: mainAcc)
        // Spesa divisa pianificata nello stesso mese sul conto incluso: 60 / 2 → C = 30
        let plannedSameMonth = Transaction(name: "Regalo", amount: 60, type: .uscita, category: "Regali", date: date(2026, 11, 30), isDone: false, account: mainAcc)
        // Spesa divisa pianificata nel mese prossimo: 100 / 2 → C = 50, NON conta a novembre (caso 25)
        let plannedNextMonth = Transaction(name: "Capodanno", amount: 100, type: .uscita, category: "Svago", date: date(2026, 12, 20), isDone: false, account: mainAcc)
        // Spesa divisa fatta sul conto escluso: 40 / 2 → C = 20, esclusa per A8
        let excludedSplitTx = Transaction(name: "Gita", amount: 40, type: .uscita, category: "Viaggi", date: date(2026, 11, 15), isDone: true, account: exclAcc)

        for tx in [cena, rimbMarco, plannedSameMonth, plannedNextMonth, excludedSplitTx] { ctx.insert(tx) }

        let marco = SplitParticipant(id: UUID(), name: "Marco", order: 0)
        let anna = SplitParticipant(id: UUID(), name: "Anna", order: 1)
        let splitCena = Split(expenseTransactionId: cena.id, mode: "equal", includeMe: true, participants: [marco, anna])
        let payMarco = SplitPayment(splitId: splitCena.id, participantId: marco.id, kind: "money", amount: 30, transactionId: rimbMarco.id, date: date(2026, 11, 22))
        let splitPlannedNov = Split(expenseTransactionId: plannedSameMonth.id, mode: "equal", includeMe: true, participants: [SplitParticipant(id: UUID(), name: "Luca", order: 0)])
        let splitPlannedDec = Split(expenseTransactionId: plannedNextMonth.id, mode: "equal", includeMe: true, participants: [SplitParticipant(id: UUID(), name: "Luca", order: 0)])
        let splitExcluded = Split(expenseTransactionId: excludedSplitTx.id, mode: "equal", includeMe: true, participants: [SplitParticipant(id: UUID(), name: "Sara", order: 0)])

        for s in [splitCena, splitPlannedNov, splitPlannedDec, splitExcluded] { ctx.insert(s) }
        ctx.insert(payMarco)
        try ctx.save()

        let allTxs = [cena, rimbMarco, plannedSameMonth, plannedNextMonth, excludedSplitTx]
        let allSplits = [splitCena, splitPlannedNov, splitPlannedDec, splitExcluded]
        let index = SplitSnapshotAdapter.buildIndex(splits: allSplits, payments: [payMarco], transactions: allTxs, currencyCode: "EUR")

        // Saldo attuale intatto (I1): 2000 - 80 + 30 = 1950
        #expect(mainAcc.currentBalance == 1950)
        // «→» del singolo conto invariata (I6 / A8): 1950 - 60 = 1890 (non include crediti!)
        let singleExpected = MonthlyPlannedBalance.expected(for: mainAcc, day: nov28, calendar: Self.calendar)
        #expect(singleExpected == 1890)

        // Curva BalanceTrail invariata (§4.6)
        let entries = [cena, rimbMarco, plannedSameMonth].map {
            BalanceTrail.Entry(date: $0.date, signedAmount: $0.signedAmount, isDone: $0.isDone)
        }
        let trail = BalanceTrail.make(currentBalance: mainAcc.currentBalance, entries: entries, now: nov28, calendar: Self.calendar)
        #expect(trail.expectedBalance == 1890)

        // Crediti aperti sul conto incluso a novembre: 26.66 (cena) + 30.00 (regalo nov) = 56.66
        let includedIds: Set<UUID> = [mainAcc.id]
        let forecastOn = SplitConsumers.forecastWithCredits(
            baseExpected: singleExpected,
            splitIndex: index,
            includedAccountIds: includedIds,
            projectionDay: nov28,
            includeInForecast: true,
            calendar: Self.calendar
        )
        #expect(forecastOn.appliedCredits == Decimal(string: "56.66")!)
        #expect(forecastOn.totalExpected == Decimal(string: "1946.66")!)

        // Con impostazione spenta: torna esattamente al valore precedente (I6)
        let forecastOff = SplitConsumers.forecastWithCredits(
            baseExpected: singleExpected,
            splitIndex: index,
            includedAccountIds: includedIds,
            projectionDay: nov28,
            includeInForecast: false,
            calendar: Self.calendar
        )
        #expect(forecastOff.appliedCredits == 0)
        #expect(forecastOff.totalExpected == singleExpected)

        // E se…?: baseline totale include appliedCredits, singolo conto no (A8)
        let allBaseline = WhatIfBaseline(id: "all", name: nil, today: mainAcc.currentBalance, endOfMonth: forecastOn.totalExpected, openCredits: forecastOn.appliedCredits)
        let singleBaseline = WhatIfBaseline(id: mainAcc.id.uuidString, name: mainAcc.name, today: mainAcc.currentBalance, endOfMonth: singleExpected)
        let simAll = WhatIfScenario.result(baseline: allBaseline, items: [WhatIfHypothesis(amountText: "100", isIncome: false)])
        let simSingle = WhatIfScenario.result(baseline: singleBaseline, items: [WhatIfHypothesis(amountText: "100", isIncome: false)])
        #expect(simAll.todayNow == 1950)
        #expect(simAll.endNow == Decimal(string: "1946.66")!)
        #expect(simAll.endWith == Decimal(string: "1846.66")!)
        #expect(simSingle.endNow == 1890)
        #expect(simSingle.endWith == 1790)

        // Preferenza SplitPreferences (§6.8): default true se assente, rispetta false/true
        let suiteName = "SplitPreferencesTest-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(SplitPreferences.includeInForecast(defaults: defaults) == true)
        defaults.set(false, forKey: SplitPreferences.includeInForecastKey)
        #expect(SplitPreferences.includeInForecast(defaults: defaults) == false)
        defaults.set(true, forKey: SplitPreferences.includeInForecastKey)
        #expect(SplitPreferences.includeInForecast(defaults: defaults) == true)
    }

    // MARK: - Consumatore 1: Statistiche (mese, categorie, trend, archiviazione retroattiva D3, !includeMe)

    @Test("Consumatore Statistiche: quota S nel mese spesa, solo eccedenza nel mese rimborso, D3 retroattivo")
    func statisticsConsumer() {
        let acc = Account(name: "Conto", type: .conto, initialBalance: 1000)
        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, category: "Cibo", categoryIcon: "fork.knife", date: date(2026, 11, 20), isDone: true, account: acc)
        let rimbMarco = Transaction(name: "Rimborso Marco", amount: 30, type: .entrata, category: "Cibo", categoryIcon: "fork.knife", date: date(2026, 12, 3), isDone: true, account: acc)
        let stipendio = Transaction(name: "Stipendio", amount: 2000, type: .entrata, category: "Lavoro", categoryIcon: "briefcase.fill", date: date(2026, 11, 1), isDone: true, account: acc)
        // Spesa divisa senza includeMe (S = 0 mentre aperta): non deve aggiungere categoria a 0 €
        let anticipoAmici = Transaction(name: "Biglietti amici", amount: 50, type: .uscita, category: "Svago", categoryIcon: "ticket.fill", date: date(2026, 11, 25), isDone: true, account: acc)

        let marco = SplitParticipant(id: UUID(), name: "Marco", order: 0)
        let anna = SplitParticipant(id: UUID(), name: "Anna", order: 1)
        let splitCena = Split(expenseTransactionId: cena.id, mode: "equal", includeMe: true, participants: [marco, anna])
        let payMarco = SplitPayment(splitId: splitCena.id, participantId: marco.id, kind: "money", amount: 30, transactionId: rimbMarco.id, date: date(2026, 12, 3))
        let splitAmici = Split(
            expenseTransactionId: anticipoAmici.id,
            mode: "equal",
            includeMe: false,
            participants: [
                SplitParticipant(id: UUID(), name: "A", order: 0),
                SplitParticipant(id: UUID(), name: "B", order: 1),
            ]
        )

        let txs = [cena, rimbMarco, stipendio, anticipoAmici]
        let openIndex = SplitSnapshotAdapter.buildIndex(splits: [splitCena, splitAmici], payments: [payMarco], transactions: txs)

        let novOpen = SplitConsumers.monthStatistics(transactions: txs, month: date(2026, 11, 15), splitIndex: openIndex, calendar: Self.calendar)
        #expect(novOpen.expenses == Decimal(string: "26.68")!)
        #expect(novOpen.income == 2000)
        #expect(novOpen.net == Decimal(string: "1973.32")!)
        #expect(novOpen.categories.count == 1)
        #expect(novOpen.categories[0].name == "Cibo")
        #expect(novOpen.categories[0].amount == Decimal(string: "26.68")!)

        // Dicembre: il rimborso da 30 € conta solo per l'eccedenza di 3,34 €
        let decOpen = SplitConsumers.monthStatistics(transactions: txs, month: date(2026, 12, 15), splitIndex: openIndex, calendar: Self.calendar)
        #expect(decOpen.expenses == 0)
        #expect(decOpen.income == Decimal(string: "3.34")!)

        // Trend mensile e prevMonthSpent usano statsAmount
        var byMonth: [Date: [Transaction]] = [:]
        for t in txs where t.isDone && !t.isTransfer {
            let key = Self.calendar.dateInterval(of: .month, for: t.date)!.start
            byMonth[key, default: []].append(t)
        }
        let trend = SplitConsumers.monthlyTrendDecimals(byMonth: byMonth, selectedMonth: date(2026, 12, 15), monthsCount: 2, splitIndex: openIndex, calendar: Self.calendar)
        #expect(trend.count == 2)
        #expect(trend[0].expenses == Decimal(string: "26.68")!)
        #expect(trend[0].income == 2000)
        #expect(trend[1].expenses == 0)
        #expect(trend[1].income == Decimal(string: "3.34")!)
        #expect(SplitConsumers.prevMonthSpent(byMonth: byMonth, selectedMonth: date(2026, 12, 15), splitIndex: openIndex, calendar: Self.calendar) == Decimal(string: "26.68")!)

        // D3 Archiviazione retroattiva: Anna non paga → 26,66 € tornano su novembre (S = 80 - 26.66 = 53.34), dicembre resta 3.34
        splitCena.archivedAt = date(2026, 12, 10)
        let archivedIndex = SplitSnapshotAdapter.buildIndex(splits: [splitCena, splitAmici], payments: [payMarco], transactions: txs)
        let novArchived = SplitConsumers.monthStatistics(transactions: txs, month: date(2026, 11, 15), splitIndex: archivedIndex, calendar: Self.calendar)
        let decArchived = SplitConsumers.monthStatistics(transactions: txs, month: date(2026, 12, 15), splitIndex: archivedIndex, calendar: Self.calendar)
        #expect(novArchived.expenses == Decimal(string: "53.34")!)
        #expect(decArchived.income == Decimal(string: "3.34")!)
    }

    // MARK: - Consumatore 2: Budget (Pianifica + Storico Budget + NotificationManager.checkBudgets)

    @Test("Consumatore Budget e NotificationManager.checkBudgets usano statsAmount anche con rimborsi in altro mese")
    func budgetAndNotificationManagerConsumer() throws {
        let container = try makeV4Container()
        let ctx = container.mainContext

        let acc = Account(name: "Carta", type: .carta, initialBalance: 500)
        let budget = Budget(category: "Cibo", categoryIcon: "fork.knife", monthlyLimit: 50, month: 11, year: 2026, account: acc)
        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, category: "Cibo", date: date(2026, 11, 20), isDone: true, account: acc)
        // Rimborso incassato nel mese successivo (dicembre)
        let rimbMarco = Transaction(name: "Rimborso Marco", amount: 30, type: .entrata, category: "Cibo", date: date(2026, 12, 2), isDone: true, account: acc)
        ctx.insert(acc)
        ctx.insert(budget)
        ctx.insert(cena)
        ctx.insert(rimbMarco)

        let marco = SplitParticipant(id: UUID(), name: "Marco", order: 0)
        let anna = SplitParticipant(id: UUID(), name: "Anna", order: 1)
        let split = Split(expenseTransactionId: cena.id, mode: "equal", includeMe: true, participants: [marco, anna])
        let payment = SplitPayment(splitId: split.id, participantId: marco.id, kind: "money", amount: 30, transactionId: rimbMarco.id, date: date(2026, 12, 2))
        ctx.insert(split)
        ctx.insert(payment)
        try ctx.save()

        // Split aperto: quota = 26,68 € su limite 50 € (53,36% < 80%) → NESSUN avviso budget!
        let openIndex = SplitSnapshotAdapter.buildIndex(splits: [split], payments: [payment], transactions: [cena, rimbMarco])
        #expect(SplitConsumers.budgetSpent(for: budget, outflows: [cena], splitIndex: openIndex) == Decimal(string: "26.68")!)
        let openAlerts = SystemNotificationManager.budgetAlerts(context: ctx, forMonth: date(2026, 11, 25), currencyCode: "EUR")
        #expect(openAlerts.isEmpty)

        // Split archiviato: Anna non ha pagato, ma il rimborso di Marco di dicembre conta (26,66 €) → S = 53,34 € (106,68% >= 80%) → avviso attivo!
        split.archivedAt = date(2026, 12, 5)
        try ctx.save()

        let archivedIndex = SplitSnapshotAdapter.buildIndex(splits: [split], payments: [payment], transactions: [cena, rimbMarco])
        #expect(SplitConsumers.budgetSpent(for: budget, outflows: [cena], splitIndex: archivedIndex) == Decimal(string: "53.34")!)
        let archivedAlerts = SystemNotificationManager.budgetAlerts(context: ctx, forMonth: date(2026, 11, 25), currencyCode: "EUR")
        #expect(archivedAlerts.count == 1)
        #expect(archivedAlerts[0].budgetId == budget.id)
        #expect(archivedAlerts[0].spent == Decimal(string: "53.34")!)
        #expect(archivedAlerts[0].pct == Decimal(string: "53.34")! / Decimal(50))
    }

    // MARK: - Consumatore 3: Totali Movimenti e intestazioni giornaliere (Q1 + riscontro mockup 04)

    @Test("Consumatore Totali Movimenti: riscontro esatto mockup 04 (aperta, rimborso eccedenza, saldata, archiviata, non valida)")
    func movementTotalsConsumerMatchesMockup04() {
        let acc = Account(name: "Conto Principale", type: .conto, initialBalance: 2000)

        // Gruppo 1 (28 nov): Cena 80/3 (S = 26.68) + Rimborso Marco 30 (excess = 3.34) → netto = -23.34
        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, category: "Cibo", date: date(2026, 11, 28), isDone: true, account: acc)
        let rimbMarco = Transaction(name: "Rimborso · Cena pizzeria · Marco", amount: 30, type: .entrata, category: "Cibo", date: date(2026, 11, 28), isDone: true, account: acc)
        let marco = SplitParticipant(id: UUID(), name: "Marco", order: 0)
        let anna = SplitParticipant(id: UUID(), name: "Anna", order: 1)
        let splitCena = Split(expenseTransactionId: cena.id, mode: "equal", includeMe: true, participants: [marco, anna])
        let payMarco = SplitPayment(splitId: splitCena.id, participantId: marco.id, kind: "money", amount: 30, transactionId: rimbMarco.id, date: date(2026, 11, 28))

        // Gruppo 2 (25 nov):
        // - Biglietti treno 60 € (saldato 40 € → S = 20 €)
        let treno = Transaction(name: "Biglietti treno", amount: 60, type: .uscita, category: "Trasporti", date: date(2026, 11, 25), isDone: true, account: acc)
        let rimbTreno = Transaction(name: "Rimborso treno", amount: 40, type: .entrata, category: "Trasporti", date: date(2026, 11, 26), isDone: true, account: acc)
        let pTreno = SplitParticipant(id: UUID(), name: "Amici", owed: 40, order: 0)
        let splitTreno = Split(expenseTransactionId: treno.id, mode: "custom", includeMe: true, participants: [pTreno])
        let payTreno = SplitPayment(splitId: splitTreno.id, participantId: pTreno.id, kind: "money", amount: 40, transactionId: rimbTreno.id, date: date(2026, 11, 26))

        // - Spesa grigliata 45 € (archiviato con 15 € ricevuti → S = 30 €)
        let grigliata = Transaction(name: "Spesa grigliata", amount: 45, type: .uscita, category: "Cibo", date: date(2026, 11, 25), isDone: true, account: acc)
        let pGrig = SplitParticipant(id: UUID(), name: "Gruppo", owed: 30, order: 0)
        let splitGrigliata = Split(expenseTransactionId: grigliata.id, mode: "custom", includeMe: true, participants: [pGrig], archivedAt: date(2026, 11, 27))
        let payGrigliata = SplitPayment(splitId: splitGrigliata.id, participantId: pGrig.id, kind: "offset", amount: 15, transactionId: nil, date: date(2026, 11, 26))

        // - Cena compleanno 50 € (split non valido: JSON rotto → conta 50 € pieno)
        let compleanno = Transaction(name: "Cena compleanno", amount: 50, type: .uscita, category: "Cibo", date: date(2026, 11, 25), isDone: true, account: acc)
        let splitInvalid = Split(expenseTransactionId: compleanno.id, mode: "equal", includeMe: true, rawParticipantsJSON: "{rottononvalido")

        let allTxs = [cena, rimbMarco, treno, rimbTreno, grigliata, compleanno]
        let index = SplitSnapshotAdapter.buildIndex(
            splits: [splitCena, splitTreno, splitGrigliata, splitInvalid],
            payments: [payMarco, payTreno, payGrigliata],
            transactions: allTxs
        )

        // Totali sezione Movimenti (Q1)
        let sectionTotals = MovementSectionTotals.compute(real: allTxs, virtual: [], splitIndex: index)
        #expect(sectionTotals.expenses == Decimal(string: "126.68")!) // 26.68 + 20 + 30 + 50
        #expect(sectionTotals.income == Decimal(string: "3.34")!)     // solo eccedenza Marco (rimbTreno 40 = 0)
        #expect(sectionTotals.transferred == 0)

        // Intestazioni giornaliere (mockup 04): 28 nov = -23,34 €; 25 nov = -100,00 €
        let nov28Net = [MovementListItem.real(cena), .real(rimbMarco)]
            .reduce(Decimal.zero) { $0 + $1.signedStatsAmount(using: index) }
        #expect(nov28Net == Decimal(string: "-23.34")!)

        let nov25Net = [MovementListItem.real(treno), .real(grigliata), .real(compleanno)]
            .reduce(Decimal.zero) { $0 + $1.signedStatsAmount(using: index) }
        #expect(nov25Net == Decimal(-100))
    }

    // MARK: - Consumatore 4: Fisse del mese in Home (Q1)

    @Test("Consumatore Fisse del mese: usa statsAmount per spese fisse divise (fatte o pianificate)")
    func fixedTotalsConsumer() {
        let acc = Account(name: "Conto", type: .conto, initialBalance: 1000)
        let affitto = Transaction(name: "Affitto condiviso", amount: 900, type: .uscita, category: "Casa", date: date(2026, 11, 5), isDone: false, isFixed: true, account: acc)
        let internet = Transaction(name: "Fibra", amount: 30, type: .uscita, category: "Casa", date: date(2026, 11, 10), isDone: true, isFixed: true, account: acc)
        let stipendio = Transaction(name: "Stipendio", amount: 2500, type: .entrata, category: "Lavoro", date: date(2026, 11, 1), isDone: true, isFixed: true, account: acc)

        let coinquilino = SplitParticipant(id: UUID(), name: "Coinquilino", order: 0)
        let splitAffitto = Split(expenseTransactionId: affitto.id, mode: "equal", includeMe: true, participants: [coinquilino])

        let txs = [affitto, internet, stipendio]
        let index = SplitSnapshotAdapter.buildIndex(splits: [splitAffitto], payments: [], transactions: txs)

        let totals = SplitConsumers.monthlyFixedTotals(transactions: txs, referenceDate: date(2026, 11, 20), splitIndex: index, calendar: Self.calendar)
        #expect(totals.expenses == 480) // 450 (quota affitto) + 30 (fibra)
        #expect(totals.income == 2500)
    }

    // MARK: - Consumatore 5: Abitudini (HabitsView / RecurringSeriesDetailView)

    @Test("Consumatore Abitudini: usa statsAmount sulle spese divise ed esclude rimborsi senza eccedenza")
    func habitsConsumer() {
        let acc = Account(name: "Conto", type: .conto, initialBalance: 2000)
        let dates = [date(2026, 9, 10), date(2026, 10, 10), date(2026, 11, 10)]

        var txs: [Transaction] = []
        var splits: [Split] = []
        var payments: [SplitPayment] = []

        for d in dates {
            let expense = Transaction(name: "Pizzeria Da Mario", amount: 90, type: .uscita, category: "Cibo", date: d, isDone: true, account: acc)
            let p1 = SplitParticipant(id: UUID(), name: "Marco", order: 0)
            let p2 = SplitParticipant(id: UUID(), name: "Anna", order: 1)
            let split = Split(expenseTransactionId: expense.id, mode: "equal", includeMe: true, participants: [p1, p2])
            let rimb = Transaction(name: "Rimborso Pizzeria", amount: 30, type: .entrata, category: "Cibo", date: d, isDone: true, account: acc)
            let pay = SplitPayment(splitId: split.id, participantId: p1.id, kind: "money", amount: 30, transactionId: rimb.id, date: d)

            txs.append(contentsOf: [expense, rimb])
            splits.append(split)
            payments.append(pay)
        }

        let index = SplitSnapshotAdapter.buildIndex(splits: splits, payments: payments, transactions: txs)
        let habits = SplitConsumers.habits(from: txs, splitIndex: index)

        // I 3 rimborsi (senza eccedenza) NON creano un'abitudine di entrata; resta solo Pizzeria Da Mario con quota 30 € × 3 = 90 €
        #expect(habits.count == 1)
        #expect(habits[0].name == "Pizzeria Da Mario")
        #expect(habits[0].totalAmount == 90)
        #expect(habits[0].average == 30)
        #expect(habits[0].lastAmount == 30)
        #expect(habits[0].isVariableAmount == false)
    }

    @Test("Consumatore Abitudini: a pari totale l'ordine è deterministico per id (identico ad Android)")
    func habitsTieBreakingIsDeterministicById() {
        let acc = Account(name: "Conto", type: .conto, initialBalance: 2000)
        let dates = [date(2026, 9, 10), date(2026, 10, 10), date(2026, 11, 10)]

        // Due serie con totale 90 €: "Zeta" prima in ingresso, "Alfa" dopo
        let zeta = dates.map { Transaction(name: "Zeta Club", amount: 30, type: .uscita, category: "Svago", date: $0, isDone: true, account: acc) }
        let alfa = dates.map { Transaction(name: "Alfa Gym", amount: 30, type: .uscita, category: "Salute", date: $0, isDone: true, account: acc) }

        let emptyForward = SplitConsumers.habits(from: zeta + alfa, splitIndex: .empty)
        let emptyReversed = SplitConsumers.habits(from: alfa + zeta, splitIndex: .empty)
        #expect(emptyForward.map(\.id) == ["alfa gym|Salute|Uscita", "zeta club|Svago|Uscita"])
        #expect(emptyReversed.map(\.id) == emptyForward.map(\.id))

        // Con split che portano due serie diverse allo stesso totale effettivo (60 € ciascuna)
        let beta = dates.map { Transaction(name: "Beta Cena", amount: 40, type: .uscita, category: "Cibo", date: $0, isDone: true, account: acc) }
        let gamma = dates.map { Transaction(name: "Gamma Pranzo", amount: 20, type: .uscita, category: "Cibo", date: $0, isDone: true, account: acc) }
        let betaSplits = beta.map { tx in
            Split(
                expenseTransactionId: tx.id,
                mode: "equal",
                includeMe: true,
                participants: [SplitParticipant(id: UUID(), name: "Marco", order: 0)]
            )
        }
        let splitIdx = SplitSnapshotAdapter.buildIndex(splits: betaSplits, payments: [], transactions: gamma + beta)
        let splitOrder1 = SplitConsumers.habits(from: gamma + beta, splitIndex: splitIdx)
        let splitOrder2 = SplitConsumers.habits(from: beta + gamma, splitIndex: splitIdx)
        #expect(splitOrder1.map(\.id) == ["beta cena|Cibo|Uscita", "gamma pranzo|Cibo|Uscita"])
        #expect(splitOrder2.map(\.id) == splitOrder1.map(\.id))
        #expect(splitOrder1.allSatisfy { $0.totalAmount == 60 })
    }

    // MARK: - Caso 52: Cache a impronta per SplitIndex

    @Test("Caso 52: SplitIndexCache colpisce la cache su dati invariati e si invalida su ogni modifica rilevante")
    func splitIndexFingerprintCache() {
        let cache = SplitIndexCache()
        let acc = Account(name: "Conto", type: .conto, initialBalance: 1000)

        let unrelated = Transaction(name: "Caffè", amount: 2, type: .uscita, category: "Cibo", date: date(2026, 11, 1), isDone: true, account: acc)
        // Zero split → fast path O(1)
        let emptyIdx = cache.index(splits: [], payments: [], transactions: [unrelated], currencyCode: "EUR")
        #expect(emptyIdx == .empty)
        #expect(cache.buildCount == 0)

        let cena = Transaction(name: "Cena", amount: 80, type: .uscita, category: "Cibo", date: date(2026, 11, 10), isDone: true, account: acc)
        let rimb = Transaction(name: "Rimborso", amount: 30, type: .entrata, category: "Cibo", date: date(2026, 11, 12), isDone: true, account: acc)
        let marco = SplitParticipant(id: UUID(), name: "Marco", order: 0)
        let anna = SplitParticipant(id: UUID(), name: "Anna", order: 1)
        let split = Split(expenseTransactionId: cena.id, mode: "equal", includeMe: true, participants: [marco, anna])
        let pay = SplitPayment(splitId: split.id, participantId: marco.id, kind: "money", amount: 30, transactionId: rimb.id, date: date(2026, 11, 12))

        // Prima costruzione → buildCount = 1
        let idx1 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "EUR")
        #expect(cache.buildCount == 1)
        #expect(idx1.statsAmount(of: cena) == Decimal(string: "26.68")!)

        // Chiamata identica → cache hit
        let idx2 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "EUR")
        #expect(cache.buildCount == 1)
        #expect(idx2 == idx1)

        // Modifica a un movimento NON collegato a split/incassi → ancora cache hit!
        unrelated.amount = 5
        let idx3 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "EUR")
        #expect(cache.buildCount == 1)
        #expect(idx3 == idx1)

        // Modifica allo split (archiviazione) → invalidazione!
        split.archivedAt = date(2026, 11, 20)
        let idx4 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "EUR")
        #expect(cache.buildCount == 2)
        #expect(idx4.statsAmount(of: cena) == Decimal(string: "53.34")!)

        // Modifica al movimento rimborso (diventa pianificato → A3 ignorato) → invalidazione!
        rimb.isDone = false
        let idx5 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "EUR")
        #expect(cache.buildCount == 3)
        #expect(idx5.statsAmount(of: cena) == 80)

        // Cambio valuta (EUR → JPY: unità intere) → invalidazione!
        split.archivedAt = nil
        let idx6 = cache.index(splits: [split], payments: [pay], transactions: [unrelated, cena, rimb], currencyCode: "JPY")
        #expect(cache.buildCount == 4)
        #expect(idx6.statsAmount(of: cena) == 28) // 80 / 3 in JPY: 26, 26, utente 28
    }

    // MARK: - Localizzazione 7 lingue per le chiavi S-80g

    @Test("Chiavi di localizzazione S-80g presenti e non vuote in tutte e 7 le lingue", arguments: ["it", "en", "de", "es", "fr", "ja", "zh-Hans"])
    func s80gLocalizationKeysPresent(language: String) throws {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let file = try Data(contentsOf: folder.appending(path: "Localizable.strings"))
        let plist = try PropertyListSerialization.propertyList(from: file, format: nil)
        let strings = try #require(plist as? [String: String])

        let required = [
            "+%@ da recuperare",
            "di cui %@ da recuperare",
            "Crediti da recuperare",
            "Includi nelle previsioni",
            "Somma i crediti aperti al saldo atteso e a «A conti fatti»",
        ]
        for key in required {
            let value = try #require(strings[key], "Missing key \(key) in \(language)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
