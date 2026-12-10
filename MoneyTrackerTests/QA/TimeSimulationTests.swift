import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

// MARK: - QA Fase 2 · simulazione nel tempo con invarianti (2026-12-10)
//
// Un utente sintetico, deterministico (seed fisso), vive per giorni/mesi/anni dentro un vero ModelContainer in memoria:
// apre l'app a giorni irregolari (anche pause di 3 settimane), registra spese, entrate, giroconti e pianificati,
// modifica e cancella movimenti, ha ricorrenze (giorno 27, 1, 29, 30, 31, settimanale, annuale al 29 febbraio).
// Un secondo «libro mastro» indipendente (`Mirror`) tiene i conti con l'aritmetica più semplice possibile:
// a ogni controllo il database e il libro mastro devono coincidere al centesimo.

// MARK: Generatore deterministico

struct QARandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {            // SplitMix64
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(n, 1))) }
    mutating func chance(_ percent: Int) -> Bool { int(100) < percent }
}

// MARK: Aritmetica di calendario indipendente (nessun Calendar di sistema)

enum QACivil {
    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
    static func daysIn(_ y: Int, _ m: Int) -> Int {
        switch m { case 2: return isLeap(y) ? 29 : 28; case 4, 6, 9, 11: return 30; default: return 31 }
    }
    /// Giorni dal 1970-01-01 (algoritmo di Howard Hinnant).
    static func dayNumber(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let y2 = m <= 2 ? y - 1 : y
        let era = (y2 >= 0 ? y2 : y2 - 399) / 400
        let yoe = y2 - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }
}

// MARK: Simulatore

@MainActor
final class QASimulator {
    struct Entry {
        var accountIndex: Int
        var signed: Decimal
        var isDone: Bool
        var isTransfer: Bool
        var category: String
        var date: Date
        var templateId: String
    }

    struct RuleSpec {
        var rule: RecurringRule
        var frequency: String
        var startY: Int, startM: Int, startD: Int
    }

    let calendar: Calendar
    let container: ModelContainer
    let context: ModelContext
    var rng: QARandom
    var accounts: [Account] = []
    var initialBalances: [Decimal] = []
    var objects: [UUID: Transaction] = [:]
    var mirror: [UUID: Entry] = [:]
    var ids: [UUID] = []
    var idIndex: [UUID: Int] = [:]
    var rules: [RuleSpec] = []
    var checks = 0
    var counter = 0
    let materializer: RecurringMaterializer

