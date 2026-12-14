import SwiftUI
import Combine
import UIKit

// MARK: - AppLockState

/// Stato del blocco applicativo (Face ID / Touch ID / passcode). Non sostituisce il
/// login Supabase: si applica DOPO — copre subito i dati finanziari dal momento dello
/// swoosh / app switcher (`UIScene.willDeactivateNotification`), blocca al passaggio in background e
/// mantiene la copertura Bucktrail al rientro finché lo sblocco locale non riesce.
@MainActor
final class AppLockState: ObservableObject {
    @Published private(set) var isLocked: Bool
    @Published private(set) var isObscured: Bool = false
    @Published private(set) var isAuthenticating: Bool = false
    @Published private(set) var needsAutoUnlock: Bool

    var isShieldVisible: Bool { isLocked || isObscured }
    var showUnlockButton: Bool { isLocked && !isAuthenticating && !needsAutoUnlock }

    private let authenticator: BiometricAuthenticating
    private let defaults: UserDefaults
    private var lockGeneration = 0
    private var isActive = false
    static let enabledKey = "appLockEnabled"

    var isProtectionEnabled: Bool {
        defaults.bool(forKey: Self.enabledKey) && authenticator.isAvailable
    }

    init(
        authenticator: BiometricAuthenticating = LAContextAuthenticator(),
        defaults: UserDefaults = .standard
    ) {
        self.authenticator = authenticator
        self.defaults = defaults
        let locked = defaults.bool(forKey: Self.enabledKey) && authenticator.isAvailable
        self.isLocked = locked
        self.needsAutoUnlock = locked
    }

    /// Chiamato subito quando la scena perde lo stato attivo (es. gesto di uscita / app switcher):
    /// copre immediatamente lo schermo solo se il blocco app è attivo e disponibile.
    func handleWillResignActive() {
        isActive = false
        guard isProtectionEnabled else {
            isObscured = false
            return
        }
        isObscured = true
    }

    /// Richiamato quando l'app entra in background: blocca e predispone lo sblocco
    /// automatico al prossimo rientro, solo se il blocco è attivo e disponibile.
    func lock() {
        isActive = false
        lockGeneration &+= 1
        guard isProtectionEnabled else {
            isLocked = false
            isObscured = false
            needsAutoUnlock = false
            return
        }
        isObscured = true
        isLocked = true
        needsAutoUnlock = true
    }

    /// Richiamato al ritorno della scena in stato attivo.
    /// Se non è bloccato (es. solo Centro Notifiche senza background) scopre l'app;
    /// se è bloccato avvia l'autenticazione locale una sola volta per ciclo di blocco.
    func handleDidBecomeActive() async {
        isActive = true
        guard isProtectionEnabled else {
            isLocked = false
            isObscured = false
            needsAutoUnlock = false
            return
        }
        if !isLocked {
            isObscured = false
            return
        }
        guard needsAutoUnlock, !isAuthenticating else { return }
        await authenticate()
    }

    /// Richiamato dal pulsante manuale «Sblocca» (es. dopo annullamento di Face ID).
    func unlockManually() async {
        guard isLocked, !isAuthenticating else { return }
        await authenticate()
    }

    private func authenticate() async {
        guard isLocked, !isAuthenticating else { return }
        let generation = lockGeneration
        needsAutoUnlock = false
        isAuthenticating = true
        let unlocked = await authenticator.authenticate()
        isAuthenticating = false
        guard generation == lockGeneration else {
            // A previous prompt cannot unlock a later background cycle. If the
            // app has already returned, offer manual retry without a prompt loop.
            if isActive { needsAutoUnlock = false }
            return
        }
        if unlocked {
            isLocked = false
            if isActive { isObscured = false }
        }
    }
}

// MARK: - Privacy Cover Window (copre anche sheet/modali e snapshot immediati su willDeactivate)

@MainActor
final class AppLockCoverWindowController {
    private(set) var window: UIWindow?
    private var hostingController: UIHostingController<LockOverlay>?
    private weak var scene: UIWindowScene?

    func attach(to scene: UIWindowScene?) {
        guard self.scene !== scene else { return }
        tearDown()
        self.scene = scene
    }

    func handles(_ notification: Notification) -> Bool {
        guard let scene else { return false }
        return notification.object as? UIWindowScene === scene
    }

    func isAttached(to scene: UIWindowScene) -> Bool {
        self.scene === scene
    }

    func sync(visible: Bool, showUnlockButton: Bool, onUnlock: @escaping () -> Void) {
        if !visible {
            window?.isHidden = true
            return
        }

        let overlay = LockOverlay(showUnlockButton: showUnlockButton, onUnlock: onUnlock)

        if let hostingController, let window {
            hostingController.rootView = overlay
            if window.isHidden {
                window.isHidden = false
            }
            window.layoutIfNeeded()
            return
        }

        guard let scene else { return }
        let host = UIHostingController(rootView: overlay)
        host.view.backgroundColor = .clear
        host.view.accessibilityViewIsModal = true

        let coverWindow = UIWindow(windowScene: scene)
        // Sopra tutte le modali/sheet dell'app (.normal), sotto gli avvisi di sistema (Face ID / passcode).
        coverWindow.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 100)
        coverWindow.accessibilityViewIsModal = true
        coverWindow.rootViewController = host
        coverWindow.backgroundColor = .clear
        coverWindow.isHidden = false
        coverWindow.layoutIfNeeded()

