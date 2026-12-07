import Foundation

/// Calcoli puri condivisi dei consumatori iOS di `SplitIndex` (progetto S-80 §4.5–4.6, §8).
/// Ogni consumatore usa esclusivamente `SplitIndex` (`statsAmount`, `isSplitExpense`, `isReimbursement`, `openCredits`)
/// e `Decimal` ovunque (conversione a `Double` isolata solo per `MonthStat` di Swift Charts).
enum SplitConsumers {

    // MARK: - Statistiche (§4.5, §8)

    struct MonthStatisticsSummary: Equatable {
        let expenses: Decimal
        let income: Decimal
        let net: Decimal
        let categories: [CategoryAmount]
    }

    struct CategoryAmount: Equatable {
        let name: String
        let icon: String
        let amount: Decimal
    }

    /// Calcola uscite, entrate, netto e ripartizione per categoria del mese selezionato tramite `SplitIndex`.
    static func monthStatistics(
        transactions: [Transaction],
        month: Date,
        splitIndex: SplitIndex = .empty,
        calendar: Calendar = .current
    ) -> MonthStatisticsSummary {
        var expensesTotal = Decimal.zero
        var incomeTotal = Decimal.zero
        var byCategory: [String: (icon: String, amount: Decimal)] = [:]

        for t in transactions where t.isDone && !t.isTransfer && calendar.isDate(t.date, equalTo: month, toGranularity: .month) {
            let amount = splitIndex.statsAmount(of: t)
            if t.transactionType == .uscita {
                expensesTotal += amount
                // Se una spesa divisa ha quota effettiva 0 (es. !includeMe aperta), non aggiunge una categoria a 0 €.
                if amount > 0 || !splitIndex.isSplitExpense(t) {
                    let cur = byCategory[t.category] ?? (t.categoryIcon, Decimal.zero)
                    byCategory[t.category] = (cur.icon, cur.amount + amount)
                }
            } else {
                incomeTotal += amount
            }
        }

        let categories = byCategory
            .map { CategoryAmount(name: $0.key, icon: $0.value.icon, amount: $0.value.amount) }
            .sorted { lhs, rhs in
                if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
                return lhs.name < rhs.name
            }

        return MonthStatisticsSummary(
            expenses: expensesTotal,
            income: incomeTotal,
            net: incomeTotal - expensesTotal,
            categories: categories
        )
    }

    struct MonthlyTrendPoint: Equatable {
        let monthStart: Date
        let date: Date
        let expenses: Decimal
        let income: Decimal
    }

    /// Serie mensile esatta in `Decimal` sugli ultimi `monthsCount` mesi terminanti in `selectedMonth`.
    static func monthlyTrendDecimals(
        byMonth: [Date: [Transaction]],
        selectedMonth: Date,
        monthsCount: Int,
        splitIndex: SplitIndex = .empty,
        calendar: Calendar = .current
    ) -> [MonthlyTrendPoint] {
        (0..<monthsCount).reversed().compactMap { offset -> MonthlyTrendPoint? in
            guard let month = calendar.date(byAdding: .month, value: -offset, to: selectedMonth) else { return nil }
            let key = calendar.dateInterval(of: .month, for: month)?.start ?? month
            let ts = byMonth[key] ?? []
            var expenses = Decimal.zero
            var income = Decimal.zero
            for t in ts {
                let amount = splitIndex.statsAmount(of: t)
                if t.transactionType == .uscita {
                    expenses += amount
                } else {
                    income += amount
                }
            }
            return MonthlyTrendPoint(monthStart: key, date: month, expenses: expenses, income: income)
        }
    }

    static func prevMonthSpent(
        byMonth: [Date: [Transaction]],
        selectedMonth: Date,
        splitIndex: SplitIndex = .empty,
        calendar: Calendar = .current
    ) -> Decimal {
        guard let prev = calendar.date(byAdding: .month, value: -1, to: selectedMonth) else { return 0 }
        let key = calendar.dateInterval(of: .month, for: prev)?.start ?? prev
        return (byMonth[key] ?? [])
            .filter { $0.transactionType == .uscita }
            .reduce(Decimal.zero) { $0 + splitIndex.statsAmount(of: $1) }
    }

    // MARK: - Budget (§4.5, §8, caso 53)

    /// Speso per un singolo budget usando `SplitIndex.statsAmount` (usato da `PianificaView`, `BudgetHistorySheet`, `NotificationManager`).
    static func budgetSpent(
        for budget: Budget,
        outflows: [Transaction],
        splitIndex: SplitIndex = .empty
    ) -> Decimal {
        let cats: Set<String> = budget.category == "Tutti"
            ? []
            : Set(budget.category.split(separator: ",").map(String.init))
        return outflows.filter {
            (cats.isEmpty || cats.contains($0.category))
            && (budget.account == nil || $0.account?.id == budget.account?.id)
        }.reduce(Decimal.zero) { $0 + splitIndex.statsAmount(of: $1) }
    }

