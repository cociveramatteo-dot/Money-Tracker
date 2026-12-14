import XCTest
@testable import MoneyTracker

final class AmountScrambleTests: XCTestCase {
    func testDigitsSpinThenSettleFromTheLeft() {
        XCTAssertEqual(AmountScramble.frame(of: "12,50 €", progress: 0) { 7 }, "77,77 €")
        XCTAssertEqual(AmountScramble.frame(of: "12,50 €", progress: 0.7) { 7 }, "12,77 €")
        XCTAssertEqual(AmountScramble.frame(of: "12,50 €", progress: 1) { 7 }, "12,50 €")
        XCTAssertEqual(AmountScramble.frame(of: "•••• €", progress: 0) { 3 }, "3333 €")
        XCTAssertEqual(AmountScramble.frame(of: "•••• €", progress: 1) { 3 }, "•••• €")
    }
}
