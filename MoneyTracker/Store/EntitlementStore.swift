import Foundation
import Observation

enum StoreErrorMessage: Equatable {
    case offlinePurchase
    case unverifiedPurchase
    case productUnavailable
    case restoreNotFound
    case restoreFailed
    case genericPurchaseError

    var localizedText: String {
        switch self {
        case .offlinePurchase:
            return Bundle.main.localizedString(
                forKey: "store_error_offline",
                value: "Serve una connessione per acquistare. I tuoi dati restano qui.",
                table: nil
            )
        case .unverifiedPurchase:
            return Bundle.main.localizedString(
                forKey: "store_error_unverified",
                value: "Acquisto non verificato. Riprova o usa Ripristina acquisti.",
                table: nil
            )
        case .productUnavailable:
            return Bundle.main.localizedString(
                forKey: "store_price_unavailable",
                value: "Prezzo non disponibile, riprova.",
                table: nil
            )
        case .restoreNotFound:
            return Bundle.main.localizedString(
                forKey: "store_restore_not_found",
                value: "Nessun acquisto trovato per questo ID Apple. Hai comprato su Android? Accedi con lo stesso account Bucktrail.",
                table: nil
            )
        case .restoreFailed:
            return Bundle.main.localizedString(
                forKey: "store_restore_failed",
                value: "Impossibile ripristinare gli acquisti ora. Riprova più tardi.",
                table: nil
            )
        case .genericPurchaseError:
            return Bundle.main.localizedString(
                forKey: "store_error_generic",
                value: "Acquisto non riuscito. Riprova tra poco.",
                table: nil
            )
        }
    }
}

/// Stato reattivo unico degli acquisti e della prova su iOS (§6.4).
@MainActor
@Observable
final class EntitlementStore {
    static let shared = EntitlementStore()

    private(set) var access: AccessState = .loading
    private(set) var purchasePending: Bool = false
    private(set) var fullProduct: StoreProductInfo?
    private(set) var trialProduct: StoreProductInfo?
    private(set) var isPurchasing: Bool = false
    private(set) var isRestoring: Bool = false
    private(set) var statusBannerMessage: String?
    private(set) var lastError: StoreErrorMessage?
    private(set) var justUnlockedReason: FullAccessReason?
    private(set) var latestVerifiedFullJWS: String?
    private(set) var latestFullIsFamilyShared: Bool = false
    private(set) var effectiveTrialStartEpochSeconds: TimeInterval?

    /// Presenta il paywall modale quando un'azione di scrittura viene bloccata o richiesta.
    var presentedPaywallContext: PaywallContext?

    /// Notifica S-92i quando arrivano nuovi dati locali da sincronizzare col server.
    var onLocalEntitlementChanged: (@MainActor () -> Void)?

    private let gateway: StoreKitGateway
    private let cacheStore: StoreCacheStoring
    private let clockProvider: SystemClockProviding
    private let serverTimeClient: ServerTimeFetching
    private let serverEntitlements: ServerEntitlementsClient
    private let sharedDefaults: UserDefaults?

    private var cache: StorePersistedCache
    private var updatesTask: Task<Void, Never>?
    private var expiryTimerTask: Task<Void, Never>?
    private var initialTimeoutTask: Task<Void, Never>?
    private var lastSnapshot: StoreEntitlementSnapshot = .unknown
    private var hasStarted = false
    private var lastClockPersistEpoch: TimeInterval = 0
    private var currentIsDemo: Bool = false
    private var currentUserID: String?
    private var localPendingFlag: Bool = false

    #if DEBUG
    private var debugForcedState: AccessState?
    private var debugForcedPending: Bool = false
    #endif

