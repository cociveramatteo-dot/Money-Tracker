import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Budget Hero Flip Separation (R-11)", .serialized)
struct BudgetHeroFlipR11Tests {
    @Test("Budget di categoria e budget di conto non si sommano mai nella hero card")
    func separatesCategoryAndAccountBudgets() throws {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration.isolatedInMemory(schema: schema)
        )
        defer { _ = container }
        let ctx = container.mainContext

        let acc = Account(name: "Revolut", type: .conto, initialBalance: 1000)
        ctx.insert(acc)

        let catFood = Budget(category: "Cibo", monthlyLimit: 300, month: 12, year: 2026)
        let catMulti = Budget(category: "Casa,Trasporti", monthlyLimit: 200, month: 12, year: 2026)
        let accBudget = Budget(category: "Tutti", monthlyLimit: 1000, month: 12, year: 2026, account: acc)
        ctx.insert(catFood)
        ctx.insert(catMulti)
        ctx.insert(accBudget)
        try ctx.save()

        let spent: [PersistentIdentifier: Decimal] = [
            catFood.id: 150,
            catMulti.id: 100,
            accBudget.id: 400,
        ]

        let summary = BudgetHeroSummary.compute(budgets: [catFood, catMulti, accBudget], spentByBudgetId: spent)

        // Lato A: solo categorie -> 250 / 500 = 50% (il budget conto da 1000 NON è sommato)
        #expect(summary.categories.count == 2)
        #expect(summary.categories.used == 250)
        #expect(summary.categories.total == 500)
        #expect(abs(summary.categories.progress - 0.5) < 0.0001)

        // Lato B: solo conti -> 400 / 1000 = 40%
        #expect(summary.accounts.count == 1)
        #expect(summary.accounts.used == 400)
        #expect(summary.accounts.total == 1000)
        #expect(abs(summary.accounts.progress - 0.4) < 0.0001)
    }

    @Test("Lato vuoto ha totali a zero e progress 0")
    func emptySideHasZeroTotals() throws {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration.isolatedInMemory(schema: schema)
        )
        defer { _ = container }
        let ctx = container.mainContext

        let catFood = Budget(category: "Cibo", monthlyLimit: 300, month: 12, year: 2026)
        ctx.insert(catFood)
        try ctx.save()

        let summary = BudgetHeroSummary.compute(budgets: [catFood], spentByBudgetId: [catFood.id: 60])
        #expect(summary.categories.count == 1)
        #expect(summary.accounts == .empty)
        #expect(summary.accounts.progress == 0)
    }

    @Test("Chiavi R-11 presenti in tutte le 7 lingue")
    func localizationKeysPresent() {
        let keys = [
            "budget_hero_categories",
            "budget_hero_accounts",
            "budget_hero_flip_to_accounts",
            "budget_hero_flip_to_categories",
            "budget_hero_no_category_budgets",
            "budget_hero_no_account_budgets",
            "budget_hero_flip_hint_accounts",
            "budget_hero_flip_hint_categories",
        ]
        for loc in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            guard let path = Bundle.main.path(forResource: loc, ofType: "lproj"),
                  let bundle = Bundle(path: path) else {
                Issue.record("Missing bundle \(loc)")
                continue
            }
            for k in keys {
                let v = bundle.localizedString(forKey: k, value: "__MISSING__", table: nil)
                #expect(v != "__MISSING__" && !v.isEmpty, "Missing key \(k) in \(loc)")
            }
        }
    }
}
