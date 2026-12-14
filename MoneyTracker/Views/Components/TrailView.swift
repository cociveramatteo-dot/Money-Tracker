import SwiftUI

/// Curva del saldo nel mese (solo Home). Riceve una serie già calcolata (`BalanceTrail`):
/// non ricalcola saldi. Nessuna cifra mostrata, quindi non serve oscurarla.
struct TrailView: View {
    let trail: BalanceTrail
    /// Primo e ultimo giorno del mese, per le etichette sotto la curva.
    let monthStart: Date
    let monthEnd: Date
    /// 0 = niente disegnato, 1 = sentiero completo.
    var reveal: Double = 1

    private let curveHeight: CGFloat = 56

    var body: some View {
        VStack(spacing: 2) {
            TrailCanvas(trail: trail, reveal: reveal)
                .frame(height: curveHeight)
                // Un movimento nuovo sposta la curva, non la fa saltare.
                .animation(Motion.draw, value: trail)
            HStack {
                Text(monthStart, format: .dateTime.day().month(.abbreviated))
                Spacer()
                Text("Oggi").foregroundStyle(DS.heroAccent).fontWeight(.semibold)
                Spacer()
                Text(monthEnd, format: .dateTime.day().month(.abbreviated))
            }
            .font(DS.Typo.caption)
            .foregroundStyle(DS.heroSecondary)
        }
        .accessibilityHidden(true)
    }
}

/// Come il disegno si divide fra tratto reale (percorso dal punto) e tratto previsto.
enum TrailReveal {
    static let actualShare = 0.72
    static func actual(_ reveal: Double) -> Double { min(1, max(0, reveal / actualShare)) }
    static func planned(_ reveal: Double) -> Double { min(1, max(0, (reveal - actualShare) / (1 - actualShare))) }

    /// Saldo sotto il punto quando ha percorso `fraction` del tratto reale.
    static func balance(of trail: BalanceTrail, at fraction: Double) -> Decimal {
        guard fraction < 1, trail.actual.count > 1 else { return trail.currentBalance }
        let position = fraction * Double(trail.actual.count - 1)
        let index = Int(position)
        let from = trail.actual[index].balance
        let to = trail.actual[min(index + 1, trail.actual.count - 1)].balance
        var value = from + (to - from) * Decimal(position - Double(index))
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        return rounded
    }
}

