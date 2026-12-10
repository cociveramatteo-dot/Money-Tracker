import SwiftUI

/// Tab bar flottante Sentiero: capsula, h 66, raggio 24, margini 14.
/// Lo stato di selezione resta del chiamante (stessi indici della TabView).
struct FloatingTabBar: View {
    struct Item: Identifiable {
        let id: Int
        let title: LocalizedStringKey
        let symbol: String
        let identifier: String
    }

    let items: [Item]
    @Binding var selection: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let active = selection == item.id
                Button {
                    guard selection != item.id else { return }
                    haptic(.soft)
                    withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.72)) { selection = item.id }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.symbol)
                            .scaledFont(size: 17, weight: active ? .semibold : .regular)
                            .symbolEffect(.bounce, options: .nonRepeating, value: active ? 1 : 0)
                            .frame(width: 44, height: 28)
                            .background {
                                // La pillola scivola da una voce all'altra (stessa geometria condivisa).
                                if active {
                                    Capsule().fill(DS.accentSoft)
                                        .matchedGeometryEffect(id: "tabPill", in: pillNamespace)
                                }
                            }
                        Text(item.title)
                            .font(active ? DS.Typo.tabLabelActive : DS.Typo.tabLabel)
                            .lineLimit(1)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.5 : 0.6)
                            .allowsTightening(true)
                            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 2 : DS.Space.xs)
                    }
                    .foregroundStyle(active ? DS.ink : DS.smoke)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 66)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityShowsLargeContentViewer {
                    Label(item.title, systemImage: item.symbol)
                }
                .accessibilityIdentifier(item.identifier)
                .accessibilityAddTraits(active ? [.isSelected] : [])
            }
        }
        // La barra ha altezza fissa (66 pt): come la tab bar di sistema iOS e la controparte
        // Android (max 1.2x), limita la scala tipografica e delega l'ingrandimento estremo
        // al Large Content Viewer di sistema.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, DS.Space.xs)
        .frame(minHeight: 66)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: DS.ink.opacity(0.10), radius: 14, y: 8)
        .padding(.horizontal, 14)
        .padding(.bottom, 20)
    }

    /// Spazio da riservare ai contenuti sotto la barra (66 + 20 + respiro).
    static let reservedHeight: CGFloat = 66 + 20 + 8
}

#Preview("Light") {
    @Previewable @State var tab = 0
    FloatingTabBar(items: [
        .init(id: 0, title: "Home", symbol: "house", identifier: "tab_home"),
        .init(id: 1, title: "Movimenti", symbol: "list.bullet", identifier: "tab_movimenti"),
        .init(id: 2, title: "Statistiche", symbol: "chart.bar", identifier: "tab_statistiche"),
        .init(id: 3, title: "Pianifica", symbol: "scope", identifier: "tab_pianifica"),
        .init(id: 4, title: "Conti", symbol: "creditcard", identifier: "tab_conti"),
    ], selection: $tab)
    .background(DS.paper).environment(\.colorScheme, .light)
}
#Preview("Dark") {
    @Previewable @State var tab = 1
    FloatingTabBar(items: [
        .init(id: 0, title: "Home", symbol: "house", identifier: "tab_home"),
        .init(id: 1, title: "Movimenti", symbol: "list.bullet", identifier: "tab_movimenti"),
        .init(id: 2, title: "Statistiche", symbol: "chart.bar", identifier: "tab_statistiche"),
        .init(id: 3, title: "Pianifica", symbol: "scope", identifier: "tab_pianifica"),
        .init(id: 4, title: "Conti", symbol: "creditcard", identifier: "tab_conti"),
    ], selection: $tab)
    .background(DS.paper).environment(\.colorScheme, .dark)
}
