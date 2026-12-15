import SwiftUI

/// Barra Sentiero: sole icone, con il «+» sulla stessa riga in un blocco a parte. Senza «+» la barra si allunga.
/// Tocco = cambia scheda; pressione di un secondo = pannello delle scorciatoie di quella scheda
/// (l'icona scivola a sinistra e resta sola). Lo stato di selezione resta del chiamante.
struct FloatingTabBar<Add: View>: View {
    let items: [TabBarItem]
    @Binding var selection: Int
    /// Scheda di cui è aperto il pannello scorciatoie.
    @Binding var openPanel: Int?
    /// Dove il «+» non c'è (Statistiche) la barra arriva fino al margine destro, uguale a quello sinistro.
    let showsAdd: Bool
    @ViewBuilder var add: Add

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var barWidth: CGFloat = 0

    /// Lo scivolamento dell'icona tenuta: abbastanza lento da vedersi, non solo da ritrovarsela a sinistra.
    private var slide: Animation? { reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.84) }
    /// Le altre icone spariscono subito, per lasciare libero il percorso; tornano quando il posto è di nuovo vuoto.
    private var fade: Animation { openPanel == nil ? .easeIn(duration: 0.2).delay(0.22) : .easeOut(duration: 0.12) }

    var body: some View {
        HStack(spacing: showsAdd ? TabBarMetrics.gap : 0) {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let lone = openPanel == item.id
                    TabBarButton(
                        item: item,
                        active: openPanel == nil ? selection == item.id : lone,
                        onTap: { tap(item) },
                        onHold: { openPanel = item.id }
                    )
                    // La tenuta scivola fino al primo posto, le altre spariscono. Senza `geometryGroup` il passaggio
                    // all'icona piena dissolve: svanisce a destra e ricompare a sinistra invece di scorrere.
                    .geometryGroup()
                    .offset(x: lone ? -CGFloat(index) * barWidth / CGFloat(max(1, items.count)) : 0)
                    .animation(slide, value: openPanel)
                    .opacity(openPanel == nil || lone ? 1 : 0)
                    .animation(fade, value: openPanel)
                    .allowsHitTesting(openPanel == nil || lone)
                    .accessibilityHidden(openPanel != nil && !lone)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
            .padding(.horizontal, DS.Space.xs)
            .frame(height: TabBarMetrics.height)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: TabBarMetrics.radius))
            .shadow(color: DS.ink.opacity(0.10), radius: 14, y: 8)
            .guideAnchor(.tabBar, cornerRadius: TabBarMetrics.radius, padding: 5)

            add.frame(width: showsAdd ? TabBarMetrics.addSize : 0, height: TabBarMetrics.addSize, alignment: .leading)
        }
        // Allungamento e accorciamento senza rimbalzo: si muove solo la barra, il contenuto cambia subito.
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: showsAdd)
        .padding(.horizontal, TabBarMetrics.margin)
        .padding(.bottom, TabBarMetrics.bottom)
    }

    private func tap(_ item: TabBarItem) {
        if openPanel != nil {
            openPanel = nil
            return
        }
        guard selection != item.id else { return }
        haptic(.soft)
        // Cambio scheda immediato, come una barra di sistema: animato, icone e intestazione lampeggiavano.
        selection = item.id
    }
}

enum TabBarMetrics {
    static let height: CGFloat = 66
    static let radius: CGFloat = 22
    static let margin: CGFloat = 14
    static let bottom: CGFloat = 14
    static let gap: CGFloat = 10
    /// Il «+», un po' più piccolo della barra e centrato su di essa.
    static let addSize: CGFloat = 58
    static let addRadius: CGFloat = 19
    /// Riquadro della barra: stesso spazio sopra e sotto (bottom + altezza + bottom); sotto resta solo la linea di Home di iOS.
    static let reservedHeight: CGFloat = height + bottom * 2
    /// Durata della pressione che apre il pannello; il cerchietto parte dopo `ringDelay`.
    static let holdDuration: Double = 1.0
    static let ringDelay: Double = 0.25
}

struct TabBarItem: Identifiable {
    let id: Int
    let title: LocalizedStringKey
    let symbol: String
    let selectedSymbol: String
    let identifier: String
}

/// Una voce della barra: icona a contorno, piena quando è la scheda attiva; cerchietto durante la tenuta.
private struct TabBarButton: View {
    let item: TabBarItem
    let active: Bool
    let onTap: () -> Void
    let onHold: () -> Void

    @State private var progress: CGFloat = 0
    @State private var ringTask: Task<Void, Never>? = nil
    @State private var holds = 0

    var body: some View {
        Image(systemName: active ? item.selectedSymbol : item.symbol)
            .font(.system(size: 21, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? DS.ink : DS.smoke)
            .frame(width: 44, height: 44)
            // Vuota e piena si scambiano dentro lo stesso riquadro: mentre la barra si allunga non si sdoppiano.
            .geometryGroup()
            .overlay {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(DS.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(progress > 0 ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: TabBarMetrics.height)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .onLongPressGesture(minimumDuration: TabBarMetrics.holdDuration, maximumDistance: 24) {
                stopRing()
                holds += 1
                onHold()
            } onPressingChanged: { pressing in
                if pressing { startRing() } else { stopRing() }
            }
            // Colpo pieno: sotto il dito fermo quello medio non si sentiva.
            .sensoryFeedback(trigger: holds) { _, _ in
                Haptics.isEnabled ? .impact(weight: .heavy, intensity: 1) : nil
            }
            .accessibilityElement()
            .accessibilityLabel(Text(item.title))
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : [.isButton])
            .accessibilityIdentifier(item.identifier)
            .accessibilityAction(.default, onTap)
            .accessibilityAction(named: Text("Scorciatoie"), onHold)
    }

    private func startRing() {
        ringTask?.cancel()
        ringTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(TabBarMetrics.ringDelay))
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: TabBarMetrics.holdDuration - TabBarMetrics.ringDelay)) { progress = 1 }
        }
    }

    private func stopRing() {
        ringTask?.cancel()
        ringTask = nil
        var transaction = SwiftUI.Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { progress = 0 }
    }
}
