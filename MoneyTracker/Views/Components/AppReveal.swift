import SwiftUI
import Combine

/// Sa quando il contenuto dell'app è davvero sotto gli occhi: animazione di apertura finita e
/// blocco Face ID tolto. Le animazioni d'ingresso aspettano questo segnale, altrimenti
/// si consumano coperte. Ripartono solo dopo un nuovo blocco, mai cambiando scheda.
@MainActor
final class AppReveal: ObservableObject {
    static let shared = AppReveal()

    /// C'è un ingresso da mostrare: finché è vero le viste restano al punto di partenza.
    @Published private(set) var isPending = true
    /// Il contenuto è scoperto.
    @Published private(set) var isReady = false

    private var openingDone = false
    private var shielded = false
    private var consumer: Task<Void, Never>?

    func openingFinished() { openingDone = true; update() }
    func shield(_ visible: Bool) { shielded = visible; update() }
    /// Blocco vero (app in background con Face ID): al rientro si ripete l'ingresso.
    func arm() { consumer?.cancel(); consumer = nil; isPending = true; update() }

    private func update() {
        isReady = openingDone && !shielded
        guard isReady, isPending, consumer == nil else { return }
        consumer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.isPending = false
            self?.consumer = nil
        }
    }
}
