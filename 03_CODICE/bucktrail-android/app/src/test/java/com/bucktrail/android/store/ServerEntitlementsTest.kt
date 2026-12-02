package com.bucktrail.android.store

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ServerEntitlementsTest {
    @Test
    fun applePurchaseOnServerUnlocksAndroidAsOtherPlatform() = runBlocking {
        val client = ServerEntitlementsClient(
            baseUrl = "https://example.supabase.co",
            anonKey = "anon",
            transport = object : StoreHttpTransport {
                override suspend fun send(
                    method: String,
                    url: String,
                    headers: Map<String, String>,
                    body: String?
                ): Pair<Int, String> = when {
                    url.endsWith("/rest/v1/mt_entitlements?select=*") ->
                        200 to """[{"user_id":"u1","trial_started_at":"2026-12-01T10:00:00Z","purchase_store":"apple","revoked_at":null}]"""
                    url.endsWith("/rest/v1/rpc/report_trial_start") ->
                        200 to """"2026-12-01T10:00:00Z""""
                    else -> 404 to "{}"
                }
            }
        )

        val remote = client.fetchServerEntitlement("jwt-u1")!!
        assertEquals(ServerGrantState.OTHER_PLATFORM, remote.grantState)
        assertEquals(1_796_119_200L, remote.trialStartedAtEpochSeconds)

        val reported = client.reportTrialStart(1_796_200_000L, "jwt-u1")
        assertEquals(1_796_119_200L, reported)
    }

    @Test
    fun verifyGooglePurchaseQueuesOn502FlushesAndHandles409() = runBlocking {
        var nextStatus = 502
        val client = ServerEntitlementsClient(
            baseUrl = "https://example.supabase.co",
            anonKey = "anon",
            transport = object : StoreHttpTransport {
                override suspend fun send(
                    method: String,
                    url: String,
                    headers: Map<String, String>,
                    body: String?
                ): Pair<Int, String> = nextStatus to """{"state":"full"}"""
            }
        )
        val purchase = VerifiedGooglePurchase("bucktrail.full", "tok-123", "GPA.123")

        assertEquals(VerifyPurchaseResult.RetryableError, client.verifyGooglePurchase(purchase, "jwt-1"))
        assertTrue(client.hasPendingVerification)

        nextStatus = 200
        assertEquals(VerifyPurchaseResult.Verified, client.flushPendingVerificationIfNeeded("jwt-1"))
        assertFalse(client.hasPendingVerification)

        nextStatus = 409
        assertEquals(VerifyPurchaseResult.AlreadyLinked, client.verifyGooglePurchase(purchase, "jwt-2"))
        assertFalse(client.hasPendingVerification)
    }
}
