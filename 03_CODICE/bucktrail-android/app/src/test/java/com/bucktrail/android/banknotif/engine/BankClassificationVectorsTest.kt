package com.bucktrail.android.banknotif.engine

import com.bucktrail.android.banknotif.BankAccountIdentity
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** S-83f1 · Classificazione ed estrazione (§25–§26, casi §32): stessi vettori di iOS. */
class BankClassificationVectorsTest {
    private fun file(vararg candidates: String): File =
        candidates.map(::File).firstOrNull { it.exists() } ?: error("Missing ${candidates.first()}")

    private val lexiconFile = file("src/main/assets/bank-lexicon-v1.json", "app/src/main/assets/bank-lexicon-v1.json")
    private val vectorsFile = file(
        "src/test/resources/bank-classification-vectors-v1.json", "app/src/test/resources/bank-classification-vectors-v1.json"
    )
    private val lexicon = BankLexicon.parseJson(lexiconFile.readText())

    private fun envelope(sourceId: String, title: String, body: String, channel: String = "androidNotification",
                         label: String = "Banca", postedAt: Long = 1_796_047_500L) =
        NotificationEnvelope(NotificationChannel.fromWire(channel), sourceId, label, title, "", body, postedAt)

    private fun JsonObject.str(k: String) = this[k]?.jsonPrimitive?.content
    private fun JsonObject.long(k: String) = this[k]?.jsonPrimitive?.longOrNull
    private fun JsonObject.bool(k: String) = this[k]?.jsonPrimitive?.booleanOrNull

    @Test
    fun sharedCases() {
        val profiles = BankProfilesLoader.parseJson(file(
            "src/main/assets/bank-profiles-v1.json", "app/src/main/assets/bank-profiles-v1.json",
        ).readText())
        assertTrue(profiles.isNotEmpty())
        checkSharedCases(emptyList())
        checkSharedCases(profiles)
    }

    private fun checkSharedCases(profiles: List<BankProfile>) {
        val cases = Json.parseToJsonElement(vectorsFile.readText()).jsonObject["cases"]!!.jsonArray
        assertEquals(38, cases.size)
        for (el in cases) {
            val c = el.jsonObject
            val id = c.str("id")!!
            val ignored = c["ignoredFrom"]?.jsonObject?.let {
                BankNotificationClassifier.ignoreSignature(envelope(it.str("sourceId")!!, it.str("title")!!, it.str("body")!!))
            }
            val notification = NotificationEnvelope(
                NotificationChannel.fromWire(c.str("channel")!!), c.str("sourceId")!!, c.str("sourceLabel")!!,
                c.str("title")!!, c.str("subtitle")!!, c.str("body")!!, c.long("postedAt")!!,
            )
            val res = BankNotificationEngine.parse(
                envelope = notification,
                profiles = profiles,
                appCurrency = c.str("appCurrency")!!,
                ignoredSignatures = setOfNotNull(ignored),
                lexicon = lexicon,
            )
            val e = c["expected"]!!.jsonObject
            assertEquals("$id classe", e.str("class"), res.messageClass.wireName)
            e.str("notClass")?.let { assertNotEquals(id, it, res.messageClass.wireName) }
            e.str("outcome")?.let { assertEquals("$id esito", it, res.outcome.wireName) }
            e.str("direction")?.let { assertEquals("$id verso", it, res.direction.wireName) }
            e.str("kind")?.let { assertEquals("$id tipo", it, res.kind.wireName) }
            e.long("amountCents")?.let { assertEquals("$id importo", it, res.amount?.cents) }
            e.str("currency")?.let { assertEquals(id, it, res.amount?.currency) }
            if (e.bool("noAmount") == true) assertNull("$id importo inatteso", res.amount)
            e.bool("amountAmbiguous")?.let { assertEquals("$id ambiguità", it, res.amountAmbiguous) }
            e.bool("isAmountUpdate")?.let { assertEquals("$id aggiornamento", it, res.isAmountUpdate) }
            e.bool("awaitsSettlement")?.let { assertEquals("$id attesa", it, res.awaitsSettlement) }
            e.str("last4")?.let { assertEquals("$id identificativo", it, res.last4) }
            e.str("displayName")?.let { assertEquals("$id titolo", it, res.displayName) }
            e.str("counterpartyRole")?.let { assertEquals("$id ruolo", it, res.counterpartyRole?.wireName) }
            e.str("rawMerchantContains")?.let { assertTrue("$id grezzo", res.rawMerchant?.contains(it) == true) }
            e.long("eventAt")?.let { assertEquals("$id ora", it, res.eventAtEpochSeconds) }
            e.bool("suggestsInternalTransfer")?.let { assertEquals("$id suggerimento di giroconto", it, res.suggestsInternalTransfer) }
            e["ownIdentifiers"]?.jsonArray?.let { expected ->
                val evidence = BankAccountIdentity.capture(notification, res.kind.wireName, res.direction.wireName, false)
                assertEquals("$id identificativi propri", expected.map { it.jsonPrimitive.content }.sorted(),
                    evidence.localIdentifiers.map { it.suffix }.sorted())
            }
            if (res.messageClass == MessageClass.SECURITY) assertNull("$id segnatura", res.ignoreSignature)
        }
    }

