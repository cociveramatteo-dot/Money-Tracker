import Testing
@testable import MoneyTracker

struct SpokenTransactionTests {
    @Test func spokenAccountIsMatchedWithoutFallingBackToAnotherAccount() {
        let names = ["Carta", "Caffè", "Contanti"]
        #expect(SpokenTransaction.match("  CAFFE  ", in: names) == "Caffè")
        #expect(SpokenTransaction.match("Car", in: names) == nil)
        #expect(SpokenTransaction.match("   ", in: names) == nil)
    }

    @Test func ambiguousAccountRequiresAnUnambiguousName() {
        let names = ["Caffè", "Caffe"]
        #expect(SpokenTransaction.match("CAFFE", in: names) == nil)
        #expect(SpokenTransaction.match("Caffè", in: names) == "Caffè")
        #expect(SpokenTransaction.match("Carta", in: ["Carta", "Carta"]) == nil)
    }

    @Test func spokenCategoryUsesTheStoredCategoryName() {
        let names = ["Cibo", "Trasporti"]
        let localized = ["Cibo": "Food", "Trasporti": "Transport"]
        #expect(SpokenTransaction.match("food", in: names, displayName: { localized[$0] ?? $0 }) == "Cibo")
        #expect(SpokenTransaction.match("Assicurazioni", in: names) == nil)
    }
}
