package com.bucktrail.android.ui

import android.content.Context
import android.content.res.Resources
import android.net.Uri
import android.provider.OpenableColumns
import com.bucktrail.android.R
import com.bucktrail.android.data.importer.ImportApplier
import com.bucktrail.android.data.importer.ImportApplyError
import com.bucktrail.android.data.importer.ImportApplyResult
import com.bucktrail.android.data.importer.ImportJournal
import com.bucktrail.android.data.importer.ImportLocalization
import com.bucktrail.android.data.importer.ImportReader
import com.bucktrail.android.data.importer.ImportUndoPreview
import com.bucktrail.android.domain.importer.ImportAccountMappingTarget
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportFormat
import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlan
import com.bucktrail.android.domain.importer.ImportPlanError
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportWarning
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger
import java.util.logging.Logger
import kotlin.coroutines.coroutineContext

// MARK: - Errore di accesso al file (prima della lettura del contenuto)

sealed class ImportFileAccessError : Exception() {
    data object Unreadable : ImportFileAccessError()
}

// MARK: - Astrazione testi localizzati (testabile su JVM senza Android Context)

interface ImportStrings {
    val fallbackAccountName: String
    val errCsvOnlyAdd: String
    val errFileUnreadable: String
    val errGeneric: String
    val errFileTooLarge: String
    val errTooManyRows: String
    val errFutureVersion: String
    val errUnreadableFormat: String
    /** CSV in Latin-1 o UTF-16: suggerisce di salvarlo in UTF-8 (S-71s5). */
    val errUnreadableEncoding: String get() = errUnreadableFormat
    val errDemoMode: String
    val errVolatileStore: String
    val errE2eLocked: String
    val errE2eTransition: String
    val errAccountClosing: String
    val errSyncTimeout: String
    val errAlreadyInProgress: String
    val errInsufficientDisk: String
    val errBackupWrite: String
    val errBackupMissing: String
    val errPersistence: String
    val errNoUndo: String
    val errUndoExpired: String
    val undoDone: String
    fun undoAddMsg(date: String): String
    fun undoModifiedTx(count: Int): String
    val undoAddUnlinkedNote: String
    fun undoReplaceMsg(date: String): String
    val undoReplaceLossNote: String
    fun replaceConfirmCount(count: Int): String
    val replaceConfirmCloud: String
    val bannerNothing: String
    fun bannerImported(count: Int): String
    val warnLegacy: String
    val warnFutureFeatures: String
    val warnAttachments: String
    fun warnDifferentAccount(maskedEmail: String): String
    fun warnDifferentCurrency(fileCurrency: String, currentCurrency: String): String
    fun warnAmbiguousAccount(name: String): String
    fun warnOrphanTransfer(name: String): String
    fun warnSplitsSkipped(count: Int): String
    fun warnSplitPaymentsSkipped(count: Int): String
    fun warnSplitsRemoved(count: Int): String
    fun undoSplitsRemoved(count: Int): String
    fun undoSplitPaymentsRemoved(count: Int): String
}

