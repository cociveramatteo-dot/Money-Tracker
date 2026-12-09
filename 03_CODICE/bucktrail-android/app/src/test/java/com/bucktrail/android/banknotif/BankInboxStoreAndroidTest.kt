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
            postedAtEpochSeconds = 1_796_047_500L,
            deliveryIdentity = "delivery-1",
        )
        val d1 = store.ingest(env, nowEpochSeconds = 1_796_047_500L, allowGenericSources = true)
        assertNotNull(d1)
        assertEquals(1, store.state.value.activeDrafts.size)

        // 2. Replay of the same delivery increments duplicateCount without creating new draft
        val d2 = store.ingest(env.copy(postedAtEpochSeconds = 1_796_047_620L), nowEpochSeconds = 1_796_047_620L, allowGenericSources = true)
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
            nowEpochSeconds = 1_796_060_000L, allowGenericSources = true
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
            nowEpochSeconds = 1_796_060_700L, allowGenericSources = true
        ))
        assertNull(missingCard.last4)
        assertNull(missingCard.suggestedAccountId)

        val otherCard = requireNotNull(store.ingest(
            env.copy(body = "Pagamento di 3,80 € carta ***6344 presso BAR NNAO MM", postedAtEpochSeconds = 1_796_060_800L),
            nowEpochSeconds = 1_796_060_800L, allowGenericSources = true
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

    @Test
    fun identicalPurchasesRemainSeparateAndAuthorizationRequiresReference(): Unit = runBlocking {
        val dir = createTempDirectory("bank-lifecycle").toFile()
        try {
            val store = BankInboxStore(File(dir, "bank-inbox-v1.json")) { emptyList() }
            val now = 1_796_047_500L
            suspend fun ingest(body: String, offset: Long, source: String = "bank", delivery: String? = null) =
                store.ingest(
                    NotificationEnvelope(
                        NotificationChannel.ANDROID_NOTIFICATION, source, "Banca", "Carta", "", body, now + offset, delivery,
                    ),
                    nowEpochSeconds = now + offset, allowGenericSources = true
                )

            val purchase = "Pagamento 5,00 EUR carta ***2813 presso BAR ROSSI"
            val first = requireNotNull(ingest(purchase, 301))
            val second = requireNotNull(ingest(purchase, 299))
            assertTrue(first.id != second.id)
            assertEquals(first.id, second.possibleDuplicateOfId)

            val holdText = "Preautorizzazione pagamento 100,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345"
            val hold = requireNotNull(ingest(holdText, 30, delivery = "key"))
            assertTrue(hold.awaitsSettlement)
            assertNull(ingest(holdText, 31))
            val sameReferenceRefund = requireNotNull(ingest("Rimborso 17,00 EUR; importo contabilizzato; ID operazione ABC-12345", 32))
            assertEquals("in", sameReferenceRefund.direction)
            assertTrue(sameReferenceRefund.id != hold.id)
            assertTrue(store.state.value.activeDrafts.any { it.id == hold.id && it.awaitsSettlement })
            store.markConfirmed(hold.id, "should-not-save", nowEpochSeconds = now + 30)
            assertTrue(store.state.value.activeDrafts.any { it.id == hold.id })
            assertNull(ingest("Preautorizzazione rilasciata; ID operazione ABC-12345; OTP 654321", 35))
            assertTrue(store.state.value.activeDrafts.any { it.id == hold.id && it.awaitsSettlement })
            val postedText = "Pagamento contabilizzato 83,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345"
            val otherBank = requireNotNull(ingest(postedText, 40, source = "other-bank"))
            assertTrue(otherBank.id != hold.id)
            assertTrue(store.state.value.activeDrafts.any { it.id == hold.id })
            val posted = requireNotNull(ingest(postedText, 60, delivery = "key"))
            assertEquals(hold.id, posted.id)
            assertEquals(8300L, posted.amountCents)
            assertTrue(!posted.awaitsSettlement)
            assertNull(ingest(holdText, 61))

            val anotherHold = requireNotNull(ingest(holdText.replace("ABC-12345", "DEF-34567"), 70))
            assertNull(ingest("Preautorizzazione rilasciata 100,00 EUR; ID operazione DEF-34567", 80))
            assertEquals(BankDraftStatus.DISMISSED, store.state.value.drafts.first { it.id == anotherHold.id }.status)
            val refund = requireNotNull(ingest("Rimborso 17,00 EUR presso HOTEL ROSSI", 90))
            assertEquals("in", refund.direction)
            assertEquals(1700L, refund.amountCents)

            val refundFirst = requireNotNull(ingest("Rimborso 17,00 EUR; importo contabilizzato; ID operazione XYZ-12345", 91))
            assertEquals("in", refundFirst.direction)
            assertTrue(requireNotNull(ingest(holdText.replace("ABC-12345", "XYZ-12345"), 92)).awaitsSettlement)

            assertNull(ingest("Preautorizzazione rilasciata 100,00 EUR; ID operazione MNO-34567", 93))
            val restarted = BankInboxStore(File(dir, "bank-inbox-v1.json")) { emptyList() }
            val delayed = NotificationEnvelope(
                NotificationChannel.ANDROID_NOTIFICATION, "bank", "Banca", "Carta", "",
                holdText.replace("ABC-12345", "MNO-34567"), now + 92,
            )
            assertNull(restarted.ingest(delayed, nowEpochSeconds = now + 94, allowGenericSources = true))
            val releaseDifferentCard = delayed.copy(
                body = "Preautorizzazione rilasciata 100,00 EUR carta ***1111; ID operazione OPP-34567",
                postedAtEpochSeconds = now + 100,
            )
            assertNull(restarted.ingest(releaseDifferentCard, nowEpochSeconds = now + 100, allowGenericSources = true))
            val otherCardHold = delayed.copy(
                body = "Preautorizzazione pagamento 100,00 EUR carta ***2222; ID operazione OPP-34567",
                postedAtEpochSeconds = now + 101,
            )
            val otherCardDraft = requireNotNull(restarted.ingest(otherCardHold, nowEpochSeconds = now + 101, allowGenericSources = true))
            assertNull(restarted.ingest(releaseDifferentCard, nowEpochSeconds = now + 102, allowGenericSources = true))
            assertTrue(restarted.state.value.activeDrafts.any { it.id == otherCardDraft.id })
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun currencyOfStoredAmountIsComparedAgainstCurrentCurrency(): Unit = runBlocking {
        val dir = createTempDirectory("bank-currency").toFile()
        try {
            val store = BankInboxStore(File(dir, "inbox.json")) { emptyList() }
            val envelope = NotificationEnvelope(
                NotificationChannel.ANDROID_NOTIFICATION, "bank", "Banca", "Carta", "",
                "Pagamento 10 CAD presso BAR ROSSI", 1796047500L,
            )
            val draft = requireNotNull(store.ingest(envelope, appCurrency = "CAD", nowEpochSeconds = 1796047500, allowGenericSources = true))
            assertEquals(BankDraftStatus.PENDING, draft.status)
            assertNull(draft.foreignAmount("CAD"))
            assertEquals("10 CAD", draft.foreignAmount("EUR"))
        } finally {
            dir.deleteRecursively()
        }
    }

}
