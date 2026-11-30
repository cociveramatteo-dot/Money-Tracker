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
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportInvalidRow.EntityKind
import com.bucktrail.android.domain.importer.ImportInvalidRow.Reason
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonPrimitive
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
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

/**
 * S-88b: correzioni del collaudo su import delle spese divise. Stessi casi e stessa fixture
 * (`backup-v2-splits-s88b.json`) di `ImportSplitsS88bTests.swift` (iOS).
 */
class ImportSplitsS88bTest {
    private lateinit var tempDir: File

    @Before fun setUp() { tempDir = Files.createTempDirectory("bucktrail-s88b-import").toFile() }
    @After fun tearDown() { tempDir.walkBottomUp().forEach { it.delete() } }

    private val utc = ZoneOffset.UTC
    private val now = Instant.parse("2026-11-30T12:00:00Z")
    private fun uuid(s: String) = UUID.fromString(s)
    private val e1 = uuid("E0000000-0000-4000-8000-000000000001")
    private val e2 = uuid("E0000000-0000-4000-8000-000000000002")
    private val s1 = uuid("5A000000-0000-4000-8000-000000000001")
    private val s2 = uuid("5A000000-0000-4000-8000-000000000002")
    private val c1 = uuid("CA000000-0000-4000-8000-000000000001")

    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }.use { it.readBytes() }

    private fun read(name: String): ImportFile = ImportReader.read(fixture(name), utc)

    private fun fileWithSplit(participantsJson: String): ByteArray {
        val quoted = JsonPrimitive(participantsJson).toString()
        return (
            """{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[],"splits":[{""" +
                """"id":"5A000000-0000-4000-8000-000000000001","expenseTransactionId":"E0000000-0000-4000-8000-000000000001",""" +
                """"direction":"credit","schemaVersion":1,"mode":"equal","includeMe":true,"participantsJSON":$quoted,""" +
                """"createdAt":"2026-11-09T19:05:00Z"}]}"""
            ).toByteArray(Charsets.UTF_8)
    }

    // M1

    @Test fun replaceRejectsSecondSplitOnSameExpense() {
        val plan = ImportPlanner.plan(read("backup-v2-splits-s88b.json"), ImportAppSnapshot(),
            ImportOptions(mode = ImportMode.REPLACE), utc)
        assertEquals(listOf(s1), plan.splitsToCreate.map { it.id })
        assertFalse(plan.splitsToCreate.any { it.id == s2 })
        assertTrue(plan.warnings.contains(ImportWarning.SplitsSkipped(1)))
        assertEquals(listOf(c1), plan.splitPaymentsToCreate.map { it.id })
    }

    // M2

    @Test fun replaceKeepsSplitMovedToSurvivingExpense() {
        val date = Instant.ofEpochSecond(1_700_000_000)
        val onA = SplitSnapshot(id = s1, expenseTransactionId = e1, participantsJson = "[]")
        val onB = SplitSnapshot(id = s1, expenseTransactionId = e2, participantsJson = "[]")
        val payment = SplitPaymentSnapshot(id = c1, splitId = s1, kind = SplitLimits.PAYMENT_KIND_OFFSET, amount = BigDecimal("5"), date = date)
        val plan = ImportPlanner.planSplits(
            fileSplits = listOf(onB), filePayments = listOf(payment), appSplits = listOf(onA), appPayments = listOf(payment),
            resultingTransactionIds = setOf(e2), deletedTransactionIds = setOf(e1),
            mode = ImportMode.REPLACE, conflictResolution = ImportConflictResolution.KEEP_APP,
        )
        assertEquals(listOf(onB), plan.splitsToUpdate)
        assertTrue(plan.splitsToDelete.isEmpty())
        assertTrue(plan.paymentsToDelete.isEmpty())
        assertEquals(1, plan.alreadyPresentPayments)
    }

    // L1/B3

    @Test fun readerRejectsOversizedParticipantsJson() {
        val big = "a".repeat(SplitLimits.MAX_PARTICIPANTS_JSON_BYTES + 1)
        val rejected = ImportReader.read(fileWithSplit(big), utc)
        assertTrue(rejected.splits.isEmpty())
        assertEquals(listOf(ImportInvalidRow(EntityKind.SPLIT, 0, Reason.INVALID_FIELDS)), rejected.invalidRows)

        // Limite in byte UTF-8: 22.000 «€» (3 byte ciascuno) superano 64 KiB pur essendo pochi caratteri.
        assertTrue(ImportReader.read(fileWithSplit("€".repeat(22_000)), utc).splits.isEmpty())

        val ok = "a".repeat(SplitLimits.MAX_PARTICIPANTS_JSON_BYTES)
        assertEquals(1, ImportReader.read(fileWithSplit(ok), utc).splits.size)
    }

    @Test fun readerTruncatesParticipantNames() {
        val split = read("backup-v2-splits-s88b.json").splits.first { it.id == s1 }
        val participant = SplitParticipantCodec.decode(split.participantsJson)!!.first()
        assertEquals("Bartolomeo Massimiliano Ferdinando Rossi", participant.name)
        assertEquals(SplitLimits.MAX_PARTICIPANT_NAME_LENGTH, participant.name.length)
    }

    // B2

    @Test fun readerRejectsExtremeDecimals() {
        val file = read("backup-v2-splits-s88b.json")
        assertEquals(listOf(c1), file.splitPayments.map { it.id })
        assertEquals(
            setOf(
                ImportInvalidRow(EntityKind.SPLIT_PAYMENT, 1, Reason.INVALID_AMOUNT),
                ImportInvalidRow(EntityKind.SPLIT_PAYMENT, 2, Reason.INVALID_AMOUNT),
            ),
            file.invalidRows.toSet(),
        )
        assertEquals(0, BigDecimal("0.000001").compareTo(ImportReader.parseSplitAmount(ExactJsonValue.Num("0.000001"))))
        assertNull(ImportReader.parseSplitAmount(ExactJsonValue.Num("0.0000009")))
        assertEquals(0, BigDecimal.ZERO.compareTo(ImportReader.parseSplitAmount(ExactJsonValue.Num("0"))))
        assertNotNull(ImportReader.parseSplitAmount(ExactJsonValue.Str("12345678901234567890123456789012345678")))
        assertNull(ImportReader.parseSplitAmount(ExactJsonValue.Str("123456789012345678901234567890123456789")))
    }

    // Divisione esistente illeggibile

    @Test fun unreadableExistingSplitIsJournaledAsCreated() = runBlocking {
        val store = MemoryStore()
        val applier = ImportApplier(store, ImportBackupStorage(File(tempDir, UUID.randomUUID().toString())), NoopSync())
        val file = read("backup-v2-splits.json")
        suspend fun import(f: ImportFile, mode: ImportMode) = applier.apply(
            ImportPlanner.plan(f, applier.snapshotApp(null, "EUR"), ImportOptions(mode = mode), utc),
            userEmail = null, currencyCode = "EUR", now = now,
        )
        import(file.copy(splits = emptyList(), splitPayments = emptyList()), ImportMode.REPLACE)
        // Nell'app c'è già una riga con l'id di S1 ma illeggibile (spesa non valida): `toSnapshot()` == null.
        store.mutate { it.copy(splits = it.splits + SplitEntity(id = s1.toString(), expenseTransactionId = "rotto")) }

        val result = import(file, ImportMode.ADD)
        val journal = result.journal!!
        assertTrue(s1 in journal.createdSplitIds)
        assertTrue(journal.previousSplits.none { it.id == s1 })

        applier.undoLastImport(now = now, zone = utc)
        assertTrue(store.readSplits().none { UUID.fromString(it.id) == s1 })
    }

    // Supporto (stesso archivio in memoria di ImportSplitsS88Test)

    private class NoopSync : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    /** Archivio in memoria: la transazione lavora su una copia e la pubblica solo se il blocco riesce (come Room). */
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
