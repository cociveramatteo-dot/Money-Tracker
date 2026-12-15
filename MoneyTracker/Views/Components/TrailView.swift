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
        .onTapOutside(isActive: selected != nil) { selected = nil }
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
