package com.bucktrail.android.store

import android.app.Activity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

enum class StoreFeedbackError {
    OFFLINE_PURCHASE,
    UNVERIFIED_PURCHASE,
    PRODUCT_UNAVAILABLE,
    RESTORE_NOT_FOUND,
    RESTORE_FAILED,
    GENERIC_ERROR,
    BILLING_NOT_CONFIGURED
}

data class VerifiedGooglePurchase(
    val productId: String,
    val purchaseToken: String,
    val orderId: String?
)

/**
 * Stato reattivo unico degli acquisti e della prova su Android (§6.4, §8.2, S-92f).
 */
class EntitlementRepository(
    private val gateway: BillingGateway,
    private val persistence: StorePersistence,
    private val clockProvider: AndroidClockProvider,
    private val serverTimeFetcher: ServerTimeFetcher,
    private val scope: CoroutineScope,
    private val publicKeyProvider: () -> String = { StoreConfig.playLicensePublicKey },
    private val paywallEnabledProvider: () -> Boolean = { StoreConfig.isPaywallEnabled }
) {
    private val _access = MutableStateFlow<AccessState>(AccessState.Loading)
    val access: StateFlow<AccessState> = _access.asStateFlow()

    private val _purchasePending = MutableStateFlow(false)
    val purchasePending: StateFlow<Boolean> = _purchasePending.asStateFlow()

    private val _fullProduct = MutableStateFlow<BillingProductInfo?>(null)
    val fullProduct: StateFlow<BillingProductInfo?> = _fullProduct.asStateFlow()

    private val _isBusy = MutableStateFlow(false)
    val isBusy: StateFlow<Boolean> = _isBusy.asStateFlow()

    private val _lastError = MutableStateFlow<StoreFeedbackError?>(null)
    val lastError: StateFlow<StoreFeedbackError?> = _lastError.asStateFlow()

    private val _restoreSuccess = MutableStateFlow(false)
    val restoreSuccess: StateFlow<Boolean> = _restoreSuccess.asStateFlow()

    private val _justUnlockedReason = MutableStateFlow<FullAccessReason?>(null)
    val justUnlockedReason: StateFlow<FullAccessReason?> = _justUnlockedReason.asStateFlow()

    private val _latestVerifiedPurchase = MutableStateFlow<VerifiedGooglePurchase?>(null)
    val latestVerifiedPurchase: StateFlow<VerifiedGooglePurchase?> = _latestVerifiedPurchase.asStateFlow()

    private var secureState: StoreSecureState = persistence.loadSecureState()
    private var localAnchor: LocalTrialAnchor? = persistence.loadLocalTrialAnchor()
    private var lastStorePurchaseState: StorePurchaseState = StorePurchaseState.UNKNOWN
    private var lastClockPersistEpoch: Long = 0L
    private var currentIsDemo: Boolean = false
    private var currentUserId: String? = null
    private var expiryJob: Job? = null
    private var started = false
    private var debugForcedState: AccessState? = null
    private var debugForcedPending: Boolean = false

    var onLocalEntitlementChanged: (() -> Unit)? = null

    val canWrite: Boolean
        get() = !paywallEnabledProvider() || _access.value.canWrite

    val effectiveTrialStartEpochSeconds: Long?
        get() = listOfNotNull(
            localAnchor?.startEpochSeconds,
            activeServerCache()?.trialStartedAtEpochSeconds
        ).minOrNull()

    fun hasShownExpiredModal(): Boolean = secureState.hasShownExpiredModal

    fun markExpiredModalShown() {
        secureState = secureState.copy(hasShownExpiredModal = true)
        persistence.saveSecureState(secureState)
    }

    fun consumeThankYou() {
        _justUnlockedReason.value = null
    }

    fun clearFeedback() {
        _lastError.value = null
        _restoreSuccess.value = false
    }

    fun startIfNeeded(isDemo: Boolean = false, userId: String? = null) {
        currentIsDemo = isDemo
        currentUserId = userId
        if (started) return
        started = true

        if (!paywallEnabledProvider()) {
            _access.value = AccessState.Full(FullAccessReason.PURCHASED)
            return
        }

        scope.launch {
            gateway.purchaseUpdates.collect { records ->
                processPurchaseRecords(records)
                recomputeAccess()
            }
        }

        scope.launch {
            delay(StoreConfig.INITIAL_LOAD_TIMEOUT_MS)
            if (_access.value == AccessState.Loading) {
                recomputeAccess()
            }
        }

        scope.launch {
            refresh(isDemo = currentIsDemo, userId = currentUserId)
        }
    }

    suspend fun loadProduct() {
        _fullProduct.value = gateway.queryFullProduct()
    }

    suspend fun refresh(isDemo: Boolean, userId: String? = null) {
        currentIsDemo = isDemo
        if (userId != null) currentUserId = userId

        if (debugForcedState != null) {
            recomputeAccess()
            return
        }

        if (!paywallEnabledProvider()) {
            _access.value = AccessState.Full(FullAccessReason.PURCHASED)
            return
        }

        if (_fullProduct.value == null) {
            loadProduct()
        }

        refreshServerClockIfNeeded()

        when (val result = gateway.queryPurchases()) {
            is BillingQueryResult.Success -> processPurchaseRecords(result.purchases)
            is BillingQueryResult.Error -> lastStorePurchaseState = StorePurchaseState.UNKNOWN
        }

        recomputeAccess()
    }

    /** Avvia la prova locale di 7 giorni su Android (§6.1, §10.2). */
    fun startLocalTrial() {
        clearFeedback()
        if (localAnchor == null) {
            val (anchor, reading) = TrustedClock.createLocalTrialAnchor(
                state = secureState.clockState,
                deviceEpochSeconds = clockProvider.deviceEpochSeconds(),
                uptimeSeconds = clockProvider.uptimeSeconds(),
                bootId = clockProvider.bootId()
            )
            localAnchor = anchor
            secureState = secureState.copy(clockState = reading.updatedState)
            persistence.saveLocalTrialAnchor(anchor)
            persistence.saveSecureState(secureState)
        }
        recomputeAccess()
        onLocalEntitlementChanged?.invoke()
    }

    suspend fun purchaseFull(activity: Activity, userId: String?) {
        clearFeedback()
        if (_isBusy.value) return
        _isBusy.value = true
        try {
            val obfuscated = userId?.takeIf { it.isNotBlank() }?.let { EntitlementPolicy.sha256Hex(it) }
            when (val res = gateway.launchFullPurchase(activity, obfuscated)) {
                BillingLaunchResult.Launched, BillingLaunchResult.UserCancelled -> Unit
                BillingLaunchResult.ProductUnavailable -> _lastError.value = StoreFeedbackError.PRODUCT_UNAVAILABLE
                is BillingLaunchResult.Error -> _lastError.value = StoreFeedbackError.GENERIC_ERROR
            }
        } finally {
            _isBusy.value = false
        }
    }

    suspend fun restorePurchases() {
        clearFeedback()
        if (_isBusy.value) return
        _isBusy.value = true
        try {
            when (val result = gateway.queryPurchases()) {
                is BillingQueryResult.Success -> {
                    processPurchaseRecords(result.purchases)
                    recomputeAccess()
                    val current = _access.value
                    if (current is AccessState.Full && current.reason != FullAccessReason.DEMO) {
                        _restoreSuccess.value = true
                        onLocalEntitlementChanged?.invoke()
                    } else {
                        _lastError.value = StoreFeedbackError.RESTORE_NOT_FOUND
                    }
                }
                is BillingQueryResult.Error -> {
                    _lastError.value = StoreFeedbackError.RESTORE_FAILED
                }
            }
        } finally {
            _isBusy.value = false
        }
    }

    fun applyServerEntitlement(
        userId: String,
        grantState: ServerGrantState,
        trialStartedAtEpochSeconds: Long?
    ) {
        currentUserId = userId
        secureState = secureState.copy(
            serverEntitlement = CachedServerEntitlement(
                userId = userId,
                grantState = grantState,
                trialStartedAtEpochSeconds = trialStartedAtEpochSeconds
            )
        )
        persistence.saveSecureState(secureState)
        recomputeAccess()
    }

    fun clearServerGrantCache() {
        currentUserId = null
        secureState = secureState.copy(serverEntitlement = null)
        persistence.saveSecureState(secureState)
        recomputeAccess()
    }

    fun persistClockOnBackground() {
        trustedNow(forcePersist = true)
    }

    fun setDebugForceState(state: AccessState?, pending: Boolean = false) {
        debugForcedState = state
        debugForcedPending = pending
        recomputeAccess()
    }

    private suspend fun processPurchaseRecords(records: List<BillingPurchaseRecord>) {
        val fullRecord = records.firstOrNull { StoreConfig.FULL_PRODUCT_ID in it.productIds }
        if (fullRecord == null) {
            lastStorePurchaseState = StorePurchaseState.NONE
            return
        }
        when (fullRecord.purchaseState) {
            BillingPurchaseState.PENDING -> {
                // Pending: non si sblocca e non si riconosce (§11)
                lastStorePurchaseState = StorePurchaseState.PENDING
            }
            BillingPurchaseState.PURCHASED -> {
                val key = publicKeyProvider()
                val verified = PlaySignatureVerifier.verify(
                    base64PublicKey = key,
                    signedData = fullRecord.originalJson,
                    signatureBase64 = fullRecord.signatureBase64
                )
                if (!verified) {
                    lastStorePurchaseState = StorePurchaseState.NONE
                    _lastError.value = if (key.contains("[DA COMPLETARE]") || key.isBlank()) {
                        StoreFeedbackError.BILLING_NOT_CONFIGURED
                    } else {
                        StoreFeedbackError.UNVERIFIED_PURCHASE
                    }
                    return
                }
                lastStorePurchaseState = StorePurchaseState.OWNED
                _latestVerifiedPurchase.value = VerifiedGooglePurchase(
                    productId = StoreConfig.FULL_PRODUCT_ID,
                    purchaseToken = fullRecord.purchaseToken,
                    orderId = fullRecord.orderId
                )
                if (!fullRecord.isAcknowledged) {
                    acknowledgeWithRetry(fullRecord.purchaseToken)
                }
                onLocalEntitlementChanged?.invoke()
            }
            BillingPurchaseState.UNSPECIFIED -> {
                lastStorePurchaseState = StorePurchaseState.NONE
            }
        }
    }

    private suspend fun acknowledgeWithRetry(token: String) {
        val backoffs = listOf(0L, 1_000L, 2_000L)
        for (waitMs in backoffs) {
            if (waitMs > 0) delay(waitMs)
            if (gateway.acknowledgePurchase(token)) return
        }
    }

    private suspend fun refreshServerClockIfNeeded() {
        val now = trustedNow(forcePersist = false)
        if (!TrustedClock.shouldRefreshServerTime(secureState.clockState, now)) return
        val serverEpoch = serverTimeFetcher.fetchServerEpochSeconds() ?: return
        val uptime = clockProvider.uptimeSeconds()
        val boot = clockProvider.bootId()

        secureState = secureState.copy(
            clockState = TrustedClock.applyServerTime(
                state = secureState.clockState,
                serverEpochSeconds = serverEpoch,
                deviceEpochSeconds = clockProvider.deviceEpochSeconds(),
                uptimeSeconds = uptime,
                bootId = boot
            )
        )
        localAnchor?.let { anchor ->
            if (!anchor.verified) {
                val reconciled = TrustedClock.reconcileLocalTrialAnchor(
                    anchor = anchor,
                    serverEpochSeconds = serverEpoch,
                    uptimeSeconds = uptime,
                    bootId = boot
                )
                localAnchor = reconciled
                persistence.saveLocalTrialAnchor(reconciled)
            }
        }
        persistence.saveSecureState(secureState)
    }

    private fun trustedNow(forcePersist: Boolean): Long {
        val reading = TrustedClock.now(
            state = secureState.clockState,
            deviceEpochSeconds = clockProvider.deviceEpochSeconds(),
            uptimeSeconds = clockProvider.uptimeSeconds(),
            bootId = clockProvider.bootId()
        )
        secureState = secureState.copy(clockState = reading.updatedState)
        if (forcePersist || abs(reading.nowEpochSeconds - lastClockPersistEpoch) >= 60L) {
            lastClockPersistEpoch = reading.nowEpochSeconds
            persistence.saveSecureState(secureState)
        }
        return reading.nowEpochSeconds
    }

    private fun activeServerCache(): CachedServerEntitlement? {
        val cached = secureState.serverEntitlement ?: return null
        val uid = currentUserId
        if (uid != null && cached.userId != uid) return null
        return cached
    }

    private fun recomputeAccess() {
        debugForcedState?.let { forced ->
            _access.value = forced
            _purchasePending.value = debugForcedPending
            return
        }

        val now = trustedNow(forcePersist = false)
        val serverCache = activeServerCache()
        val trialStarts = listOfNotNull(
            localAnchor?.startEpochSeconds,
            serverCache?.trialStartedAtEpochSeconds
        )

        val eval = EntitlementPolicy.evaluate(
            EntitlementInputs(
                isDemo = currentIsDemo,
                storePurchase = lastStorePurchaseState,
                cachedPurchase = secureState.cachedFullPurchase,
                serverGrant = serverCache?.grantState ?: ServerGrantState.NONE,
                knownTrialStartsEpochSeconds = trialStarts,
                nowEpochSeconds = now
            )
        )

        var dirty = false
        if (eval.shouldUpdateCachedPurchase && !secureState.cachedFullPurchase) {
            secureState = secureState.copy(cachedFullPurchase = true)
            dirty = true
        } else if (eval.shouldClearCachedPurchase && secureState.cachedFullPurchase) {
            secureState = secureState.copy(cachedFullPurchase = false)
            dirty = true
        }

        val previous = _access.value
        _access.value = eval.state
        _purchasePending.value = eval.purchasePending

        val s = eval.state
        if (s is AccessState.Full &&
            (s.reason == FullAccessReason.PURCHASED || s.reason == FullAccessReason.OTHER_PLATFORM) &&
            !secureState.hasShownThankYou &&
            previous != s
        ) {
            secureState = secureState.copy(hasShownThankYou = true)
            dirty = true
            _justUnlockedReason.value = s.reason
        }

        if (dirty) persistence.saveSecureState(secureState)
        scheduleExpiryTimerIfNeeded(now)
    }

    private fun scheduleExpiryTimerIfNeeded(nowEpochSeconds: Long) {
        expiryJob?.cancel()
        expiryJob = null
        val trial = _access.value as? AccessState.Trial ?: return
        val delaySec = min(max(1L, trial.endsAtEpochSeconds - nowEpochSeconds + 1L), 24L * 3600L)
        expiryJob = scope.launch {
            delay(delaySec * 1_000L)
            recomputeAccess()
        }
    }
}
