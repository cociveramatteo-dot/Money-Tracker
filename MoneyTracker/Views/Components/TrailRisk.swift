import Foundation

/// Un giorno del mese in cui i pianificati portano sotto zero un conto o il totale.
/// Funzione pura: legge saldi e pianificati, non cambia niente. I crediti da recuperare non contano.
struct TrailRisk: Equatable {
    struct Account: Equatable {
        let id: UUID
        let name: String
        let balance: Decimal
    }
    struct Planned: Equatable {
        let accountID: UUID
        let date: Date
        let amount: Decimal   // con segno
    }
    struct Shortfall: Equatable {
        let name: String
        let balance: Decimal  // negativo
    }
    /// Trasferimento che copre il buco senza mandare in rosso chi presta.
    struct Move: Equatable, Identifiable {
        let fromID: UUID
        let fromName: String
        let toID: UUID
        let amount: Decimal
        var id: String { "\(fromID)\(toID)\(amount)" }
    }

    let day: Int
    /// Totale dei conti, solo se è negativo.
    let total: Decimal?
    let account: Shortfall?
    let move: Move?
    /// Primo giorno in cui il totale torna a zero o sopra.
    let recoveryDay: Int?

    static func find(accounts: [Account], planned: [Planned], now: Date, calendar: Calendar = .current) -> [TrailRisk] {
        guard !accounts.isEmpty, !planned.isEmpty else { return [] }
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let lastDay = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let today = min(max(calendar.component(.day, from: now), 1), lastDay)

        // Stessi giorni del sentiero: gli scaduti a oggi, quelli oltre il mese all'ultimo giorno.
        var changes: [Int: [UUID: Decimal]] = [:]
        for item in planned {
            let raw = calendar.isDate(item.date, equalTo: monthStart, toGranularity: .month)
                ? calendar.component(.day, from: item.date)
                : (item.date < monthStart ? 1 : lastDay)
            changes[max(raw, today), default: [:]][item.accountID, default: 0] += item.amount
        }

        // Saldo di ogni conto a fine di ogni giorno con movimenti (più l'ultimo del mese).
        let days = Set(changes.keys).union([lastDay]).sorted()
        var running = Dictionary(accounts.map { ($0.id, $0.balance) }, uniquingKeysWith: { first, _ in first })
        var balances: [[UUID: Decimal]] = []
        for day in days {
            for (id, amount) in changes[day] ?? [:] where running[id] != nil { running[id, default: 0] += amount }
            balances.append(running)
        }
        let startTotal = accounts.reduce(Decimal(0)) { $0 + $1.balance }
        let totals = balances.map { $0.values.reduce(Decimal(0), +) }

        return days.indices.compactMap { index in
            let now = balances[index]
            let total = totals[index]
            let negativeTotal: Decimal? = total < 0 && total < startTotal ? total : nil
            // Sotto zero per colpa dei pianificati: chi era già in rosso e non peggiora non fa avviso.
            let short = accounts
                .compactMap { account -> (Account, Decimal)? in
                    guard let balance = now[account.id], balance < 0, balance < account.balance else { return nil }
                    return (account, balance)
                }
                .min { $0.1 < $1.1 }
            guard negativeTotal != nil || short != nil else { return nil }

            var move: Move?
            if negativeTotal == nil, let (debtor, _) = short {
                let need = -(balances[index...].compactMap { $0[debtor.id] }.min() ?? 0)
                // Il trasferimento si fa oggi: chi presta deve reggere anche i giorni prima del buco.
                let donor = accounts.filter { $0.id != debtor.id }
                    .map { account in (account, balances.compactMap { $0[account.id] }.min() ?? account.balance) }
                    .max { $0.1 < $1.1 }
                if need > 0, let (from, spare) = donor, min(spare, from.balance) >= need {
                    move = Move(fromID: from.id, fromName: from.name, toID: debtor.id, amount: need)
                }
            }
            let recovery = negativeTotal == nil ? nil : days.indices.first { $0 > index && totals[$0] >= 0 }.map { days[$0] }
            return TrailRisk(day: days[index], total: negativeTotal,
                             account: short.map { Shortfall(name: $0.0.name, balance: $0.1) },
                             move: move, recoveryDay: recovery)
        }
    }
}
