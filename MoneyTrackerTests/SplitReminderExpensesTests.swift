import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-80k1: il piano promemoria costruito dalle sole spese divise aperte (`DashboardView.splitReminderExpenses`)
/// è identico a quello costruito scorrendo tutti i movimenti.
@MainActor
@Suite("Promemoria crediti: spese dalle coppie aperte (S-80k1)", .serialized)
struct SplitReminderExpensesTests {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func plan(
        index: SplitIndex,
        splits: [Split],
        expenses: [UUID: SplitReminderExpenseInfo],
        hide: Bool,
        now: Date
    ) -> [SplitReminderRequest] {
        SplitReminderPlanner.plan(
            index: index,
            splitCreatedAt: Dictionary(uniqueKeysWithValues: splits.map { ($0.id, $0.createdAt) }),
            expenses: expenses,
            reminderDays: 7,
            hideAmounts: hide,
            now: now,
            calendar: Self.calendar,
            money: { "\($0) €" }
        )
    }

    @Test("Piano identico: spese dalle coppie aperte vs tutti i movimenti")
    func planFromOpenCreditsMatchesFullScan() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, date: date(2026, 11, 28))
        let regalo = Transaction(name: "Regalo Leo", amount: 75, type: .uscita, date: date(2026, 11, 18))
        let treno = Transaction(name: "Biglietti treno", amount: 60, type: .uscita, date: date(2026, 11, 25))
        let grigliata = Transaction(name: "Spesa grigliata", amount: 45, type: .uscita, date: date(2026, 11, 24))
        let rimborso = Transaction(name: "Rimborso · Cena pizzeria · Marco", amount: 30, type: .entrata, date: date(2026, 11, 29))
        let normale = Transaction(name: "Caffè", amount: 2, type: .uscita, date: date(2026, 11, 27))
        let transactions = [cena, regalo, treno, grigliata, rimborso, normale]
        transactions.forEach { context.insert($0) }

        let marco = SplitParticipant(name: "Marco", order: 0)
        let anna = SplitParticipant(name: "Anna", order: 1)
        let splits = [
            Split(expenseTransactionId: cena.id, participants: [marco, anna], createdAt: date(2026, 11, 28)),
            Split(expenseTransactionId: regalo.id, participants: [SplitParticipant(name: "Luca", order: 0)], createdAt: date(2026, 11, 18)),
            Split(
                expenseTransactionId: treno.id,
                participants: [SplitParticipant(name: "Sara", settledAt: date(2026, 11, 26), order: 0)],
                createdAt: date(2026, 11, 25)
            ),
            Split(
                expenseTransactionId: grigliata.id,
                participants: [SplitParticipant(name: "Paolo", order: 0)],
                archivedAt: date(2026, 11, 26),
                createdAt: date(2026, 11, 24)
            )
        ]
        splits.forEach { context.insert($0) }
        let payment = SplitPayment(
            splitId: splits[0].id,
            participantId: marco.id,
            amount: 30,
            transactionId: rimborso.id,
            date: date(2026, 11, 29)
        )
        context.insert(payment)

        let index = SplitSnapshotAdapter.buildIndex(
            splits: splits, payments: [payment], transactions: transactions, currencyCode: "EUR"
        )
        let fullScan = Dictionary(uniqueKeysWithValues: transactions.map {
            ($0.id, SplitReminderExpenseInfo(id: $0.id, name: $0.name, date: $0.date))
        })
        let openCredits = DashboardView.openCreditPairs(splitIndex: index, transactions: transactions)
        let fromOpenCredits = DashboardView.splitReminderExpenses(openCredits: openCredits)

        // Solo le spese con un credito aperto: cena e regalo (treno saldato, grigliata archiviata).
        #expect(Set(fromOpenCredits.keys) == [cena.id, regalo.id])

        for now in [date(2026, 11, 20, hour: 9), date(2026, 11, 26, hour: 11), date(2026, 12, 10)] {
            for hide in [false, true] {
                let expected = plan(index: index, splits: splits, expenses: fullScan, hide: hide, now: now)
                let actual = plan(index: index, splits: splits, expenses: fromOpenCredits, hide: hide, now: now)
                #expect(actual == expected)
            }
        }
        #expect(!plan(index: index, splits: splits, expenses: fromOpenCredits, hide: false, now: date(2026, 11, 20, hour: 9)).isEmpty)
    }

    @Test("Zero split: nessuna spesa e piano vuoto")
    func emptyIndexGivesNoExpenses() {
        let openCredits = DashboardView.openCreditPairs(splitIndex: .empty, transactions: [])
        #expect(DashboardView.splitReminderExpenses(openCredits: openCredits).isEmpty)
    }
}
