import XCTest
@testable import MoneyTracker

@MainActor
final class CJKDateFormatTests: XCTestCase {
    private var date: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
    }

    private func text(_ format: String, _ template: String, _ locale: String) -> String {
        FormatterCache.localized(format, cjkTemplate: template, locale: Locale(identifier: locale)).string(from: date)
    }

    func testJapaneseAndChinesePutYearAndMonthFirst() {
        XCTAssertEqual(text("d MMM", "MMMd", "ja_JP"), "12月31日")
        XCTAssertEqual(text("d MMM", "MMMd", "zh_CN"), "12月31日")
        XCTAssertEqual(text("MMMM yyyy", "yMMMM", "ja_JP"), "2026年12月")
        XCTAssertEqual(text("MMMM yyyy", "yMMMM", "zh_CN"), "2026年12月")
    }

    func testOtherLanguagesKeepTheAppOrder() {
        XCTAssertEqual(text("d MMM", "MMMd", "it_IT"), "31 dic")
        XCTAssertEqual(text("d MMM", "MMMd", "en_US"), "31 Dec")
        XCTAssertEqual(text("MMMM yyyy", "yMMMM", "es_ES"), "diciembre 2026")
    }
}
