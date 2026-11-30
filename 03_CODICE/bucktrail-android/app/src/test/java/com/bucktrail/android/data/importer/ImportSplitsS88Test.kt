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
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.SplitStatus
import com.bucktrail.android.domain.SplitTxSnapshot
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportInvalidRow.EntityKind
import com.bucktrail.android.domain.importer.ImportInvalidRow.Reason
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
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
 * S-88 fase 2: import delle spese divise (lettura, piano Aggiungi/Sostituisci, cascata I-S1, Annulla,
 * incassi immutabili, diari vecchi). Stessi casi e stesse fixture di `ImportSplitsS88Tests.swift` (iOS).
 */
class ImportSplitsS88Test {
    private lateinit var tempDir: File

    @Before fun setUp() { tempDir = Files.createTempDirectory("bucktrail-s88-import").toFile() }
    @After fun tearDown() { tempDir.walkBottomUp().forEach { it.delete() } }

    private val utc = ZoneOffset.UTC
    private val now = Instant.parse("2026-11-30T12:00:00Z")
    private fun uuid(s: String) = UUID.fromString(s)
    private val e1 = uuid("E0000000-0000-4000-8000-000000000001")
    private val e2 = uuid("E0000000-0000-4000-8000-000000000002")
    private val s1 = uuid("5A000000-0000-4000-8000-000000000001")
    private val s2 = uuid("5A000000-0000-4000-8000-000000000002")
    private val s3 = uuid("5A000000-0000-4000-8000-000000000003")
    private val s4 = uuid("5A000000-0000-4000-8000-000000000004")
    private val c1 = uuid("CA000000-0000-4000-8000-000000000001")

    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }.use { it.readBytes() }

    private fun read(name: String): ImportFile = ImportReader.read(fixture(name), utc)

    private class Env(val store: MemoryStore, val applier: ImportApplier)

    private fun makeEnv(): Env {
        val store = MemoryStore()
        return Env(store, ImportApplier(store, ImportBackupStorage(File(tempDir, UUID.randomUUID().toString())), NoopSync()))
    }

    private suspend fun Env.state(): ImportAppSnapshot = applier.snapshotApp(null, "EUR")

    private suspend fun Env.import(
        file: ImportFile,
        mode: ImportMode,
        resolution: ImportConflictResolution = ImportConflictResolution.KEEP_APP,
    ): ImportApplyResult {
        val plan = ImportPlanner.plan(file, state(), ImportOptions(mode = mode, conflictResolution = resolution), utc)
        return applier.apply(plan, userEmail = null, currencyCode = "EUR", now = now)
    }

    private fun txSnapshots(app: ImportAppSnapshot) = app.transactions.map {
        SplitTxSnapshot(it.id, it.amount, it.type, it.date, it.isDone, it.isTransfer, it.templateId, it.recurringFrequency, it.accountId)
    }

    private fun index(splits: List<SplitSnapshot>, payments: List<SplitPaymentSnapshot>, app: ImportAppSnapshot) =
        SplitIndex.build(splits, payments, txSnapshots(app))

    /** Importi confrontati senza la scala (Room li salva come testo). */
    private fun List<SplitPaymentSnapshot>.canonical() = map { it.copy(amount = it.amount.stripTrailingZeros()) }.toSet()

    /** I-S1: ogni split punta a un movimento esistente; ogni incasso a uno split esistente; ogni «money» a un movimento. */
    private fun assertCoherent(app: ImportAppSnapshot) {
        val txIds = app.transactions.map { it.id }.toSet()
        val splitIds = app.splits.map { it.id }.toSet()
        assertTrue(app.splits.all { it.expenseTransactionId in txIds })
        assertTrue(app.splitPayments.all { it.splitId in splitIds })
        assertTrue(app.splitPayments.all { it.kind != SplitLimits.PAYMENT_KIND_MONEY || it.transactionId in txIds })
    }

    // Lettura

    @Test fun readerParsesSplits() {
        val file = read("backup-v2-splits.json")
        assertTrue(file.invalidRows.isEmpty())
        assertFalse(file.warnings.any { it is ImportWarning.UnknownFutureFeaturesPresent })
        assertEquals(4, file.splits.size)
        assertEquals(3, file.splitPayments.size)
        assertEquals("{rotto", file.splits.first { it.id == s4 }.participantsJson)
        val custom = file.splits.first { it.id == s2 }
        assertEquals(SplitLimits.MODE_CUSTOM, custom.mode)
        val luca = SplitParticipantCodec.decode(custom.participantsJson)!!.single()
        assertEquals(0, BigDecimal("25").compareTo(luca.owed))
        assertEquals(Instant.parse("2026-11-20T10:00:00Z"), luca.settledAt)
        assertEquals(SplitParticipantCodec.encode(SplitParticipantCodec.decode(custom.participantsJson)!!), custom.participantsJson)
        assertEquals(s3, file.splits.single { it.archivedAt != null }.id)
        assertEquals(BigDecimal("33.33"), file.splitPayments.first { it.id == c1 }.amount)
        assertTrue(file.splitPayments.any { it.participantId == null && it.amount == BigDecimal("0.01") })
    }

    @Test fun readerOrphansAndInvalidRows() {
        val file = read("backup-v2-splits-orphans.json")
        assertEquals(listOf(s1, uuid("5A000000-0000-4000-8000-000000000005")), file.splits.map { it.id })
        assertEquals(4, file.splitPayments.size)
        assertEquals(
            setOf(
                ImportInvalidRow(EntityKind.SPLIT, 2, Reason.INVALID_FIELDS),
                ImportInvalidRow(EntityKind.SPLIT, 3, Reason.DUPLICATE_ID_IN_FILE),
                ImportInvalidRow(EntityKind.SPLIT_PAYMENT, 3, Reason.INVALID_FIELDS),
                ImportInvalidRow(EntityKind.SPLIT_PAYMENT, 4, Reason.DUPLICATE_ID_IN_FILE),
            ),
            file.invalidRows.toSet(),
        )
        assertEquals(4, file.invalidRows.size)
    }

    @Test fun readerRejectsMalformedSplits() {
        val json = """{"formatVersion":2,"exportedAt":"2026-11-30T10:00:00Z","transactions":[],"splits":{}}"""
        try {
            ImportReader.read(json.toByteArray(), utc)
            throw AssertionError("atteso MalformedJson")
        } catch (e: ImportReadError.MalformedJson) {
            assertNotNull(e)
        }
    }

    // Piano

    @Test fun addSkipsOrphans() {
        val plan = ImportPlanner.plan(read("backup-v2-splits-orphans.json"), ImportAppSnapshot(), ImportOptions(mode = ImportMode.ADD), utc)
        assertEquals(listOf(s1), plan.splitsToCreate.map { it.id })
        assertEquals(listOf(c1), plan.splitPaymentsToCreate.map { it.id })
        assertTrue(ImportWarning.SplitsSkipped(1) in plan.warnings)
        assertTrue(ImportWarning.SplitPaymentsSkipped(3) in plan.warnings)
        assertCoherent(ImportPlanner.applying(plan, ImportAppSnapshot()))
    }

    @Test fun addConflictRules() {
        val file = read("backup-v2-splits.json")
        val empty = ImportPlanner.applying(
            ImportPlanner.plan(file, ImportAppSnapshot(), ImportOptions(mode = ImportMode.ADD), utc), ImportAppSnapshot(),
        )
        val split1 = empty.splits.first { it.id == s1 }
        val changedS1 = split1.copy(
            includeMe = false,
            participantsJson = SplitParticipantCodec.encode(listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Zoe", order = 0))),
        )
        val pay1 = empty.splitPayments.first { it.id == c1 }
        val app = empty.copy(
            splits = empty.splits.map { if (it.id == s1) changedS1 else it },
            splitPayments = empty.splitPayments.map { if (it.id == c1) pay1.copy(amount = BigDecimal("99")) else it },
        )

        val keep = ImportPlanner.plan(file, app, ImportOptions(mode = ImportMode.ADD), utc)
        assertTrue(keep.splitsToUpdate.isEmpty() && keep.splitsToCreate.isEmpty() && keep.splitPaymentsToCreate.isEmpty())
        assertEquals(1, keep.conflictsKeptApp.splits)

        val use = ImportPlanner.plan(file, app, ImportOptions(mode = ImportMode.ADD, conflictResolution = ImportConflictResolution.USE_FILE), utc)
        val updated = use.splitsToUpdate.single()
        assertTrue(updated.includeMe)
        assertEquals(split1.participantsJson, updated.participantsJson)
        assertEquals(split1.expenseTransactionId, updated.expenseTransactionId)
        assertEquals(split1.createdAt, updated.createdAt)
        assertTrue(use.splitPaymentsToCreate.isEmpty() && use.splitPaymentsToDelete.isEmpty()) // I-S4
        assertEquals(BigDecimal("99"), ImportPlanner.applying(use, app).splitPayments.first { it.id == c1 }.amount)

        // Lo split del file punta a un'altra spesa -> mai spostato.
        val moved = ImportAppSnapshot(transactions = empty.transactions, splits = listOf(SplitSnapshot(s1, e2, participantsJson = "[]")))
        val movedPlan = ImportPlanner.plan(file, moved, ImportOptions(mode = ImportMode.ADD, conflictResolution = ImportConflictResolution.USE_FILE), utc)
        assertFalse(movedPlan.splitsToUpdate.any { it.id == s1 })
        assertFalse(movedPlan.splitPaymentsToCreate.any { it.splitId == s1 })
        assertTrue(movedPlan.warnings.any { it is ImportWarning.SplitsSkipped })

        // Spesa già divisa nell'app con un altro split -> niente doppione.
        val other = ImportAppSnapshot(transactions = empty.transactions, splits = listOf(SplitSnapshot(UUID.randomUUID(), e1, participantsJson = "[]")))
        val dupPlan = ImportPlanner.plan(file, other, ImportOptions(mode = ImportMode.ADD), utc)
        assertFalse(dupPlan.splitsToCreate.any { it.expenseTransactionId == e1 })
        assertEquals(3, dupPlan.splitsToCreate.size)
    }

    @Test fun replaceUsesFileAsTruth() {
        val file = read("backup-v2-splits.json")
        val withSplits = ImportPlanner.applying(
            ImportPlanner.plan(file, ImportAppSnapshot(), ImportOptions(mode = ImportMode.ADD), utc), ImportAppSnapshot(),
        )
        val noSplits = ImportPlanner.plan(read("backup-v2-full.json"), withSplits, ImportOptions(mode = ImportMode.REPLACE), utc)
        assertEquals(withSplits.splits.map { it.id }.toSet(), noSplits.splitsToDelete.toSet())
        assertEquals(withSplits.splitPayments.map { it.id }.toSet(), noSplits.splitPaymentsToDelete.toSet())
        assertTrue(ImportWarning.SplitsWillBeRemoved(4) in noSplits.warnings)
        assertCoherent(ImportPlanner.applying(noSplits, withSplits))

        val extraSplit = SplitSnapshot(UUID.randomUUID(), e2, participantsJson = "[]")
        val extraPayment = SplitPaymentSnapshot(UUID.randomUUID(), s1, kind = SplitLimits.PAYMENT_KIND_OFFSET, amount = BigDecimal.ONE, date = now)
        val drifted = withSplits.copy(
            splits = withSplits.splits.map { if (it.id == s1) it.copy(includeMe = false) else it } + extraSplit,
            splitPayments = withSplits.splitPayments + extraPayment,
        )
        val plan = ImportPlanner.plan(file, drifted, ImportOptions(mode = ImportMode.REPLACE), utc)
        val result = ImportPlanner.applying(plan, drifted)
        assertEquals(file.splits.toSet(), result.splits.toSet())
        assertEquals(file.splitPayments.toSet(), result.splitPayments.toSet())
        assertTrue(ImportWarning.SplitsWillBeRemoved(1) in plan.warnings)
    }

    @Test fun cascadeOnlyForThisOperation() {
        val tx = ImportTransactionSnapshot(UUID.randomUUID(), name = "Vecchia", amount = BigDecimal.TEN, type = "Uscita", date = now, createdAt = now)
        val split = SplitSnapshot(UUID.randomUUID(), tx.id, participantsJson = "[]")
        val payment = SplitPaymentSnapshot(UUID.randomUUID(), split.id, kind = SplitLimits.PAYMENT_KIND_OFFSET, amount = BigDecimal.ONE, date = now)
        val waiting = SplitSnapshot(UUID.randomUUID(), UUID.randomUUID(), participantsJson = "[]") // spesa non ancora arrivata
        val app = ImportAppSnapshot(transactions = listOf(tx), splits = listOf(split, waiting), splitPayments = listOf(payment))

        val add = ImportPlanner.plan(read("backup-v2-splits.json"), app, ImportOptions(mode = ImportMode.ADD), utc)
        assertTrue(add.splitsToDelete.isEmpty() && add.splitPaymentsToDelete.isEmpty())

        val cascade = ImportPlanner.cascadeDeletions(app.splits, app.splitPayments, setOf(tx.id), emptySet())
        assertEquals(setOf(split.id), cascade.splitIds)
        assertEquals(setOf(payment.id), cascade.paymentIds)
    }

    @Test fun archiveWithoutSplitsSkipsThem() {
        val plan = ImportPlanner.plan(read("backup-v2-splits.json"), ImportAppSnapshot(supportsSplits = false), ImportOptions(mode = ImportMode.ADD), utc)
        assertTrue(ImportWarning.UnknownFutureFeaturesPresent(listOf("splitPayments", "splits")) in plan.warnings)
        assertTrue(plan.splitsToCreate.isEmpty() && plan.splitPaymentsToCreate.isEmpty())
    }

    // Archivio (store in memoria con la stessa transazione dell'applicatore)

    @Test fun roundTripIntoEmptyStore() = runBlocking {
        val env = makeEnv()
        val data = fixture("backup-v2-splits.json")
        val file = ImportReader.read(data, utc)
        val result = env.import(file, ImportMode.REPLACE)
        assertEquals(4, result.counts.created.splits)
        assertEquals(3, result.counts.created.splitPayments)

        val app = env.state()
        assertCoherent(app)
        assertEquals(file.splits.toSet(), app.splits.toSet())
        assertEquals(file.splitPayments.canonical(), app.splitPayments.canonical())
        assertEquals("{rotto", app.splits.first { it.id == s4 }.participantsJson)
        val fromStore = index(app.splits, app.splitPayments, app)
        val fromFile = index(file.splits, file.splitPayments, app)
        assertEquals(fromFile.resultsBySplitId, fromStore.resultsBySplitId)
        val open = fromStore.result(s1)!!
        assertTrue(open.isValid && open.status == SplitStatus.OPEN)
        assertEquals(SplitStatus.SETTLED, fromStore.result(s2)!!.status)
        assertEquals(SplitStatus.ARCHIVED, fromStore.result(s3)!!.status)

        // Il backup prodotto dall'app ha le stesse spese divise della fixture (che iOS produce e legge uguale).
        val raw = env.store.readSnapshot()
        val exported = JsonExport.buildV2(raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules,
            now, null, "EUR", splits = raw.splits, splitPayments = raw.splitPayments)
        val mine = Json.parseToJsonElement(exported) as JsonObject
        val source = Json.parseToJsonElement(String(data, Charsets.UTF_8)) as JsonObject
        assertEquals(source["splits"], mine["splits"])
        assertEquals(source["splitPayments"], mine["splitPayments"])

        // Reimportare il proprio export non cambia nulla.
        val again = ImportPlanner.plan(ImportReader.read(exported.toByteArray(), utc), app, ImportOptions(mode = ImportMode.ADD), utc)
        assertFalse(again.hasAnyChanges)
    }

    @Test fun undoAddRestoresExactly() = runBlocking {
        val env = makeEnv()
        val file = read("backup-v2-splits.json")
        val seed = file.copy(
            transactions = file.transactions.filter { it.id == e1 },
            splits = file.splits.filter { it.id == s1 }.map { it.copy(includeMe = false) },
            splitPayments = emptyList(),
            categories = emptyList(), recurringRules = emptyList(), budgets = emptyList(), goals = emptyList(),
        )
        env.import(seed, ImportMode.REPLACE)
        val before = env.state()

        val result = env.import(file, ImportMode.ADD, ImportConflictResolution.USE_FILE)
        assertEquals(1, result.counts.updated.splits)
        assertEquals(3, result.counts.created.splits)
        assertEquals(1, result.journal!!.previousSplits.size)

        // Dopo l'import l'utente registra un incasso sullo split importato S2.
        env.store.mutate { it.copy(splitPayments = it.splitPayments + SplitPaymentEntity(splitId = s2.toString(), kind = SplitLimits.PAYMENT_KIND_OFFSET, amount = "5")) }

        val preview = env.applier.inspectUndo(now)!!
        assertEquals(3, preview.removedSplitsCount)
        env.applier.undoLastImport(now = now, zone = utc)
        val after = env.state()
        assertCoherent(after)
        assertEquals(before.splits.toSet(), after.splits.toSet())
        assertEquals(before.splitPayments.canonical(), after.splitPayments.canonical())
        assertEquals(before.transactions.map { it.id }.toSet(), after.transactions.map { it.id }.toSet())
    }

    @Test fun undoReplaceAndImmutablePayments() = runBlocking {
        val env = makeEnv()
        env.import(read("backup-v2-splits.json"), ImportMode.REPLACE)
        val before = env.state()

        val original = read("backup-v2-splits.json")
        val tampered = original.copy(splitPayments = original.splitPayments.map { if (it.id == c1) it.copy(amount = BigDecimal("99")) else it })
        env.import(tampered, ImportMode.ADD, ImportConflictResolution.USE_FILE)
        env.import(tampered, ImportMode.REPLACE)
        assertEquals(0, BigDecimal("33.33").compareTo(env.state().splitPayments.first { it.id == c1 }.amount))

        val result = env.import(read("backup-v2-full.json"), ImportMode.REPLACE)
        assertEquals(4, result.counts.deleted.splits)
        assertEquals(3, result.counts.deleted.splitPayments)
        val emptied = env.state()
        assertTrue(emptied.splits.isEmpty() && emptied.splitPayments.isEmpty())
        env.applier.undoLastImport(now = now, zone = utc)
        val restored = env.state()
        assertCoherent(restored)
        assertEquals(before.splits.toSet(), restored.splits.toSet())
        assertEquals(before.splitPayments.canonical(), restored.splitPayments.canonical())
    }

    // Diario

    @Test fun oldJournalDecodes() {
        val journal = ImportJournal(
            version = 2, id = UUID.randomUUID(), mode = ImportMode.ADD, appliedAt = now, expiresAt = now, backupFileName = "backup-1-a.json",
            counts = ImportAppliedCounts.ZERO, createdAccountIds = emptyList(), createdCategoryIds = emptyList(),
            createdTransactionIds = listOf(e1), createdRecurringRuleIds = emptyList(), createdBudgetIds = emptyList(),
            createdGoalIds = emptyList(), previousAccounts = emptyList(), previousCategories = emptyList(),
            previousTransactions = emptyList(), previousRecurringRules = emptyList(), previousBudgets = emptyList(),
            previousGoals = emptyList(), importedTransactions = emptyList(),
        )
        val text = ImportJournalCodec.encode(journal)
        // Senza spese divise il diario resta identico a quello di prima (nessuna chiave nuova).
        assertFalse(text.contains("Split") || text.contains("splits"))
        val old = ImportJournalCodec.decode(text)
        assertEquals(journal, old)
        assertTrue(old.createdSplitIds.isEmpty() && old.previousSplits.isEmpty())

        val withSplits = journal.copy(
            counts = ImportAppliedCounts(created = com.bucktrail.android.domain.importer.ImportEntityCounts(splits = 2, splitPayments = 1)),
            createdSplitIds = listOf(s1), createdSplitPaymentIds = listOf(c1),
            previousSplits = listOf(ImportJournal.SplitRecord(SplitSnapshot(s2, e2, participantsJson = "{rotto", createdAt = now))),
        )
        assertEquals(withSplits, ImportJournalCodec.decode(ImportJournalCodec.encode(withSplits)))
    }

    // Supporto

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
