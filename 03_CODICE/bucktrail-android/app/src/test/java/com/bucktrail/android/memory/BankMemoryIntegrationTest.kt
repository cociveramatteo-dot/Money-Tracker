package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.BankAccountLink
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInboxCodec
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.StoredMerchantMemory
import com.bucktrail.android.banknotif.StoredUserRule
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class BankMemoryIntegrationTest {
    @get:Rule val folder = TemporaryFolder()
    private val now = 1_796_000_000L
    private val categories = listOf(CategoryEntity(id = "food", name = "Spesa", icon = "cart"))
    private val local = MemoryIdentity(null)
    private val bank = "com.example.bank"

    private fun draft() = BankDraftItem(
        id = "draft", status = BankDraftStatus.PENDING, channel = "manual", sourceId = bank,
        sourceLabel = "Bank", direction = "out", kind = "cardPayment", amountCents = 4500,
        merchantKey = "mercato", displayName = "Mercato", eventAtEpochSeconds = now, createdAtEpochSeconds = now,
    )

    @Test fun m11ReconcilesACommittedRoomMovementAndLearnsOnlyOnceAfterRestart() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val file = File(folder.root, "inbox.json")
        val item = draft()
        file.writeText(BankInboxCodec.encode(BankInboxSnapshot(drafts = listOf(item))))
        fun store() = BankInboxStore(file, memory = BankMemoryAdapter(MemoryService(db), { local })) { emptyList() }
        val original = store()
        val starting = LedgerState(categories = categories)
        original.refreshMemory(starting, local, indexHistory = true)
        original.withAccountSnapshot {
            stageLearning(item, item.id, local.scope, emptyList(), "Mercato Centrale", "food", "out")
        }
        // Interrupted before Room commits: an open with no saved row must leave the draft pending.
        store().also { it.refreshMemory(starting, local, indexHistory = true) }.let {
            assertEquals(BankDraftStatus.PENDING, it.state.value.drafts.single().status)
            assertTrue(it.state.value.merchantMemory.isEmpty())
        }
        val saved = starting.copy(transactions = listOf(transaction(item.id)))
        val reopened = store()
        reopened.refreshMemory(saved, local, indexHistory = true)
        assertEquals(BankDraftStatus.CONFIRMED, reopened.state.value.drafts.single().status)
        assertEquals(item.id, reopened.state.value.drafts.single().linkedTransactionId)
        assertNotNull(reopened.state.value.drafts.single().learnedAt)
        assertEquals("Mercato Centrale", reopened.state.value.merchantMemory.single().customName)
        store().refreshMemory(saved, local, indexHistory = true)
        db.raw("local") {
            assertEquals(2L, it.long("SELECT COUNT(*) FROM evidence WHERE event_id='draft|confirm'"))
        }
        assertTrue(reopened.undoMemoryConfirmation(item.id))
        assertTrue(reopened.state.value.merchantMemory.isEmpty())
        db.raw("local") { assertEquals(2L, it.long("SELECT COUNT(*) FROM evidence WHERE void=1")) }
    }

    @Test fun m07M11ConfirmedJournalRetriesAfterWriteFailureAndStaysWithItsAccount() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val file = File(folder.root, "inbox.json")
        val item = draft()
        file.writeText(BankInboxCodec.encode(BankInboxSnapshot(drafts = listOf(item))))
        val first = MemoryIdentity("first")
        val second = MemoryIdentity("second")
        var identity = first
        val adapter = BankMemoryAdapter(MemoryService(db), { identity })
        val inbox = BankInboxStore(file, memory = adapter) { emptyList() }
        val ledger = LedgerState(categories = categories)
        inbox.refreshMemory(ledger, first, indexHistory = true)
        db.failNextWrite = true
        inbox.markConfirmed(item.id, item.id, learnedTitle = "Mercato Centrale", nowEpochSeconds = now)
        assertEquals(BankDraftStatus.CONFIRMED, inbox.state.value.drafts.single().status)
        assertNull(inbox.state.value.drafts.single().learnedAt)

        identity = second
        inbox.refreshMemory(ledger, second, indexHistory = true)
        assertTrue(inbox.state.value.drafts.isEmpty())
        assertTrue(inbox.state.value.merchantMemory.isEmpty())

        identity = first
        inbox.refreshMemory(ledger, first, indexHistory = true)
        assertNotNull(inbox.state.value.drafts.single().learnedAt)
        assertEquals("Mercato Centrale", inbox.state.value.merchantMemory.single().customName)
        db.raw(checkNotNull(first.scope)) { assertEquals(1L, it.long("SELECT COUNT(*) FROM evidence")) }
        db.raw(checkNotNull(second.scope)) { assertEquals(0L, it.long("SELECT COUNT(*) FROM evidence")) }
    }

    @Test fun m12M10LegacyIsImportedOnceAndResetKeepsInboxAndRebuildsS12() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val file = File(folder.root, "inbox.json")
        val link = BankAccountLink("legacy-link", bank, BankIdentifierKind.CARD, "1234", "account", verified = true)
        val legacy = BankInboxSnapshot(
            accountLinks = listOf(link),
            merchantMemory = listOf(StoredMerchantMemory("mercato", "raw example", "Mercato Centrale", "Spesa", now)),
            userRules = listOf(StoredUserRule("rule", bank, "carta aziendale", "out", categoryName = "Spesa")),
            drafts = listOf(draft()),
        )
        file.writeText(BankInboxCodec.encode(legacy))
        fun store() = BankInboxStore(file, memory = BankMemoryAdapter(MemoryService(db), { local })) { emptyList() }
        val ledger = LedgerState(categories = categories, transactions = listOf(transaction("transaction")))
        val first = store()
        first.refreshMemory(ledger, local, indexHistory = true)
        assertEquals(listOf(link), first.state.value.accountLinks)
        assertEquals("Mercato Centrale", first.state.value.merchantMemory.single().customName)
        val reopened = store()
        reopened.refreshMemory(ledger, local, indexHistory = true)
        db.raw("local") {
            assertEquals(5L, it.long("SELECT COUNT(*) FROM evidence"))
            assertEquals(0L, it.long("SELECT COUNT(*) FROM node WHERE key='raw example'"))
        }
        val migratedFile = BankInboxCodec.decode(file.readText())
        assertEquals(legacy.accountLinks, migratedFile.accountLinks)
        assertEquals(legacy.merchantMemory, migratedFile.merchantMemory)
        assertEquals(legacy.userRules, migratedFile.userRules)

        assertTrue(reopened.forgetMemory())
        assertEquals(legacy.drafts, reopened.state.value.drafts)
        assertTrue(reopened.state.value.accountLinks.isEmpty())
        assertTrue(reopened.state.value.merchantMemory.isEmpty())
        store().refreshMemory(ledger, local, indexHistory = true)
        db.raw("local") {
            assertEquals(0L, it.long("SELECT COUNT(*) FROM evidence"))
            assertEquals(1L, it.long("SELECT COUNT(*) FROM history_index"))
        }
    }

    @Test fun m13CorruptFileIsQuarantinedAndOnlyOneRecoveryNoticeIsDelivered() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        db.file("local").writeText("broken sqlite header")
        val file = File(folder.root, "inbox.json")
        val legacy = BankInboxSnapshot(merchantMemory = listOf(StoredMerchantMemory("mercato", "raw", "Mercato", "Spesa", now)))
        file.writeText(BankInboxCodec.encode(legacy))
        var notices = 0
        fun store() = BankInboxStore(file, memory = BankMemoryAdapter(MemoryService(db), { local }, { notices++ })) { emptyList() }
        val ledger = LedgerState(categories = categories)
        store().also { it.refreshMemory(ledger, local, indexHistory = true) }.let {
            assertEquals("Mercato", it.state.value.merchantMemory.single().customName)
        }
        store().refreshMemory(ledger, local, indexHistory = true)
        assertEquals(1, notices)
        assertEquals("broken sqlite header", File(folder.root, "memory-v1-local.sqlite.corrupt").readText())
    }

    @Test fun m21ListenerUsesReadOnlyMemoryAndContinuesDuringAnExclusiveLock() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val service = MemoryService(db)
        val file = File(folder.root, "inbox.json")
        file.writeText(BankInboxCodec.encode(BankInboxSnapshot(enabled = true, allowedPackages = listOf(bank))))
        val inbox = BankInboxStore(file, memory = BankMemoryAdapter(service, { local })) { emptyList() }
        inbox.refreshMemory(LedgerState(categories = categories), local, indexHistory = true)
        val writes = db.writeCount
        val envelope = NotificationEnvelope(
            sourceId = bank, sourceLabel = "Bank", channel = NotificationChannel.ANDROID_NOTIFICATION,
            title = "Pagamento POS", subtitle = "", body = "Hai pagato 45,00 EUR presso Mercato",
            postedAtEpochSeconds = now,
        )
        db.raw("local") { sql ->
            sql.rows("PRAGMA journal_mode=DELETE")
            sql.execute("BEGIN EXCLUSIVE")
            val started = System.nanoTime()
            val draft = runBlocking { inbox.ingest(envelope, nowEpochSeconds = now, fromListener = true, allowGenericSources = true) }
            assertNotNull(draft)
            assertEquals(4500L, draft?.amountCents ?: 0L)
            // SQLite gets 200 ms. Scheduling and parsing get a small CI allowance.
            assertTrue((System.nanoTime() - started) / 1_000_000 < 450)
            sql.execute("ROLLBACK")
        }
        assertEquals(writes, db.writeCount)
    }

    @Test fun m18M22S12UsesOnlyAuthoritativeLedgerRowsAndNoEvidence() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val service = MemoryService(db)
        val store = BankInboxStore(File(folder.root, "inbox.json"), memory = BankMemoryAdapter(service, { local })) { emptyList() }
        val initial = LedgerState(categories = categories, transactions = listOf(transaction("synced")))
        store.refreshMemory(initial, local, indexHistory = true)
        // The what-if scenario is calculated from a copy and is never published by the Room feed.
        val scenario = initial.copy(transactions = initial.transactions + transaction("hypothetical").copy(name = "Altro negozio"))
        assertEquals(2, scenario.transactions.size)
        assertTrue(service.read(local) { it.suggestCategory("altro negozio", "out", setOf("food"), now).isEmpty() } == true)
        assertEquals("history", service.read(local) { it.suggestCategory("mercato", "out", setOf("food"), now).single().state })
        db.raw("local") { assertEquals(0L, it.long("SELECT COUNT(*) FROM evidence")) }
    }

    @Test fun forgetMemoryDoesNotMutateInboxWhenDatabaseFails() = runBlocking {
        val db = MemorySqliteTestDatabase(folder.root)
        val file = File(folder.root, "inbox.json")
        val link = BankAccountLink("link-1", bank, BankIdentifierKind.CARD, "2813", "account", verified = true, updatedAtEpochSeconds = now)
        val initial = BankInboxSnapshot(
            accountLinks = listOf(link),
            merchantMemory = listOf(StoredMerchantMemory("mercato", "raw", "Mercato Centrale", "Spesa", now)),
            drafts = listOf(draft()),
        )
        file.writeText(BankInboxCodec.encode(initial))
        val store = BankInboxStore(file, memory = BankMemoryAdapter(MemoryService(db), { local })) { emptyList() }
        val ledger = LedgerState(categories = categories, transactions = listOf(transaction("tx-1")))
        store.refreshMemory(ledger, local, indexHistory = true)
        assertEquals(1, store.state.value.accountLinks.size)

        // Prima scrittura (initializeMemoryLocked) riesce, la seconda (forgetAll) fallisce -> tutto intatto.
        val beforeDisk = BankInboxCodec.decode(file.readText())
        val failingService = MemoryService(object : MemoryDatabase by db {
            override fun <T> write(scope: String, action: (MemorySql) -> T): T {
                if (db.failNextWrite) {
                    db.failNextWrite = false
                    throw java.io.IOException("Injected forget failure")
                }
                return db.write(scope, action)
            }
        })
        val storeWithFault = BankInboxStore(file, memory = BankMemoryAdapter(failingService, { local })) { emptyList() }
        storeWithFault.refreshMemory(ledger, local, indexHistory = false)
        // initializeMemoryLocked fa una write, poi forgetAll ne fa una seconda: facciamo fallire direttamente la write di forgetAll.
        val failingForgetStore = BankInboxStore(
            file,
            memory = BankMemoryAdapter(MemoryService(object : MemoryDatabase by db {
                var writesSeen = 0
                override fun <T> write(scope: String, action: (MemorySql) -> T): T {
                    writesSeen++
                    if (writesSeen == 2) throw java.io.IOException("Injected forgetAll failure")
                    return db.write(scope, action)
                }
            }), { local }),
        ) { emptyList() }
        assertFalse(failingForgetStore.forgetMemory())
        val afterDisk = BankInboxCodec.decode(file.readText())
        assertEquals(beforeDisk.memoryResetScopes, afterDisk.memoryResetScopes)
        assertEquals(1, storeWithFault.state.value.accountLinks.size)
        assertEquals("Mercato Centrale", storeWithFault.state.value.merchantMemory.single().customName)
    }

    private fun transaction(id: String) = TransactionEntity(
        id = id, accountId = "account", name = "Mercato", amountCents = 4500, type = Amounts.TYPE_EXPENSE,
        category = "Spesa", date = now * 1000,
    )
}
