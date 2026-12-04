package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.BankProfilesLoader
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

class BankInboxStoreAndroidTest {
    private fun loadProfiles() = BankProfilesLoader.parseJson(
        listOf(File("src/main/assets/bank-profiles-v1.json"), File("app/src/main/assets/bank-profiles-v1.json"))
            .first { it.exists() }.readText()
    )

    @Test
    fun ingestDeduplicatesLearnsMerchantMemoryAndRecoversCorruptFile(): Unit = runBlocking {
        val dir = createTempDirectory("bank-inbox-test").toFile()
        val file = File(dir, "bank-inbox-v1.json")
        val store = BankInboxStore(file) { loadProfiles() }

        // 1. Ingest UniCredit draft
        val env = NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = "com.unicredit",
            sourceLabel = "UniCredit",
            title = "Pagamento carta",
            subtitle = "",
            body = "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
            postedAtEpochSeconds = 1_796_047_500L
        )
        val d1 = store.ingest(env, nowEpochSeconds = 1_796_047_500L)
        assertNotNull(d1)
        assertEquals(1, store.state.value.activeDrafts.size)

        // 2. Duplicate within 10 min increments duplicateCount without creating new draft
        val d2 = store.ingest(env.copy(postedAtEpochSeconds = 1_796_047_620L), nowEpochSeconds = 1_796_047_620L)
        assertNull(d2)
        assertEquals(1, store.state.value.activeDrafts.size)
        assertEquals(1, store.state.value.activeDrafts.first().duplicateCount)

        // 3. Confirm + learn S-83n merchant memory ("Bar Nnao Mm" -> "Bar" + "Caffè & Bar")
        store.markConfirmed(
            draftId = d1!!.id,
            linkedTransactionId = "tx-1",
            rememberAccountForSource = "com.unicredit" to "2813",
            accountId = "acc-1",
            learnMerchant = Triple("Bar Nnao Mm", "Bar", "Caffè & Bar"),
            nowEpochSeconds = 1_796_047_700L
        )
        assertEquals(0, store.state.value.activeDrafts.size)
        assertEquals(1, store.state.value.merchantMemory.size)

        // 4. Subsequent notification from same merchant applies learned name, category and linked account!
        val d3 = store.ingest(
            env.copy(body = "Pagamento di 2,80 € carta ***2813 presso BAR NNAO MM", postedAtEpochSeconds = 1_796_060_000L),
            nowEpochSeconds = 1_796_060_000L
        )
        assertNotNull(d3)
        assertEquals("Bar", d3!!.displayName)
        assertEquals("Caffè & Bar", d3.suggestedCategory)
        assertEquals("acc-1", d3.suggestedAccountId)

        store.markConfirmed(
            draftId = d3.id,
            linkedTransactionId = "tx-2",
            rememberAccountForSource = "com.unicredit" to null,
            accountId = "acc-1",
            learnMerchant = null,
            nowEpochSeconds = 1_796_060_100L,
        )
        val missingCard = requireNotNull(store.ingest(
            env.copy(body = "Pagamento di 3,60 € presso BAR NNAO MM", postedAtEpochSeconds = 1_796_060_700L),
            nowEpochSeconds = 1_796_060_700L,
        ))
        assertNull(missingCard.last4)
        assertNull(missingCard.suggestedAccountId)

        val otherCard = requireNotNull(store.ingest(
            env.copy(body = "Pagamento di 3,80 € carta ***6344 presso BAR NNAO MM", postedAtEpochSeconds = 1_796_060_800L),
            nowEpochSeconds = 1_796_060_800L,
        ))
        assertEquals("6344", otherCard.last4)
        assertNull(otherCard.suggestedAccountId)

        // 5. Corrupt JSON recovery renames to .corrupt without crashing
        file.writeText("{corrupt json")
        val recovered = BankInboxStore(file) { loadProfiles() }
        assertTrue(recovered.state.value.drafts.isEmpty())
        assertTrue(File(dir, "bank-inbox-v1.json.corrupt").exists())

        dir.deleteRecursively()
    }

    @Test
    fun manifestContainsListenerServiceWithoutQueryAllPackages() {
        val manifest = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml"))
            .first { it.exists() }.readText()
        assertTrue(manifest.contains("BankNotificationListener"))
        assertTrue(manifest.contains("BIND_NOTIFICATION_LISTENER_SERVICE"))
        assertTrue(!manifest.contains("QUERY_ALL_PACKAGES"))
    }
}
