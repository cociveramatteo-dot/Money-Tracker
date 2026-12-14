import SwiftUI

/// Ricorda se la cascata di ingresso della Home è già andata (una sola volta per avvio dell'app).
@MainActor private enum HomeCascadeState { static var played = false }

/// Le sezioni della Home entrano una dopo l'altra (dissolvenza + piccola salita) alla prima apertura.
/// Con «Riduci movimento» o nei test UI compaiono subito.
private struct CascadeIn: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = HomeCascadeState.played || Motion.isOff
    @ObservedObject private var appReveal = AppReveal.shared

    private func play() {
        guard !shown, appReveal.isReady else { return }
        if reduceMotion {
            shown = true
        } else {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(Double(index) * 0.06)) { shown = true }
        }
        if index == 0 {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                HomeCascadeState.played = true
            }
        }
    }

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 18)
            .onAppear(perform: play)
            .onChange(of: appReveal.isReady) { _, _ in play() }
    }
}

extension View {
    func cascadeIn(_ index: Int) -> some View { modifier(CascadeIn(index: index)) }
}