    init(seed: UInt64, accountCount: Int) throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome")!
        calendar = cal
        let schema = Schema(versionedSchema: SchemaV4.self)
        container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        context = container.mainContext
        rng = QARandom(seed: seed)
        materializer = RecurringMaterializer(timeZone: cal.timeZone)
        for i in 0..<accountCount {
            let initial = Decimal(rng.int(500_000)) / 100
            initialBalances.append(initial)
            let account = Account(name: "Conto \(i)", type: i == 0 ? .contanti : .conto, initialBalance: initial)
            context.insert(account)
            accounts.append(account)
        }
        AccountBalanceCache.shared.invalidateAll()
    }

    func date(start: Date, day: Int) -> Date { calendar.date(byAdding: .day, value: day, to: start)! }

    // MARK: libro mastro

    private func register(_ tx: Transaction, accountIndex: Int) {
        let signed = tx.type == TransactionType.entrata.rawValue ? tx.amount : -tx.amount
        mirror[tx.id] = Entry(accountIndex: accountIndex, signed: signed, isDone: tx.isDone, isTransfer: tx.isTransfer,
                              category: tx.category, date: tx.date, templateId: tx.templateId)
        objects[tx.id] = tx
        idIndex[tx.id] = ids.count
        ids.append(tx.id)
    }

    private func unregister(_ id: UUID) {
        guard let index = idIndex[id] else { return }
        let last = ids.removeLast()
        if last != id { ids[index] = last; idIndex[last] = index }
        idIndex[id] = nil
        mirror[id] = nil
        objects[id] = nil
    }

    private func randomEditableID() -> UUID? {
        guard !ids.isEmpty else { return nil }
        for _ in 0..<6 {
            let id = ids[rng.int(ids.count)]
            if let entry = mirror[id], !entry.isTransfer { return id }
        }
        return nil
    }

    // MARK: azioni dell'utente

    func addExpense(on day: Date, planned: Bool = false) {
        let accountIndex = rng.int(accounts.count)
        let isIncome = rng.chance(12)
        let cents = Decimal(rng.int(250_000) + 1) / 100
        counter += 1
        let tx = Transaction(name: "Mov \(counter)", amount: cents, type: isIncome ? .entrata : .uscita,
                             category: "Cat\(rng.int(14))", date: day, isDone: !planned, account: accounts[accountIndex])
        context.insert(tx)
        register(tx, accountIndex: accountIndex)
    }

    func addTransfer(on day: Date) {
        guard accounts.count > 1 else { return }
        let from = rng.int(accounts.count)
        var to = rng.int(accounts.count)
        if to == from { to = (to + 1) % accounts.count }
        let amount = Decimal(rng.int(80_000) + 1) / 100
        let group = UUID().uuidString
        let done = rng.chance(90)
        let debit = Transaction(name: "Giroconto", amount: amount, type: .uscita, category: "Giroconto", date: day,
                                isDone: done, isTransfer: true, transferGroupId: group, account: accounts[from])
        let credit = Transaction(name: "Giroconto", amount: amount, type: .entrata, category: "Giroconto", date: day,
                                 isDone: done, isTransfer: true, transferGroupId: group, account: accounts[to])
        context.insert(debit); context.insert(credit)
        register(debit, accountIndex: from); register(credit, accountIndex: to)
    }

    func editAmount() {
        guard let id = randomEditableID(), let tx = objects[id], var entry = mirror[id] else { return }
        let cents = Decimal(rng.int(250_000) + 1) / 100
        tx.amount = cents
        entry.signed = tx.type == TransactionType.entrata.rawValue ? cents : -cents
        mirror[id] = entry
    }

    func editCategory() {
        guard let id = randomEditableID(), let tx = objects[id], var entry = mirror[id] else { return }
        let category = "Cat\(rng.int(14))"
        tx.category = category
        entry.category = category
        mirror[id] = entry
    }

    func deleteOne() {
        // Le occorrenze generate dalle ricorrenze non si cancellano qui: il conteggio atteso resta esatto.
        guard let id = randomEditableID(), let entry = mirror[id], entry.templateId.isEmpty, let tx = objects[id] else { return }
        context.delete(tx)
        unregister(id)
    }

    // MARK: ricorrenze

    func createRules(simStart: Date, accountId: UUID) {
        func firstDate(withDay target: Int) -> Date {
            for offset in 0..<400 {
                let d = date(start: simStart, day: offset)
                if calendar.component(.day, from: d) == target { return d }
            }
            return simStart
        }
        let specs: [(String, String, String, Decimal, Date)] = [
            ("Stipendio", "mensile", "Entrata", Decimal(string: "1850.50")!, firstDate(withDay: 27)),
            ("Affitto", "mensile", "Uscita", Decimal(string: "720")!, firstDate(withDay: 1)),
            ("Abbonamento 29", "mensile", "Uscita", Decimal(string: "9.99")!, firstDate(withDay: 29)),
            ("Abbonamento 30", "mensile", "Uscita", Decimal(string: "14.90")!, firstDate(withDay: 30)),
            ("Abbonamento 31", "mensile", "Uscita", Decimal(string: "4.99")!, firstDate(withDay: 31)),
            ("Palestra", "settimanale", "Uscita", Decimal(string: "12.50")!, date(start: simStart, day: 2)),
            ("Assicurazione", "annuale", "Uscita", Decimal(string: "389.37")!, date(start: simStart, day: 20)),
            ("Bisestile", "annuale", "Uscita", Decimal(string: "29.02")!, calendar.date(from: DateComponents(year: 2024, month: 2, day: 29, hour: 12))!),
        ]
        for (name, frequency, type, amount, start) in specs {
            let rule = RecurringRule(name: name, amount: amount, type: type, accountId: accountId, frequency: frequency, startDate: start)
            context.insert(rule)
            let c = calendar.dateComponents([.year, .month, .day], from: start)
            rules.append(RuleSpec(rule: rule, frequency: frequency, startY: c.year!, startM: c.month!, startD: c.day!))
        }
    }

    /// Fa ciò che fa l'app all'apertura: materializza le ricorrenze e conferma i pianificati scaduti.
    func openApp(on now: Date) throws {
        _ = try materializer.materializeDue(context: context, now: now)
        let pendingTemplates = try context.fetch(FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.isDone == false && $0.templateId != "" }))
        for tx in pendingTemplates where mirror[tx.id] == nil {
            let index = accounts.firstIndex { $0.id == tx.account?.id } ?? 0
            register(tx, accountIndex: index)
        }
        let due = try context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.isDone == false && $0.date <= now }))
        for tx in due {
            tx.isDone = true
            mirror[tx.id]?.isDone = true
        }
    }

    // MARK: invarianti

    /// Occorrenze attese di una ricorrenza, calcolate con aritmetica civile propria, fino al mese di `now` incluso.
    func expectedOccurrences(_ spec: RuleSpec, now: Date) -> Int {
        let n = calendar.dateComponents([.year, .month], from: now)
        let endMonthY = n.month! == 12 ? n.year! + 1 : n.year!
        let endMonthM = n.month! == 12 ? 1 : n.month! + 1
        let endNumber = QACivil.dayNumber(endMonthY, endMonthM, 1)
        let startNumber = QACivil.dayNumber(spec.startY, spec.startM, spec.startD)
        switch spec.frequency {
        case "settimanale":
            return endNumber > startNumber ? (endNumber - 1 - startNumber) / 7 + 1 : 0
        case "mensile":
            var count = 0
            var y = spec.startY, m = spec.startM
            while QACivil.dayNumber(y, m, 1) < endNumber {
                let d = min(spec.startD, QACivil.daysIn(y, m))
                let number = QACivil.dayNumber(y, m, d)
                if number >= startNumber && number < endNumber { count += 1 }
                m += 1; if m == 13 { m = 1; y += 1 }
            }
            return count
        default: // annuale
            var count = 0
            var y = spec.startY
            while QACivil.dayNumber(y, spec.startM, 1) < endNumber {
                let d = min(spec.startD, QACivil.daysIn(y, spec.startM))
                let number = QACivil.dayNumber(y, spec.startM, d)
                if number >= startNumber && number < endNumber { count += 1 }
                y += 1
            }
            return count
        }
    }

    func checkInvariants(now: Date, label: String) throws {
        checks += 1
        AccountBalanceCache.shared.invalidateAll()
        try context.save()

        // 1. Saldo conto = saldo iniziale + Σ movimenti fatti, al centesimo.
        var expectedDone = initialBalances
        var expectedFuture = initialBalances
        var netNonTransfer = Decimal(0)
        for entry in mirror.values {
            expectedFuture[entry.accountIndex] += entry.signed
            if entry.isDone {
                expectedDone[entry.accountIndex] += entry.signed
                if !entry.isTransfer { netNonTransfer += entry.signed }
            }
        }
        for (index, account) in accounts.enumerated() {
            #expect(account.currentBalance == expectedDone[index], "[\(label)] saldo conto \(index)")
            #expect(account.futureBalance == expectedFuture[index], "[\(label)] saldo futuro conto \(index)")
        }

        // 2. I giroconti non toccano i totali: Σ saldi = Σ iniziali + Σ movimenti non-giroconto fatti.
        let totalNow = accounts.reduce(Decimal(0)) { $0 + $1.currentBalance }
        #expect(totalNow == initialBalances.reduce(Decimal(0), +) + netNonTransfer, "[\(label)] giroconti contati due volte")

        // 3. Nessun duplicato, e il database coincide col libro mastro.
        let all = try context.fetch(FetchDescriptor<Transaction>())
        #expect(all.count == mirror.count, "[\(label)] numero movimenti: db \(all.count) vs libro \(mirror.count)")
        #expect(Set(all.map(\.id)).count == all.count, "[\(label)] id duplicati")

        // 4. Ogni ricorrenza è stata generata esattamente una volta per occorrenza.
        var perTemplate: [String: Int] = [:]
        for tx in all where !tx.templateId.isEmpty { perTemplate[tx.templateId, default: 0] += 1 }
        for spec in rules {
            let expected = expectedOccurrences(spec, now: now)
            #expect(perTemplate[spec.rule.id.uuidString, default: 0] == expected,
                    "[\(label)] ricorrenza \(spec.rule.name): attese \(expected), trovate \(perTemplate[spec.rule.id.uuidString, default: 0])")
        }

        // 5. Somma per categoria = totale.
        var byCategoryDB: [String: Decimal] = [:]
        var byCategoryMirror: [String: Decimal] = [:]
        for tx in all where tx.isDone { byCategoryDB[tx.category, default: 0] += tx.signedAmount }
        for entry in mirror.values where entry.isDone { byCategoryMirror[entry.category, default: 0] += entry.signed }
        #expect(byCategoryDB == byCategoryMirror, "[\(label)] totali per categoria")
        #expect(byCategoryDB.values.reduce(0, +) == netNonTransfer + mirror.values.filter { $0.isDone && $0.isTransfer }.reduce(Decimal(0)) { $0 + $1.signed }, "[\(label)] Σ categorie ≠ totale")

        // 6. Proiezione di fine mese = saldo attuale + pianificati rimasti (regola indipendente).
        let entries = all.compactMap { tx -> BalanceTrail.Entry? in
            guard ProjectionRules.countsInProjection(tx, projectionDay: now, calendar: calendar) else { return nil }
            return BalanceTrail.Entry(date: tx.date, signedAmount: tx.signedAmount, isDone: tx.isDone)
        }
        let trail = BalanceTrail.make(currentBalance: totalNow, entries: entries, now: now, calendar: calendar)
        var plannedExpected = Decimal(0)
        for entry in mirror.values where !entry.isDone && !entry.isTransfer {
            if !entry.templateId.isEmpty || calendar.isDate(entry.date, equalTo: now, toGranularity: .month) {
                plannedExpected += entry.signed
            }
        }
        #expect(trail.plannedDelta == plannedExpected, "[\(label)] pianificati: sentiero \(trail.plannedDelta) vs libro \(plannedExpected)")
        #expect(trail.expectedBalance == totalNow + plannedExpected, "[\(label)] saldo atteso a fine mese")
        #expect(trail.actual.last?.balance == totalNow, "[\(label)] ultimo punto reale = saldo attuale")
    }
}