    init(
        gateway: StoreKitGateway = LiveStoreKitGateway(),
        cacheStore: StoreCacheStoring = KeychainStoreCache(),
        clockProvider: SystemClockProviding = LiveSystemClockProvider(),
        serverTimeClient: ServerTimeFetching = SupabaseServerTimeClient(
            baseURL: SupabaseConfig.url,
            anonKey: SupabaseConfig.anonKey
        ),
        serverEntitlements: ServerEntitlementsClient = ServerEntitlementsClient(
            baseURL: SupabaseConfig.url,
            anonKey: SupabaseConfig.anonKey
        ),
        sharedDefaults: UserDefaults? = UserDefaults(suiteName: SharedStore.appGroupId)
    ) {
        self.gateway = gateway
        self.cacheStore = cacheStore
        self.clockProvider = clockProvider
        self.serverTimeClient = serverTimeClient
        self.serverEntitlements = serverEntitlements
        self.sharedDefaults = sharedDefaults
        self.cache = cacheStore.load()

        #if DEBUG
        applyLaunchArgumentsOverrideIfPresent()
        #endif
    }

    var canWrite: Bool {
        if !StoreConfig.isPaywallEnabled { return true }
        return access.canWrite
    }

    var isReadOnly: Bool {
        !canWrite
    }

    var hasShownExpiredModal: Bool {
        cache.hasShownExpiredModal
    }

    func markExpiredModalShown() {
        cache.hasShownExpiredModal = true
        cacheStore.save(cache)
    }

    func consumeThankYou() {
        justUnlockedReason = nil
    }

    func clearFeedback() {
        lastError = nil
        statusBannerMessage = nil
    }

    /// Avvia l'ascolto permanente di `Transaction.updates` prima di tutto (§8.1.1)
    /// e lancia il primo refresh con timeout max 3 s sullo stato `.loading`.
    func startIfNeeded(isDemo: Bool = false, userID: String? = nil) {
        currentIsDemo = isDemo
        currentUserID = userID
        guard !hasStarted else { return }
        hasStarted = true

        #if DEBUG
        if debugForcedState != nil {
            recomputeAccess()
            return
        }
        #endif

        if !StoreConfig.isPaywallEnabled {
            access = .full(.purchased)
            SharedWriteAccessFlag.setCanWrite(true, defaults: sharedDefaults)
            return
        }

        // Listener a vita dell'app (§8.1.1)
        updatesTask = gateway.observeTransactionUpdates { [weak self] in
            await self?.handleTransactionUpdate()
        }

        // Timeout 3 s per uscire da `.loading` anche con StoreKit lento (§6.2)
        initialTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(StoreConfig.initialLoadTimeoutSeconds * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            if self.access == .loading {
                self.recomputeAccess()
            }
        }

        Task { [weak self] in
            await self?.performInitialLoad()
        }
    }

    private func performInitialLoad() async {
        await gateway.finishUnfinishedVerifiedTransactions()
        await loadProducts()
        await refreshServerClockIfNeeded()
        await refresh(isDemo: currentIsDemo, userID: currentUserID)
    }

    private func handleTransactionUpdate() async {
        localPendingFlag = false
        await refresh(isDemo: currentIsDemo, userID: currentUserID)
    }

    func loadProducts() async {
        do {
            let products = try await gateway.fetchProducts(ids: StoreConfig.allProductIDs)
            fullProduct = products.first { $0.id == StoreConfig.fullProductID }
            trialProduct = products.first { $0.id == StoreConfig.trialProductID }
        } catch {
            // Mai inventare prezzi (§14.1): lasciamo nil così il pulsante si disabilita con messaggio chiaro
        }
    }

