package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID

/**
 * S-71s6 (gemello di `ImportAccountLinkS71s1Tests.replaceThenUndoKeepsLinksAndInverseExact` su iOS):
 * l'Annulla di un Sostituisci riporta esattamente lo stato di prima, anche i movimenti senza conto
 * (nil resta nil). L'import normale continua a usare il conto di ripiego.
 */
class ImportUndoReplaceS71s6Test {
    private lateinit var tempDir: File

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("bucktrail-import-s71s6").toFile()
    }

    @After
    fun tearDown() {
        tempDir.deleteRecursively()
    }

    @Test
    fun replaceThenUndoKeepsTransactionsWithoutAccountWithoutAccount() = runBlocking {
        val store = InMemoryImportStore()
        val t = Instant.parse("2026-01-01T08:00:00Z").toEpochMilli()
        store.seed(
            // Id in minuscolo come li salva Room (UUID.toString()).
            accounts = listOf(AccountEntity(ACC_A.lowercase(), "A", createdAt = t), AccountEntity(ACC_B.lowercase(), "B", createdAt = t)),
            transactions = listOf(1 to ACC_A, 2 to ACC_A, 3 to ACC_B, 4 to null, 5 to null).map { (n, acc) ->
                TransactionEntity(
                    id = tx(n).lowercase(), accountId = acc?.lowercase(), name = "t$n", amountCents = n * 100L, type = "Uscita",
                    category = "Cibo", categoryIcon = "fork.knife",
                    date = Instant.parse("2026-11-${10 + n}T18:30:00Z").toEpochMilli(), createdAt = t,
                )
            },
        )
        val before = store.txAccounts()

        val applier = ImportApplier(store, ImportBackupStorage(File(tempDir, "backups")), NoopSyncCoordinator())
        // Sostituisci: B sparisce, 1 e 4 eliminati, 3 passa ad A, 5 resta senza conto, 9 nuovo su A.
        val file = file(
            accounts = listOf(accJson(ACC_A, "A")),
            txs = listOf(txJson(2, ACC_A, "t2x"), txJson(3, ACC_A, "t3x"), txJson(5, null, "t5x"), txJson(9, ACC_A, "t9")),
        )
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)
        applier.apply(plan, userEmail = null, currencyCode = "EUR")
        val after = store.txAccounts()
        assertEquals(ACC_A, after[tx(3)])
        assertEquals(setOf(tx(2), tx(3), tx(5), tx(9)), after.keys)

        applier.undoLastImport(zone = ZoneOffset.UTC)
        val undone = store.txAccounts()
        assertNull(undone[tx(4)])
        assertNull(undone[tx(5)])
        assertEquals(before, undone)
        assertEquals(setOf(ACC_A, ACC_B), store.readSnapshot().accounts.map { it.id.uppercase() }.toSet())
    }

    @Test
    fun plannerKeepsMissingAccountsOnlyForRestore() {
        val file = file(
            accounts = listOf(accJson(ACC_A, "A")),
            txs = listOf(txJson(1, ACC_A, "t1"), txJson(2, null, "t2")),
        )
        val empty = ImportAppSnapshot()
        val restore = ImportPlanner.plan(
            file, empty, ImportOptions(mode = ImportMode.REPLACE, preservesMissingTransactionAccounts = true), ZoneOffset.UTC,
        ).transactionsToCreate.associate { it.id.toString() to it.accountId?.toString() }
        assertEquals(ACC_A.lowercase(), restore[tx(1).lowercase()]?.lowercase())
        assertNull(restore[tx(2).lowercase()])

        val normal = ImportPlanner.plan(file, empty, ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)
            .transactionsToCreate.associate { it.id.toString() to it.accountId?.toString() }
        assertEquals(ACC_A.lowercase(), normal[tx(2).lowercase()]?.lowercase())
    }

    // ---- Dati di prova ----

    private companion object {
        const val ACC_A = "A1000000-0000-4000-8000-0000000000AA"
        const val ACC_B = "A1000000-0000-4000-8000-0000000000BB"
        fun tx(n: Int) = "D1000000-0000-4000-8000-" + "%012d".format(n)
    }

    private fun txJson(n: Int, account: String?, name: String): String {
        val acc = account?.let { "\"$it\"" } ?: "null"
        return """
        {"accountId": $acc, "amount": $n, "category": "Cibo", "categoryIcon": "fork.knife",
         "createdAt": "2026-11-20T18:31:00Z", "date": "2026-11-${10 + n}T18:30:00Z", "id": "${tx(n)}",
         "isDone": true, "isFixed": false, "isTransfer": false, "name": "$name", "notes": "",
         "recurringFrequency": "", "templateId": "", "transferGroupId": "", "type": "Uscita"}
        """
    }

    private fun accJson(id: String, name: String) = """
        {"colorHex": "1F7A4D", "createdAt": "2026-01-01T08:00:00Z", "id": "$id", "initialBalance": 0,
         "isArchived": false, "isExcludedFromTotal": false, "name": "$name", "sortOrder": 0, "type": "Conto Bancario"}
    """

    private fun file(accounts: List<String>, txs: List<String>): ImportFile {
        val json = """
        {"accounts": [${accounts.joinToString(",")}], "app": "Bucktrail", "budgets": [], "categories": [],
         "currencyCode": "EUR", "exportedAt": "2026-11-29T10:00:00Z", "formatVersion": 2, "goals": [],
         "platform": "ios", "recurringRules": [], "transactions": [${txs.joinToString(",")}], "userEmail": null}
        """
        return ImportReader.read(json.toByteArray(), ZoneOffset.UTC)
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

        fun seed(accounts: List<AccountEntity>, transactions: List<TransactionEntity>) {
            accounts.forEach { data.accounts[it.id] = it }
            transactions.forEach { data.transactions[it.id] = it }
        }

        /** Movimento → conto, con id normalizzati in maiuscolo per confrontare stati diversi. */
        fun txAccounts(): Map<String, String?> =
            data.transactions.values.associate { it.id.uppercase() to it.accountId?.uppercase() }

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
