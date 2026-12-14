import SwiftUI
import SwiftData
import AppIntents
import Combine
import OSLog
import Auth
import AuthenticationServices

@main
struct MoneyTrackerApp: App {

    // A fallback store must never become the source of cloud writes or deletions.
    static private(set) var usingVolatileStore = false

    let realContainer: ModelContainer
    let demoContainer: ModelContainer

    // Keep lifecycle and recurrence state shared across all windows.
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @State private var recurrenceStatus = RecurrenceOperationStatus()
    @State private var recurrenceRefreshTask: Task<Void, Never>?
    @State private var recurrenceSyncedUserID: UUID?

    // MARK: - UI testing hook
    //
    // XCUITest lancia l'app con l'argomento "--uitesting" (vedi MoneyTrackerUITests/UITestLaunchHelper.swift).
    // In questo modo bypassiamo login Supabase/Face ID e forziamo la modalità demo,
    // ottenendo dati deterministici senza chiamate di rete durante i test.
    static var isUITesting: Bool {
        #if DEBUG
        if E2EUITestHarness.isRequested { return true }
        #endif
        return ProcessInfo.processInfo.arguments.contains("--uitesting")
    }

    /// True only when Xcode launches the app as the silent host for unit tests (`MoneyTrackerTests`).
    /// Prevents background StoreKit 2 queries from hitting `storekitd` before `SKTestSession` attaches.
    static var isRunningUnitTests: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil && !isUITesting
        #else
        return false
        #endif
    }

    // MARK: - Init

    init() {
        if Self.isUITesting {
            // Persisted advanced filters and «nascondi importi» (toggled by the monkey test) must not leak between UI test launches.
            for key in ["hideBalance", "txFilterMin", "txFilterMax", "txFilterUseDates", AccountsTabOrderState.storageKey, HomeAccountSortMode.appStorageKey] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            UserDefaults.standard.set(true, forKey: "demoModeEnabled")
            UserDefaults.standard.set(false, forKey: "appLockEnabled")
            UserDefaults.standard.set(true, forKey: "notificationsEnabled")
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--uitesting-seed-cache") {
                let seedURL = FileManager.default.temporaryDirectory.appendingPathComponent("report_seed_cache.pdf")
                try? Data(repeating: 0x25, count: 3_200_000).write(to: seedURL, options: .atomic)
            }
            if ProcessInfo.processInfo.arguments.contains("-S91ResetWelcome") {
                UserDefaults.standard.removeObject(forKey: "guide_welcome_seen")
            }
            if ProcessInfo.processInfo.arguments.contains("-S91ResetTips") {
                GuideStore.shared.tips.resetAllTips()
            }
            if ProcessInfo.processInfo.arguments.contains("-S91ResetTour") {
                UserDefaults.standard.removeObject(forKey: "guide_completed_chapters")
            }
            #endif
        } else if !Self.isRunningUnitTests {
            // R-13: registra subito le App Shortcuts pronte per Siri e Comandi rapidi.
            MoneyTrackerShortcuts.updateAppShortcutParameters()
        }

        // Schema(versionedSchema:) invece di Schema([...]): necessario perché
        // MoneyTrackerMigrationPlan sappia riconoscere/convertire uno store SchemaV1
        // (importi Double) verso V2 (Decimal), V3 (RecurringRule), V4 (Split/SplitPayment) e V5 (AccountOrderConfig, R-14).
        // Vedi Persistence/SchemaMigration.swift.
        let schema = Schema(versionedSchema: SchemaV5.self)

        // Store reale nel container App Group condiviso con l'estensione Intents
        // (Tocco posteriore/Siri/Shortcuts, vedi Persistence/SharedStore.swift) — senza
        // questo, quel processo separato salva in un file che l'app non legge mai.
        SharedStore.migrateLegacyStoreIfNeeded(schema: schema)
        let realConfig: ModelConfiguration
        if let sharedURL = SharedStore.mainStoreURL {
            realConfig = ModelConfiguration(
                schema: schema,
                url: sharedURL
                // cloudKitDatabase: .automatic   ← decommentare dopo aver abilitato iCloud
            )
        } else {
            // Capability "App Groups" non ancora attivata in Xcode per questo target:
            // ripiega sulla posizione precedente, non condivisa (vedi SharedStore.swift).
            realConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false
            )
        }

        FormatterCache.registerLocaleObserver()
        // S-92b: avvia subito il listener permanente di Transaction.updates (§8.1.1).
        // Saltato quando l'app fa solo da host per gli unit test, per non interferire con SKTestSession.
        if !Self.isRunningUnitTests {
            EntitlementStore.shared.startIfNeeded(
                isDemo: UserDefaults.standard.bool(forKey: "demoModeEnabled") || Self.isUITesting
            )
        }

        do {
            realContainer = try ModelContainer(
                for: schema,
                migrationPlan: MoneyTrackerMigrationPlan.self,
                configurations: realConfig
            )

            // SEC-02: protezione crittografica del db reale
            applyFileProtection(to: realConfig.url, level: .completeUntilFirstUserAuthentication)

            let ctx = realContainer.mainContext
            Category.seedIfNeeded(context: ctx)
            MoneyTrackerMigrationPlan.normalizeLegacyAccountTypes(in: ctx)

            let notifEnabled = UserDefaults.standard.object(forKey: "notificationsEnabled") == nil
            if !Self.isRunningUnitTests {
                AuditLogger.shared.seed(context: ctx)
                SystemNotificationManager.cleanupLegacyMonthlyReportIfNeeded()
                if notifEnabled { SystemNotificationManager.shared.requestPermission() }
            }

        } catch {
            Self.usingVolatileStore = true
            // Logga prima di ripiegare in-memory: senza questa riga un container reale
            // corrotto/non migrabile fallisce in silenzio ad ogni lancio — l'utente vede
            // un'app "vuota" (store effimero) senza nessuna traccia in Console.app/crash
            // report che spieghi perché i suoi dati non sono più lì.
            Logger.persistence.error("ModelContainer reale non creabile, fallback in-memory: \(error.localizedDescription, privacy: .public)")
            let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            realContainer = (try? ModelContainer(for: schema, configurations: fallback))
                ?? { fatalError("Impossibile creare ModelContainer: \(error)") }()
        }

        #if DEBUG
        let emptyDemoForUITests = Self.isUITesting && ProcessInfo.processInfo.arguments.contains("-S91EmptyDemo")
        #else
        let emptyDemoForUITests = false
        #endif

        // "demo" come nome → SwiftData crea demo.store nella sua cartella standard.
        // url è una proprietà read-only calcolata da ModelConfiguration, non un parametro init.
        #if DEBUG
        let demoConfig = emptyDemoForUITests
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            : ModelConfiguration("demo", schema: schema, isStoredInMemoryOnly: false)
        #else
        let demoConfig = ModelConfiguration("demo", schema: schema, isStoredInMemoryOnly: false)
        #endif

        do {
            demoContainer = try ModelContainer(
                for: schema,
                migrationPlan: MoneyTrackerMigrationPlan.self,
                configurations: demoConfig
            )
            // Proteggi il file demo (accessibile dopo il primo sblocco post-riavvio)
            if !emptyDemoForUITests {
                applyFileProtection(to: demoConfig.url, level: .completeUntilFirstUserAuthentication)
            }
            let demoCtx = demoContainer.mainContext
            Category.seedIfNeeded(context: demoCtx)
            if !emptyDemoForUITests {
                // Semina tutti i dati demo subito in init() — in modo sincrono, prima che
                // qualsiasi @Query si abboni al container. Così quando l'utente attiva la
                // modalità demo i dati sono già presenti e non serve nessun .task asincrono.
                DemoDataSeeder.seedIfNeeded(context: demoCtx, includeSplits: true)
                // Stato demo sempre pulito e deterministico a ogni lancio dei test UI —
                // altrimenti transazioni/conti aggiunti dal test precedente si accumulerebbero.
                if Self.isUITesting {
                    DemoDataSeeder.forceReset(context: demoCtx, includeSplits: true)
                    #if DEBUG
                    if let years = QABulkSeeder.requestedYears { QABulkSeeder.seed(context: demoCtx, years: years) }
                    #endif
                }
            }
            // Solo il contenitore demo vero (mai il fallback sul reale): il giro «Spese divise» può rigenerare la demo.
            GuideStore.shared.demoResetHandler = {
                DemoDataSeeder.forceReset(context: demoCtx, includeSplits: true)
            }
        } catch {
            // Fallback sicuro: in-memory (la demo funziona ma non persiste tra i lanci)
            Logger.persistence.error("ModelContainer demo non creabile, fallback in-memory: \(error.localizedDescription, privacy: .public)")
            let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            demoContainer = (try? ModelContainer(for: schema, configurations: fallback))
                ?? realContainer
        }
    }

    var body: some Scene {
        let rootView = RootView(
            realContainer: realContainer,
            demoContainer: demoContainer,
            demoModeEnabled: demoModeEnabled,
            scenePhase: scenePhase,
            recurrenceStatus: recurrenceStatus,
            scheduleRecurrenceRefresh: scheduleRecurrenceRefresh(afterLogin:)
        )
        // SwiftUI may ask for the already constructed view on its renderer queue.
        return WindowGroup { @Sendable in rootView }
    }

    // All lifecycle entry points share one queue: initial login sync, foreground
    // sync and clock/month changes must finish their pull before materialization.
    private func scheduleRecurrenceRefresh(afterLogin: Bool) {
        let auth = SupabaseManager.shared
        let previous = recurrenceRefreshTask
        recurrenceRefreshTask = Task { @MainActor in
            await previous?.value
            let isDemo = demoModeEnabled || Self.isUITesting
            let container = isDemo ? demoContainer : realContainer
            if !isDemo {
                guard auth.isLoggedIn else { return }
                guard let userID = auth.session?.user.id else { return }
                let needsLoginSync = afterLogin || recurrenceSyncedUserID != userID
                _ = await AppSyncLifecycleCoordinator.shared.runForegroundSyncAndRecurrenceIfAllowed(
                    syncService: SyncService.shared,
                    afterLogin: needsLoginSync,
                    performSync: {
                        if needsLoginSync {
                            await SyncService.shared.syncOnLogin(context: container.mainContext)
                        } else {
                            await SyncService.shared.syncOnForeground(context: container.mainContext)
                        }
                    },
                    shouldMaterializeAfterSync: {
                        guard auth.isLoggedIn, auth.session?.user.id == userID, !demoModeEnabled else {
                            return false
                        }
                        recurrenceSyncedUserID = userID
                        return true
                    },
                    performMaterialization: {
                        recurrenceStatus.perform {
                            try RecurringMaterializer().materializeDue(context: container.mainContext)
                        }
                    }
                )
                return
            }
            recurrenceStatus.perform {
                try RecurringMaterializer().materializeDue(context: container.mainContext)
            }
        }
    }
}