/// Valori della curva in un vettore, così SwiftUI può passare con continuità da una serie all'altra.
/// `nonisolated`: SwiftUI interpola anche fuori dal filo principale; isolato, l'app si chiudeva.
nonisolated struct TrailSeries: VectorArithmetic, Sendable {
    var values: [Double]

    static let zero = TrailSeries(values: [])

    private static func combine(_ a: TrailSeries, _ b: TrailSeries, _ op: (Double, Double) -> Double) -> TrailSeries {
        let count = max(a.values.count, b.values.count)
        return TrailSeries(values: (0..<count).map { i in
            op(i < a.values.count ? a.values[i] : 0, i < b.values.count ? b.values[i] : 0)
        })
    }

    static func + (a: TrailSeries, b: TrailSeries) -> TrailSeries { combine(a, b, +) }
    static func - (a: TrailSeries, b: TrailSeries) -> TrailSeries { combine(a, b, -) }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

private struct TrailCanvas: View, @MainActor Animatable {
    let trail: BalanceTrail
    var reveal: Double
    var series: TrailSeries

    init(trail: BalanceTrail, reveal: Double) {
        self.trail = trail
        self.reveal = reveal
        series = TrailSeries(values: (trail.actual + trail.projected + trail.plannedMarks)
            .map { NSDecimalNumber(decimal: $0.balance).doubleValue })
    }

    var animatableData: AnimatablePair<Double, TrailSeries> {
        get { AnimatablePair(reveal, series) }
        set { reveal = newValue.first; series = newValue.second }
    }

    private let inset: CGFloat = 12   // spazio per l'alone del punto «oggi»

    var body: some View {
        Canvas { context, size in draw(in: &context, size: size) }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let actualCount = trail.actual.count
        let projectedCount = trail.projected.count
        guard actualCount > 0, series.values.count >= actualCount + projectedCount + trail.plannedMarks.count else { return }
        let drawn = Array(series.values.prefix(actualCount + projectedCount))
        guard let lo = drawn.min(), let hi = drawn.max() else { return }
        let span = hi - lo
        let dayCount = Double(max(trail.daysInMonth - 1, 1))
        let width = size.width - inset * 2
        let height = size.height - inset * 2

        func point(day: Double, value: Double) -> CGPoint {
            let t = span > 0 ? (value - lo) / span : 0.5
            return CGPoint(x: inset + width * CGFloat((day - 1) / dayCount), y: inset + height * CGFloat(1 - t))
        }

        // Tratto reale: pieno, fino a dove è arrivato il punto.
        let actual = trail.actual.indices.map { point(day: Double(trail.actual[$0].day), value: series.values[$0]) }
        let walked = TrailReveal.actual(reveal) * Double(actualCount - 1)
        let whole = min(Int(walked), actualCount - 1)
        var head = actual[whole]
        if whole + 1 < actualCount {
            let f = CGFloat(walked - Double(whole))
            head = CGPoint(x: head.x + (actual[whole + 1].x - head.x) * f, y: head.y + (actual[whole + 1].y - head.y) * f)
        }
        var actualPath = Path()
        actualPath.move(to: actual[0])
        for i in 0...whole { actualPath.addLine(to: actual[i]) }
        actualPath.addLine(to: head)
        context.stroke(actualPath, with: .color(DS.heroAccent),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

        // Tratto proiettato: tratteggiato ambra (solo con pianificati), dopo che il punto è arrivato a oggi.
        let ahead = TrailReveal.planned(reveal)
        if trail.hasPlanned, ahead > 0, let today = actual.last {
            // Parte sempre dal punto reale di oggi; si usano solo i giorni dopo oggi.
            var route = [today]
            for (i, p) in trail.projected.enumerated() where p.day > trail.today {
                route.append(point(day: Double(p.day), value: series.values[actualCount + i]))
            }
            if route.count == 1, let end = trail.projected.last {   // oggi = ultimo giorno
                route.append(point(day: Double(end.day), value: series.values[actualCount + projectedCount - 1]))
            }
            var projectedPath = Path()
            projectedPath.move(to: route[0])
            for p in route.dropFirst() { projectedPath.addLine(to: p) }
            context.stroke(projectedPath.trimmedPath(from: 0, to: ahead), with: .color(DS.heroPlanned),
                           style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [1, 7]))

            let reachedX = today.x + (route[route.count - 1].x - today.x) * CGFloat(ahead)
            func disc(_ c: CGPoint, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
            // Un cerchio vuoto per ogni movimento pianificato; pieno a fine mese.
            // (niente cerchio per i pianificati di oggi: finirebbe sotto il pallino «oggi»)
            for (i, mark) in trail.plannedMarks.enumerated() where mark.day != trail.daysInMonth && mark.day > trail.today {
                let c = point(day: Double(mark.day), value: series.values[actualCount + projectedCount + i])
                guard c.x <= reachedX + 0.5 else { continue }
                context.fill(disc(c, 4), with: .color(DS.hero))
                context.stroke(disc(c, 4), with: .color(DS.heroPlanned), lineWidth: 2)
            }
            if ahead >= 1 {
                context.fill(disc(route[route.count - 1], 4.5), with: .color(DS.heroPlanned))
            }
        }

        // Il punto che percorre il sentiero, con alone.
        context.fill(Path(ellipseIn: CGRect(x: head.x - 12, y: head.y - 12, width: 24, height: 24)),
                     with: .color(DS.heroAccent.opacity(0.18)))
        context.fill(Path(ellipseIn: CGRect(x: head.x - 5.5, y: head.y - 5.5, width: 11, height: 11)),
                     with: .color(DS.heroAccent))
    }
}

#Preview("Con pianificati") {
    let cal = Calendar.current
    let now = Date()
    let trail = BalanceTrail.make(
        currentBalance: 4218,
        entries: [
            .init(date: now.addingTimeInterval(-86400 * 8), signedAmount: -300, isDone: true),
            .init(date: now.addingTimeInterval(86400 * 6), signedAmount: -400, isDone: false),
            .init(date: now.addingTimeInterval(86400 * 12), signedAmount: -178, isDone: false),
        ], now: now, calendar: cal)
    let start = cal.dateInterval(of: .month, for: now)!.start
    let end = cal.date(byAdding: .day, value: trail.daysInMonth - 1, to: start)!
    return TrailView(trail: trail, monthStart: start, monthEnd: end)
        .padding().background(DS.hero)
}
