import Foundation
import Testing
import UIKit
@testable import MoneyTracker

@MainActor
@Suite("AppLockState: copertura immediata su swoosh e blocco background", .serialized)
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

    private final class DeferredAuthenticator: BiometricAuthenticating {
        let isAvailable = true
        private(set) var result: CheckedContinuation<Bool, Never>?

        func authenticate() async -> Bool {
            await withCheckedContinuation { result = $0 }
        }

        func complete(_ unlocked: Bool) {
            let continuation = result
            result = nil
            continuation?.resume(returning: unlocked)
        }
    }

    @Test("Un esito del prompt precedente non scopre un nuovo ciclo di blocco")
    func staleAuthenticationNeverUnlocksNewBackgroundCycle() async {
        let auth = DeferredAuthenticator()
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: true))
        let pending = Task { await state.handleDidBecomeActive() }
        while auth.result == nil { await Task.yield() }
        state.handleWillResignActive()
        state.lock()
        await state.handleDidBecomeActive()
        auth.complete(true)
        await pending.value
        #expect(state.isLocked)
        #expect(state.isShieldVisible)
        #expect(state.showUnlockButton)
    }

    @Test("Face ID completato durante il gesto di uscita lascia lo schermo coperto")
    func resultDuringInactiveKeepsCoverUntilActive() async {
        let auth = DeferredAuthenticator()
        let state = AppLockState(authenticator: auth, defaults: makeDefaults(enabled: true))
        let pending = Task { await state.handleDidBecomeActive() }
        while auth.result == nil { await Task.yield() }
        state.handleWillResignActive()
        auth.complete(true)
        await pending.value
        #expect(state.isShieldVisible)
        await state.handleDidBecomeActive()
        #expect(!state.isShieldVisible)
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

    @Test("Swoosh (willDeactivate) copre subito; background blocca; al rientro resta coperto finché Face ID riesce")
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

    @Test("Cambio toggle Impostazioni OFF→ON→OFF agisce subito senza riavviare l'app")
    func settingsToggleLiveChangesProtectionImmediately() async {
        let auth = StubAuthenticator(isAvailable: true, nextResult: true)
        let defaults = makeDefaults(enabled: false)
        let state = AppLockState(authenticator: auth, defaults: defaults)

        // OFF: swoosh e background non coprono
        state.handleWillResignActive()
        state.lock()
        #expect(!state.isShieldVisible)

        // Utente attiva in Impostazioni
        defaults.set(true, forKey: AppLockState.enabledKey)
        state.handleWillResignActive()
        #expect(state.isShieldVisible)
        state.lock()
        #expect(state.isLocked)
        await state.handleDidBecomeActive()
        #expect(!state.isLocked)
        #expect(!state.isShieldVisible)
        #expect(auth.callCount == 1)

        // Utente disattiva in Impostazioni
        defaults.set(false, forKey: AppLockState.enabledKey)
        state.handleWillResignActive()
        #expect(!state.isShieldVisible)
        state.lock()
        #expect(!state.isLocked)
    }

    @Test("Il velo resta nella scena del contenuto e ignora eventi estranei")
    func coverRequiresItsOwnScene() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let controller = AppLockCoverWindowController()
        defer { controller.tearDown() }
        let ownEvent = Notification(name: UIScene.willDeactivateNotification, object: scene)

        controller.sync(visible: true, showUnlockButton: false, onUnlock: {})
        #expect(controller.window == nil)
        #expect(!controller.handles(ownEvent))

        controller.attach(to: scene)
        controller.sync(visible: true, showUnlockButton: false, onUnlock: {})
        let cover = try #require(controller.window)
        #expect(cover.windowScene === scene)
        #expect(controller.handles(ownEvent))
        #expect(!controller.handles(Notification(name: UIScene.willDeactivateNotification, object: UIApplication.shared)))

        controller.attach(to: nil)
        #expect(controller.window == nil)
        #expect(cover.isHidden)
        #expect(!controller.handles(ownEvent))
    }

    @Test("Due scene su iPad mantengono finestre di copertura indipendenti")
    func twoIPadScenesKeepIndependentCovers() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let app = UIApplication.shared
        let original = try #require(app.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let sessions = Set(app.openSessions.map(\.persistentIdentifier))
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(8)
        var additional: UIWindowScene?
        var activationError: Error?
        app.requestSceneSessionActivation(nil, userActivity: nil, options: nil) { activationError = $0 }
        while clock.now < deadline, additional == nil, activationError == nil {
            additional = app.connectedScenes.compactMap { $0 as? UIWindowScene }.first {
                !sessions.contains($0.session.persistentIdentifier)
            }
            if additional == nil { try await Task.sleep(for: .milliseconds(50)) }
        }
        if let activationError { throw activationError }
        let second = try #require(additional, "UIKit non ha connesso una seconda scena iPad")
        defer { app.requestSceneSessionDestruction(second.session, options: nil, errorHandler: nil) }

        let firstCover = AppLockCoverWindowController()
        let secondCover = AppLockCoverWindowController()
        defer {
            firstCover.tearDown()
            secondCover.tearDown()
        }
        firstCover.attach(to: original)
        secondCover.attach(to: second)
        firstCover.sync(visible: true, showUnlockButton: false, onUnlock: {})
        secondCover.sync(visible: true, showUnlockButton: false, onUnlock: {})

        let firstWindow = try #require(firstCover.window)
        let secondWindow = try #require(secondCover.window)
        #expect(firstWindow.windowScene === original)
        #expect(secondWindow.windowScene === second)
        let event = Notification(name: UIScene.willDeactivateNotification, object: second)
        #expect(!firstCover.handles(event))
        #expect(secondCover.handles(event))
        secondCover.sync(visible: false, showUnlockButton: false, onUnlock: {})
        #expect(secondWindow.isHidden)
        #expect(!firstWindow.isHidden)
    }

    @Test("AppLockCoverWindowController copre una modale/sheet nella propria scena con VoiceOver isolato")
    func coverWindowSitsAbovePresentedSheetAndHidesCleanly() async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first)
        let baseWindow = try #require(scene.windows.first(where: { $0.windowLevel == .normal }))
        let rootVC = try #require(baseWindow.rootViewController)

        // Simula uno .sheet aperto (modale sopra l'app principale)
        let sheetVC = UIViewController()
        sheetVC.view.backgroundColor = .systemRed
        sheetVC.modalPresentationStyle = .pageSheet
        rootVC.present(sheetVC, animated: false)
        defer {
            if sheetVC.presentingViewController != nil {
                sheetVC.dismiss(animated: false)
            }
        }

        let controller = AppLockCoverWindowController()
        defer { controller.tearDown() }
        controller.attach(to: scene)

        controller.sync(visible: true, showUnlockButton: false, onUnlock: {})
        let coverWindow = try #require(controller.window)
        #expect(!coverWindow.isHidden)
        #expect(coverWindow.windowLevel > baseWindow.windowLevel)
        #expect(coverWindow.accessibilityViewIsModal)
        #expect(coverWindow.bounds.width > 0 && coverWindow.bounds.height > 0)

        // Aggiorna con pulsante «Sblocca» visibile (caso Face ID annullato)
        controller.sync(visible: true, showUnlockButton: true, onUnlock: {})
        #expect(!coverWindow.isHidden)

        // Verifica render in tema chiaro e scuro (con e senza pulsante «Sblocca») senza crash
        for style in [UIUserInterfaceStyle.light, .dark] {
            for btn in [false, true] {
                coverWindow.overrideUserInterfaceStyle = style
                controller.sync(visible: true, showUnlockButton: btn, onUnlock: {})
                coverWindow.layoutIfNeeded()
                let renderer = UIGraphicsImageRenderer(bounds: coverWindow.bounds)
                let image = renderer.image { _ in
                    coverWindow.drawHierarchy(in: coverWindow.bounds, afterScreenUpdates: true)
                }
                #expect(image.size.width > 0 && image.size.height > 0)
            }
        }
        coverWindow.overrideUserInterfaceStyle = .unspecified

        // Nasconde allo sblocco
        controller.sync(visible: false, showUnlockButton: false, onUnlock: {})
        #expect(coverWindow.isHidden)
    }
}