// MARK: Profili

struct QAProfile: CustomTestStringConvertible, Sendable {
    let name: String
    let days: Int
    let accounts: Int
    let actionsPerOpenDay: Int
    let seed: UInt64
    let checkEvery: Int
    var testDescription: String { name }
}

@Suite("QA · simulazione nel tempo con invarianti", .serialized)
@MainActor
struct TimeSimulationTests {
    nonisolated static let profiles: [QAProfile] = [
        .init(name: "nuovo-1-giorno", days: 1, accounts: 1, actionsPerOpenDay: 3, seed: 1, checkEvery: 1),
        .init(name: "nuovo-1-settimana", days: 7, accounts: 2, actionsPerOpenDay: 4, seed: 2, checkEvery: 1),
        .init(name: "regolare-1-mese", days: 31, accounts: 3, actionsPerOpenDay: 8, seed: 3, checkEvery: 1),
        .init(name: "regolare-6-mesi", days: 183, accounts: 4, actionsPerOpenDay: 36, seed: 4, checkEvery: 9),
        .init(name: "fedele-1-anno", days: 366, accounts: 4, actionsPerOpenDay: 30, seed: 5, checkEvery: 30),
        .init(name: "fedele-3-anni", days: 1096, accounts: 5, actionsPerOpenDay: 34, seed: 6, checkEvery: 61),
    ]