    func refresh(isDemo: Bool, userID: String? = nil) async {
        currentIsDemo = isDemo
        if let userID {
            currentUserID = userID
        }

        #if DEBUG
        if debugForcedState != nil {
            recomputeAccess()
            return
        }
        #endif

        if !StoreConfig.isPaywallEnabled {
            access = .full(.purchased)
            SharedWriteAccessFlag.setCanWrite(true, defaults: sharedDefaults)
            return
        }

        if fullProduct == nil || trialProduct == nil {
            await loadProducts()
        }

        await refreshServerClockIfNeeded()

        do {
            let snapshot = try await gateway.readEntitlementSnapshot()
            lastSnapshot = snapshot
            if snapshot.fullPurchaseState == .owned {
                localPendingFlag = false
                latestVerifiedFullJWS = snapshot.fullJWSRepresentation
                latestFullIsFamilyShared = snapshot.fullIsFamilyShared
            }
        } catch {
            // Errore di lettura StoreKit: stato .unknown -> E6 protegge l'utente con cachedPurchase
            lastSnapshot = .unknown
        }

        recomputeAccess()
    }

    func startTrial(userID: UUID?) async {
        clearFeedback()
        guard !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }

        let outcome = await gateway.purchase(productID: StoreConfig.trialProductID, appAccountToken: userID)
        switch outcome {
        case .verified(_, _, _, _):
            localPendingFlag = false
            await refresh(isDemo: currentIsDemo, userID: userID?.uuidString ?? currentUserID)
            onLocalEntitlementChanged?()
        case .pending:
            localPendingFlag = true
            recomputeAccess()
        case .userCancelled:
            break
        case .unverified:
            lastError = .unverifiedPurchase
        case .productUnavailable:
            lastError = .productUnavailable
        case .failed(let msg):
            lastError = msg.lowercased().contains("network") || msg.lowercased().contains("offline")
                ? .offlinePurchase
                : .genericPurchaseError
        }
    }

    func purchaseFull(userID: UUID?) async {
        clearFeedback()
        guard !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }

        let outcome = await gateway.purchase(productID: StoreConfig.fullProductID, appAccountToken: userID)
        switch outcome {
        case .verified(_, let jws, _, let isFamilyShared):
            localPendingFlag = false
            latestVerifiedFullJWS = jws
            latestFullIsFamilyShared = isFamilyShared
            await refresh(isDemo: currentIsDemo, userID: userID?.uuidString ?? currentUserID)
            onLocalEntitlementChanged?()
        case .pending:
            localPendingFlag = true
            recomputeAccess()
        case .userCancelled:
            break
        case .unverified:
            lastError = .unverifiedPurchase
        case .productUnavailable:
            lastError = .productUnavailable
        case .failed(let msg):
            lastError = msg.lowercased().contains("network") || msg.lowercased().contains("offline")
                ? .offlinePurchase
                : .genericPurchaseError
        }
    }

    func restorePurchases() async {
        clearFeedback()
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }

        do {
            try await gateway.syncAppStore()
            await refresh(isDemo: currentIsDemo, userID: currentUserID)
            if case .full(let reason) = access, reason != .demo {
                statusBannerMessage = Bundle.main.localizedString(
                    forKey: "store_restore_success",
                    value: "Acquisto ripristinato.",
                    table: nil
                )
                onLocalEntitlementChanged?()
            } else {
                lastError = .restoreNotFound
            }
        } catch {
            lastError = .restoreFailed
        }
    }

    /// Aggiorna la cache del server (`mt_entitlements` di S-92i) e ricalcola lo stato.
    func applyServerEntitlement(
        userID: String,
        grantState: ServerGrantState,
        trialStartedAtEpochSeconds: TimeInterval?
    ) {
        currentUserID = userID
        let now = trustedNow(persistIfNeeded: false)
        cache.serverEntitlement = CachedServerEntitlement(
            userID: userID,
            grantState: grantState,
            trialStartedAtEpochSeconds: trialStartedAtEpochSeconds,
            updatedAtEpochSeconds: now
        )
        cacheStore.save(cache)
        recomputeAccess()
    }

    /// Chiamato al logout o cambio utente (§8.3): cancella solo `serverGrant`, mai l'acquisto store locale.
    func clearServerEntitlementCache() {
        currentUserID = nil
        cache.serverEntitlement = nil
        latestVerifiedFullJWS = nil
        serverEntitlements.clearPendingQueue()
        cacheStore.save(cache)
        recomputeAccess()
    }

    /// Sincronizza stato prova/acquisto col server Supabase (S-92i: report_trial_start, verify-purchase, mt_entitlements).
    func syncWithServer(userID: String, jwt: String) async {
        guard StoreConfig.isPaywallEnabled, !currentIsDemo else { return }
        // Family-shared transactions sbloccano il dispositivo ma NON si legano sul server (§8.3 D4)
        if let jws = latestVerifiedFullJWS, !latestFullIsFamilyShared {
            serverEntitlements.enqueueApplePurchase(jws: jws)
        }
        _ = await serverEntitlements.flushPendingVerificationIfNeeded(jwt: jwt)
        if let trialStart = effectiveTrialStartEpochSeconds {
            _ = await serverEntitlements.reportTrialStart(startedAtEpochSeconds: trialStart, jwt: jwt)
        }
        if let remote = await serverEntitlements.fetchServerEntitlement(jwt: jwt) {
            applyServerEntitlement(
                userID: userID,
                grantState: remote.grantState,
                trialStartedAtEpochSeconds: remote.trialStartedAtEpochSeconds
            )
        }
    }

    func persistClockOnBackground() {
        _ = trustedNow(persistIfNeeded: true)
    }

    // MARK: - Internals

    private func refreshServerClockIfNeeded() async {
        let now = trustedNow(persistIfNeeded: false)
        guard TrustedClock.shouldRefreshServerTime(state: cache.clockState, nowEpochSeconds: now) else {
            return
        }
        guard let serverEpoch = await serverTimeClient.fetchServerEpochSeconds() else { return }
        cache.clockState = TrustedClock.applyServerTime(
            state: cache.clockState,
            serverEpochSeconds: serverEpoch,
            deviceEpochSeconds: clockProvider.deviceEpochSeconds(),
            uptimeSeconds: clockProvider.uptimeSeconds(),
            bootId: clockProvider.bootIdentifier()
        )
        cacheStore.save(cache)
    }

    private func trustedNow(persistIfNeeded forcePersist: Bool) -> TimeInterval {
        let reading = TrustedClock.now(
            state: cache.clockState,
            deviceEpochSeconds: clockProvider.deviceEpochSeconds(),
            uptimeSeconds: clockProvider.uptimeSeconds(),
            bootId: clockProvider.bootIdentifier()
        )
        cache.clockState = reading.updatedState
        if forcePersist || abs(reading.nowEpochSeconds - lastClockPersistEpoch) >= 60 {
            lastClockPersistEpoch = reading.nowEpochSeconds
            cacheStore.save(cache)
        }
        return reading.nowEpochSeconds
    }

    private static func trialEnd(of state: AccessState) -> TimeInterval? {
        if case let .trial(ends, _) = state { return ends }
        return nil
    }

    private func recomputeAccess() {
        #if DEBUG
        if let forced = debugForcedState {
            access = forced
            purchasePending = debugForcedPending
            SharedWriteAccessFlag.setCanWrite(forced.canWrite, trialEndsAt: Self.trialEnd(of: forced), defaults: sharedDefaults)
            return
        }
        #endif

        let now = trustedNow(persistIfNeeded: false)
        let storePurchaseState: StorePurchaseState = {
            if lastSnapshot.fullPurchaseState == .owned { return .owned }
            if localPendingFlag { return .pending }
            return lastSnapshot.fullPurchaseState
        }()

        let activeServerCache: CachedServerEntitlement? = {
            guard let cached = cache.serverEntitlement else { return nil }
            if let uid = currentUserID, cached.userID != uid { return nil }
            return cached
        }()

        var trialStarts: [TimeInterval] = []
        if let appleTrial = lastSnapshot.trialPurchaseDateEpochSeconds {
            trialStarts.append(appleTrial)
        }
        if let serverTrial = activeServerCache?.trialStartedAtEpochSeconds {
            trialStarts.append(serverTrial)
        }

        let eval = EntitlementPolicy.evaluate(
            EntitlementInputs(
                isDemo: currentIsDemo,
                storePurchase: storePurchaseState,
                cachedPurchase: cache.cachedFullPurchase,
                serverGrant: activeServerCache?.grantState ?? .none,
                knownTrialStartsEpochSeconds: trialStarts,
                nowEpochSeconds: now
            )
        )

        var cacheDirty = false
        if eval.shouldUpdateCachedPurchase && !cache.cachedFullPurchase {
            cache.cachedFullPurchase = true
            cacheDirty = true
        } else if eval.shouldClearCachedPurchase && cache.cachedFullPurchase {
            cache.cachedFullPurchase = false
            cacheDirty = true
        }

        let previousAccess = access
        access = eval.state
        purchasePending = eval.purchasePending
        effectiveTrialStartEpochSeconds = eval.effectiveTrialStartEpochSeconds

        if case .full(let reason) = eval.state,
           (reason == .purchased || reason == .otherPlatform),
           !cache.hasShownThankYou,
           previousAccess != eval.state {
            cache.hasShownThankYou = true
            cacheDirty = true
            justUnlockedReason = reason
        }

        if cacheDirty {
            cacheStore.save(cache)
        }

        SharedWriteAccessFlag.setCanWrite(eval.state.canWrite, trialEndsAt: Self.trialEnd(of: eval.state), defaults: sharedDefaults)
        scheduleExpiryTimerIfNeeded(nowEpochSeconds: now)
    }

    private func scheduleExpiryTimerIfNeeded(nowEpochSeconds: TimeInterval) {
        expiryTimerTask?.cancel()
        expiryTimerTask = nil

        guard case .trial(let endsAt, _) = access else { return }
        let delay = max(1, endsAt - nowEpochSeconds + 0.5)
        // Evita overflow su sleep molto lunghi: ricontrolla al max ogni 24 ore
        let cappedDelay = min(delay, 24 * 60 * 60)
        expiryTimerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(cappedDelay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.recomputeAccess()
        }
    }

    #if DEBUG
    /// Supporta `-StoreForceAccess <full|trial|trial1d|expired|notStarted|pending|loading>` solo in DEBUG (§16 S-92d).
    private func applyLaunchArgumentsOverrideIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        let raw: String? = {
            if let idx = args.firstIndex(of: "-StoreForceAccess"), idx + 1 < args.count {
                return args[idx + 1]
            }
            return UserDefaults.standard.string(forKey: "StoreForceAccess")
        }()
        guard let raw else { return }
        setDebugForceAccess(raw)
    }

    func setDebugForceAccess(_ raw: String?) {
        guard let raw else {
            debugForcedState = nil
            debugForcedPending = false
            recomputeAccess()
            return
        }
        let now = Date().timeIntervalSince1970
        debugForcedPending = false
        switch raw.lowercased() {
        case "full":
            debugForcedState = .full(.purchased)
        case "otherplatform":
            debugForcedState = .full(.otherPlatform)
        case "trial":
            debugForcedState = .trial(endsAtEpochSeconds: now + 5 * 86400, remainingSeconds: 5 * 86400)
        case "trial1d", "trial_last_day":
            debugForcedState = .trial(endsAtEpochSeconds: now + 18 * 3600, remainingSeconds: 18 * 3600)
        case "expired":
            debugForcedState = .expired
        case "notstarted":
            debugForcedState = .notStarted
        case "pending":
            debugForcedState = .expired
            debugForcedPending = true
        case "loading":
            debugForcedState = .loading
        default:
            debugForcedState = nil
        }
        recomputeAccess()
    }
    #endif
}

/// Contesto di apertura del paywall (usato da S-92d e S-92e).
enum PaywallContext: String, Identifiable, Sendable {
    case onboarding
    case writeAttempt
    case expired
    case settingsUpgrade

    var id: String { rawValue }
}
