import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Stress test «dopo 6+ mesi di uso» (2026-12-10): 3 anni di movimenti su 8 conti in un vero
/// ModelContainer. I saldi devono coincidere con un calcolo indipendente, a centesimo,
/// e le operazioni di lettura devono restare veloci.
@Suite("Aged data volume", .serialized)
@MainActor
struct AgedDataVolumeStressTests {
    @Test("3 anni, 8 conti, ~4.600 movimenti: saldi esatti, ricarica da disco coerente, tempi contenuti")
    func threeYearsOfData() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        let start = calendar.date(from: DateComponents(year: 2023, month: 12, day: 1, hour: 12))!

        var accounts: [Account] = []
        for index in 0..<8 {
            let account = Account(name: "Conto \(index)", type: index == 0 ? .contanti : .conto,
                                  initialBalance: Decimal(string: "\(index * 100).37")!)
            context.insert(account)
            accounts.append(account)
        }
        var expectedDone = Array(repeating: Decimal(0), count: 8)
        var expectedFuture = Array(repeating: Decimal(0), count: 8)
        for index in 0..<8 { expectedDone[index] = accounts[index].initialBalance; expectedFuture[index] = expectedDone[index] }

        var generator = SystemRandomNumberGenerator()
        _ = generator
        var seed: UInt64 = 0x5EED
        func next() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) }

        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        var count = 0
        for day in 0..<1105 {
            let date = calendar.date(byAdding: .day, value: day, to: start)!
            for _ in 0..<(next() % 7) {   // 0…6 movimenti al giorno
                let accountIndex = next() % 8
                let cents = Decimal(next() % 250_000 + 1) / 100
                let isIncome = next() % 9 == 0
                let isDone = date <= now
                let type: TransactionType = isIncome ? .entrata : .uscita
                let tx = Transaction(name: "Movimento \(count) émoji 🧾 \(String(repeating: "x", count: next() % 120))",
                                     amount: cents, type: type, category: "Cat\(next() % 12)",
                                     date: date, isDone: isDone, account: accounts[accountIndex])
                context.insert(tx)
                let signed = isIncome ? cents : -cents
                if isDone { expectedDone[accountIndex] += signed }
                expectedFuture[accountIndex] += signed
                count += 1
            }
        }
        try context.save()
        AccountBalanceCache.shared.invalidateAll()
        #expect(count > 3000)

        let clock = ContinuousClock()
        let elapsed = try clock.measure {
            let fetched = try context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.name)]))
            #expect(fetched.count == 8)
            for account in fetched {
                let index = Int(account.name.dropFirst(6))!
                #expect(account.currentBalance == expectedDone[index], "saldo \(account.name)")
                #expect(account.futureBalance == expectedFuture[index], "futuro \(account.name)")
            }
            let all = try context.fetch(FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
            #expect(all.count == count)
            #expect(Set(all.map(\.id)).count == count)
        }
        #expect(elapsed < .seconds(15), "lettura troppo lenta: \(elapsed)")

        // Eliminazione di un conto: i suoi movimenti spariscono e gli altri saldi non cambiano.
        let victim = accounts[3]
        context.delete(victim)
        try context.save()
        AccountBalanceCache.shared.invalidateAll()
        let remaining = try context.fetch(FetchDescriptor<Account>())
        #expect(remaining.count == 7)
        for account in remaining {
            let index = Int(account.name.dropFirst(6))!
            #expect(account.currentBalance == expectedDone[index], "dopo elimina \(account.name)")
        }
        let orphans = try context.fetch(FetchDescriptor<Transaction>()).filter { $0.account == nil }
        #expect(orphans.isEmpty, "movimenti orfani dopo eliminazione conto: \(orphans.count)")
    }
}