/// Coordina gli ingressi di lifecycle (foreground, background, ritorno rete, didSave e
/// materializzazione ricorrenze) quando `SyncService.isMigrating` è attivo (es. durante
/// un import atomico o una migrazione E2E), senza modificare `Sync/`.
@MainActor
final class AppSyncLifecycleCoordinator {
    static let shared = AppSyncLifecycleCoordinator()

    private(set) var activeLifecycleSyncCount = 0
    private(set) var hasDeferredForegroundRefresh = false
    private(set) var deferredForegroundAfterLogin = false
    private(set) var hasDeferredBackgroundPush = false
    private(set) var hasDeferredScheduledPush = false
    private(set) var hasDeferredNetworkReturnPush = false

    var onReplayForegroundRefresh: (@MainActor (_ afterLogin: Bool) -> Void)?
    var onReplayBackgroundPush: (@MainActor () -> Void)?
    var onReplayNetworkReturnPush: (@MainActor () -> Void)?
    var onReplayScheduledPush: (@MainActor () -> Void)?

    var isLifecycleSyncInProgress: Bool {
        activeLifecycleSyncCount > 0
    }

    init() {}

    @discardableResult
    func runForegroundSyncAndRecurrenceIfAllowed(
        syncService: SyncService,
        afterLogin: Bool,
        performSync: () async -> Void,
        shouldMaterializeAfterSync: () -> Bool = { true },
        performMaterialization: () -> Void
    ) async -> Bool {
        if syncService.isMigrating {
            hasDeferredForegroundRefresh = true
            deferredForegroundAfterLogin = deferredForegroundAfterLogin || afterLogin
            return false
        }

        activeLifecycleSyncCount += 1
        do {
            defer { activeLifecycleSyncCount = max(0, activeLifecycleSyncCount - 1) }
            await performSync()
        }

        guard shouldMaterializeAfterSync() else { return false }

        if syncService.isMigrating {
            hasDeferredForegroundRefresh = true
            return false
        }

        performMaterialization()
        return true
    }

