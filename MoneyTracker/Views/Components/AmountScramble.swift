import SwiftUI
import Observation

/// «Oscura importi» come un contatore meccanico: le cifre girano per un attimo e si fermano una
/// dopo l'altra sul puntino (o sul numero vero, quando si rimostrano). Ogni importo passa da
/// `currencyFormatted(hidden:)`, che legge `progress`: così si ridisegnano tutti insieme.
@MainActor
@Observable
final class AmountScramble {
    static let shared = AmountScramble()

    /// Da 0 a 1 mentre le cifre girano; `nil` a riposo.
    private(set) var progress: Double?
    private var runner: Task<Void, Never>?

    func start() {
        guard !Motion.isOff, !UIAccessibility.isReduceMotionEnabled else { return }
        runner?.cancel()
        progress = 0
        runner = Task { @MainActor [weak self] in
            let frames = 12
            for frame in 1...frames {
                try? await Task.sleep(for: .milliseconds(45))
                if Task.isCancelled { return }
                self?.progress = Double(frame) / Double(frames)
            }
            self?.progress = nil
        }
    }

    /// Un fotogramma: le posizioni (cifre o puntini) non ancora ferme mostrano una cifra a caso,
    /// quelle ferme il carattere finale. Si fermano da sinistra; il resto del testo non si muove.
    nonisolated static func frame(of target: String, progress: Double,
                                  digit: () -> Int = { Int.random(in: 0...9) }) -> String {
        func spins(_ c: Character) -> Bool { c.isNumber || c == "•" }
        let total = target.filter(spins).count
        var index = 0
        return String(target.map { character -> Character in
            guard spins(character) else { return character }
            index += 1
            // Tutte girano per il primo terzo, poi si fermano a turno.
            let stopsAt = 0.35 + 0.65 * Double(index) / Double(total)
            return progress >= stopsAt - 0.0001 ? character : Character(String(digit()))
        })
    }
}
