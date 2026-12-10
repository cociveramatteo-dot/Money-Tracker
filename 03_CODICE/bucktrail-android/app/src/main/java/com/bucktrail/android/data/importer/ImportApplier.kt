package com.bucktrail.android.data.importer

import android.content.res.Resources
import androidx.room.withTransaction
import com.bucktrail.android.BucktrailDatabase
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BucktrailDao
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Categories
import com.bucktrail.android.domain.importer.ImportAccountSnapshot
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportBudgetSnapshot
import com.bucktrail.android.domain.importer.ImportCategorySnapshot
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportDeterministicUuid
import com.bucktrail.android.domain.importer.ImportEntityCounts
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportGoalSnapshot
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlan
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportRecurringRuleSnapshot
import com.bucktrail.android.domain.importer.ImportTextNormalizer
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.domain.importer.parseUuidOrNull
import com.bucktrail.android.sync.Snapshot
import com.bucktrail.android.sync.SyncService
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import java.util.logging.Logger

// MARK: - Localization Helpers (7 lingue: conto «Importato» e categoria «Altro»)

object ImportLocalization {
    const val FALLBACK_ACCOUNT_KEY: String = "Importato"
    const val DEFAULT_CATEGORY_KEY: String = "Altro"

    fun fallbackAccountName(resources: Resources): String =
        resources.getString(R.string.importato).trim().ifEmpty { FALLBACK_ACCOUNT_KEY }

    fun defaultCategoryDisplayName(resources: Resources): String =
        resources.getString(R.string.altro).trim().ifEmpty { DEFAULT_CATEGORY_KEY }

    fun defaultOptions(
        mode: ImportMode = ImportMode.ADD,
        fallbackAccountName: String = FALLBACK_ACCOUNT_KEY,
    ): ImportOptions = ImportOptions(
        mode = mode,
        fallbackAccountName = fallbackAccountName.trim().ifEmpty { FALLBACK_ACCOUNT_KEY },
    )
}

// MARK: - Public Result & Preview Types

data class ImportApplyResult(
    val mode: ImportMode,
    val counts: ImportAppliedCounts,
    val backupFileName: String?,
    val journal: ImportJournal?,
    /** Numero di transazioni Room salvate (I9: 1 se ci sono modifiche, 0 se no-op). */
    val saveCount: Int,
)

data class ImportUndoPreview(
    val journal: ImportJournal,
    /** Caso 25: numero di movimenti importati che l'utente ha modificato dopo l'importazione. */
    val modifiedImportedTransactionsCount: Int,
    /** S-88: spese divise che l'Annulla di un «Aggiungi» rimuove (importate o fatte dopo su movimenti importati). */
    val removedSplitsCount: Int = 0,
    /** S-88c: incassi delle spese divise che lo stesso Annulla rimuove (anche quelli registrati dopo l'import). */
    val removedSplitPaymentsCount: Int = 0,
)

data class ImportUndoResult(
    val undoneMode: ImportMode,
    val counts: ImportAppliedCounts,
    val saveCount: Int,
    /** Copia di sicurezza automatica creata prima di annullare un «Sostituisci» (null per «Aggiungi»). */
    val backupFileName: String? = null,
)

// MARK: - Recurrence Pause Gate (S-71e / S-71c1: ferma anche le ricorrenze durante l'import)

class ImportRecurrenceGate {
    @Volatile
    var isPaused: Boolean = false
        private set

    @Volatile
    var hasDeferredMaterialization: Boolean = false
        private set

    fun pause() {
        isPaused = true
        hasDeferredMaterialization = false
    }

    /** Chiamato da `materializeDue`: `true` se può eseguire subito, `false` se rinviato a fine import. */
    fun tryRunOrDefer(): Boolean {
        if (isPaused) {
            hasDeferredMaterialization = true
            return false
        }
        return true
    }

    /** Riprende la materializzazione e restituisce `true` se era stata rinviata durante la pausa. */
    fun resumeAndConsumeDeferred(): Boolean {
        isPaused = false
        val wasDeferred = hasDeferredMaterialization
        hasDeferredMaterialization = false
        return wasDeferred
    }
}

// MARK: - Sync Coordination Protocol & Live Adapter (I10, casi 21–24, S-71c1/S-71c2)

interface ImportSyncCoordinator {
    fun checkEligibility()
    val isSyncInProgress: Boolean
    fun pauseSync()

    /**
     * Registra dirty/cancellazioni conti/pending **dentro la stessa transazione Room** dell'import.
     * Restituisce un token opaco da passare a [rollbackSyncChanges] in caso di rollback della transazione.
     */
    fun recordSyncChangesInTransaction(
        dirtyTransactionIds: Set<String>,
        deletedAccountIds: Set<String>,
        createdAccountIds: Set<String>,
        hasChanges: Boolean,
        stamp: Long,
    ): Any? = null

    /** Ripristina esattamente lo stato sync precedente se la transazione Room va in rollback. */
    fun rollbackSyncChanges(token: Any?) {}

    /** Scrive su disco i segni sync dopo un import o un Annulla riusciti (S-71s3). Chiamato fuori dal main thread. */
    fun flushSyncState() {}

    /** Riprende sync e ricorrenze dopo la chiusura della transazione (riallineando il watcher). */
    fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?)
}

class LiveImportSyncCoordinator(
    private val syncService: SyncService,
    private val isDemo: () -> Boolean,
    private val recurrenceGate: ImportRecurrenceGate = ImportRecurrenceGate(),
    private val onReplayRecurrences: () -> Unit = {},
) : ImportSyncCoordinator {
    @Volatile
    private var holdsPauseLock: Boolean = false

    override val isSyncInProgress: Boolean
        get() = syncService.isSyncBusy

    override fun checkEligibility() {
        if (isDemo() || syncService.isSyncDisabled()) {
            throw ImportApplyError.DemoModeNotAllowed
        }
        if (syncService.isClosingAccount) {
            throw ImportApplyError.AccountClosing
        }
        if (syncService.hasActiveOrPendingE2EMigration()) {
            throw ImportApplyError.AdvancedProtectionTransitionInProgress
        }
        if (syncService.isE2ELocked()) {
            throw ImportApplyError.AdvancedProtectionLocked
        }
    }

    override fun pauseSync() {
        checkEligibility()
        recurrenceGate.pause()
        syncService.pauseForImport()
        holdsPauseLock = true
    }

    override fun recordSyncChangesInTransaction(
        dirtyTransactionIds: Set<String>,
        deletedAccountIds: Set<String>,
        createdAccountIds: Set<String>,
        hasChanges: Boolean,
        stamp: Long,
    ): Any? = syncService.recordImportChangesInTransaction(
        dirtyTransactionIds = dirtyTransactionIds,
        deletedAccountIds = deletedAccountIds,
        createdAccountIds = createdAccountIds,
        hasChanges = hasChanges,
        stamp = stamp,
    )

    override fun rollbackSyncChanges(token: Any?) {
        syncService.rollbackImportChanges(token as? SyncService.ImportSyncStateRollback)
    }

    override fun flushSyncState() {
        syncService.flushImportSyncState()
    }

    override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {
        if (!holdsPauseLock) return
        holdsPauseLock = false
        syncService.resumeAfterImport(
            hasLocalChanges = hasLocalChanges,
            postApplySnapshot = postApplySnapshot,
        )
        if (recurrenceGate.resumeAndConsumeDeferred()) {
            onReplayRecurrences()
        }
    }
}

/** Adattatore usato quando la configurazione Supabase è assente (modalità puramente locale). */
class LocalOnlyImportSyncCoordinator(
    private val isDemo: () -> Boolean,
    private val recurrenceGate: ImportRecurrenceGate = ImportRecurrenceGate(),
    private val onReplayRecurrences: () -> Unit = {},
) : ImportSyncCoordinator {
    @Volatile
    private var holdsPauseLock: Boolean = false

    override val isSyncInProgress: Boolean = false

    override fun checkEligibility() {
        if (isDemo()) throw ImportApplyError.DemoModeNotAllowed
    }

    override fun pauseSync() {
        checkEligibility()
        recurrenceGate.pause()
        holdsPauseLock = true
    }

    override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {
        if (!holdsPauseLock) return
        holdsPauseLock = false
        if (recurrenceGate.resumeAndConsumeDeferred()) {
            onReplayRecurrences()
        }
    }
}

// MARK: - Room Store Abstraction (unica transazione Room, testabile anche su SQLite reale)

data class ImportRawStoreSnapshot(
    val accounts: List<AccountEntity>,
    val categories: List<CategoryEntity>,
    val transactions: List<TransactionEntity>,
    val recurringRules: List<RecurringRuleEntity>,
    val budgets: List<BudgetEntity>,
    val goals: List<GoalEntity>,
    // S-88: spese divise e incassi (in coda, così i costruttori esistenti restano validi); finiscono nel backup automatico.
    val splits: List<SplitEntity> = emptyList(),
    val splitPayments: List<SplitPaymentEntity> = emptyList(),
) {
    fun toSyncSnapshot(): Snapshot = Snapshot(
        accounts = accounts,
        transactions = transactions,
        budgets = budgets,
        goals = goals,
        rules = recurringRules,
        // S-88: la base del watcher dopo l'import comprende anche le spese divise (niente push «fantasma»).
        splits = splits,
        splitPayments = splitPayments,
    )
}

interface ImportStoreSession {
    suspend fun readSnapshot(): ImportRawStoreSnapshot
    suspend fun upsertAccounts(accounts: List<AccountEntity>)
    suspend fun upsertCategories(categories: List<CategoryEntity>)
    suspend fun upsertRules(rules: List<RecurringRuleEntity>)
    suspend fun upsertTransactions(transactions: List<TransactionEntity>)
    suspend fun upsertBudgets(budgets: List<BudgetEntity>)
    suspend fun upsertGoals(goals: List<GoalEntity>)
    suspend fun deleteTransactions(ids: List<String>)
    suspend fun deleteBudgets(ids: List<String>)
    suspend fun deleteGoals(ids: List<String>)
    suspend fun deleteRules(ids: List<String>)
    suspend fun deleteCategories(ids: List<String>)
    suspend fun deleteAccounts(ids: List<String>)
    suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>)
    suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>)

    // S-88: spese divise e incassi. Senza implementazione l'operazione fallisce (rollback), mai ignorata in silenzio.
    suspend fun upsertSplits(splits: List<SplitEntity>): Unit = throw UnsupportedOperationException("upsertSplits")
    suspend fun upsertSplitPayments(payments: List<SplitPaymentEntity>): Unit = throw UnsupportedOperationException("upsertSplitPayments")
    suspend fun deleteSplits(ids: List<String>): Unit = throw UnsupportedOperationException("deleteSplits")
    suspend fun deleteSplitPayments(ids: List<String>): Unit = throw UnsupportedOperationException("deleteSplitPayments")
}

