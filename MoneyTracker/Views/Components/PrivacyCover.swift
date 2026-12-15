import UIKit

/// Saldi e movimenti non restano leggibili nell'anteprima del cambio app: appena l'app perde il primo piano
/// ogni finestra si sfoca (fogli e avvisi compresi), e torna nitida al rientro.
@MainActor
enum PrivacyCover {
    private static var covers: [UIView] = []
    private static var isStarted = false

    static func start() {
        guard !isStarted else { return }
        isStarted = true
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { show() }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { hide() }
        }
    }

    static func show() {
        guard covers.isEmpty else { return }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.windowLevel == .normal }
        for window in windows {
            let cover = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
            cover.frame = window.bounds
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.accessibilityIdentifier = "privacyCover"
            window.addSubview(cover)
            covers.append(cover)
        }
    }

    static func hide() {
        covers.forEach { $0.removeFromSuperview() }
        covers = []
    }
}
