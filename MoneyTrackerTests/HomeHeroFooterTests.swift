import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Card Sentiero: footer e badge crediti (S-80hero)")
struct HomeHeroFooterTests {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    private func makeV4Container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration.isolatedInMemory(schema: schema)
        )
    }

    @Test("Sentiero: senza spese fisse, pianificati né crediti la card è compatta; basta una cosa per farlo comparire")
    func trailVisibility() {
        let empty = HomeHeroFooterState.make(plannedDelta: 0, expectedBalance: 500, appliedCredits: 0, openCreditsTotal: 0)
        #expect(!empty.showsTrail(hasFixedExpenses: false))
        #expect(empty.showsTrail(hasFixedExpenses: true))   // spesa fissa anche già pagata
        let planned = HomeHeroFooterState.make(plannedDelta: -40, expectedBalance: 460, appliedCredits: 0, openCreditsTotal: 0)
        #expect(planned.showsTrail(hasFixedExpenses: false))
        let credit = HomeHeroFooterState.make(plannedDelta: 0, expectedBalance: 500, appliedCredits: 0, openCreditsTotal: 20)
        #expect(credit.showsTrail(hasFixedExpenses: false))  // credito da recuperare, anche con previsione crediti spenta
    }

    @Test("Previsione ON con pianificati e crediti aperti: saldo atteso include crediti e badge visibile")
    func forecastOnWithPlannedAndCredits() {
        let footer = HomeHeroFooterState.make(
            plannedDelta: Decimal(-100),
            expectedBalance: Decimal(900),
            appliedCredits: Decimal(string: "26.66") ?? 0,
            openCreditsTotal: Decimal(string: "26.66") ?? 0
        )
        #expect(footer.hasFooter)
        #expect(footer.expectedBalance == Decimal(string: "926.66"))
        #expect(footer.openCreditsTotal == Decimal(string: "26.66"))
    }

    @Test("Previsione OFF con pianificati e crediti aperti: saldo atteso esclude crediti ma badge resta visibile")
    func forecastOffWithPlannedStillShowsCreditsBadge() {
        let footer = HomeHeroFooterState.make(
            plannedDelta: Decimal(-100),
            expectedBalance: Decimal(900),
            appliedCredits: .zero,
            openCreditsTotal: Decimal(string: "26.66") ?? 0
        )
        #expect(footer.hasFooter)
        #expect(footer.expectedBalance == Decimal(900))
        #expect(footer.openCreditsTotal == Decimal(string: "26.66"))
    }

    @Test("Previsione OFF senza pianificati con crediti aperti: solo badge, nessun saldo atteso ridondante")
    func forecastOffWithoutPlannedOmitsRedundantExpectedBalance() {
        let footer = HomeHeroFooterState.make(
            plannedDelta: .zero,
            expectedBalance: Decimal(1000),
            appliedCredits: .zero,
            openCreditsTotal: Decimal(string: "26.66") ?? 0
        )
        #expect(footer.hasFooter)
        #expect(footer.expectedBalance == nil)
        #expect(footer.openCreditsTotal == Decimal(string: "26.66"))
    }

    @Test("Previsione ON senza pianificati con crediti applicati: mostra saldo atteso e badge")
    func forecastOnWithoutPlannedShowsExpectedAndBadge() {
        let footer = HomeHeroFooterState.make(
            plannedDelta: .zero,
            expectedBalance: Decimal(1000),
            appliedCredits: Decimal(string: "26.66") ?? 0,
            openCreditsTotal: Decimal(string: "26.66") ?? 0
        )
        #expect(footer.hasFooter)
        #expect(footer.expectedBalance == Decimal(string: "1026.66"))
        #expect(footer.openCreditsTotal == Decimal(string: "26.66"))
    }

    @Test("Crediti assenti o tutti saldati: badge nascosto con e senza pianificati")
    func zeroOpenCreditsHidesBadge() {
        let withPlanned = HomeHeroFooterState.make(
            plannedDelta: Decimal(-50),
            expectedBalance: Decimal(950),
            appliedCredits: .zero,
            openCreditsTotal: .zero
        )
        #expect(withPlanned.hasFooter)
        #expect(withPlanned.expectedBalance == Decimal(950))
        #expect(withPlanned.openCreditsTotal == nil)

        let withoutPlanned = HomeHeroFooterState.make(
            plannedDelta: .zero,
            expectedBalance: Decimal(1000),
            appliedCredits: .zero,
            openCreditsTotal: .zero
        )
        #expect(!withoutPlanned.hasFooter)
        #expect(withoutPlanned.expectedBalance == nil)
        #expect(withoutPlanned.openCreditsTotal == nil)
    }

    @Test("SplitIndex + forecastWithCredits: ON include, OFF esclude dal saldo atteso e da A conti fatti ma lascia il totale aperto")
    func splitIndexForecastOnOffAndSettled() throws {
        let container = try makeV4Container()
        let ctx = container.mainContext
        let day = date(2026, 12, 4)

        let account = Account(name: "Conto", type: .conto, initialBalance: 1000)
        ctx.insert(account)
        let expense = Transaction(name: "Cena", amount: 80, type: .uscita, category: "Cibo", date: day, isDone: true, account: account)
        ctx.insert(expense)
        let anna = SplitParticipant(id: UUID(), name: "Anna", owed: Decimal(string: "26.66"), order: 0)
        let split = Split(expenseTransactionId: expense.id, mode: "custom", includeMe: true, participants: [anna])
        ctx.insert(split)
        try ctx.save()

        let indexOpen = SplitSnapshotAdapter.buildIndex(splits: [split], payments: [], transactions: [expense], currencyCode: "EUR")
        let openPairs = DashboardView.openCreditPairs(splitIndex: indexOpen, transactions: [expense])
        let openTotal = openPairs.reduce(Decimal.zero) { $0 + $1.0.openCredit }
        #expect(openTotal == Decimal(string: "26.66"))

        let forecastOn = SplitConsumers.forecastWithCredits(
            baseExpected: Decimal(900),
            splitIndex: indexOpen,
            includedAccountIds: [account.id],
            projectionDay: day,
            includeInForecast: true,
            calendar: Self.calendar
        )
        #expect(forecastOn.appliedCredits == Decimal(string: "26.66"))
        #expect(forecastOn.totalExpected == Decimal(string: "926.66"))

        let forecastOff = SplitConsumers.forecastWithCredits(
            baseExpected: Decimal(900),
            splitIndex: indexOpen,
            includedAccountIds: [account.id],
            projectionDay: day,
            includeInForecast: false,
            calendar: Self.calendar
        )
        #expect(forecastOff.appliedCredits == .zero)
        #expect(forecastOff.totalExpected == Decimal(900))

        // Credito saldato: il residuo aperto torna a zero e il badge scompare
        let paymentTx = Transaction(name: "Rimborso Anna", amount: Decimal(string: "26.66") ?? 0, type: .entrata, category: "Cibo", date: day, isDone: true, account: account)
        ctx.insert(paymentTx)
        let payment = SplitPayment(splitId: split.id, participantId: anna.id, kind: "money", amount: Decimal(string: "26.66") ?? 0, transactionId: paymentTx.id, date: day)
        ctx.insert(payment)
        try ctx.save()

        let indexSettled = SplitSnapshotAdapter.buildIndex(splits: [split], payments: [payment], transactions: [expense, paymentTx], currencyCode: "EUR")
        let settledPairs = DashboardView.openCreditPairs(splitIndex: indexSettled, transactions: [expense, paymentTx])
        let settledTotal = settledPairs.reduce(Decimal.zero) { $0 + $1.0.openCredit }
        #expect(settledTotal == .zero)
    }
}
