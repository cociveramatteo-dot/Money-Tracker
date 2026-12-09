package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.BankProfilesLoader
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.ui.findTransactionMatch
import com.bucktrail.android.data.TransactionEntity
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

class BankInboxLimitsAndDupTest {
    private fun profiles() = BankProfilesLoader.parseJson(
        listOf(File("src/main/assets/bank-profiles-v1.json"), File("app/src/main/assets/bank-profiles-v1.json"))
            .first { it.exists() }.readText()
    )

    private fun newStore(): BankInboxStore =
        BankInboxStore(File(createTempDirectory("bank-limits").toFile(), "bank-inbox-v1.json")) { profiles() }

    private fun env(cents: Int, at: Long, src: String = "com.unicredit") = NotificationEnvelope(
        channel = NotificationChannel.ANDROID_NOTIFICATION,
        sourceId = src, sourceLabel = "UniCredit", title = "Pagamento carta", subtitle = "",
        body = "Pagamento di ${cents / 100},${"%02d".format(cents % 100)} € presso NEGOZIO$cents",
        postedAtEpochSeconds = at
    )

    @Test
    fun hourlyLimitIgnoresExtraNotificationsAndCountsThem(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        for (i in 1..35) store.ingest(env(100 + i * 100, t0 + i), nowEpochSeconds = t0 + i, allowGenericSources = true)
        assertEquals(BankInboxStore.MAX_PER_HOUR, store.state.value.drafts.size)
        assertEquals(5, store.state.value.sourceHealth.first().ignored)
        // un'altra fonte non è toccata
        assertNotNull(store.ingest(env(777, t0 + 40, src = "com.altra"), nowEpochSeconds = t0 + 40, allowGenericSources = true))
        // dopo un'ora si riparte
        assertNotNull(store.ingest(env(999, t0 + 4_000), nowEpochSeconds = t0 + 4_000, allowGenericSources = true))
    }

    @Test
    fun dailyLimitIs200PerSource(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        var accepted = 0
        for (i in 0 until 210) {
            // 25 per ora: sotto il limite orario, sopra quello giornaliero dopo 8 ore
            val now = t0 + (i / 25) * 3_700L + (i % 25)
            store.ingest(env(100 + i * 100, now), nowEpochSeconds = now, allowGenericSources = true)
            accepted = store.state.value.drafts.size
        }
        assertEquals(BankInboxStore.MAX_PER_DAY, accepted)
        assertEquals(10, store.state.value.sourceHealth.first().ignored)
    }

    @Test
    fun pendingDraftsExpireAfter60Days(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        store.ingest(env(450, t0), nowEpochSeconds = t0, allowGenericSources = true)
        store.ingest(env(550, t0 + 61L * 86_400L), nowEpochSeconds = t0 + 61L * 86_400L, allowGenericSources = true)
        assertEquals(1, store.state.value.drafts.size)
        assertEquals(550L, store.state.value.drafts.first().amountCents)
    }

    @Test
    fun transactionMatchAndDismissFlagPersist(): Unit = runBlocking {
        val dir = createTempDirectory("bank-match").toFile()
        val file = File(dir, "bank-inbox-v1.json")
        val store = BankInboxStore(file) { profiles() }
        val t0 = 1_796_047_500L
        val d = store.ingest(env(450, t0), nowEpochSeconds = t0, allowGenericSources = true)!!
        val tx = TransactionEntity(id = "tx-1", name = "Bar", amountCents = 450L, type = "Uscita", date = (t0 + 3_600L) * 1000L)
        val far = tx.copy(id = "tx-2", date = (t0 + 10L * 86_400L) * 1000L)
        val other = tx.copy(id = "tx-3", amountCents = 451L)
        assertEquals("tx-1", findTransactionMatch(d, listOf(far, other, tx))?.id)
        assertNull(findTransactionMatch(d, listOf(far, other)))
        assertNull(findTransactionMatch(d, listOf(tx.copy(type = "Entrata"))))

        store.dismissTransactionMatch(d.id)
        val reloaded = BankInboxStore(file) { profiles() }
        assertTrue(reloaded.state.value.drafts.first().txMatchDismissed)

        // «È questo»: la bozza si chiude collegata al movimento
        store.markConfirmed(d.id, "tx-1")
        assertEquals("tx-1", store.state.value.drafts.first().linkedTransactionId)
        assertTrue(store.state.value.activeDrafts.isEmpty())
    }

