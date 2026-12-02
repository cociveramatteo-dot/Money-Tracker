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
        for (i in 1..35) store.ingest(env(100 + i * 100, t0 + i), nowEpochSeconds = t0 + i)
        assertEquals(BankInboxStore.MAX_PER_HOUR, store.state.value.drafts.size)
        assertEquals(5, store.state.value.sourceHealth.first().ignored)
        // un'altra fonte non è toccata
        assertNotNull(store.ingest(env(777, t0 + 40, src = "com.altra"), nowEpochSeconds = t0 + 40))
        // dopo un'ora si riparte
        assertNotNull(store.ingest(env(999, t0 + 4_000), nowEpochSeconds = t0 + 4_000))
    }

    @Test
    fun dailyLimitIs200PerSource(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        var accepted = 0
        for (i in 0 until 210) {
            // 25 per ora: sotto il limite orario, sopra quello giornaliero dopo 8 ore
            val now = t0 + (i / 25) * 3_700L + (i % 25)
            store.ingest(env(100 + i * 100, now), nowEpochSeconds = now)
            accepted = store.state.value.drafts.size
        }
        assertEquals(BankInboxStore.MAX_PER_DAY, accepted)
        assertEquals(10, store.state.value.sourceHealth.first().ignored)
    }

    @Test
    fun pendingDraftsExpireAfter60Days(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        store.ingest(env(450, t0), nowEpochSeconds = t0)
        store.ingest(env(550, t0 + 61L * 86_400L), nowEpochSeconds = t0 + 61L * 86_400L)
        assertEquals(1, store.state.value.drafts.size)
        assertEquals(550L, store.state.value.drafts.first().amountCents)
    }

    @Test
    fun transactionMatchAndDismissFlagPersist(): Unit = runBlocking {
        val dir = createTempDirectory("bank-match").toFile()
        val file = File(dir, "bank-inbox-v1.json")
        val store = BankInboxStore(file) { profiles() }
        val t0 = 1_796_047_500L
        val d = store.ingest(env(450, t0), nowEpochSeconds = t0)!!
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
}