    @discardableResult
    func runBackgroundPushIfAllowed(
        syncService: SyncService,
        performPush: () async -> Void
    ) async -> Bool {
        if syncService.isMigrating {
            hasDeferredBackgroundPush = true
            return false
        }

        activeLifecycleSyncCount += 1
        defer { activeLifecycleSyncCount = max(0, activeLifecycleSyncCount - 1) }
        await performPush()
        return true
    }

    func schedulePushIfAllowed(syncService: SyncService, context: ModelContext) {
        if syncService.isMigrating {
            hasDeferredScheduledPush = true
            return
        }
        syncService.schedulePush(context: context)
    }

    func markNetworkReturnDeferred() {
        hasDeferredNetworkReturnPush = true
    }

    /// Rilancia eventuali sync o ricalcoli ricorrenze saltati mentre `isMigrating` era attivo.
    /// Ritorna `true` se ha avviato un replay di sincronizzazione.
    @discardableResult
    func replayDeferredIfNeeded(
        syncService: SyncService,
        fallbackContext: ModelContext?
    ) -> Bool {
        guard !syncService.isMigrating else { return false }

        let needsForeground = hasDeferredForegroundRefresh
        let afterLogin = deferredForegroundAfterLogin
        let needsBackground = hasDeferredBackgroundPush
        let needsNetworkReturn = hasDeferredNetworkReturnPush
        let needsScheduled = hasDeferredScheduledPush

        hasDeferredForegroundRefresh = false
        deferredForegroundAfterLogin = false
        hasDeferredBackgroundPush = false
        hasDeferredNetworkReturnPush = false
        hasDeferredScheduledPush = false

        if needsForeground {
            if let handler = onReplayForegroundRefresh {
                handler(afterLogin)
                return true
            }
            if let context = fallbackContext ?? syncService.lastContext {
                Task { @MainActor in
                    _ = await self.runForegroundSyncAndRecurrenceIfAllowed(
                        syncService: syncService,
                        afterLogin: afterLogin,
                        performSync: {
                            if afterLogin {
                                await syncService.syncOnLogin(context: context)
                            } else {
                                await syncService.syncOnForeground(context: context)
                            }
                        },
                        performMaterialization: {}
                    )
                }
                return true
            }
            return false
        }

        if needsBackground {
            if let handler = onReplayBackgroundPush {
                handler()
                return true
            }
            if let context = fallbackContext ?? syncService.lastContext {
                Task { @MainActor in
                    _ = await self.runBackgroundPushIfAllowed(syncService: syncService) {
                        _ = await syncService.pushResilient(context: context)
                    }
                }
                return true
            }
            return false
        }

        if needsNetworkReturn {
            if let handler = onReplayNetworkReturnPush {
                handler()
                return true
            }
            if syncService.hasPendingChanges,
               syncService.status != .offline,
               let context = fallbackContext ?? syncService.lastContext {
                Task { @MainActor in
                    _ = await self.runBackgroundPushIfAllowed(syncService: syncService) {
                        _ = await syncService.pushResilient(context: context)
                    }
                }
                return true
            }
            return false
        }

        if needsScheduled {
            if let handler = onReplayScheduledPush {
                handler()
                return true
            }
            if let context = fallbackContext ?? syncService.lastContext {
                syncService.schedulePush(context: context)
                return true
            }
            return false
        }

        return false
    }
}

