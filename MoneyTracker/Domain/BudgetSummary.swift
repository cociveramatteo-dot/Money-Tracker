import Foundation
import SwiftData

/// R-11: Separazione netta tra budget di categoria e budget di conto nella card riassuntiva di Pianifica.
/// Un budget di conto ha `category == "Tutti"` (insieme categorie vuoto); i budget di categoria hanno almeno una categoria.
/// I due lati non vengono mai sommati insieme.
enum BudgetHeroSide: Equatable, Sendable {
    case categories
    case accounts
}

struct BudgetHeroSideTotals: Equatable, Sendable {
    let used: Decimal
    let total: Decimal
    let count: Int

    var progress: Double {
        guard total > 0 else { return 0 }
        return min((used / total).asDouble, 1.0)
    }

    static let empty = BudgetHeroSideTotals(used: 0, total: 0, count: 0)
}

struct BudgetHeroSummary: Equatable, Sendable {
    let categories: BudgetHeroSideTotals
    let accounts: BudgetHeroSideTotals

    func totals(for side: BudgetHeroSide) -> BudgetHeroSideTotals {
        switch side {
        case .categories: return categories
        case .accounts:   return accounts
        }
    }

    static func isAccountBudget(category: String) -> Bool {
        let trimmed = category.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "Tutti" { return true }
        let parts = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty
    }

    static func compute(
        budgets: [Budget],
        spentByBudgetId: [PersistentIdentifier: Decimal]
    ) -> BudgetHeroSummary {
        var catUsed: Decimal = 0
        var catTotal: Decimal = 0
        var catCount = 0
        var accUsed: Decimal = 0
        var accTotal: Decimal = 0
        var accCount = 0

        for b in budgets {
            let spent = spentByBudgetId[b.id] ?? 0
            if isAccountBudget(category: b.category) {
                accUsed += spent
                accTotal += b.monthlyLimit
                accCount += 1
            } else {
                catUsed += spent
                catTotal += b.monthlyLimit
                catCount += 1
            }
        }

        return BudgetHeroSummary(
            categories: BudgetHeroSideTotals(used: catUsed, total: catTotal, count: catCount),
            accounts: BudgetHeroSideTotals(used: accUsed, total: accTotal, count: accCount)
        )
    }
}
