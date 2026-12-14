import SwiftUI

/// Un solo ritmo per tutta l'app: brevi, senza rimbalzi, spente con «Riduci movimento» e nei test UI.
enum Motion {
    /// Spostamenti e riempimenti.
    static let move = Animation.smooth(duration: 0.32)
    /// Disegni del Sentiero e barre che si riempiono.
    static let draw = Animation.smooth(duration: 0.55)
    /// Entrata di un singolo elemento in una sequenza.
    static let pop = Animation.smooth(duration: 0.24)
    /// Distacco fra un elemento e il successivo; dal nono in poi entrano insieme.
    static let stagger = 0.022

    /// `--motion` le riaccende in un test, per registrarle e controllarle.
    @MainActor static var isOff: Bool {
        MoneyTrackerApp.isUITesting && !ProcessInfo.processInfo.arguments.contains("--motion")
    }
}

/// Entrata in sequenza: dissolvenza, piccola salita e scala. Non blocca i tocchi.
private struct PopIn: ViewModifier {
    let index: Int
    var rise: CGFloat = 8
    var scale: CGFloat = 0.92
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = Motion.isOff

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : scale)
            .offset(y: shown ? 0 : rise)
            .opacity(shown ? 1 : 0)
            .onAppear {
                guard !shown else { return }
                if reduceMotion {
                    shown = true
                } else {
                    withAnimation(Motion.pop.delay(Double(min(index, 8)) * Motion.stagger)) { shown = true }
                }
            }
    }
}

/// Frazione che parte da zero e raggiunge il valore quando la vista compare; poi segue i cambiamenti.
struct Filling<Content: View>: View {
    let value: Double
    var delay: Double = 0
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        content(reduceMotion || Motion.isOff ? value : shown)
            .onAppear {
                shown = 0
                withAnimation(Motion.draw.delay(0.04 + delay)) { shown = value }
            }
            .onChange(of: value) { _, next in withAnimation(Motion.move) { shown = next } }
    }
}

extension View {
    func popIn(_ index: Int, rise: CGFloat = 8, scale: CGFloat = 0.92) -> some View {
        modifier(PopIn(index: index, rise: rise, scale: scale))
    }
}

/// Importo che conta da zero quando compare e poi segue i cambiamenti.
struct CountingMoney: View {
    let value: Decimal
    let money: (Decimal) -> String
    var delay: Double = 0

    var body: some View {
        Filling(value: 1, delay: delay) { fraction in
            MoneyFrame(value: value, fraction: fraction, money: money)
        }
    }

    private struct MoneyFrame: View, @MainActor Animatable {
        let value: Decimal
        var fraction: Double
        let money: (Decimal) -> String

        var animatableData: Double {
            get { fraction }
            set { fraction = newValue }
        }

        var body: some View {
            guard fraction < 1 else { return Text(money(value)) }
            var partial = value * Decimal(max(0, fraction))
            var rounded = Decimal()
            NSDecimalRound(&rounded, &partial, 2, .plain)
            return Text(money(rounded))
        }
    }
}

extension EnvironmentValues {
    /// Il «+» della barra: i fogli di inserimento nascono da lì.
    @Entry var fabNamespace: Namespace.ID? = nil
}

private struct GrowsFromPlus: ViewModifier {
    @Environment(\.fabNamespace) private var namespace

    func body(content: Content) -> some View {
        if let namespace {
            content.navigationTransition(.zoom(sourceID: "fab", in: namespace))
        } else {
            content
        }
    }
}

extension View {
    func growsFromPlus() -> some View { modifier(GrowsFromPlus()) }
}
