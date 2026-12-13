import SwiftUI

/// Barra Sentiero: sole icone, con il «+» sulla stessa riga in un blocco a parte.
/// Tocco = cambia scheda; pressione di un secondo = pannello delle scorciatoie di quella scheda
/// (l'icona scivola a sinistra e resta sola). Lo stato di selezione resta del chiamante.
struct FloatingTabBar<Add: View>: View {
    let items: [TabBarItem]
    @Binding var selection: Int
    /// Scheda di cui è aperto il pannello scorciatoie.
    @Binding var openPanel: Int?
    /// Il «+»: vuoto in Statistiche, ma il posto resta, così le icone non si spostano.
    @ViewBuilder var add: Add

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var barWidth: CGFloat = 0

    private var spring: Animation? { reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82) }

    var body: some View {
        HStack(spacing: TabBarMetrics.gap) {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let lone = openPanel == item.id
                    TabBarButton(
                        item: item,
                        active: openPanel == nil ? selection == item.id : lone,
                        onTap: { tap(item) },
                        onHold: { withAnimation(spring) { openPanel = item.id } }
                    )
                    // La tenuta scivola fino al primo posto, le altre spariscono.
                    .offset(x: lone ? -CGFloat(index) * barWidth / CGFloat(max(1, items.count)) : 0)
                    .opacity(openPanel == nil || lone ? 1 : 0)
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

            add.frame(width: TabBarMetrics.height, height: TabBarMetrics.height)
        }
        .padding(.horizontal, TabBarMetrics.margin)
        .padding(.bottom, TabBarMetrics.bottom)
    }

    private func tap(_ item: TabBarItem) {
        if openPanel != nil {
            withAnimation(spring) { openPanel = nil }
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
    static let bottom: CGFloat = 20
    static let gap: CGFloat = 10
    /// Spazio da riservare ai contenuti sotto la barra (66 + 20 + respiro).
    static let reservedHeight: CGFloat = height + bottom + 8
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

    var body: some View {
        Image(systemName: active ? item.selectedSymbol : item.symbol)
            .font(.system(size: 21, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? DS.ink : DS.smoke)
            .frame(width: 44, height: 44)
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
                haptic(.medium)
                onHold()
            } onPressingChanged: { pressing in
                if pressing { startRing() } else { stopRing() }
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
