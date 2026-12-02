import SwiftUI

/// Punto unico di blocco in sola lettura su iOS (§7, S-92d).
/// In `expired` / `notStarted` impedisce qualsiasi scrittura e apre il paywall.
/// L'export, la demo, il What-If, la sync e le impostazioni restano SEMPRE liberi.
@MainActor
enum FullAccessGate {
    /// Esegue `action` solo se l'utente ha accesso completo (`full`, `trial`, `loading` o `demo`);
    /// altrimenti apre il paywall con il contesto indicato.
    @discardableResult
    static func run(
        store: EntitlementStore = .shared,
        context: PaywallContext = .writeAttempt,
        _ action: () -> Void
    ) -> Bool {
        if store.canWrite {
            action()
            return true
        }
        store.presentedPaywallContext = context
        return false
    }

    /// Cintura centrale per le funzioni di scrittura: `true` se si può scrivere, altrimenti apre il paywall
    /// e restituisce `false` (la funzione chiamante deve uscire senza toccare i dati).
    static func allowWrite(
        store: EntitlementStore = .shared,
        context: PaywallContext = .writeAttempt
    ) -> Bool {
        #if DEBUG
        // Solo build di sviluppo: i test unitari della logica dati (che scrivono sullo store condiviso senza prova
        // attiva) non devono essere bloccati dalla cintura. I test del gate la riattivano con `enforceInTests`.
        if !enforceInTests, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        #endif
        return run(store: store, context: context) {}
    }

    #if DEBUG
    nonisolated(unsafe) static var enforceInTests = false
    #endif

    static var intentBlockedMessage: String {
        Bundle.main.localizedString(
            forKey: "store_intent_requires_full",
            value: "Per aggiungere movimenti serve Bucktrail completo.",
            table: nil
        )
    }
}

/// ViewModifier `.requiresFullAccess(reason:)` (§7): intercetta il tap in sola lettura
/// aprendo il paywall senza eseguire il contenuto interattivo sottostante.
struct RequiresFullAccessModifier: ViewModifier {
    let reason: PaywallContext
    private var store: EntitlementStore { EntitlementStore.shared }

    func body(content: Content) -> some View {
        if store.canWrite {
            content
        } else {
            content
                .allowsHitTesting(false)
                .contentShape(Rectangle())
                .onTapGesture {
                    store.presentedPaywallContext = reason
                }
        }
    }
}

extension View {
    func requiresFullAccess(reason: PaywallContext = .writeAttempt) -> some View {
        modifier(RequiresFullAccessModifier(reason: reason))
    }
}