    // MARK: - Fisse del mese in Home (Q1, §8)

    struct FixedTotals: Equatable {
        let expenses: Decimal
        let income: Decimal
    }

    /// Totali delle voci fisse del mese di `referenceDate` (a prescindere da `isDone`), usando `SplitIndex.statsAmount`.
    static func monthlyFixedTotals(
        transactions: [Transaction],
        referenceDate: Date,
        splitIndex: SplitIndex = .empty,
        calendar: Calendar = .current
    ) -> FixedTotals {
        var expenses = Decimal.zero
        var income = Decimal.zero
        for t in transactions where t.isFixed && !t.isTransfer && calendar.isDate(t.date, equalTo: referenceDate, toGranularity: .month) {
            let amount = splitIndex.statsAmount(of: t)
            if t.transactionType == .uscita {
                expenses += amount
            } else {
                income += amount
            }
        }
        return FixedTotals(expenses: expenses, income: income)
    }

    // MARK: - Abitudini (§8)

    /// Rileva le abitudini tramite `RecurringSeriesDetector` senza modificarlo, applicando `SplitIndex`:
    /// - rimborsi puri (senza eccedenza) esclusi dal rilevamento (non sono entrate);
    /// - totali, media, ultimo importo e variabilità calcolati con `statsAmount`.
    static func habits(
        from transactions: [Transaction],
        splitIndex: SplitIndex = .empty
    ) -> [RecurringSeries] {
        guard !splitIndex.resultsBySplitId.isEmpty else {
            return RecurringSeriesDetector.detect(from: transactions).sorted(by: compareHabits)
        }

        let eligible = transactions.filter { tx in
            !splitIndex.isReimbursement(tx) || splitIndex.statsAmount(of: tx) > 0
        }
        let detected = RecurringSeriesDetector.detect(from: eligible)

        return detected.map { series in
            let amounts = series.occurrences.map { splitIndex.statsAmount(of: $0) }
            let total = amounts.reduce(Decimal.zero, +)
            let count = series.occurrences.count
            let average = count > 0 ? total / Decimal(count) : Decimal.zero
            let lastAmount = amounts.last ?? Decimal.zero
            let firstAmount = amounts.first ?? Decimal.zero
            let isVariable = !amounts.allSatisfy { $0 == firstAmount }

            return RecurringSeries(
                id: series.id,
                name: series.name,
                category: series.category,
                categoryIcon: series.categoryIcon,
                transactionType: series.transactionType,
                frequency: series.frequency,
                isVariableAmount: isVariable,
                count: series.count,
                totalAmount: total,
                average: average,
                lastAmount: lastAmount,
                firstDate: series.firstDate,
                lastDate: series.lastDate,
                occurrences: series.occurrences
            )
        }
        .sorted(by: compareHabits)
    }

    /// Ordine deterministico identico ad Android (`SplitConsumers.kt`): totale assoluto decrescente, poi `id` crescente.
    private static func compareHabits(_ lhs: RecurringSeries, _ rhs: RecurringSeries) -> Bool {
        let lhsTotal = abs(lhs.totalAmount)
        let rhsTotal = abs(rhs.totalAmount)
        if lhsTotal != rhsTotal { return lhsTotal > rhsTotal }
        return lhs.id < rhs.id
    }

    // MARK: - Previsioni Home / Conti / E se (§4.6, §6.3, §6.8, A7, A8, I6)

    struct ForecastAdjustment: Equatable {
        let totalExpected: Decimal
        let appliedCredits: Decimal
    }

    /// Applica i crediti aperti al totale «a conti fatti» se l'impostazione `splits.includeInForecast` è accesa.
    static func forecastWithCredits(
        baseExpected: Decimal,
        splitIndex: SplitIndex,
        includedAccountIds: Set<UUID>,
        projectionDay: Date,
        includeInForecast: Bool,
        calendar: Calendar = .current
    ) -> ForecastAdjustment {
        guard includeInForecast else {
            return ForecastAdjustment(totalExpected: baseExpected, appliedCredits: .zero)
        }
        let credits = splitIndex.openCredits(
            includedAccountIds: includedAccountIds,
            projectionDay: projectionDay,
            calendar: calendar
        )
        return ForecastAdjustment(totalExpected: baseExpected + credits, appliedCredits: credits)
    }
}