interface ImportDatabaseStore {
    suspend fun readSnapshot(): ImportRawStoreSnapshot

    /** S-88b: solo le spese divise, senza leggere tutto il database (il default serve agli store dei test). */
    suspend fun readSplits(): List<SplitEntity> = readSnapshot().splits
    /** S-88c: solo gli incassi delle spese divise (il default serve agli store dei test). */
    suspend fun readSplitPayments(): List<SplitPaymentEntity> = readSnapshot().splitPayments
    suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T
}

class RoomImportDatabaseStore(
    private val database: BucktrailDatabase,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : ImportDatabaseStore {
    override suspend fun readSnapshot(): ImportRawStoreSnapshot = withContext(ioDispatcher) {
        readDaoSnapshot(database.dao())
    }

    override suspend fun readSplits(): List<SplitEntity> = withContext(ioDispatcher) { database.dao().splits() }

    override suspend fun readSplitPayments(): List<SplitPaymentEntity> =
        withContext(ioDispatcher) { database.dao().splitPayments() }

    override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T =
        withContext(ioDispatcher) {
            val dao = database.dao()
            database.withTransaction {
                block(RoomImportStoreSession(dao))
            }
        }

    private suspend fun readDaoSnapshot(dao: BucktrailDao): ImportRawStoreSnapshot = ImportRawStoreSnapshot(
        accounts = dao.accounts(),
        categories = dao.categories(),
        transactions = dao.transactions(),
        recurringRules = dao.rules(),
        budgets = dao.budgets(),
        goals = dao.goals(),
        splits = dao.splits(),
        splitPayments = dao.splitPayments(),
    )

    private inner class RoomImportStoreSession(private val dao: BucktrailDao) : ImportStoreSession {
        override suspend fun readSnapshot(): ImportRawStoreSnapshot = readDaoSnapshot(dao)

        override suspend fun upsertAccounts(accounts: List<AccountEntity>) {
            accounts.chunked(SQLITE_CHUNK).forEach { dao.upsertAccounts(it) }
        }

        override suspend fun upsertCategories(categories: List<CategoryEntity>) {
            categories.chunked(SQLITE_CHUNK).forEach { dao.upsertCategories(it) }
        }

        override suspend fun upsertRules(rules: List<RecurringRuleEntity>) {
            rules.chunked(SQLITE_CHUNK).forEach { dao.upsertRules(it) }
        }

        override suspend fun upsertTransactions(transactions: List<TransactionEntity>) {
            transactions.chunked(SQLITE_CHUNK).forEach { dao.upsertTransactions(it) }
        }

        override suspend fun upsertBudgets(budgets: List<BudgetEntity>) {
            budgets.chunked(SQLITE_CHUNK).forEach { dao.upsertBudgets(it) }
        }

        override suspend fun upsertGoals(goals: List<GoalEntity>) {
            goals.chunked(SQLITE_CHUNK).forEach { dao.upsertGoals(it) }
        }

        override suspend fun deleteTransactions(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteTransactions(it) }
        }

        override suspend fun deleteBudgets(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteBudgets(it) }
        }

        override suspend fun deleteGoals(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteGoals(it) }
        }

        override suspend fun deleteRules(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteRules(it) }
        }

        override suspend fun deleteCategories(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteCategories(it) }
        }

        override suspend fun deleteAccounts(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteAccounts(it) }
        }

        override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
            accountIds.chunked(SQLITE_CHUNK).forEach { dao.unlinkTransactionsFromAccounts(it) }
        }

        override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
            accountIds.chunked(SQLITE_CHUNK).forEach { dao.unlinkBudgetsFromAccounts(it) }
        }

        override suspend fun upsertSplits(splits: List<SplitEntity>) {
            splits.chunked(SQLITE_CHUNK).forEach { dao.upsertSplits(it) }
        }

        override suspend fun upsertSplitPayments(payments: List<SplitPaymentEntity>) {
            payments.chunked(SQLITE_CHUNK).forEach { dao.upsertSplitPayments(it) }
        }

        override suspend fun deleteSplits(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteSplits(it) }
        }

        override suspend fun deleteSplitPayments(ids: List<String>) {
            ids.chunked(SQLITE_CHUNK).forEach { dao.deleteSplitPayments(it) }
        }
    }

    private companion object {
        const val SQLITE_CHUNK = 500
    }
}

// MARK: - Internal Store Mutation Outcome

private data class StoreMutationOutcome(
    val counts: ImportAppliedCounts,
    val saveCount: Int,
    val createdAccountIds: List<UUID>,
    val createdCategoryIds: List<UUID>,
    val createdTransactionIds: List<UUID>,
    val createdRecurringRuleIds: List<UUID>,
    val createdBudgetIds: List<UUID>,
    val createdGoalIds: List<UUID>,
    val previousAccounts: List<ImportJournal.AccountRecord>,
    val previousCategories: List<ImportJournal.CategoryRecord>,
    val previousTransactions: List<ImportJournal.TransactionRecord>,
    val previousRecurringRules: List<ImportJournal.RecurringRuleRecord>,
    val previousBudgets: List<ImportJournal.BudgetRecord>,
    val previousGoals: List<ImportJournal.GoalRecord>,
    val importedTransactions: List<ImportJournal.TransactionRecord>,
    val createdTransactionDigests: List<String>,
    val dirtyTransactionIds: Set<String>,
    val deletedAccountIds: Set<String>,
    val postSnapshot: Snapshot,
    // S-88: spese divise per il diario dell'Annulla.
    val createdSplitIds: List<UUID> = emptyList(),
    val createdSplitPaymentIds: List<UUID> = emptyList(),
    val previousSplits: List<ImportJournal.SplitRecord> = emptyList(),
)

/** S-88: scritture di spese divise e incassi calcolate dentro la transazione Room. */
private class SplitWrites {
    val splitsToUpsert = LinkedHashMap<String, SplitEntity>()
    val paymentsToUpsert = LinkedHashMap<String, SplitPaymentEntity>()
    val splitDeleteIds = mutableListOf<String>()
    val paymentDeleteIds = mutableListOf<String>()
    val createdSplitIds = mutableListOf<UUID>()
    val createdPaymentIds = mutableListOf<UUID>()
    val previousSplits = mutableListOf<ImportJournal.SplitRecord>()
    var createdSplits = 0; var updatedSplits = 0; var deletedSplits = 0
    var createdPayments = 0; var deletedPayments = 0

    /** Prima le cancellazioni (incassi, poi divisioni), poi creazioni/aggiornamenti (divisioni, poi incassi). */
    suspend fun write(session: ImportStoreSession) {
        if (paymentDeleteIds.isNotEmpty()) session.deleteSplitPayments(paymentDeleteIds)
        if (splitDeleteIds.isNotEmpty()) session.deleteSplits(splitDeleteIds)
        if (splitsToUpsert.isNotEmpty()) session.upsertSplits(splitsToUpsert.values.toList())
        if (paymentsToUpsert.isNotEmpty()) session.upsertSplitPayments(paymentsToUpsert.values.toList())
    }
}

// MARK: - ImportApplier Orchestrator (I6–I10, I12, §5 «Applica», casi 21–28)

