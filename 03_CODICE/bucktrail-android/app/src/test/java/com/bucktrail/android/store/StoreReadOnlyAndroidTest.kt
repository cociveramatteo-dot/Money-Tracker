package com.bucktrail.android.store

import android.app.Activity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StoreReadOnlyAndroidTest {
    private fun makeGate(forcedState: AccessState): Pair<FullAccessGate, EntitlementRepository> {
        val repo = EntitlementRepository(
            gateway = object : BillingGateway {
                override val purchaseUpdates = MutableSharedFlow<List<BillingPurchaseRecord>>()
                override suspend fun queryFullProduct(): BillingProductInfo? = null
                override suspend fun queryPurchases(): BillingQueryResult = BillingQueryResult.Success(emptyList())
                override suspend fun launchFullPurchase(activity: Activity, obfuscatedAccountId: String?) = BillingLaunchResult.UserCancelled
                override suspend fun acknowledgePurchase(purchaseToken: String) = true
            },
            persistence = InMemoryStorePersistence(),
            clockProvider = object : AndroidClockProvider {
                override fun deviceEpochSeconds() = 1_796_119_200L
                override fun uptimeSeconds() = 100L
                override fun bootId() = "b1"
            },
            serverTimeFetcher = object : ServerTimeFetcher {
                override suspend fun fetchServerEpochSeconds(): Long? = null
            },
            scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined),
            paywallEnabledProvider = { true }
        )
        repo.setDebugForceState(forcedState)
        return FullAccessGate(repo) to repo
    }

    @Test
    fun expiredAndNotStartedBlockEveryWriteAndOpenPaywall() {
        for (state in listOf(AccessState.Expired, AccessState.NotStarted)) {
            val (gate, _) = makeGate(state)
            var wrote = false
            val ok = gate.guardWrite { wrote = true }
            assertFalse("Expected blocked in $state", ok)
            assertFalse("Must not execute write closure in $state", wrote)
            assertEquals(PaywallContext.WRITE_ATTEMPT, gate.presentedPaywall.value)

            gate.dismissPaywall()
            assertNull(gate.presentedPaywall.value)
            assertFalse(gate.allowWriteOrPrompt())
            assertEquals(PaywallContext.WRITE_ATTEMPT, gate.presentedPaywall.value)
        }
    }

    @Test
    fun trialFullAndDemoAllowWritesWithoutOpeningPaywall() {
        val states = listOf(
            AccessState.Full(FullAccessReason.DEMO),
            AccessState.Full(FullAccessReason.PURCHASED),
            AccessState.Full(FullAccessReason.OTHER_PLATFORM),
            AccessState.Trial(endsAtEpochSeconds = 1_797_000_000L, remainingSeconds = 5 * 86400L),
            AccessState.Loading
        )
        for (state in states) {
            val (gate, _) = makeGate(state)
            var wrote = false
            assertTrue("Expected allowed in $state", gate.guardWrite { wrote = true })
            assertTrue(wrote)
            assertNull(gate.presentedPaywall.value)
        }
    }
}
