package com.bucktrail.android.store

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.longOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StorePolicyTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun loadFixture() = json.parseToJsonElement(
        requireNotNull(javaClass.classLoader?.getResource("store-vectors.json")) {
            "Missing store-vectors.json test resource"
        }.readText()
    ).jsonObject

    private fun parseStorePurchase(raw: String): StorePurchaseState = when (raw) {
        "none" -> StorePurchaseState.NONE
        "owned" -> StorePurchaseState.OWNED
        "revoked" -> StorePurchaseState.REVOKED
        "pending" -> StorePurchaseState.PENDING
        "unknown" -> StorePurchaseState.UNKNOWN
        else -> error("Unknown storePurchase: $raw")
    }

    private fun parseServerGrant(raw: String): ServerGrantState = when (raw) {
        "none" -> ServerGrantState.NONE
        "otherPlatform" -> ServerGrantState.OTHER_PLATFORM
        "grant" -> ServerGrantState.GRANT
        "revoked" -> ServerGrantState.REVOKED
        else -> error("Unknown serverGrant: $raw")
    }

    private fun formatReason(reason: FullAccessReason): String = when (reason) {
        FullAccessReason.DEMO -> "demo"
        FullAccessReason.PURCHASED -> "purchased"
        FullAccessReason.CACHED -> "cached"
        FullAccessReason.OTHER_PLATFORM -> "otherPlatform"
        FullAccessReason.GRANT -> "grant"
    }

    private fun formatDisplay(d: TrialRemainingDisplay): String = when (d) {
        TrialRemainingDisplay.LessThanOneDay -> "lessThanOneDay"
        is TrialRemainingDisplay.Days -> "days:${d.count}"
    }

    @Test
    fun policyVectorsMatchSpec() {
        val cases = loadFixture()["policy"]!!.jsonArray
        assertTrue(cases.size >= 18)

        for (el in cases) {
            val c = el.jsonObject
            val id = c["id"]!!.jsonPrimitive.content
            val eval = EntitlementPolicy.evaluate(
                EntitlementInputs(
                    isDemo = c["isDemo"]!!.jsonPrimitive.boolean,
                    storePurchase = parseStorePurchase(c["storePurchase"]!!.jsonPrimitive.content),
                    cachedPurchase = c["cachedPurchase"]!!.jsonPrimitive.boolean,
                    serverGrant = parseServerGrant(c["serverGrant"]!!.jsonPrimitive.content),
                    knownTrialStartsEpochSeconds = c["trialStarts"]!!.jsonArray.map { it.jsonPrimitive.long },
                    nowEpochSeconds = c["now"]!!.jsonPrimitive.long
                )
            )
            assertEquals("$id: pending", c["expectedPending"]!!.jsonPrimitive.boolean, eval.purchasePending)
            assertEquals("$id: updateCache", c["expectedUpdateCache"]!!.jsonPrimitive.boolean, eval.shouldUpdateCachedPurchase)
            assertEquals("$id: clearCache", c["expectedClearCache"]!!.jsonPrimitive.boolean, eval.shouldClearCachedPurchase)

            val expState = c["expectedState"]!!.jsonPrimitive.content
            when (val s = eval.state) {
                is AccessState.Full -> {
                    assertEquals("$id: state", "full", expState)
                    assertEquals("$id: reason", c["expectedReason"]!!.jsonPrimitive.content, formatReason(s.reason))
                }
                is AccessState.Trial -> {
                    assertEquals("$id: state", "trial", expState)
                    c["expectedRemainingSeconds"]?.jsonPrimitive?.longOrNull?.let {
                        assertEquals("$id: remaining", it, s.remainingSeconds)
                    }
                    c["expectedRemainingDisplay"]?.jsonPrimitive?.content?.let {
                        assertEquals("$id: display", it, formatDisplay(EntitlementPolicy.remainingDisplay(s.remainingSeconds)))
                    }
                }
                AccessState.NotStarted -> assertEquals("$id: state", "notStarted", expState)
                AccessState.Expired -> assertEquals("$id: state", "expired", expState)
                AccessState.Loading -> error("$id: evaluate must not return Loading")
            }
        }
    }

    @Test
    fun remainingDisplayAndHomeBannerVectors() {
        val cases = loadFixture()["remainingDisplay"]!!.jsonArray
        for (el in cases) {
            val c = el.jsonObject
            val id = c["id"]!!.jsonPrimitive.content
            val rem = c["remainingSeconds"]!!.jsonPrimitive.long
            assertEquals(id, c["expected"]!!.jsonPrimitive.content, formatDisplay(EntitlementPolicy.remainingDisplay(rem)))
            assertEquals("$id: banner", c["showHomeBanner"]!!.jsonPrimitive.boolean, EntitlementPolicy.shouldShowHomeTrialBanner(rem))
        }
    }

    @Test
    fun trustedClockVectorsMatchSpec() {
        val cases = loadFixture()["trustedClock"]!!.jsonArray
        for (el in cases) {
            val c = el.jsonObject
            val id = c["id"]!!.jsonPrimitive.content
            val action = c["action"]?.jsonPrimitive?.content ?: "now"
            val uptime = c["uptime"]!!.jsonPrimitive.long
            val bootId = c["bootId"]!!.jsonPrimitive.content
            when (action) {
                "now" -> {
                    val s = c["state"]!!.jsonObject
                    val state = TrustedClockState(
                        hwmEpochSeconds = s["hwm"]?.jsonPrimitive?.longOrNull,
                        offsetSeconds = s["offset"]?.jsonPrimitive?.longOrNull,
                        offsetUpdatedAtEpochSeconds = s["offsetUpdatedAt"]?.jsonPrimitive?.longOrNull,
                        uptimeAtHwmSeconds = s["uptimeAtHwm"]?.jsonPrimitive?.longOrNull,
                        bootId = s["bootId"]?.jsonPrimitive?.content
                    )
                    val reading = TrustedClock.now(state, c["device"]!!.jsonPrimitive.long, uptime, bootId)
                    assertEquals("$id: now", c["expectedNow"]!!.jsonPrimitive.long, reading.nowEpochSeconds)
                    assertEquals("$id: hwm", c["expectedHwm"]!!.jsonPrimitive.long, reading.updatedState.hwmEpochSeconds)
                }
                "applyServer" -> {
                    val s = c["state"]!!.jsonObject
                    val state = TrustedClockState(
                        hwmEpochSeconds = s["hwm"]?.jsonPrimitive?.longOrNull,
                        uptimeAtHwmSeconds = s["uptimeAtHwm"]?.jsonPrimitive?.longOrNull,
                        bootId = s["bootId"]?.jsonPrimitive?.content
                    )
                    val updated = TrustedClock.applyServerTime(state, c["server"]!!.jsonPrimitive.long, c["device"]!!.jsonPrimitive.long, uptime, bootId)
                    assertEquals("$id: offset", c["expectedOffset"]!!.jsonPrimitive.long, updated.offsetSeconds)
                    assertEquals("$id: hwm", c["expectedHwm"]!!.jsonPrimitive.long, updated.hwmEpochSeconds)
                }
                "reconcile" -> {
                    val a = c["anchor"]!!.jsonObject
                    val anchor = LocalTrialAnchor(
                        startEpochSeconds = a["start"]!!.jsonPrimitive.long,
                        verified = a["verified"]!!.jsonPrimitive.boolean,
                        uptimeAtStartSeconds = a["uptimeAtStart"]!!.jsonPrimitive.long,
                        bootId = a["bootId"]!!.jsonPrimitive.content
                    )
                    val rec = TrustedClock.reconcileLocalTrialAnchor(anchor, c["server"]!!.jsonPrimitive.long, uptime, bootId)
                    assertEquals("$id: start", c["expectedStart"]!!.jsonPrimitive.long, rec.startEpochSeconds)
                    assertEquals("$id: verified", c["expectedVerified"]!!.jsonPrimitive.boolean, rec.verified)
                }
            }
        }
    }

    @Test
    fun sha256AndHttpDateVectors() {
        val fx = loadFixture()
        for (el in fx["sha256"]!!.jsonArray) {
            val c = el.jsonObject
            assertEquals(c["id"]!!.jsonPrimitive.content, c["expected"]!!.jsonPrimitive.content, EntitlementPolicy.sha256Hex(c["input"]!!.jsonPrimitive.content))
        }
        for (el in fx["httpDate"]!!.jsonArray) {
            val c = el.jsonObject
            val expected = c["expected"]?.jsonPrimitive?.longOrNull
            assertEquals(c["id"]!!.jsonPrimitive.content, expected, TrustedClock.parseHttpDate(c["header"]!!.jsonPrimitive.content))
        }
    }

    @Test
    fun storeConfigPlaceholdersAreSafe() {
        assertEquals("bucktrail.full", StoreConfig.FULL_PRODUCT_ID)
        assertTrue(StoreConfig.isPaywallEnabled) // Debug build
        assertFalse(StoreConfig.isPlayLicenseKeyConfigured)
    }
}
