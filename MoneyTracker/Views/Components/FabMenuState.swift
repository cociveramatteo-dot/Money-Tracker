import SwiftUI

/// Dice alla radice dell'app se il menu del «+» è aperto, così il velo scuro può coprire anche
/// le fasce fuori da `ContentView` (sotto la barra di stato / banner demo e sotto la tab bar).
@MainActor @Observable
final class FabMenuState {
    static let shared = FabMenuState()
    var isOpen = false
}

/// Velo scuro dietro l'app (visibile solo fuori da `ContentView`, che scurisce da sé il proprio interno).
struct FabMenuBackgroundDim: View {
    private var state: FabMenuState { .shared }

    var body: some View {
        Color.black
            .opacity(state.isOpen ? 0.28 : 0)
            .animation(.easeInOut(duration: 0.25), value: state.isOpen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
