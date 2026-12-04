package com.bucktrail.android.banknotif.engine

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.longOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.ZoneId
import kotlin.random.Random

class BankNotificationEngineTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun loadProfiles(): List<BankProfile> {
        val f = listOf(
            File("src/main/assets/bank-profiles-v1.json"),
            File("app/src/main/assets/bank-profiles-v1.json")
        ).first { it.exists() }
        return BankProfilesLoader.parseJson(f.readText())
    }

    private fun loadResource(name: String): String =
        requireNotNull(javaClass.classLoader?.getResource(name)) { "Missing $name" }.readText()

    @Test
    fun allSharedVectorsPassAndRespectPerformanceLimit() {
        val profiles = loadProfiles()
        val root = json.parseToJsonElement(loadResource("bank-notification-vectors-v1.json")).jsonObject
        val cases = root["cases"]!!.jsonArray
        assertTrue("Expected >= 140 vectors, got ${cases.size}", cases.size >= 140)

        for (el in cases) {
            val c = el.jsonObject
            val id = c["id"]!!.jsonPrimitive.content
            val env = NotificationEnvelope(
                channel = NotificationChannel.fromWire(c["channel"]!!.jsonPrimitive.content),
                sourceId = c["sourceId"]!!.jsonPrimitive.content,
                sourceLabel = c["sourceLabel"]!!.jsonPrimitive.content,
                title = c["title"]!!.jsonPrimitive.content,
                subtitle = c["subtitle"]!!.jsonPrimitive.content,
                body = c["body"]!!.jsonPrimitive.content,
                postedAtEpochSeconds = c["postedAt"]!!.jsonPrimitive.long
            )
            val t0 = System.nanoTime()
            val res = BankNotificationEngine.parse(
                envelope = env,
                profiles = profiles,
                appCurrency = c["appCurrency"]!!.jsonPrimitive.content,
                zone = ZoneId.of("UTC")
            )
            val elapsedMs = (System.nanoTime() - t0) / 1_000_000.0
            assertTrue("$id took ${elapsedMs}ms (>50ms)", elapsedMs < 50.0)

            assertEquals("$id outcome", c["expectedOutcome"]!!.jsonPrimitive.content, res.outcome.wireName)
            c["expectedAmountCents"]?.jsonPrimitive?.longOrNull?.let {
                assertEquals("$id cents", it, res.amount?.cents)
            }
            if (c["expectedNoAmount"]?.jsonPrimitive?.boolean == true) {
                assertEquals("$id amount should be unresolved", null, res.amount)
            }
            c["expectedCurrency"]?.jsonPrimitive?.content?.let {
                assertEquals("$id currency", it, res.amount?.currency)
            }
            c["expectedDirection"]?.jsonPrimitive?.content?.let {
                assertEquals("$id direction", it, res.direction.wireName)
            }
            c["expectedKind"]?.jsonPrimitive?.content?.let {
                assertEquals("$id kind", it, res.kind.wireName)
            }
            if (c.containsKey("expectedLast4")) {
                val exp = c["expectedLast4"]?.jsonPrimitive?.content?.takeIf { it != "null" }
                assertEquals("$id last4", exp, res.last4)
            }
            if (c["expectedNoLast4"]?.jsonPrimitive?.boolean == true) {
                assertEquals("$id instrument should be unresolved", null, res.last4)
            }
            c["expectedAbsentText"]?.jsonPrimitive?.content?.let { absent ->
                assertTrue("$id sensitive text must be redacted",
                    listOfNotNull(res.rawMerchant, res.cleanedMerchant, res.displayName, res.maskedTextForTeach)
                        .none { it.contains(absent) })
            }
            if (c.containsKey("expectedProfileId")) {
                val exp = c["expectedProfileId"]?.jsonPrimitive?.content?.takeIf { it != "null" }
                assertEquals("$id profileId", exp, res.matchedProfileId)
            }
            c["expectedPreauth"]?.jsonPrimitive?.boolean?.let {
                assertEquals("$id preauth", it, res.preauthSuspect)
            }
            c["expectedDisplayName"]?.jsonPrimitive?.content?.let {
                assertEquals("$id displayName", it, res.displayName)
            }
            c["expectedMerchantContains"]?.jsonPrimitive?.content?.let { sub ->
                assertTrue(
                    "$id expected merchant to contain '$sub', got '${res.cleanedMerchant}'",
                    res.cleanedMerchant?.contains(sub, ignoreCase = true) == true
                )
            }
        }
    }

    @Test
    fun corpusSamplesPassAndEveryProfileReferencesRealCorpusSample() {
        val profiles = loadProfiles()
        val corpus = json.parseToJsonElement(loadResource("bank-notification-corpus-v1.json")).jsonObject
        val samples = corpus["samples"]!!.jsonArray
        val sampleIds = samples.map { it.jsonObject["id"]!!.jsonPrimitive.content }.toSet()

        // §7.6: ogni profilo deve avere almeno un campione reale nel corpus
        assertTrue(profiles.isNotEmpty())
        for (p in profiles) {
            assertTrue("Profile ${p.id} must reference real samples", p.samples.isNotEmpty())
            for (sid in p.samples) {
                assertTrue("Profile ${p.id} references unknown sample $sid", sid in sampleIds)
            }
        }

        for (el in samples) {
            val s = el.jsonObject
            val id = s["id"]!!.jsonPrimitive.content
            val env = NotificationEnvelope(
                channel = NotificationChannel.fromWire(s["channel"]!!.jsonPrimitive.content),
                sourceId = s["sourceId"]!!.jsonPrimitive.content,
                sourceLabel = s["sourceLabel"]!!.jsonPrimitive.content,
                title = s["title"]!!.jsonPrimitive.content,
                subtitle = s["subtitle"]!!.jsonPrimitive.content,
                body = s["body"]!!.jsonPrimitive.content,
                postedAtEpochSeconds = s["postedAtEpochSeconds"]!!.jsonPrimitive.long
            )
            val exp = s["expected"]!!.jsonObject
            val res = BankNotificationEngine.parse(env, profiles = profiles, zone = ZoneId.of("UTC"))
            assertEquals("$id outcome", exp["outcome"]!!.jsonPrimitive.content, res.outcome.wireName)
            assertEquals("$id cents", exp["amountCents"]!!.jsonPrimitive.long, res.amount?.cents)
            assertEquals("$id direction", exp["direction"]!!.jsonPrimitive.content, res.direction.wireName)
            exp["profileId"]?.jsonPrimitive?.content?.let {
                assertEquals("$id profileId", it, res.matchedProfileId)
            }
            exp["last4"]?.jsonPrimitive?.content?.let {
                assertEquals("$id last4", it, res.last4)
            }
        }
    }

    @Test
    fun fingerprintSha256MatchesCrossPlatformVector() {
        val root = json.parseToJsonElement(loadResource("bank-notification-vectors-v1.json")).jsonObject
        val fp = root["fingerprintParity"]!!.jsonObject
        val computed = Fingerprint.compute(
            channel = NotificationChannel.fromWire(fp["channel"]!!.jsonPrimitive.content),
            sourceId = fp["sourceId"]!!.jsonPrimitive.content,
            direction = MovementDirection.entries.first { it.wireName == fp["direction"]!!.jsonPrimitive.content },
            amountCents = fp["amountCents"]!!.jsonPrimitive.long,
            currency = fp["currency"]!!.jsonPrimitive.content,
            last4 = fp["last4"]!!.jsonPrimitive.content,
            normalizedMerchant = fp["normalizedMerchant"]!!.jsonPrimitive.content,
            eventAtEpochSeconds = fp["eventAtEpochSeconds"]!!.jsonPrimitive.long
        )
        assertEquals(fp["expectedSha256"]!!.jsonPrimitive.content, computed)
    }

    @Test
    fun s83nMerchantMemoryAppliesCustomNameAndCategory() {
        val memory = listOf(
            MerchantMemoryRule(
                merchantKey = "bar nnao mm",
                rawExample = "Bar Nnao Mm",
                customName = "Bar",
                categoryName = "Caffè & Bar",
                updatedAtEpochSeconds = 1_796_047_500L
            )
        )
        val env = NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = "com.unicredit",
            sourceLabel = "UniCredit",
            title = "Pagamento carta",
            subtitle = "",
            body = "Pagamento di 3,50 € presso BAR NNAO MM",
            postedAtEpochSeconds = 1_796_047_600L
        )
        val res = BankNotificationEngine.parse(env, merchantMemory = memory)
        assertEquals(ParseOutcome.DRAFT, res.outcome)
        assertEquals("Bar", res.displayName)
        assertEquals("Bar", res.memoryAppliedName)
        assertEquals("Caffè & Bar", res.memoryAppliedCategory)
    }

    @Test
    fun duplicatePlannerDetectsCrossSourceAndExistingTransactionMatches() {
        val a = DraftSnapshotForDedup("d1", "com.unicredit", NotificationChannel.ANDROID_NOTIFICATION, MovementDirection.OUT, 1250L, "EUR", "2813", 1_796_047_500L)
        val b = DraftSnapshotForDedup("d2", "wallet", NotificationChannel.IOS_WALLET, MovementDirection.OUT, 1250L, "EUR", "2813", 1_796_047_500L + 3 * 3600L)
        assertEquals("d1", BankNotificationEngine.findCrossSourceDuplicate(b, listOf(a)))

        val existing = ExistingTxForDedup("tx1", "Esselunga", MovementDirection.OUT, 4280L, "acc1", 1_796_047_500L - 86_400L, isDone = true, isTransfer = false)
        val matches = BankNotificationEngine.findExistingTransactionMatches(
            MovementDirection.OUT, 4280L, 1_796_047_500L, "acc1", "Esselunga Milano", listOf(existing)
        )
        assertEquals(1, matches.size)
        assertEquals("tx1", matches.first().id)
    }

    @Test
    fun deterministicFuzzRunsUnder50MsPerMessageWithoutCrashing() {
        val rng = Random(42)
        val alphabet = "abcde0123456789€$.,+- \n\t\u00a0*•OTPpagamento"
        for (i in 0 until 200) {
            val len = rng.nextInt(0, 3500)
            val body = buildString(len) {
                repeat(len) { append(alphabet[rng.nextInt(alphabet.length)]) }
            }
            val env = NotificationEnvelope(
                NotificationChannel.ANDROID_NOTIFICATION, "fuzz", "Fuzz", "T$i", "", body, 1_796_047_500L
            )
            val t0 = System.nanoTime()
            val res = BankNotificationEngine.parse(env)
            val ms = (System.nanoTime() - t0) / 1_000_000.0
            assertNotNull(res.outcome)
            assertTrue("Fuzz #$i took ${ms}ms", ms < 50.0)
        }
    }
}
