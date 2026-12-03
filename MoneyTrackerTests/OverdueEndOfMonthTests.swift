import Foundation
import Testing
@testable import MoneyTracker

@MainActor
struct OverdueEndOfMonthTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    @Test(arguments: [
        [2026, 2, 28, 2026, 3, 1], [2028, 2, 29, 2028, 3, 1],
        [2026, 4, 30, 2026, 5, 1], [2026, 12, 31, 2027, 1, 1],
        [2024, 3, 31, 2024, 4, 1],
    ])
    func appearsAtEndOfMonthWithAtLeastOneDayAfterExpense(boundary: [Int]) throws {
        let year = boundary[0], month = boundary[1], last = boundary[2]
        let previousEvening = try date(year, month, last - 1, hour: 23)
        let lastMorning = try date(year, month, last)
        let lastEvening = try date(year, month, last, hour: 23)
        let nextMorning = try date(boundary[3], boundary[4], boundary[5])

        let option = OverdueConfirmDelay.endOfMonth
        #expect(!option.isOverdue(transactionDate: previousEvening, relativeTo: previousEvening, calendar: calendar))
        #expect(option.isOverdue(transactionDate: previousEvening, relativeTo: lastMorning, calendar: calendar))
        #expect(!option.isOverdue(transactionDate: lastEvening, relativeTo: lastEvening, calendar: calendar))
        #expect(option.isOverdue(transactionDate: lastEvening, relativeTo: nextMorning, calendar: calendar))
        #expect(!OverdueConfirmDelay.nextMonth.isOverdue(transactionDate: previousEvening, relativeTo: lastMorning, calendar: calendar))
        #expect(OverdueConfirmDelay.nextMonth.isOverdue(transactionDate: previousEvening, relativeTo: nextMorning, calendar: calendar))
    }

    @Test
    func savedPreferencesRetainTheirMeaning() {
        #expect(OverdueConfirmDelay.from(raw: "end_of_month") == .endOfMonth)
        #expect(OverdueConfirmDelay.from(raw: "next_month") == .nextMonth)
        #expect(OverdueConfirmDelay.from(raw: "") == .nextDay)
    }

    @Test(arguments: ["it", "en", "de", "es", "fr", "ja", "zh-Hans"])
    func labelExistsInEveryLanguage(language: String) throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker/\(language).lproj/Localizable.strings")
        let strings = try #require(NSDictionary(contentsOf: url) as? [String: String])
        let label = try #require(strings["overdue_delay_end_of_month"])
        #expect(!label.isEmpty)
        #expect(label != strings["overdue_delay_next_month"])
    }
}
