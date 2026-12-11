import Foundation
import Testing
@testable import MoneyTracker

@Suite @MainActor struct StatisticsCategoryVisibilityTests {
    @Test func adjustmentCategoryIsHiddenFromPerCategoryBlock() {
        let all = [
            CategoryStat(name: "Cibo", icon: "fork.knife", amount: 60),
            CategoryStat(name: "Rettifica saldo", icon: "arrow.triangle.2.circlepath", amount: 500),
            CategoryStat(name: "Casa", icon: "house", amount: 40),
        ]
        let shown = StatisticsView.visibleCategories(all)
        #expect(shown.map(\.name) == ["Cibo", "Casa"])
        #expect(shown.reduce(Decimal.zero) { $0 + $1.amount } == 100)
    }

    @Test func onlyAdjustmentLeavesBlockEmpty() {
        let all = [CategoryStat(name: "Rettifica saldo", icon: "x", amount: 10)]
        #expect(StatisticsView.visibleCategories(all).isEmpty)
    }
}
