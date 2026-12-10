#if DEBUG
import SwiftData
import Foundation

/// Solo build di sviluppo e test di interfaccia (`-QABulkYears N`): aggiunge anni di movimenti sintetici ai dati demo
/// per misurare avvio, scorrimento e memoria con volumi realistici (QA Fase 3). Deterministico (seed fisso).
enum QABulkSeeder {
    static var requestedYears: Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-QABulkYears"), index + 1 < args.count else { return nil }
        return Int(args[index + 1])
    }

    @MainActor
    static func seed(context: ModelContext, years: Int, perDay: Int = 9) {
        guard let accounts = try? context.fetch(FetchDescriptor<Account>()), !accounts.isEmpty else { return }
        let categories = (try? context.fetch(FetchDescriptor<Category>()))?.map(\.name) ?? ["Altro"]
        var state: UInt64 = 0xB0CCA
        func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(max(n, 1)))
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let today = calendar.startOfDay(for: Date())
        for day in 1...(years * 365) {
            guard let date = calendar.date(byAdding: .day, value: -day, to: today),
                  let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) else { continue }
            for _ in 0..<next(perDay * 2 + 1) {
                let cents = Decimal(next(25_000) + 1) / 100
                context.insert(Transaction(
                    name: "Movimento \(day)-\(next(1000))", amount: cents,
                    type: next(9) == 0 ? .entrata : .uscita,
                    category: categories[next(categories.count)], date: noon, isDone: true,
                    account: accounts[next(accounts.count)]))
            }
        }
        context.safeSave()
        AccountBalanceCache.shared.invalidateAll()
    }
}
#endif
