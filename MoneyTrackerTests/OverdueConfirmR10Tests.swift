import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Overdue Confirm Delay & Reschedule (R-10)", .serialized)
struct OverdueConfirmR10Tests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func date(_ day: Int, month: Int, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test("Soglie configurabili nextDay / threeDays / oneWeek / nextMonth")
    func configurableDelays() throws {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration.isolatedInMemory(schema: schema)
        )
        defer { _ = container }
        let ctx = container.mainContext

        let nov10 = date(10, month: 11)
        let d0 = Transaction(name: "Oggi", amount: 50, type: .uscita, date: date(10, month: 11), isDone: false, isFixed: true)
        let d1 = Transaction(name: "Ieri", amount: 50, type: .uscita, date: date(9, month: 11), isDone: false, isFixed: true)
        let d3 = Transaction(name: "TreGiorni", amount: 50, type: .uscita, date: date(7, month: 11), isDone: false, isFixed: true)
        let d7 = Transaction(name: "UnaSettimana", amount: 50, type: .uscita, date: date(3, month: 11), isDone: false, isFixed: true)
        let mo = Transaction(name: "MeseScorso", amount: 50, type: .uscita, date: date(31, month: 10), isDone: false, isFixed: true)
        let all = [d0, d1, d3, d7, mo]
        all.forEach { ctx.insert($0) }
        try ctx.save()

        #expect(Set(OverduePlannedMovements.list(from: all, relativeTo: nov10, delay: .nextDay, calendar: calendar).map(\.name)) == ["Ieri", "TreGiorni", "UnaSettimana", "MeseScorso"])
        #expect(Set(OverduePlannedMovements.list(from: all, relativeTo: nov10, delay: .threeDays, calendar: calendar).map(\.name)) == ["TreGiorni", "UnaSettimana", "MeseScorso"])
        #expect(Set(OverduePlannedMovements.list(from: all, relativeTo: nov10, delay: .oneWeek, calendar: calendar).map(\.name)) == ["UnaSettimana", "MeseScorso"])
        #expect(Set(OverduePlannedMovements.list(from: all, relativeTo: nov10, delay: .nextMonth, calendar: calendar).map(\.name)) == ["MeseScorso"])
    }

    @Test("minRescheduleDay impone data strettamente futura rispetto a oggi e alla spesa")
    func minRescheduleDayConstraints() {
        let nov10 = date(10, month: 11)
        let minPast = OverdueConfirmDelay.minRescheduleDay(for: date(3, month: 11), today: nov10, calendar: calendar)
        #expect(calendar.isDate(minPast, inSameDayAs: date(11, month: 11)))

        let minFuture = OverdueConfirmDelay.minRescheduleDay(for: date(15, month: 11), today: nov10, calendar: calendar)
        #expect(calendar.isDate(minFuture, inSameDayAs: date(16, month: 11)))

        #expect(OverdueConfirmDelay.from(raw: "invalid") == .nextDay)
    }

    @Test("Chiavi R-10 presenti in tutte le 7 lingue")
    func localizationKeysPresentInAllLocales() throws {
        let keys = [
            "Rimanda",
            "Riprogramma",
            "overdue_delay_next_day",
            "overdue_delay_three_days",
            "overdue_delay_one_week",
            "overdue_delay_next_month",
            "overdue_delay_title",
            "overdue_delay_subtitle",
            "postpone_alert_message",
            "reschedule_pick_date_hint",
        ]
        let locales = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        for loc in locales {
            guard let path = Bundle.main.path(forResource: loc, ofType: "lproj"),
                  let bundle = Bundle(path: path) else {
                Issue.record("Missing bundle for \(loc)")
                continue
            }
            for k in keys {
                let val = bundle.localizedString(forKey: k, value: "__MISSING__", table: nil)
                #expect(val != "__MISSING__" && !val.isEmpty, "Missing key '\(k)' in \(loc)")
            }
        }
    }
}