class ResourcesImportStrings(private val res: Resources) : ImportStrings {
    override val fallbackAccountName: String get() = ImportLocalization.fallbackAccountName(res)
    override val errCsvOnlyAdd: String get() = res.getString(R.string.import_err_csv_only_add)
    override val errFileUnreadable: String get() = res.getString(R.string.import_err_file_unreadable)
    override val errGeneric: String get() = res.getString(R.string.import_err_generic)
    override val errFileTooLarge: String get() = res.getString(R.string.import_err_file_too_large)
    override val errTooManyRows: String get() = res.getString(R.string.import_err_too_many_rows)
    override val errFutureVersion: String get() = res.getString(R.string.import_err_future_version)
    override val errUnreadableFormat: String get() = res.getString(R.string.import_err_unreadable_format)
    override val errUnreadableEncoding: String get() = res.getString(R.string.import_err_unreadable_encoding)
    override val errDemoMode: String get() = res.getString(R.string.import_err_demo_mode)
    override val errVolatileStore: String get() = res.getString(R.string.import_err_volatile_store)
    override val errE2eLocked: String get() = res.getString(R.string.import_err_e2e_locked)
    override val errE2eTransition: String get() = res.getString(R.string.import_err_e2e_transition)
    override val errAccountClosing: String get() = res.getString(R.string.import_err_account_closing)
    override val errSyncTimeout: String get() = res.getString(R.string.import_err_sync_timeout)
    override val errAlreadyInProgress: String get() = res.getString(R.string.import_err_already_in_progress)
    override val errInsufficientDisk: String get() = res.getString(R.string.import_err_insufficient_disk)
    override val errBackupWrite: String get() = res.getString(R.string.import_err_backup_write)
    override val errBackupMissing: String get() = res.getString(R.string.import_err_backup_missing)
    override val errPersistence: String get() = res.getString(R.string.import_err_persistence)
    override val errNoUndo: String get() = res.getString(R.string.import_err_no_undo)
    override val errUndoExpired: String get() = res.getString(R.string.import_err_undo_expired)
    override val undoDone: String get() = res.getString(R.string.import_undo_done)
    override fun undoAddMsg(date: String): String = res.getString(R.string.import_undo_add_msg, date)
    override fun undoModifiedTx(count: Int): String = res.getQuantityString(R.plurals.import_undo_modified_tx, count, count)
    override val undoAddUnlinkedNote: String get() = res.getString(R.string.import_undo_add_unlinked_note)
    override fun undoReplaceMsg(date: String): String = res.getString(R.string.import_undo_replace_msg, date)
    override val undoReplaceLossNote: String get() = res.getString(R.string.import_undo_replace_loss_note)
    override fun replaceConfirmCount(count: Int): String = res.getString(R.string.import_replace_confirm_count, count)
    override val replaceConfirmCloud: String get() = res.getString(R.string.import_replace_confirm_cloud)
    override val bannerNothing: String get() = res.getString(R.string.import_banner_nothing)
    override fun bannerImported(count: Int): String = res.getQuantityString(R.plurals.import_banner_imported, count, count)
    override val warnLegacy: String get() = res.getString(R.string.import_warn_legacy)
    override val warnFutureFeatures: String get() = res.getString(R.string.import_warn_future_features)
    override val warnAttachments: String get() = res.getString(R.string.import_warn_attachments)
    override fun warnDifferentAccount(maskedEmail: String): String = res.getString(R.string.import_warn_different_account, maskedEmail)
    override fun warnDifferentCurrency(fileCurrency: String, currentCurrency: String): String =
        res.getString(R.string.import_warn_different_currency, fileCurrency, currentCurrency)
    override fun warnAmbiguousAccount(name: String): String = res.getString(R.string.import_warn_ambiguous_account, name)
    override fun warnOrphanTransfer(name: String): String = res.getString(R.string.import_warn_orphan_transfer, name)
    override fun warnSplitsSkipped(count: Int): String = res.getString(R.string.import_warning_splits_skipped, count)
    override fun warnSplitPaymentsSkipped(count: Int): String = res.getString(R.string.import_warning_split_payments_skipped, count)
    override fun warnSplitsRemoved(count: Int): String = res.getString(R.string.import_warning_splits_removed, count)
    override fun undoSplitsRemoved(count: Int): String = res.getString(R.string.import_undo_splits_removed, count)
    override fun undoSplitPaymentsRemoved(count: Int): String =
        res.getString(R.string.import_undo_split_payments_removed, count)
}

// MARK: - Messaggio d'errore per l'utente (§6.3: messaggio umano + dettagli senza dati personali)

