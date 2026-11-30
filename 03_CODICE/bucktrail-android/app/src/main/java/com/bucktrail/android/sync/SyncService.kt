package com.bucktrail.android.sync

import com.bucktrail.android.BuildConfig
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.sync.e2e.E2EController
import com.bucktrail.android.sync.e2e.E2EMigrator
import com.bucktrail.android.sync.e2e.E2EVerifier
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.math.min
import kotlin.math.pow

/** Stato pubblico del sync: solo un indicatore silenzioso, mai un errore bloccante (§5.3). */
sealed interface SyncStatus {
    data object Idle : SyncStatus
    data object Syncing : SyncStatus
    data class WaitingForRetry(val attempt: Int) : SyncStatus
    data object Offline : SyncStatus
}

object Backoff {
    const val MAX_SECONDS = 60.0
    /** 2, 4, 8, … fino a 60 secondi. */
    fun seconds(failures: Int): Double = min(2.0.pow(failures), MAX_SECONDS)
}

/**
 * `SyncService` iOS lato Android: coda unica di operazioni, push con debounce 1,5 s, retry con backoff, monitor di rete,
 * pull in foreground con cooldown di 5 minuti. Non fa nulla in modalità demo né senza account.
 */
class SyncService(
    private val scope: CoroutineScope, private val auth: AuthManager, private val engine: SyncEngine, private val state: SyncStateStore,
    private val store: LocalStore, private val syncEnabled: () -> Boolean,
    private val nowMillis: () -> Long = System::currentTimeMillis,
    private val sleep: suspend (Long) -> Unit = { delay(it) },
    private val e2e: E2EController? = null,
) {
    private val _status = MutableStateFlow<SyncStatus>(SyncStatus.Idle)
    val status: StateFlow<SyncStatus> = _status.asStateFlow()
    private val _needsDecision = MutableStateFlow(false)
    /** Vero quando serve la scelta «usa i dati del cloud» (dati creati senza account + cloud con altri dati). */
    val needsDecision: StateFlow<Boolean> = _needsDecision.asStateFlow()
    private val _deleteConfirmation = MutableStateFlow<PushResult.NeedsConfirmation?>(null)
    /** Non nulla quando il push cancellerebbe il cloud con DB locale vuoto o in calo anomalo: serve la conferma esplicita dell'utente. */
    val deleteConfirmation: StateFlow<PushResult.NeedsConfirmation?> = _deleteConfirmation.asStateFlow()
    private val _ignoredRows = MutableStateFlow(0)
    /** Righe del cloud ignorate dall'ultimo pull (illeggibili o con importo assurdo): il sync prosegue senza di loro. */
    val ignoredRows: StateFlow<Int> = _ignoredRows.asStateFlow()
    private val _pulled = MutableSharedFlow<Unit>(extraBufferCapacity = 4)
    /** Emette a ogni pull riuscito (poi si materializzano le ricorrenze). */
    val pulled: SharedFlow<Unit> = _pulled.asSharedFlow()

    val protection = e2e?.status

    private val ops = Mutex()
    private var failures = 0
    private var retryJob: Job? = null
    private var debounceJob: Job? = null
    private var sessionJob: Job? = null
    @Volatile private var online = true
    @Volatile private var pausedForImport = false
    @Volatile private var closingAccount = false
    @Volatile private var deferredForegroundSync = false
    @Volatile private var deferredBackgroundPush = false
    @Volatile private var deferredNetworkPush = false
    @Volatile private var deferredManualRefresh = false
    private val _importResumed = MutableSharedFlow<Unit>(extraBufferCapacity = 4)
    /** Emette al termine della pausa import (per riprendere eventuali ricorrenze rinviate). */
    val importResumed: SharedFlow<Unit> = _importResumed.asSharedFlow()
    private val watcher = ChangeWatcher()
    private var e2eSelection: E2EController.Selection? = null

    private val active: Boolean get() = auth.isLoggedIn && syncEnabled()
    val isPausedForImport: Boolean get() = pausedForImport
    val isSyncBusy: Boolean get() = ops.isLocked || _status.value == SyncStatus.Syncing
    val isClosingAccount: Boolean get() = closingAccount
    val isOnline: Boolean get() = online
    val currentUserId: String? get() = auth.userId

    fun isSyncDisabled(): Boolean = !syncEnabled()

    fun hasActiveOrPendingE2EMigration(): Boolean {
        val controller = e2e?.takeIf { it.enabled } ?: return false
        val st = controller.status.value
        if (st.busy || st.resume != null) return true
        if (st.protection is E2EController.Protection.Activating || st.protection is E2EController.Protection.Disabling) return true
        val uid = auth.userId
        return uid != null && controller.hasPendingMigration(uid)
    }

    fun isE2ELocked(): Boolean {
        val controller = e2e?.takeIf { it.enabled } ?: return false
        val st = controller.status.value
        return st.lockReason != null || st.protection is E2EController.Protection.Locked
    }

    /** Mette in pausa push, pull e osservazione locale durante l'applicazione atomica dell'import (S-71e2). */
    fun pauseForImport() {
        pausedForImport = true
        debounceJob?.cancel(); debounceJob = null
        retryJob?.cancel(); retryJob = null
        watcher.silent = true
        deferredForegroundSync = false
        deferredBackgroundPush = false
        deferredNetworkPush = false
        deferredManualRefresh = false
    }

    /** Stato precedente per ripristinare `SyncStateStore` se la transazione Room di import fallisce (S-71c2/S-71e2). */
    data class ImportSyncStateRollback(
        val dirtyIds: Set<String>,
        val stamp: Long,
        val previousDirty: Map<String, Long>,
        val accountDeletionsOwner: String?,
        val previousAccountDeletions: Set<String>?,
        val previousHasPending: Boolean,
    )

    /** Segna movimenti dirty, conti eliminati e pending dentro la stessa transazione Room dell'import. */
    fun recordImportChangesInTransaction(
        dirtyTransactionIds: Set<String>,
        deletedAccountIds: Set<String>,
        createdAccountIds: Set<String>,
        hasChanges: Boolean,
        stamp: Long = nowMillis(),
    ): ImportSyncStateRollback? {
        if (!hasChanges || !syncEnabled()) return null
        val previousDirty = state.dirty()
        val previousHasPending = state.hasPendingChanges
        val owner = auth.userId?.takeIf { it == state.lastUserId || it == state.syncedUserId }
        val previousAccountDeletions = owner?.let { state.accountDeletions(it) }

        if (dirtyTransactionIds.isNotEmpty()) {
            state.markDirty(dirtyTransactionIds, stamp)
        }
        if (owner != null && (deletedAccountIds.isNotEmpty() || createdAccountIds.isNotEmpty())) {
            val updated = (previousAccountDeletions.orEmpty() + deletedAccountIds) - createdAccountIds
            state.setAccountDeletions(owner, updated)
        }
        state.hasPendingChanges = true

        return ImportSyncStateRollback(
            dirtyIds = dirtyTransactionIds,
            stamp = stamp,
            previousDirty = previousDirty,
            accountDeletionsOwner = owner,
            previousAccountDeletions = previousAccountDeletions,
            previousHasPending = previousHasPending,
        )
    }

    /** Rende durevoli su disco i segni sync dell'import/Annulla appena salvati (S-71s3). Fuori dal main thread. */
    fun flushImportSyncState() {
        state.flush()
    }

    /** Ripristina esattamente lo stato sync precedente se la transazione Room dell'import va in rollback. */
    fun rollbackImportChanges(rollback: ImportSyncStateRollback?) {
        if (rollback == null) return
        val addedOnly = rollback.dirtyIds - rollback.previousDirty.keys
        if (addedOnly.isNotEmpty()) {
            state.clearDirty(addedOnly.associateWith { rollback.stamp })
        }
        for (id in rollback.dirtyIds) {
            rollback.previousDirty[id]?.let { oldStamp ->
                state.markDirty(listOf(id), oldStamp)
            }
        }
        if (rollback.accountDeletionsOwner != null && rollback.previousAccountDeletions != null) {
            state.setAccountDeletions(rollback.accountDeletionsOwner, rollback.previousAccountDeletions)
        }
        state.hasPendingChanges = rollback.previousHasPending
    }

    /** Riprende il sync al termine dell'import e rilancia eventuali operazioni rinviate durante la pausa. */
    fun resumeAfterImport(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {
        if (!pausedForImport) return
        if (postApplySnapshot != null) {
            watcher.rebase(postApplySnapshot)
        }
        watcher.silent = false
        val replayManual = deferredManualRefresh
        val replayForeground = deferredForegroundSync
        val replayBackground = deferredBackgroundPush
        val replayNetwork = deferredNetworkPush
        deferredManualRefresh = false
        deferredForegroundSync = false
        deferredBackgroundPush = false
        deferredNetworkPush = false
        pausedForImport = false
        _importResumed.tryEmit(Unit)
        if (!active) return
        when {
            replayManual -> scope.launch { manualRefresh() }
            replayForeground -> scope.launch { syncOnForeground() }
            replayBackground -> scope.launch { pushOnBackground() }
            replayNetwork && online && state.hasPendingChanges ->
                scope.launch { ops.withLock { if (!pausedForImport && active) withGate { pushResilient(it) } } }
            hasLocalChanges && online -> schedulePush()
        }
    }

    /** Avvia l'ascolto della sessione: accesso o sessione ripristinata -> primo scambio; uscita -> tutto fermo. */
    fun start() {
        if (sessionJob != null) return
        sessionJob = scope.launch {
            auth.session.map { it?.userId }.distinctUntilChanged().collect { userId ->
                if (userId == null) { retryJob?.cancel(); debounceJob?.cancel(); failures = 0; _status.value = SyncStatus.Idle; _needsDecision.value = false; _deleteConfirmation.value = null }
                else if (pausedForImport) { if (syncEnabled()) deferredForegroundSync = true }
                else if (syncEnabled()) ops.withLock { if (!pausedForImport) withGate { initialSync(it) } }
            }
        }
    }

    /** Segue i dati locali per accorgersi di cosa è cambiato (equivale a `ModelContext.didSave` + `recordChanges`). */
    fun observe(states: Flow<LedgerState>) = scope.launch {
        states.collect { s ->
            val changed = watcher.onState(s) ?: return@collect
            if (pausedForImport || !auth.isLoggedIn || !syncEnabled()) return@collect
            if (changed.isNotEmpty()) state.markDirty(changed, nowMillis())
            schedulePush()
        }
    }

    // ---- operazioni (sempre dentro la coda `ops`) -------------------------------------------------------------

    private suspend fun initialSync(selected: SyncEngine, fresh: Boolean = false): Boolean {
        if (!active) return false
        _status.value = SyncStatus.Syncing
        watcher.silent = true
        // `afterPull` (nuova base del watcher) resta dentro la finestra «silenziosa»: nessuna modifica del sync diventa un push
        val result = try { selected.syncOnLogin(useCloud = false, fresh = fresh).also { if (it == LoginSyncResult.Pulled) afterPull(selected) } } finally { watcher.silent = false }
        return when (result) {
            LoginSyncResult.Pulled -> { success(); true }
            LoginSyncResult.Pushed -> { success(); true }
            is LoginSyncResult.NeedsDeleteConfirmation -> { askDeleteConfirmation(PushResult.NeedsConfirmation(result.deletions, result.baseline)); false }
            LoginSyncResult.NeedsDecision -> { _needsDecision.value = true; _status.value = SyncStatus.Idle; false }
            LoginSyncResult.Failed -> { failed(); false }
        }
    }

    /** Nessun errore né retry: la scelta spetta all'utente (le modifiche restano in attesa). */
    private fun askDeleteConfirmation(r: PushResult.NeedsConfirmation) {
        retryJob?.cancel()
        state.hasPendingChanges = true
        _deleteConfirmation.value = r
        _status.value = SyncStatus.Idle
    }

    private suspend fun afterPull(selected: SyncEngine) {
        _ignoredRows.value = selected.lastIgnoredRows
        watcher.rebase(store.snapshot())
        _pulled.tryEmit(Unit)
        e2eSelection?.afterPull?.invoke()
    }

    private fun success() { failures = 0; state.hasPendingChanges = false; _status.value = if (online) SyncStatus.Idle else SyncStatus.Offline }

    private fun failed() {
        if (e2eSelection?.writeRejected == true) return // Prima si rivaluta il gate.
        failures += 1
        state.hasPendingChanges = true
        scheduleRetry()
    }

    private suspend fun pushResilient(selected: SyncEngine): Boolean {
        if (!active) return false
        // primo scambio non ancora avvenuto: non si fa push alla cieca
        if (!selected.canPush(auth.userId!!)) return initialSync(selected)
        _status.value = SyncStatus.Syncing
        return when (val r = selected.pushDetailed()) {
            PushResult.Done -> { _deleteConfirmation.value = null; success(); true }
            PushResult.Failed -> { failed(); false }
            is PushResult.NeedsConfirmation -> { askDeleteConfirmation(r); false }
        }
    }

    /**
     * La scelta dopo `deleteConfirmation`: `delete = true` cancella davvero dal cloud ciò che il dispositivo non ha più;
     * `false` (anche «Annulla») ripristina i dati dal cloud e non cancella nulla.
     */
    suspend fun resolveDeleteConfirmation(delete: Boolean) {
        _deleteConfirmation.value = null
        ops.withLock {
            if (!active) return@withLock
            withGate { selected ->
                _status.value = SyncStatus.Syncing
                if (delete) {
                    when (selected.pushDetailed(allowDestructive = true)) {
                        PushResult.Done -> success()
                        else -> failed()
                    }
                } else if (!pull(selected)) failed()
            }
        }
    }

    private suspend fun pull(selected: SyncEngine): Boolean {
        if (!active) return false
        _status.value = SyncStatus.Syncing
        watcher.silent = true
        return try {
            when (selected.pull()) {
                PullOutcome.Done -> { afterPull(selected); success(); true }
                PullOutcome.Skipped -> { _status.value = SyncStatus.Idle; false }
                PullOutcome.Failed -> { _status.value = SyncStatus.Idle; false }
            }
        } finally { watcher.silent = false }
    }

    private fun scheduleRetry() {
        retryJob?.cancel()
        if (pausedForImport) return
        _status.value = SyncStatus.WaitingForRetry(failures)
        val wait = (Backoff.seconds(failures) * 1000).toLong()
        retryJob = scope.launch { sleep(wait); if (pausedForImport) return@launch; ops.withLock { if (!pausedForImport) withGate { pushResilient(it) } } }
    }

    val shouldPull: Boolean get() = nowMillis() - state.lastPull > PULL_COOLDOWN_MS

    // ---- ingressi pubblici ------------------------------------------------------------------------------------

    /** Ritorno in primo piano: push, poi pull solo se il push è riuscito e il cooldown è scaduto. */
    suspend fun syncOnForeground() {
        if (pausedForImport) { deferredForegroundSync = true; return }
        ops.withLock {
            if (pausedForImport) { deferredForegroundSync = true; return@withLock }
            if (!active) return@withLock
            withGate { selected -> if (pushResilient(selected) && shouldPull) pull(selected) }
        }
    }

    /** L'app va in background: carica quanto prima (resiliente). */
    suspend fun pushOnBackground() {
        if (pausedForImport) { deferredBackgroundPush = true; return }
        ops.withLock {
            if (pausedForImport) { deferredBackgroundPush = true; return@withLock }
            if (active) withGate { pushResilient(it) }
        }
    }

    /** Pull-to-refresh: push e, se riuscito, pull senza cooldown. */
    suspend fun manualRefresh() {
        if (pausedForImport) { deferredManualRefresh = true; return }
        ops.withLock {
            if (pausedForImport) { deferredManualRefresh = true; return@withLock }
            if (!active) return@withLock
            withGate { selected -> if (pushResilient(selected)) pull(selected) }
        }
    }

    /** Push con debounce 1,5 s a ogni salvataggio. */
    fun schedulePush() {
        if (!active || pausedForImport) return
        state.hasPendingChanges = true
        debounceJob?.cancel()
        debounceJob = scope.launch {
            delay(DEBOUNCE_MS)
            if (pausedForImport) return@launch
            // una modifica appena fatta è un buon motivo per riprovare subito
            failures = 0; retryJob?.cancel()
            ops.withLock { if (!pausedForImport) withGate { pushResilient(it) } }
        }
    }

    /** La scelta dell'utente dopo `needsDecision`. Annullare = uscire dall'account senza toccare i dati del dispositivo. */
    suspend fun resolveDecision(useCloud: Boolean) {
        _needsDecision.value = false
        if (!useCloud) { auth.signOut(); return }
        ops.withLock {
            withGate { selected ->
                _status.value = SyncStatus.Syncing
                watcher.silent = true
                val result = try {
                    selected.syncOnLogin(useCloud = true).also { if (it == LoginSyncResult.Pulled) afterPull(selected) }
                } finally { watcher.silent = false }
                when (result) {
                    LoginSyncResult.Pulled -> success()
                    LoginSyncResult.Pushed -> success()
                    else -> failed()
                }
            }
        }
    }

    /** Rete assente/ritrovata (callback di `ConnectivityManager`). */
    fun onNetwork(available: Boolean) {
        online = available
        if (!auth.isLoggedIn) return
        if (!available) { _status.value = SyncStatus.Offline; return }
        if (_status.value == SyncStatus.Offline) _status.value = SyncStatus.Idle
        if (pausedForImport) {
            if (syncEnabled()) deferredNetworkPush = true
            return
        }
        if (state.hasPendingChanges && syncEnabled()) { retryJob?.cancel(); scope.launch { ops.withLock { if (!pausedForImport) withGate { pushResilient(it) } } } }
    }

    internal suspend fun deleteLedgerAccount(id: String, delete: suspend () -> Unit) = ops.withLock {
        delete()
        auth.userId?.takeIf { active && it == state.lastUserId }?.let { owner ->
            state.setAccountDeletions(owner, state.accountDeletions(owner) + id)
            schedulePush()
        }
        Unit
    }

    /** Esci: prova il push, poi chiude la sessione e isola i dati locali. */
    suspend fun signOutAndClear() {
        ops.withLock {
            val owner = auth.userId
            if (active) withGate { pushResilient(it) }
            withContext(NonCancellable) {
                retryJob?.cancel(); debounceJob?.cancel()
                try { auth.signOut(expectedUser = owner) }
                finally { clearAccountData(owner) }
            }
        }
    }

    /**
     * «Continua senza protezione» dopo che la protezione avanzata è sparita dal server: cancella la DEK locale e
     * riparte con un primo accesso in chiaro (pull prima di qualsiasi push).
     */
    suspend fun continueWithoutProtection() {
        ops.withLock {
            val controller = e2e?.takeIf { it.enabled } ?: return@withLock
            val userId = auth.userId ?: return@withLock
            if (!active) return@withLock
            val previousSyncedUserId = state.syncedUserId
            state.syncedUserId = null
            if (!controller.acceptProtectionRemoved(userId)) {
                state.syncedUserId = previousSyncedUserId
                return@withLock
            }
            withGate { pushResilient(it) }
        }
    }

    /** La RPC deve riuscire prima di qualsiasi cancellazione E2E o locale. */
    suspend fun deleteAccountAndClear() {
        closingAccount = true
        try {
            ops.withLock {
                val owner = auth.userId ?: throw NotSignedInException()
                val controller = e2e?.takeIf { it.enabled }
                // The account RPC cascades to mt_e2e and mt_vault.
                if (controller != null) auth.deleteAccountToken(owner) else auth.deleteAccount()
                withContext(NonCancellable) {
                    retryJob?.cancel(); debounceJob?.cancel()
                    try {
                        clearAccountData(owner)
                    } finally {
                        auth.signOut(expectedUser = owner)
                    }
                }
            }
        } finally {
            closingAccount = false
        }
    }

    private suspend fun clearAccountData(owner: String?) {
        watcher.silent = true
        try {
            engine.clearLocalData(owner)
            watcher.rebase(store.snapshot())
        } finally {
            watcher.silent = false
            failures = 0
            _status.value = SyncStatus.Idle
            _ignoredRows.value = 0
            _needsDecision.value = false
            _deleteConfirmation.value = null
        }
    }

    private suspend fun withGate(action: suspend (SyncEngine) -> Unit) {
        val controller = e2e?.takeIf { it.enabled }
        if (controller == null) {
            action(engine)
            return
        }
        if (!active) return
        val userId = auth.userId ?: return

        // Un cambio d'utente deve isolare il DB anche se il gate mette la sync in pausa.
        // Mantenere la pulizia nel motore conserva il callback e lo stesso reset di sync.
        if (currentCoroutineContext()[Job] !== retryJob) retryJob?.cancel()
        _status.value = SyncStatus.Syncing
        try {
            if (state.lastUserId?.let { it != userId } == true) {
                clearAccountData(state.lastUserId)
                _status.value = SyncStatus.Syncing
                state.lastUserId = userId
            }

            val selection = controller.resolve(auth, userId)
            e2eSelection = selection
            if (selection.firstAccess) state.syncedUserId = null
            if (resumeMigration(controller, userId, selection)) return
            val transport = selection.transport
            if (transport == null) {
                pauseForProtection()
                return
            }
            val selected = engine.using(transport, userId, completeSnapshot = selection.completeSnapshot,
                validatePull = selection::validatePull)
            if (selection.needsInitialSync) {
                restartInitialSync(selected, controller)
            } else {
                action(selected)
            }
            if (!selection.writeRejected) return

            val refreshed = controller.resolve(auth, userId)
            e2eSelection = refreshed
            if (refreshed.firstAccess) state.syncedUserId = null
            if (resumeMigration(controller, userId, refreshed)) return
            val updated = refreshed.transport
            when {
                updated == null -> pauseForProtection()
                refreshed.needsInitialSync -> {
                    restartInitialSync(engine.using(updated, userId, completeSnapshot = refreshed.completeSnapshot,
                        validatePull = refreshed::validatePull), controller)
                }
                else -> failed()
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: NotSignedInException) {
            _status.value = SyncStatus.Idle
        } catch (_: E2EMigrator.Failure) {
            pauseForProtection()
        } catch (_: E2EVerifier.Mismatch) {
            pauseForProtection()
        } catch (_: Exception) {
            // Non è codice morto: senza questo `failed()` vedrebbe ancora una selezione con scrittura rifiutata e salterebbe il retry.
            e2eSelection = null
            failed()
        } finally {
            e2eSelection = null
        }
    }

    private suspend fun resumeMigration(
        controller: E2EController, userId: String, selection: E2EController.Selection,
    ): Boolean {
        val pending = selection.pending ?: return false
        runMigration(controller, userId) { it.resume(pending.marker, pending.row) }
        return true
    }

    /** Ingresso per le azioni di protezione avanzata e per i test con interruzioni iniettate. */
    internal suspend fun <T> withE2EMigrator(
        checkpoint: suspend (E2EMigrator.Step) -> Unit = {},
        expectedUser: String? = null,
        refreshOnSuccess: Boolean = true,
        action: suspend (E2EMigrator) -> T,
    ): T = ops.withLock {
        val controller = e2e?.takeIf { it.enabled && active } ?: throw E2EMigrator.Failure(E2EMigrator.Problem.Unavailable)
        val userId = auth.userId ?: throw NotSignedInException()
        if (expectedUser?.let { it != userId } == true ||
            state.lastUserId?.let { it != userId } == true
        ) throw NotSignedInException()
        retryJob?.cancel()
        runMigration(controller, userId, checkpoint, refreshOnSuccess, readOnFailureForUi = expectedUser != null, action = action)
    }

    private suspend fun <T> runMigration(
        controller: E2EController, userId: String,
        checkpoint: suspend (E2EMigrator.Step) -> Unit = {},
        refreshOnSuccess: Boolean = true,
        readOnFailureForUi: Boolean = false,
        action: suspend (E2EMigrator) -> T,
    ): T {
        _status.value = SyncStatus.Syncing
        try {
            return controller.migrate(auth, userId, engine, store,
                initialSync = {
                    if (controller.isRestartingFromDevice(userId)) {
                        // The authenticated restart deliberately emptied the remote store.
                        state.baseline = null
                        state.syncedUserId = null
                    }
                    initialSync(it, fresh = true)
                },
                pull = { selected, reconcile ->
                    // Suppress echo only during the actual Room merge.
                    watcher.silent = true
                    try {
                        val applied = selected.pull(forMigration = true, reconcileMigration = reconcile) == PullOutcome.Done && selected.lastIgnoredRows == 0
                        if (applied) watcher.rebase(store.snapshot())
                        applied
                    } finally {
                        watcher.silent = false
                    }
                },
                completedCopy = { state.lastUserId = userId; state.syncedUserId = userId },
                checkpoint = if (BuildConfig.DEBUG) checkpoint else { _ -> }, refreshOnSuccess = refreshOnSuccess, readOnFailureForUi = readOnFailureForUi, action = action,
            ).also {
                if (state.lastUserId == null) state.lastUserId = userId
                state.hasPendingChanges = state.hasPendingChanges || state.dirty().isNotEmpty()
            }
        } finally {
            if (controller.hasPendingMigration(userId)) state.hasPendingChanges = true
            if (_status.value == SyncStatus.Syncing) _status.value = if (online) SyncStatus.Idle else SyncStatus.Offline
        }
    }

    private suspend fun restartInitialSync(selected: SyncEngine, controller: E2EController) {
        _needsDecision.value = false
        _deleteConfirmation.value = null
        if (initialSync(selected) || _needsDecision.value || _deleteConfirmation.value != null) {
            controller.initialSyncCompleted()
        }
    }

    private fun pauseForProtection() {
        retryJob?.cancel()
        failures = 0
        state.hasPendingChanges = true
        _needsDecision.value = false
        _deleteConfirmation.value = null
        _status.value = SyncStatus.Idle
    }

    companion object {
        const val DEBOUNCE_MS = 1500L
        const val PULL_COOLDOWN_MS = 300_000L
    }
}

/**
 * Confronta le istantanee reattive: ritorna gli id dei movimenti nuovi/modificati (insieme vuoto = cambiò altro, es. un budget),
 * `null` = nessuna modifica (prima istantanea, demo, o modifiche fatte dal sync stesso).
 */
class ChangeWatcher {
    @Volatile var silent = false
    private var tx: Map<String, com.bucktrail.android.data.TransactionEntity>? = null
    private var other: Int = 0
    private var generation = -1

    private fun others(a: List<com.bucktrail.android.data.AccountEntity>, b: List<com.bucktrail.android.data.BudgetEntity>, g: List<com.bucktrail.android.data.GoalEntity>, r: List<com.bucktrail.android.data.RecurringRuleEntity>) =
        listOf(a.toSet(), b.toSet(), g.toSet(), r.toSet()).hashCode()

    @Synchronized
    fun onState(s: LedgerState): Set<String>? {
        if (s.demo) { tx = null; return null }
        val map = s.transactions.associateBy { it.id }
        // S-80f: anche una modifica a spese divise o incassi fa partire il push.
        val o = others(s.accounts, s.budgets, s.goals, s.rules) * 31 + splitsHash(s.splits, s.splitPayments)
        val before = tx
        if (before == null || s.generation != generation || silent) { tx = map; other = o; generation = s.generation; return null }
        val changed = map.filter { (id, t) -> before[id] != t }.keys
        val removed = before.keys.any { it !in map }
        val otherChanged = o != other
        tx = map; other = o
        return if (changed.isNotEmpty() || removed || otherChanged) changed else null
    }

    /** Dopo un pull/pulizia: i dati attuali sono la nuova base (nessuna modifica «utente» da inseguire). */
    @Synchronized
    fun rebase(snapshot: Snapshot) {
        tx = snapshot.transactions.associateBy { it.id }
        other = others(snapshot.accounts, snapshot.budgets, snapshot.goals, snapshot.rules) * 31 +
            splitsHash(snapshot.splits, snapshot.splitPayments)
    }

    private fun splitsHash(s: List<com.bucktrail.android.data.SplitEntity>, p: List<com.bucktrail.android.data.SplitPaymentEntity>) =
        listOf(s.toSet(), p.toSet()).hashCode()
}
