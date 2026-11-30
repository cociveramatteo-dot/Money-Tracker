package com.bucktrail.android.ui

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.importer.ImportApplier
import com.bucktrail.android.data.importer.ImportApplyError
import com.bucktrail.android.data.importer.ImportBackupStorage
import com.bucktrail.android.data.importer.ImportDatabaseStore
import com.bucktrail.android.data.importer.ImportRawStoreSnapshot
import com.bucktrail.android.data.importer.ImportStoreSession
import com.bucktrail.android.data.importer.ImportSyncCoordinator
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportPlanError
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneOffset
import java.util.Locale
import java.util.UUID
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Test unitari di [ImportFlowModel] (S-71f): stati, errori, Annulla (anche scaduto dopo 7 giorni),
 * cancellazione lettura, switch Aggiungi/Sostituisci, messaggi e copertura delle 71 stringhe + 3 plurali in 7 lingue.
 */
class ImportFlowModelTest {
    private lateinit var tempDir: File
    private lateinit var store: InMemoryImportStore
    private lateinit var storage: ImportBackupStorage
    private lateinit var scope: CoroutineScope

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("bucktrail-import-flow-test").toFile()
        store = InMemoryImportStore()
        storage = ImportBackupStorage(File(tempDir, "import"))
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
    }

    @After
    fun tearDown() {
        scope.cancel()
        tempDir.deleteRecursively()
    }

    private fun makeModel(
        eligibilityError: ImportApplyError? = null,
        clock: () -> Instant = { Instant.parse("2026-11-29T10:00:00Z") },
    ): ImportFlowModel {
        val coord = object : ImportSyncCoordinator {
            override fun checkEligibility() {
                if (eligibilityError != null) throw eligibilityError
            }
            override val isSyncInProgress: Boolean = false
            override fun pauseSync() = checkEligibility()
            override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
        }
        val applier = ImportApplier(
            store = store,
            storage = storage,
            syncCoordinator = coord,
            computeDispatcher = Dispatchers.Unconfined,
            ioDispatcher = Dispatchers.Unconfined,
        )
        return ImportFlowModel(
            applier = applier,
            scope = scope,
            strings = TestItalianImportStrings,
            userEmail = { "utente@example.test" },
            currencyCode = { "EUR" },
            now = clock,
            zone = { ZoneOffset.UTC },
            computeDispatcher = Dispatchers.Unconfined,
            ioDispatcher = Dispatchers.Unconfined,
        )
    }

    @Test
    fun loadValidFileTransitionsToPreviewAndAppliesWithBannerAndActiveJournal() = runBlocking {
        val model = makeModel()
        val fixture = readFixture("backup-v2-full.json")

        model.load(fixture, "backup.json")
        val s = model.state.value
        assertTrue(s.isPreviewPresented)
        assertEquals(ImportFlowPhase.Preview, s.phase)
        assertEquals("backup.json", s.fileName)
        assertTrue(s.canApply)
        assertEquals(1, s.transactionsToImportCount)

        model.apply()
        val after = model.state.value
        assertFalse(after.isPreviewPresented)
        assertEquals(ImportFlowPhase.Idle, after.phase)
        assertNotNull(after.bannerResult)
        assertNotNull(after.activeJournal)
        assertEquals("Importato 1 movimento", ImportFlowModel.bannerText(after.bannerResult!!, TestItalianImportStrings))

        model.dismissBanner()
        assertNull(model.state.value.bannerResult)
        assertNotNull(model.state.value.activeJournal)
    }

    /** Collaudo S-71e2/S-71f: se la UI che ha lanciato l'applicazione sparisce dopo il commit, l'import finisce comunque. */
    @Test
    fun applyCancelledByCallerAfterCommitStillCompletesAndDoesNotStayApplying() = runBlocking {
        val committed = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val gatedStore = object : ImportDatabaseStore {
            override suspend fun readSnapshot() = store.readSnapshot()
            override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
                val result = store.runInTransaction(block)
                committed.complete(Unit)
                release.await()
                return result
            }
        }
        val applier = ImportApplier(
            store = gatedStore,
            storage = storage,
            syncCoordinator = NoopSyncCoordinator,
            computeDispatcher = Dispatchers.Unconfined,
            ioDispatcher = Dispatchers.Unconfined,
        )
        val model = ImportFlowModel(
            applier = applier,
            scope = scope,
            strings = TestItalianImportStrings,
            userEmail = { "utente@example.test" },
            currencyCode = { "EUR" },
            now = { Instant.parse("2026-11-29T10:00:00Z") },
            zone = { ZoneOffset.UTC },
            computeDispatcher = Dispatchers.Unconfined,
            ioDispatcher = Dispatchers.Unconfined,
        )
        model.load(readFixture("backup-v2-full.json"), "backup.json")
        assertTrue(model.state.value.canApply)

        val uiScope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        uiScope.launch { model.apply() }
        committed.await()
        uiScope.cancel()
        release.complete(Unit)

        val after = model.state.value
        assertEquals(ImportFlowPhase.Idle, after.phase)
        assertNotNull(after.bannerResult)
        assertNotNull(after.activeJournal)
    }

    @Test
    fun loadInvalidFileTransitionsToFailedWithHumanMessageAndSafeCode() = runBlocking {
        val model = makeModel()
        model.load("{non-valido".toByteArray(), "rotto.json")

        val s = model.state.value
        assertTrue(s.isPreviewPresented)
        val phase = s.phase as ImportFlowPhase.Failed
        assertEquals(TestItalianImportStrings.errUnreadableFormat, phase.failure.message)
        assertEquals("IMP-READ-malformedJSON", phase.failure.code)
        assertFalse(phase.failure.code.contains("non-valido"))

        model.cancel()
        assertFalse(model.state.value.isPreviewPresented)
        assertEquals(ImportFlowPhase.Idle, model.state.value.phase)
    }

    @Test
    fun cancelDuringReadingCancelsTaskAndResetsState() = runBlocking {
        val gate = CompletableDeferred<ByteArray>()
        val model = makeModel()
        val asyncScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        try {
            val asyncModel = ImportFlowModel(
                applier = ImportApplier(store, storage, NoopSyncCoordinator),
                scope = asyncScope,
                strings = TestItalianImportStrings,
                zone = { ZoneOffset.UTC },
            )
            asyncModel.load("lento.json") { gate.await() }
            assertEquals(ImportFlowPhase.Reading, asyncModel.state.value.phase)
            assertTrue(asyncModel.state.value.isPreviewPresented)

            asyncModel.cancel()
            gate.complete(readFixture("backup-v2-full.json"))
            delay(40)
            assertEquals(ImportFlowPhase.Idle, asyncModel.state.value.phase)
            assertFalse(asyncModel.state.value.isPreviewPresented)
            assertNull(asyncModel.state.value.plan)
        } finally {
            asyncScope.cancel()
        }
        assertEquals(ImportFlowPhase.Idle, model.state.value.phase)
    }

    @Test
    fun modeSwitchBetweenAddAndReplaceAndCsvBlocksReplace() = runBlocking {
        val existingAcc = AccountEntity("10000000-0000-4000-8000-000000000001", "Esistente", "Conto Bancario", 10_00, "000000", 1_700_000_000_000)
        store.accounts += existingAcc

        val model = makeModel()
        model.load(readFixture("backup-v2-full.json"), "backup.json")
        assertFalse(model.state.value.isAppEmpty)
        assertTrue(model.state.value.canChooseReplace)
        assertEquals(ImportMode.ADD, model.state.value.plan!!.mode)
        assertEquals(0, model.state.value.plan!!.totalToDelete)

        model.setMode(ImportMode.REPLACE)
        assertEquals(ImportMode.REPLACE, model.state.value.plan!!.mode)
        assertEquals(1, model.state.value.plan!!.accountsToDelete.size)
        val replaceMsg = ImportFlowModel.replaceConfirmationMessage(model.state.value.plan!!, TestItalianImportStrings)
        assertTrue(replaceMsg.contains("1"))
        assertTrue(replaceMsg.contains("cloud"))

        // CSV non consente Sostituisci
        model.load(readFixture("csv-it.csv"), "movimenti.csv")
        assertFalse(model.state.value.canChooseReplace)
        model.setMode(ImportMode.REPLACE)
        assertEquals(ImportMode.ADD, model.state.value.options.mode)
    }

    @Test
    fun undoAddAndUndoExpiredAfterSevenDays() = runBlocking {
        var currentNow = Instant.parse("2026-11-01T10:00:00Z")
        val model = makeModel(clock = { currentNow })

        model.load(readFixture("backup-v2-full.json"), "backup.json")
        model.apply()
        assertEquals(1, store.transactions.size)

        // Prepara e conferma Annulla dentro i 7 giorni
        model.prepareUndo()
        val preview = model.state.value.undoPreview
        assertNotNull(preview)
        val confirmText = ImportFlowModel.undoConfirmationMessage(preview!!, TestItalianImportStrings, ZoneOffset.UTC, Locale.ITALY)
        assertTrue(confirmText.contains(TestItalianImportStrings.undoAddUnlinkedNote))

        model.confirmUndo()
        assertEquals(TestItalianImportStrings.undoDone, model.state.value.sectionMessage)
        assertNull(model.state.value.activeJournal)
        assertTrue(store.transactions.isEmpty())

        // Reimporta e avanza oltre 7 giorni -> Annulla scaduto
        model.load(readFixture("backup-v2-full.json"), "backup.json")
        model.apply()
        currentNow = currentNow.plusSeconds(7L * 86_400L + 60L)
        model.prepareUndo()
        assertNull(model.state.value.undoPreview)
        assertEquals("IMP-APPLY-noUndoAvailable", model.state.value.sectionFailure?.code)
        assertNull(model.state.value.activeJournal)
    }

    @Test
    fun refreshReportsUnavailableReasonInDemoOrLockedE2E() = runBlocking {
        val demoModel = makeModel(eligibilityError = ImportApplyError.DemoModeNotAllowed)
        demoModel.refreshSync()
        assertEquals(TestItalianImportStrings.errDemoMode, demoModel.state.value.unavailableReason)

        val lockedModel = makeModel(eligibilityError = ImportApplyError.AdvancedProtectionLocked)
        lockedModel.refreshSync()
        assertEquals(TestItalianImportStrings.errE2eLocked, lockedModel.state.value.unavailableReason)
    }

    @Test
    fun allErrorMappingsAndWarningsAndMaskedEmail() {
        val errors: List<Throwable> = listOf(
            ImportReadError.FileTooLarge(60_000_000, 50_000_000),
            ImportReadError.TooManyRows(60_000, 50_000),
            ImportReadError.UnsupportedFutureVersion(3),
            ImportReadError.EmptyFile,
            ImportReadError.UnreadableEncoding,
            ImportReadError.MalformedJson,
            ImportReadError.UnrecognizedFormat,
            ImportPlanError.ReplaceNotSupportedForCsv,
            ImportFileAccessError.Unreadable,
            ImportApplyError.DemoModeNotAllowed,
            ImportApplyError.VolatileStoreNotAllowed,
            ImportApplyError.AdvancedProtectionLocked,
            ImportApplyError.AdvancedProtectionTransitionInProgress,
            ImportApplyError.AccountClosing,
            ImportApplyError.SyncInProgressTimeout,
            ImportApplyError.OperationAlreadyInProgress,
            ImportApplyError.InsufficientDiskSpace,
            ImportApplyError.BackupWriteFailed,
            ImportApplyError.BackupMissing,
            ImportApplyError.PersistenceFailed,
            ImportApplyError.NoUndoAvailable,
            ImportApplyError.UndoExpired,
            IllegalStateException("boom"),
        )
        for (err in errors) {
            val f = ImportFailure.from(err, TestItalianImportStrings)
            assertTrue("messaggio vuoto per $err", f.message.isNotBlank())
            assertTrue("codice deve iniziare con IMP- per $err", f.code.startsWith("IMP-"))
        }

        assertEquals("m…@…", ImportFlowModel.maskedEmail("mario@example.com"))
        assertEquals("…", ImportFlowModel.maskedEmail("invalid"))
        assertTrue(
            ImportFlowModel.warningText(ImportWarning.DifferentAccount("mario@example.com", "a@b.it"), TestItalianImportStrings)
                .contains("m…@…"),
        )
        assertTrue(
            ImportFlowModel.warningText(ImportWarning.DifferentCurrency("USD", "EUR"), TestItalianImportStrings)
                .contains("USD"),
        )
    }

    @Test
    fun all71ImportStringsAnd3PluralsExistInAllSevenLanguages() {
        val expectedStrings = listOf(
            "import_err_csv_only_add", "import_err_file_unreadable", "import_err_generic",
            "import_err_file_too_large", "import_err_too_many_rows", "import_err_future_version",
            "import_err_unreadable_format", "import_err_demo_mode", "import_err_volatile_store",
            "import_err_e2e_locked", "import_err_e2e_transition", "import_err_account_closing",
            "import_err_sync_timeout", "import_err_already_in_progress", "import_err_insufficient_disk",
            "import_err_backup_write", "import_err_backup_missing", "import_err_persistence",
            "import_err_no_undo", "import_err_undo_expired", "import_undo_done",
            "import_undo_add_msg", "import_undo_add_unlinked_note", "import_undo_replace_msg",
            "import_undo_replace_loss_note", "import_replace_confirm_count", "import_replace_confirm_cloud",
            "import_banner_nothing", "import_warn_legacy", "import_warn_future_features",
            "import_warn_attachments", "import_warn_different_account", "import_warn_different_currency",
            "import_warn_ambiguous_account", "import_warn_orphan_transfer", "import_section_desc",
            "import_btn_pick", "import_undo_last_row", "import_undoing",
            "import_undo_dialog_title", "import_undo_dialog_confirm", "import_back",
            "import_section_title", "import_sheet_title", "import_replace_dialog_title",
            "import_mode_replace", "import_reading", "import_applying", "import_dont_close",
            "import_format_v2", "import_format_v1", "import_format_csv", "import_what_to_do",
            "import_mode_add", "import_mode_replace_sub", "import_incoming", "import_skipped",
            "import_already_present", "import_possible_duplicates", "import_toggle_duplicates",
            "import_invalid_rows", "import_details", "import_nothing_to_import", "import_cta_generic",
            "import_create_new_account", "import_no_account_tx", "import_will_delete",
            "import_view_deletions", "import_no_new_data", "import_copied", "import_copy_details",
        )
        val expectedPlurals = listOf("import_cta_transactions", "import_banner_imported", "import_undo_modified_tx")
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")

        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val dbf = DocumentBuilderFactory.newInstance()
        for (folder in folders) {
            val xml = File(resDir, "$folder/strings.xml")
            val doc = dbf.newDocumentBuilder().parse(xml)
            val strMap = HashMap<String, String>()
            val strNodes = doc.getElementsByTagName("string")
            for (i in 0 until strNodes.length) {
                val n = strNodes.item(i)
                val name = n.attributes?.getNamedItem("name")?.nodeValue ?: continue
                strMap[name] = n.textContent
            }
            for (key in expectedStrings) {
                assertTrue("Manca stringa $key in $folder", !strMap[key].isNullOrBlank())
            }
            val plNames = HashSet<String>()
            val plNodes = doc.getElementsByTagName("plurals")
            for (i in 0 until plNodes.length) {
                plNodes.item(i).attributes?.getNamedItem("name")?.nodeValue?.let(plNames::add)
            }
            for (pk in expectedPlurals) {
                assertTrue("Manca plurale $pk in $folder", pk in plNames)
            }
        }
    }

    // ---- Helpers ----

    private fun readFixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")).use { it.readBytes() }

    private object NoopSyncCoordinator : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    private class InMemoryImportStore : ImportDatabaseStore {
        val accounts = mutableListOf<AccountEntity>()
        val categories = mutableListOf<CategoryEntity>()
        val transactions = mutableListOf<TransactionEntity>()
        val rules = mutableListOf<RecurringRuleEntity>()
        val budgets = mutableListOf<BudgetEntity>()
        val goals = mutableListOf<GoalEntity>()

        override suspend fun readSnapshot(): ImportRawStoreSnapshot = ImportRawStoreSnapshot(
            accounts.toList(), categories.toList(), transactions.toList(), rules.toList(), budgets.toList(), goals.toList(),
        )

        override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
            val backup = readSnapshot()
            return try {
                block(object : ImportStoreSession {
                    override suspend fun readSnapshot() = this@InMemoryImportStore.readSnapshot()
                    override suspend fun upsertAccounts(accounts: List<AccountEntity>) = merge(this@InMemoryImportStore.accounts, accounts) { it.id }
                    override suspend fun upsertCategories(categories: List<CategoryEntity>) = merge(this@InMemoryImportStore.categories, categories) { it.id }
                    override suspend fun upsertRules(rules: List<RecurringRuleEntity>) = merge(this@InMemoryImportStore.rules, rules) { it.id }
                    override suspend fun upsertTransactions(transactions: List<TransactionEntity>) = merge(this@InMemoryImportStore.transactions, transactions) { it.id }
                    override suspend fun upsertBudgets(budgets: List<BudgetEntity>) = merge(this@InMemoryImportStore.budgets, budgets) { it.id }
                    override suspend fun upsertGoals(goals: List<GoalEntity>) = merge(this@InMemoryImportStore.goals, goals) { it.id }
                    override suspend fun deleteTransactions(ids: List<String>) { transactions.removeAll { it.id in ids } }
                    override suspend fun deleteBudgets(ids: List<String>) { budgets.removeAll { it.id in ids } }
                    override suspend fun deleteGoals(ids: List<String>) { goals.removeAll { it.id in ids } }
                    override suspend fun deleteRules(ids: List<String>) { rules.removeAll { it.id in ids } }
                    override suspend fun deleteCategories(ids: List<String>) { categories.removeAll { it.id in ids } }
                    override suspend fun deleteAccounts(ids: List<String>) { accounts.removeAll { it.id in ids } }
                    override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
                        val set = accountIds.toSet()
                        transactions.replaceAll { if (it.accountId in set) it.copy(accountId = null) else it }
                    }
                    override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
                        val set = accountIds.toSet()
                        budgets.replaceAll { if (it.accountId in set) it.copy(accountId = null) else it }
                    }
                })
            } catch (t: Throwable) {
                accounts.apply { clear(); addAll(backup.accounts) }
                categories.apply { clear(); addAll(backup.categories) }
                transactions.apply { clear(); addAll(backup.transactions) }
                rules.apply { clear(); addAll(backup.recurringRules) }
                budgets.apply { clear(); addAll(backup.budgets) }
                goals.apply { clear(); addAll(backup.goals) }
                throw t
            }
        }

        private fun <T> merge(target: MutableList<T>, items: List<T>, id: (T) -> String) {
            for (item in items) {
                val key = id(item)
                val idx = target.indexOfFirst { id(it) == key }
                if (idx >= 0) target[idx] = item else target.add(item)
            }
        }
    }

    private object TestItalianImportStrings : ImportStrings {
        override val fallbackAccountName = "Importato"
        override val errCsvOnlyAdd = "Con un file CSV puoi solo aggiungere ai dati esistenti."
        override val errFileUnreadable = "Non è stato possibile aprire il file."
        override val errGeneric = "Qualcosa è andato storto. Nulla è cambiato."
        override val errFileTooLarge = "Il file è troppo grande (massimo 50 MB)."
        override val errTooManyRows = "Il file ha troppe righe (massimo 50.000)."
        override val errFutureVersion = "Il file viene da una versione più recente dell'app: aggiorna l'app e riprova."
        override val errUnreadableFormat = "File non leggibile: serve un backup JSON o un CSV esportato da quest'app. Nulla è cambiato."
        override val errDemoMode = "Importazione non disponibile in modalità demo."
        override val errVolatileStore = "Importazione non disponibile: l'archivio dei dati non si è aperto correttamente. Riavvia l'app."
        override val errE2eLocked = "Importazione non disponibile: prima sblocca la Protezione avanzata."
        override val errE2eTransition = "Importazione non disponibile mentre la Protezione avanzata si attiva o si disattiva. Riprova al termine."
        override val errAccountClosing = "Importazione non disponibile durante la chiusura dell'account."
        override val errSyncTimeout = "Sincronizzazione in corso. Riprova tra poco."
        override val errAlreadyInProgress = "C'è già un'importazione in corso."
        override val errInsufficientDisk = "Serve spazio per la copia di sicurezza: libera spazio sul telefono e riprova."
        override val errBackupWrite = "Non è stato possibile creare la copia di sicurezza. Nulla è cambiato."
        override val errBackupMissing = "La copia di sicurezza non è più disponibile: impossibile annullare."
        override val errPersistence = "Salvataggio non riuscito. Nulla è cambiato."
        override val errNoUndo = "Nessuna importazione recente da annullare."
        override val errUndoExpired = "Sono passati più di 7 giorni: l'importazione non si può più annullare."
        override val undoDone = "Importazione annullata."
        override fun undoAddMsg(date: String) = "Verranno eliminati i dati aggiunti con l'importazione del $date."
        override fun undoModifiedTx(count: Int) =
            if (count == 1) "1 movimento importato è stato modificato: verrà eliminato comunque."
            else "$count movimenti importati sono stati modificati: verranno eliminati comunque."
        override val undoAddUnlinkedNote = "I movimenti creati dopo su un conto importato resteranno senza conto."
        override fun undoReplaceMsg(date: String) = "I dati torneranno com'erano prima dell'importazione del $date."
        override val undoReplaceLossNote = "Tutto ciò che hai creato o modificato dopo l'importazione andrà perso. Prima facciamo una copia di sicurezza automatica."
        override fun replaceConfirmCount(count: Int) = "Elementi che verranno eliminati: $count. Prima facciamo una copia di sicurezza."
        override val replaceConfirmCloud = "La sostituzione vale anche sul cloud e sugli altri dispositivi."
        override val bannerNothing = "Niente da importare: era già tutto presente."
        override fun bannerImported(count: Int) = if (count == 1) "Importato 1 movimento" else "Importati $count movimenti"
        override val warnLegacy = "File di una versione precedente."
        override val warnFutureFeatures = "Alcuni dati di funzioni più nuove non verranno importati."
        override val warnAttachments = "Gli allegati non sono nel file."
        override fun warnDifferentAccount(maskedEmail: String) = "Il file viene da un altro account ($maskedEmail)."
        override fun warnDifferentCurrency(fileCurrency: String, currentCurrency: String) =
            "File in $fileCurrency, l'app usa $currentCurrency: nessuna conversione."
        override fun warnAmbiguousAccount(name: String) = "Più conti si chiamano «$name»: i movimenti vanno al primo."
        override fun warnOrphanTransfer(name: String) = "Trasferimento «$name» incompleto: importato come movimento singolo."
        override fun warnSplitsSkipped(count: Int) = "Spese divise non importate: $count. La spesa non c'è, è già divisa o è collegata a un'altra spesa."
        override fun warnSplitPaymentsSkipped(count: Int) = "Incassi non importati: $count. Manca la spesa divisa o il movimento del rimborso."
        override fun warnSplitsRemoved(count: Int) = "Spese divise che verranno rimosse: $count. Non sono nel file."
        override fun undoSplitsRemoved(count: Int) = "Spese divise che verranno rimosse: $count."
        override fun undoSplitPaymentsRemoved(count: Int) = "Incassi delle spese divise che verranno rimossi: $count."
    }
}