    @Test("Invarianti su tutti i giorni simulati", arguments: profiles)
    func profile(_ profile: QAProfile) throws {
        try Self.run(profile)
    }

    @Test("Power user: 5 anni, ~50.000 movimenti")
    func stressFiveYears() throws {
        try Self.run(.init(name: "stress-5-anni", days: 1826, accounts: 6, actionsPerOpenDay: 115, seed: 7, checkEvery: 180))
    }

    /// Il collaudo del collaudo: se qualcuno altera un importo nel database senza passare dal libro mastro,
    /// gli invarianti DEVONO accorgersene. Altrimenti i profili sopra non dimostrerebbero niente.
    @Test("Il simulatore vede un importo alterato, un duplicato e un movimento sparito")
    func harnessDetectsInjectedFaults() throws {
        let simulator = try QASimulator(seed: 99, accountCount: 2)
        let start = simulator.calendar.date(from: DateComponents(year: 2024, month: 1, day: 10, hour: 12))!
        simulator.createRules(simStart: start, accountId: simulator.accounts[0].id)
        for day in 0..<20 {
            let now = simulator.date(start: start, day: day)
            try simulator.openApp(on: now)
            for _ in 0..<5 { simulator.addExpense(on: now) }
        }
        let now = simulator.date(start: start, day: 19)
        try simulator.context.save()
        try simulator.checkInvariants(now: now, label: "pulito")   // senza guasti passa

        let all = try simulator.context.fetch(FetchDescriptor<Transaction>())
        let victim = try #require(all.first { $0.isDone && !$0.isTransfer && $0.templateId.isEmpty })
        victim.amount += Decimal(string: "0.01")!   // un solo centesimo, di nascosto
        withKnownIssue("un centesimo alterato deve essere visto") {
            try simulator.checkInvariants(now: now, label: "centesimo")
        }
        victim.amount -= Decimal(string: "0.01")!

        let duplicate = Transaction(name: "Doppione", amount: 5, type: .uscita, date: now, isDone: true, account: simulator.accounts[0])
        simulator.context.insert(duplicate)
        withKnownIssue("un movimento in più deve essere visto") {
            try simulator.checkInvariants(now: now, label: "doppione")
        }
        simulator.context.delete(duplicate)

        let template = try #require(all.first { !$0.templateId.isEmpty })
        simulator.context.delete(template)
        withKnownIssue("un'occorrenza di ricorrenza sparita deve essere vista") {
            try simulator.checkInvariants(now: now, label: "occorrenza sparita")
        }
    }