    @Test
    fun lexiconEntriesHaveVectors() {
        val root = Json.parseToJsonElement(lexiconFile.readText()).jsonObject
        val classes = root["classes"]!!.jsonObject
        val expectedClass = mapOf(
            "security" to "security", "declined" to "declined", "request" to "request", "reminder" to "reminder",
            "balanceStrong" to "balance", "balanceWeak" to "balance", "document" to "document",
            "marketingStrong" to "marketing", "marketingWeak" to "marketing", "status" to "status", "internal" to "internal",
            "movementIn" to "movement", "movementOut" to "movement", "fee" to "movement", "interest" to "movement",
        )
        assertEquals(expectedClass.keys, classes.keys)
        for ((name, entries) in classes) {
            assertTrue("$name vuota", entries.jsonArray.isNotEmpty())
            for (entry in entries.jsonArray.map { it.jsonObject }) {
                val term = entry.str("t")!!
                val sample = entry.str("s")!!
                val folded = TextNormalizer.foldForMatch(TextNormalizer.normalizeWorkingText("", "", sample))
                assertTrue("$name/$term: esempio senza termine", folded.contains(TextNormalizer.foldForMatch(term)))
                val res = BankNotificationEngine.parse(envelope("lessico", "", sample), lexicon = lexicon)
                val ok = res.messageClass.wireName == expectedClass[name] ||
                    (name == "document" && res.messageClass == MessageClass.UNKNOWN)
                assertTrue("$name/$term: classe ${res.messageClass.wireName}", ok)
                when (name) {
                    "movementIn" -> assertEquals("$term verso", MovementDirection.IN, res.direction)
                    "movementOut" -> assertEquals("$term verso", MovementDirection.OUT, res.direction)
                    "fee" -> assertTrue("$term ${res.kind}", res.kind == MovementKind.FEE && res.direction == MovementDirection.OUT)
                    "interest" -> assertTrue("$term ${res.kind}", res.kind == MovementKind.INTEREST && res.direction == MovementDirection.IN)
                }
                entry.str("k")?.let { assertEquals("$term tipo", it, res.kind.wireName) }
            }
        }
        for (entry in root["amountRoles"]!!.jsonObject["charged"]!!.jsonArray.map { it.jsonObject }) {
            val res = BankNotificationEngine.parse(envelope("lessico", "", entry.str("s")!!), lexicon = lexicon)
            assertEquals("charged/${entry.str("t")}", entry.long("cents"), res.amount?.cents)
            assertEquals("charged/${entry.str("t")}", entry.str("currency"), res.amount?.currency)
        }
    }

    @Test
    fun ignoreSignature() {
        val a = BankNotificationClassifier.ignoreSignature(envelope("Revolut", "Novità", "Ciao MARIO: 3 offerte"))
        val b = BankNotificationClassifier.ignoreSignature(envelope("revolut", "Novità", "Ciao LUIGI: 12 offerte"))
        val other = BankNotificationClassifier.ignoreSignature(envelope("n26", "Novità", "Ciao MARIO: 3 offerte"))
        assertNotNull(a)
        assertEquals(a, b)
        assertNotEquals(a, other)
        val otp = BankNotificationEngine.parse(
            envelope("revolut", "", "Codice OTP 123456"),
            ignoredSignatures = setOf(BankNotificationClassifier.ignoreSignature(envelope("revolut", "", "Codice OTP 999999"))!!),
            lexicon = lexicon,
        )
        assertEquals(MessageClass.SECURITY, otp.messageClass)
        assertEquals(ParseOutcome.DROP, otp.outcome)
        assertNull(otp.ignoreSignature)
    }

    @Test
    fun filesIdenticalWithIos() {
        val iosLexicon = file(
            "../../../MoneyTracker/BankNotifications/Engine/bank-lexicon-v1.json",
            "../../MoneyTracker/BankNotifications/Engine/bank-lexicon-v1.json",
        )
        val iosVectors = file(
            "../../../MoneyTrackerTests/Fixtures/bank-classification-vectors-v1.json",
            "../../MoneyTrackerTests/Fixtures/bank-classification-vectors-v1.json",
        )
        assertArrayEquals(iosLexicon.readBytes(), lexiconFile.readBytes())
        assertArrayEquals(iosVectors.readBytes(), vectorsFile.readBytes())
    }
}
