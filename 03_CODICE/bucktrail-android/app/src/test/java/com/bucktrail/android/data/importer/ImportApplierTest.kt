package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toData
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.Categories
import com.bucktrail.android.domain.importer.ImportAccountSnapshot
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportEntityCounts
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlan
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.sync.AuthManager
import com.bucktrail.android.sync.FakeSupabase
import com.bucktrail.android.sync.FixedAuth
import com.bucktrail.android.sync.LocalStore
import com.bucktrail.android.sync.PushResult
import com.bucktrail.android.sync.Session
import com.bucktrail.android.sync.SessionStore
import com.bucktrail.android.sync.Snapshot
import com.bucktrail.android.sync.SyncBaseline
import com.bucktrail.android.sync.SyncEngine
import com.bucktrail.android.sync.SyncPlan
import com.bucktrail.android.sync.SyncService
import com.bucktrail.android.sync.SyncStateStore
import com.bucktrail.android.sync.USER
import com.bucktrail.android.sync.e2e.E2EController
import com.bucktrail.android.sync.e2e.E2EGate
import com.bucktrail.android.sync.e2e.E2EMigrationMarker
import com.bucktrail.android.sync.e2e.E2ESecrets
import com.bucktrail.android.sync.e2e.FakeVaultSupabase
import com.bucktrail.android.sync.e2e.LocalDek
import com.bucktrail.android.sync.e2e.MigrationDirection
import com.bucktrail.android.sync.e2e.MigrationSecrets
import com.bucktrail.android.sync.e2e.VaultCrypto
import com.bucktrail.android.sync.e2e.VaultKind
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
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
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.nio.file.Files
import java.sql.Connection
import java.sql.DriverManager
import java.sql.Types
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Test dell'applicatore Android (S-71e2) su SQLite reale (schema Room v3 con `PRAGMA foreign_keys = ON`,
 * `ON DELETE CASCADE` e transazioni SQLite reali): Aggiungi/Sostituisci, Annulla, rollback atomico su errore,
 * backup automatico, diario con BigDecimal come stringa, pausa sync/ricorrenze e andata/ritorno con `JsonExport.buildV2`.
 */
