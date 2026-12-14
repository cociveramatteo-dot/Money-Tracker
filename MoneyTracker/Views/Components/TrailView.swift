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
    /// Formatta (o oscura) l'importo nella nuvoletta; senza, il sentiero non si scorre.
    var money: ((Decimal) -> String)? = nil
    /// Crediti previsti a fine mese: l'ultima nuvoletta dice lo stesso saldo atteso della card.
    var credits: Decimal = 0
    /// Giorni in cui un conto o il totale va sotto zero.
    var risks: [TrailRisk] = []

    private let curveHeight: CGFloat = 56
    /// Fermata sotto il dito; `nil` quando il dito non c'è o è nel passato.
    @State private var selected: TrailStop?
    /// Aperta con un tocco: resta qualche secondo da sola.
    @State private var tapped = false

    var body: some View {
        VStack(spacing: 2) {
            TrailCanvas(trail: trail, reveal: reveal, riskDays: Set(risks.map(\.day)))
                .frame(height: curveHeight)
                // Un movimento nuovo sposta la curva, non la fa saltare.
                .animation(Motion.draw, value: trail)
                .overlay { if money != nil { scrubLayer } }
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

    /// Il dito percorre il sentiero: la nuvoletta si aggancia solo ai punti. Non cambia nessun dato.
    private var scrubLayer: some View {
        GeometryReader { geometry in
            let layout = TrailLayout(trail: trail, size: geometry.size)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    // Parte solo se il dito va in orizzontale: in verticale scorre la pagina.
                    .onTapGesture { location in
                        let stop = TrailStop.nearest(to: location.x, in: TrailStop.all(of: trail, credits: credits, risks: risks),
                                                     layout: layout)
                        tapped = true
                        selected = stop == selected ? nil : stop
                        if selected != nil { haptic(.light) }
                    }
                    .gesture(HorizontalPan { x in
                        tapped = false
                        let stop = x.flatMap {
                            TrailStop.reached(by: $0, in: TrailStop.all(of: trail, credits: credits, risks: risks), layout: layout)
                        }
                        if stop != selected {
                            selected = stop
                            if stop != nil { haptic(.light) }
                        }
                    })
                if let selected, let money {
                    let point = layout.point(day: selected.day, balance: selected.lineBalance)
                    Circle().stroke(DS.heroText, lineWidth: 2)
                        .frame(width: 15, height: 15)
                        .position(point)
                    TrailBubble(stop: selected, money: money, date: date(of: selected.day),
                                recovery: selected.risk?.recoveryDay.map { date(of: $0) },
                                point: point, width: geometry.size.width)
                }
            }
        }
        .task(id: tapped ? selected?.day : nil) {
            guard tapped, selected != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            selected = nil
        }
    }

    private func date(of day: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
    }
}

/// Trascinamento solo orizzontale: un `DragGesture` qui bloccherebbe lo scorrimento della pagina.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    /// Posizione del dito; `nil` quando lo alzi.
    let onMove: (CGFloat?) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onMove(context.converter.localLocation.x)
        default: onMove(nil)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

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

/// La nuvoletta sopra il punto, con la punta che lo indica anche vicino ai bordi.
/// Importo verde se va tutto bene, rosso con la spiegazione se qualcosa va sotto zero.
private struct TrailBubble: View {
    let stop: TrailStop
    let money: (Decimal) -> String
    let date: Date
    let recovery: Date?
    let point: CGPoint
    let width: CGFloat
    @State private var size = CGSize(width: 130, height: 46)