data class ImportFailure(
    /** Frase già localizzata da mostrare all'utente. */
    val message: String,
    /** Codice tecnico copiabile: solo nomi di casi e conteggi, mai contenuti del file. */
    val code: String,
) {
    companion object {
        fun from(error: Throwable, strings: ImportStrings): ImportFailure = when (error) {
            is ImportReadError -> fromRead(error, strings)
            is ImportApplyError -> fromApply(error, strings)
            is ImportPlanError.ReplaceNotSupportedForCsv -> ImportFailure(
                message = strings.errCsvOnlyAdd,
                code = "IMP-PLAN-replaceNotSupportedForCSV",
            )
            is ImportFileAccessError -> ImportFailure(
                message = strings.errFileUnreadable,
                code = "IMP-FILE-unreadable",
            )
            else -> ImportFailure(
                message = strings.errGeneric,
                code = "IMP-OTHER-${error::class.simpleName ?: "Unknown"}",
            )
        }

        private fun fromRead(error: ImportReadError, strings: ImportStrings): ImportFailure = when (error) {
            is ImportReadError.FileTooLarge -> ImportFailure(
                message = strings.errFileTooLarge,
                code = "IMP-READ-fileTooLarge bytes=${error.bytes} limit=${error.limit}",
            )
            is ImportReadError.TooManyRows -> ImportFailure(
                message = strings.errTooManyRows,
                code = "IMP-READ-tooManyRows rows=${error.rows} limit=${error.limit}",
            )
            is ImportReadError.UnsupportedFutureVersion -> ImportFailure(
                message = strings.errFutureVersion,
                code = "IMP-READ-unsupportedFutureVersion version=${error.version}",
            )
            ImportReadError.EmptyFile -> ImportFailure(strings.errUnreadableFormat, "IMP-READ-emptyFile")
            ImportReadError.UnreadableEncoding -> ImportFailure(strings.errUnreadableEncoding, "IMP-READ-unreadableEncoding")
            ImportReadError.MalformedJson -> ImportFailure(strings.errUnreadableFormat, "IMP-READ-malformedJSON")
            ImportReadError.UnrecognizedFormat -> ImportFailure(strings.errUnreadableFormat, "IMP-READ-unrecognizedFormat")
        }

        private fun fromApply(error: ImportApplyError, strings: ImportStrings): ImportFailure {
            val (message, tag) = when (error) {
                ImportApplyError.DemoModeNotAllowed -> strings.errDemoMode to "demoModeNotAllowed"
                ImportApplyError.VolatileStoreNotAllowed -> strings.errVolatileStore to "volatileStoreNotAllowed"
                ImportApplyError.AdvancedProtectionLocked -> strings.errE2eLocked to "advancedProtectionLocked"
                ImportApplyError.AdvancedProtectionTransitionInProgress -> strings.errE2eTransition to "advancedProtectionTransitionInProgress"
                ImportApplyError.AccountClosing -> strings.errAccountClosing to "accountClosing"
                ImportApplyError.SyncInProgressTimeout -> strings.errSyncTimeout to "syncInProgressTimeout"
                ImportApplyError.OperationAlreadyInProgress -> strings.errAlreadyInProgress to "operationAlreadyInProgress"
                ImportApplyError.InsufficientDiskSpace -> strings.errInsufficientDisk to "insufficientDiskSpace"
                ImportApplyError.BackupWriteFailed -> strings.errBackupWrite to "backupWriteFailed"
                ImportApplyError.BackupMissing -> strings.errBackupMissing to "backupMissing"
                ImportApplyError.PersistenceFailed -> strings.errPersistence to "persistenceFailed"
                ImportApplyError.NoUndoAvailable -> strings.errNoUndo to "noUndoAvailable"
                ImportApplyError.UndoExpired -> strings.errUndoExpired to "undoExpired"
            }
            return ImportFailure(message = message, code = "IMP-APPLY-$tag")
        }
    }
}

// MARK: - Stato reattivo del flusso di import (§6.1–6.3, parità 1:1 con ImportFlowModel iOS)

sealed interface ImportFlowPhase {
    data object Idle : ImportFlowPhase
    data object Reading : ImportFlowPhase
    data object Preview : ImportFlowPhase
    data object Applying : ImportFlowPhase
    data object Undoing : ImportFlowPhase
    data class Failed(val failure: ImportFailure) : ImportFlowPhase
}

