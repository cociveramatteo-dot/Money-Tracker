import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Stress test «avanti nel tempo» (2026-12-10): 4 anni di vita dell'app, aperta ogni mese oppure
/// dopo lunghe pause, con regole mensili al 31, settimanali e annuali al 29 febbraio.
@Suite("Recurrence time travel", .serialized)
@MainActor
struct RecurringTimeTravelStressTests {
    // il container deve vivere quanto il contesto (altrimenti SwiftData va in crash)
    private let zone = TimeZone(identifier: "Europe/Rome")!
    private var materializer: RecurringMaterializer { RecurringMaterializer(timeZone: zone) }
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = zone
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private var keepAlive: [ModelContainer] = []

    private mutating func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        keepAlive.append(container)
        let context = container.mainContext
        let account = Account(name: "Conto", type: .conto, initialBalance: Decimal(1000))
        context.insert(account)
        for (name, frequency, start) in [
            ("Affitto31", "mensile", date(2026, 1, 31)),
            ("Palestra", "settimanale", date(2026, 1, 5)),
            ("Bollo", "annuale", date(2024, 2, 29)),
        ] {
            let rule = RecurringRule(name: name, amount: Decimal(string: "12.34")!, type: "Uscita",
                                     category: "Casa", categoryIcon: "house", notes: "", isFixed: true,
                                     frequency: frequency, startDate: start)
            rule.accountId = account.id
            context.insert(rule)
        }
        try context.save()
        return context
    }

    /// Le regole di due contesti hanno UUID diversi: si confronta per nome + data.
    private func ids(_ context: ModelContext) throws -> Set<String> {
        Set(try context.fetch(FetchDescriptor<Transaction>()).map { "\($0.name)|\($0.date.timeIntervalSince1970)" })
    }

    @Test("Aprendo l'app ogni mese per 4 anni: nessun doppione, mensile sempre a fine mese corretto, idempotente")
    mutating func monthlyOpenForFourYears() throws {
        let context = try makeContext()
        var now = date(2026, 1, 15)
        for _ in 0..<48 {
            try materializer.materializeDue(context: context, now: now)
            #expect(try materializer.materializeDue(context: context, now: now) == 0)
            now = calendar.date(byAdding: .month, value: 1, to: now)!
        }
        let all = try context.fetch(FetchDescriptor<Transaction>())
        #expect(Set(all.map(\.id)).count == all.count)
        let monthly = all.filter { $0.name == "Affitto31" }
        // gennaio 2026 … dicembre 2029 = 48 mesi, uno per mese
        #expect(monthly.count == 48)
        for item in monthly {
            let parts = calendar.dateComponents([.year, .month, .day], from: item.date)
            let last = calendar.range(of: .day, in: .month, for: item.date)!.count
            #expect(parts.day == min(31, last), "giorno errato \(parts)")
        }
        // Bollo annuale al 29/2: in anni non bisestili cade il 28/2 o 1/3, ma mai due volte nello stesso anno.
        let yearly = all.filter { $0.name == "Bollo" }
        let perYear = Dictionary(grouping: yearly) { calendar.component(.year, from: $0.date) }
        for (year, items) in perYear { #expect(items.count == 1, "bollo \(year): \(items.count)") }
    }

    @Test("Pausa di 10 mesi poi riapertura = stesso risultato dell'uso continuo")
    mutating func longPauseEqualsContinuousUse() throws {
        let continuous = try makeContext()
        var now = date(2026, 1, 15)
        while now <= date(2026, 12, 15) {
            try materializer.materializeDue(context: continuous, now: now)
            now = calendar.date(byAdding: .month, value: 1, to: now)!
        }
        let paused = try makeContext()
        try materializer.materializeDue(context: paused, now: date(2026, 1, 15))
        try materializer.materializeDue(context: paused, now: date(2026, 12, 15))
        let expected = try ids(continuous)
        let actual = try ids(paused)
        #expect(expected.count > 50)
        #expect(actual == expected)
    }

    @Test("Pausa oltre 36 mesi: recupero limitato, nessun crash, nessun doppione")
    mutating func veryLongPauseIsBounded() throws {
        let context = try makeContext()
        try materializer.materializeDue(context: context, now: date(2026, 1, 15))
        try materializer.materializeDue(context: context, now: date(2031, 6, 15))
        let all = try context.fetch(FetchDescriptor<Transaction>())
        #expect(Set(all.map(\.id)).count == all.count)
        let monthly = all.filter { $0.name == "Affitto31" }
        #expect(monthly.count <= 37 + 1)
        #expect(monthly.contains { calendar.component(.year, from: $0.date) == 2031 })
    }

    @Test("Cambio ora legale e capodanno: nessuna occorrenza settimanale persa o doppia")
    mutating func weeklyAcrossDSTAndNewYear() throws {
        let context = try makeContext()
        var now = date(2026, 1, 1)
        for _ in 0..<(52 * 3) {
            try materializer.materializeDue(context: context, now: now)
            now = calendar.date(byAdding: .day, value: 7, to: now)!
        }
        let weekly = try context.fetch(FetchDescriptor<Transaction>()).filter { $0.name == "Palestra" }
            .map(\.date).sorted()
        #expect(weekly.count > 140)
        for (a, b) in zip(weekly, weekly.dropFirst()) {
            let days = calendar.dateComponents([.day], from: a, to: b).day ?? 0
            #expect(days == 7, "intervallo \(days) giorni tra \(a) e \(b)")
        }
    }
}