        self.hostingController = host
        self.window = coverWindow
    }

    func tearDown() {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
        hostingController = nil
    }
}

// MARK: - AppLockGate (view modifier)

struct AppLockGate: ViewModifier {
    @StateObject private var lockState: AppLockState
    @State private var coverWindow = AppLockCoverWindowController()

    init(authenticator: BiometricAuthenticating = LAContextAuthenticator()) {
        _lockState = StateObject(wrappedValue: AppLockState(authenticator: authenticator))
    }

    func body(content: Content) -> some View {
        content
            .background(AppLockSceneProbe(onSceneChange: attachCoverWindow))
            .accessibilityHidden(lockState.isShieldVisible)
            .overlay {
                if lockState.isShieldVisible {
                    LockOverlay(showUnlockButton: lockState.showUnlockButton) {
                        Task { await lockState.unlockManually() }
                    }
                    .ignoresSafeArea()
                }
            }
            // Copertura istantanea senza fade-in per non esporre nemmeno un frame durante swoosh/rientro.
            .transaction { tx in
                if lockState.isShieldVisible {
                    tx.animation = nil
                }
            }
            .onAppear {
                syncCoverWindow()
            }
            .onDisappear {
                coverWindow.tearDown()
            }
            .onChange(of: lockState.isShieldVisible, initial: true) { _, visible in
                AppReveal.shared.shield(visible)
                syncCoverWindow()
            }
            .onChange(of: lockState.showUnlockButton) { _, _ in
                syncCoverWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { event in
                guard coverWindow.handles(event) else { return }
                lockState.handleWillResignActive()
                syncCoverWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didEnterBackgroundNotification)) { event in
                guard coverWindow.handles(event) else { return }
                lockState.lock()
                if lockState.isLocked { AppReveal.shared.arm() }
                syncCoverWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScene.didActivateNotification)) { event in
                guard let scene = event.object as? UIWindowScene, coverWindow.handles(event) else { return }
                unlockWhenActive(in: scene)
            }
    }

    private func attachCoverWindow(to scene: UIWindowScene?) {
        coverWindow.attach(to: scene)
        syncCoverWindow()
        if let scene, scene.activationState == .foregroundActive {
            unlockWhenActive(in: scene)
        }
    }

    private func unlockWhenActive(in scene: UIWindowScene) {
        Task {
            guard coverWindow.isAttached(to: scene), scene.activationState == .foregroundActive else { return }
            // All'avvio da app chiusa prima l'animazione di apertura, poi Face ID.
            await OpeningGate.shared.waitUntilFinished()
            guard coverWindow.isAttached(to: scene), scene.activationState == .foregroundActive else { return }
            await lockState.handleDidBecomeActive()
            syncCoverWindow()
        }
    }

    private func syncCoverWindow() {
        coverWindow.sync(
            visible: lockState.isShieldVisible,
            showUnlockButton: lockState.showUnlockButton,
            onUnlock: { Task { await lockState.unlockManually() } }
        )
    }
}

/// Reads the window hosting this view, including when several iPad scenes are onscreen.
private struct AppLockSceneProbe: UIViewRepresentable {
    var onSceneChange: (UIWindowScene?) -> Void

    func makeUIView(context: Context) -> SceneView {
        let view = SceneView()
        view.isUserInteractionEnabled = false
        view.onSceneChange = onSceneChange
        return view
    }

    func updateUIView(_ view: SceneView, context: Context) {
        view.onSceneChange = onSceneChange
    }

    final class SceneView: UIView {
        var onSceneChange: ((UIWindowScene?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onSceneChange?(window?.windowScene)
        }
    }
}

struct LockOverlay: View {
    let showUnlockButton: Bool
    let onUnlock: () -> Void
    @ObservedObject private var openingGate = OpeningGate.shared

    var body: some View {
        ZStack {
            DS.paper.ignoresSafeArea()
            VStack(spacing: DS.Space.m) {
                BucktrailBrandMark()
                if showUnlockButton {
                    Button(action: onUnlock) {
                        Text("Sblocca")
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundStyle(DS.paper)
                            .frame(minWidth: 160, minHeight: DS.Layout.buttonHeight)
                            .padding(.horizontal, DS.Space.l)
                            .background(DS.ink, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, DS.Space.m)
                    .accessibilityIdentifier("btn_unlock")
                }
            }
            if !openingGate.isFinished {
                BucktrailOpeningView().ignoresSafeArea()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("app_lock_cover")
    }
}

extension View {
    /// Applica il gate di blocco biometrico. Va applicato solo al contenuto autenticato
    /// (dopo il login), non alla schermata di login stessa.
    func appLockGate() -> some View {
        modifier(AppLockGate())
    }
}