data class ImportFlowState(
    val phase: ImportFlowPhase = ImportFlowPhase.Idle,
    val fileName: String = "",
    val file: ImportFile? = null,
    val appSnapshot: ImportAppSnapshot? = null,
    val plan: ImportPlan? = null,
    val options: ImportOptions = ImportOptions(),
    val isPlanning: Boolean = false,
    /** Motivo per cui l'import non è disponibile (casi 21, 22), già localizzato. */
    val unavailableReason: String? = null,
    val activeJournal: ImportJournal? = null,
    /** Esito dell'ultima applicazione, per il banner (8 s) in Impostazioni. */
    val bannerResult: ImportApplyResult? = null,
    /** Dati per la conferma di Annulla (casi 25, 26). */
    val undoPreview: ImportUndoPreview? = null,
    /** Messaggio (successo o errore) mostrato nella sezione Dati dopo un Annulla. */
    val sectionMessage: String? = null,
    val sectionFailure: ImportFailure? = null,
    val isPreviewPresented: Boolean = false,
) {
    /** UI bloccata durante applicazione e annullamento (non annullabili). */
    val isBusy: Boolean get() = phase == ImportFlowPhase.Applying || phase == ImportFlowPhase.Undoing

    val isAppEmpty: Boolean get() = appSnapshot?.isEmpty ?: true

    val canChooseReplace: Boolean get() = file?.format != ImportFormat.CSV

    /** Numero mostrato nel pulsante «Importa N movimenti». */
    val transactionsToImportCount: Int
        get() = plan?.let { it.transactionsToCreate.size + it.transactionsToUpdate.size } ?: 0

    val canApply: Boolean
        get() = phase == ImportFlowPhase.Preview && !isPlanning && (plan?.hasAnyChanges == true)
}

