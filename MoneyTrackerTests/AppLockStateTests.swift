import Foundation
import Testing
@testable import MoneyTracker

@MainActor
@Suite("AppLockState: copertura immediata su swoosh e blocco background")
struct AppLockStateTests {
    private final class StubAuthenticator: BiometricAuthenticating {
        var isAvailable: Bool
        var nextResult: Bool
        private(set) var callCount = 0

        init(isAvailable: Bool, nextResult: Bool = true) {
            self.isAvailable = isAvailable
            self.nextResult = nextResult
        }

        func authenticate() async -> Bool {
            callCount += 1
            return nextResult
        }
    }

    private func makeDefaults(enabled: Bool) -> UserDefaults {
        let suite = "AppLockStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.set(enabled, forKey: AppLockState.enabledKey)
        return defaults
    }

    @Test("Con blocco disattivo non copre mai né richiede Face ID")
    func disabledNeverObscuresOrLocks() async {
        let auth = StubAuthenticator(isAvailable: true)
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: false))

        #expect(!state.isShieldVisible)
        state.handleWillResignActive()
        #expect(!state.isShieldVisible)
        state.lock()
        #expect(!state.isLocked)
        #expect(!state.isShieldVisible)
        await state.handleDidBecomeActive()
        #expect(auth.callCount == 0)
    }

    @Test("Con blocco attivo ma biometria/codice assenti sul dispositivo non copre né blocca")
    func unavailableDeviceLockNeverObscures() async {
        let auth = StubAuthenticator(isAvailable: false)
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: true))

        #expect(!state.isShieldVisible)
        state.handleWillResignActive()
        #expect(!state.isShieldVisible)
        state.lock()
        #expect(!state.isLocked)
        await state.handleDidBecomeActive()
        #expect(auth.callCount == 0)
    }

    @Test("Swoosh (willResignActive) copre subito; background blocca; al rientro resta coperto finché Face ID riesce")
    func swooshCoversImmediatelyAndRemainsCoveredUntilUnlocked() async {
        let auth = StubAuthenticator(isAvailable: true, nextResult: true)
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: true))

        // Cold start bloccato e coperto
        #expect(state.isLocked)
        #expect(state.isShieldVisible)
        await state.handleDidBecomeActive()
        #expect(!state.isLocked)
        #expect(!state.isShieldVisible)
        #expect(auth.callCount == 1)

        // Swoosh / app switcher: copre subito prima ancora del background
        state.handleWillResignActive()
        #expect(state.isShieldVisible)
        #expect(!state.isLocked)

        // Ingresso in background: blocca
        state.lock()
        #expect(state.isLocked)
        #expect(state.isShieldVisible)

        // Rientro: resta coperto finché authenticate() riesce
        auth.nextResult = false
        await state.handleDidBecomeActive()
        #expect(state.isLocked)
        #expect(state.isShieldVisible)
        #expect(state.showUnlockButton)
        #expect(auth.callCount == 2)

        // Rientro successivo senza nuovo background non entra in loop automatico
        await state.handleDidBecomeActive()
        #expect(auth.callCount == 2)

        // Tocco manuale «Sblocca» con successo scopre l'app
        auth.nextResult = true
        await state.unlockManually()
        #expect(!state.isLocked)
        #expect(!state.isShieldVisible)
        #expect(auth.callCount == 3)
    }

    @Test("Ritorno da inactive senza background (es. Centro Notifiche) scopre senza richiedere Face ID")
    func inactiveWithoutBackgroundClearsCoverOnReturn() async {
        let auth = StubAuthenticator(isAvailable: true, nextResult: true)
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: true))
        await state.handleDidBecomeActive()
        #expect(auth.callCount == 1)

        state.handleWillResignActive()
        #expect(state.isShieldVisible)
        await state.handleDidBecomeActive()
        #expect(!state.isShieldVisible)
        #expect(auth.callCount == 1)
    }
}
