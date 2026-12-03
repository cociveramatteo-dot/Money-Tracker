import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("R-08 List Sorting (Movements, Budgets, Goals)")
@MainActor
struct ListSortingTests {
    @Test("SortSpec toggles direction on same key and resets to default direction on new key")
    func sortSpecToggleBehavior() {
        var spec = SortSpec<MovementSortKey>.default
        #expect(spec.key == .date)
        #expect(spec.ascending == false)
        #expect(spec.isDefault)

        // Cliccando Data di nuovo: inverte in ascendente
        spec.select(.date)
        #expect(spec.key == .date)
        #expect(spec.ascending == true)
        #expect(!spec.isDefault)

        // Cliccando Nome: parte ascendente (A-Z)
        spec.select(.name)
        #expect(spec.key == .name)
        #expect(spec.ascending == true)

        // Cliccando Nome di nuovo: Z-A
        spec.select(.name)
        #expect(spec.ascending == false)

        // Cliccando Importo: parte discendente (più alto prima)
        spec.select(.amount)
        #expect(spec.key == .amount)
        #expect(spec.ascending == false)
    }

    @Test("Transactions sort accurately by date, amount, and name")
    func sortTransactionsAllKeys() {
        let now = Date()
        let t1 = Transaction(name: "Zaino", amount: Decimal(string: "80.00")!, type: .uscita, category: "Shopping", date: now.addingTimeInterval(-3600))
        let t2 = Transaction(name: "Affitto", amount: Decimal(string: "950.00")!, type: .uscita, category: "Casa", date: now.addingTimeInterval(-7200))
        let t3 = Transaction(name: "Bar", amount: Decimal(string: "3.50")!, type: .uscita, category: "Cibo", date: now)

        let byDateDesc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .date, ascending: false))
        #expect(byDateDesc.map(\.name) == ["Bar", "Zaino", "Affitto"])

        let byDateAsc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .date, ascending: true))
        #expect(byDateAsc.map(\.name) == ["Affitto", "Zaino", "Bar"])

        let byNameAsc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .name, ascending: true))
        #expect(byNameAsc.map(\.name) == ["Affitto", "Bar", "Zaino"])

        let byAmountDesc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .amount, ascending: false))
        #expect(byAmountDesc.map(\.name) == ["Affitto", "Zaino", "Bar"])

        let byAmountAsc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .amount, ascending: true))
        #expect(byAmountAsc.map(\.name) == ["Bar", "Zaino", "Affitto"])

        let byNameDesc = ListSorting.sortTransactions([t1, t2, t3], by: SortSpec(key: .name, ascending: false))
        #expect(byNameDesc.map(\.name) == ["Zaino", "Bar", "Affitto"])
        #expect(MovementSortKey.allCases == [.date, .amount, .name])
    }

    @Test("Budgets sort by usage, limit, and name")
    func sortBudgetsAllKeys() throws {
        let schema = Schema([Account.self, Transaction.self, Budget.self, Goal.self, Category.self, RecurringRule.self, Split.self, SplitPayment.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let ctx = container.mainContext

        let b1 = Budget(category: "Trasporti", monthlyLimit: 100, month: 12, year: 2026)
        let b2 = Budget(category: "Cibo", monthlyLimit: 400, month: 12, year: 2026)
        let b3 = Budget(category: "Svago", monthlyLimit: 200, month: 12, year: 2026)
        ctx.insert(b1); ctx.insert(b2); ctx.insert(b3)
        try ctx.save()

        let spent: [PersistentIdentifier: Decimal] = [
            b1.id: 90,   // 90%
            b2.id: 100,  // 25%
            b3.id: 120,  // 60%
        ]

        let byUsage = ListSorting.sortBudgets([b1, b2, b3], spentMap: spent, by: SortSpec(key: .usage, ascending: false))
        #expect(byUsage.map(\.category) == ["Trasporti", "Svago", "Cibo"])

        let byLimit = ListSorting.sortBudgets([b1, b2, b3], spentMap: spent, by: SortSpec(key: .limit, ascending: false))
        #expect(byLimit.map(\.category) == ["Cibo", "Svago", "Trasporti"])

        let byName = ListSorting.sortBudgets([b1, b2, b3], spentMap: spent, by: SortSpec(key: .name, ascending: true))
        #expect(byName.map(\.category) == ["Cibo", "Svago", "Trasporti"])
    }

    @Test("Goals sort by deadline, progress, target, and name")
    func sortGoalsAllKeys() {
        let now = Date()
        let g1 = Goal(name: "Viaggio", targetAmount: 2000, currentAmount: 1500, deadline: now.addingTimeInterval(86400 * 60))
        let g2 = Goal(name: "Auto", targetAmount: 10000, currentAmount: 2000, deadline: now.addingTimeInterval(86400 * 10))
        let g3 = Goal(name: "Fondo", targetAmount: 5000, currentAmount: 4500, deadline: nil)

        let byDeadline = ListSorting.sortGoals([g1, g2, g3], by: SortSpec(key: .deadline, ascending: true))
        #expect(byDeadline.map(\.name) == ["Auto", "Viaggio", "Fondo"])

        let byProgress = ListSorting.sortGoals([g1, g2, g3], by: SortSpec(key: .progress, ascending: false))
        #expect(byProgress.map(\.name) == ["Fondo", "Viaggio", "Auto"])

        let byTarget = ListSorting.sortGoals([g1, g2, g3], by: SortSpec(key: .target, ascending: false))
        #expect(byTarget.map(\.name) == ["Auto", "Fondo", "Viaggio"])

        let byName = ListSorting.sortGoals([g1, g2, g3], by: SortSpec(key: .name, ascending: true))
        #expect(byName.map(\.name) == ["Auto", "Fondo", "Viaggio"])
    }

    @Test("R-08 sort localization keys exist in all 7 locales")
    func sortKeysInAll7Locales() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let keys = ["Ordina", "Data", "Importo", "Nome", "Categoria", "Utilizzo", "Limite", "Scadenza", "Progresso", "Ordine crescente", "Ordine decrescente"]
        for lang in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let val = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!val.isEmpty, "Missing R-08 key '\(key)' in \(lang).lproj")
            }
        }
    }
}