class ImportApplier(
    private val store: ImportDatabaseStore,
    private val storage: ImportBackupStorage,
    private val syncCoordinator: ImportSyncCoordinator,
    private val fallbackAccountNameProvider: () -> String = { ImportLocalization.FALLBACK_ACCOUNT_KEY },
    private val syncWaitTimeoutMillis: Long = 30_000L,
    private val syncPollIntervalMillis: Long = 50L,
    private val computeDispatcher: CoroutineDispatcher = Dispatchers.Default,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
    private val clockMillis: () -> Long = System::currentTimeMillis,
    private val beforeSaveHook: (() -> Unit)? = null,
) {
    private val logger = Logger.getLogger(ImportApplier::class.java.name)
    private val operating = AtomicBoolean(false)

    // MARK: Snapshot & Eligibility

    suspend fun snapshotApp(userEmail: String?, currencyCode: String): ImportAppSnapshot =
        toAppSnapshot(store.readSnapshot(), userEmail = userEmail, currencyCode = currencyCode)

    fun checkEligibility() {
        syncCoordinator.checkEligibility()
    }

    suspend fun activeJournal(now: Instant = Instant.now()): ImportJournal? = withContext(ioDispatcher) {
        storage.loadActiveJournal(now)
    }

    /** Caso 25: controlla se l'annullamento è disponibile e quanti movimenti importati sono stati modificati. */
    suspend fun inspectUndo(now: Instant = Instant.now()): ImportUndoPreview? {
        val journal = withContext(ioDispatcher) { storage.loadActiveJournal(now) } ?: return null
        val modifiedCount = countModifiedTransactions(journal)
        val removed = if (journal.mode == ImportMode.ADD) countSplitsRemovedByUndo(journal) else 0 to 0
        return ImportUndoPreview(
            journal = journal,
            modifiedImportedTransactionsCount = modifiedCount,
            removedSplitsCount = removed.first,
            removedSplitPaymentsCount = removed.second,
        )
    }

    // MARK: Apply (I6–I10, I12, §5, casi 21–24, 27–28)

    suspend fun apply(
        plan: ImportPlan,
        userEmail: String?,
        currencyCode: String,
        now: Instant = Instant.now(),
    ): ImportApplyResult {
        if (!operating.compareAndSet(false, true)) {
            throw ImportApplyError.OperationAlreadyInProgress
        }
        try {
            syncCoordinator.checkEligibility()

            // Caso 2/3: nessuna modifica da applicare → nessun backup, nessuna transazione, nessun traffico di sync.
            if (!plan.hasAnyChanges) {
                logger.info("ImportApplier: no-op apply skipped (mode=${plan.mode}, created=0, updated=0, deleted=0)")
                return ImportApplyResult(
                    mode = plan.mode,
                    counts = ImportAppliedCounts.ZERO,
                    backupFileName = null,
                    journal = null,
                    saveCount = 0,
                )
            }

            // Pausa PRIMA di attendere (S-71s): una sync che entra in `ops` tra il controllo e la pausa
            // vedrebbe `pausedForImport = false` e girerebbe insieme all'import. Con la pausa già attiva
            // le nuove sync si rinviano e si aspetta solo quella eventualmente già in corso.
            syncCoordinator.pauseSync()

            var resumed = false
            try {
                waitForSyncToFinishIfNeeded()
                // I7 & caso 27: backup automatico v2 via JsonExport.buildV2 fuori dal main thread prima di toccare Room.
                val preRaw = store.readSnapshot()
                val backupFileName = writeAutomaticBackupOffMain(
                    raw = preRaw,
                    userEmail = userEmail,
                    currencyCode = currencyCode,
                    now = now,
                )

                val localizedFallbackName = fallbackAccountNameProvider().trim()
                    .ifEmpty { ImportLocalization.FALLBACK_ACCOUNT_KEY }

                // S-71s4: il diario precedente si mette da parte finché la transazione non è riuscita (crash a metà).
                withContext(ioDispatcher) { storage.parkJournal() }

                // I9 & I12: unica transazione Room con i cambi da sincronizzare segnati nella stessa transazione.
                val outcome = try {
                    executeApplyTransaction(
                        plan = plan,
                        localizedFallbackAccountName = localizedFallbackName,
                        now = now,
                    )
                } catch (cancelled: CancellationException) {
                    withContext(NonCancellable + ioDispatcher) {
                        storage.removeBackup(backupFileName)
                        storage.restoreParkedJournal()
                    }
                    throw cancelled
                } catch (error: Throwable) {
                    withContext(ioDispatcher) {
                        storage.removeBackup(backupFileName)
                        storage.restoreParkedJournal()
                    }
                    logger.warning("ImportApplier: atomic apply rolled back (mode=${plan.mode})")
                    if (error is ImportApplyError) throw error
                    throw ImportApplyError.PersistenceFailed
                }
                withContext(ioDispatcher) { storage.discardParkedJournal() }
                // S-71s3: segni sync durevoli prima di tutto il resto (l'app può essere chiusa subito dopo).
                withContext(ioDispatcher) { syncCoordinator.flushSyncState() }

                // Caso 28: diario scritto SOLO dopo che la transazione Room è riuscita.
                val journal = ImportJournal(
                    version = ImportJournal.CURRENT_VERSION,
                    id = UUID.randomUUID(),
                    mode = plan.mode,
                    appliedAt = now,
                    expiresAt = now.plusMillis(ImportStorageConstants.UNDO_RETENTION_MILLIS),
                    backupFileName = backupFileName,
                    counts = outcome.counts,
                    createdAccountIds = outcome.createdAccountIds,
                    createdCategoryIds = outcome.createdCategoryIds,
                    createdTransactionIds = outcome.createdTransactionIds,
                    createdRecurringRuleIds = outcome.createdRecurringRuleIds,
                    createdBudgetIds = outcome.createdBudgetIds,
                    createdGoalIds = outcome.createdGoalIds,
                    previousAccounts = outcome.previousAccounts,
                    previousCategories = outcome.previousCategories,
                    previousTransactions = outcome.previousTransactions,
                    previousRecurringRules = outcome.previousRecurringRules,
                    previousBudgets = outcome.previousBudgets,
                    previousGoals = outcome.previousGoals,
                    importedTransactions = outcome.importedTransactions,
                    createdTransactionDigests = outcome.createdTransactionDigests,
                    createdSplitIds = outcome.createdSplitIds,
                    createdSplitPaymentIds = outcome.createdSplitPaymentIds,
                    previousSplits = outcome.previousSplits,
                )

                // Il DB è già salvato: un errore sul diario non annulla l'import, ma l'utente deve saperlo
                // (ImportApplyResult.journal == null → avviso «importazione fatta, ma non si può annullare»).
                // Solo Exception: un Error (es. memoria esaurita) non si nasconde.
                val savedJournal: ImportJournal? = try {
                    withContext(ioDispatcher) { storage.writeJournal(journal) }
                    journal
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    logger.warning("ImportApplier: journal write failed after commit, undo unavailable")
                    // Il diario dell'import precedente non descrive più lo stato attuale: annullarlo ora sarebbe sbagliato.
                    withContext(ioDispatcher) { storage.clearJournal() }
                    null
                }

                withContext(ioDispatcher) { storage.pruneBackups(now = now, keeping = backupFileName) }

                syncCoordinator.resumeSync(
                    hasLocalChanges = outcome.counts.hasAnyChanges,
                    postApplySnapshot = outcome.postSnapshot,
                )
                resumed = true

                logger.info(
                    "ImportApplier: apply succeeded (mode=${plan.mode}, created=${outcome.counts.created.total}, " +
                        "updated=${outcome.counts.updated.total}, deleted=${outcome.counts.deleted.total}, saves=${outcome.saveCount})",
                )

                return ImportApplyResult(
                    mode = plan.mode,
                    counts = outcome.counts,
                    backupFileName = backupFileName,
                    journal = savedJournal,
                    saveCount = outcome.saveCount,
                )
            } finally {
                if (!resumed) {
                    syncCoordinator.resumeSync(hasLocalChanges = false, postApplySnapshot = null)
                }
            }
        } finally {
            operating.set(false)
        }
    }

    // MARK: Undo (I8, Q1, casi 25–26, S-71c1/S-71c2)

    suspend fun undoLastImport(
        userEmail: String? = null,
        currencyCode: String = "EUR",
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): ImportUndoResult {
        if (!operating.compareAndSet(false, true)) {
            throw ImportApplyError.OperationAlreadyInProgress
        }
        try {
            syncCoordinator.checkEligibility()

            val journal = withContext(ioDispatcher) { storage.loadJournal() }
                ?: throw ImportApplyError.NoUndoAvailable
            if (journal.isExpired(now)) {
                withContext(ioDispatcher) { storage.clearJournal() }
                throw ImportApplyError.UndoExpired
            }

            // Pausa PRIMA di attendere (S-71s): una sync che entra in `ops` tra il controllo e la pausa
            // vedrebbe `pausedForImport = false` e girerebbe insieme all'import. Con la pausa già attiva
            // le nuove sync si rinviano e si aspetta solo quella eventualmente già in corso.
            syncCoordinator.pauseSync()

            var resumed = false
            try {
                waitForSyncToFinishIfNeeded()
                var preUndoBackupFileName: String? = null
                val outcome: StoreMutationOutcome = when (journal.mode) {
                    ImportMode.ADD -> {
                        try {
                            executeUndoAddTransaction(journal = journal, now = now)
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (error: Throwable) {
                            if (error is ImportApplyError) throw error
                            throw ImportApplyError.PersistenceFailed
                        }
                    }

                    ImportMode.REPLACE -> {
                        // Caso 26 & I8: reimporta il backup automatico in modalità Sostituisci con lo stesso motore,
                        // eseguendo decodifica e pianificazione fuori dal main thread.
                        val backupData = withContext(ioDispatcher) {
                            storage.readBackupData(journal.backupFileName)
                        }
                        val backupFile: ImportFile = try {
                            ImportReader.readAsync(backupData, zone = zone, maxBytes = Int.MAX_VALUE, enforceRowLimits = false)
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            // S-71s2: solo Exception; un Error (es. memoria esaurita) non diventa «copia mancante».
                            throw ImportApplyError.BackupMissing
                        }

                        val currentRaw = store.readSnapshot()
                        val currentSnapshot = toAppSnapshot(
                            raw = currentRaw,
                            userEmail = userEmail,
                            currencyCode = currencyCode,
                        )
                        val localizedFallbackName = fallbackAccountNameProvider().trim()
                            .ifEmpty { ImportLocalization.FALLBACK_ACCOUNT_KEY }
                        val restoreOptions = ImportOptions(
                            mode = ImportMode.REPLACE,
                            conflictResolution = ImportConflictResolution.USE_FILE,
                            importPossibleDuplicates = true,
                            fallbackAccountName = localizedFallbackName,
                            preservesMissingTransactionAccounts = true,
                        )
                        val restorePlan: ImportPlan = try {
                            withContext(computeDispatcher) {
                                ImportPlanner.plan(
                                    file = backupFile,
                                    app = currentSnapshot,
                                    options = restoreOptions,
                                    zone = zone,
                                )
                            }
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            // S-71s2: solo Exception; un Error (es. memoria esaurita) non diventa «copia mancante».
                            throw ImportApplyError.BackupMissing
                        }

                        // S-71c1/S-71e: backup automatico dello stato corrente PRIMA di annullare un Sostituisci,
                        // per salvaguardare eventuali movimenti o modifiche creati dopo l'importazione.
                        val safetyBackupName = writeAutomaticBackupOffMain(
                            raw = currentRaw,
                            userEmail = userEmail,
                            currencyCode = currencyCode,
                            now = now,
                        )
                        preUndoBackupFileName = safetyBackupName

                        try {
                            executeApplyTransaction(
                                plan = restorePlan,
                                localizedFallbackAccountName = localizedFallbackName,
                                now = now,
                            )
                        } catch (cancelled: CancellationException) {
                            withContext(ioDispatcher) { storage.removeBackup(safetyBackupName) }
                            throw cancelled
                        } catch (error: Throwable) {
                            withContext(ioDispatcher) { storage.removeBackup(safetyBackupName) }
                            if (error is ImportApplyError) throw error
                            throw ImportApplyError.PersistenceFailed
                        }
                    }
                }

                // S-71s3: segni sync dell'Annulla durevoli prima di tutto il resto.
                withContext(ioDispatcher) { syncCoordinator.flushSyncState() }

                withContext(ioDispatcher) {
                    storage.clearJournal()
                    if (preUndoBackupFileName != null) {
                        storage.pruneBackups(now = now, keeping = preUndoBackupFileName)
                    }
                }

                syncCoordinator.resumeSync(
                    hasLocalChanges = outcome.counts.hasAnyChanges,
                    postApplySnapshot = outcome.postSnapshot,
                )
                resumed = true

                logger.info(
                    "ImportApplier: undo succeeded (undoneMode=${journal.mode}, created=${outcome.counts.created.total}, " +
                        "updated=${outcome.counts.updated.total}, deleted=${outcome.counts.deleted.total}, saves=${outcome.saveCount})",
                )

                return ImportUndoResult(
                    undoneMode = journal.mode,
                    counts = outcome.counts,
                    saveCount = outcome.saveCount,
                    backupFileName = preUndoBackupFileName,
                )
            } finally {
                if (!resumed) {
                    syncCoordinator.resumeSync(hasLocalChanges = false, postApplySnapshot = null)
                }
            }
        } finally {
            operating.set(false)
        }
    }

    // MARK: Atomic Apply Transaction (I9, I12, sync marking inside the same Room transaction)

    @Suppress("LongMethod")
    private suspend fun executeApplyTransaction(
        plan: ImportPlan,
        localizedFallbackAccountName: String,
        now: Instant,
    ): StoreMutationOutcome {
        var syncRollbackToken: Any? = null
        try {
            return store.runInTransaction { session ->
                val raw = session.readSnapshot()

                val accountsById = LinkedHashMap<String, AccountEntity>().apply {
                    raw.accounts.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val categoriesById = LinkedHashMap<String, CategoryEntity>().apply {
                    raw.categories.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val categoriesByNormName = LinkedHashMap<String, CategoryEntity>().apply {
                    raw.categories.forEach { putIfAbsent(ImportTextNormalizer.normalizeKey(it.name), it) }
                }
                val rulesById = LinkedHashMap<String, RecurringRuleEntity>().apply {
                    raw.recurringRules.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val transactionsById = LinkedHashMap<String, TransactionEntity>().apply {
                    raw.transactions.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val budgetsById = LinkedHashMap<String, BudgetEntity>().apply {
                    raw.budgets.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val goalsById = LinkedHashMap<String, GoalEntity>().apply {
                    raw.goals.forEach { putIfAbsent(it.id.lowercase(), it) }
                }

                var createdAccounts = 0; var updatedAccounts = 0; var deletedAccounts = 0
                var createdCategories = 0; var updatedCategories = 0; var deletedCategories = 0
                var createdTransactions = 0; var updatedTransactions = 0; var deletedTransactions = 0
                var createdRules = 0; var updatedRules = 0; var deletedRules = 0
                var createdBudgets = 0; var updatedBudgets = 0; var deletedBudgets = 0
                var createdGoals = 0; var updatedGoals = 0; var deletedGoals = 0

                val createdAccountIds = mutableListOf<UUID>()
                val createdCategoryIds = mutableListOf<UUID>()
                val createdTransactionIds = mutableListOf<UUID>()
                val createdRecurringRuleIds = mutableListOf<UUID>()
                val createdBudgetIds = mutableListOf<UUID>()
                val createdGoalIds = mutableListOf<UUID>()

                val previousAccounts = mutableListOf<ImportJournal.AccountRecord>()
                val previousCategories = mutableListOf<ImportJournal.CategoryRecord>()
                val previousTransactions = mutableListOf<ImportJournal.TransactionRecord>()
                val previousRecurringRules = mutableListOf<ImportJournal.RecurringRuleRecord>()
                val previousBudgets = mutableListOf<ImportJournal.BudgetRecord>()
                val previousGoals = mutableListOf<ImportJournal.GoalRecord>()

                val importedTransactions = mutableListOf<ImportJournal.TransactionRecord>()
                val createdTransactionDigests = mutableListOf<String>()
                val dirtyTransactionIds = LinkedHashSet<String>()
                val deletedAccountIds = LinkedHashSet<String>()

                val accountsToUpsert = LinkedHashMap<String, AccountEntity>()
                val categoriesToUpsert = LinkedHashMap<String, CategoryEntity>()
                val rulesToUpsert = LinkedHashMap<String, RecurringRuleEntity>()
                val transactionsToUpsert = LinkedHashMap<String, TransactionEntity>()
                val budgetsToUpsert = LinkedHashMap<String, BudgetEntity>()
                val goalsToUpsert = LinkedHashMap<String, GoalEntity>()

                // 1. Accounts: create & update
                for (rawSnap in plan.accountsToCreate) {
                    val snap = localizedAccountSnapshot(rawSnap, localizedFallbackAccountName)
                    val key = snap.id.roomId()
                    val existing = accountsById[key]
                    if (existing != null) {
                        previousAccounts += ImportJournal.AccountRecord(accountSnapshot(existing, snap.sortOrder))
                        val updated = makeAccountEntity(snap)
                        accountsById[key] = updated
                        accountsToUpsert[key] = updated
                        updatedAccounts += 1
                    } else {
                        val created = makeAccountEntity(snap)
                        accountsById[key] = created
                        accountsToUpsert[key] = created
                        createdAccountIds += snap.id
                        createdAccounts += 1
                    }
                }
                for (snap in plan.accountsToUpdate) {
                    val key = snap.id.roomId()
                    val existing = accountsById[key]
                    if (existing != null) {
                        previousAccounts += ImportJournal.AccountRecord(accountSnapshot(existing, snap.sortOrder))
                        val updated = makeAccountEntity(snap)
                        accountsById[key] = updated
                        accountsToUpsert[key] = updated
                        updatedAccounts += 1
                    } else {
                        val created = makeAccountEntity(snap)
                        accountsById[key] = created
                        accountsToUpsert[key] = created
                        createdAccountIds += snap.id
                        createdAccounts += 1
                    }
                }

                // 2. Categories: create & update (default categories keep isDefault = true)
                for (snap in plan.categoriesToCreate) {
                    val norm = ImportTextNormalizer.normalizeKey(snap.name)
                    val existing = categoriesById[snap.id.roomId()] ?: categoriesByNormName[norm]
                    if (existing != null) {
                        previousCategories += ImportJournal.CategoryRecord(categorySnapshot(existing))
                        val updated = updateCategoryEntity(existing, snap)
                        categoriesById[existing.id.lowercase()] = updated
                        categoriesByNormName[ImportTextNormalizer.normalizeKey(updated.name)] = updated
                        categoriesToUpsert[updated.id.lowercase()] = updated
                        updatedCategories += 1
                    } else {
                        val created = makeCategoryEntity(snap)
                        categoriesById[created.id.lowercase()] = created
                        categoriesByNormName[norm] = created
                        categoriesToUpsert[created.id.lowercase()] = created
                        createdCategoryIds += snap.id
                        createdCategories += 1
                    }
                }
                for (snap in plan.categoriesToUpdate) {
                    val norm = ImportTextNormalizer.normalizeKey(snap.name)
                    val existing = categoriesById[snap.id.roomId()] ?: categoriesByNormName[norm]
                    if (existing != null) {
                        previousCategories += ImportJournal.CategoryRecord(categorySnapshot(existing))
                        val updated = updateCategoryEntity(existing, snap)
                        categoriesById[existing.id.lowercase()] = updated
                        categoriesByNormName[ImportTextNormalizer.normalizeKey(updated.name)] = updated
                        categoriesToUpsert[updated.id.lowercase()] = updated
                        updatedCategories += 1
                    } else {
                        val created = makeCategoryEntity(snap)
                        categoriesById[created.id.lowercase()] = created
                        categoriesByNormName[norm] = created
                        categoriesToUpsert[created.id.lowercase()] = created
                        createdCategoryIds += snap.id
                        createdCategories += 1
                    }
                }

                // Assicura che la categoria predefinita "Altro" esista se referenziata (es. su DB completamente vuoto).
                val altroNorm = ImportTextNormalizer.normalizeKey(ImportLocalization.DEFAULT_CATEGORY_KEY)
                val referencesAltro =
                    plan.transactionsToCreate.any { ImportTextNormalizer.normalizeKey(it.category) == altroNorm } ||
                        plan.transactionsToUpdate.any { ImportTextNormalizer.normalizeKey(it.category) == altroNorm } ||
                        plan.recurringRulesToCreate.any { ImportTextNormalizer.normalizeKey(it.category) == altroNorm } ||
                        plan.recurringRulesToUpdate.any { ImportTextNormalizer.normalizeKey(it.category) == altroNorm }
                if (referencesAltro && categoriesByNormName[altroNorm] == null) {
                    val altroId = ImportDeterministicUuid.make("import-category", altroNorm)
                    val altroEntity = CategoryEntity(
                        id = altroId.roomId(),
                        name = ImportLocalization.DEFAULT_CATEGORY_KEY,
                        icon = "tray.fill",
                        isDefault = true,
                        sortOrder = 13,
                        createdAt = now.toEpochMilli(),
                    )
                    categoriesById[altroEntity.id] = altroEntity
                    categoriesByNormName[altroNorm] = altroEntity
                    categoriesToUpsert[altroEntity.id] = altroEntity
                    createdCategoryIds += altroId
                    createdCategories += 1
                }

                // 3. RecurringRules: create & update — I12: rispetta materializedThrough senza rimaterializzare
                for (snap in plan.recurringRulesToCreate) {
                    val key = snap.id.roomId()
                    val existing = rulesById[key]
                    if (existing != null) {
                        previousRecurringRules += ImportJournal.RecurringRuleRecord(ruleSnapshot(existing))
                        val updated = makeRuleEntity(snap)
                        rulesById[key] = updated
                        rulesToUpsert[key] = updated
                        updatedRules += 1
                    } else {
                        val created = makeRuleEntity(snap)
                        rulesById[key] = created
                        rulesToUpsert[key] = created
                        createdRecurringRuleIds += snap.id
                        createdRules += 1
                    }
                }
                for (snap in plan.recurringRulesToUpdate) {
                    val key = snap.id.roomId()
                    val existing = rulesById[key]
                    if (existing != null) {
                        previousRecurringRules += ImportJournal.RecurringRuleRecord(ruleSnapshot(existing))
                        val updated = makeRuleEntity(snap)
                        rulesById[key] = updated
                        rulesToUpsert[key] = updated
                        updatedRules += 1
                    } else {
                        val created = makeRuleEntity(snap)
                        rulesById[key] = created
                        rulesToUpsert[key] = created
                        createdRecurringRuleIds += snap.id
                        createdRules += 1
                    }
                }

                // 4. Transactions: create & update (link conti prima delle eliminazioni per sicurezza cascade)
                for (snap in plan.transactionsToCreate) {
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val existing = transactionsById[key]
                    if (existing != null) {
                        previousTransactions += ImportJournal.TransactionRecord(transactionSnapshot(existing, accountsById))
                        val updated = makeTransactionEntity(snap, resolvedAccountId)
                        transactionsById[key] = updated
                        transactionsToUpsert[key] = updated
                        importedTransactions += ImportJournal.TransactionRecord(transactionSnapshot(updated, accountsById))
                        dirtyTransactionIds += key
                        updatedTransactions += 1
                    } else {
                        val created = makeTransactionEntity(snap, resolvedAccountId)
                        transactionsById[key] = created
                        transactionsToUpsert[key] = created
                        createdTransactionIds += snap.id
                        createdTransactionDigests += ImportJournal.transactionDigest(transactionSnapshot(created, accountsById))
                        dirtyTransactionIds += key
                        createdTransactions += 1
                    }
                }
                for (snap in plan.transactionsToUpdate) {
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val existing = transactionsById[key]
                    if (existing != null) {
                        previousTransactions += ImportJournal.TransactionRecord(transactionSnapshot(existing, accountsById))
                        val updated = makeTransactionEntity(snap, resolvedAccountId)
                        transactionsById[key] = updated
                        transactionsToUpsert[key] = updated
                        importedTransactions += ImportJournal.TransactionRecord(transactionSnapshot(updated, accountsById))
                        dirtyTransactionIds += key
                        updatedTransactions += 1
                    } else {
                        val created = makeTransactionEntity(snap, resolvedAccountId)
                        transactionsById[key] = created
                        transactionsToUpsert[key] = created
                        createdTransactionIds += snap.id
                        createdTransactionDigests += ImportJournal.transactionDigest(transactionSnapshot(created, accountsById))
                        dirtyTransactionIds += key
                        createdTransactions += 1
                    }
                }

                // 5. Budgets: create & update
                for (snap in plan.budgetsToCreate) {
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val existing = budgetsById[key]
                    if (existing != null) {
                        previousBudgets += ImportJournal.BudgetRecord(budgetSnapshot(existing, accountsById))
                        val updated = makeBudgetEntity(snap, resolvedAccountId)
                        budgetsById[key] = updated
                        budgetsToUpsert[key] = updated
                        updatedBudgets += 1
                    } else {
                        val created = makeBudgetEntity(snap, resolvedAccountId)
                        budgetsById[key] = created
                        budgetsToUpsert[key] = created
                        createdBudgetIds += snap.id
                        createdBudgets += 1
                    }
                }
                for (snap in plan.budgetsToUpdate) {
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val existing = budgetsById[key]
                    if (existing != null) {
                        previousBudgets += ImportJournal.BudgetRecord(budgetSnapshot(existing, accountsById))
                        val updated = makeBudgetEntity(snap, resolvedAccountId)
                        budgetsById[key] = updated
                        budgetsToUpsert[key] = updated
                        updatedBudgets += 1
                    } else {
                        val created = makeBudgetEntity(snap, resolvedAccountId)
                        budgetsById[key] = created
                        budgetsToUpsert[key] = created
                        createdBudgetIds += snap.id
                        createdBudgets += 1
                    }
                }

                // 6. Goals: create & update
                for (snap in plan.goalsToCreate) {
                    val key = snap.id.roomId()
                    val existing = goalsById[key]
                    if (existing != null) {
                        previousGoals += ImportJournal.GoalRecord(goalSnapshot(existing))
                        val updated = makeGoalEntity(snap)
                        goalsById[key] = updated
                        goalsToUpsert[key] = updated
                        updatedGoals += 1
                    } else {
                        val created = makeGoalEntity(snap)
                        goalsById[key] = created
                        goalsToUpsert[key] = created
                        createdGoalIds += snap.id
                        createdGoals += 1
                    }
                }
                for (snap in plan.goalsToUpdate) {
                    val key = snap.id.roomId()
                    val existing = goalsById[key]
                    if (existing != null) {
                        previousGoals += ImportJournal.GoalRecord(goalSnapshot(existing))
                        val updated = makeGoalEntity(snap)
                        goalsById[key] = updated
                        goalsToUpsert[key] = updated
                        updatedGoals += 1
                    } else {
                        val created = makeGoalEntity(snap)
                        goalsById[key] = created
                        goalsToUpsert[key] = created
                        createdGoalIds += snap.id
                        createdGoals += 1
                    }
                }

                // 7. Deletes in safe leaf-to-parent order
                val txDeleteIds = mutableListOf<String>()
                for (uuid in plan.transactionsToDelete.toSet()) {
                    val key = uuid.roomId()
                    if (transactionsById.remove(key) != null) {
                        transactionsToUpsert.remove(key)
                        txDeleteIds += key
                        deletedTransactions += 1
                    }
                }

                val budgetDeleteIds = mutableListOf<String>()
                for (uuid in plan.budgetsToDelete.toSet()) {
                    val key = uuid.roomId()
                    if (budgetsById.remove(key) != null) {
                        budgetsToUpsert.remove(key)
                        budgetDeleteIds += key
                        deletedBudgets += 1
                    }
                }

                val goalDeleteIds = mutableListOf<String>()
                for (uuid in plan.goalsToDelete.toSet()) {
                    val key = uuid.roomId()
                    if (goalsById.remove(key) != null) {
                        goalsToUpsert.remove(key)
                        goalDeleteIds += key
                        deletedGoals += 1
                    }
                }

                val ruleDeleteIds = mutableListOf<String>()
                for (uuid in plan.recurringRulesToDelete.toSet()) {
                    val key = uuid.roomId()
                    if (rulesById.remove(key) != null) {
                        rulesToUpsert.remove(key)
                        ruleDeleteIds += key
                        deletedRules += 1
                    }
                }

                // Regola collaudo: MAI eliminare le categorie predefinite, anche se compaiono in categoriesToDelete.
                val categoryDeleteIds = mutableListOf<String>()
                for (uuid in plan.categoriesToDelete.toSet()) {
                    val key = uuid.roomId()
                    val existing = categoriesById[key] ?: continue
                    val normName = ImportTextNormalizer.normalizeKey(existing.name)
                    if (existing.isDefault || normName in defaultCategoryNormalizedNames) continue
                    categoriesById.remove(key)
                    categoriesToUpsert.remove(key)
                    categoryDeleteIds += key
                    deletedCategories += 1
                }

                val accountDeleteIds = mutableListOf<String>()
                for (uuid in plan.accountsToDelete.toSet()) {
                    val key = uuid.roomId()
                    if (accountsById.remove(key) != null) {
                        accountsToUpsert.remove(key)
                        accountDeleteIds += key
                        deletedAccountIds += key
                        deletedAccounts += 1
                    }
                }

                // 7b. S-88: spese divise e incassi (incassi mai aggiornati: solo creati o cancellati).
                val splitWrites = planSplitWrites(plan, raw)

                // 8. Scrive in Room dentro l'unica transazione: prima i conti (@Upsert, mai REPLACE), poi i figli, poi delete.
                if (accountsToUpsert.isNotEmpty()) session.upsertAccounts(accountsToUpsert.values.toList())
                if (categoriesToUpsert.isNotEmpty()) session.upsertCategories(categoriesToUpsert.values.toList())
                if (rulesToUpsert.isNotEmpty()) session.upsertRules(rulesToUpsert.values.toList())
                if (transactionsToUpsert.isNotEmpty()) session.upsertTransactions(transactionsToUpsert.values.toList())
                if (budgetsToUpsert.isNotEmpty()) session.upsertBudgets(budgetsToUpsert.values.toList())
                if (goalsToUpsert.isNotEmpty()) session.upsertGoals(goalsToUpsert.values.toList())

                if (txDeleteIds.isNotEmpty()) session.deleteTransactions(txDeleteIds)
                if (budgetDeleteIds.isNotEmpty()) session.deleteBudgets(budgetDeleteIds)
                if (goalDeleteIds.isNotEmpty()) session.deleteGoals(goalDeleteIds)
                if (ruleDeleteIds.isNotEmpty()) session.deleteRules(ruleDeleteIds)
                if (categoryDeleteIds.isNotEmpty()) session.deleteCategories(categoryDeleteIds)
                if (accountDeleteIds.isNotEmpty()) {
                    // Scollega eventuali movimenti o budget sopravvissuti prima di eliminare il conto
                    // per impedire al ForeignKey.CASCADE di Room di eliminarli.
                    session.unlinkTransactionsFromAccounts(accountDeleteIds)
                    session.unlinkBudgetsFromAccounts(accountDeleteIds)
                    session.deleteAccounts(accountDeleteIds)
                }
                splitWrites.write(session)

                val counts = ImportAppliedCounts(
                    created = ImportEntityCounts(
                        accounts = createdAccounts,
                        categories = createdCategories,
                        transactions = createdTransactions,
                        recurringRules = createdRules,
                        budgets = createdBudgets,
                        goals = createdGoals,
                        splits = splitWrites.createdSplits,
                        splitPayments = splitWrites.createdPayments,
                    ),
                    updated = ImportEntityCounts(
                        accounts = updatedAccounts,
                        categories = updatedCategories,
                        transactions = updatedTransactions,
                        recurringRules = updatedRules,
                        budgets = updatedBudgets,
                        goals = updatedGoals,
                        splits = splitWrites.updatedSplits,
                    ),
                    deleted = ImportEntityCounts(
                        accounts = deletedAccounts,
                        categories = deletedCategories,
                        transactions = deletedTransactions,
                        recurringRules = deletedRules,
                        budgets = deletedBudgets,
                        goals = deletedGoals,
                        splits = splitWrites.deletedSplits,
                        splitPayments = splitWrites.deletedPayments,
                    ),
                )

                // Segna i cambi da sincronizzare DENTRO la stessa transazione Room (note collaudo S-71c / S-71e).
                if (counts.hasAnyChanges) {
                    syncRollbackToken = syncCoordinator.recordSyncChangesInTransaction(
                        dirtyTransactionIds = dirtyTransactionIds,
                        deletedAccountIds = deletedAccountIds,
                        createdAccountIds = createdAccountIds.map { it.roomId() }.toSet(),
                        hasChanges = true,
                        stamp = clockMillis(),
                    )
                }

                beforeSaveHook?.invoke()

                val postSnapshot = session.readSnapshot().toSyncSnapshot()
                StoreMutationOutcome(
                    counts = counts,
                    saveCount = if (counts.hasAnyChanges) 1 else 0,
                    createdAccountIds = createdAccountIds,
                    createdCategoryIds = createdCategoryIds,
                    createdTransactionIds = createdTransactionIds,
                    createdRecurringRuleIds = createdRecurringRuleIds,
                    createdBudgetIds = createdBudgetIds,
                    createdGoalIds = createdGoalIds,
                    previousAccounts = previousAccounts,
                    previousCategories = previousCategories,
                    previousTransactions = previousTransactions,
                    previousRecurringRules = previousRecurringRules,
                    previousBudgets = previousBudgets,
                    previousGoals = previousGoals,
                    importedTransactions = importedTransactions,
                    createdTransactionDigests = createdTransactionDigests,
                    dirtyTransactionIds = dirtyTransactionIds,
                    deletedAccountIds = deletedAccountIds,
                    postSnapshot = postSnapshot,
                    createdSplitIds = splitWrites.createdSplitIds,
                    createdSplitPaymentIds = splitWrites.createdPaymentIds,
                    previousSplits = splitWrites.previousSplits,
                )
            }
        } catch (error: Throwable) {
            syncCoordinator.rollbackSyncChanges(syncRollbackToken)
            throw error
        }
    }

    // MARK: Atomic Undo of Add Transaction (I8, I9, S-71c2)

    @Suppress("LongMethod")
    private suspend fun executeUndoAddTransaction(
        journal: ImportJournal,
        now: Instant,
    ): StoreMutationOutcome {
        var syncRollbackToken: Any? = null
        try {
            return store.runInTransaction { session ->
                val raw = session.readSnapshot()

                val accountsById = LinkedHashMap<String, AccountEntity>().apply {
                    raw.accounts.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val categoriesById = LinkedHashMap<String, CategoryEntity>().apply {
                    raw.categories.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val rulesById = LinkedHashMap<String, RecurringRuleEntity>().apply {
                    raw.recurringRules.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val transactionsById = LinkedHashMap<String, TransactionEntity>().apply {
                    raw.transactions.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val budgetsById = LinkedHashMap<String, BudgetEntity>().apply {
                    raw.budgets.forEach { putIfAbsent(it.id.lowercase(), it) }
                }
                val goalsById = LinkedHashMap<String, GoalEntity>().apply {
                    raw.goals.forEach { putIfAbsent(it.id.lowercase(), it) }
                }

                var createdAccounts = 0; var updatedAccounts = 0; var deletedAccounts = 0
                var createdCategories = 0; var updatedCategories = 0; var deletedCategories = 0
                var createdTransactions = 0; var updatedTransactions = 0; var deletedTransactions = 0
                var createdRules = 0; var updatedRules = 0; var deletedRules = 0
                var createdBudgets = 0; var updatedBudgets = 0; var deletedBudgets = 0
                var createdGoals = 0; var updatedGoals = 0; var deletedGoals = 0

                val restoredAccountIds = mutableListOf<UUID>()
                val dirtyTransactionIds = LinkedHashSet<String>()
                val deletedAccountIds = LinkedHashSet<String>()

                val accountsToUpsert = LinkedHashMap<String, AccountEntity>()
                val categoriesToUpsert = LinkedHashMap<String, CategoryEntity>()
                val rulesToUpsert = LinkedHashMap<String, RecurringRuleEntity>()
                val transactionsToUpsert = LinkedHashMap<String, TransactionEntity>()
                val budgetsToUpsert = LinkedHashMap<String, BudgetEntity>()
                val goalsToUpsert = LinkedHashMap<String, GoalEntity>()

                // 1. Ripristina le versioni precedenti degli oggetti aggiornati dall'import
                for (record in journal.previousAccounts) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val entity = makeAccountEntity(snap)
                    if (accountsById[key] != null) {
                        updatedAccounts += 1
                    } else {
                        restoredAccountIds += snap.id
                        createdAccounts += 1
                    }
                    accountsById[key] = entity
                    accountsToUpsert[key] = entity
                }

                for (record in journal.previousCategories) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val existing = categoriesById[key]
                    val entity = if (existing != null) {
                        updatedCategories += 1
                        updateCategoryEntity(existing, snap)
                    } else {
                        createdCategories += 1
                        makeCategoryEntity(snap)
                    }
                    categoriesById[key] = entity
                    categoriesToUpsert[key] = entity
                }

                for (record in journal.previousRecurringRules) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val entity = makeRuleEntity(snap)
                    if (rulesById[key] != null) updatedRules += 1 else createdRules += 1
                    rulesById[key] = entity
                    rulesToUpsert[key] = entity
                }

                for (record in journal.previousTransactions) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val entity = makeTransactionEntity(snap, resolvedAccountId)
                    if (transactionsById[key] != null) updatedTransactions += 1 else createdTransactions += 1
                    transactionsById[key] = entity
                    transactionsToUpsert[key] = entity
                    dirtyTransactionIds += key
                }

                for (record in journal.previousBudgets) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val resolvedAccountId = snap.accountId?.roomId()?.takeIf { it in accountsById }
                    val entity = makeBudgetEntity(snap, resolvedAccountId)
                    if (budgetsById[key] != null) updatedBudgets += 1 else createdBudgets += 1
                    budgetsById[key] = entity
                    budgetsToUpsert[key] = entity
                }

                for (record in journal.previousGoals) {
                    val snap = record.toSnapshot()
                    val key = snap.id.roomId()
                    val entity = makeGoalEntity(snap)
                    if (goalsById[key] != null) updatedGoals += 1 else createdGoals += 1
                    goalsById[key] = entity
                    goalsToUpsert[key] = entity
                }

                // 2. Elimina tutti gli oggetti creati dall'import in ordine foglia → genitore
                val txDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdTransactionIds.toSet()) {
                    val key = uuid.roomId()
                    if (transactionsById.remove(key) != null) {
                        transactionsToUpsert.remove(key)
                        txDeleteIds += key
                        deletedTransactions += 1
                    }
                }

                val budgetDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdBudgetIds.toSet()) {
                    val key = uuid.roomId()
                    if (budgetsById.remove(key) != null) {
                        budgetsToUpsert.remove(key)
                        budgetDeleteIds += key
                        deletedBudgets += 1
                    }
                }

                val goalDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdGoalIds.toSet()) {
                    val key = uuid.roomId()
                    if (goalsById.remove(key) != null) {
                        goalsToUpsert.remove(key)
                        goalDeleteIds += key
                        deletedGoals += 1
                    }
                }

                val ruleDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdRecurringRuleIds.toSet()) {
                    val key = uuid.roomId()
                    if (rulesById.remove(key) != null) {
                        rulesToUpsert.remove(key)
                        ruleDeleteIds += key
                        deletedRules += 1
                    }
                }

                val categoryDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdCategoryIds.toSet()) {
                    val key = uuid.roomId()
                    val existing = categoriesById[key] ?: continue
                    val normName = ImportTextNormalizer.normalizeKey(existing.name)
                    if (existing.isDefault || normName in defaultCategoryNormalizedNames) continue
                    categoriesById.remove(key)
                    categoriesToUpsert.remove(key)
                    categoryDeleteIds += key
                    deletedCategories += 1
                }

                val accountDeleteIds = mutableListOf<String>()
                for (uuid in journal.createdAccountIds.toSet()) {
                    val key = uuid.roomId()
                    if (accountsById.remove(key) != null) {
                        accountsToUpsert.remove(key)
                        accountDeleteIds += key
                        deletedAccountIds += key
                        deletedAccounts += 1
                    }
                }

                // 2b. S-88: via incassi e divisioni creati, ripristino di quelle aggiornate, poi cascata I-S1
                // sui movimenti creati dall'import che l'Annulla cancella (diari vecchi: resta solo la cascata).
                val splitWrites = undoSplitWrites(journal, raw, deletedTransactionKeys = txDeleteIds.toSet())

                // 3. Esegue le scritture in Room nella stessa transazione
                if (accountsToUpsert.isNotEmpty()) session.upsertAccounts(accountsToUpsert.values.toList())
                if (categoriesToUpsert.isNotEmpty()) session.upsertCategories(categoriesToUpsert.values.toList())
                if (rulesToUpsert.isNotEmpty()) session.upsertRules(rulesToUpsert.values.toList())
                if (transactionsToUpsert.isNotEmpty()) session.upsertTransactions(transactionsToUpsert.values.toList())
                if (budgetsToUpsert.isNotEmpty()) session.upsertBudgets(budgetsToUpsert.values.toList())
                if (goalsToUpsert.isNotEmpty()) session.upsertGoals(goalsToUpsert.values.toList())

                if (txDeleteIds.isNotEmpty()) session.deleteTransactions(txDeleteIds)
                if (budgetDeleteIds.isNotEmpty()) session.deleteBudgets(budgetDeleteIds)
                if (goalDeleteIds.isNotEmpty()) session.deleteGoals(goalDeleteIds)
                if (ruleDeleteIds.isNotEmpty()) session.deleteRules(ruleDeleteIds)
                if (categoryDeleteIds.isNotEmpty()) session.deleteCategories(categoryDeleteIds)
                if (accountDeleteIds.isNotEmpty()) {
                    // Eventuali movimenti/budget creati dall'utente su un conto importato restano senza conto (no cascade).
                    session.unlinkTransactionsFromAccounts(accountDeleteIds)
                    session.unlinkBudgetsFromAccounts(accountDeleteIds)
                    session.deleteAccounts(accountDeleteIds)
                }
                splitWrites.write(session)

                val counts = ImportAppliedCounts(
                    created = ImportEntityCounts(
                        accounts = createdAccounts,
                        categories = createdCategories,
                        transactions = createdTransactions,
                        recurringRules = createdRules,
                        budgets = createdBudgets,
                        goals = createdGoals,
                        splits = splitWrites.createdSplits,
                        splitPayments = splitWrites.createdPayments,
                    ),
                    updated = ImportEntityCounts(
                        accounts = updatedAccounts,
                        categories = updatedCategories,
                        transactions = updatedTransactions,
                        recurringRules = updatedRules,
                        budgets = updatedBudgets,
                        goals = updatedGoals,
                        splits = splitWrites.updatedSplits,
                    ),
                    deleted = ImportEntityCounts(
                        accounts = deletedAccounts,
                        categories = deletedCategories,
                        transactions = deletedTransactions,
                        recurringRules = deletedRules,
                        budgets = deletedBudgets,
                        goals = deletedGoals,
                        splits = splitWrites.deletedSplits,
                        splitPayments = splitWrites.deletedPayments,
                    ),
                )

                if (counts.hasAnyChanges) {
                    syncRollbackToken = syncCoordinator.recordSyncChangesInTransaction(
                        dirtyTransactionIds = dirtyTransactionIds,
                        deletedAccountIds = deletedAccountIds,
                        createdAccountIds = restoredAccountIds.map { it.roomId() }.toSet(),
                        hasChanges = true,
                        stamp = clockMillis(),
                    )
                }

                beforeSaveHook?.invoke()

                val postSnapshot = session.readSnapshot().toSyncSnapshot()
                StoreMutationOutcome(
                    counts = counts,
                    saveCount = if (counts.hasAnyChanges) 1 else 0,
                    createdAccountIds = restoredAccountIds,
                    createdCategoryIds = emptyList(),
                    createdTransactionIds = emptyList(),
                    createdRecurringRuleIds = emptyList(),
                    createdBudgetIds = emptyList(),
                    createdGoalIds = emptyList(),
                    previousAccounts = emptyList(),
                    previousCategories = emptyList(),
                    previousTransactions = emptyList(),
                    previousRecurringRules = emptyList(),
                    previousBudgets = emptyList(),
                    previousGoals = emptyList(),
                    importedTransactions = emptyList(),
                    createdTransactionDigests = emptyList(),
                    dirtyTransactionIds = dirtyTransactionIds,
                    deletedAccountIds = deletedAccountIds,
                    postSnapshot = postSnapshot,
                )
            }
        } catch (error: Throwable) {
            syncCoordinator.rollbackSyncChanges(syncRollbackToken)
            throw error
        }
    }

    // MARK: Spese divise (S-88)

    private fun planSplitWrites(plan: ImportPlan, raw: ImportRawStoreSnapshot): SplitWrites {
        val w = SplitWrites()
        if (plan.splitsToCreate.isEmpty() && plan.splitsToUpdate.isEmpty() && plan.splitsToDelete.isEmpty() &&
            plan.splitPaymentsToCreate.isEmpty() && plan.splitPaymentsToDelete.isEmpty()
        ) {
            return w
        }
        val splitsById = raw.splits.byUuid { it.id }
        val paymentsById = raw.splitPayments.byUuid { it.id }
        for (id in plan.splitPaymentsToDelete.toSet()) {
            val existing = paymentsById.remove(id) ?: continue
            w.paymentDeleteIds += existing.id
            w.deletedPayments += 1
        }
        for (id in plan.splitsToDelete.toSet()) {
            val existing = splitsById.remove(id) ?: continue
            w.splitDeleteIds += existing.id
            w.deletedSplits += 1
        }
        for (snap in plan.splitsToCreate + plan.splitsToUpdate) {
            val existing = splitsById[snap.id]
            if (existing != null) {
                // Divisione illeggibile: nel diario come creata, così l'Annulla la toglie invece di perderla.
                val prev = existing.toSnapshot()
                if (prev != null) w.previousSplits += ImportJournal.SplitRecord(prev) else w.createdSplitIds += snap.id
                val updated = makeSplitEntity(snap, roomId = existing.id)
                splitsById[snap.id] = updated
                w.splitsToUpsert[updated.id] = updated
                w.updatedSplits += 1
            } else {
                val created = makeSplitEntity(snap, roomId = snap.id.roomId())
                splitsById[snap.id] = created
                w.splitsToUpsert[created.id] = created
                w.createdSplitIds += snap.id
                w.createdSplits += 1
            }
        }
        for (snap in plan.splitPaymentsToCreate) {
            if (paymentsById.containsKey(snap.id)) continue // incassi immutabili: mai sovrascritti
            val created = makePaymentEntity(snap)
            paymentsById[snap.id] = created
            w.paymentsToUpsert[created.id] = created
            w.createdPaymentIds += snap.id
            w.createdPayments += 1
        }
        return w
    }

    private fun undoSplitWrites(journal: ImportJournal, raw: ImportRawStoreSnapshot, deletedTransactionKeys: Set<String>): SplitWrites {
        val w = SplitWrites()
        val splitsById = raw.splits.byUuid { it.id }
        val paymentsById = raw.splitPayments.byUuid { it.id }
        val deletedSplitIds = HashSet<UUID>()
        for (id in journal.createdSplitPaymentIds.toSet()) {
            val existing = paymentsById.remove(id) ?: continue
            w.paymentDeleteIds += existing.id
            w.deletedPayments += 1
        }
        for (id in journal.createdSplitIds.toSet()) {
            val existing = splitsById.remove(id) ?: continue
            w.splitDeleteIds += existing.id
            deletedSplitIds += id
            w.deletedSplits += 1
        }
        for (record in journal.previousSplits) {
            val snap = record.toSnapshot()
            val existing = splitsById[snap.id]
            val entity = makeSplitEntity(snap, roomId = existing?.id ?: snap.id.roomId())
            if (existing != null) w.updatedSplits += 1 else w.createdSplits += 1
            splitsById[snap.id] = entity
            w.splitsToUpsert[entity.id] = entity
        }
        val deletedTxIds = deletedTransactionKeys.mapNotNullTo(HashSet()) { parseUuidOrNull(it.trim()) }
        val cascade = ImportPlanner.cascadeDeletions(
            splits = splitsById.values.mapNotNull { it.toSnapshot() },
            payments = paymentsById.values.mapNotNull { it.toSnapshot() },
            deletedTransactionIds = deletedTxIds,
            deletedSplitIds = deletedSplitIds,
        )
        for (id in cascade.paymentIds) {
            val existing = paymentsById.remove(id) ?: continue
            w.paymentDeleteIds += existing.id
            w.deletedPayments += 1
        }
        for (id in cascade.splitIds) {
            val existing = splitsById.remove(id) ?: continue
            w.splitsToUpsert.remove(existing.id)
            w.splitDeleteIds += existing.id
            w.deletedSplits += 1
        }
        return w
    }

    /**
     * S-88: spese divise che l'Annulla di un «Aggiungi» toglierebbe (create dall'import o poste su movimenti importati).
     * S-88c: anche gli incassi tolti (importati o registrati dopo e tolti dalla cascata I-S1).
     */
    private suspend fun countSplitsRemovedByUndo(journal: ImportJournal): Pair<Int, Int> {
        val createdSplitIds = journal.createdSplitIds.toSet()
        val createdPaymentIds = journal.createdSplitPaymentIds.toSet()
        val createdTxIds = journal.createdTransactionIds.toSet()
        if (createdSplitIds.isEmpty() && createdPaymentIds.isEmpty() && createdTxIds.isEmpty()) return 0 to 0
        val splits = store.readSplits().mapNotNull { it.toSnapshot() }
        val payments = store.readSplitPayments().mapNotNull { it.toSnapshot() }
        val removedSplits = splits.count { it.id in createdSplitIds || it.expenseTransactionId in createdTxIds }
        val cascade = ImportPlanner.cascadeDeletions(
            splits = splits,
            payments = payments,
            deletedTransactionIds = createdTxIds,
            deletedSplitIds = createdSplitIds,
        )
        val removedPayments = payments.count { it.id in createdPaymentIds || it.id in cascade.paymentIds }
        return removedSplits to removedPayments
    }

    // MARK: Private Helpers

    private suspend fun countModifiedTransactions(journal: ImportJournal): Int {
        val records = journal.importedTransactions
        // Le impronte valgono solo se allineate agli id dei creati (diario versione 2).
        val digests = journal.createdTransactionDigests
            .takeIf { it.size == journal.createdTransactionIds.size }
            .orEmpty()
        if (records.isEmpty() && digests.isEmpty()) return 0
        val raw = store.readSnapshot()
        val accountsById = raw.accounts.associateBy { it.id.lowercase() }
        val currentById = HashMap<UUID, ImportTransactionSnapshot>()
        for (tx in raw.transactions) {
            val snap = transactionSnapshot(tx, accountsById)
            currentById.putIfAbsent(snap.id, snap)
        }
        var modified = 0
        for (record in records) {
            val current = currentById[record.id] ?: continue
            if (!record.matchesCurrent(current)) {
                modified += 1
            }
        }
        digests.forEachIndexed { index, digest ->
            val current = currentById[journal.createdTransactionIds[index]] ?: return@forEachIndexed
            if (ImportJournal.transactionDigest(current) != digest) {
                modified += 1
            }
        }
        return modified
    }

    /**
     * I7 & caso 27 (S-71s2): backup v2 identico a [JsonExport.buildV2], scritto un pezzo alla volta nel file
     * temporaneo fuori dal main thread, senza costruire in memoria tutto il testo.
     * Solo Exception diventa [ImportApplyError.BackupWriteFailed]: un Error (es. memoria esaurita) non si nasconde.
     */
    private suspend fun writeAutomaticBackupOffMain(
        raw: ImportRawStoreSnapshot,
        userEmail: String?,
        currencyCode: String,
        now: Instant,
    ): String = withContext(ioDispatcher) {
        try {
            storage.writeAutomaticBackup(now = now, estimatedBytes = estimatedBackupBytes(raw)) { out ->
                JsonExport.writeV2(
                    out = out,
                    accounts = raw.accounts,
                    transactions = raw.transactions,
                    budgets = raw.budgets,
                    goals = raw.goals,
                    categories = raw.categories,
                    recurringRules = raw.recurringRules,
                    exportedAt = now,
                    userEmail = userEmail,
                    currencyCode = currencyCode,
                    splits = raw.splits,
                    splitPayments = raw.splitPayments,
                )
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: ImportApplyError) {
            throw error
        } catch (_: Exception) {
            throw ImportApplyError.BackupWriteFailed
        }
    }

    /** Stima per eccesso della dimensione del backup (solo per il controllo dello spazio libero, caso 27). */
    private fun estimatedBackupBytes(raw: ImportRawStoreSnapshot): Long {
        var bytes = BACKUP_FIXED_BYTES
        for (tx in raw.transactions) {
            bytes += BACKUP_BYTES_PER_ROW + UTF8_MAX_BYTES_PER_CHAR *
                (tx.name.length + tx.notes.length + tx.category.length + tx.categoryIcon.length).toLong()
        }
        val otherRows = raw.accounts.size + raw.budgets.size + raw.goals.size + raw.categories.size + raw.recurringRules.size
        bytes += otherRows.toLong() * BACKUP_BYTES_PER_ROW
        for (rule in raw.recurringRules) bytes += UTF8_MAX_BYTES_PER_CHAR * (rule.exceptionsJson.length + rule.notes.length).toLong()
        // S-88: i partecipanti si espandono con indentazione nel backup → doppio della lunghezza salvata.
        for (split in raw.splits) bytes += BACKUP_BYTES_PER_ROW + 2 * UTF8_MAX_BYTES_PER_CHAR * split.participantsJson.length.toLong()
        bytes += raw.splitPayments.size.toLong() * BACKUP_BYTES_PER_ROW
        return bytes
    }

    private suspend fun waitForSyncToFinishIfNeeded() {
        if (!syncCoordinator.isSyncInProgress) return
        val deadline = clockMillis() + syncWaitTimeoutMillis
        while (syncCoordinator.isSyncInProgress) {
            if (clockMillis() >= deadline) {
                logger.warning("ImportApplier: timed out waiting for active sync")
                throw ImportApplyError.SyncInProgressTimeout
            }
            delay(syncPollIntervalMillis)
        }
        // Ricontrolla l'idoneità dopo il termine della sync (es. E2E bloccata durante la sync).
        syncCoordinator.checkEligibility()
    }

    companion object {
        /** Parte fissa e byte per riga del backup v2 indentato, testi esclusi (misurati: ~570 byte per movimento con testi brevi). */
        private const val BACKUP_FIXED_BYTES = 4_096L
        private const val BACKUP_BYTES_PER_ROW = 640L
        private const val UTF8_MAX_BYTES_PER_CHAR = 3L

        private val defaultCategoryNormalizedNames: Set<String> =
            Categories.defaults.map { ImportTextNormalizer.normalizeKey(it.name) }.toSet()

        private fun UUID.roomId(): String = toString().lowercase()

        /** Righe Room per UUID (id non UUID: ignorate, come in `SplitEntity.toSnapshot()`). */
        private fun <E> List<E>.byUuid(id: (E) -> String): LinkedHashMap<UUID, E> {
            val out = LinkedHashMap<UUID, E>()
            for (item in this) parseUuidOrNull(id(item).trim())?.let { out.putIfAbsent(it, item) }
            return out
        }

        /** JSON dei partecipanti già codificato dal lettore (`SplitParticipantCodec.encode`) o grezzo. */
        private fun makeSplitEntity(snap: SplitSnapshot, roomId: String): SplitEntity = SplitEntity(
            id = roomId,
            expenseTransactionId = snap.expenseTransactionId.roomId(),
            direction = snap.direction,
            schemaVersion = snap.schemaVersion,
            mode = snap.mode,
            includeMe = snap.includeMe,
            participantsJson = snap.participantsJson,
            archivedAt = snap.archivedAt?.toEpochMilli(),
            ruleId = snap.ruleId?.roomId(),
            createdAt = snap.createdAt.toEpochMilli(),
        )

        private fun makePaymentEntity(snap: SplitPaymentSnapshot): SplitPaymentEntity = SplitPaymentEntity(
            id = snap.id.roomId(),
            splitId = snap.splitId.roomId(),
            participantId = snap.participantId?.roomId(),
            kind = snap.kind,
            amount = snap.amount.toPlainString(),
            transactionId = snap.transactionId?.roomId(),
            date = snap.date.toEpochMilli(),
            createdAt = snap.createdAt.toEpochMilli(),
        )

        private fun uuidOf(raw: String, namespace: String): UUID =
            parseUuidOrNull(raw) ?: ImportDeterministicUuid.make(namespace, raw)

        fun toAppSnapshot(
            raw: ImportRawStoreSnapshot,
            userEmail: String?,
            currencyCode: String,
        ): ImportAppSnapshot {
            val orderedAccounts = raw.accounts.sortedWith(compareBy<AccountEntity> { it.createdAt }.thenBy { it.id })
            val accountsById = orderedAccounts.associateBy { it.id.lowercase() }
            return ImportAppSnapshot(
                accounts = orderedAccounts.mapIndexed { index, acc -> accountSnapshot(acc, sortOrder = index) },
                categories = raw.categories.map(::categorySnapshot),
                transactions = raw.transactions.map { transactionSnapshot(it, accountsById) },
                recurringRules = raw.recurringRules.map(::ruleSnapshot),
                budgets = raw.budgets.map { budgetSnapshot(it, accountsById) },
                goals = raw.goals.map(::goalSnapshot),
                userEmail = userEmail,
                currencyCode = currencyCode,
                splits = raw.splits.mapNotNull { it.toSnapshot() },
                splitPayments = raw.splitPayments.mapNotNull { it.toSnapshot() },
            )
        }

        private fun localizedAccountSnapshot(
            snap: ImportAccountSnapshot,
            localizedFallbackAccountName: String,
        ): ImportAccountSnapshot {
            if (snap.id != ImportPlanner.fallbackAccountId || snap.name != ImportLocalization.FALLBACK_ACCOUNT_KEY) {
                return snap
            }
            return snap.copy(name = localizedFallbackAccountName)
        }

        private fun accountSnapshot(acc: AccountEntity, sortOrder: Int): ImportAccountSnapshot = ImportAccountSnapshot(
            id = uuidOf(acc.id, "room-account"),
            hasExplicitId = true,
            name = acc.name,
            type = acc.type,
            initialBalance = Amounts.fromCents(acc.initialBalanceCents),
            colorHex = acc.colorHex,
            isArchived = acc.isArchived,
            isExcludedFromTotal = acc.isExcludedFromTotal,
            sortOrder = sortOrder,
            createdAt = Instant.ofEpochMilli(acc.createdAt),
        )

        private fun categorySnapshot(cat: CategoryEntity): ImportCategorySnapshot = ImportCategorySnapshot(
            id = uuidOf(cat.id, "room-category"),
            hasExplicitId = true,
            name = cat.name,
            icon = cat.icon,
            isDefault = cat.isDefault,
            sortOrder = cat.sortOrder,
            createdAt = Instant.ofEpochMilli(cat.createdAt),
        )

        private fun transactionSnapshot(
            tx: TransactionEntity,
            accountsById: Map<String, AccountEntity>,
        ): ImportTransactionSnapshot {
            val acc = tx.accountId?.lowercase()?.let { accountsById[it] }
            return ImportTransactionSnapshot(
                id = uuidOf(tx.id, "room-transaction"),
                hasExplicitId = true,
                name = tx.name,
                amount = Amounts.fromCents(tx.amountCents),
                type = tx.type,
                category = tx.category,
                categoryIcon = tx.categoryIcon,
                date = Instant.ofEpochMilli(tx.date),
                isDone = tx.isDone,
                isFixed = tx.isFixed,
                isTransfer = tx.isTransfer,
                transferGroupId = tx.transferGroupId.uppercase(),
                notes = tx.notes,
                recurringFrequency = tx.recurringFrequency,
                templateId = tx.templateId.uppercase(),
                accountId = tx.accountId?.let { parseUuidOrNull(it) },
                accountName = acc?.name,
                createdAt = Instant.ofEpochMilli(tx.createdAt),
            )
        }

        private fun ruleSnapshot(rule: RecurringRuleEntity): ImportRecurringRuleSnapshot = ImportRecurringRuleSnapshot(
            id = uuidOf(rule.id, "room-rule"),
            name = rule.name,
            type = rule.type,
            category = rule.category,
            categoryIcon = rule.categoryIcon,
            notes = rule.notes,
            amount = Amounts.fromCents(rule.amountCents),
            isFixed = rule.isFixed,
            accountId = rule.accountId?.let { parseUuidOrNull(it) },
            frequency = rule.frequency,
            startDate = Instant.ofEpochMilli(rule.startDate),
            endDate = rule.endDate?.let(Instant::ofEpochMilli),
            exceptionsJSON = rule.exceptionsJson,
            materializedThrough = rule.materializedThrough?.let(Instant::ofEpochMilli),
            createdAt = Instant.ofEpochMilli(rule.createdAt),
        )

        private fun budgetSnapshot(
            budget: BudgetEntity,
            accountsById: Map<String, AccountEntity>,
        ): ImportBudgetSnapshot {
            val acc = budget.accountId?.lowercase()?.let { accountsById[it] }
            return ImportBudgetSnapshot(
                id = uuidOf(budget.id, "room-budget"),
                category = budget.category,
                categoryIcon = budget.categoryIcon,
                monthlyLimit = Amounts.fromCents(budget.monthlyLimitCents),
                month = budget.month,
                year = budget.year,
                accountId = budget.accountId?.let { parseUuidOrNull(it) },
                accountName = acc?.name,
                createdAt = Instant.ofEpochMilli(budget.createdAt),
            )
        }

        private fun goalSnapshot(goal: GoalEntity): ImportGoalSnapshot = ImportGoalSnapshot(
            id = uuidOf(goal.id, "room-goal"),
            name = goal.name,
            emoji = goal.emoji,
            targetAmount = Amounts.fromCents(goal.targetCents),
            currentAmount = Amounts.fromCents(goal.currentCents),
            deadline = goal.deadline?.let(Instant::ofEpochMilli),
            isCompleted = goal.isCompleted,
            createdAt = Instant.ofEpochMilli(goal.createdAt),
        )

        private fun makeAccountEntity(snap: ImportAccountSnapshot): AccountEntity = AccountEntity(
            id = snap.id.roomId(),
            name = snap.name,
            type = snap.type,
            initialBalanceCents = Amounts.toCents(snap.initialBalance),
            colorHex = snap.colorHex,
            createdAt = snap.createdAt.toEpochMilli(),
            isArchived = snap.isArchived,
            isExcludedFromTotal = snap.isExcludedFromTotal,
        )

        private fun makeCategoryEntity(snap: ImportCategorySnapshot): CategoryEntity {
            val isDefault = snap.isDefault ||
                ImportTextNormalizer.normalizeKey(snap.name) in defaultCategoryNormalizedNames
            return CategoryEntity(
                id = snap.id.roomId(),
                name = snap.name,
                icon = snap.icon,
                isDefault = isDefault,
                sortOrder = snap.sortOrder,
                createdAt = snap.createdAt.toEpochMilli(),
            )
        }

        private fun updateCategoryEntity(existing: CategoryEntity, snap: ImportCategorySnapshot): CategoryEntity {
            // Non revocare mai isDefault su una categoria predefinita.
            val keepDefault = existing.isDefault ||
                snap.isDefault ||
                ImportTextNormalizer.normalizeKey(snap.name) in defaultCategoryNormalizedNames ||
                ImportTextNormalizer.normalizeKey(existing.name) in defaultCategoryNormalizedNames
            return existing.copy(
                name = snap.name,
                icon = snap.icon,
                isDefault = keepDefault,
                sortOrder = snap.sortOrder,
            )
        }

        private fun makeRuleEntity(snap: ImportRecurringRuleSnapshot): RecurringRuleEntity = RecurringRuleEntity(
            id = snap.id.roomId(),
            name = snap.name,
            type = snap.type,
            category = snap.category,
            categoryIcon = snap.categoryIcon,
            notes = snap.notes,
            amountCents = Amounts.toCents(snap.amount),
            isFixed = snap.isFixed,
            accountId = snap.accountId?.roomId(),
            frequency = snap.frequency,
            startDate = snap.startDate.toEpochMilli(),
            endDate = snap.endDate?.toEpochMilli(),
            exceptionsJson = snap.exceptionsJSON,
            materializedThrough = snap.materializedThrough?.toEpochMilli(),
            createdAt = snap.createdAt.toEpochMilli(),
        )

        private fun makeTransactionEntity(
            snap: ImportTransactionSnapshot,
            resolvedAccountId: String?,
        ): TransactionEntity = TransactionEntity(
            id = snap.id.roomId(),
            accountId = resolvedAccountId,
            name = snap.name,
            amountCents = Amounts.toCents(snap.amount),
            type = snap.type,
            category = snap.category,
            categoryIcon = snap.categoryIcon,
            date = snap.date.toEpochMilli(),
            isDone = snap.isDone,
            isFixed = snap.isFixed,
            isTransfer = snap.isTransfer,
            transferGroupId = snap.transferGroupId.uppercase(),
            notes = snap.notes,
            recurringFrequency = snap.recurringFrequency,
            templateId = snap.templateId.uppercase(),
            createdAt = snap.createdAt.toEpochMilli(),
        )

        private fun makeBudgetEntity(
            snap: ImportBudgetSnapshot,
            resolvedAccountId: String?,
        ): BudgetEntity = BudgetEntity(
            id = snap.id.roomId(),
            accountId = resolvedAccountId,
            category = snap.category,
            categoryIcon = snap.categoryIcon,
            monthlyLimitCents = Amounts.toCents(snap.monthlyLimit),
            month = snap.month,
            year = snap.year,
            createdAt = snap.createdAt.toEpochMilli(),
        )

        private fun makeGoalEntity(snap: ImportGoalSnapshot): GoalEntity = GoalEntity(
            id = snap.id.roomId(),
            name = snap.name,
            emoji = snap.emoji,
            targetCents = Amounts.toCents(snap.targetAmount),
            currentCents = Amounts.toCents(snap.currentAmount),
            deadline = snap.deadline?.toEpochMilli(),
            isCompleted = snap.isCompleted,
            createdAt = snap.createdAt.toEpochMilli(),
        )
    }
}
