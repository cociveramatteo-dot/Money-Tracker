package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.sync.Snapshot
import com.bucktrail.android.ui.ImportFlowModel
import com.bucktrail.android.ui.ImportStrings
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.io.File
import java.lang.reflect.Proxy
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneOffset
import java.util.Locale
import java.util.UUID

/**
 * S-88c: rifiniture import spese divise (conteggio incassi nell'Annulla, incassi scartati con «tieni l'app»,
 * tetto di righe separato). Stessi casi e stessa fixture `backup-v2-splits.json` di `ImportSplitsS88cTests.swift` (iOS).
 */
class ImportSplitsS88cTest {
    private lateinit var tempDir: File

    @Before fun setUp() { tempDir = Files.createTempDirectory("bucktrail-s88c-import").toFile() }
    @After fun tearDown() { tempDir.walkBottomUp().forEach { it.delete() } }

    private val utc = ZoneOffset.UTC
    private val now = Instant.parse("2026-11-30T12:00:00Z")
    private val e1 = UUID.fromString("E0000000-0000-4000-8000-000000000001")
    private val s1 = UUID.fromString("5A000000-0000-4000-8000-000000000001")
    private val s2 = UUID.fromString("5A000000-0000-4000-8000-000000000002")

    private fun read(name: String): ImportFile = ImportReader.read(
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }.use { it.readBytes() },
        utc,
    )

    /** S1 con «includi me» diverso dal file: un conflitto sulla divisione. */
    private fun SplitSnapshot.changed() = copy(includeMe = !includeMe)

    // Annulla conta anche gli incassi

    @Test fun undoCountsSplitPayments() = runBlocking {
        val store = MemoryStore()
        val applier = ImportApplier(store, ImportBackupStorage(File(tempDir, UUID.randomUUID().toString())), NoopSync())
        suspend fun import(file: ImportFile, mode: ImportMode, resolution: ImportConflictResolution) {
            val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = mode, conflictResolution = resolution), utc)
            applier.apply(plan, userEmail = null, currencyCode = "EUR", now = now)
        }

        val file = read("backup-v2-splits.json")
        val seed = file.copy(
            transactions = file.transactions.filter { it.id == e1 },
            splits = file.splits.filter { it.id == s1 }.map { it.changed() },
            splitPayments = emptyList(),
            categories = emptyList(), recurringRules = emptyList(), budgets = emptyList(), goals = emptyList(),
        )
        import(seed, ImportMode.REPLACE, ImportConflictResolution.KEEP_APP)
        // «Aggiungi» con «usa il file»: S1 aggiornata, S2–S4 create, i 3 incassi del file su S1 creati.
        import(file, ImportMode.ADD, ImportConflictResolution.USE_FILE)

        // Dopo l'import l'utente registra un incasso sulla divisione importata S2: lo toglie la cascata.
        store.mutate {
            it.copy(splitPayments = it.splitPayments + SplitPaymentEntity(splitId = s2.toString(), kind = SplitLimits.PAYMENT_KIND_OFFSET, amount = "5"))
        }

        val preview = applier.inspectUndo(now)!!
        assertEquals(3, preview.removedSplitsCount)
        assertEquals(4, preview.removedSplitPaymentsCount)

        // La riga c'è solo con almeno un incasso da togliere.
        val message = ImportFlowModel.undoConfirmationMessage(preview, FakeStrings, utc, Locale.ITALY)
        assertTrue(message.contains("undoSplitPaymentsRemoved:4"))
        val none = ImportFlowModel.undoConfirmationMessage(preview.copy(removedSplitPaymentsCount = 0), FakeStrings, utc, Locale.ITALY)
        assertFalse(none.contains("undoSplitPaymentsRemoved"))

        applier.undoLastImport(now = now, zone = utc)
        assertTrue(applier.snapshotApp(null, "EUR").splitPayments.isEmpty())
    }

    // Incassi scartati con «tieni l'app»

    @Test fun keepAppDiscardsFilePayments() {
        val file = read("backup-v2-splits.json")
        val full = ImportPlanner.applying(
            ImportPlanner.plan(file, ImportAppSnapshot(), ImportOptions(mode = ImportMode.ADD), utc), ImportAppSnapshot(),
        )
        // App: stessi movimenti e divisioni, S1 diversa dal file, nessun incasso.
        val app = full.copy(splits = full.splits.map { if (it.id == s1) it.changed() else it }, splitPayments = emptyList())

        val keep = ImportPlanner.plan(file, app, ImportOptions(mode = ImportMode.ADD), utc)
        assertEquals(1, keep.conflictsKeptApp.splits)
        assertTrue(keep.splitPaymentsToCreate.isEmpty())
        assertTrue(ImportWarning.SplitPaymentsSkipped(3) in keep.warnings)

        val use = ImportPlanner.plan(file, app, ImportOptions(mode = ImportMode.ADD, conflictResolution = ImportConflictResolution.USE_FILE), utc)
        assertEquals(3, use.splitPaymentsToCreate.size)
        assertFalse(use.warnings.any { it is ImportWarning.SplitPaymentsSkipped })
    }

    // Tetto di righe separato

    private fun id(prefix: String, i: Int) = "$prefix-0000-4000-8000-${i.toString().padStart(12, '0')}"

    @Test fun readsMaxTransactionsPlusSplits() {
        val txs = (1..ImportLimits.MAX_TOTAL_ROWS).joinToString(",") { i ->
            """{"id":"${id("99999999", i)}","name":"R$i","amount":1,"type":"Uscita","category":"Cibo","date":"2026-11-29T10:00:00Z"}"""
        }
        val splits = (1..300).joinToString(",") { i ->
            """{"id":"${id("5A000000", i)}","expenseTransactionId":"${id("99999999", i)}","mode":"equal","includeMe":true,""" +
                """"direction":"credit","schemaVersion":1,"createdAt":"2026-11-29T10:00:00Z",""" +
                """"participants":[{"id":"${id("BA000000", i)}","name":"P","order":0}]}"""
        }
        val payments = (1..100).joinToString(",") { i ->
            """{"id":"${id("CA000000", i)}","splitId":"${id("5A000000", i)}","participantId":"${id("BA000000", i)}",""" +
                """"kind":"offset","amount":0.5,"date":"2026-11-29T10:00:00Z","createdAt":"2026-11-29T10:00:00Z"}"""
        }
        val json = """{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[$txs],"splits":[$splits],"splitPayments":[$payments]}"""
        val file = ImportReader.read(json.toByteArray(), utc)
        assertEquals(ImportLimits.MAX_TOTAL_ROWS, file.transactions.size)
        assertEquals(300, file.splits.size)
        assertEquals(100, file.splitPayments.size)
    }

    @Test fun rejectsTooManySplitRows() {
        assertEquals(50_000, ImportLimits.MAX_SPLIT_ROWS)
        val splitCount = 25_000
        val paymentCount = ImportLimits.MAX_SPLIT_ROWS + 1 - splitCount
        val json = """{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[],""" +
            """"splits":[${List(splitCount) { "{}" }.joinToString(",")}],""" +
            """"splitPayments":[${List(paymentCount) { "{}" }.joinToString(",")}]}"""
        // Stesso lettore (senza limite di byte) usato per il backup automatico dell'Annulla di «Sostituisci».
        try {
            ImportReader.read(json.toByteArray(), utc, maxBytes = Int.MAX_VALUE)
            fail("atteso TooManyRows")
        } catch (e: ImportReadError) {
            assertEquals(ImportReadError.TooManyRows(ImportLimits.MAX_SPLIT_ROWS + 1, ImportLimits.MAX_SPLIT_ROWS), e)
        }
    }

    // Supporto

    /** Testi finti: ogni testo è il nome della funzione e i suoi argomenti (es. «undoSplitPaymentsRemoved:4»). */
    private val FakeStrings: ImportStrings = Proxy.newProxyInstance(
        ImportStrings::class.java.classLoader,
        arrayOf(ImportStrings::class.java),
    ) { _, method, args -> (listOf(method.name) + (args?.map { it.toString() } ?: emptyList())).joinToString(":") } as ImportStrings

    private class NoopSync : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    /** Archivio in memoria (stesso di ImportSplitsS88Test): la transazione pubblica la copia solo se il blocco riesce. */
    private class MemoryStore : ImportDatabaseStore {
        private var raw = ImportRawStoreSnapshot(emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), emptyList())

        fun mutate(change: (ImportRawStoreSnapshot) -> ImportRawStoreSnapshot) { raw = change(raw) }

        override suspend fun readSnapshot(): ImportRawStoreSnapshot = raw

        override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
            var work = raw
            val session = object : ImportStoreSession {
                override suspend fun readSnapshot() = work
                override suspend fun upsertAccounts(accounts: List<AccountEntity>) { work = work.copy(accounts = merge(work.accounts, accounts) { it.id }) }
                override suspend fun upsertCategories(categories: List<CategoryEntity>) { work = work.copy(categories = merge(work.categories, categories) { it.id }) }
                override suspend fun upsertRules(rules: List<RecurringRuleEntity>) { work = work.copy(recurringRules = merge(work.recurringRules, rules) { it.id }) }
                override suspend fun upsertTransactions(transactions: List<TransactionEntity>) { work = work.copy(transactions = merge(work.transactions, transactions) { it.id }) }
                override suspend fun upsertBudgets(budgets: List<BudgetEntity>) { work = work.copy(budgets = merge(work.budgets, budgets) { it.id }) }
                override suspend fun upsertGoals(goals: List<GoalEntity>) { work = work.copy(goals = merge(work.goals, goals) { it.id }) }
                override suspend fun deleteTransactions(ids: List<String>) { work = work.copy(transactions = work.transactions.filter { it.id !in ids }) }
                override suspend fun deleteBudgets(ids: List<String>) { work = work.copy(budgets = work.budgets.filter { it.id !in ids }) }
                override suspend fun deleteGoals(ids: List<String>) { work = work.copy(goals = work.goals.filter { it.id !in ids }) }
                override suspend fun deleteRules(ids: List<String>) { work = work.copy(recurringRules = work.recurringRules.filter { it.id !in ids }) }
                override suspend fun deleteCategories(ids: List<String>) { work = work.copy(categories = work.categories.filter { it.id !in ids }) }
                override suspend fun deleteAccounts(ids: List<String>) { work = work.copy(accounts = work.accounts.filter { it.id !in ids }) }
                override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
                    work = work.copy(transactions = work.transactions.map { if (it.accountId in accountIds) it.copy(accountId = null) else it })
                }
                override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
                    work = work.copy(budgets = work.budgets.map { if (it.accountId in accountIds) it.copy(accountId = null) else it })
                }
                override suspend fun upsertSplits(splits: List<SplitEntity>) { work = work.copy(splits = merge(work.splits, splits) { it.id }) }
                override suspend fun upsertSplitPayments(payments: List<SplitPaymentEntity>) {
                    work = work.copy(splitPayments = merge(work.splitPayments, payments) { it.id })
                }
                override suspend fun deleteSplits(ids: List<String>) { work = work.copy(splits = work.splits.filter { it.id !in ids }) }
                override suspend fun deleteSplitPayments(ids: List<String>) { work = work.copy(splitPayments = work.splitPayments.filter { it.id !in ids }) }
            }
            val result = block(session)
            raw = work
            return result
        }

        private fun <E> merge(old: List<E>, new: List<E>, key: (E) -> String): List<E> {
            val map = LinkedHashMap<String, E>()
            old.forEach { map[key(it)] = it }
            new.forEach { map[key(it)] = it }
            return map.values.toList()
        }
    }
}