    var body: some View {
        let x = min(max(point.x - size.width / 2, 0), max(width - size.width, 0))
        VStack(spacing: 3) {
            if stop.isToday {
                Text("Saldo attuale").font(DS.Typo.caption)
            } else {
                Text("Atteso il \(date.formatted(.dateTime.day().month(.wide)))").font(DS.Typo.caption)
            }
            // Non solo il colore: c'è anche il segno.
            HStack(spacing: 5) {
                Image(systemName: stop.risk == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(DS.Typo.caption)
                Text(money(stop.balance)).font(DS.Typo.sectionTitle).monospacedDigit()
            }
            .foregroundStyle(stop.risk == nil ? DS.accent : DS.danger)
            if let risk = stop.risk { warning(risk) }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .foregroundStyle(DS.ink)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.heroDivider, lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            BubbleTip().fill(DS.paper)
                .frame(width: 12, height: 6)
                .offset(x: min(max(point.x - x - 6, 8), max(size.width - 20, 8)), y: 6)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .offset(x: x, y: point.y - size.height - 14)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func warning(_ risk: TrailRisk) -> some View {
        Group {
            if let total = risk.total {
                Text("Sei sotto di \(money(-total))")
                if let recovery {
                    Text("Torni in positivo il \(recovery.formatted(.dateTime.day().month(.wide)))")
                }
            } else if let account = risk.account {
                Text("\(account.name) va a \(money(account.balance))")
                if let move = risk.move {
                    // Più avanti il buco si allarga: la proposta copre tutto il mese, e lo dice.
                    if move.amount > -account.balance {
                        Text("Per tutto il mese sposta \(money(move.amount)) da \(move.fromName)").fontWeight(.semibold)
                            .frame(width: 190).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Sposta \(money(move.amount)) da \(move.fromName)").fontWeight(.semibold)
                    }
                }
            }
        }
        .font(DS.Typo.caption)
    }

    private nonisolated struct BubbleTip: Shape {
        nonisolated func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
            return p
        }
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
    let riskDays: Set<Int>

    init(trail: BalanceTrail, reveal: Double, riskDays: Set<Int> = []) {
        self.riskDays = riskDays
        self.trail = trail
        self.reveal = reveal
        series = TrailSeries(values: (trail.actual + trail.projected + trail.plannedMarks)
            .map { NSDecimalNumber(decimal: $0.balance).doubleValue })
    }

    var animatableData: AnimatablePair<Double, TrailSeries> {
        get { AnimatablePair(reveal, series) }
        set { reveal = newValue.first; series = newValue.second }
    }

    var body: some View {
        Canvas { context, size in draw(in: &context, size: size) }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let actualCount = trail.actual.count
        let projectedCount = trail.projected.count
        guard actualCount > 0, series.values.count >= actualCount + projectedCount + trail.plannedMarks.count else { return }
        let layout = TrailLayout(values: Array(series.values.prefix(actualCount + projectedCount)),
                                 days: trail.daysInMonth, size: size)
        func point(day: Int, value: Double) -> CGPoint { layout.point(day: day, value: value) }

        // Tratto reale: pieno, fino a dove è arrivato il punto.
        let actual = trail.actual.indices.map { point(day: trail.actual[$0].day, value: series.values[$0]) }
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
                route.append(point(day: p.day, value: series.values[actualCount + i]))
            }
            if route.count == 1, let end = trail.projected.last {   // oggi = ultimo giorno
                route.append(point(day: end.day, value: series.values[actualCount + projectedCount - 1]))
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
                let c = point(day: mark.day, value: series.values[actualCount + projectedCount + i])
                guard c.x <= reachedX + 0.5 else { continue }
                let risky = riskDays.contains(mark.day)
                context.fill(disc(c, risky ? 4.5 : 4), with: .color(risky ? DS.heroDanger : DS.hero))
                context.stroke(disc(c, risky ? 4.5 : 4), with: .color(risky ? DS.heroDanger : DS.heroPlanned), lineWidth: 2)
            }
            if ahead >= 1 {
                context.fill(disc(route[route.count - 1], 4.5),
                             with: .color(riskDays.contains(trail.daysInMonth) ? DS.heroDanger : DS.heroPlanned))
            }
        }

        // Il punto che percorre il sentiero, con alone (rosso se c'è già oggi un problema).
        let dot = riskDays.contains(trail.today) && reveal >= 1 ? DS.heroDanger : DS.heroAccent
        context.fill(Path(ellipseIn: CGRect(x: head.x - 12, y: head.y - 12, width: 24, height: 24)),
                     with: .color(dot.opacity(0.18)))
        context.fill(Path(ellipseIn: CGRect(x: head.x - 5.5, y: head.y - 5.5, width: 11, height: 11)),
                     with: .color(dot))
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