private struct RootView: View {
    let realContainer: ModelContainer
    let demoContainer: ModelContainer
    let demoModeEnabled: Bool
    let scenePhase: ScenePhase
    let recurrenceStatus: RecurrenceOperationStatus
    let scheduleRecurrenceRefresh: @MainActor (Bool) -> Void

    // Osserva lo stato di autenticazione per mostrare login / app.
    @ObservedObject private var auth = SupabaseManager.shared
    @ObservedObject private var syncService = SyncService.shared
    @ObservedObject private var openingGate = OpeningGate.shared
    @State private var showAppleRelayHintAlert = false
    @AppStorage("notificationsEnabled") private var notificationsEnabled = false

    private func refreshMonthlyStartNotification() {
        guard !MoneyTrackerApp.isUITesting, !MoneyTrackerApp.isRunningUnitTests else { return }
        if demoModeEnabled {
            SystemNotificationManager.shared.cancelMonthlyStart()
        } else {
            SystemNotificationManager.shared.scheduleFixedReminderIfNeeded(context: realContainer.mainContext)
        }
    }

    private func affectsMonthlyStartNotification(_ save: Notification) -> Bool {
        let keys: [ModelContext.NotificationKey] = [.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers]
        return keys.contains { key in
            let identifiers = save.userInfo?[key.rawValue] as? [PersistentIdentifier] ?? []
            return identifiers.contains { $0.entityName == "Transaction" || $0.entityName == "RecurringRule" }
        }
    }

