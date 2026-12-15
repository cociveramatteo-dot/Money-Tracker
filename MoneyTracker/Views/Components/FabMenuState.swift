import SwiftUI

/// Dice alla radice dell'app se un menu o pannello scurisce lo schermo, così il velo può coprire anche
/// le fasce fuori da `ContentView` (sotto la barra di stato / banner demo e sotto la tab bar).
@MainActor @Observable
final class FabMenuState {
    static let shared = FabMenuState()
    /// Opacità del velo aperto in `ContentView` (menu del «+» o pannello scorciatoie); 0 = nessuno.
    var dim: Double = 0

    static let fabDim = 0.28
    static let panelDim = 0.18
}

/// Velo scuro dietro l'app (visibile solo fuori da `ContentView`, che scurisce da sé il proprio interno).
struct FabMenuBackgroundDim: View {
    private var state: FabMenuState { .shared }

    var body: some View {
        Color.black
            .opacity(state.dim)
            .animation(.easeInOut(duration: 0.25), value: state.dim)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