class ImportFlowModel(
    private val applier: ImportApplier,
    private val scope: CoroutineScope,
    val strings: ImportStrings,
    private val userEmail: () -> String? = { null },
    private val currencyCode: () -> String = { "EUR" },
    private val now: () -> Instant = Instant::now,
    private val zone: () -> ZoneId = ZoneId::systemDefault,
    private val computeDispatcher: CoroutineDispatcher = Dispatchers.Default,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    private val logger = Logger.getLogger(ImportFlowModel::class.java.name)
    private val _state = MutableStateFlow(
        ImportFlowState(options = ImportLocalization.defaultOptions(ImportMode.ADD, strings.fallbackAccountName)),
    )
    val state: StateFlow<ImportFlowState> = _state.asStateFlow()

    private var loadJob: Job? = null
    private var planJob: Job? = null
    private var journalJob: Job? = null
    private val planGeneration = AtomicInteger(0)

    // MARK: Disponibilità e diario

    fun refresh() {
        val unavailable = try {
            applier.checkEligibility()
            null
        } catch (t: Throwable) {
            ImportFailure.from(t, strings).message
        }
        _state.update { it.copy(unavailableReason = unavailable) }
        // Vince sempre l'ultima lettura: una lettura vecchia non deve sovrascrivere il diario appena scritto
        // (Commissione S-71s giro 2, parità con iOS).
        journalJob?.cancel()
        journalJob = scope.launch {
            val journal = readActiveJournal()
            ensureActive()
            _state.update { it.copy(activeJournal = journal) }
        }
    }

    /** Errori di lettura → nessun diario; l'annullamento della coroutine invece si propaga. */
    private suspend fun readActiveJournal(): ImportJournal? = try {
        applier.activeJournal(now())
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        null
    }

    suspend fun refreshSync() {
        val unavailable = try {
            applier.checkEligibility()
            null
        } catch (t: Throwable) {
            ImportFailure.from(t, strings).message
        }
        journalJob?.cancel()
        journalJob = null
        val journal = readActiveJournal()
        _state.update { it.copy(unavailableReason = unavailable, activeJournal = journal) }
    }

    // MARK: Lettura e pianificazione (fuori dal main thread, annullabile — S-71d1)

    fun loadFromUri(context: Context, uri: Uri) {
        val appContext = context.applicationContext
        val name = resolveDisplayName(appContext, uri) ?: uri.lastPathSegment ?: "backup.json"
        startLoading(fileName = name) {
            readUriBounded(appContext, uri)
        }
    }

    fun load(data: ByteArray, fileName: String) {
        startLoading(fileName = fileName) { data }
    }

    fun load(fileName: String, readBytes: suspend () -> ByteArray) {
        startLoading(fileName = fileName, readBytes = readBytes)
    }

    /** Errore prima della lettura (es. selettore file fallito): mostrato nel foglio. */
    fun showFailure(error: Throwable) {
        if (_state.value.isBusy) return
        val failure = ImportFailure.from(error, strings)
        _state.update {
            resetPreviewFields(it).copy(
                phase = ImportFlowPhase.Failed(failure),
                isPreviewPresented = true,
            )
        }
    }

    fun cancel() {
        if (_state.value.isBusy) return
        loadJob?.cancel(); loadJob = null
        planJob?.cancel(); planJob = null
        _state.update { resetPreviewFields(it).copy(isPreviewPresented = false) }
    }

    private fun startLoading(fileName: String, readBytes: suspend () -> ByteArray) {
        if (_state.value.isBusy) return
        loadJob?.cancel()
        planJob?.cancel()
        val startOptions = ImportLocalization.defaultOptions(ImportMode.ADD, strings.fallbackAccountName)
        _state.update {
            resetPreviewFields(it).copy(
                fileName = fileName,
                options = startOptions,
                sectionMessage = null,
                sectionFailure = null,
                phase = ImportFlowPhase.Reading,
                isPreviewPresented = true,
            )
        }

        val email = userEmail()
        val currency = currencyCode()
        val currentZone = zone()
        loadJob = scope.launch {
            try {
                val raw = withContext(ioDispatcher) { readBytes() }
                coroutineContext.ensureActive()
                val parsed = withContext(computeDispatcher) {
                    coroutineContext.ensureActive()
                    ImportReader.read(raw, zone = currentZone)
                }
                coroutineContext.ensureActive()
                val snapshot = applier.snapshotApp(userEmail = email, currencyCode = currency)
                coroutineContext.ensureActive()
                val plan = withContext(computeDispatcher) {
                    coroutineContext.ensureActive()
                    ImportPlanner.plan(file = parsed, app = snapshot, options = startOptions, zone = currentZone)
                }
                coroutineContext.ensureActive()
                _state.update {
                    it.copy(
                        file = parsed,
                        appSnapshot = snapshot,
                        options = startOptions,
                        plan = plan,
                        phase = ImportFlowPhase.Preview,
                    )
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                val failure = ImportFailure.from(error, strings)
                logger.info("ImportFlow: lettura fallita (${failure.code})")
                _state.update { it.copy(phase = ImportFlowPhase.Failed(failure)) }
            }
        }
    }

    private fun resetPreviewFields(s: ImportFlowState): ImportFlowState = s.copy(
        file = null,
        appSnapshot = null,
        plan = null,
        isPlanning = false,
        options = ImportLocalization.defaultOptions(ImportMode.ADD, strings.fallbackAccountName),
        phase = ImportFlowPhase.Idle,
    )

    // MARK: Scelte nell'anteprima

    fun setMode(mode: ImportMode) {
        val current = _state.value
        if (mode == current.options.mode) return
        if (mode == ImportMode.REPLACE && !current.canChooseReplace) return
        _state.update { it.copy(options = it.options.copy(mode = mode)) }
        replan()
    }

    fun setImportPossibleDuplicates(value: Boolean) {
        if (value == _state.value.options.importPossibleDuplicates) return
        _state.update { it.copy(options = it.options.copy(importPossibleDuplicates = value)) }
        replan()
    }

    fun setAccountTarget(target: ImportAccountMappingTarget, fileAccountId: UUID) {
        _state.update {
            it.copy(
                options = it.options.copy(
                    accountMappingOverrides = it.options.accountMappingOverrides + (fileAccountId to target),
                ),
            )
        }
        replan()
    }

    fun setFallbackAccount(accountId: UUID) {
        if (accountId == _state.value.options.fallbackAccountId) return
        _state.update { it.copy(options = it.options.copy(fallbackAccountId = accountId)) }
        replan()
    }

    private fun replan() {
        val snapshotState = _state.value
        val file = snapshotState.file ?: return
        val appSnapshot = snapshotState.appSnapshot ?: return
        if (snapshotState.phase != ImportFlowPhase.Preview) return
        val generation = planGeneration.incrementAndGet()
        val currentOptions = snapshotState.options
        val currentZone = zone()
        _state.update { it.copy(isPlanning = true) }
        planJob?.cancel()
        planJob = scope.launch {
            try {
                val newPlan = withContext(computeDispatcher) {
                    coroutineContext.ensureActive()
                    ImportPlanner.plan(file = file, app = appSnapshot, options = currentOptions, zone = currentZone)
                }
                if (generation != planGeneration.get()) return@launch
                _state.update { it.copy(plan = newPlan, isPlanning = false) }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                if (generation != planGeneration.get()) return@launch
                val failure = ImportFailure.from(error, strings)
                _state.update { it.copy(isPlanning = false, phase = ImportFlowPhase.Failed(failure)) }
            }
        }
    }

    // MARK: Applicazione (non annullabile, UI bloccata)

    suspend fun apply() {
        val current = _state.value
        val plan = current.plan ?: return
        if (!current.canApply) return
        _state.update { it.copy(phase = ImportFlowPhase.Applying) }
        // Non annullabile: se la UI che l'ha lanciato sparisce a metà, Room, segni di sync, diario e stato finiscono insieme.
        withContext(NonCancellable) { applyNow(plan) }
    }

    private suspend fun applyNow(plan: ImportPlan) {
        try {
            val result = applier.apply(
                plan = plan,
                userEmail = userEmail(),
                currencyCode = currencyCode(),
                now = now(),
            )
            _state.update {
                resetPreviewFields(it).copy(
                    bannerResult = result,
                    isPreviewPresented = false,
                )
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Throwable) {
            val failure = ImportFailure.from(error, strings)
            logger.info("ImportFlow: applicazione fallita (${failure.code})")
            _state.update { it.copy(phase = ImportFlowPhase.Failed(failure)) }
        }
        refreshSync()
    }

    fun dismissBanner() {
        _state.update { it.copy(bannerResult = null) }
    }

    // MARK: Annulla (casi 25, 26)

    suspend fun prepareUndo() {
        if (_state.value.isBusy) return
        _state.update { it.copy(sectionMessage = null, sectionFailure = null) }
        try {
            val preview = applier.inspectUndo(now())
            if (preview != null) {
                _state.update { it.copy(undoPreview = preview) }
            } else {
                val failure = ImportFailure.from(ImportApplyError.NoUndoAvailable, strings)
                _state.update { it.copy(sectionFailure = failure) }
                refreshSync()
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Throwable) {
            _state.update { it.copy(sectionFailure = ImportFailure.from(error, strings)) }
        }
    }

    fun cancelUndo() {
        _state.update { it.copy(undoPreview = null) }
    }

    suspend fun confirmUndo() {
        if (_state.value.isBusy) return
        _state.update {
            it.copy(
                undoPreview = null,
                bannerResult = null,
                phase = ImportFlowPhase.Undoing,
            )
        }
        withContext(NonCancellable) { undoNow() }
    }

    private suspend fun undoNow() {
        try {
            applier.undoLastImport(
                userEmail = userEmail(),
                currencyCode = currencyCode(),
                now = now(),
                zone = zone(),
            )
            _state.update { it.copy(sectionMessage = strings.undoDone, phase = ImportFlowPhase.Idle) }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Throwable) {
            val failure = ImportFailure.from(error, strings)
            logger.info("ImportFlow: annullamento fallito (${failure.code})")
            _state.update { it.copy(sectionFailure = failure, phase = ImportFlowPhase.Idle) }
        }
        refreshSync()
    }

    // MARK: Lettura sicura da ContentResolver (§9: limite 50 MB prima di leggere tutto)

    private fun resolveDisplayName(context: Context, uri: Uri): String? = runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) cursor.getString(idx)?.takeIf { it.isNotBlank() } else null
            } else null
        }
    }.getOrNull()

    private suspend fun readUriBounded(context: Context, uri: Uri): ByteArray {
        coroutineContext.ensureActive()
        // §9: rifiuto immediato se il provider dichiara dimensione > 50 MB.
        val declaredSize = runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (idx >= 0 && !cursor.isNull(idx)) cursor.getLong(idx) else null
                } else null
            }
        }.getOrNull()
        if (declaredSize != null && declaredSize > ImportLimits.MAX_FILE_BYTES) {
            throw ImportReadError.FileTooLarge(
                bytes = declaredSize.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
                limit = ImportLimits.MAX_FILE_BYTES,
            )
        }

        val input = try {
            context.contentResolver.openInputStream(uri)
        } catch (_: SecurityException) {
            throw ImportFileAccessError.Unreadable
        } catch (_: IOException) {
            throw ImportFileAccessError.Unreadable
        } ?: throw ImportFileAccessError.Unreadable

        return try {
            input.use { stream ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    coroutineContext.ensureActive()
                    val read = stream.read(buf)
                    if (read <= 0) break
                    total += read
                    if (total > ImportLimits.MAX_FILE_BYTES) {
                        throw ImportReadError.FileTooLarge(total, ImportLimits.MAX_FILE_BYTES)
                    }
                    out.write(buf, 0, read)
                }
                out.toByteArray()
            }
        } catch (e: ImportReadError) {
            throw e
        } catch (e: CancellationException) {
            throw e
        } catch (_: IOException) {
            throw ImportFileAccessError.Unreadable
        }
    }

    companion object {
        /** Testo della conferma di Annulla con gli avvisi obbligatori (collaudo S-71c, casi 25–26). */
        fun undoConfirmationMessage(
            preview: ImportUndoPreview,
            strings: ImportStrings,
            zone: ZoneId = ZoneId.systemDefault(),
            locale: Locale = Locale.getDefault(),
        ): String {
            val date = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
                .withLocale(locale)
                .format(preview.journal.appliedAt.atZone(zone))
            val parts = mutableListOf<String>()
            when (preview.journal.mode) {
                ImportMode.ADD -> {
                    parts += strings.undoAddMsg(date)
                    if (preview.modifiedImportedTransactionsCount > 0) {
                        parts += strings.undoModifiedTx(preview.modifiedImportedTransactionsCount)
                    }
                    if (preview.removedSplitsCount > 0) {
                        parts += strings.undoSplitsRemoved(preview.removedSplitsCount)
                    }
                    if (preview.removedSplitPaymentsCount > 0) {
                        parts += strings.undoSplitPaymentsRemoved(preview.removedSplitPaymentsCount)
                    }
                    parts += strings.undoAddUnlinkedNote
                }
                ImportMode.REPLACE -> {
                    parts += strings.undoReplaceMsg(date)
                    parts += strings.undoReplaceLossNote
                }
            }
            return parts.joinToString("\n\n")
        }

        /** Testo della seconda conferma di «Sostituisci tutto» (§6.2). */
        fun replaceConfirmationMessage(plan: ImportPlan, strings: ImportStrings): String =
            strings.replaceConfirmCount(plan.totalToDelete) + "\n\n" + strings.replaceConfirmCloud

        /** Testo del banner di esito (§6.3). */
        fun bannerText(result: ImportApplyResult, strings: ImportStrings): String {
            if (!result.counts.hasAnyChanges) return strings.bannerNothing
            val movements = result.counts.created.transactions + result.counts.updated.transactions
            return strings.bannerImported(movements)
        }

        /** Testo di un avviso dell'anteprima. */
        fun warningText(warning: ImportWarning, strings: ImportStrings): String = when (warning) {
            ImportWarning.LegacyFormatIncomplete -> strings.warnLegacy
            is ImportWarning.UnknownFutureFeaturesPresent -> strings.warnFutureFeatures
            ImportWarning.AttachmentsNotIncluded -> strings.warnAttachments
            is ImportWarning.DifferentAccount -> strings.warnDifferentAccount(maskedEmail(warning.fileEmail))
            is ImportWarning.DifferentCurrency -> strings.warnDifferentCurrency(warning.fileCurrency, warning.currentCurrency)
            is ImportWarning.AmbiguousAccountName -> strings.warnAmbiguousAccount(warning.name)
            is ImportWarning.OrphanTransferLeg -> strings.warnOrphanTransfer(warning.name)
            is ImportWarning.SplitsSkipped -> strings.warnSplitsSkipped(warning.count)
            is ImportWarning.SplitPaymentsSkipped -> strings.warnSplitPaymentsSkipped(warning.count)
            is ImportWarning.SplitsWillBeRemoved -> strings.warnSplitsRemoved(warning.count)
        }

        /** «mario@x.it» → «m…@…»: nessun dato personale completo a schermo. */
        fun maskedEmail(email: String): String {
            if (email.isEmpty() || !email.contains("@")) return "…"
            return "${email.first()}…@…"
        }
    }
}
