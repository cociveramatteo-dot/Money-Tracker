import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Monthly Start Notification (S-93)", .serialized)
@MainActor
struct MonthlyStartNotificationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
    private static let requiredKeys = [
        "notif_month_start_title",
        "notif_month_start_body_one",
        "notif_month_start_body_many",
    ]

    private func makeCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, cal: Calendar) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(for: schema, configurations: [ModelConfiguration.isolatedInMemory(schema: schema)])
    }

    @Test("nextFirstOfMonthAtNine picks strictly future 1st at 09:00 including year rollover")
    func nextFirstOfMonth() {
        let cal = makeCalendar()
        let midNov = date(2026, 11, 20, 14, 30, cal: cal)
        #expect(SystemNotificationManager.nextFirstOfMonthAtNine(after: midNov, calendar: cal) == date(2026, 12, 1, 9, 0, cal: cal))

        let firstBeforeNine = date(2026, 12, 1, 8, 59, cal: cal)
        #expect(SystemNotificationManager.nextFirstOfMonthAtNine(after: firstBeforeNine, calendar: cal) == date(2026, 12, 1, 9, 0, cal: cal))

        let firstAtNine = date(2026, 12, 1, 9, 0, cal: cal)
        #expect(SystemNotificationManager.nextFirstOfMonthAtNine(after: firstAtNine, calendar: cal) == date(2027, 1, 1, 9, 0, cal: cal))
    }

    @Test("Zero planned expenses in target month returns nil (no notification)")
    func zeroPlannedReturnsNil() throws {
        let cal = makeCalendar()
        let container = try makeContainer()
        let ctx = container.mainContext
        let now = date(2026, 11, 15, 10, 0, cal: cal) // target: December 2026

        // Expense in November (wrong month), done expense in Dec, transfer in Dec, income in Dec
        ctx.insert(Transaction(name: "Novembre", amount: 50, type: .uscita, date: date(2026, 11, 25, cal: cal), isDone: false))
        ctx.insert(Transaction(name: "Pagata", amount: 50, type: .uscita, date: date(2026, 12, 3, cal: cal), isDone: true))
        let transfer = Transaction(name: "Giroconto", amount: 100, type: .uscita, date: date(2026, 12, 4, cal: cal), isDone: false)
        transfer.isTransfer = true
        ctx.insert(transfer)
        ctx.insert(Transaction(name: "Stipendio", amount: 2000, type: .entrata, date: date(2026, 12, 27, cal: cal), isDone: false))
        try ctx.save()

        let summary = SystemNotificationManager.monthlyStartSummary(context: ctx, now: now, calendar: cal)
        #expect(summary == nil)
    }

    @Test("Counts manual planned + virtual recurring without double-counting materialized ones, picks earliest")
    func countsNextMonthAndDeduplicatesMaterialized() throws {
        let cal = makeCalendar()
        let container = try makeContainer()
        let ctx = container.mainContext
        let now = date(2026, 11, 15, 10, 0, cal: cal) // target: December 2026

        // Planned manual expense on Dec 10
        ctx.insert(Transaction(name: "Bolletta", amount: 80, type: .uscita, date: date(2026, 12, 10, cal: cal), isDone: false, isFixed: true))

        // Monthly recurring expense starting Nov 5 -> virtual occurrence on Dec 5 (earliest!)
        let ruleAffitto = RecurringRule(
            name: "Affitto",
            amount: 700,
            type: TransactionType.uscita.rawValue,
            isFixed: true,
            frequency: "mensile",
            startDate: date(2026, 11, 5, cal: cal)
        )
        ctx.insert(ruleAffitto)

        // Monthly recurring expense on Dec 2 ALREADY materialized and paid -> must NOT count
        let rulePaid = RecurringRule(
            name: "Abbonamento",
            amount: 10,
            type: TransactionType.uscita.rawValue,
            isFixed: true,
            frequency: "mensile",
            startDate: date(2026, 11, 2, cal: cal)
        )
        ctx.insert(rulePaid)
        let calc = RecurrenceCalculator(timeZone: cal.timeZone)
        let decInterval = cal.dateInterval(of: .month, for: date(2026, 12, 1, cal: cal))!
        let paidOcc = try #require(calc.occurrences(rule: RecurringSeriesEditor.snapshot(rulePaid), in: decInterval).first)
        let materializedPaid = Transaction(name: paidOcc.name, amount: paidOcc.amount, type: .uscita, date: paidOcc.date, isDone: true, isFixed: true)
        materializedPaid.id = paidOcc.id
        ctx.insert(materializedPaid)

        // Monthly recurring income -> must NOT count
        ctx.insert(RecurringRule(
            name: "Stipendio",
            amount: 2000,
            type: TransactionType.entrata.rawValue,
            frequency: "mensile",
            startDate: date(2026, 11, 1, cal: cal)
        ))

        try ctx.save()

        let summary = try #require(SystemNotificationManager.monthlyStartSummary(context: ctx, now: now, calendar: cal))
        #expect(summary.count == 2)
        #expect(summary.firstExpenseName == "Affitto")
        #expect(cal.component(.day, from: summary.firstExpenseDate) == 5)
        #expect(cal.component(.month, from: summary.firstExpenseDate) == 12)
        #expect(summary.targetFireDate == date(2026, 12, 1, 9, 0, cal: cal))
    }

    @Test("Italian singular and plural formatting matches S-93 specification")
    func italianFormatting() throws {
        let cal = makeCalendar()
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker/it.lproj")
        let itBundle = try #require(Bundle(path: root.path))
        let itLocale = Locale(identifier: "it_IT")

        let one = SystemNotificationManager.MonthlyStartSummary(
            targetFireDate: date(2026, 12, 1, 9, 0, cal: cal),
            targetMonthStart: date(2026, 12, 1, 0, 0, cal: cal),
            count: 1,
            firstExpenseName: "Affitto",
            firstExpenseDate: date(2026, 12, 5, 12, 0, cal: cal)
        )
        let oneContent = SystemNotificationManager.monthlyStartContent(summary: one, locale: itLocale, bundle: itBundle)
        #expect(oneContent.title == "Dicembre è iniziato")
        #expect(oneContent.body == "1 spesa in programma questo mese. La prima: Affitto, il 5 dicembre")

        let many = SystemNotificationManager.MonthlyStartSummary(
            targetFireDate: date(2026, 12, 1, 9, 0, cal: cal),
            targetMonthStart: date(2026, 12, 1, 0, 0, cal: cal),
            count: 8,
            firstExpenseName: "Affitto",
            firstExpenseDate: date(2026, 12, 5, 12, 0, cal: cal)
        )
        let manyContent = SystemNotificationManager.monthlyStartContent(summary: many, locale: itLocale, bundle: itBundle)
        #expect(manyContent.title == "Dicembre è iniziato")
        #expect(manyContent.body == "8 spese in programma questo mese. La prima: Affitto, il 5 dicembre")
    }

    @Test("All 3 S-93 keys exist and are non-empty across all 7 iOS languages")
    func allKeysPresentAcrossSevenLanguages() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")

        for lang in Self.languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in Self.requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing or empty '\(key)' in \(lang).lproj")
            }
        }
    }

    @Test("Plan has two notifications (next month and the one after) with distinct identifiers")
    func planCoversTwoMonths() throws {
        let cal = makeCalendar()
        let container = try makeContainer()
        let ctx = container.mainContext
        let now = date(2026, 11, 15, 10, 0, cal: cal) // targets: December and January
        ctx.insert(RecurringRule(
            name: "Affitto",
            amount: 700,
            type: TransactionType.uscita.rawValue,
            isFixed: true,
            frequency: "mensile",
            startDate: date(2026, 11, 5, cal: cal)
        ))
        try ctx.save()

        let plan = SystemNotificationManager.monthlyStartPlan(context: ctx, now: now, calendar: cal)
        #expect(plan.map(\.identifier) == ["fixed_reminder", "fixed_reminder_m2"])
        #expect(Set(plan.map(\.identifier)).count == 2)
        #expect(plan[0].summary.targetFireDate == date(2026, 12, 1, 9, 0, cal: cal))
        #expect(plan[1].summary.targetFireDate == date(2027, 1, 1, 9, 0, cal: cal))
        #expect(plan[1].summary.firstExpenseName == "Affitto")
        #expect(cal.component(.month, from: plan[1].summary.firstExpenseDate) == 1)
    }

    @Test("Second month without planned expenses is skipped, first still scheduled")
    func planSkipsEmptyMonth() throws {
        let cal = makeCalendar()
        let container = try makeContainer()
        let ctx = container.mainContext
        let now = date(2026, 11, 15, 10, 0, cal: cal)
        ctx.insert(Transaction(name: "Bolletta", amount: 80, type: .uscita, date: date(2026, 12, 10, cal: cal), isDone: false))
        try ctx.save()

        let plan = SystemNotificationManager.monthlyStartPlan(context: ctx, now: now, calendar: cal)
        #expect(plan.map(\.identifier) == ["fixed_reminder"])
    }
}
