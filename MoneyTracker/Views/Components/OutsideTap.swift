import SwiftUI
import UIKit

extension View {
    /// Selezioni e nuvolette si chiudono toccando un punto qualsiasi: finché `isActive`, un tocco **fuori**
    /// da questa vista chiama `action`. Il tocco arriva comunque a ciò che sta sotto il dito; scorrere non conta.
    func onTapOutside(isActive: Bool, perform action: @escaping () -> Void) -> some View {
        background { if isActive { OutsideTapListener(action: action) } }
    }
}

private struct OutsideTapListener: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> ListenerView { ListenerView() }
    func updateUIView(_ view: ListenerView, context: Context) { view.action = action }
    static func dismantleUIView(_ view: ListenerView, coordinator: ()) { view.detach() }

    /// Invisibile e trasparente ai tocchi: il riconoscitore sta sulla finestra, così vede tutto lo schermo.
    final class ListenerView: UIView, UIGestureRecognizerDelegate {
        var action: () -> Void = {}
        private var recognizer: UITapGestureRecognizer?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            recognizer = tap
        }

        func detach() {
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        @objc private func tapped(_ sender: UITapGestureRecognizer) {
            if !bounds.contains(sender.location(in: self)) { action() }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