class ImportApplierTest {
    private lateinit var tempDir: File
    private lateinit var sqliteStore: SqliteRoomV3ImportStore

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("bucktrail-import-applier-test").toFile()
        sqliteStore = SqliteRoomV3ImportStore()
    }

    @After
    fun tearDown() {
        sqliteStore.close()
        tempDir.deleteRecursively()
    }

    // ---- S-71s3: segni sync scritti su disco dopo import e Annulla riusciti ----

    @Test
    fun applyAndUndoFlushSyncStateBeforeResumingSync() = runBlocking {
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val storage = ImportBackupStorage(File(tempDir, "import"))
        val coordinator = RecordingSyncCoordinator()
        val applier = ImportApplier(sqliteStore, storage, coordinator)
        val plan = ImportPlanner.plan(
            parsed,
            applier.snapshotApp(userEmail = null, currencyCode = "EUR"),
            ImportOptions(mode = ImportMode.ADD),
            ZoneOffset.UTC,
        )
        val t0 = Instant.parse("2026-11-29T10:00:00Z")

        applier.apply(plan, userEmail = null, currencyCode = "EUR", now = t0)
        assertTrue(coordinator.recordedInTransaction)
        assertEquals(1, coordinator.flushCalls)

        applier.undoLastImport(now = t0.plusSeconds(60), zone = ZoneOffset.UTC)
        assertEquals(2, coordinator.flushCalls)
        assertEquals(2, coordinator.resumeCalls)
        assertTrue(coordinator.flushedBeforeResume)
    }

    // ---- Test 1: Backup v2 in store vuoto + andata e ritorno con JsonExport.buildV2 + no-op reimport ----

    @Test
    fun applyV2BackupIntoEmptyStoreIsSingleTransactionAndRoundTripsWithJsonExportBuildV2() = runBlocking {
        val fixtureBytes = readFixture("backup-v2-full.json")
        val parsed = ImportReader.read(fixtureBytes, ZoneOffset.UTC)
        val storage = ImportBackupStorage(File(tempDir, "import"))
        val coordinator = RecordingSyncCoordinator()
        val applier = ImportApplier(sqliteStore, storage, coordinator)

        val emptySnap = applier.snapshotApp(userEmail = null, currencyCode = "EUR")
        val plan = ImportPlanner.plan(parsed, emptySnap, ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)

        val t0 = Instant.parse("2026-11-29T10:00:00Z")
        val result = applier.apply(plan, userEmail = "backup@example.test", currencyCode = "EUR", now = t0)

        assertEquals(1, result.saveCount)
        assertEquals(1, sqliteStore.committedTransactions)
        assertEquals(1, result.counts.created.accounts)
        assertEquals(1, result.counts.created.categories)
        assertEquals(1, result.counts.created.transactions)
        assertEquals(1, result.counts.created.recurringRules)
        assertEquals(1, result.counts.created.budgets)
        assertEquals(1, result.counts.created.goals)
        assertNotNull(result.backupFileName)
        assertNotNull(result.journal)
        assertEquals(1, coordinator.pauseCalls)
        assertEquals(1, coordinator.resumeCalls)
        assertTrue(coordinator.recordedInTransaction)

        // Saldo conto: 1234.56 - 12.34 = 1222.22
        val raw = sqliteStore.readSnapshot()
        assertEquals(1, raw.accounts.size)
        assertEquals(
            0,
            Balance.current(raw.accounts.single().toData(), raw.transactions.map { it.toData() })
                .compareTo(BigDecimal("1222.22")),
        )
        // La gamba trasferimento orfana della fixture entra come movimento singolo (caso 19)
        assertFalse(raw.transactions.single().isTransfer)
        assertEquals("", raw.transactions.single().transferGroupId)
        assertTrue(raw.categories.single().isDefault)

        // Esporta con JsonExport.buildV2 e verifica che reimportare il proprio backup sia no-op (casi 2/3)
        val exported = JsonExport.buildV2(
            accounts = raw.accounts,
            transactions = raw.transactions,
            budgets = raw.budgets,
            goals = raw.goals,
            categories = raw.categories,
            recurringRules = raw.recurringRules,
            exportedAt = t0,
            userEmail = "backup@example.test",
            currencyCode = "EUR",
        )
        val afterSnap = applier.snapshotApp(userEmail = "backup@example.test", currencyCode = "EUR")
        val reparsedOwn = ImportReader.read(exported.toByteArray(Charsets.UTF_8), ZoneOffset.UTC)
        val secondPlan = ImportPlanner.plan(reparsedOwn, afterSnap, ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        assertFalse(secondPlan.hasAnyChanges)
        val secondResult = applier.apply(secondPlan, userEmail = "backup@example.test", currencyCode = "EUR", now = t0.plusSeconds(60))
        assertEquals(0, secondResult.saveCount)
        assertNull(secondResult.backupFileName)
        assertNull(secondResult.journal)
        assertEquals(1, sqliteStore.committedTransactions)
        assertEquals(1, coordinator.pauseCalls)
    }

    // ---- Test 2: Dataset completo + precisione importi + saldi identici andata e ritorno ----

    @Test
    fun fullDatasetRoundTripWithJsonExportBuildV2PreservesPrecisionAndBalances() = runBlocking {
        val acc1 = UUID.fromString("aaaaaaaa-1111-4111-8111-111111111111").toString()
        val acc2 = UUID.fromString("aaaaaaaa-2222-4222-8222-222222222222").toString()
        val ruleId = UUID.fromString("bbbbbbbb-1111-4111-8111-111111111111").toString()
        val transferGroup = UUID.fromString("cccccccc-1111-4111-8111-111111111111").toString().uppercase()
        val baseTime = Instant.parse("2026-01-10T08:00:00Z").toEpochMilli()

        val sourceAccounts = listOf(
            AccountEntity(acc1, "Fineco", "Conto Bancario", Amounts.toCents(BigDecimal("123456789.12")), "1A2B3C", baseTime, false, false),
            AccountEntity(acc2, "Carta JPY", "Carta", Amounts.toCents(BigDecimal("1500")), "4D5E6F", baseTime + 1000, true, true),
        )
        val sourceCategories = listOf(
            CategoryEntity(UUID.fromString("dddddddd-1111-4111-8111-111111111111").toString(), "Cibo", "fork.knife", true, 0, baseTime),
            CategoryEntity(UUID.fromString("dddddddd-3333-4333-8333-333333333333").toString(), "Giroconto", "arrow.left.arrow.right", true, 12, baseTime),
            CategoryEntity(UUID.fromString("dddddddd-2222-4222-8222-222222222222").toString(), "Viaggi Custom", "airplane", false, 20, baseTime),
        )
        val sourceTransactions = listOf(
            TransactionEntity(
                id = UUID.fromString("eeeeeeee-1111-4111-8111-111111111111").toString(),
                accountId = acc1,
                name = "Micro spesa",
                amountCents = Amounts.toCents(BigDecimal("0.1")),
                type = "Uscita",
                category = "Cibo",
                categoryIcon = "fork.knife",
                date = Instant.parse("2026-06-01T10:00:00Z").toEpochMilli(),
                isDone = true,
                notes = "Precisione 0.1",
                createdAt = Instant.parse("2026-06-01T10:00:00Z").toEpochMilli(),
            ),
            TransactionEntity(
                id = UUID.fromString("eeeeeeee-2222-4222-8222-222222222222").toString(),
                accountId = acc1,
                name = "Trasferimento uscita",
                amountCents = Amounts.toCents(BigDecimal("250.50")),
                type = "Uscita",
                category = "Giroconto",
                categoryIcon = "arrow.left.arrow.right",
                date = Instant.parse("2026-06-02T10:00:00Z").toEpochMilli(),
                isDone = true,
                isTransfer = true,
                transferGroupId = transferGroup,
                createdAt = Instant.parse("2026-06-02T10:00:00Z").toEpochMilli(),
            ),
            TransactionEntity(
                id = UUID.fromString("eeeeeeee-3333-4333-8333-333333333333").toString(),
                accountId = acc2,
                name = "Trasferimento entrata",
                amountCents = Amounts.toCents(BigDecimal("250.50")),
                type = "Entrata",
                category = "Giroconto",
                categoryIcon = "arrow.left.arrow.right",
                date = Instant.parse("2026-06-02T10:00:00Z").toEpochMilli(),
                isDone = true,
                isTransfer = true,
                transferGroupId = transferGroup,
                createdAt = Instant.parse("2026-06-02T10:00:00Z").toEpochMilli(),
            ),
        )
        val sourceRules = listOf(
            RecurringRuleEntity(
                id = ruleId,
                name = "Abbonamento",
                type = "Uscita",
                category = "Cibo",
                categoryIcon = "fork.knife",
                notes = "Mensile",
                amountCents = Amounts.toCents(BigDecimal("19.99")),
                isFixed = true,
                accountId = acc1,
                frequency = "mensile",
                startDate = Instant.parse("2026-01-01T12:00:00Z").toEpochMilli(),
                endDate = Instant.parse("2027-01-01T12:00:00Z").toEpochMilli(),
                exceptionsJson = """{"2026-03-01":"skip"}""",
                materializedThrough = Instant.parse("2026-06-01T12:00:00Z").toEpochMilli(),
                createdAt = baseTime,
            ),
        )
        val sourceBudgets = listOf(
            BudgetEntity(
                id = UUID.fromString("ffffffff-1111-4111-8111-111111111111").toString(),
                accountId = acc1,
                category = "Cibo",
                categoryIcon = "fork.knife",
                monthlyLimitCents = Amounts.toCents(BigDecimal("450.75")),
                month = 6,
                year = 2026,
                createdAt = baseTime,
            ),
        )
        val sourceGoals = listOf(
            GoalEntity(
                id = UUID.fromString("99999999-1111-4111-8111-111111111111").toString(),
                name = "Fondo emergenza",
                emoji = "target",
                targetCents = Amounts.toCents(BigDecimal("10000.00")),
                currentCents = Amounts.toCents(BigDecimal("3456.78")),
                deadline = Instant.parse("2028-01-01T00:00:00Z").toEpochMilli(),
                isCompleted = false,
                createdAt = baseTime,
            ),
        )

        val exportedAt = Instant.parse("2026-11-29T12:00:00Z")
        val initialExport = JsonExport.buildV2(
            accounts = sourceAccounts,
            transactions = sourceTransactions,
            budgets = sourceBudgets,
            goals = sourceGoals,
            categories = sourceCategories,
            recurringRules = sourceRules,
            exportedAt = exportedAt,
            userEmail = "utente@example.test",
            currencyCode = "EUR",
        )

        val storage = ImportBackupStorage(File(tempDir, "roundtrip"))
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val parsed = ImportReader.read(initialExport.toByteArray(Charsets.UTF_8), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(parsed, applier.snapshotApp("utente@example.test", "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val res = applier.apply(plan, userEmail = "utente@example.test", currencyCode = "EUR", now = exportedAt)
        assertEquals(1, res.saveCount)

        val imported = sqliteStore.readSnapshot()
        val reExport = JsonExport.buildV2(
            accounts = imported.accounts,
            transactions = imported.transactions.sortedBy { it.id },
            budgets = imported.budgets.sortedBy { it.id },
            goals = imported.goals.sortedBy { it.id },
            categories = imported.categories.sortedBy { it.id },
            recurringRules = imported.recurringRules.sortedBy { it.id },
            exportedAt = exportedAt,
            userEmail = "utente@example.test",
            currencyCode = "EUR",
        )
        val canonicalInitial = JsonExport.buildV2(
            accounts = sourceAccounts,
            transactions = sourceTransactions.sortedBy { it.id },
            budgets = sourceBudgets.sortedBy { it.id },
            goals = sourceGoals.sortedBy { it.id },
            categories = sourceCategories.sortedBy { it.id },
            recurringRules = sourceRules.sortedBy { it.id },
            exportedAt = exportedAt,
            userEmail = "utente@example.test",
            currencyCode = "EUR",
        )
        assertEquals(
            Json.parseToJsonElement(canonicalInitial),
            Json.parseToJsonElement(reExport),
        )

        // Saldi di ogni conto identici prima e dopo il ripristino (§11.1)
        val sourceTxData = sourceTransactions.map { it.toData() }
        val importedTxData = imported.transactions.map { it.toData() }
        for (srcAcc in sourceAccounts) {
            val impAcc = imported.accounts.first { it.id == srcAcc.id }
            assertEquals(
                0,
                Balance.current(srcAcc.toData(), sourceTxData).compareTo(Balance.current(impAcc.toData(), importedTxData)),
            )
        }
    }

    // ---- Test 3: Aggiungi + diario con BigDecimal come stringa + caso 25 + Annulla Aggiungi ----

    @Test
    fun undoAddDeletesCreatedRestoresUpdatedChecksJournalDecimalStringsAndDetectsModifiedTransactionsCase25() = runBlocking {
        val accId = "11111111-1111-4111-8111-111111111111"
        val existingTxId = "33333333-3333-4333-8333-333333333333"
        val createdAt = Instant.parse("2026-01-02T03:04:05Z").toEpochMilli()

        sqliteStore.seed(
            accounts = listOf(AccountEntity(accId, "Conto Originale", "Conto Bancario", 50_00, "111111", createdAt)),
            transactions = listOf(
                TransactionEntity(
                    id = existingTxId,
                    accountId = accId,
                    name = "Spesa originale",
                    amountCents = 99_99,
                    type = "Uscita",
                    category = "Cibo",
                    categoryIcon = "fork.knife",
                    date = Instant.parse("2026-11-23T09:30:00Z").toEpochMilli(),
                    createdAt = Instant.parse("2026-11-23T10:00:00Z").toEpochMilli(),
                ),
            ),
        )

        val storage = ImportBackupStorage(File(tempDir, "undo-add"))
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val preSnapshot = applier.snapshotApp(null, "EUR")

        val newAccId = UUID.fromString("22222222-aaaa-4aaa-8aaa-222222222222")
        val newTxId = UUID.fromString("33333333-aaaa-4aaa-8aaa-333333333333")
        val fileJson = JsonExport.buildV2(
            accounts = listOf(
                AccountEntity(accId, "Conto Aggiornato", "Conto Bancario", 1234_56, "1A2B3C", createdAt),
                AccountEntity(newAccId.toString(), "Conto Nuovo", "Carta", 200_00, "ABCDEF", createdAt + 1000),
            ),
            transactions = listOf(
                TransactionEntity(
                    id = existingTxId,
                    accountId = accId,
                    name = "Spesa aggiornata dal file",
                    amountCents = 12_34,
                    type = "Uscita",
                    category = "Casa",
                    categoryIcon = "house.fill",
                    date = Instant.parse("2026-11-23T09:30:00Z").toEpochMilli(),
                    createdAt = Instant.parse("2026-11-23T10:00:00Z").toEpochMilli(),
                ),
                TransactionEntity(
                    id = newTxId.toString(),
                    accountId = newAccId.toString(),
                    name = "Spesa importata",
                    amountCents = 45_67,
                    type = "Uscita",
                    category = "Casa",
                    categoryIcon = "house.fill",
                    date = Instant.parse("2026-11-24T12:00:00Z").toEpochMilli(),
                    createdAt = Instant.parse("2026-11-24T12:00:00Z").toEpochMilli(),
                ),
            ),
            budgets = emptyList(),
            goals = emptyList(),
            categories = listOf(CategoryEntity("22222222-2222-4222-8222-222222222222", "Casa", "house.fill", false, 2, createdAt)),
            recurringRules = emptyList(),
            exportedAt = Instant.parse("2026-11-29T10:00:00Z"),
            userEmail = null,
            currencyCode = "EUR",
        )

        val file = ImportReader.read(fileJson.toByteArray(Charsets.UTF_8), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(
            file = file,
            app = preSnapshot,
            options = ImportOptions(mode = ImportMode.ADD, conflictResolution = ImportConflictResolution.USE_FILE),
            zone = ZoneOffset.UTC,
        )
        val t0 = Instant.parse("2026-11-29T11:00:00Z")
        val applied = applier.apply(plan, userEmail = null, currencyCode = "EUR", now = t0)
        assertEquals(1, applied.saveCount)
        assertEquals(1, applied.counts.created.accounts)
        assertEquals(1, applied.counts.updated.accounts)
        assertEquals(1, applied.counts.created.transactions)
        assertEquals(1, applied.counts.updated.transactions)

        // Verifica che nel journal.json gli importi BigDecimal siano serializzati come STRINGHE (mai Double/numero)
        val journalRaw = Json.parseToJsonElement(storage.journalFile.readText(Charsets.UTF_8)).jsonObject
        val importedTxJson = journalRaw["importedTransactions"]!!.jsonArray.first().jsonObject
        assertTrue("amount nel diario deve essere stringa", importedTxJson["amount"]!!.jsonPrimitive.isString)
        val prevAccJson = journalRaw["previousAccounts"]!!.jsonArray.first().jsonObject
        assertTrue("initialBalance nel diario deve essere stringa", prevAccJson["initialBalance"]!!.jsonPrimitive.isString)

        // Prima di modifiche utente: caso 25 = 0 modificati
        assertEquals(0, applier.inspectUndo(t0.plusSeconds(10))!!.modifiedImportedTransactionsCount)

        // L'utente modifica un movimento importato e crea un movimento proprio sul conto importato
        val userPostTxId = UUID.fromString("44444444-aaaa-4aaa-8aaa-444444444444").toString()
        sqliteStore.runInTransaction { session ->
            val current = session.readSnapshot().transactions.first { it.id == newTxId.toString() }
            session.upsertTransactions(
                listOf(
                    current.copy(name = "Modificata dall'utente"),
                    TransactionEntity(
                        id = userPostTxId,
                        accountId = newAccId.toString(),
                        name = "Creata dopo sul conto importato",
                        amountCents = 8_00,
                        type = "Uscita",
                        category = "Cibo",
                        categoryIcon = "fork.knife",
                        date = Instant.parse("2026-11-25T10:00:00Z").toEpochMilli(),
                        createdAt = Instant.parse("2026-11-25T10:00:00Z").toEpochMilli(),
                    ),
                ),
            )
        }

        // Caso 25 rileva il movimento importato modificato
        assertEquals(1, applier.inspectUndo(t0.plusSeconds(20))!!.modifiedImportedTransactionsCount)

        // Annulla Aggiungi: elimina gli oggetti importati, ripristina gli aggiornati, scollega il movimento creato dall'utente
        val undoRes = applier.undoLastImport(now = t0.plusSeconds(30), zone = ZoneOffset.UTC)
        assertEquals(ImportMode.ADD, undoRes.undoneMode)
        assertNull(undoRes.backupFileName)
        assertEquals(1, undoRes.saveCount)
        assertNull(applier.activeJournal(t0.plusSeconds(31)))

        val afterUndo = sqliteStore.readSnapshot()
        assertEquals(listOf(accId), afterUndo.accounts.map { it.id })
        assertEquals("Conto Originale", afterUndo.accounts.single().name)
        assertEquals(50_00L, afterUndo.accounts.single().initialBalanceCents)

        val restoredTx = afterUndo.transactions.first { it.id == existingTxId }
        assertEquals("Spesa originale", restoredTx.name)
        assertEquals(99_99L, restoredTx.amountCents)
        assertFalse(afterUndo.transactions.any { it.id == newTxId.toString() })

        // Il movimento creato dall'utente sul conto importato NON viene distrutto dal cascade, ma resta senza conto
        val survivingUserTx = afterUndo.transactions.firstOrNull { it.id == userPostTxId }
        assertNotNull("Il movimento utente sul conto importato non deve sparire per cascade", survivingUserTx)
        assertNull(survivingUserTx!!.accountId)
    }

    // ---- Test 4: Sostituisci + backup sicurezza prima di Annulla Sostituisci (caso 26, S-71c1) ----

    @Test
    fun replaceAlignsByIdAndUndoReplaceWritesSafetyBackupPreservingPostImportDataAndRestoresExactState() = runBlocking {
        val oldAccId = "10000000-0000-4000-8000-000000000001"
        val oldTxId = "20000000-0000-4000-8000-000000000001"
        val defaultCatId = "30000000-0000-4000-8000-000000000001"
        val tBase = Instant.parse("2026-02-01T10:00:00Z").toEpochMilli()

        sqliteStore.seed(
            accounts = listOf(AccountEntity(oldAccId, "Conto Prima", "Conto Bancario", 750_00, "112233", tBase)),
            categories = listOf(CategoryEntity(defaultCatId, "Cibo", "fork.knife", true, 0, tBase)),
            transactions = listOf(
                TransactionEntity(
                    id = oldTxId,
                    accountId = oldAccId,
                    name = "Spesa Prima",
                    amountCents = 33_33,
                    type = "Uscita",
                    category = "Cibo",
                    categoryIcon = "fork.knife",
                    date = Instant.parse("2026-02-10T10:00:00Z").toEpochMilli(),
                    createdAt = Instant.parse("2026-02-10T10:00:00Z").toEpochMilli(),
                ),
            ),
        )

        val storage = ImportBackupStorage(File(tempDir, "replace-undo"))
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val fixture = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val preApp = applier.snapshotApp(null, "EUR")
        val replacePlan = ImportPlanner.plan(fixture, preApp, ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)

        val t0 = Instant.parse("2026-11-29T10:00:00Z")
        val applyResult = applier.apply(replacePlan, userEmail = null, currencyCode = "EUR", now = t0)
        assertEquals(ImportMode.REPLACE, applyResult.mode)
        assertEquals(1, applyResult.counts.deleted.accounts)
        assertEquals(1, applyResult.counts.deleted.transactions)
        assertEquals(listOf("11111111-1111-4111-8111-111111111111"), sqliteStore.readSnapshot().accounts.map { it.id })
        // Categoria predefinita "Cibo" non viene mai eliminata
        assertTrue(sqliteStore.readSnapshot().categories.any { it.id == defaultCatId })

        // L'utente aggiunge un movimento DOPO il Sostituisci
        val postImportTxId = "99999999-9999-4999-8999-999999999999"
        sqliteStore.runInTransaction { session ->
            session.upsertTransactions(
                listOf(
                    TransactionEntity(
                        id = postImportTxId,
                        accountId = "11111111-1111-4111-8111-111111111111",
                        name = "Creato dopo Sostituisci",
                        amountCents = 77_00,
                        type = "Uscita",
                        category = "Casa",
                        categoryIcon = "house.fill",
                        date = Instant.parse("2026-11-29T11:00:00Z").toEpochMilli(),
                        createdAt = Instant.parse("2026-11-29T11:00:00Z").toEpochMilli(),
                    ),
                ),
            )
        }

        // Annulla Sostituisci: crea backup di sicurezza con il movimento post-import e ripristina esattamente lo stato pre-import
        val undoResult = applier.undoLastImport(userEmail = null, currencyCode = "EUR", now = t0.plusSeconds(3600), zone = ZoneOffset.UTC)
        assertEquals(ImportMode.REPLACE, undoResult.undoneMode)
        assertNotNull("Annulla Sostituisci deve scrivere una copia di sicurezza prima di annullare", undoResult.backupFileName)
        val safetyBackupText = storage.readBackupData(undoResult.backupFileName!!).decodeToString()
        assertTrue("La copia di sicurezza deve salvare i dati creati dopo il Sostituisci", safetyBackupText.contains("Creato dopo Sostituisci"))

        val restored = sqliteStore.readSnapshot()
        assertEquals(listOf(oldAccId), restored.accounts.map { it.id })
        assertEquals(listOf(oldTxId), restored.transactions.map { it.id })
        assertEquals(33_33L, restored.transactions.single().amountCents)
        assertEquals(750_00L, restored.accounts.single().initialBalanceCents)
        assertTrue(restored.budgets.isEmpty())
        assertTrue(restored.goals.isEmpty())
        assertTrue(restored.recurringRules.isEmpty())
    }

    // ---- Test 5: Categorie predefinite MAI eliminate anche se in categoriesToDelete ----

    @Test
    fun replaceNeverDeletesDefaultCategoriesEvenWhenListedInCategoriesToDelete() = runBlocking {
        val defId = UUID.fromString("11111111-0000-4000-8000-000000000001")
        val canonicalNameOnlyId = UUID.fromString("11111111-0000-4000-8000-000000000002")
        val customId = UUID.fromString("11111111-0000-4000-8000-000000000003")
        val tBase = Instant.parse("2026-01-01T00:00:00Z").toEpochMilli()

        sqliteStore.seed(
            categories = listOf(
                CategoryEntity(defId.toString(), "Cibo", "fork.knife", isDefault = true, sortOrder = 0, createdAt = tBase),
                CategoryEntity(canonicalNameOnlyId.toString(), "Altro", "tray.fill", isDefault = false, sortOrder = 13, createdAt = tBase),
                CategoryEntity(customId.toString(), "Hobby Speciale", "sparkles", isDefault = false, sortOrder = 20, createdAt = tBase),
            ),
        )

        val maliciousPlan = ImportPlan(
            mode = ImportMode.REPLACE,
            format = com.bucktrail.android.domain.importer.ImportFormat.BACKUP_V2,
            isAppEmpty = false,
            accountMappings = emptyList(),
            fallbackAccountId = null,
            accountsToCreate = emptyList(),
            accountsToUpdate = emptyList(),
            accountsToDelete = emptyList(),
            categoriesToCreate = emptyList(),
            categoriesToUpdate = emptyList(),
            categoriesToDelete = listOf(defId, canonicalNameOnlyId, customId),
            transactionsToCreate = emptyList(),
            transactionsToUpdate = emptyList(),
            transactionsToDelete = emptyList(),
            recurringRulesToCreate = emptyList(),
            recurringRulesToUpdate = emptyList(),
            recurringRulesToDelete = emptyList(),
            budgetsToCreate = emptyList(),
            budgetsToUpdate = emptyList(),
            budgetsToDelete = emptyList(),
            goalsToCreate = emptyList(),
            goalsToUpdate = emptyList(),
            goalsToDelete = emptyList(),
            alreadyPresent = ImportEntityCounts(),
            possibleDuplicates = ImportEntityCounts(),
            conflictsKeptApp = ImportEntityCounts(),
            invalidRows = emptyList(),
            warnings = emptyList(),
        )

        val storage = ImportBackupStorage(File(tempDir, "default-cats"))
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val res = applier.apply(maliciousPlan, userEmail = null, currencyCode = "EUR")

        assertEquals(1, res.counts.deleted.categories)
        val remainingIds = sqliteStore.readSnapshot().categories.map { it.id }.toSet()
        assertTrue(defId.toString() in remainingIds)
        assertTrue(canonicalNameOnlyId.toString() in remainingIds)
        assertFalse(customId.toString() in remainingIds)
    }

    // ---- Test 6: Eliminazione conto in Sostituisci non attiva cascade su movimenti riassegnati o sopravvissuti ----

    @Test
    fun replaceDeletingAccountPreservesReassignedAndSurvivingTransactionsWithoutCascadeLoss() = runBlocking {
        val doomedAccId = UUID.fromString("aaaaaaaa-0000-4000-8000-000000000001")
        val keptAccId = UUID.fromString("aaaaaaaa-0000-4000-8000-000000000002")
        val reassignedTxId = UUID.fromString("bbbbbbbb-0000-4000-8000-000000000001")
        val untouchedTxId = UUID.fromString("bbbbbbbb-0000-4000-8000-000000000002")
        val tBase = Instant.parse("2026-03-01T10:00:00Z")

        sqliteStore.seed(
            accounts = listOf(
                AccountEntity(doomedAccId.toString(), "Da eliminare", "Conto Bancario", 0, "000000", tBase.toEpochMilli()),
                AccountEntity(keptAccId.toString(), "Sopravvive", "Conto Bancario", 0, "000000", tBase.toEpochMilli()),
            ),
            transactions = listOf(
                TransactionEntity(reassignedTxId.toString(), doomedAccId.toString(), "Spostata", 10_00, "Uscita", "Cibo", "fork.knife", tBase.toEpochMilli(), createdAt = tBase.toEpochMilli()),
                TransactionEntity(untouchedTxId.toString(), doomedAccId.toString(), "Scollegata", 20_00, "Uscita", "Cibo", "fork.knife", tBase.toEpochMilli(), createdAt = tBase.toEpochMilli()),
            ),
        )

        val plan = ImportPlan(
            mode = ImportMode.REPLACE,
            format = com.bucktrail.android.domain.importer.ImportFormat.BACKUP_V2,
            isAppEmpty = false,
            accountMappings = emptyList(),
            fallbackAccountId = keptAccId,
            accountsToCreate = emptyList(),
            accountsToUpdate = emptyList(),
            accountsToDelete = listOf(doomedAccId),
            categoriesToCreate = emptyList(),
            categoriesToUpdate = emptyList(),
            categoriesToDelete = emptyList(),
            transactionsToCreate = emptyList(),
            transactionsToUpdate = listOf(
                ImportTransactionSnapshot(
                    id = reassignedTxId,
                    name = "Spostata",
                    amount = BigDecimal("10.00"),
                    type = "Uscita",
                    category = "Cibo",
                    categoryIcon = "fork.knife",
                    date = tBase,
                    accountId = keptAccId,
                    createdAt = tBase,
                ),
            ),
            transactionsToDelete = emptyList(),
            recurringRulesToCreate = emptyList(),
            recurringRulesToUpdate = emptyList(),
            recurringRulesToDelete = emptyList(),
            budgetsToCreate = emptyList(),
            budgetsToUpdate = emptyList(),
            budgetsToDelete = emptyList(),
            goalsToCreate = emptyList(),
            goalsToUpdate = emptyList(),
            goalsToDelete = emptyList(),
            alreadyPresent = ImportEntityCounts(),
            possibleDuplicates = ImportEntityCounts(),
            conflictsKeptApp = ImportEntityCounts(),
            invalidRows = emptyList(),
            warnings = emptyList(),
        )

        val applier = ImportApplier(sqliteStore, ImportBackupStorage(File(tempDir, "cascade")), RecordingSyncCoordinator())
        applier.apply(plan, userEmail = null, currencyCode = "EUR", now = tBase)

        val snap = sqliteStore.readSnapshot()
        assertEquals(listOf(keptAccId.toString()), snap.accounts.map { it.id })
        val byId = snap.transactions.associateBy { it.id }
        assertEquals(2, byId.size)
        assertEquals(keptAccId.toString(), byId.getValue(reassignedTxId.toString()).accountId)
        assertNull(byId.getValue(untouchedTxId.toString()).accountId)
    }

    // ---- Test 7: Regola ricorrente mantiene materializedThrough senza rimaterializzare (I12) ----

    @Test
    fun preservesRecurringRuleMaterializedThroughWithoutRematerializing() = runBlocking {
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val applier = ImportApplier(sqliteStore, ImportBackupStorage(File(tempDir, "i12")), RecordingSyncCoordinator())
        val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        applier.apply(plan, userEmail = null, currencyCode = "EUR")

        val snap = sqliteStore.readSnapshot()
        assertEquals(1, snap.recurringRules.size)
        assertEquals(Instant.parse("2026-11-22T12:00:00Z").toEpochMilli(), snap.recurringRules.single().materializedThrough)
        assertEquals(1, snap.transactions.size)
    }

    // ---- Test 8: Rollback atomico su errore (apply, undoAdd, undoReplace) preserva DB, dirty, backup e diario ----

    @Test
    fun atomicRollbackOnFailureRestoresDatabaseAndSyncStateOnApplyAndUndo() = runBlocking {
        val existingAccId = "10000000-0000-4000-8000-000000000001"
        val preDirtyTxId = "20000000-0000-4000-8000-000000000001"
        val tBase = Instant.parse("2026-04-01T10:00:00Z").toEpochMilli()

        sqliteStore.seed(
            accounts = listOf(AccountEntity(existingAccId, "Intatto", "Conto Bancario", 100_00, "000000", tBase)),
            transactions = listOf(
                TransactionEntity(preDirtyTxId, existingAccId, "Esistente", 50_00, "Uscita", "Cibo", "fork.knife", tBase, createdAt = tBase),
            ),
        )

        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val api = FakeSupabase()
            val syncState = TestSyncStateStore().apply {
                lastUserId = USER
                syncedUserId = USER
                markDirty(listOf(preDirtyTxId), 1234L)
                hasPendingChanges = false
            }
            val auth = AuthManager(api, InMemorySessionStore(Session("tok", "ref", Long.MAX_VALUE, USER, "u@test"))).also { it.bootstrap() }
            val localStore = SqliteLocalStoreAdapter(sqliteStore)
            val engine = SyncEngine(api, localStore, syncState, auth)
            val syncService = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { true })
            val coordinator = LiveImportSyncCoordinator(syncService, isDemo = { false })

            val storage = ImportBackupStorage(File(tempDir, "rollback"))
            var shouldFail = true
            var sawDirtyInsideTx = false
            val applier = ImportApplier(
                store = sqliteStore,
                storage = storage,
                syncCoordinator = coordinator,
                beforeSaveHook = {
                    sawDirtyInsideTx = syncState.dirty().containsKey("33333333-3333-4333-8333-333333333333")
                    if (shouldFail) throw IllegalStateException("simulated SQLite failure")
                },
            )

            val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
            val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)

            // 1) Fallimento in apply: rollback completo DB + syncState + backup rimosso + nessun diario
            try {
                applier.apply(plan, userEmail = null, currencyCode = "EUR")
                fail("Atteso ImportApplyError.PersistenceFailed")
            } catch (_: ImportApplyError.PersistenceFailed) {
                // atteso
            }
            assertTrue("I dirty devono essere marcati DENTRO la stessa transazione prima del commit", sawDirtyInsideTx)
            assertEquals(1, sqliteStore.rolledBackTransactions)
            assertEquals(listOf(existingAccId), sqliteStore.readSnapshot().accounts.map { it.id })
            assertEquals(listOf(preDirtyTxId), sqliteStore.readSnapshot().transactions.map { it.id })
            assertEquals("I dirty precedenti devono restare identici dopo il rollback", mapOf(preDirtyTxId to 1234L), syncState.dirty())
            assertFalse(syncState.hasPendingChanges)
            assertTrue("Il backup inutilizzato deve essere rimosso", storage.listBackupFileNames().isEmpty())
            assertNull("Il diario non deve esistere dopo un rollback", storage.loadJournal())

            // 2) Ora apply riesce, poi fallisce undoAdd -> rollback completo DB + dirty + diario preservato
            shouldFail = false
            applier.apply(plan, userEmail = null, currencyCode = "EUR")
            val postApplyDirty = syncState.dirty()
            val postApplyTxIds = sqliteStore.readSnapshot().transactions.map { it.id }.toSet()

            shouldFail = true
            try {
                applier.undoLastImport(zone = ZoneOffset.UTC)
                fail("Atteso ImportApplyError.PersistenceFailed")
            } catch (_: ImportApplyError.PersistenceFailed) {
                // atteso
            }
            assertEquals(postApplyTxIds, sqliteStore.readSnapshot().transactions.map { it.id }.toSet())
            assertEquals(postApplyDirty, syncState.dirty())
            assertNotNull("Il diario deve restare intatto se Annulla fallisce", storage.loadJournal())
        } finally {
            scope.cancel()
        }
    }

    // ---- Test 9: Retention 3 backup, scadenza 30 giorni e difesa path traversal ----

    @Test
    fun automaticBackupEnforcesRetentionLimit3And30DayExpiryAndRejectsTraversal() {
        val storage = ImportBackupStorage(File(tempDir, "retention"))
        val t0 = Instant.parse("2026-10-01T00:00:00Z")
        val oldExpired = storage.writeAutomaticBackup("{}".toByteArray(), t0.minusSeconds(35L * 86_400L))
        val b1 = storage.writeAutomaticBackup("{}".toByteArray(), t0.plusSeconds(10))
        val b2 = storage.writeAutomaticBackup("{}".toByteArray(), t0.plusSeconds(20))
        val b3 = storage.writeAutomaticBackup("{}".toByteArray(), t0.plusSeconds(30))
        val b4 = storage.writeAutomaticBackup("{}".toByteArray(), t0.plusSeconds(40))

        storage.pruneBackups(now = t0.plusSeconds(50), keeping = b4)
        val remaining = storage.listBackupFileNames()
        assertEquals(3, remaining.size)
        assertEquals(listOf(b4, b3, b2), remaining)
        assertFalse(oldExpired in remaining)
        assertFalse(b1 in remaining)

        // Difesa path traversal
        assertNull(storage.backupFile("../journal.json"))
        assertNull(storage.backupFile("sub/backup-1.json"))
        assertNull(storage.backupFile("evil.json"))
    }

    // ---- Test 10: Caso 27 spazio disco insufficiente ----

    @Test
    fun blocksImportWhenDiskSpaceIsInsufficientCase27() = runBlocking {
        val storage = ImportBackupStorage(File(tempDir, "low-disk"), diskSpaceProvider = { 512L })
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)

        try {
            applier.apply(plan, userEmail = null, currencyCode = "EUR")
            fail("Atteso ImportApplyError.InsufficientDiskSpace")
        } catch (_: ImportApplyError.InsufficientDiskSpace) {
            // atteso
        }
        assertTrue(sqliteStore.readSnapshot().accounts.isEmpty())
        assertEquals(0, sqliteStore.committedTransactions)
    }

    // ---- Test 11: Q1 Annulla scade dopo 7 giorni ma il backup automatico resta disponibile ----

    @Test
    fun undoExpiresAfterSevenDaysWhileAutomaticBackupRemainsAvailableQ1() = runBlocking {
        val storage = ImportBackupStorage(File(tempDir, "q1-expiry"))
        val applier = ImportApplier(sqliteStore, storage, RecordingSyncCoordinator())
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)

        val t0 = Instant.parse("2026-11-01T10:00:00Z")
        val res = applier.apply(plan, userEmail = null, currencyCode = "EUR", now = t0)
        assertNotNull(res.backupFileName)
        assertNotNull(applier.activeJournal(t0.plusSeconds(7L * 86_400L)))

        val expiredAt = t0.plusSeconds(7L * 86_400L + 1L)
        try {
            applier.undoLastImport(now = expiredAt, zone = ZoneOffset.UTC)
            fail("Atteso ImportApplyError.UndoExpired")
        } catch (_: ImportApplyError.UndoExpired) {
            // atteso
        }
        assertNull(applier.activeJournal(expiredAt))
        assertTrue("Il backup automatico deve restare sul disco oltre i 7 giorni", storage.readBackupData(res.backupFileName!!).isNotEmpty())
    }

    // ---- Test 12: Casi 21 & 22 (demo, E2E bloccata/in migrazione, account closing) ----

    @Test
    fun blocksImportInDemoModeCase22AndE2ELockedOrMigratingCase21() = runBlocking {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val api = FakeSupabase()
            val syncState = TestSyncStateStore()
            val auth = AuthManager(api, InMemorySessionStore(Session("tok", "ref", Long.MAX_VALUE, USER, "u@test"))).also { it.bootstrap() }
            val localStore = SqliteLocalStoreAdapter(sqliteStore)
            val engine = SyncEngine(api, localStore, syncState, auth)

            // Caso 22: modalità demo
            val demoSync = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { false })
            val demoCoord = LiveImportSyncCoordinator(demoSync, isDemo = { true })
            try {
                demoCoord.checkEligibility()
                fail("Atteso DemoModeNotAllowed")
            } catch (_: ImportApplyError.DemoModeNotAllowed) {
                // atteso
            }

            // Caso 21: E2E in migrazione pendente (marker locale)
            val secrets = FakeMigrationSecrets(
                pendingMarker = E2EMigrationMarker(MigrationDirection.Enable, USER, "k1", 1000L),
            )
            val vault = FakeVaultSupabase(api)
            val e2eMigrating = E2EController(api, vault, secrets, enabled = true, backupDirectory = File(tempDir, "e2e-bkp"))
            val migratingSync = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { true }, e2e = e2eMigrating)
            val migratingCoord = LiveImportSyncCoordinator(migratingSync, isDemo = { false })
            try {
                migratingCoord.checkEligibility()
                fail("Atteso AdvancedProtectionTransitionInProgress")
            } catch (_: ImportApplyError.AdvancedProtectionTransitionInProgress) {
                // atteso
            }

            // Caso 21: E2E bloccata (Vault presente sul server ma senza chiave locale -> LockReason.NeedsSecret)
            val lockedSecrets = FakeMigrationSecrets(pendingMarker = null)
            val lockedVault = FakeVaultSupabase(api)
            val wrapStub = "bt1." + VaultCrypto.encodeBase64URL(ByteArray(12 + 32 + 16))
            lockedVault.keys[USER.lowercase()] = JsonObject(
                mapOf(
                    "user_id" to JsonPrimitive(USER),
                    "state" to JsonPrimitive("active"),
                    "key_id" to JsonPrimitive("0123456789abcdef"),
                    "version" to JsonPrimitive(1),
                    "kdf" to JsonPrimitive("pbkdf2-sha256"),
                    "kdf_iterations" to JsonPrimitive(VaultCrypto.supportedIterations.first),
                    "salt" to JsonPrimitive(VaultCrypto.encodeBase64URL(ByteArray(VaultCrypto.saltByteCount))),
                    "wrapped_key_passphrase" to JsonPrimitive(wrapStub),
                    "wrapped_key_recovery" to JsonPrimitive(wrapStub),
                ),
            )
            val e2eLocked = E2EController(api, lockedVault, lockedSecrets, enabled = true, backupDirectory = File(tempDir, "e2e-bkp2"))
            val lockedSync = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { true }, e2e = e2eLocked)
            // Un tentativo di foreground popola lo stato locked dell'E2EController
            lockedSync.syncOnForeground()
            assertEquals(E2EGate.LockReason.NeedsSecret, e2eLocked.status.value.lockReason)
            val lockedCoord = LiveImportSyncCoordinator(lockedSync, isDemo = { false })
            try {
                lockedCoord.checkEligibility()
                fail("Atteso AdvancedProtectionLocked")
            } catch (_: ImportApplyError.AdvancedProtectionLocked) {
                // atteso
            }
        } finally {
            scope.cancel()
        }
    }

    // ---- Test 13: Caso 24 attesa fine sync e timeout ----

    @Test
    fun waitsForActiveSyncAndTimesOutIfSyncDoesNotFinishCase24() = runBlocking {
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val coordinator = RecordingSyncCoordinator().apply { syncBusy = true }
        var fakeClock = 0L
        val applierTimeout = ImportApplier(
            store = sqliteStore,
            storage = ImportBackupStorage(File(tempDir, "timeout")),
            syncCoordinator = coordinator,
            syncWaitTimeoutMillis = 150L,
            syncPollIntervalMillis = 10L,
            clockMillis = { fakeClock += 60L; fakeClock },
        )
        val plan = ImportPlanner.plan(parsed, applierTimeout.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        try {
            applierTimeout.apply(plan, userEmail = null, currencyCode = "EUR")
            fail("Atteso SyncInProgressTimeout")
        } catch (_: ImportApplyError.SyncInProgressTimeout) {
            // atteso
        }
        assertEquals(0, sqliteStore.committedTransactions)

        // Se il sync termina prima del timeout, l'import procede
        val finishingCoord = RecordingSyncCoordinator().apply { syncBusy = true }
        val applierOk = ImportApplier(
            store = sqliteStore,
            storage = ImportBackupStorage(File(tempDir, "wait-ok")),
            syncCoordinator = finishingCoord,
            syncWaitTimeoutMillis = 5_000L,
            syncPollIntervalMillis = 10L,
        )
        val releaser = launch {
            delay(40L)
            finishingCoord.syncBusy = false
        }
        val res = applierOk.apply(plan, userEmail = null, currencyCode = "EUR")
        releaser.join()
        assertEquals(1, res.saveCount)
    }

    // ---- Test 14: Pausa ferma push, pull e ricorrenze in chiaro e li rilancia al resume (S-71e / S-71c1) ----

    @Test
    fun pauseStopsPlainPushPullNetworkAndRecurrencesAndReplaysAfterResume() = runBlocking {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        try {
            val api = FakeSupabase()
            val syncState = TestSyncStateStore().apply {
                lastUserId = USER
                syncedUserId = USER
                lastPull = 0L
            }
            val auth = AuthManager(api, InMemorySessionStore(Session("tok", "ref", Long.MAX_VALUE, USER, "u@test"))).also { it.bootstrap() }
            val localStore = SqliteLocalStoreAdapter(sqliteStore)
            val engine = SyncEngine(api, localStore, syncState, auth)
            val syncService = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { true })

            val recurrenceGate = ImportRecurrenceGate()
            val replayedRecurrences = AtomicInteger(0)
            val coordinator = LiveImportSyncCoordinator(
                syncService = syncService,
                isDemo = { false },
                recurrenceGate = recurrenceGate,
                onReplayRecurrences = { replayedRecurrences.incrementAndGet() },
            )

            var callsDuringPause = -1
            var recurrenceAllowedDuringPause = true
            val applier = ImportApplier(
                store = sqliteStore,
                storage = ImportBackupStorage(File(tempDir, "pause-plain")),
                syncCoordinator = coordinator,
                beforeSaveHook = {
                    // Durante l'applicazione atomica: foreground, background, refresh, schedulePush, ritorno rete e ricorrenze DEVONO fermarsi
                    runBlocking {
                        syncService.syncOnForeground()
                        syncService.pushOnBackground()
                        syncService.manualRefresh()
                    }
                    syncService.schedulePush()
                    syncService.onNetwork(true)
                    recurrenceAllowedDuringPause = recurrenceGate.tryRunOrDefer()
                    callsDuringPause = api.calls.size
                },
            )

            val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
            val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
            applier.apply(plan, userEmail = null, currencyCode = "EUR")

            assertEquals("Nessuna chiamata Supabase (push o pull) durante la pausa", 0, callsDuringPause)
            assertFalse("La materializzazione ricorrenze deve essere fermata durante la pausa", recurrenceAllowedDuringPause)
            assertEquals("Le ricorrenze rinviate devono ripartire dopo il resume", 1, replayedRecurrences.get())

            // Attendi il replay asincrono del sync rinviato
            val deadline = System.currentTimeMillis() + 3_000L
            while (api.calls.isEmpty() && System.currentTimeMillis() < deadline) {
                delay(20L)
            }
            assertTrue("Il sync rinviato deve ripartire dopo resumeSync", api.calls.isNotEmpty())
        } finally {
            scope.cancel()
        }
    }

    // ---- Test 15: Integrazione Sync: Aggiungi carica solo nuovi, Sostituisci propaga cancellazioni ----

    @Test
    fun syncIntegrationAddUploadsNewAndReplacePropagatesDeletions() = runBlocking {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val existingAccId = "10000000-0000-4000-8000-000000000001"
            val existingTxId = "20000000-0000-4000-8000-000000000001"
            val tBase = Instant.parse("2026-05-01T10:00:00Z").toEpochMilli()

            sqliteStore.seed(
                accounts = listOf(AccountEntity(existingAccId, "Conto Cloud", "Conto Bancario", 100_00, "000000", tBase)),
                transactions = listOf(
                    TransactionEntity(existingTxId, existingAccId, "Spesa Cloud", 25_00, "Uscita", "Cibo", "fork.knife", tBase, createdAt = tBase),
                ),
            )

            val api = FakeSupabase()
            val syncState = TestSyncStateStore().apply {
                lastUserId = USER
                syncedUserId = USER
                markDirty(listOf(existingTxId), tBase)
            }
            val localStore = SqliteLocalStoreAdapter(sqliteStore)
            val engine = SyncEngine(api, localStore, syncState, FixedAuth(USER))
            // Stato iniziale allineato col cloud (carica i 2 record iniziali e popola baseline)
            assertEquals(PushResult.Done, engine.pushDetailed())
            assertEquals(1, api.rows("mt_accounts").size)
            assertEquals(1, api.rows("mt_transactions").size)
            api.calls.clear()

            val auth = AuthManager(api, InMemorySessionStore(Session("tok", "ref", Long.MAX_VALUE, USER, "u@test"))).also { it.bootstrap() }
            val syncService = SyncService(scope, auth, engine, syncState, localStore, syncEnabled = { true })
            syncService.onNetwork(false) // offline per controllare manualmente il push
            val coordinator = LiveImportSyncCoordinator(syncService, isDemo = { false })
            val applier = ImportApplier(sqliteStore, ImportBackupStorage(File(tempDir, "sync-int")), coordinator)

            // 1) ADD: importa la fixture -> dirty ha solo il movimento nuovo, push carica i nuovi record
            val fixture = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
            val addPlan = ImportPlanner.plan(fixture, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
            applier.apply(addPlan, userEmail = null, currencyCode = "EUR")

            assertTrue("Il movimento importato deve essere marcato dirty", "33333333-3333-4333-8333-333333333333" in syncState.dirty())
            assertFalse("Il movimento già esistente non deve essere sporco", existingTxId in syncState.dirty())
            assertEquals(PushResult.Done, engine.pushDetailed())
            assertEquals(2, api.rows("mt_accounts").size)
            assertEquals(2, api.rows("mt_transactions").size)

            // 2) REPLACE con la sola fixture -> elimina existingAccId e existingTxId e li propaga sul cloud
            val replacePlan = ImportPlanner.plan(fixture, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)
            applier.apply(replacePlan, userEmail = null, currencyCode = "EUR")

            assertTrue(
                "L'account eliminato deve essere registrato in accountDeletions per propagare la cancellazione",
                existingAccId in syncState.accountDeletions(USER),
            )
            assertEquals(PushResult.Done, engine.pushDetailed())
            assertEquals(listOf("11111111-1111-4111-8111-111111111111"), api.rows("mt_accounts").map { it["id"]!!.jsonPrimitive.content.lowercase() })
            assertEquals(listOf("33333333-3333-4333-8333-333333333333"), api.rows("mt_transactions").map { it["id"]!!.jsonPrimitive.content.lowercase() })
        } finally {
            scope.cancel()
        }
    }

    // ---- Test 16: Localizzazione 7 lingue (importato + altro) ----

    @Test
    fun localizedImportatoAndAltroExistInAllSevenLanguages() {
        val expected = mapOf(
            "values" to ("Importato" to "Altro"),
            "values-en" to ("Imported" to "Other"),
            "values-de" to ("Importiert" to "Sonstiges"),
            "values-es" to ("Importado" to "Otro"),
            "values-fr" to ("Importé" to "Autre"),
            "values-ja" to ("インポート済み" to "その他"),
            "values-b+zh+Hans" to ("已导入" to "其他"),
        )

        val resDir = locateResDir()
        val dbf = DocumentBuilderFactory.newInstance()
        for ((folder, pair) in expected) {
            val xml = File(resDir, "$folder/strings.xml")
            assertTrue("Manca $xml", xml.isFile)
            val doc = dbf.newDocumentBuilder().parse(xml)
            val nodes = doc.getElementsByTagName("string")
            val map = HashMap<String, String>()
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                val name = node.attributes?.getNamedItem("name")?.nodeValue ?: continue
                map[name] = node.textContent
            }
            assertEquals("importato in $folder", pair.first, map["importato"])
            assertEquals("altro in $folder", pair.second, map["altro"])
        }
    }

    // ---- S-71s: la pausa precede l'attesa (nessuna sync può partire tra il controllo e la pausa) ----

    @Test
    fun pausesSyncBeforeCheckingActiveSyncInApplyAndUndoS71s() = runBlocking {
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val coordinator = PauseOrderSyncCoordinator()
        val applier = ImportApplier(
            store = sqliteStore,
            storage = ImportBackupStorage(File(tempDir, "pause-order")),
            syncCoordinator = coordinator,
        )
        val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        applier.apply(plan, userEmail = null, currencyCode = "EUR")
        applier.undoLastImport()
        assertEquals(2, coordinator.pauseCalls)
        assertFalse("isSyncInProgress letto prima della pausa", coordinator.queriedWhileNotPaused)
    }

    // ---- S-71s: l'Annulla di un Sostituisci legge il backup automatico anche oltre i 50 MB dei file utente ----

    @Test
    fun undoReplaceReadsAutomaticBackupLargerThanUserFileLimitS71s() = runBlocking {
        val storage = ImportBackupStorage(File(tempDir, "undo-large"))
        val applier = ImportApplier(store = sqliteStore, storage = storage, syncCoordinator = RecordingSyncCoordinator())
        val parsed = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        applier.apply(ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC), null, "EUR")
        val small = ImportReader.read(readFixture("backup-v2-demo-roundtrip.json"), ZoneOffset.UTC)
        val replaced = applier.apply(
            ImportPlanner.plan(small, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC), null, "EUR",
        )
        // Backup valido ma più grande del limite dei file scelti dall'utente (spazi in coda = JSON valido).
        val backup = storage.backupFile(replaced.backupFileName!!)!!
        backup.appendBytes(ByteArray(com.bucktrail.android.domain.importer.ImportLimits.MAX_FILE_BYTES) { ' '.code.toByte() })
        val undone = applier.undoLastImport(zone = ZoneOffset.UTC)
        assertEquals(1, undone.counts.created.transactions)
    }

    // ---- S-71s: stress test volumi (si accende con S71S_STRESS=1, misure nel log con prefisso S71S) ----

    @Test
    fun stressVolumesApplyReplaceUndoS71s() = runBlocking {
        org.junit.Assume.assumeTrue(System.getenv("S71S_STRESS") == "1")
        val count = System.getenv("S71S_COUNT")?.toIntOrNull() ?: 190_000
        val rt = Runtime.getRuntime()
        var peakMb = 0L
        val sampler = Thread {
            try {
                while (true) {
                    peakMb = maxOf(peakMb, (rt.totalMemory() - rt.freeMemory()) / 1_048_576)
                    Thread.sleep(20)
                }
            } catch (_: InterruptedException) {}
        }.apply { isDaemon = true; start() }
        fun <T> step(label: String, body: () -> T): T {
            System.gc(); peakMb = 0
            val t0 = System.nanoTime()
            val value = body()
            println("S71S $label: ${"%.2f".format((System.nanoTime() - t0) / 1e9)} s, picco heap ${peakMb} MB (max ${rt.maxMemory() / 1_048_576} MB)")
            return value
        }
        fun id(prefix: String, i: Int) = "$prefix-0000-4000-8000-" + "%012X".format(i)
        val sb = StringBuilder(count * 230)
        sb.append("""{"formatVersion":2,"app":"Bucktrail","platform":"android","exportedAt":"2026-11-29T10:00:00Z","currencyCode":"EUR","categories":[],"budgets":[],"goals":[],"recurringRules":[],"accounts":[""")
        for (a in 0 until 3) {
            if (a > 0) sb.append(',')
            sb.append("""{"id":"${id("A7100000", a)}","name":"Conto $a","type":"Conto Bancario","initialBalance":1000,"sortOrder":$a,"createdAt":"2016-01-01T00:00:00Z"}""")
        }
        sb.append("""],"transactions":[""")
        val base = 1_451_606_400L
        for (i in 0 until count) {
            if (i > 0) sb.append(',')
            val cents = 100 + (i * 37) % 99_900
            val date = Instant.ofEpochSecond(base + i * 1_650L).toString()
            val type = if (i % 5 == 0) "Entrata" else "Uscita"
            sb.append("""{"id":"${id("B7100000", i)}","name":"Movimento $i","amount":${cents / 100}.${"%02d".format(cents % 100)},"type":"$type","date":"$date","category":"Casa","accountId":"${id("A7100000", i % 3)}"}""")
        }
        sb.append("]}")
        val bytes = sb.toString().toByteArray(Charsets.UTF_8)
        println("S71S file compatto $count movimenti: ${bytes.size} byte")

        val storage = ImportBackupStorage(File(tempDir, "stress"), diskSpaceProvider = { 50_000_000_000L })
        val applier = ImportApplier(store = sqliteStore, storage = storage, syncCoordinator = RecordingSyncCoordinator())
        val file = step("lettura") { ImportReader.read(bytes, ZoneOffset.UTC) }
        assertEquals(count, file.transactions.size)
        val empty = applier.snapshotApp(null, "EUR")
        val plan = step("piano Aggiungi") { ImportPlanner.plan(file, empty, ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC) }
        val added = step("applica Aggiungi") { runBlocking { applier.apply(plan, userEmail = null, currencyCode = "EUR") } }
        assertEquals(count, added.counts.created.transactions)
        println("S71S diario: ${storage.journalFile.length()} byte")

        val raw = sqliteStore.readSnapshot()
        val exported = step("export v2") {
            JsonExport.buildV2(raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules,
                Instant.now(), null, "EUR").toByteArray(Charsets.UTF_8)
        }
        println("S71S export Android di $count movimenti: ${exported.size} byte; limite ${com.bucktrail.android.domain.importer.ImportLimits.MAX_FILE_BYTES}")

        val small = ImportReader.read(readFixture("backup-v2-full.json"), ZoneOffset.UTC)
        val snap = applier.snapshotApp(null, "EUR")
        val replacePlan = step("piano Sostituisci") { ImportPlanner.plan(small, snap, ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC) }
        val replaced = step("applica Sostituisci") { runBlocking { applier.apply(replacePlan, userEmail = null, currencyCode = "EUR") } }
        println("S71S backup automatico prima del Sostituisci: ${storage.readBackupData(replaced.backupFileName!!).size} byte")
        try {
            val undone = step("Annulla Sostituisci") { runBlocking { applier.undoLastImport(zone = ZoneOffset.UTC) } }
            println("S71S Annulla Sostituisci: ok, ricreati ${undone.counts.created.transactions}")
            assertEquals(count, undone.counts.created.transactions)
        } catch (e: ImportApplyError) {
            println("S71S Annulla Sostituisci: FALLITO con $e")
            fail("Annulla Sostituisci fallito con $count movimenti: $e")
        } finally {
            sampler.interrupt()
        }
    }

    // ---- S-71s: andata e ritorno incrociata (export iOS -> import Android -> export Android, riletto poi da iOS) ----

    @Test
    fun crossPlatformRoundTripWritesAndroidExportS71s() = runBlocking {
        val out = System.getenv("S71S_XOUT")
        org.junit.Assume.assumeTrue(out != null)
        for (name in listOf("backup-v2-demo-roundtrip.json", "backup-v2-precision-amounts.json", "backup-v2-recurring-with-occurrences.json")) {
            val store = SqliteRoomV3ImportStore()
            val applier = ImportApplier(store = store, storage = ImportBackupStorage(File(tempDir, "cross-$name")), syncCoordinator = RecordingSyncCoordinator())
            val parsed = ImportReader.read(readFixture(name), ZoneOffset.UTC)
            val plan = ImportPlanner.plan(parsed, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE, conflictResolution = ImportConflictResolution.USE_FILE), ZoneOffset.UTC)
            applier.apply(plan, userEmail = parsed.userEmail, currencyCode = parsed.currencyCode ?: "EUR")
            val raw = store.readSnapshot()
            val exported = JsonExport.buildV2(raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules,
                Instant.parse("2026-11-29T10:00:00Z"), parsed.userEmail, parsed.currencyCode ?: "EUR")
            File(out!!).apply { mkdirs() }.resolve("android-$name").writeText(exported, Charsets.UTF_8)
            // Rilettura Android del proprio export: nessuna modifica.
            val again = ImportPlanner.plan(ImportReader.read(exported.toByteArray(Charsets.UTF_8), ZoneOffset.UTC), applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
            assertFalse("$name: il proprio export reimportato cambia qualcosa", again.hasAnyChanges)
            store.close()
        }
    }

    // ---- Helpers & Fakes ----

    private fun readFixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }
            .use { it.readBytes() }

    private fun locateResDir(): File {
        val candidates = listOf(
            File("src/main/res"),
            File("app/src/main/res"),
        )
        return candidates.first { it.isDirectory }
    }

    private class RecordingSyncCoordinator : ImportSyncCoordinator {
        @Volatile var syncBusy = false
        var pauseCalls = 0
        var resumeCalls = 0
        var recordedInTransaction = false
        var flushCalls = 0
        var flushedBeforeResume = true

        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean get() = syncBusy
        override fun pauseSync() { pauseCalls += 1 }
        override fun recordSyncChangesInTransaction(
            dirtyTransactionIds: Set<String>,
            deletedAccountIds: Set<String>,
            createdAccountIds: Set<String>,
            hasChanges: Boolean,
            stamp: Long,
        ): Any {
            recordedInTransaction = true
            return Unit
        }
        override fun flushSyncState() { flushCalls += 1 }
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {
            if (flushCalls <= resumeCalls) flushedBeforeResume = false
            resumeCalls += 1
        }
    }

    private class PauseOrderSyncCoordinator : ImportSyncCoordinator {
        private var paused = false
        var pauseCalls = 0
        var queriedWhileNotPaused = false

        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean
            get() { if (!paused) queriedWhileNotPaused = true; return false }
        override fun pauseSync() { paused = true; pauseCalls += 1 }
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) { paused = false }
    }

    private class TestSyncStateStore : SyncStateStore {
        override var lastUserId: String? = null
        override var syncedUserId: String? = null
        override var lastPull: Long = 0
        override var hasPendingChanges: Boolean = false
        override var lastSyncedCount: Int = -1
        override var baseline: SyncBaseline? = null
        private var dirtyMap = mapOf<String, Long>()
        private val deletionsByUser = HashMap<String, Set<String>>()

        override fun dirty(): Map<String, Long> = dirtyMap
        override fun markDirty(ids: Collection<String>, stamp: Long) { dirtyMap = dirtyMap + ids.associateWith { stamp } }
        override fun clearDirty(uploaded: Map<String, Long>) { dirtyMap = dirtyMap.filter { (id, st) -> uploaded[id] != st } }
        override fun accountDeletions(user: String): Set<String> = deletionsByUser[user.lowercase()].orEmpty()
        override fun setAccountDeletions(user: String, ids: Set<String>) { deletionsByUser[user.lowercase()] = ids.toSet() }
        override fun reset() { dirtyMap = emptyMap(); deletionsByUser.clear(); baseline = null }
    }

    private class InMemorySessionStore(private var current: Session?) : SessionStore {
        override fun load(): Session? = current
        override fun save(session: Session?) { current = session }
    }

    private class FakeMigrationSecrets(private var pendingMarker: E2EMigrationMarker?) : MigrationSecrets {
        private val deks = HashMap<String, LocalDek>()
        override fun load(userId: String): LocalDek? = deks[userId.lowercase()]
        override fun save(userId: String, dek: ByteArray) { deks[userId.lowercase()] = LocalDek(dek, "local") }
        override fun remove(userId: String) { deks.remove(userId.lowercase()) }
        override fun marker(): E2EMigrationMarker? = pendingMarker
        override fun saveMarker(marker: E2EMigrationMarker) { pendingMarker = marker }
        override fun clearMarker(userId: String) { pendingMarker = null }
        override fun clear(userId: String) { deks.remove(userId.lowercase()); pendingMarker = null }
    }

    private class SqliteLocalStoreAdapter(private val sqlite: SqliteRoomV3ImportStore) : LocalStore {
        override suspend fun snapshot(): Snapshot = sqlite.readSnapshot().toSyncSnapshot()
        override suspend fun apply(plan: SyncPlan) {
            sqlite.runInTransaction { session ->
                if (plan.accounts.isNotEmpty()) session.upsertAccounts(plan.accounts)
                if (plan.deleteTransactionIds.isNotEmpty()) session.deleteTransactions(plan.deleteTransactionIds)
                if (plan.deleteBudgetIds.isNotEmpty()) session.deleteBudgets(plan.deleteBudgetIds)
                if (plan.deleteGoalIds.isNotEmpty()) session.deleteGoals(plan.deleteGoalIds)
                if (plan.deleteRuleIds.isNotEmpty()) session.deleteRules(plan.deleteRuleIds)
                if (plan.deleteAccountIds.isNotEmpty()) session.deleteAccounts(plan.deleteAccountIds)
                if (plan.rules.isNotEmpty()) session.upsertRules(plan.rules)
                if (plan.transactions.isNotEmpty()) session.upsertTransactions(plan.transactions)
                if (plan.budgets.isNotEmpty()) session.upsertBudgets(plan.budgets)
                if (plan.goals.isNotEmpty()) session.upsertGoals(plan.goals)
            }
        }
        override suspend fun clear() {
            sqlite.runInTransaction { session ->
                val raw = session.readSnapshot()
                session.deleteTransactions(raw.transactions.map { it.id })
                session.deleteRules(raw.recurringRules.map { it.id })
                session.deleteBudgets(raw.budgets.map { it.id })
                session.deleteGoals(raw.goals.map { it.id })
                session.deleteAccounts(raw.accounts.map { it.id })
            }
        }
    }

    /**
     * Implementazione reale di [ImportDatabaseStore] su SQLite JDBC in-memory con lo schema Room v3 esatto
     * (`PRAGMA foreign_keys = ON`, `FOREIGN KEY ... ON DELETE CASCADE`, `@Upsert` via `ON CONFLICT DO UPDATE`
     * e vere transazioni SQLite con rollback).
     */
    private class SqliteRoomV3ImportStore : ImportDatabaseStore, AutoCloseable {
        private val conn: Connection = DriverManager.getConnection("jdbc:sqlite::memory:")
        var committedTransactions = 0
        var rolledBackTransactions = 0

        init {
            conn.createStatement().use { st ->
                st.execute("PRAGMA foreign_keys = ON")
                st.execute(
                    "CREATE TABLE `accounts` (`id` TEXT NOT NULL, `name` TEXT NOT NULL, `type` TEXT NOT NULL, " +
                        "`initialBalanceCents` INTEGER NOT NULL, `colorHex` TEXT NOT NULL, `createdAt` INTEGER NOT NULL, " +
                        "`isArchived` INTEGER NOT NULL, `isExcludedFromTotal` INTEGER NOT NULL, PRIMARY KEY(`id`))",
                )
                st.execute(
                    "CREATE TABLE `transactions` (`id` TEXT NOT NULL, `accountId` TEXT, `name` TEXT NOT NULL, " +
                        "`amountCents` INTEGER NOT NULL, `type` TEXT NOT NULL, `category` TEXT NOT NULL, " +
                        "`categoryIcon` TEXT NOT NULL, `date` INTEGER NOT NULL, `isDone` INTEGER NOT NULL DEFAULT 1, " +
                        "`isFixed` INTEGER NOT NULL DEFAULT 0, `isTransfer` INTEGER NOT NULL DEFAULT 0, " +
                        "`transferGroupId` TEXT NOT NULL DEFAULT '', `notes` TEXT NOT NULL DEFAULT '', " +
                        "`recurringFrequency` TEXT NOT NULL DEFAULT '', `templateId` TEXT NOT NULL DEFAULT '', " +
                        "`createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`), " +
                        "FOREIGN KEY(`accountId`) REFERENCES `accounts`(`id`) ON UPDATE NO ACTION ON DELETE CASCADE)",
                )
                st.execute(
                    "CREATE TABLE `budgets` (`id` TEXT NOT NULL, `accountId` TEXT, `category` TEXT NOT NULL, " +
                        "`categoryIcon` TEXT NOT NULL, `monthlyLimitCents` INTEGER NOT NULL, `month` INTEGER NOT NULL, " +
                        "`year` INTEGER NOT NULL, `createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`), " +
                        "FOREIGN KEY(`accountId`) REFERENCES `accounts`(`id`) ON UPDATE NO ACTION ON DELETE CASCADE)",
                )
                st.execute(
                    "CREATE TABLE `goals` (`id` TEXT NOT NULL, `name` TEXT NOT NULL, `emoji` TEXT NOT NULL, " +
                        "`targetCents` INTEGER NOT NULL, `currentCents` INTEGER NOT NULL DEFAULT 0, `deadline` INTEGER, " +
                        "`isCompleted` INTEGER NOT NULL DEFAULT 0, `createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`))",
                )
                st.execute(
                    "CREATE TABLE `categories` (`id` TEXT NOT NULL, `name` TEXT NOT NULL, `icon` TEXT NOT NULL, " +
                        "`isDefault` INTEGER NOT NULL, `sortOrder` INTEGER NOT NULL, `createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`))",
                )
                st.execute(
                    "CREATE TABLE `recurring_rules` (`id` TEXT NOT NULL, `name` TEXT NOT NULL, `type` TEXT NOT NULL, " +
                        "`category` TEXT NOT NULL, `categoryIcon` TEXT NOT NULL, `notes` TEXT NOT NULL DEFAULT '', " +
                        "`amountCents` INTEGER NOT NULL, `isFixed` INTEGER NOT NULL DEFAULT 0, `accountId` TEXT, " +
                        "`frequency` TEXT NOT NULL, `startDate` INTEGER NOT NULL, `endDate` INTEGER, " +
                        "`exceptionsJson` TEXT NOT NULL DEFAULT '{}', `materializedThrough` INTEGER, " +
                        "`createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`))",
                )
            }
        }

        suspend fun seed(
            accounts: List<AccountEntity> = emptyList(),
            categories: List<CategoryEntity> = emptyList(),
            transactions: List<TransactionEntity> = emptyList(),
            rules: List<RecurringRuleEntity> = emptyList(),
            budgets: List<BudgetEntity> = emptyList(),
            goals: List<GoalEntity> = emptyList(),
        ) {
            val prevCommitted = committedTransactions
            runInTransaction { s ->
                if (accounts.isNotEmpty()) s.upsertAccounts(accounts)
                if (categories.isNotEmpty()) s.upsertCategories(categories)
                if (rules.isNotEmpty()) s.upsertRules(rules)
                if (transactions.isNotEmpty()) s.upsertTransactions(transactions)
                if (budgets.isNotEmpty()) s.upsertBudgets(budgets)
                if (goals.isNotEmpty()) s.upsertGoals(goals)
            }
            committedTransactions = prevCommitted
        }

        override suspend fun readSnapshot(): ImportRawStoreSnapshot = synchronized(conn) { readAll() }

        override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
            conn.autoCommit = false
            return try {
                val result = block(SessionImpl())
                conn.commit()
                committedTransactions += 1
                result
            } catch (t: Throwable) {
                runCatching { conn.rollback() }
                rolledBackTransactions += 1
                throw t
            } finally {
                runCatching { conn.autoCommit = true }
            }
        }

        private fun readAll(): ImportRawStoreSnapshot = ImportRawStoreSnapshot(
            accounts = queryAccounts(),
            categories = queryCategories(),
            transactions = queryTransactions(),
            recurringRules = queryRules(),
            budgets = queryBudgets(),
            goals = queryGoals(),
        )

        private fun queryAccounts(): List<AccountEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM accounts ORDER BY createdAt, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        add(
                            AccountEntity(
                                id = rs.getString("id"),
                                name = rs.getString("name"),
                                type = rs.getString("type"),
                                initialBalanceCents = rs.getLong("initialBalanceCents"),
                                colorHex = rs.getString("colorHex"),
                                createdAt = rs.getLong("createdAt"),
                                isArchived = rs.getInt("isArchived") != 0,
                                isExcludedFromTotal = rs.getInt("isExcludedFromTotal") != 0,
                            ),
                        )
                    }
                }
            }
        }

        private fun queryCategories(): List<CategoryEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM categories ORDER BY sortOrder, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        add(
                            CategoryEntity(
                                id = rs.getString("id"),
                                name = rs.getString("name"),
                                icon = rs.getString("icon"),
                                isDefault = rs.getInt("isDefault") != 0,
                                sortOrder = rs.getInt("sortOrder"),
                                createdAt = rs.getLong("createdAt"),
                            ),
                        )
                    }
                }
            }
        }

        private fun queryTransactions(): List<TransactionEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM transactions ORDER BY date DESC, createdAt DESC, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        add(
                            TransactionEntity(
                                id = rs.getString("id"),
                                accountId = rs.getString("accountId"),
                                name = rs.getString("name"),
                                amountCents = rs.getLong("amountCents"),
                                type = rs.getString("type"),
                                category = rs.getString("category"),
                                categoryIcon = rs.getString("categoryIcon"),
                                date = rs.getLong("date"),
                                isDone = rs.getInt("isDone") != 0,
                                isFixed = rs.getInt("isFixed") != 0,
                                isTransfer = rs.getInt("isTransfer") != 0,
                                transferGroupId = rs.getString("transferGroupId"),
                                notes = rs.getString("notes"),
                                recurringFrequency = rs.getString("recurringFrequency"),
                                templateId = rs.getString("templateId"),
                                createdAt = rs.getLong("createdAt"),
                            ),
                        )
                    }
                }
            }
        }

        private fun queryRules(): List<RecurringRuleEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM recurring_rules ORDER BY createdAt, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        val end = rs.getObject("endDate")?.let { (it as Number).toLong() }
                        val mat = rs.getObject("materializedThrough")?.let { (it as Number).toLong() }
                        add(
                            RecurringRuleEntity(
                                id = rs.getString("id"),
                                name = rs.getString("name"),
                                type = rs.getString("type"),
                                category = rs.getString("category"),
                                categoryIcon = rs.getString("categoryIcon"),
                                notes = rs.getString("notes"),
                                amountCents = rs.getLong("amountCents"),
                                isFixed = rs.getInt("isFixed") != 0,
                                accountId = rs.getString("accountId"),
                                frequency = rs.getString("frequency"),
                                startDate = rs.getLong("startDate"),
                                endDate = end,
                                exceptionsJson = rs.getString("exceptionsJson"),
                                materializedThrough = mat,
                                createdAt = rs.getLong("createdAt"),
                            ),
                        )
                    }
                }
            }
        }

        private fun queryBudgets(): List<BudgetEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM budgets ORDER BY createdAt, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        add(
                            BudgetEntity(
                                id = rs.getString("id"),
                                accountId = rs.getString("accountId"),
                                category = rs.getString("category"),
                                categoryIcon = rs.getString("categoryIcon"),
                                monthlyLimitCents = rs.getLong("monthlyLimitCents"),
                                month = rs.getInt("month"),
                                year = rs.getInt("year"),
                                createdAt = rs.getLong("createdAt"),
                            ),
                        )
                    }
                }
            }
        }

        private fun queryGoals(): List<GoalEntity> = conn.createStatement().use { st ->
            st.executeQuery("SELECT * FROM goals ORDER BY createdAt, id").use { rs ->
                buildList {
                    while (rs.next()) {
                        val dl = rs.getObject("deadline")?.let { (it as Number).toLong() }
                        add(
                            GoalEntity(
                                id = rs.getString("id"),
                                name = rs.getString("name"),
                                emoji = rs.getString("emoji"),
                                targetCents = rs.getLong("targetCents"),
                                currentCents = rs.getLong("currentCents"),
                                deadline = dl,
                                isCompleted = rs.getInt("isCompleted") != 0,
                                createdAt = rs.getLong("createdAt"),
                            ),
                        )
                    }
                }
            }
        }

        private inner class SessionImpl : ImportStoreSession {
            override suspend fun readSnapshot(): ImportRawStoreSnapshot = readAll()

            override suspend fun upsertAccounts(accounts: List<AccountEntity>) {
                val sql = "INSERT INTO accounts (id, name, type, initialBalanceCents, colorHex, createdAt, isArchived, isExcludedFromTotal) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET " +
                    "name=excluded.name, type=excluded.type, initialBalanceCents=excluded.initialBalanceCents, " +
                    "colorHex=excluded.colorHex, createdAt=excluded.createdAt, isArchived=excluded.isArchived, " +
                    "isExcludedFromTotal=excluded.isExcludedFromTotal"
                conn.prepareStatement(sql).use { ps ->
                    for (a in accounts) {
                        ps.setString(1, a.id); ps.setString(2, a.name); ps.setString(3, a.type)
                        ps.setLong(4, a.initialBalanceCents); ps.setString(5, a.colorHex); ps.setLong(6, a.createdAt)
                        ps.setInt(7, if (a.isArchived) 1 else 0); ps.setInt(8, if (a.isExcludedFromTotal) 1 else 0)
                        ps.executeUpdate()
                    }
                }
            }

            override suspend fun upsertCategories(categories: List<CategoryEntity>) {
                val sql = "INSERT INTO categories (id, name, icon, isDefault, sortOrder, createdAt) VALUES (?, ?, ?, ?, ?, ?) " +
                    "ON CONFLICT(id) DO UPDATE SET name=excluded.name, icon=excluded.icon, isDefault=excluded.isDefault, " +
                    "sortOrder=excluded.sortOrder, createdAt=excluded.createdAt"
                conn.prepareStatement(sql).use { ps ->
                    for (c in categories) {
                        ps.setString(1, c.id); ps.setString(2, c.name); ps.setString(3, c.icon)
                        ps.setInt(4, if (c.isDefault) 1 else 0); ps.setInt(5, c.sortOrder); ps.setLong(6, c.createdAt)
                        ps.executeUpdate()
                    }
                }
            }

            override suspend fun upsertRules(rules: List<RecurringRuleEntity>) {
                val sql = "INSERT INTO recurring_rules (id, name, type, category, categoryIcon, notes, amountCents, isFixed, " +
                    "accountId, frequency, startDate, endDate, exceptionsJson, materializedThrough, createdAt) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET " +
                    "name=excluded.name, type=excluded.type, category=excluded.category, categoryIcon=excluded.categoryIcon, " +
                    "notes=excluded.notes, amountCents=excluded.amountCents, isFixed=excluded.isFixed, accountId=excluded.accountId, " +
                    "frequency=excluded.frequency, startDate=excluded.startDate, endDate=excluded.endDate, " +
                    "exceptionsJson=excluded.exceptionsJson, materializedThrough=excluded.materializedThrough, createdAt=excluded.createdAt"
                conn.prepareStatement(sql).use { ps ->
                    for (r in rules) {
                        ps.setString(1, r.id); ps.setString(2, r.name); ps.setString(3, r.type)
                        ps.setString(4, r.category); ps.setString(5, r.categoryIcon); ps.setString(6, r.notes)
                        ps.setLong(7, r.amountCents); ps.setInt(8, if (r.isFixed) 1 else 0)
                        if (r.accountId == null) ps.setNull(9, Types.VARCHAR) else ps.setString(9, r.accountId)
                        ps.setString(10, r.frequency); ps.setLong(11, r.startDate)
                        if (r.endDate == null) ps.setNull(12, Types.BIGINT) else ps.setLong(12, r.endDate)
                        ps.setString(13, r.exceptionsJson)
                        if (r.materializedThrough == null) ps.setNull(14, Types.BIGINT) else ps.setLong(14, r.materializedThrough)
                        ps.setLong(15, r.createdAt)
                        ps.executeUpdate()
                    }
                }
            }

            override suspend fun upsertTransactions(transactions: List<TransactionEntity>) {
                val sql = "INSERT OR REPLACE INTO transactions (id, accountId, name, amountCents, type, category, categoryIcon, " +
                    "date, isDone, isFixed, isTransfer, transferGroupId, notes, recurringFrequency, templateId, createdAt) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
                conn.prepareStatement(sql).use { ps ->
                    for (t in transactions) {
                        ps.setString(1, t.id)
                        if (t.accountId == null) ps.setNull(2, Types.VARCHAR) else ps.setString(2, t.accountId)
                        ps.setString(3, t.name); ps.setLong(4, t.amountCents); ps.setString(5, t.type)
                        ps.setString(6, t.category); ps.setString(7, t.categoryIcon); ps.setLong(8, t.date)
                        ps.setInt(9, if (t.isDone) 1 else 0); ps.setInt(10, if (t.isFixed) 1 else 0)
                        ps.setInt(11, if (t.isTransfer) 1 else 0); ps.setString(12, t.transferGroupId)
                        ps.setString(13, t.notes); ps.setString(14, t.recurringFrequency)
                        ps.setString(15, t.templateId); ps.setLong(16, t.createdAt)
                        ps.executeUpdate()
                    }
                }
            }

            override suspend fun upsertBudgets(budgets: List<BudgetEntity>) {
                val sql = "INSERT INTO budgets (id, accountId, category, categoryIcon, monthlyLimitCents, month, year, createdAt) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET accountId=excluded.accountId, " +
                    "category=excluded.category, categoryIcon=excluded.categoryIcon, monthlyLimitCents=excluded.monthlyLimitCents, " +
                    "month=excluded.month, year=excluded.year, createdAt=excluded.createdAt"
                conn.prepareStatement(sql).use { ps ->
                    for (b in budgets) {
                        ps.setString(1, b.id)
                        if (b.accountId == null) ps.setNull(2, Types.VARCHAR) else ps.setString(2, b.accountId)
                        ps.setString(3, b.category); ps.setString(4, b.categoryIcon)
                        ps.setLong(5, b.monthlyLimitCents); ps.setInt(6, b.month); ps.setInt(7, b.year); ps.setLong(8, b.createdAt)
                        ps.executeUpdate()
                    }
                }
            }

            override suspend fun upsertGoals(goals: List<GoalEntity>) {
                val sql = "INSERT INTO goals (id, name, emoji, targetCents, currentCents, deadline, isCompleted, createdAt) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, emoji=excluded.emoji, " +
                    "targetCents=excluded.targetCents, currentCents=excluded.currentCents, deadline=excluded.deadline, " +
                    "isCompleted=excluded.isCompleted, createdAt=excluded.createdAt"
                conn.prepareStatement(sql).use { ps ->
                    for (g in goals) {
                        ps.setString(1, g.id); ps.setString(2, g.name); ps.setString(3, g.emoji)
                        ps.setLong(4, g.targetCents); ps.setLong(5, g.currentCents)
                        if (g.deadline == null) ps.setNull(6, Types.BIGINT) else ps.setLong(6, g.deadline)
                        ps.setInt(7, if (g.isCompleted) 1 else 0); ps.setLong(8, g.createdAt)
                        ps.executeUpdate()
                    }
                }
            }

            private fun deleteIds(table: String, ids: List<String>) {
                if (ids.isEmpty()) return
                val placeholders = ids.joinToString(",") { "?" }
                conn.prepareStatement("DELETE FROM $table WHERE id IN ($placeholders)").use { ps ->
                    ids.forEachIndexed { idx, id -> ps.setString(idx + 1, id) }
                    ps.executeUpdate()
                }
            }

            override suspend fun deleteTransactions(ids: List<String>) = deleteIds("transactions", ids)
            override suspend fun deleteBudgets(ids: List<String>) = deleteIds("budgets", ids)
            override suspend fun deleteGoals(ids: List<String>) = deleteIds("goals", ids)
            override suspend fun deleteRules(ids: List<String>) = deleteIds("recurring_rules", ids)
            override suspend fun deleteCategories(ids: List<String>) = deleteIds("categories", ids)
            override suspend fun deleteAccounts(ids: List<String>) = deleteIds("accounts", ids)

            override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
                if (accountIds.isEmpty()) return
                val placeholders = accountIds.joinToString(",") { "?" }
                conn.prepareStatement("UPDATE transactions SET accountId = NULL WHERE accountId IN ($placeholders)").use { ps ->
                    accountIds.forEachIndexed { idx, id -> ps.setString(idx + 1, id) }
                    ps.executeUpdate()
                }
            }

            override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
                if (accountIds.isEmpty()) return
                val placeholders = accountIds.joinToString(",") { "?" }
                conn.prepareStatement("UPDATE budgets SET accountId = NULL WHERE accountId IN ($placeholders)").use { ps ->
                    accountIds.forEachIndexed { idx, id -> ps.setString(idx + 1, id) }
                    ps.executeUpdate()
                }
            }
        }

        override fun close() {
            runCatching { conn.close() }
        }
    }
}
