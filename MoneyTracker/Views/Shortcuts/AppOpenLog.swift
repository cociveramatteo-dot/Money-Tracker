import Foundation

/// Giorni in cui l'app è stata aperta: solo sul telefono, nessun dato finanziario, nessuna modifica allo schema.
enum AppOpenLog {
    static let defaultsKey = "appOpenDays"

    static func dayKey(_ date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func record(_ date: Date = Date(), defaults: UserDefaults = .standard) {
        let key = dayKey(date)
        var days = defaults.stringArray(forKey: defaultsKey) ?? []
        guard days.last != key, !days.contains(key) else { return }
        days.append(key)
        defaults.set(days, forKey: defaultsKey)
    }

    static func days(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: defaultsKey) ?? [])
    }
}

/// Un mese del calendario delle aperture (logica pura, coperta da test).
struct AppOpenMonth: Equatable {
    struct Day: Equatable, Identifiable {
        let id: Int
        let opened: Bool
        let isToday: Bool
        let isFuture: Bool
    }

    /// Caselle vuote prima del giorno 1, secondo il primo giorno della settimana del telefono.
    let leadingBlanks: Int
    let days: [Day]

    var openedCount: Int { days.filter(\.opened).count }
    var percent: Int { days.isEmpty ? 0 : Int((Double(openedCount) / Double(days.count) * 100).rounded()) }

    init(month: Date, today: Date, opened: Set<String>, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        leadingBlanks = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let todayStart = calendar.startOfDay(for: today)
        days = (1...count).map { number in
            let date = calendar.date(byAdding: .day, value: number - 1, to: start) ?? start
            return Day(
                id: number,
                opened: opened.contains(AppOpenLog.dayKey(date, calendar: calendar)),
                isToday: calendar.isDate(date, inSameDayAs: today),
                isFuture: calendar.startOfDay(for: date) > todayStart
            )
        }
    }
}
