import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// QA Fase 3 · quanto costano, in-process, le operazioni che la Home e le liste ripetono ad ogni ridisegno,
/// con 10.000 e 50.000 movimenti. I tempi sono stampati come `QA-TIMING` e confrontati con un budget largo
/// (il simulatore su Mac è più veloce di un iPhone di fascia media: il budget è per scoprire crescite non lineari).
@Suite("QA · costo delle operazioni ripetute con molti movimenti", .serialized)
@MainActor
struct ScalingTimingTests {
    private func makeData(count: Int) throws -> (ModelContainer, ModelContext, [Account]) {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        var accounts: [Account] = []
        for i in 0..<5 { let a = Account(name: "Conto \(i)", type: .conto, initialBalance: 1000); context.insert(a); accounts.append(a) }
        var seed: UInt64 = 42
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for i in 0..<count {
            let date = calendar.date(byAdding: .day, value: -(i * 1800 / max(count, 1)), to: now)!
            context.insert(Transaction(name: "Mov \(i)", amount: Decimal(next(20_000) + 1) / 100,
                                       type: next(9) == 0 ? .entrata : .uscita, category: "Cat\(next(12))",
                                       date: date, isDone: true, account: accounts[next(5)]))
        }
        try context.save()
        AccountBalanceCache.shared.invalidateAll()
        return (container, context, accounts)
    }

    @Test("Costo per 10.000 e 50.000 movimenti", arguments: [10_000, 50_000])
    func costs(count: Int) throws {
        let (container, context, accounts) = try makeData(count: count)
        defer { withExtendedLifetime(container) {} }
        let clock = ContinuousClock()
        func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }

        var all: [Transaction] = []
        let fetch = try clock.measure { all = try context.fetch(FetchDescriptor<Transaction>()) }

        // Come `projectionFingerprint()` della Home: legge 9 proprietà di OGNI movimento ad ogni ridisegno.
        let fingerprint = clock.measure {
            var hasher = Hasher()
            for t in all {
                hasher.combine(t.persistentModelID); hasher.combine(t.account?.persistentModelID); hasher.combine(t.date)
                hasher.combine(t.amount); hasher.combine(t.type); hasher.combine(t.isDone); hasher.combine(t.isFixed)
                hasher.combine(t.isTransfer); hasher.combine(t.templateId); hasher.combine(t.recurringFrequency)
            }
            _ = hasher.finalize()
        }

        let now = Date()
        let projection = clock.measure {
            let entries = all.compactMap { tx -> BalanceTrail.Entry? in
                guard ProjectionRules.countsInProjection(tx, projectionDay: now) else { return nil }
                return BalanceTrail.Entry(date: tx.date, signedAmount: tx.signedAmount, isDone: tx.isDone)
            }
            _ = BalanceTrail.make(currentBalance: 0, entries: entries, now: now)
        }

        AccountBalanceCache.shared.invalidateAll()
        let balances = clock.measure { for a in accounts { _ = a.currentBalance; _ = a.futureBalance } }
        let cachedBalances = clock.measure { for a in accounts { _ = a.currentBalance; _ = a.futureBalance } }

        let sorted = clock.measure { _ = all.sorted { $0.date > $1.date } }
        let grouped = clock.measure { _ = Dictionary(grouping: all) { Calendar.current.startOfDay(for: $0.date) } }

        // Dove va il tempo dell'impronta: costo di ogni singola proprietà su tutti i movimenti.
        var parts: [String] = []
        func probe(_ name: String, _ body: (Transaction, inout Hasher) -> Void) {
            let d = clock.measure { var h = Hasher(); for t in all { body(t, &h) }; _ = h.finalize() }
            parts.append("\(name)=\(Int(ms(d)))")
        }
        probe("id") { t, h in h.combine(t.persistentModelID) }
        probe("conto") { t, h in h.combine(t.account?.persistentModelID) }
        probe("data") { t, h in h.combine(t.date) }
        probe("importo") { t, h in h.combine(t.amount) }
        probe("tipo") { t, h in h.combine(t.type) }
        probe("flag") { t, h in h.combine(t.isDone); h.combine(t.isFixed); h.combine(t.isTransfer) }
        probe("stringhe") { t, h in h.combine(t.templateId); h.combine(t.recurringFrequency) }
        print("QA-TIMING-FINGERPRINT n=\(count) \(parts.joined(separator: " ")) (ms)")
        print("QA-TIMING n=\(count) fetch=\(Int(ms(fetch)))ms fingerprint=\(Int(ms(fingerprint)))ms proiezione=\(Int(ms(projection)))ms saldi_a_freddo=\(Int(ms(balances)))ms saldi_in_cache=\(String(format: "%.2f", ms(cachedBalances)))ms ordina=\(Int(ms(sorted)))ms raggruppa=\(Int(ms(grouped)))ms")
        #expect(ms(cachedBalances) < 5, "i saldi in cache non dovrebbero costare")
        #expect(ms(fingerprint) < Double(count) * 0.05, "l'impronta della Home cresce troppo con i movimenti")
    }
}