    static func run(_ profile: QAProfile) throws {
        let simulator = try QASimulator(seed: profile.seed, accountCount: profile.accounts)
        let calendar = simulator.calendar
        let start = calendar.date(from: DateComponents(year: 2024, month: 1, day: 10, hour: 12))!
        simulator.createRules(simStart: start, accountId: simulator.accounts[0].id)

        let clock = ContinuousClock()
        var openTime = Duration.zero
        var skipUntil = -1
        let began = clock.now
        for day in 0..<profile.days {
            let now = simulator.date(start: start, day: day)
            let isLast = day == profile.days - 1
            // Giorni di apertura irregolari: ~85% dei giorni, ogni tanto una pausa di 2-3 settimane.
            if !isLast {
                if day <= skipUntil { continue }
                if simulator.rng.chance(2) { skipUntil = day + 14 + simulator.rng.int(8); continue }
                if !simulator.rng.chance(85) { continue }
            }
            let t0 = clock.now
            try simulator.openApp(on: now)
            openTime += clock.now - t0
            let actions = simulator.rng.int(profile.actionsPerOpenDay + 1)
            for _ in 0..<actions {
                switch simulator.rng.int(100) {
                case 0..<62: simulator.addExpense(on: now)
                case 62..<72: simulator.addExpense(on: simulator.date(start: start, day: day + 1 + simulator.rng.int(20)), planned: true)
                case 72..<80: simulator.addTransfer(on: now)
                case 80..<88: simulator.editAmount()
                case 88..<93: simulator.editCategory()
                default: simulator.deleteOne()
                }
            }
            try simulator.context.save()
            AccountBalanceCache.shared.invalidateAll()
            if isLast || day % profile.checkEvery == 0 {
                try simulator.checkInvariants(now: now, label: "\(profile.name) giorno \(day)")
            }
        }
        let total = clock.now - began
        print("QA-METRIC profile=\(profile.name) movimenti=\(simulator.mirror.count) controlli=\(simulator.checks) aperture_ms=\(openTime.components.seconds * 1000 + openTime.components.attoseconds / 1_000_000_000_000_000) totale_s=\(total.components.seconds)")
        #expect(simulator.mirror.count > 0)
    }
}