    var body: some View {
        Group {
            if MoneyTrackerApp.isUITesting {
                uiTestView
            } else if GuideStore.shared.shouldShowInitialWelcome {
                WelcomeView {
                    GuideStore.shared.markWelcomeSeen()
                }
            } else if auth.isLoading {
                // Splash — visibile solo per il tempo necessario a controllare
                // la sessione salvata nel Keychain (di solito < 0.5 s).
                splashView
            } else if !auth.isLoggedIn {
                if SocialLogin.isEnabledOnIOS {
                    AuthWelcomeView()
                } else {
                    LoginView()
                }
            } else {
                // Face ID/Touch ID/passcode gate — applicato solo al contenuto
                // autenticato: protegge i dati finanziari già caricati quando
                // l'app torna in foreground, non la sola sessione Supabase.
                mainAppView
                    .asksForHaptics()
                    .appLockGate()
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { GuideStore.shared.isPresentingWelcome },
            set: { GuideStore.shared.isPresentingWelcome = $0 }
        )) {
            WelcomeView {
                GuideStore.shared.markWelcomeSeen()
            }
        }
        .overlay {
            // Apertura: sopra a tutto, anche prima di Face ID e login; solo all'avvio da app chiusa.
            if !openingGate.isFinished {
                BucktrailOpeningView()
                    .ignoresSafeArea()
                    .zIndex(1)
            }
        }
        .recurrenceErrorAlert(recurrenceStatus)
        .onOpenURL { url in
            _ = GoogleSignInCoordinator.handleOpenURL(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)) { _ in
            Task { await checkAppleCredentialStateIfNeeded() }
        }
        .alert(
            Bundle.main.localizedString(
                forKey: "auth_relay_hint_title",
                value: "Hai già un account Bucktrail?",
                table: nil
            ),
            isPresented: $showAppleRelayHintAlert
        ) {
            Button(NSLocalizedString("Esci", comment: ""), role: .destructive) {
                Task {
                    await SyncService.shared.signOutAndClear(
                        context: realContainer.mainContext,
                        pushPending: false
                    )
                }
            }
            Button(NSLocalizedString("OK", comment: ""), role: .cancel) { }
        } message: {
            Text(Bundle.main.localizedString(
                forKey: "auth_relay_hint_message",
                value: "Hai già un account Bucktrail con la tua email? Esci e usa «Continua con email».",
                table: nil
            ))
        }
        .animation(.easeInOut(duration: 0.25), value: auth.isLoggedIn)
        // Login/restored session sync starts in mainAppView.task, after mounting
        // the active container. Logout never clears local data here.
        // Sync su lifecycle app (solo se loggato e non in demo).
        .onAppear {
            registerLifecycleReplayHandlers()
            Task { await checkAppleCredentialStateIfNeeded() }
            evaluateRelayHintIfNeeded()
        }
        .onChange(of: auth.isLoggedIn) { _, loggedIn in
            if loggedIn {
                evaluateRelayHintIfNeeded()
                Task {
                    await MemoryService.shared.configure(
                        userId: auth.userID?.uuidString,
                        demoMode: demoModeEnabled || MoneyTrackerApp.isUITesting
                    )
                    await BankInboxViewModel.shared.reload()
                    guard !MoneyTrackerApp.isRunningUnitTests else { return }
                    if !demoModeEnabled && !MoneyTrackerApp.isUITesting {
                        await BankInboxViewModel.shared.migrateWalletAssociationsIfNeeded()
                    }
                    await refreshMemoryHistoryIndexIfNeeded()
                    await EntitlementStore.shared.refresh(
                        isDemo: demoModeEnabled || MoneyTrackerApp.isUITesting,
                        userID: auth.userID?.uuidString
                    )
                    if let uid = auth.userID?.uuidString, let jwt = auth.currentAccessToken {
                        await EntitlementStore.shared.syncWithServer(userID: uid, jwt: jwt)
                    }
                }
            } else {
                EntitlementStore.shared.clearServerEntitlementCache()
                Task {
                    // Logout: la memoria resta nel file dell'account; la cancellano solo elimina account e «Cancella tutto» (§29.6).
                    await BankInboxViewModel.shared.clearAll(deleteMemory: false)
                    await MemoryService.shared.configure(
                        userId: nil,
                        demoMode: demoModeEnabled || MoneyTrackerApp.isUITesting
                    )
                }
            }
        }
        .onChange(of: syncService.isMigrating) { wasMigrating, isMigrating in
            guard wasMigrating, !isMigrating else { return }
            registerLifecycleReplayHandlers()
            AppSyncLifecycleCoordinator.shared.replayDeferredIfNeeded(
                syncService: SyncService.shared,
                fallbackContext: realContainer.mainContext
            )
        }
        .onChange(of: notificationsEnabled) { _, _ in
            refreshMonthlyStartNotification()
        }
        .animation(.easeInOut(duration: 0.35), value: demoModeEnabled)
        .onChange(of: demoModeEnabled) { _, isOn in
            // S-91r: spenta la demo, i dati di prova tornano allo stato iniziale.
            if !isOn { GuideStore.shared.demoResetHandler?() }
            refreshMonthlyStartNotification()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                refreshMonthlyStartNotification()
                AppOpenLog.record()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                EntitlementStore.shared.persistClockOnBackground()
                guard auth.isLoggedIn, !demoModeEnabled, !MoneyTrackerApp.isUITesting else { return }
                // Push quando l'app va in background — garantisce che i dati
                // siano su Supabase prima che l'utente chiuda l'app. Resiliente:
                // se fallisce (rete assente proprio ora), resta in coda e riparte
                // da solo al prossimo ritorno in foreground o al rientro della rete.
                Task {
                    _ = await AppSyncLifecycleCoordinator.shared.runBackgroundPushIfAllowed(
                        syncService: SyncService.shared
                    ) {
                        await SyncService.shared.pushResilient(context: realContainer.mainContext)
                    }
                }
            case .active:
                // Push resiliente (retry automatico con backoff se fallisce) e poi
                // pull solo se il push è andato a buon fine — vedi SyncService.syncOnForeground.
                scheduleRecurrenceRefresh(false)
                Task { await checkAppleCredentialStateIfNeeded() }
                Task {
                    await MemoryService.shared.configure(
                        userId: auth.userID?.uuidString,
                        demoMode: demoModeEnabled || MoneyTrackerApp.isUITesting
                    )
                    await BankInboxViewModel.shared.reload()
                    guard !MoneyTrackerApp.isRunningUnitTests else { return }
                    if !demoModeEnabled && !MoneyTrackerApp.isUITesting {
                        await BankInboxViewModel.shared.migrateWalletAssociationsIfNeeded()
                    }
                    await refreshMemoryHistoryIndexIfNeeded()
                    await EntitlementStore.shared.refresh(
                        isDemo: demoModeEnabled || MoneyTrackerApp.isUITesting,
                        userID: auth.userID?.uuidString
                    )
                    if let uid = auth.userID?.uuidString, let jwt = auth.currentAccessToken {
                        await EntitlementStore.shared.syncWithServer(userID: uid, jwt: jwt)
                    }
                }
            default:
                break
            }
        }
    }

    private func refreshMemoryHistoryIndexIfNeeded() async {
        guard !demoModeEnabled, !MoneyTrackerApp.isUITesting, !MoneyTrackerApp.isRunningUnitTests else { return }
        guard let snapshot = await MemoryHistoryReader(modelContainer: realContainer).makeEntries() else { return }
        _ = await MemoryService.shared.rebuildHistoryIndex(entries: snapshot.entries, fingerprint: snapshot.fingerprint)
    }

    private func checkAppleCredentialStateIfNeeded() async {
        guard auth.isLoggedIn, !demoModeEnabled, !MoneyTrackerApp.isUITesting else { return }
        let storedID = AppleNativeUserStore().get()
        let hasApple = auth.hasAppleIdentity
        guard AppleCredentialStatePolicy.shouldCheck(storedAppleUserID: storedID, currentUserHasAppleIdentity: hasApple),
              let storedID else { return }
        let state = await AppleSignInCoordinator.shared.checkCredentialState(userID: storedID)
        if AppleCredentialStatePolicy.decide(storedAppleUserID: storedID, state: state, currentUserHasAppleIdentity: hasApple) == .signOut {
            await SyncService.shared.signOutAndClear(context: realContainer.mainContext, pushPending: true)
        }
    }

    private func evaluateRelayHintIfNeeded() {
        guard auth.isLoggedIn, !demoModeEnabled, !MoneyTrackerApp.isUITesting,
              let uid = auth.userID?.uuidString else { return }
        let store = RelayHintStore()
        let show = RelayHintPolicy.shouldShow(
            email: auth.userEmail,
            createdAt: auth.userCreatedAt,
            identityCount: auth.userIdentityProviders.count,
            alreadyShown: store.hasShown(forUserID: uid)
        )
        if show {
            store.markShown(forUserID: uid)
            showAppleRelayHintAlert = true
        }
    }

    private func registerLifecycleReplayHandlers() {
        let coordinator = AppSyncLifecycleCoordinator.shared
        let realContext = realContainer.mainContext
        let auth = self.auth
        let refresh = self.scheduleRecurrenceRefresh
        coordinator.onReplayForegroundRefresh = { afterLogin in
            refresh(afterLogin)
        }
        coordinator.onReplayBackgroundPush = {
            guard auth.isLoggedIn,
                  !UserDefaults.standard.bool(forKey: SyncService.demoModeKey),
                  !MoneyTrackerApp.isUITesting else { return }
            Task {
                _ = await AppSyncLifecycleCoordinator.shared.runBackgroundPushIfAllowed(
                    syncService: SyncService.shared
                ) {
                    await SyncService.shared.pushResilient(context: realContext)
                }
            }
        }
        coordinator.onReplayNetworkReturnPush = {
            guard auth.isLoggedIn,
                  !UserDefaults.standard.bool(forKey: SyncService.demoModeKey),
                  !MoneyTrackerApp.isUITesting else { return }
            guard SyncService.shared.hasPendingChanges,
                  SyncService.shared.status != .offline else { return }
            Task {
                _ = await AppSyncLifecycleCoordinator.shared.runBackgroundPushIfAllowed(
                    syncService: SyncService.shared
                ) {
                    await SyncService.shared.pushResilient(context: realContext)
                }
            }
        }
        coordinator.onReplayScheduledPush = {
            guard auth.isLoggedIn,
                  !UserDefaults.standard.bool(forKey: SyncService.demoModeKey),
                  !MoneyTrackerApp.isUITesting else { return }
            SyncService.shared.schedulePush(context: realContext)
        }
    }

    @ViewBuilder
    private var uiTestView: some View {
        #if DEBUG
        if E2EUITestHarness.isRequested {
            E2EUITestHarness()
        } else if GuideStore.shared.shouldShowInitialWelcome {
            WelcomeView {
                GuideStore.shared.markWelcomeSeen()
            }
        } else if ProcessInfo.processInfo.arguments.contains("-UITestAuthWelcome") {
            AuthWelcomeView(lastMethodStore: Self.uiTestLastLoginMethodStore())
        } else {
            mainAppView.appLockGate()
        }
        #else
        mainAppView.appLockGate()
        #endif
    }

    #if DEBUG
    private static func uiTestLastLoginMethodStore() -> LastLoginMethodStore {
        let store = LastLoginMethodStore(defaults: .standard)
        let args = ProcessInfo.processInfo.arguments
        let rawFromArgs: String? = {
            if let idx = args.firstIndex(of: "-UITestLastLoginMethod"), idx + 1 < args.count {
                return args[idx + 1]
            }
            return UserDefaults.standard.string(forKey: "UITestLastLoginMethod")
        }()
        if let raw = rawFromArgs, let method = LoginMethod(rawValue: raw) {
            store.set(method)
        } else {
            store.clear()
        }
        return store
    }
    #endif

    // MARK: - Splash

    private var splashView: some View {
        ZStack {
            DS.paper.ignoresSafeArea()
            BucktrailBrandMark()
        }
    }

    // MARK: - Main app (utente loggato)

    private var mainAppView: some View {
        let activeContainer = demoModeEnabled ? demoContainer : realContainer

        return ZStack {
            VStack(spacing: 0) {
                // Il banner visibile è nell'overlay sopra le barre native.
                // Il segnaposto ne riserva l'altezza, anche alle taglie di accessibilità.
                if MoneyTrackerApp.usingVolatileStore {
                    volatileStoreBanner
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
                if demoModeEnabled && MoneyTrackerApp.usingVolatileStore {
                    demoBanner
                } else if demoModeEnabled {
                    demoBanner.hidden()
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                        .zIndex(1)
                }
                ContentView()
                    .frame(maxHeight: .infinity)
                    .clipped()
            }
                // Sfondo dell'app + velo scuro quando il menu del «+» è aperto: copre le fasce fuori da ContentView
                // (barra di stato/banner in alto, bordo sotto la tab bar) senza misurare nulla.
                .background { ZStack { DS.paper; FabMenuBackgroundDim() }.ignoresSafeArea() }
                .modelContainer(activeContainer)
                .environment(\.accountModelContext, realContainer.mainContext)
                // .id() forza la ricreazione completa dell'albero di viste al cambio
                // di modalità, garantendo che @Query e @Environment siano agganciati
                // al container giusto senza residui del precedente.
                .id(demoModeEnabled ? "demo" : "real")
                // Indicatore di sync silenzioso — mai un alert: se la rete manca o il
                // cloud non risponde, l'utente vede "in corso"/"in sospeso", mai un
                // errore. Il retry automatico (SyncService) risolve da solo appena possibile.
                .overlay(alignment: .top) {
                    if !MoneyTrackerApp.usingVolatileStore {
                        if demoModeEnabled { demoBanner }
                        else { syncStatusBanner }
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.75), value: syncService.status)
                .task(id: demoModeEnabled) {
                    scheduleRecurrenceRefresh(true)
                    await MemoryService.shared.configure(
                        userId: auth.userID?.uuidString,
                        demoMode: demoModeEnabled || MoneyTrackerApp.isUITesting
                    )
                    guard !MoneyTrackerApp.isRunningUnitTests else { return }
                    await refreshMemoryHistoryIndexIfNeeded()
                    await EntitlementStore.shared.refresh(
                        isDemo: demoModeEnabled || MoneyTrackerApp.isUITesting,
                        userID: auth.userID?.uuidString
                    )
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    refreshMonthlyStartNotification()
                    scheduleRecurrenceRefresh(false)
                }
        }
        .guideHost(.root)
        // Real-time sync: ogni volta che il real store salva, triggera un push
        // con debounce 1.5s. Così i dati arrivano su Supabase subito dopo l'inserimento.
        // Ignorato in demo mode (demoContainer ha il suo context separato).
        .onReceive(
            NotificationCenter.default.publisher(for: ModelContext.didSave, object: realContainer.mainContext)
                .compactMap { notification -> (notification: Notification, shouldPush: Bool)? in
                    guard Thread.isMainThread else { return nil }
                    let shouldPush: Bool? = MainActor.assumeIsolated {
                        let context = realContainer.mainContext
                        guard !demoModeEnabled else { return nil }
                        guard auth.isLoggedIn else { return false }
                        let sync = SyncService.shared
                        let shouldPush = sync.shouldObserveSave(notification, context: context)
                        if shouldPush { sync.recordChanges(from: notification, context: context) }
                        return shouldPush
                    }
                    guard let shouldPush else { return nil }
                    return (notification, shouldPush)
                }
                .receive(on: RunLoop.main)
        ) { save in
            guard !demoModeEnabled,
                  let context = save.notification.object as? ModelContext,
                  context === realContainer.mainContext else { return }
            if auth.isLoggedIn && save.shouldPush {
                AppSyncLifecycleCoordinator.shared.schedulePushIfAllowed(
                    syncService: SyncService.shared,
                    context: context
                )
            }
            if affectsMonthlyStartNotification(save.notification) {
                refreshMonthlyStartNotification()
            }
            // Registro immutabile di ogni creazione/modifica/cancellazione (PROP-02 + R-06).
            AuditLogger.shared.record(from: save.notification, context: context)
        }
    }

    private var volatileStoreBanner: some View {
        Label {
            Text("Archivio non disponibile: chiudi e riapri l'app")
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .scaledFont(size: 13, weight: .semibold)
        .foregroundStyle(DS.plannedText)
        .padding(.horizontal, DS.Space.m)
        .padding(.vertical, DS.Space.s)
        .frame(maxWidth: .infinity)
        .background(DS.plannedSoft)
    }

    // MARK: - Demo banner

    @ViewBuilder private var demoBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "eye.fill")
                .scaledFont(size: 10, weight: .bold)
            Text("MODALITÀ DEMO", comment: "Demo mode banner label")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .kerning(0.5)
        }
        .foregroundStyle(DS.plannedText)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(DS.plannedSoft, in: Capsule())
        .shadow(color: DS.ink.opacity(0.12), radius: 6, y: 2)
        .padding(.vertical, 4)
        .allowsHitTesting(false)
        .transition(.move(edge: .top).combined(with: .opacity))
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: demoModeEnabled)
    }

    // MARK: - Sync status banner
    //
    // Deliberatamente minimale e mai rosso/allarmante: anche "in sospeso" (retry
    // pianificato) è comunicato come stato normale, non come errore dell'utente.

    @ViewBuilder private var syncStatusBanner: some View {
        if let (icon, label, showSpinner) = syncStatusContent {
            HStack(spacing: 6) {
                if showSpinner {
                    ProgressView().tint(DS.paper).scaleEffect(0.65)
                } else {
                    Image(systemName: icon)
                        .scaledFont(size: 10, weight: .semibold)
                }
                Text(label)
                    .scaledFont(size: 11, weight: .medium)
            }
            .foregroundStyle(DS.paper)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(DS.ink.opacity(0.85), in: Capsule())
            .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
            .padding(.top, 8)
            .allowsHitTesting(false)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private var syncStatusContent: (icon: String, label: String, showSpinner: Bool)? {
        switch syncService.status {
        case .idle:
            return nil
        case .syncing:
            return ("", String(localized: "Sincronizzazione…"), true)
        case .waitingForRetry:
            return ("clock.arrow.circlepath", String(localized: "Sincronizzazione in sospeso"), false)
        case .offline:
            return ("wifi.slash", String(localized: "Offline — riprenderà automaticamente"), false)
        }
    }
}

// MARK: - File protection helper

/// Applica la protezione crittografica al file SQLite + WAL + SHM indicati dall'URL.
/// Silenziosamente ignora i file non ancora esistenti (es. al primo avvio).
private func applyFileProtection(to url: URL, level: FileProtectionType) {
    for ext in ["", "-wal", "-shm"] {
        let path = url.path + ext
        guard FileManager.default.fileExists(atPath: path) else { continue }
        try? FileManager.default.setAttributes([.protectionKey: level], ofItemAtPath: path)
    }
}
