package com.bucktrail.android.store

import android.app.Activity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.Signature
import java.util.Base64

private class FakeBillingGateway : BillingGateway {
    override val purchaseUpdates = MutableSharedFlow<List<BillingPurchaseRecord>>(extraBufferCapacity = 8)
    var product: BillingProductInfo? = BillingProductInfo(
        productId = StoreConfig.FULL_PRODUCT_ID,
        title = "Bucktrail completo",
        description = "Sblocca per sempre",
        formattedPrice = "4,99 €"
    )
    var queryResult: BillingQueryResult = BillingQueryResult.Success(emptyList())
    var ackFailRemaining = 0
    var ackAttempts = 0

    override suspend fun queryFullProduct(): BillingProductInfo? = product
    override suspend fun queryPurchases(): BillingQueryResult = queryResult
    override suspend fun launchFullPurchase(activity: Activity, obfuscatedAccountId: String?): BillingLaunchResult =
        BillingLaunchResult.Launched

    override suspend fun acknowledgePurchase(purchaseToken: String): Boolean {
        ackAttempts += 1
        if (ackFailRemaining > 0) {
            ackFailRemaining -= 1
            return false
        }
        return true
    }
}

private class FixedAndroidClock(
    var epoch: Long,
    var uptime: Long = 1_000L,
    var boot: String = "boot-1"
) : AndroidClockProvider {
    override fun deviceEpochSeconds(): Long = epoch
    override fun uptimeSeconds(): Long = uptime
    override fun bootId(): String = boot
}

class EntitlementRepositoryTest {
    private val keyPair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
    private val publicKeyB64: String = Base64.getEncoder().encodeToString(keyPair.public.encoded)

    private fun sign(data: String, key: PrivateKey = keyPair.private): String {
        val sig = Signature.getInstance("SHA1withRSA")
        sig.initSign(key)
        sig.update(data.toByteArray(Charsets.UTF_8))
        return Base64.getEncoder().encodeToString(sig.sign())
    }

