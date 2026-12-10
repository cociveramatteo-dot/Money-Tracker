import SwiftUI

/// Dice alla radice dell'app se il menu del «+» è aperto, così lo sfondo scuro può coprire anche
/// le fasce fuori da `ContentView` (sotto la barra di stato / banner demo e sotto la tab bar).
@MainActor @Observable
final class FabMenuState {
    static let shared = FabMenuState()
    var isOpen = false
}

/// Fasce scure sopra e sotto `ContentView`; l'interno lo scurisce `ContentView` stesso (sotto il «+»).
struct FabMenuDimEdges: View {
    let contentFrame: CGRect
    private var state: FabMenuState { .shared }

    var body: some View {
        GeometryReader { geo in
            let full = geo.size
            ZStack(alignment: .top) {
                Color.black.frame(height: max(0, contentFrame.minY))
                Color.black
                    .frame(height: max(0, full.height - contentFrame.maxY))
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(width: full.width, height: full.height, alignment: .top)
        }
        .ignoresSafeArea()
        .opacity(state.isOpen ? 0.28 : 0)
        .animation(.easeInOut(duration: 0.25), value: state.isOpen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
