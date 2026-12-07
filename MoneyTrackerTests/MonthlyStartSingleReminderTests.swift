import Foundation
import Testing
@testable import MoneyTracker

@MainActor
struct MonthlyStartSingleReminderTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, hour: Int = 12, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func expense(
        _ name: String, _ date: Date, createdAt: Date? = nil, planned: Bool = true
    ) -> SystemNotificationManager.MonthlyExpense {
        .init(id: UUID(), name: name, date: date, createdAt: createdAt ?? date, isPlannedOutflow: planned)
    }

    private func summary(_ expenses: [SystemNotificationManager.MonthlyExpense], now: Date? = nil)
        -> SystemNotificationManager.MonthlyStartSummary?
    {
        SystemNotificationManager.monthlyStartSummary(
            expenses: expenses, rules: [], now: now ?? date(11, 28), calendar: calendar
        )
    }

    @Test func ignoresOtherMonthsAndPaidExpenses() {
        #expect(summary([
            expense("Novembre", date(11, 29)),
            expense("Già pagata", date(12, 3), planned: false),
            expense("Gennaio", date(1, 5, year: 2027)),
        ]) == nil)
    }

    @Test func picksEarliestDayUsingHomeOrderWithinThatDay() throws {
        let expenses = [
            expense("Novembre", date(11, 29)),
            expense("Zeta", date(12, 5, hour: 21), createdAt: date(11, 21)),
            expense("Alfa", date(12, 5, hour: 8), createdAt: date(11, 20)),
        ] + (6...11).map { expense("Spesa \($0)", date(12, $0)) }

        let reminder = try #require(summary(expenses))
        #expect(reminder.targetFireDate == date(12, 1, hour: 9))
        #expect(reminder.count == 8)
        #expect(reminder.firstExpenseName == "Zeta")
        #expect(reminder.firstExpenseDate == date(12, 5, hour: 21))
    }

    @Test func openingOnFirstBeforeNineTargetsTheNextCalendarMonth() throws {
        let reminder = try #require(summary([
            expense("Dicembre", date(12, 5)),
            expense("Gennaio", date(1, 5, year: 2027)),
        ], now: date(12, 1, hour: 8)))
        #expect(reminder.targetFireDate == date(1, 1, hour: 9, year: 2027))
        #expect(reminder.firstExpenseName == "Gennaio")
    }

    @Test(arguments: [
        ("it", "Dicembre è iniziato", "1 spesa in programma questo mese. La prima: Affitto, il 5 dicembre", "8 spese in programma questo mese. La prima: Affitto, il 5 dicembre"),
        ("en", "December has started", "1 expense planned this month. First up: Affitto, on December 5", "8 expenses planned this month. First up: Affitto, on December 5"),
        ("de", "Dezember hat begonnen", "1 geplante Ausgabe diesen Monat. Erste: Affitto, am 5. Dezember", "8 geplante Ausgaben diesen Monat. Erste: Affitto, am 5. Dezember"),
        ("ja", "12月が始まりました", "今月の予定支出は1件です。最初はAffitto（12月5日）", "今月の予定支出は8件です。最初はAffitto（12月5日）"),
    ])
    func formatsLocalizedPlural(
        language: String, title: String, singular: String, plural: String
    ) throws {
        let bundleURL = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: bundleURL))
        let first = expense("Affitto", date(12, 5))
        let others = (6...12).map { expense("Spesa \($0)", date(12, $0)) }

        for (expenses, expected) in [([first], singular), ([first] + others, plural)] {
            let reminder = try #require(summary(expenses))
            let message = SystemNotificationManager.monthlyStartContent(
                summary: reminder, locale: Locale(identifier: language), bundle: bundle, timeZone: calendar.timeZone
            )
            #expect(message.title == title)
            #expect(message.body == expected)
        }
    }
}
