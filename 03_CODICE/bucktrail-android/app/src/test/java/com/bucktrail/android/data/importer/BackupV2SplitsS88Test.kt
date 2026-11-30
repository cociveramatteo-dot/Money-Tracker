package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID

/** S-88 fase 1: spese divise nel backup v2 (chiavi opzionali `splits`/`splitPayments`, formatVersion 2) e nome file. */
class BackupV2SplitsS88Test {
    private lateinit var tempDir: File

    @Before fun setUp() { tempDir = Files.createTempDirectory("bucktrail-s88").toFile() }
    @After fun tearDown() { tempDir.walkBottomUp().forEach { it.delete() } }

    private fun uuid(suffix: String) = UUID.fromString("00000000-0000-0000-0000-0000000000$suffix")
    private fun ms(iso: String) = Instant.parse(iso).toEpochMilli()
    private val at = Instant.parse("2026-11-30T10:00:00Z")

    private val account = AccountEntity("acc-1", "Conto", "Conto Bancario", 0, createdAt = 0)
    private val expense = TransactionEntity(uuid("e1").toString(), "acc-1", "Cena", 10_000, "Uscita", "Svago", date = ms("2026-11-09T11:00:00Z"), isDone = true, createdAt = 0)
    private val split = SplitEntity.fromParticipants(
        uuid("e1").toString(),
        listOf(SplitParticipantSnapshot(uuid("b1"), "Marco", BigDecimal("33.33"), null, 0)),
        id = uuid("a1").toString(), mode = SplitLimits.MODE_CUSTOM, createdAt = ms("2026-11-09T11:00:00Z"),
    )
    private val broken = SplitEntity(
        id = uuid("a2").toString(), expenseTransactionId = uuid("e2").toString(), participantsJson = "{rotto",
        archivedAt = ms("2026-11-15T08:00:00Z"), createdAt = ms("2026-11-10T11:00:00Z"),
    )
    private val money = SplitPaymentEntity(
        id = uuid("c1").toString(), splitId = uuid("a1").toString(), participantId = uuid("b1").toString(), amount = "0.01",
        transactionId = uuid("e3").toString(), date = ms("2026-11-12T11:00:00Z"), createdAt = ms("2026-11-12T11:00:00Z"),
    )
    private val offset = SplitPaymentEntity(
        id = uuid("c2").toString(), splitId = uuid("a1").toString(), participantId = null, kind = SplitLimits.PAYMENT_KIND_OFFSET,
        amount = "33.32", transactionId = null, date = ms("2026-11-13T11:00:00Z"), createdAt = ms("2026-11-13T11:00:00Z"),
    )

    private fun v2(splits: List<SplitEntity>? = null, payments: List<SplitPaymentEntity>? = null): String =
        if (splits == null && payments == null) {
            JsonExport.buildV2(listOf(account), listOf(expense), emptyList(), emptyList(), emptyList(), emptyList(), at, null, "EUR")
        } else {
            JsonExport.buildV2(listOf(account), listOf(expense), emptyList(), emptyList(), emptyList(), emptyList(), at, null, "EUR",
                splits = splits.orEmpty(), splitPayments = payments.orEmpty())
        }

    @Test fun fileNameMatchesIos() {
        assertEquals("i-miei-dati-bucktrail.json", JsonExport.FILE_NAME)
    }

    @Test fun backupWithoutSplitsIsByteIdenticalAndOmitsKeys() {
        val before = v2()
        assertEquals(before, v2(emptyList(), emptyList()))
        val root = Json.parseToJsonElement(before) as JsonObject
        assertFalse("splits" in root)
        assertFalse("splitPayments" in root)
        assertEquals("2", root["formatVersion"]!!.jsonPrimitive.content)
    }

    @Test fun backupWithSplitsUsesSplitExportRecordsAndStreamsIdentically() {
        val json = v2(listOf(broken, split), listOf(offset, money))
        val root = Json.parseToJsonElement(json) as JsonObject
        assertEquals("2", root["formatVersion"]!!.jsonPrimitive.content)
        // Stessi record del formato S-80o (JsonExport.build con spese divise).
        val legacy = Json.parseToJsonElement(
            JsonExport.build(listOf(account), listOf(expense), emptyList(), emptyList(), at, null, listOf(broken, split), listOf(offset, money)),
        ) as JsonObject
        assertEquals(legacy["splits"], root["splits"])
        assertEquals(legacy["splitPayments"], root["splitPayments"])

        val splits = root["splits"]!!.jsonArray.map { it.jsonObject }
        assertEquals(listOf(uuid("a1"), uuid("a2")).map { it.toString().uppercase() }, splits.map { it["id"]!!.jsonPrimitive.content })
        assertEquals(JsonPrimitive("{rotto"), splits[1]["participantsJSON"])
        assertNull(splits[0]["participantsJSON"])
        assertTrue(json.contains("\"owed\" : 33.33"))
        val payments = root["splitPayments"]!!.jsonArray.map { it.jsonObject }
        assertEquals("0.01", payments[0]["amount"]!!.jsonPrimitive.content)
        assertFalse(payments[0]["amount"]!!.jsonPrimitive.isString)
        assertNull(payments[1]["transactionId"])

        val streamed = StringBuilder().also {
            JsonExport.writeV2(it, listOf(account), listOf(expense), emptyList(), emptyList(), emptyList(), emptyList(), at, null, "EUR",
                splits = listOf(broken, split), splitPayments = listOf(offset, money))
        }.toString()
        assertEquals(json, streamed)
        // Andata e ritorno del testo: rileggere e riscrivere non cambia nulla.
        assertEquals(root, Json.parseToJsonElement(streamed))
    }

    @Test fun automaticBackupBeforeImportContainsSplits() = runBlocking {
        val store = FixedStore(ImportRawStoreSnapshot(listOf(account), emptyList(), listOf(expense), emptyList(), emptyList(), emptyList(),
            splits = listOf(split, broken), splitPayments = listOf(money, offset)))
        val storage = ImportBackupStorage(File(tempDir, "auto"))
        val applier = ImportApplier(store, storage, NoopSyncCoordinator())
        val file = ImportReader.read(fixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val result = applier.apply(plan, userEmail = null, currencyCode = "EUR", now = at)
        val backup = String(storage.readBackupData(result.backupFileName!!), Charsets.UTF_8)
        val expected = JsonExport.buildV2(listOf(account), listOf(expense), emptyList(), emptyList(), emptyList(), emptyList(), at, null, "EUR",
            splits = listOf(split, broken), splitPayments = listOf(money, offset))
        assertEquals(expected, backup)
        assertTrue(backup.contains("\"splitPayments\""))
    }

    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }.use { it.readBytes() }

    private class NoopSyncCoordinator : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    /** Archivio minimo: la lettura restituisce lo stato iniziale (con spese divise); le scritture si applicano a una copia. */
    private class FixedStore(private var raw: ImportRawStoreSnapshot) : ImportDatabaseStore {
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
