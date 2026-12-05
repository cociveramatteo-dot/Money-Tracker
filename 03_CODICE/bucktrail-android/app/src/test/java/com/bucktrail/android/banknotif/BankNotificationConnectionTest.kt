package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

class BankNotificationConnectionTest {
    @Test
    fun onlyAllowedListenerDeliveryConnectsAccountsAndGlobalOffPreservesChoices() {
        val dir = createTempDirectory("bank-connections").toFile()
        try {
            runBlocking {
                val file = File(dir, "inbox.json")
                val store = BankInboxStore(file) { emptyList() }
                val connection = BankNotificationConnection(true, "com.unicredit")
                assertFalse(store.saveConnection("first", connection))
                assertEquals(BankConnectionStatus.OFF, store.state.value.connectionStatus(connection))
                assertTrue(store.state.value.connection("first", legacyEnabled = true).enabled)

                store.setEnabled(true)
                assertFalse(store.saveConnection("first", BankNotificationConnection(true)))
                assertFalse(store.saveConnection("first", BankNotificationConnection(true, "a." + "x".repeat(180))))
                val first = async { store.saveConnection("first", connection) }
                val second = async { store.saveConnection("second", connection) }
                assertTrue(first.await())
                assertTrue(second.await())
                assertEquals(listOf("com.unicredit"), store.state.value.allowedPackages)
                store.ingest(notice("com.unicredit"))
                store.ingest(notice("com.fineco.it"), fromListener = true)
                store.ingest(notice("com.unicredit", NotificationChannel.IOS_SMS), fromListener = true)
                assertEquals(BankConnectionStatus.WAITING, store.state.value.connectionStatus(store.state.value.connection("first")))
                assertTrue(store.state.value.automaticNotificationSources.isEmpty())

                store.ingest(notice("com.unicredit"), fromListener = true)
                assertEquals(setOf("com.unicredit"), store.state.value.automaticNotificationSources)
                assertEquals(BankConnectionStatus.CONNECTED, store.state.value.connectionStatus(store.state.value.connection("second")))

                store.setEnabled(false, clearDraftsOnDisable = true)
                assertFalse(store.saveConnection("first", BankNotificationConnection()))
                store.ingest(notice("com.unicredit"), fromListener = true)
                val reopened = BankInboxStore(file) { emptyList() }
                assertEquals(connection, reopened.state.value.connection("FIRST"))
                assertEquals(BankConnectionStatus.OFF, reopened.state.value.connectionStatus(connection))
                assertTrue(reopened.state.value.drafts.isEmpty())

                reopened.setEnabled(true)
                assertEquals(BankConnectionStatus.CONNECTED, reopened.state.value.connectionStatus(connection))
                val rule = BankAccountLink(sourceId = "com.unicredit", kind = BankIdentifierKind.CARD,
                    suffix = "2813", accountId = "first", verified = true)
                assertTrue(reopened.saveAccountLink(rule, requiresEnabled = true))
                assertTrue(reopened.saveConnection("first", connection.copy(enabled = false)))
                val unlinked = reopened.state.value
                assertEquals(BankConnectionStatus.OFF, unlinked.connectionStatus(unlinked.connection("first")))
                assertEquals(BankConnectionStatus.CONNECTED, unlinked.connectionStatus(unlinked.connection("second")))
                assertEquals(1, unlinked.accountLinks.size)
                assertTrue(unlinked.activeAccountLinks.isEmpty())
            }
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun notice(source: String, channel: NotificationChannel = NotificationChannel.ANDROID_NOTIFICATION) =
        NotificationEnvelope(channel = channel, sourceId = source, sourceLabel = source, title = "", subtitle = "",
            body = "Pagamento di 4,50 € carta ***2813 presso BAR TEST",
            postedAtEpochSeconds = System.currentTimeMillis() / 1000)
}
