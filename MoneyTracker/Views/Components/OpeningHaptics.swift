import SwiftUI
import UIKit

/// La vibrazione che accompagna l'animazione di apertura: un colpo per ogni barra, piccoli passi
/// mentre la linea sale, il «fatto» quando compare la freccia. Tempi presi da `BucktrailMarkFrame`.
@MainActor
enum OpeningHaptics {
    private static var task: Task<Void, Never>?

    /// (millisecondi dall'inizio, intensità). La freccia, a 2150 ms, chiude la sequenza.
    private static let steps: [(at: Int, intensity: CGFloat)] =
        [(250, 0.6), (400, 0.7), (550, 0.8)]
        + stride(from: 950, through: 1970, by: 170).enumerated().map { (i, ms) in (ms, 0.35 + CGFloat(i) * 0.08) }
    private static let arrow = 2150

    static func start() {
        guard Haptics.isEnabled, !UIAccessibility.isReduceMotionEnabled else { return }
        task = Task { @MainActor in
            let tick = UIImpactFeedbackGenerator(style: .light)
            tick.prepare()
            var now = 0
            for step in steps {
                try? await Task.sleep(for: .milliseconds(step.at - now))
                if Task.isCancelled { return }
                now = step.at
                tick.impactOccurred(intensity: step.intensity)
            }
            try? await Task.sleep(for: .milliseconds(arrow - now))
            if Task.isCancelled { return }
            haptic(.success)
        }
    }

    /// Animazione saltata con un tocco: la sequenza si ferma e resta un colpo solo.
    static func skip() {
        guard task != nil else { return }
        task?.cancel()
        task = nil
        haptic(.medium)
    }
}

/// Chiede una volta sola se si vogliono le vibrazioni. iOS non ha un permesso per questo e non dice
/// se «Vibrazione di sistema» è spenta: per questo il testo spiega dove accenderla.
private struct HapticsConsent: ViewModifier {
    private static let askedKey = "hapticsAsked"
    @ObservedObject private var reveal = AppReveal.shared
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content
            .task(id: reveal.isReady) {
                guard reveal.isReady, !MoneyTrackerApp.isUITesting, !MoneyTrackerApp.isRunningUnitTests,
                      !UserDefaults.standard.bool(forKey: Self.askedKey) else { return }
                // Prima si lascia finire l'ingresso della Home.
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                isAsking = true
            }
            .alert(Text("Vibrazioni"), isPresented: $isAsking) {
                Button("Attiva") { answer(true) }
                Button("No, grazie", role: .cancel) { answer(false) }
            } message: {
                Text("Bucktrail accompagna i tuoi gesti con una leggera vibrazione. Se non la senti, apri Impostazioni → Suoni e vibrazioni e accendi «Vibrazione di sistema».")
            }
    }

    private func answer(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Haptics.key)
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        if enabled { haptic(.success) }
    }
}

extension View {
    func asksForHaptics() -> some View { modifier(HapticsConsent()) }
}
