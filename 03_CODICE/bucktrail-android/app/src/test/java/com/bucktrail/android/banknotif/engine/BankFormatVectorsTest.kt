package com.bucktrail.android.banknotif.engine

import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.MemoryIdentity
import com.bucktrail.android.memory.MemoryService
import com.bucktrail.android.memory.MemorySqliteTestDatabase
import com.bucktrail.android.memory.resource
import java.io.File
import java.util.UUID
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class BankFormatVectorsTest {
    @get:Rule val folder = TemporaryFolder()
    private val fixtureBytes = resource("bank-format-vectors-v1.json")
    private val f = Json.parseToJsonElement(fixtureBytes.decodeToString()).jsonObject
    private fun JsonObject.text(name: String) = getValue(name).jsonPrimitive.content
    private fun JsonObject.cents(name: String) = getValue(name).jsonPrimitive.long

    private val epoch = 1_796_047_500L
    private val identity = MemoryIdentity("s83f1")
    private val root = generateSequence(File(requireNotNull(System.getProperty("user.dir"))).canonicalFile) { it.parentFile }
        .first { File(it, "MoneyTrackerTests/Fixtures/bank-format-vectors-v1.json").isFile }

    private fun envelope(source: String, body: String, title: String = "", at: Long) =
        NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, source, source, title, "", body, at)

    @Test
    fun identical() {
        assertArrayEquals(File(root, "MoneyTrackerTests/Fixtures/bank-format-vectors-v1.json").readBytes(), fixtureBytes)
    }

    @Test
    fun learnedFormats() = runBlocking {
        for (profilesEnabled in listOf(false, true)) {
            val workDir = folder.newFolder()
            val file = File(workDir, "inbox.json")
            val memory = MemoryService(MemorySqliteTestDatabase(workDir))
            val adapter = BankMemoryAdapter(memory, { identity })
            val profiles = if (profilesEnabled) BankProfilesLoader.parseJson(
                File(root, "MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json").readText(),
            ) else emptyList()
            var inbox = BankInboxStore(file, memory = adapter, profilesProvider = { profiles })
            suspend fun receive(body: String, at: Long): BankDraftItem =
                requireNotNull(inbox.ingest(envelope(f.text("source"), body, f.text("title"), at), nowEpochSeconds = at, allowGenericSources = true))
            suspend fun confirm(draft: BankDraftItem, cents: Long, at: Long) {
                inbox.markConfirmed(draft.id, UUID.randomUUID().toString(), nowEpochSeconds = at,
                    formatConfirmation = BankFormatConfirmation(cents, "EUR", "out"))
            }

            val initial = receive(f.text("base"), epoch)
            assertEquals(BankDraftStatus.INCOMPLETE, initial.status)
            assertNull(initial.amountCents)
            confirm(initial, f.cents("baseCents"), epoch + 1)
            inbox = BankInboxStore(file, memory = adapter, profilesProvider = { profiles })
            val provisional = receive(f.text("first"), epoch + 120)
            assertEquals("E06", f.cents("firstCents"), provisional.amountCents)
            assertEquals("EUR", provisional.currency)
            assertEquals("template", provisional.fieldOrigins["amount"])
            assertTrue(provisional.templateProvisional)
            assertNull(inbox.state.value.drafts.first { it.id == initial.id }.maskedText)

            confirm(provisional, f.cents("firstCents"), epoch + 121)
            val consolidated = receive(f.text("third"), epoch + 240)
            assertEquals("E07", f.cents("correctedCents"), consolidated.amountCents)
            assertEquals(provisional.templateId, consolidated.templateId)
            assertFalse(consolidated.templateProvisional)
            val changed = receive(f.text("changed"), epoch + 360)
            assertNull("E12", changed.templateId)
            assertNull(changed.amountCents)

            val correction1 = receive(f.text("first"), epoch + 3600)
            confirm(correction1, f.cents("correctedCents"), epoch + 3601)
            val correction2 = receive(f.text("first"), epoch + 7200)
            assertTrue(correction2.templateProvisional)
            assertEquals(f.cents("firstCents"), correction2.amountCents)
            confirm(correction2, f.cents("correctedCents"), epoch + 7201)
            val disabled = receive(f.text("first"), epoch + 10800)
            assertNull("E13", disabled.amountCents)
            assertNull(disabled.templateId)
            assertTrue(memory.read(identity) { it.loadBankFormats(f.text("source")).first().amountDisabled } == true)
        }
    }

    @Test
    fun ignoreMemory() = runBlocking {
        val workDir = folder.newFolder()
        val memory = MemoryService(MemorySqliteTestDatabase(workDir))
        val inbox = BankInboxStore(File(workDir, "inbox.json"), memory = BankMemoryAdapter(memory, { identity })) { emptyList() }
        val test = f.getValue("ignore").jsonObject
        val firstKey = requireNotNull(BankNotificationClassifier.ignoreSignature(envelope(test.text("source"), test.text("first"), at = epoch)))
        assertTrue(memory.write(identity) { it.recordIgnoreSignature(test.text("source"), firstKey, epoch) } == true)
        inbox.ingest(envelope(test.text("source"), test.text("next"), at = epoch + 1), nowEpochSeconds = epoch + 1, allowGenericSources = true)
        inbox.ingest(envelope(test.text("otherSource"), test.text("next"), at = epoch + 2), nowEpochSeconds = epoch + 2, allowGenericSources = true)
        assertEquals(1L, memory.read(identity) { it.ignoreHits(test.text("source"), firstKey) })
        inbox.setEnabled(true)
        inbox.setAllowedPackages(setOf(test.text("source")))
        inbox.ingest(envelope(test.text("source"), test.text("next"), at = epoch + 10),
            nowEpochSeconds = epoch + 10, fromListener = true, allowGenericSources = true)
        assertEquals(1L, memory.read(identity) { it.ignoreHits(test.text("source"), firstKey) })
        inbox.refreshMemory(LedgerState(), identity, indexHistory = false)
        assertEquals(2L, memory.read(identity) { it.ignoreHits(test.text("source"), firstKey) })
        inbox.refreshMemory(LedgerState(), identity, indexHistory = false)
        assertEquals(2L, memory.read(identity) { it.ignoreHits(test.text("source"), firstKey) })
        val otp = envelope(test.text("source"), test.text("security"), at = epoch + 3)
        val otpKey = requireNotNull(BankNotificationClassifier.ignoreSignature(otp))
        assertTrue(memory.write(identity) { it.recordIgnoreSignature(test.text("source"), otpKey, epoch + 3) } == true)
        inbox.ingest(otp, nowEpochSeconds = epoch + 3, allowGenericSources = true)
        assertEquals(0L, memory.read(identity) { it.ignoreHits(test.text("source"), otpKey) })
        assertTrue(inbox.state.value.teachItems.isEmpty())
        val draft = requireNotNull(inbox.ingest(envelope(test.text("source"), "Paid €2.00 at Bar Roma", at = epoch + 4), nowEpochSeconds = epoch + 4, allowGenericSources = true))
        assertTrue(inbox.ignoreMessages(draft.id, epoch + 5))
        assertTrue(inbox.state.value.activeDrafts.isEmpty())
        val key = requireNotNull(draft.ignoreSignature)
        memory.write(identity) { it.removeIgnoreSignature(test.text("source"), key) }
        assertNull(memory.read(identity) { it.ignoreHits(test.text("source"), key) })
    }

    @Test
    fun update() = runBlocking {
        val test = f.getValue("update").jsonObject
        val inbox = BankInboxStore(File(folder.newFolder(), "inbox.json")) { emptyList() }
        val before = requireNotNull(inbox.ingest(envelope(test.text("source"), test.text("initial"), at = epoch), nowEpochSeconds = epoch, allowGenericSources = true))
        val after = requireNotNull(inbox.ingest(envelope(test.text("source"), test.text("changed"), at = epoch + 60), nowEpochSeconds = epoch + 60, allowGenericSources = true))
        assertEquals(test.cents("initialCents"), before.amountCents)
        assertEquals(before.id, after.id)
        assertEquals(test.cents("updatedCents"), after.amountCents)
        assertTrue(after.amountUpdated)
        assertEquals(1, inbox.state.value.activeDrafts.size)
    }
}
