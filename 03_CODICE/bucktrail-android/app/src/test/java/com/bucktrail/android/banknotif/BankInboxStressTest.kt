package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.BankProfilesLoader
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

/** Stress test cassetta notifiche (collaudo notte): raffiche, importi assurdi, testi strani. */
class BankInboxStressTest {
    private fun profiles() = BankProfilesLoader.parseJson(
        listOf(File("src/main/assets/bank-profiles-v1.json"), File("app/src/main/assets/bank-profiles-v1.json"))
            .first { it.exists() }.readText()
    )

    private fun newStore(dir: File = createTempDirectory("bank-stress").toFile()): BankInboxStore =
        BankInboxStore(File(dir, "bank-inbox-v1.json")) { profiles() }

    private fun env(body: String, at: Long, src: String = "com.unicredit", title: String = "Pagamento carta", delivery: String? = null) =
        NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = src, sourceLabel = "UniCredit", title = title, subtitle = "", body = body, postedAtEpochSeconds = at, deliveryIdentity = delivery
        )

    @Test
    fun replayBurstKeepsOneDraft(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        for (i in 0 until 1000) {
            val at = t0 + (i % 60)
            store.ingest(env("Pagamento di 12,00 € carta ***2813 presso BAR ROSSI", at, delivery = "same-delivery"), nowEpochSeconds = at, allowGenericSources = true)
        }
        assertEquals(1, store.state.value.drafts.size)
    }

    @Test
    fun manySourcesNeverExceedHourlyLimit(): Unit = runBlocking {
        val store = newStore()
        val t0 = 1_796_047_500L
        for (i in 0 until 1000) {
            val at = t0 + (i % 3000)
            store.ingest(env("Pagamento di ${i + 1},00 € carta ***2813 presso NEGOZIO $i", at, src = "src${i % 40}"), nowEpochSeconds = at, allowGenericSources = true)
        }
        for (s in 0 until 40) {
            val n = store.state.value.drafts.count { it.sourceId == "src$s" }
            assertTrue("src$s ha $n bozze", n <= BankInboxStore.MAX_PER_HOUR)
        }
    }

    @Test
    fun weirdContentNeverCrashesAndFileReloads(): Unit = runBlocking {
        val dir = createTempDirectory("bank-weird").toFile()
        val store = newStore(dir)
        val bodies = listOf(
            "Pagamento di 99999999999999999999999,99 € carta ***2813 presso BAR",
            "Pagamento di -50,00 € carta ***2813 presso BAR",
            "Pagamento di 0,00 € carta ***2813 presso BAR",
            "Pagamento di 1.234.567,89 € presso 🍕🍕🍕 PIZZERIA 😀",
            "Pagamento di ١٢٣,٠٠ € presso مطعم",
            "Pagamento di 12,5 € presso " + "A".repeat(20_000),
            "", "   ", "\u0000￿", "<script>alert(1)</script> 10,00 €",
            "支払い 1,000円 カード ***2813 ストア"
        )
        val t0 = 1_796_047_500L
        bodies.forEachIndexed { i, b ->
            val at = t0 + i * 700L
            store.ingest(env(b, at, title = if (i % 2 == 0) "" else "Título 🙂"), nowEpochSeconds = at, allowGenericSources = true)
        }
        store.state.value.drafts.forEach { d -> d.amountCents?.let { assertTrue(it >= 0) } }
        val reloaded = newStore(dir)
        assertEquals(store.state.value.drafts.size, reloaded.state.value.drafts.size)
    }
}
