package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.nio.file.Files
import java.time.ZoneId
import java.time.ZoneOffset

/** Collaudo S-71s4 (prova ai limiti), gemello di `ImportCollaudoS71s4Tests` su iOS. */
class ImportCollaudoS71s4Test {
    private lateinit var tempDir: File

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("bucktrail-import-s71s4").toFile()
    }

    @After
    fun tearDown() {
        tempDir.deleteRecursively()
    }

    private fun read(json: String) = ImportReader.read(json.toByteArray(), ZoneOffset.UTC)

    private fun storage() = ImportBackupStorage(File(tempDir, "import"))

    private fun applier(store: InMemoryImportStore, storage: ImportBackupStorage, beforeSave: (() -> Unit)? = null) =
        ImportApplier(store, storage, NoopSyncCoordinator(), beforeSaveHook = beforeSave)

    private suspend fun importReplace(applier: ImportApplier, json: String) =
        applier.apply(
            ImportPlanner.plan(read(json), applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC),
            userEmail = null,
            currencyCode = "EUR",
        )

    // ---- Importi oltre i centesimi ----

    @Test
    fun amountsAreRoundedToCentsAndReimportIsIdempotent() = runBlocking {
        val json = """
        {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
         "accounts":[{"id":"11111111-1111-4111-8111-111111111111","name":"Conto","type":"Conto Bancario","initialBalance":100.005}],
         "transactions":[{"id":"22222222-2222-4222-8222-222222222222","name":"Caffè","amount":10.999,"type":"Uscita",
           "date":"2026-01-02T10:00:00Z","accountId":"11111111-1111-4111-8111-111111111111"},
           {"id":"33333333-3333-4333-8333-333333333333","name":"Troppo piccolo","amount":0.004,"type":"Uscita",
           "date":"2026-01-02T10:00:00Z"}],
         "goals":[{"id":"44444444-4444-4444-8444-444444444444","name":"Bici","targetAmount":"300.125","currentAmount":0.555}]}
        """
        val file = read(json)
        // Il lettore conserva la precisione; solo l'importo che arrotonda a 0,00 è scartato.
        assertEquals(listOf("10.999"), file.transactions.map { it.amount.toPlainString() })
        assertEquals(listOf(ImportInvalidRow.Reason.INVALID_AMOUNT), file.invalidRows.map { it.reason })

        val store = InMemoryImportStore()
        val applier = applier(store, storage())
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        assertEquals(0, plan.transactionsToCreate.single().amount.compareTo(BigDecimal("11.00")))
        applier.apply(plan, userEmail = null, currencyCode = "EUR")

        val after = applier.snapshotApp(null, "EUR")
        assertEquals(0, after.goals.single().targetAmount.compareTo(BigDecimal("300.13")))
        assertEquals(0, after.goals.single().currentAmount.compareTo(BigDecimal("0.56")))
        assertEquals(0, after.accounts.single().initialBalance.compareTo(BigDecimal("100.01")))
        // Prima: 10.999 ≠ 11.00 a ogni reimport (conflitto in «Aggiungi», aggiornamento inutile in «Sostituisci»).
        for (mode in listOf(ImportMode.ADD, ImportMode.REPLACE)) {
            val again = ImportPlanner.plan(file, after, ImportOptions(mode = mode), ZoneOffset.UTC)
            assertFalse("$mode", again.hasAnyChanges)
            assertEquals("$mode", 0, again.conflictsKeptApp.transactions)
        }
    }

    @Test
    fun csvAmountThatRoundsToZeroIsInvalid() {
        val csv = HEADER + "02/01/2026,Briciola,\"0,004\",Uscita,Altro,Conto,Sì,\n02/01/2026,Centesimo,\"0,005\",Uscita,Altro,Conto,Sì,\n"
        val file = ImportReader.read(csv.toByteArray(), ZoneId.of("Europe/Rome"))
        assertEquals(listOf("Centesimo"), file.transactions.map { it.name })
        assertEquals(listOf(ImportInvalidRow.Reason.INVALID_AMOUNT), file.invalidRows.map { it.reason })
    }

    @Test
    fun csvDateOnDaylightSavingGapIsAccepted() {
        for ((zone, raw) in listOf("America/Sao_Paulo" to "04/11/2018", "America/Santiago" to "03/09/2023", "Asia/Beirut" to "26/03/2023")) {
            val file = ImportReader.read((HEADER + "$raw,Caffè,1.20,Uscita,Altro,Conto,Sì,\n").toByteArray(), ZoneId.of(zone))
            assertTrue(zone, file.invalidRows.isEmpty())
            assertEquals(zone, 1, file.transactions.size)
        }
    }

    // ---- Conto di ripiego con «Sostituisci» ripetuto ----

    @Test
    fun replaceTwiceWithFileWithoutAccountsKeepsTheFallbackAccount() = runBlocking {
        val store = InMemoryImportStore()
        val applier = applier(store, storage())
        importReplace(applier, JSON_A)
        val afterFirst = applier.snapshotApp(null, "EUR")
        assertEquals(listOf(ImportPlanner.fallbackAccountId), afterFirst.accounts.map { it.id })

        val plan = ImportPlanner.plan(read(JSON_B), afterFirst, ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)
        // Prima: il conto di ripiego era sia «da creare» sia «da eliminare» nello stesso piano.
        assertTrue(plan.accountsToDelete.isEmpty())
        assertTrue(plan.accountsToCreate.isEmpty())
        assertEquals(ImportPlanner.fallbackAccountId, plan.transactionsToCreate.single().accountId)
        applier.apply(plan, userEmail = null, currencyCode = "EUR")

        val after = applier.snapshotApp(null, "EUR")
        assertEquals(listOf(ImportPlanner.fallbackAccountId), after.accounts.map { it.id })
        assertEquals(listOf("Secondo"), after.transactions.map { it.name })
        assertEquals(ImportPlanner.fallbackAccountId, after.transactions.single().accountId)
    }

    // ---- Diario precedente durante la transazione (interruzione a metà) ----

    @Test
    fun previousJournalIsNotOnDiskWhileTheNewImportIsSaved() = runBlocking {
        val store = InMemoryImportStore()
        val storage = storage()
        val first = importReplace(applier(store, storage), JSON_A)
        val firstId = first.journal!!.id

        var visibleDuringSave: Boolean? = null
        val second = importReplace(applier(store, storage) { visibleDuringSave = storage.journalFile.exists() }, JSON_B)

        assertEquals(false, visibleDuringSave)
        assertFalse(storage.parkedJournalFile.exists())
        val saved = storage.loadJournal()!!
        assertEquals(second.journal!!.id, saved.id)
        assertNotEquals(firstId, saved.id)
    }

    @Test
    fun failedSaveRestoresThePreviousJournal() = runBlocking {
        val store = InMemoryImportStore()
        val storage = storage()
        val firstId = importReplace(applier(store, storage), JSON_A).journal!!.id

        try {
            importReplace(applier(store, storage) { throw IllegalStateException("disco pieno") }, JSON_B)
            fail("il salvataggio doveva fallire")
        } catch (e: ImportApplyError) {
            assertEquals(ImportApplyError.PersistenceFailed, e)
        }
        assertEquals(firstId, storage.loadJournal()?.id)
        assertFalse(storage.parkedJournalFile.exists())
        assertEquals(listOf("Primo"), applier(store, storage).snapshotApp(null, "EUR").transactions.map { it.name })
    }

    @Test
    fun parkedJournalLeftByACrashIsNeverOfferedForUndo() = runBlocking {
        val store = InMemoryImportStore()
        val storage = storage()
        importReplace(applier(store, storage), JSON_A)
        // Simula la chiusura dell'app dopo `parkJournal()` e la transazione, prima del nuovo diario.
        storage.parkJournal()

        val applier = applier(store, storage)
        assertNull(applier.activeJournal())
        assertNull(applier.inspectUndo())
        try {
            applier.undoLastImport(zone = ZoneOffset.UTC)
            fail("nessun Annulla disponibile")
        } catch (e: ImportApplyError) {
            assertEquals(ImportApplyError.NoUndoAvailable, e)
        }
        val next = importReplace(applier, JSON_B)
        assertNotNull(next.journal)
        assertFalse(storage.parkedJournalFile.exists())
    }

    private companion object {
        const val HEADER = "Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n"
        const val JSON_A = """
        {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
         "transactions":[{"id":"AAAAAAAA-1111-4111-8111-111111111111","name":"Primo","amount":5,"type":"Uscita","date":"2026-01-02T10:00:00Z"}]}
        """
        const val JSON_B = """
        {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
         "transactions":[{"id":"BBBBBBBB-1111-4111-8111-111111111111","name":"Secondo","amount":7,"type":"Uscita","date":"2026-01-03T10:00:00Z"}]}
        """
    }

    // ---- Fakes ----

    private class NoopSyncCoordinator : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    /** Archivio in memoria con transazione «tutto o niente». */
    private class InMemoryImportStore : ImportDatabaseStore {
        private var data = Tables()

        private data class Tables(
            val accounts: LinkedHashMap<String, AccountEntity> = LinkedHashMap(),
            val categories: LinkedHashMap<String, CategoryEntity> = LinkedHashMap(),
            val transactions: LinkedHashMap<String, TransactionEntity> = LinkedHashMap(),
            val rules: LinkedHashMap<String, RecurringRuleEntity> = LinkedHashMap(),
            val budgets: LinkedHashMap<String, BudgetEntity> = LinkedHashMap(),
            val goals: LinkedHashMap<String, GoalEntity> = LinkedHashMap(),
        ) {
            fun copy() = Tables(LinkedHashMap(accounts), LinkedHashMap(categories), LinkedHashMap(transactions), LinkedHashMap(rules), LinkedHashMap(budgets), LinkedHashMap(goals))
            fun snapshot() = ImportRawStoreSnapshot(
                accounts.values.toList(), categories.values.toList(), transactions.values.toList(),
                rules.values.toList(), budgets.values.toList(), goals.values.toList(),
            )
        }

        override suspend fun readSnapshot(): ImportRawStoreSnapshot = data.snapshot()

        override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
            val work = data.copy()
            val session = object : ImportStoreSession {
                override suspend fun readSnapshot() = work.snapshot()
                override suspend fun upsertAccounts(accounts: List<AccountEntity>) { accounts.forEach { work.accounts[it.id] = it } }
                override suspend fun upsertCategories(categories: List<CategoryEntity>) { categories.forEach { work.categories[it.id] = it } }
                override suspend fun upsertRules(rules: List<RecurringRuleEntity>) { rules.forEach { work.rules[it.id] = it } }
                override suspend fun upsertTransactions(transactions: List<TransactionEntity>) { transactions.forEach { work.transactions[it.id] = it } }
                override suspend fun upsertBudgets(budgets: List<BudgetEntity>) { budgets.forEach { work.budgets[it.id] = it } }
                override suspend fun upsertGoals(goals: List<GoalEntity>) { goals.forEach { work.goals[it.id] = it } }
                override suspend fun deleteTransactions(ids: List<String>) { ids.forEach { work.transactions.remove(it) } }
                override suspend fun deleteBudgets(ids: List<String>) { ids.forEach { work.budgets.remove(it) } }
                override suspend fun deleteGoals(ids: List<String>) { ids.forEach { work.goals.remove(it) } }
                override suspend fun deleteRules(ids: List<String>) { ids.forEach { work.rules.remove(it) } }
                override suspend fun deleteCategories(ids: List<String>) { ids.forEach { work.categories.remove(it) } }
                override suspend fun deleteAccounts(ids: List<String>) { ids.forEach { work.accounts.remove(it) } }
                override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
                    val set = accountIds.toSet()
                    work.transactions.replaceAll { _, tx -> if (tx.accountId in set) tx.copy(accountId = null) else tx }
                }
                override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
                    val set = accountIds.toSet()
                    work.budgets.replaceAll { _, b -> if (b.accountId in set) b.copy(accountId = null) else b }
                }
            }
            val result = block(session)
            data = work
            return result
        }
    }
}