    @Test
    fun hourlyAndDailyLimitsPersistAcrossStoreRestart(): Unit = runBlocking {
        val dir = createTempDirectory("bank-limits-persist").toFile()
        val file = File(dir, "bank-inbox-v1.json")
        val t0 = 1_796_047_500L

        val store1 = BankInboxStore(file) { profiles() }
        for (i in 1..BankInboxStore.MAX_PER_HOUR) {
            assertNotNull(store1.ingest(env(100 + i * 100, t0 + i), nowEpochSeconds = t0 + i, allowGenericSources = true))
        }

        // Simula riavvio app: nuova istanza sullo stesso file -> 31ª nella stessa ora deve essere rifiutata
        val store2 = BankInboxStore(file) { profiles() }
        assertNull(store2.ingest(env(99_900, t0 + 100), nowEpochSeconds = t0 + 100, allowGenericSources = true))
        assertEquals(1, store2.state.value.sourceHealth.first { it.sourceId == "com.unicredit" }.ignored)
        // Case-insensitive sul sourceId
        assertNull(store2.ingest(env(99_800, t0 + 101, src = "COM.UNICREDIT"), nowEpochSeconds = t0 + 101, allowGenericSources = true))

        // Dopo un'ora riprende e porta al limite giornaliero di 200, poi riavvia e verifica blocco a 201
        var totalAccepted = BankInboxStore.MAX_PER_HOUR
        var hourSlot = 1
        while (totalAccepted < BankInboxStore.MAX_PER_DAY) {
            val base = t0 + hourSlot * 3_700L
            val chunk = minOf(25, BankInboxStore.MAX_PER_DAY - totalAccepted)
            for (j in 0 until chunk) {
                val at = base + j
                assertNotNull(store2.ingest(env(50_000 + hourSlot * 1000 + j * 10, at), nowEpochSeconds = at, allowGenericSources = true))
                totalAccepted++
            }
            hourSlot++
        }
        val store3 = BankInboxStore(file) { profiles() }
        val laterSameDay = t0 + hourSlot * 3_700L
        assertNull(store3.ingest(env(88_888, laterSameDay), nowEpochSeconds = laterSameDay, allowGenericSources = true))

        // clearAll azzera anche i contatori persistiti
        store3.clearAll()
        val store4 = BankInboxStore(file) { profiles() }
        assertTrue(store4.state.value.acceptedBySource.isEmpty())
        assertNotNull(store4.ingest(env(77_777, laterSameDay + 1), nowEpochSeconds = laterSameDay + 1, allowGenericSources = true))

        dir.deleteRecursively()
    }

    @Test
    fun legacyFileWithoutAcceptedBySourceMigratesTolerantly(): Unit = runBlocking {
        val dir = createTempDirectory("bank-limits-legacy").toFile()
        val file = File(dir, "bank-inbox-v1.json")
        val t0 = 1_796_047_500L

        val store1 = BankInboxStore(file) { profiles() }
        for (i in 1..BankInboxStore.MAX_PER_HOUR) {
            assertNotNull(store1.ingest(env(100 + i * 100, t0 + i), nowEpochSeconds = t0 + i, allowGenericSources = true))
        }
        // Rimuove manualmente "acceptedBySource" dal JSON per simulare un file pre-R-00b
        val legacyJson = file.readText().replace(Regex(",\"acceptedBySource\":\\{[^}]*\\}"), "")
        assertTrue(!legacyJson.contains("acceptedBySource"))
        file.writeText(legacyJson)

        val migrated = BankInboxStore(file) { profiles() }
        assertEquals(BankInboxStore.MAX_PER_HOUR, migrated.state.value.acceptedBySource["com.unicredit"]?.size)
        assertNull(migrated.ingest(env(99_900, t0 + 120), nowEpochSeconds = t0 + 120, allowGenericSources = true))
        assertEquals(1, migrated.state.value.sourceHealth.first { it.sourceId == "com.unicredit" }.ignored)

        dir.deleteRecursively()
    }

    @Test
    fun duplicatesAndDropsDoNotConsumeHourlyQuota(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        // 15 notifiche OTP scartate (DROP) non devono consumare quota
        for (i in 1..15) {
            val otp = NotificationEnvelope(
                channel = NotificationChannel.ANDROID_NOTIFICATION,
                sourceId = "com.unicredit", sourceLabel = "UniCredit",
                title = "Codice OTP", subtitle = "",
                body = "Il tuo codice OTP è ${100000 + i}",
                postedAtEpochSeconds = t0 + i
            )
            assertNull(store.ingest(otp, nowEpochSeconds = t0 + i, allowGenericSources = true))
        }
        // La riconsegna dello stesso avviso non consuma la quota di una nuova bozza.
        val first = env(450, t0 + 100).copy(deliveryIdentity = "first-delivery")
        assertNotNull(store.ingest(first, nowEpochSeconds = t0 + 100, allowGenericSources = true))
        for (i in 1..10) {
            assertNull(store.ingest(first.copy(postedAtEpochSeconds = t0 + 100 + i), nowEpochSeconds = t0 + 100 + i, allowGenericSources = true))
        }
        // Devono restare ancora 29 posti nell'ora
        for (i in 1..29) {
            assertNotNull(store.ingest(env(1000 + i * 100, t0 + 200 + i), nowEpochSeconds = t0 + 200 + i, allowGenericSources = true))
        }
        assertEquals(BankInboxStore.MAX_PER_HOUR, store.state.value.drafts.size)
        // La 31ª distinta viene ignorata
        assertNull(store.ingest(env(99_900, t0 + 300), nowEpochSeconds = t0 + 300, allowGenericSources = true))
    }
}
