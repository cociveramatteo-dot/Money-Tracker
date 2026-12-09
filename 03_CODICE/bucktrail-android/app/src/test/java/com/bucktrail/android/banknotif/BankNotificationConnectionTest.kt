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
                val first = async { store.saveConnection("first", connection, allowReading = true) }
                val second = async { store.saveConnection("second", connection, allowReading = true) }
                assertTrue(first.await())
                assertTrue(second.await())
                assertEquals(listOf("com.unicredit"), store.state.value.allowedPackages)
                store.ingest(notice("com.unicredit"), allowGenericSources = true)
                store.ingest(notice("com.fineco.it"), fromListener = true, allowGenericSources = true)
                store.ingest(notice("com.unicredit", NotificationChannel.IOS_SMS), fromListener = true, allowGenericSources = true)
                assertEquals(BankConnectionStatus.WAITING, store.state.value.connectionStatus(store.state.value.connection("first")))
                assertTrue(store.state.value.automaticNotificationSources.isEmpty())

                store.ingest(notice("com.unicredit"), fromListener = true, allowGenericSources = true)
                assertEquals(setOf("com.unicredit"), store.state.value.automaticNotificationSources)
                assertEquals(BankConnectionStatus.CONNECTED, store.state.value.connectionStatus(store.state.value.connection("second")))

                store.setEnabled(false, clearDraftsOnDisable = true)
                assertFalse(store.saveConnection("first", BankNotificationConnection()))
                store.ingest(notice("com.unicredit"), fromListener = true, allowGenericSources = true)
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

    @Test
    fun consentIsRequiredForNewSourcesAndUppercasePackagesKeepTheirIdentity() = runBlocking {
        val dir = createTempDirectory("bank-consent").toFile()
        try {
            val store = BankInboxStore(File(dir, "inbox.json")) { emptyList() }
            val connection = BankNotificationConnection(true, "com.Example.Bank")
            store.setEnabled(true)
            assertTrue(connection.hasBank)
            assertFalse(store.saveConnection("new", connection))
            assertTrue(store.state.value.allowedPackages.isEmpty())
            assertTrue(store.state.value.accountConnections.isEmpty())
            assertTrue(store.saveConnection("new", connection, allowReading = true))
            assertTrue(store.saveConnection("second", connection))
            assertEquals(listOf(connection.source), store.state.value.allowedPackages)
            store.ingest(notice(connection.source), fromListener = true, allowGenericSources = true)
            assertEquals(BankConnectionStatus.CONNECTED, store.state.value.connectionStatus(connection))
        } finally {
            dir.deleteRecursively()
        }
        Unit
    }

    @Test
    fun offConnectionRejectsActiveUpdatesAndClearAllResetsLegacyFlags() = runBlocking {
        val dir = createTempDirectory("bank-disabled").toFile()
        try {
            val legacy = mutableSetOf("first")
            val file = File(dir, "inbox.json")
            val store = BankInboxStore(file, clearLegacyConnections = { legacy.clear() }) { emptyList() }
            val on = BankNotificationConnection(true, "com.fineco.it")
            val off = on.copy(enabled = false)
            val link = BankAccountLink(sourceId = on.source, kind = BankIdentifierKind.CARD, suffix = "2813",
                accountId = "first", verified = true)
            val new = link.copy(id = "new", suffix = "1234")
            store.setEnabled(true)
            assertTrue(store.saveConnection("first", on, allowReading = true, links = listOf(link)))
            assertTrue(store.saveConnection("first", off))
            assertFalse(store.saveAccountLink(new, requiresEnabled = true))
            assertFalse(store.saveConnection("first", off, links = listOf(new)))
            assertEquals(listOf(link), store.state.value.accountLinks)
            assertTrue(store.state.value.activeAccountLinks.isEmpty())
            assertTrue(store.saveConnection("first", on))
            assertEquals(listOf(link), store.state.value.activeAccountLinks)
            assertTrue(store.saveConnection("first", off))
            store.clearAll()
            store.setEnabled(true)
            val reset = BankInboxStore(file) { emptyList() }.state.value
            assertTrue(reset.accountConnections.isEmpty())
            assertFalse(reset.connection("first", legacyEnabled = "first" in legacy).enabled)
        } finally {
            dir.deleteRecursively()
        }
        Unit
    }

    private fun notice(source: String, channel: NotificationChannel = NotificationChannel.ANDROID_NOTIFICATION) =
        NotificationEnvelope(channel = channel, sourceId = source, sourceLabel = source, title = "", subtitle = "",
            body = "Pagamento di 4,50 € carta ***2813 presso BAR TEST",
            postedAtEpochSeconds = System.currentTimeMillis() / 1000)
}
