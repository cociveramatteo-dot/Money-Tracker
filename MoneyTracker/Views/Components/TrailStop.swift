import SwiftUI

/// Un punto del sentiero che ha qualcosa da dire.
struct TrailStop: Equatable {
    let day: Int
    /// Saldo scritto nella nuvoletta.
    let balance: Decimal
    /// Saldo sulla linea (senza i crediti, che non sono disegnati).
    let lineBalance: Decimal
    let isToday: Bool
    var risk: TrailRisk? = nil

    /// Oggi, ogni giorno con movimenti in arrivo, fine mese.
    static func all(of trail: BalanceTrail, credits: Decimal, risks: [TrailRisk] = []) -> [TrailStop] {
        plain(of: trail, credits: credits).map { stop in
            var stop = stop
            stop.risk = risks.first { $0.day == stop.day }
            return stop
        }
    }

    private static func plain(of trail: BalanceTrail, credits: Decimal) -> [TrailStop] {
        var stops = [TrailStop(day: trail.today, balance: trail.currentBalance,
                               lineBalance: trail.currentBalance, isToday: true)]
        guard trail.hasPlanned else { return stops }
        for mark in trail.plannedMarks where mark.day > trail.today && mark.day < trail.daysInMonth && mark.day != stops.last?.day {
            stops.append(TrailStop(day: mark.day, balance: mark.balance, lineBalance: mark.balance, isToday: false))
        }
        stops.append(TrailStop(day: trail.daysInMonth, balance: trail.expectedBalance + credits,
                               lineBalance: trail.expectedBalance, isToday: false))
        return stops
    }

    /// Per il tocco: la fermata più vicina; nel passato, lontano da oggi, nessuna.
    static func nearest(to x: CGFloat, in stops: [TrailStop], layout: TrailLayout) -> TrailStop? {
        guard let first = stops.first, x >= layout.x(day: first.day) - 22 else { return nil }
        return stops.min { abs(layout.x(day: $0.day) - x) < abs(layout.x(day: $1.day) - x) }
    }

    /// L'ultima fermata raggiunta dal dito; prima di oggi nessuna.
    static func reached(by x: CGFloat, in stops: [TrailStop], layout: TrailLayout) -> TrailStop? {
        stops.last { layout.x(day: $0.day) <= x + 10 }
    }
}

/// Dove cade ogni giorno nel riquadro del sentiero.
struct TrailLayout {
    static let inset: CGFloat = 12   // spazio per l'alone del punto «oggi»
    let size: CGSize
    private let dayCount: Double
    private let low: Double
    private let span: Double

    init(trail: BalanceTrail, size: CGSize) {
        let values = (trail.actual + trail.projected).map { NSDecimalNumber(decimal: $0.balance).doubleValue }
        self.init(values: values, days: trail.daysInMonth, size: size)
    }

    init(values: [Double], days: Int, size: CGSize) {
        self.size = size
        dayCount = Double(max(days - 1, 1))
        low = values.min() ?? 0
        span = (values.max() ?? 0) - low
    }

    func x(day: Int) -> CGFloat {
        Self.inset + (size.width - Self.inset * 2) * CGFloat(Double(day - 1) / dayCount)
    }

    func point(day: Int, value: Double) -> CGPoint {
        let t = span > 0 ? (value - low) / span : 0.5
        return CGPoint(x: x(day: day), y: Self.inset + (size.height - Self.inset * 2) * CGFloat(1 - t))
    }

    func point(day: Int, balance: Decimal) -> CGPoint {
        point(day: day, value: NSDecimalNumber(decimal: balance).doubleValue)
    }
}