    private fun makeRepo(
        gateway: FakeBillingGateway = FakeBillingGateway(),
        persistence: InMemoryStorePersistence = InMemoryStorePersistence(),
        clock: FixedAndroidClock = FixedAndroidClock(1_796_119_200L),
        serverTime: Long? = null,
        publicKey: String = publicKeyB64
    ): EntitlementRepository = EntitlementRepository(
        gateway = gateway,
        persistence = persistence,
        clockProvider = clock,
        serverTimeFetcher = object : ServerTimeFetcher {
            override suspend fun fetchServerEpochSeconds(): Long? = serverTime
        },
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined),
        publicKeyProvider = { publicKey },
        paywallEnabledProvider = { true }
    )

    @Test
    fun pendingDoesNotUnlockAndTransitionsToPurchasedWithAckRetries() = runBlocking {
        val gateway = FakeBillingGateway()
        gateway.ackFailRemaining = 2
        val originalJson = """{"orderId":"GPA.1","productId":"bucktrail.full","purchaseToken":"tok-1"}"""
        gateway.queryResult = BillingQueryResult.Success(
            listOf(
                BillingPurchaseRecord(
                    productIds = listOf(StoreConfig.FULL_PRODUCT_ID),
                    purchaseToken = "tok-1",
                    orderId = "GPA.1",
                    purchaseState = BillingPurchaseState.PENDING,
                    isAcknowledged = false,
                    originalJson = originalJson,
                    signatureBase64 = sign(originalJson)
                )
            )
        )
        val repo = makeRepo(gateway = gateway)
        repo.refresh(isDemo = false)
        assertTrue(repo.purchasePending.value)
        assertEquals(AccessState.NotStarted, repo.access.value)
        assertEquals(0, gateway.ackAttempts)

        // Transition to PURCHASED -> verifies RSA signature, unlocks, retries ack until success
        gateway.queryResult = BillingQueryResult.Success(
            listOf(
                BillingPurchaseRecord(
                    productIds = listOf(StoreConfig.FULL_PRODUCT_ID),
                    purchaseToken = "tok-1",
                    orderId = "GPA.1",
                    purchaseState = BillingPurchaseState.PURCHASED,
                    isAcknowledged = false,
                    originalJson = originalJson,
                    signatureBase64 = sign(originalJson)
                )
            )
        )
        repo.refresh(isDemo = false)
        assertFalse(repo.purchasePending.value)
        assertEquals(AccessState.Full(FullAccessReason.PURCHASED), repo.access.value)
        assertEquals(3, gateway.ackAttempts)
        assertEquals(FullAccessReason.PURCHASED, repo.justUnlockedReason.value)
    }

    @Test
    fun invalidSignatureRefusesUnlock() = runBlocking {
        val gateway = FakeBillingGateway()
        gateway.queryResult = BillingQueryResult.Success(
            listOf(
                BillingPurchaseRecord(
                    productIds = listOf(StoreConfig.FULL_PRODUCT_ID),
                    purchaseToken = "tok-bad",
                    orderId = "GPA.BAD",
                    purchaseState = BillingPurchaseState.PURCHASED,
                    isAcknowledged = false,
                    originalJson = """{"productId":"bucktrail.full"}""",
                    signatureBase64 = Base64.getEncoder().encodeToString("fake-sig".toByteArray())
                )
            )
        )
        val repo = makeRepo(gateway = gateway)
        repo.refresh(isDemo = false)
        assertEquals(AccessState.NotStarted, repo.access.value)
        assertEquals(StoreFeedbackError.UNVERIFIED_PURCHASE, repo.lastError.value)
    }

    @Test
    fun errorQueryUsesCachedPurchaseAndEmptySuccessClearsCache() = runBlocking {
        val gateway = FakeBillingGateway()
        gateway.queryResult = BillingQueryResult.Error("offline")
        val persistence = InMemoryStorePersistence(
            secure = StoreSecureState(cachedFullPurchase = true)
        )
        val repo = makeRepo(gateway = gateway, persistence = persistence)
        repo.refresh(isDemo = false)
        assertEquals(AccessState.Full(FullAccessReason.CACHED), repo.access.value)

        // Successful empty list -> refund/revocation -> cache cleared
        gateway.queryResult = BillingQueryResult.Success(emptyList())
        repo.refresh(isDemo = false)
        assertEquals(AccessState.NotStarted, repo.access.value)
        assertFalse(persistence.loadSecureState().cachedFullPurchase)
    }

    @Test
    fun localTrialStartsAndServerClockReconcilesUnverifiedAnchor() = runBlocking {
        val clock = FixedAndroidClock(epoch = 1_796_500_000L, uptime = 100L, boot = "boot-1")
        val persistence = InMemoryStorePersistence()
        val repo = makeRepo(persistence = persistence, clock = clock, serverTime = null)
        repo.refresh(isDemo = false)
        assertEquals(AccessState.NotStarted, repo.access.value)

        repo.startLocalTrial()
        assertTrue(repo.access.value is AccessState.Trial)
        assertFalse(persistence.loadLocalTrialAnchor()!!.verified)

        // Now server responds 200s later with true epoch 1_796_119_200 -> reconciles start back by uptime delta
        clock.uptime = 300L
        val repoWithServer = makeRepo(persistence = persistence, clock = clock, serverTime = 1_796_119_400L)
        repoWithServer.refresh(isDemo = false)
        val anchor = persistence.loadLocalTrialAnchor()!!
        assertTrue(anchor.verified)
        assertEquals(1_796_119_200L, anchor.startEpochSeconds)
    }

    @Test
    fun placeholderLicenseKeyNeverCrashesAndReportsNotConfigured() = runBlocking {
        val gateway = FakeBillingGateway()
        gateway.queryResult = BillingQueryResult.Success(
            listOf(
                BillingPurchaseRecord(
                    productIds = listOf(StoreConfig.FULL_PRODUCT_ID),
                    purchaseToken = "tok-1",
                    orderId = "GPA.1",
                    purchaseState = BillingPurchaseState.PURCHASED,
                    isAcknowledged = false,
                    originalJson = """{"productId":"bucktrail.full"}""",
                    signatureBase64 = "abc"
                )
            )
        )
        val repo = makeRepo(gateway = gateway, publicKey = "[DA COMPLETARE]")
        repo.refresh(isDemo = false)
        assertEquals(StoreFeedbackError.BILLING_NOT_CONFIGURED, repo.lastError.value)
    }
}
