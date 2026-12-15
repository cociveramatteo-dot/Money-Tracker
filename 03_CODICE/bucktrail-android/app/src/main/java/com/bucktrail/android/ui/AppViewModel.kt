package com.bucktrail.android.ui

import android.app.Application
import androidx.room.withTransaction
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankNotificationConnection
import com.bucktrail.android.banknotif.activeAccountLinks
import com.bucktrail.android.banknotif.BankAccountLink
import com.bucktrail.android.banknotif.BankAccountMatchState
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankTransferConversionUndoToken
import com.bucktrail.android.banknotif.BankTransferDraft
import com.bucktrail.android.banknotif.BankTransferPair
import com.bucktrail.android.banknotif.BankTransferPairing
import com.bucktrail.android.banknotif.BankTransferPairingResult
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.domain.AccountEditing
import com.bucktrail.android.data.RecurringOps
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.RecurrenceCalculator
import com.bucktrail.android.R
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.toData
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.CsvExport
import com.bucktrail.android.domain.NotificationRules
import com.bucktrail.android.domain.PdfReport
import com.bucktrail.android.domain.Statistics
import com.bucktrail.android.export.PdfRenderer
import com.bucktrail.android.export.ShareFiles
import java.time.YearMonth
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import com.bucktrail.android.domain.HomeAccountOrder
import kotlinx.coroutines.flow.MutableStateFlow
import com.bucktrail.android.data.AppPrefs
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.PrefsState
import com.bucktrail.android.data.Repository
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Categories
import com.bucktrail.android.domain.KeywordCategoryClassifier
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitResult
import com.bucktrail.android.ui.forms.SplitSaveAction
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive

data class AppData(val ledger: LedgerState = LedgerState(), val prefs: PrefsState = PrefsState(), val loaded: Boolean = false) {
    val splitIndex by lazy(LazyThreadSafetyMode.NONE) { ledger.splitIndex(prefs.currencyCode) }
}

class AppViewModel(app: Application) : AndroidViewModel(app) {
    private val application = app as BucktrailApplication
    private val repository: Repository = application.repository
    val prefs: AppPrefs = application.prefs

    val data: StateFlow<AppData> = combine(repository.state, prefs.state) { l, p -> AppData(l, p, true) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), AppData())

    private val scheduler get() = application.notifications
    private val splitReminders get() = application.splitReminders

    init {
        application.startAudit()
        viewModelScope.launch { application.prepareData() }
        application.startSync()
        application.startWidgetUpdates()
        // dopo un pull le serie del mese si materializzano (coda unica iOS: login -> foreground -> cambio data)
        if (application.syncConfigured) viewModelScope.launch {
            application.syncService.pulled.collect { kotlinx.coroutines.delay(500); materializeDue() }
        }
        viewModelScope.launch {
            application.importRecurrencesReplay.collect { materializeDue() }
        }
    }

    // ---- Account e sync (B9) ----
    val syncConfigured: Boolean get() = application.syncConfigured
    val entitlements get() = application.entitlements
    val fullAccessGate get() = application.fullAccessGate
    val bankInboxStore get() = application.bankInboxStore
    private val auth get() = application.auth
    private val sync get() = application.syncService
    internal val protectionSync get() = if (com.bucktrail.android.BuildConfig.E2E_ENABLED) sync else null
    val session: StateFlow<com.bucktrail.android.sync.Session?> get() = auth.session
    val syncStatus: StateFlow<com.bucktrail.android.sync.SyncStatus> get() = sync.status
    val needsSyncDecision: StateFlow<Boolean> get() = sync.needsDecision
    val syncDeleteConfirmation: StateFlow<com.bucktrail.android.sync.PushResult.NeedsConfirmation?> get() = sync.deleteConfirmation

    /** `null` = accesso riuscito (la sessione apre il primo sync da sola); altrimenti il messaggio da mostrare. */
    suspend fun signIn(email: String, password: String): com.bucktrail.android.sync.AuthMessage? =
        try {
            auth.signIn(email, password)
            application.lastLoginMethodStore.set(com.bucktrail.android.auth.LoginMethod.EMAIL)
            null
        } catch (e: Exception) { com.bucktrail.android.sync.AuthErrors.login(e) }

    suspend fun signInWithGoogle(activity: android.app.Activity?): com.bucktrail.android.sync.AuthMessage? =
        application.socialAuth.signInWithGoogle(activity)

    /** Apre il browser per «Continua con Apple». `null` = aperto; il resto arriva da `MainActivity` al ritorno. */
    fun startAppleSignIn(activity: android.app.Activity?): com.bucktrail.android.sync.AuthMessage? {
        if (activity == null || !application.syncConfigured || !com.bucktrail.android.BuildConfig.SOCIAL_LOGIN_ENABLED) {
            return com.bucktrail.android.sync.AuthMessage.ProviderDisabled
        }
        return try {
            val url = com.bucktrail.android.auth.SocialSignInCoordinator.appleAuthorizeUrl(com.bucktrail.android.BuildConfig.SUPABASE_URL)
            activity.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url)))
            null
        } catch (e: Exception) { com.bucktrail.android.sync.AuthMessage.ProviderDisabled }
    }

    fun lastLoginMethod(): com.bucktrail.android.auth.LoginMethod? = application.lastLoginMethodStore.get()

    suspend fun signUp(email: String, password: String): Pair<com.bucktrail.android.sync.SignUpResult?, com.bucktrail.android.sync.AuthMessage?> =
        try {
            val res = auth.signUp(email, password)
            if (res == com.bucktrail.android.sync.SignUpResult.SignedIn) {
                application.lastLoginMethodStore.set(com.bucktrail.android.auth.LoginMethod.EMAIL)
            }
            res to null
        } catch (e: Exception) { null to com.bucktrail.android.sync.AuthErrors.signUp(e) }

    /** L'esito non mostra mai errori (come iOS: `try?`). */
    suspend fun resetPassword(email: String) { runCatching { auth.resetPassword(email) } }

    /** `null` = password cambiata; altrimenti il motivo da mostrare. */
    suspend fun changePassword(current: String, new: String): com.bucktrail.android.auth.PasswordChangeFailure? =
        try { auth.changePassword(current, new); null }
        catch (e: com.bucktrail.android.sync.PasswordChangeException) { e.failure }
        catch (e: kotlinx.coroutines.CancellationException) { throw e }
        catch (e: Exception) { com.bucktrail.android.auth.PasswordChangeFailure.Generic }

    fun signOut() = viewModelScope.launch {
        // Un errore durante la pulizia locale non deve far crashare l'app al logout.
        try { sync.signOutAndClear() }
        catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
        catch (e: Exception) { android.util.Log.w("Bucktrail", "Pulizia al logout incompleta", e) }
        finally {
            runCatching { application.auditLog.clearAll() }
            runCatching { application.socialAuth.onSignOut() }
            runCatching { entitlements.clearServerGrantCache() }
            runCatching { application.bankInboxStore.clearAllForAccount(null, deleteMemory = false) }
        }
    }

    suspend fun deleteAccount(): Pair<String?, Boolean> {
        val hadApple = auth.session.value?.hasAppleIdentity == true
        val memoryOwner = application.bankMemoryIdentity().copy(demo = false)
        return try {
            sync.deleteAccountAndClear()
            application.auditLog.clearAll()
            runCatching { application.bankInboxStore.clearAllForAccount(memoryOwner, deleteMemory = true) }
            runCatching { application.socialAuth.onAccountDeleted() }
            null to hadApple
        } catch (e: Exception) {
            (e.message ?: e.toString()) to false
        }
    }
    fun resolveSyncDeleteConfirmation(delete: Boolean) = viewModelScope.launch { sync.resolveDeleteConfirmation(delete) }
    fun resolveSyncDecision(useCloud: Boolean) = viewModelScope.launch { sync.resolveDecision(useCloud) }
    suspend fun refresh() = sync.manualRefresh()

    /** Categoria suggerita per il nome (classificatore on-device); `Altro` se nulla combacia. */
    suspend fun classify(name: String): String = com.bucktrail.android.data.ClassifierProvider.classify(application, name)

    internal suspend fun rememberedCategory(
        name: String, direction: String, categories: List<com.bucktrail.android.data.CategoryEntity>,
    ): com.bucktrail.android.data.CategoryEntity? {
        val identity = application.bankMemoryIdentity()
        if (!application.canIndexBankMemory(identity)) return null
        return bankInboxStore.suggestedCategory(name, direction, categories, identity)
    }

    internal suspend fun rememberedAccount(
        name: String, direction: String, activeAccountIds: Set<String>,
    ): String? {
        val identity = application.bankMemoryIdentity()
        if (!application.canIndexBankMemory(identity)) return null
        return bankInboxStore.suggestedAccount(name, direction, activeAccountIds, identity)
    }

    internal suspend fun rememberedAmountCents(
        name: String, direction: String,
    ): Long? {
        val identity = application.bankMemoryIdentity()
        if (!application.canIndexBankMemory(identity)) return null
        return bankInboxStore.suggestedRecurringAmountCents(name, direction, minCount = 2, expected = identity)
    }


    /** Ultima eliminazione, in attesa di «Annulla» (barra temporanea): movimenti oppure una serie (con la sua `restore`). */
    data class UndoState(
        val transactions: List<TransactionEntity>, val key: Long = System.nanoTime(),
        val series: Boolean = false, val restore: (suspend () -> Unit)? = null,
    )
    val undo = MutableStateFlow<UndoState?>(null)

    private val zone get() = ZoneId.systemDefault()
    private fun accountIds() = data.value.ledger.accounts.map { it.id }.toSet()

    /**
     * Salva il movimento (false = errore: il form resta aperto). Nuovo + `frequency`: crea la serie (regola + prima copia + copie del mese).
     * Modifica di una copia di serie: riallinea l'intera serie (`edit(all)`), il «fatto» resta locale alla copia (§3.4).
     */
    suspend fun saveTransaction(transaction: TransactionEntity, frequency: String = "", isNew: Boolean = true): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching {
        val ledger = data.value.ledger
        val dao = repository.dao
        val now = Instant.now()
        if (isNew && frequency.isNotEmpty()) {
            val calc = RecurrenceCalculator(zone)
            val date = Instant.ofEpochMilli(transaction.date)
            val rule = RecurringRuleEntity(
                name = transaction.name, type = transaction.type, category = transaction.category, categoryIcon = transaction.categoryIcon,
                notes = transaction.notes, amountCents = transaction.amountCents, isFixed = transaction.isFixed, accountId = transaction.accountId,
                frequency = frequency, startDate = date.toEpochMilli(),
            )
            val first = transaction.copy(id = RecurrenceCalculator.occurrenceId(UUID.fromString(rule.id), calc.key(date)).toString(), templateId = rule.id.uppercase())
            val c = RecurringOps.materialize(ledger.rules + rule, ledger.transactions + first, accountIds(), now, zone)
            val rules = (listOf(rule) + c.upsertRules).associateBy { it.id }.values.toList()
            dao.applyRecurring(RecurringOps.Changes(c.upsertTransactions + first, emptyList(), rules))
        } else {
            val rule = if (isNew) null else RecurringOps.resolve(transaction, ledger.rules, zone)?.let { it.rule to it.occurrence }
            if (rule == null) dao.upsert(transaction) else {
                val (r, occ) = rule
                val calc = RecurrenceCalculator(zone)
                val values = r.toSnapshot().copy(
                    name = transaction.name, amount = Amounts.fromCents(transaction.amountCents), type = transaction.type, category = transaction.category,
                    categoryIcon = transaction.categoryIcon, accountId = transaction.accountId?.let { runCatching { UUID.fromString(it) }.getOrNull() },
                    isFixed = transaction.isFixed, notes = transaction.notes,
                )
                val anchored = values.copy(startDate = calc.anchorForSeriesEdit(values, occ.originalDate, Instant.ofEpochMilli(transaction.date)))
                val stored = ledger.transactions.map { if (it.id == transaction.id) it.copy(isDone = transaction.isDone) else it }
                val c = RecurringOps.apply(RecurringOps.Action.Edit(RecurringOps.Scope.All, anchored), r, Instant.ofEpochMilli(r.startDate), stored, accountIds(), now, zone)
                dao.saveSeriesEdit(stored.first { it.id == transaction.id }, c)
            }
        }
    }.isSuccess.also { if (it) afterTransactionSaved(transaction) }
    }

    /** Salva movimento + eventuale creazione/modifica/rimozione split in un'unica transazione Room (§6.1). */
    suspend fun saveTransactionWithSplit(
        transaction: TransactionEntity,
        frequency: String = "",
        splitAction: SplitSaveAction = SplitSaveAction.None,
        isNew: Boolean = true,
    ): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        if (splitAction is SplitSaveAction.None) {
            return saveTransaction(transaction, frequency, isNew)
        }
        val ok = runCatching {
            val ledger = data.value.ledger
            when (splitAction) {
                is SplitSaveAction.Upsert -> {
                    repository.dao.saveExpenseWithSplit(transaction = transaction, upsertSplit = splitAction.split)
                }
                is SplitSaveAction.Remove -> {
                    val txUuid = UUID.fromString(transaction.id)
                    val existingIds = ledger.transactions.mapNotNull { runCatching { UUID.fromString(it.id) }.getOrNull() }.toSet()
                    val (delPay, delSplit, delTx) = SplitDeletion.planRemoveSplits(
                        expenseId = txUuid,
                        choice = splitAction.choice,
                        splits = ledger.splits.mapNotNull { it.toSnapshot() },
                        payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
                        existingTxIds = existingIds,
                    )
                    repository.dao.saveExpenseWithSplit(
                        transaction = transaction,
                        deletePaymentIds = delPay.map { it.toString() },
                        deleteSplitIds = delSplit.map { it.toString() },
                        deleteTransactionIds = delTx.map { it.toString() },
                    )
                }
                SplitSaveAction.None -> Unit
            }
        }.isSuccess
        if (ok) {
            afterTransactionSaved(transaction)
            refreshSplitReminders()
        }
        return ok
    }

    /** «Segna come da rimborsare» (§6.2): salva solo il nuovo `SplitEntity` senza modificare la spesa. */
    suspend fun saveSplitOnly(split: SplitEntity): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { repository.dao.upsert(split) }.isSuccess.also { if (it) refreshSplitReminders() }
    }

    /** Foglio «Registra incasso» (§6.5): salva movimento entrata (se money) + `SplitPaymentEntity` atomicamente. */
    suspend fun saveReimbursementPayment(reimbursementTx: TransactionEntity?, payment: SplitPaymentEntity): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { repository.dao.saveReimbursementPayment(reimbursementTx, payment) }.isSuccess.also { ok ->
            if (ok) {
                reimbursementTx?.let { afterTransactionSaved(it) }
                refreshSplitReminders()
            }
        }
    }

    /** A13: crea un conto Contanti con saldo iniziale 0 e lo aggiunge alla Home. */
    suspend fun createCashAccount(): AccountEntity? {
        if (!fullAccessGate.allowWriteOrPrompt()) return null
        val account = AccountEntity(
            name = res.getString(R.string.contanti),
            type = AccountType.Cash.raw,
            initialBalanceCents = 0L,
            isExcludedFromTotal = false,
        )
        return if (saveAccount(account, null, null, addToHome = true)) account else null
    }

    fun setParticipantSettled(split: SplitEntity, participantId: UUID, settled: Boolean) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val list = SplitParticipantCodec.decode(split.participantsJson) ?: return@launch
        val now = if (settled) Instant.now() else null
        val updated = list.map { if (it.id == participantId) it.copy(settledAt = now) else it }
        repository.dao.upsert(split.copy(participantsJson = SplitParticipantCodec.encode(updated)))
        refreshSplitReminders()
    }

    fun settleAllRemaining(split: SplitEntity, result: SplitResult) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val list = SplitParticipantCodec.decode(split.participantsJson) ?: return@launch
        val remainingIds = result.participants.filter { it.remaining.signum() > 0 }.map { it.id }.toSet()
        val now = Instant.now()
        val updated = list.map { if (it.id in remainingIds) it.copy(settledAt = now) else it }
        repository.dao.upsert(split.copy(participantsJson = SplitParticipantCodec.encode(updated)))
        refreshSplitReminders()
    }

    fun reopenAllManualSettled(split: SplitEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val list = SplitParticipantCodec.decode(split.participantsJson) ?: return@launch
        val updated = list.map { if (it.settledAt != null) it.copy(settledAt = null) else it }
        repository.dao.upsert(split.copy(participantsJson = SplitParticipantCodec.encode(updated)))
        refreshSplitReminders()
    }

    fun setSplitArchived(split: SplitEntity, archived: Boolean) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.upsert(split.copy(archivedAt = if (archived) System.currentTimeMillis() else null))
        refreshSplitReminders()
    }

    fun deleteSplitPayment(payment: SplitPaymentEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val ledger = data.value.ledger
        val snap = payment.toSnapshot() ?: return@launch
        val existingTxIds = ledger.transactions.mapNotNull { runCatching { UUID.fromString(it.id) }.getOrNull() }.toSet()
        val (delPay, delTx) = SplitDeletion.planDeletePayment(
            payment = snap,
            allPayments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
            existingTxIds = existingTxIds,
        )
        repository.dao.deleteSplitBundle(
            deletePaymentIds = delPay.map { it.toString() },
            deleteTransactionIds = delTx.map { it.toString() },
        )
        refreshSplitReminders()
    }

    fun deleteDuplicateSplits(expenseId: UUID, keepingSplitId: UUID) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val ledger = data.value.ledger
        val (delPay, delSplits) = SplitDeletion.planDeleteDuplicateSplits(
            expenseId = expenseId,
            keepingSplitId = keepingSplitId,
            splits = ledger.splits.mapNotNull { it.toSnapshot() },
            payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
        )
        if (delPay.isNotEmpty() || delSplits.isNotEmpty()) {
            repository.dao.deleteSplitBundle(
                deletePaymentIds = delPay.map { it.toString() },
                deleteSplitIds = delSplits.map { it.toString() },
            )
            refreshSplitReminders()
        }
    }

    /** Scollega un rimborso dal suo split (caso 16): elimina i `SplitPaymentEntity` collegati, l'entrata resta normale. */
    suspend fun unlinkReimbursement(transaction: TransactionEntity) {
        if (!fullAccessGate.allowWriteOrPrompt()) return
        val matching = data.value.ledger.splitPayments.filter {
            it.transactionId.equals(transaction.id, ignoreCase = true)
        }
        if (matching.isNotEmpty()) {
            repository.dao.deleteSplitPayments(matching.map { it.id })
            refreshSplitReminders()
        }
    }

    /** Ispeziona l'eliminazione di un movimento tramite l'helper unico `SplitDeletion` (§8, A9, casi 12–13). */
    fun inspectTransactionDeletion(transaction: TransactionEntity): SplitDeletion.TransactionDeletionPlan {
        val txUuid = runCatching { UUID.fromString(transaction.id) }.getOrNull()
            ?: return SplitDeletion.TransactionDeletionPlan.Standard
        val ledger = data.value.ledger
        val txInfos = ledger.transactions.mapNotNull { t ->
            val snap = t.toSplitTxSnapshot() ?: return@mapNotNull null
            SplitDeletion.TxInfo(snap.id, t.name, snap.accountId, snap)
        }
        return SplitDeletion.inspectTransactionDeletion(
            transactionId = txUuid,
            splits = ledger.splits.mapNotNull { it.toSnapshot() },
            payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
            transactions = txInfos,
            currencyCode = data.value.prefs.currencyCode,
            personPlaceholder = { res.getString(R.string.split_person_placeholder, it) },
            otherPaymentsLabel = res.getString(R.string.split_other_payments),
        )
    }

    fun deleteSplitExpense(
        expenseId: UUID,
        splitIds: List<UUID>,
        paymentIds: List<UUID>,
        linkedReimbursementTxIds: List<UUID>,
        choice: SplitDeletion.ExpenseDeletionChoice,
    ) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val delTx = buildList {
            add(expenseId.toString())
            if (choice == SplitDeletion.ExpenseDeletionChoice.DELETE_REIMBURSEMENTS) {
                linkedReimbursementTxIds.forEach { add(it.toString()) }
            }
        }
        repository.dao.deleteSplitBundle(
            deletePaymentIds = paymentIds.map { it.toString() },
            deleteSplitIds = splitIds.map { it.toString() },
            deleteTransactionIds = delTx,
        )
        refreshSplitReminders()
    }

    fun deleteReimbursementTransaction(transactionId: UUID, paymentIds: List<UUID>) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.deleteSplitBundle(
            deletePaymentIds = paymentIds.map { it.toString() },
            deleteTransactionIds = listOf(transactionId.toString()),
        )
        refreshSplitReminders()
    }

    /** Dopo il salvataggio (§5.5): Uscita fatta → avvisi budget; conto → soglia saldo. */
    private fun afterTransactionSaved(t: TransactionEntity) {
        if (t.isDone && !t.isTransfer) {
            val identity = application.bankMemoryIdentity()
            if (application.canIndexBankMemory(identity)) {
                val catId = data.value.ledger.categories
                    .filter { it.name.equals(t.category, ignoreCase = true) }
                    .singleOrNull()?.id.orEmpty()
                val dir = if (t.type == Amounts.TYPE_INCOME) "in" else "out"
                viewModelScope.launch {
                    runCatching {
                        bankInboxStore.recordManualMovement(
                            name = t.name,
                            direction = dir,
                            categoryId = catId,
                            accountId = t.accountId,
                            amountCents = t.amountCents,
                            atEpochSeconds = t.date / 1000L,
                            expected = identity,
                        )
                    }
                }
            }
        }
        if (!data.value.prefs.notificationsEnabled) return
        viewModelScope.launch {
            runCatching {
                val ledger = repository.snapshot()
                if (!t.isDone) return@runCatching
                if (t.type == Amounts.TYPE_EXPENSE) {
                    scheduler.checkBudgets(
                        ledger,
                        YearMonth.from(Instant.ofEpochMilli(t.date).atZone(zone)),
                        zone,
                        data.value.prefs.currencyCode,
                    )
                }
                val account = ledger.accounts.firstOrNull { it.id == t.accountId } ?: return@runCatching
                val threshold = data.value.prefs.balanceThresholds[account.id]?.let { Amounts.parse(it) }
                if (threshold == null || threshold.signum() <= 0) return@runCatching
                val balance = Balance.current(account.toData(), ledger.transactionData)
                scheduler.checkBalance(account.id, account.name, NotificationRules.balanceBelow(balance, threshold))
            }
        }
    }

    sealed interface RecurrenceResult {
        data object Ok : RecurrenceResult
        data class Error(val problem: RecurringOps.Problem?) : RecurrenceResult
    }

    /** Editor serie: applica l'azione in un'unica transazione; l'eliminazione mostra «Annulla». */
    suspend fun applyRecurrence(action: RecurringOps.Action, rule: RecurringRuleEntity, originalDate: Instant): RecurrenceResult {
        if (!fullAccessGate.allowWriteOrPrompt()) return RecurrenceResult.Error(null)
        val ledger = data.value.ledger
        return try {
            val c = RecurringOps.apply(action, rule, originalDate, ledger.transactions, accountIds(), Instant.now(), zone)
            val dao = repository.dao
            dao.applyRecurring(c)
            if (action is RecurringOps.Action.Delete) {
                val gone = ledger.transactions.filter { it.id in c.deleteTransactionIds }
                val oldRules = ledger.rules.filter { it.id == rule.id }
                undo.value = UndoState(gone, series = true, restore = {
                    dao.applyRecurring(RecurringOps.Changes(upsertTransactions = gone, upsertRules = oldRules))
                })
            }
            RecurrenceResult.Ok
        } catch (e: RecurringOps.EditorException) {
            RecurrenceResult.Error(e.problem)
        } catch (e: Exception) {
            RecurrenceResult.Error(null)
        }
    }

    /** Copie mancanti delle serie (avvio, ritorno in foreground, cambio giorno). */
    fun materializeDue() {
        if (!application.importRecurrenceGate.tryRunOrDefer()) return
        val state = data.value
        if (!state.loaded || state.ledger.rules.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                if (!application.importRecurrenceGate.tryRunOrDefer()) return@runCatching
                val l = data.value.ledger
                val c = RecurringOps.materialize(l.rules, l.transactions, accountIds(), Instant.now(), zone)
                if (!c.isEmpty) repository.dao.applyRecurring(c)
            }
        }
    }

    suspend fun saveTransactions(list: List<TransactionEntity>): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { repository.dao.upsertTransactions(list) }.isSuccess
    }

    suspend fun updateExistingTransfer(legs: List<TransactionEntity>): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        val (debit, credit) = TransactionOps.transferPair(legs, zone) ?: return false
        return runCatching { repository.dao.updateExistingTransfer(debit, credit) }.getOrDefault(false)
    }

    fun deleteTransactions(list: List<TransactionEntity>) {
        if (list.isEmpty()) return
        if (!fullAccessGate.allowWriteOrPrompt()) return
        viewModelScope.launch {
            repository.dao.deleteTransactions(list.map { it.id })
            undo.value = UndoState(list)
        }
    }

    fun deleteConfirmedTransfer(id: String, expectedTwinId: String) {
        if (!fullAccessGate.allowWriteOrPrompt()) return
        viewModelScope.launch {
            val deleted = repository.dao.deleteConfirmedTransfer(id, expectedTwinId)
            if (deleted.isNotEmpty()) undo.value = UndoState(deleted)
        }
    }

    fun undoDelete() {
        if (!fullAccessGate.allowWriteOrPrompt()) return
        val state = undo.value ?: return
        undo.value = null
        viewModelScope.launch { state.restore?.invoke() ?: repository.dao.upsertTransactions(state.transactions) }
    }

    fun dismissUndo(key: Long) { if (undo.value?.key == key) undo.value = null }

    /** Swipe Conferma/Pianificato: inverte `isDone`, anche sulla gamba gemella del trasferimento. */
    fun toggleDone(t: TransactionEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.setTransactionDone(t.id, !t.isDone)
    }

    /** R-10: Riprogramma un movimento pianificato scaduto a una nuova data futura (`isDone = false`). */
    fun rescheduleTransaction(t: TransactionEntity, newDate: java.time.LocalDate, zone: ZoneId) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val newEpoch = newDate.atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
        repository.dao.reschedulePlannedTransaction(t.id, newEpoch)
    }

    // Conti
    /** Salva il conto con l'eventuale rettifica; soglia in prefs (`null` = invariata, "" = disattivata). */
    suspend fun saveAccount(
        account: AccountEntity, adjustment: TransactionEntity?, threshold: String?, addToHome: Boolean,
        bankConnection: BankNotificationConnection? = null, allowBankReading: Boolean = false,
        bankLinks: List<BankAccountLink> = emptyList(),
        walletEnabled: Boolean? = null,
        walletCustomLast4: String? = null,
        walletDigits: List<String>? = null,
        walletMoveConflicts: Boolean = false,
    ): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        if (com.bucktrail.android.banknotif.BankFeatureFlags.genericNotificationsEnabled) {
            if (bankConnection != null &&
                !runCatching { bankInboxStore.saveConnection(account.id, bankConnection, allowBankReading, bankLinks) }.getOrDefault(false)
            ) return false
            if (walletEnabled != null) {
                runCatching {
                    bankInboxStore.setWalletEnabled(
                        accountId = account.id,
                        enabled = walletEnabled,
                        customLast4 = walletCustomLast4,
                    )
                }
            }
        } else if (walletEnabled != null && walletDigits != null) {
            val activeIds = data.value.ledger.accounts
                .filterNot { it.isArchived || AccountType.from(it.type) == AccountType.Cash }
                .map { it.id }.toSet()
            val saved = runCatching {
                bankInboxStore.saveWalletAccountConfig(
                    accountId = account.id,
                    enabled = walletEnabled,
                    digits = walletDigits,
                    activeAccountIds = activeIds,
                    moveConflictingDigits = walletMoveConflicts,
                )
            }.getOrNull()
            if (saved !is com.bucktrail.android.banknotif.WalletDigitMutationResult.Saved) return false
        }
        val ok = runCatching { repository.dao.saveAccountWithAdjustment(account, adjustment) }.isSuccess
        if (!ok) return false
        if (threshold != null) {
            val value = AccountEditing.threshold(threshold)
            if (value == null) prefs.removeBalanceThreshold(account.id) else prefs.setBalanceThreshold(account.id, Amounts.fixedFractionString(value))
        }
        if (addToHome) {
            val saved = data.value.prefs.homeAccountIds
            prefs.setHomeAccounts(HomeAccountOrder.withNewAccount(saved, account.id))
        }
        return true
    }

    fun setAccountArchived(account: AccountEntity, archived: Boolean) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.upsert(account.copy(isArchived = archived))
    }
    fun setAccountExcluded(account: AccountEntity, excluded: Boolean) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.upsert(account.copy(isExcludedFromTotal = excluded))
    }

    /** Elimina conto + movimenti + budget del conto (cascata Room) + pulizia split/incassi collegati (casi 19 & 20). */
    fun deleteAccount(account: AccountEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        val ledger = data.value.ledger
        val accTxIds = ledger.transactions.asSequence()
            .filter { it.accountId == account.id }
            .mapNotNull { runCatching { UUID.fromString(it.id) }.getOrNull() }
            .toSet()
        val cleanup = SplitDeletion.planAccountDeletionCleanup(
            accountTransactionIds = accTxIds,
            splits = ledger.splits.mapNotNull { it.toSnapshot() },
            payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
        )
        sync.deleteLedgerAccount(account.id) {
            repository.dao.deleteAccountWithSplitCleanup(
                account = account,
                deletePaymentIds = cleanup.deletePaymentIds.map { it.toString() },
                deleteSplitIds = cleanup.deleteSplitIds.map { it.toString() },
            )
        }
        prefs.removeBalanceThreshold(account.id)
        val saved = data.value.prefs.homeAccountIds
        if (account.id in saved) prefs.setHomeAccounts(saved - account.id)
        refreshSplitReminders()
    }

    // Categorie
    suspend fun saveCategory(existing: CategoryEntity?, name: String, icon: String): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching {
            if (existing == null) {
                val next = (data.value.ledger.categories.maxOfOrNull { it.sortOrder } ?: -1) + 1
                repository.dao.upsert(CategoryEntity(name = name.trim(), icon = icon, isDefault = false, sortOrder = next))
            } else repository.dao.renameCategory(existing, name.trim(), icon)
        }.isSuccess
    }

    fun deleteCategory(category: CategoryEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.delete(category)
    }

    // Budget e obiettivi
    suspend fun saveBudget(b: com.bucktrail.android.data.BudgetEntity): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { repository.dao.upsert(b) }.isSuccess
    }
    fun deleteBudget(b: com.bucktrail.android.data.BudgetEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.delete(b)
    }
    suspend fun saveGoal(g: com.bucktrail.android.data.GoalEntity): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { repository.dao.upsert(g) }.isSuccess.also { ok ->
            if (ok && data.value.prefs.notificationsEnabled && !repository.isDemo) {
                if (g.deadline != null) scheduler.scheduleGoal(g.id, g.name, g.deadline) else scheduler.cancelGoal(g.id)
            }
        }
    }
    fun deleteGoal(g: com.bucktrail.android.data.GoalEntity) = viewModelScope.launch {
        if (!fullAccessGate.allowWriteOrPrompt()) return@launch
        repository.dao.delete(g); scheduler.cancelGoal(g.id)
    }

    enum class AuditRestoreResult { OK, NOT_RESTORABLE, ALREADY_EXISTS, ITEM_MISSING, MISSING_ACCOUNT, DEMO_BLOCKED, READ_ONLY, FAILED }

    /** Ripristina in modo sicuro una voce `updated` o `deleted` della cronologia (R-06) e registra `"restored"`. */
    suspend fun restoreAuditEntry(entry: com.bucktrail.android.data.AuditLog.Entry): AuditRestoreResult {
        if (!fullAccessGate.allowWriteOrPrompt()) return AuditRestoreResult.READ_ONLY
        if (repository.isDemo) return AuditRestoreResult.DEMO_BLOCKED
        if (!entry.isRestorable) return AuditRestoreResult.NOT_RESTORABLE
        val snap = com.bucktrail.android.data.AuditRestoreCodec.decode(entry.restoreJson)
            ?: return AuditRestoreResult.NOT_RESTORABLE

        val current = repository.snapshot()
        val accountIds = current.accounts.map { it.id }.toSet()

        val outcome: Pair<Boolean, String?> = when (snap) {
            is com.bucktrail.android.data.AuditRestoreCodec.Snapshot.Tx -> {
                val tx = snap.entity
                if (tx.accountId != null && tx.accountId !in accountIds) return AuditRestoreResult.MISSING_ACCOUNT
                val exists = current.transactions.any { it.id == tx.id }
                if (entry.action == "updated" && !exists) return AuditRestoreResult.ITEM_MISSING
                if (entry.action == "deleted" && exists) return AuditRestoreResult.ALREADY_EXISTS
                application.auditTracker.suppressNextDiff()
                val ok = runCatching { repository.dao.upsert(tx) }.isSuccess
                ok to "${tx.name} — ${Amounts.fixedFractionString(Amounts.fromCents(tx.amountCents))} (${tx.type})"
            }
            is com.bucktrail.android.data.AuditRestoreCodec.Snapshot.Acc -> {
                val acc = snap.entity
                val exists = current.accounts.any { it.id == acc.id }
                if (entry.action == "updated" && !exists) return AuditRestoreResult.ITEM_MISSING
                if (entry.action == "deleted" && exists) return AuditRestoreResult.ALREADY_EXISTS
                application.auditTracker.suppressNextDiff()
                val ok = runCatching { repository.dao.upsert(acc) }.isSuccess
                ok to "${acc.name} — saldo iniziale ${Amounts.fixedFractionString(Amounts.fromCents(acc.initialBalanceCents))}"
            }
            is com.bucktrail.android.data.AuditRestoreCodec.Snapshot.Bud -> {
                val b = snap.entity
                if (b.accountId != null && b.accountId !in accountIds) return AuditRestoreResult.MISSING_ACCOUNT
                val exists = current.budgets.any { it.id == b.id }
                if (entry.action == "updated" && !exists) return AuditRestoreResult.ITEM_MISSING
                if (entry.action == "deleted" && exists) return AuditRestoreResult.ALREADY_EXISTS
                application.auditTracker.suppressNextDiff()
                val ok = runCatching { repository.dao.upsert(b) }.isSuccess
                ok to "${b.category} — ${Amounts.fixedFractionString(Amounts.fromCents(b.monthlyLimitCents))}/mese"
            }
            is com.bucktrail.android.data.AuditRestoreCodec.Snapshot.G -> {
                val g = snap.entity
                val exists = current.goals.any { it.id == g.id }
                if (entry.action == "updated" && !exists) return AuditRestoreResult.ITEM_MISSING
                if (entry.action == "deleted" && exists) return AuditRestoreResult.ALREADY_EXISTS
                application.auditTracker.suppressNextDiff()
                val ok = runCatching { repository.dao.upsert(g) }.isSuccess
                ok to "${g.name} — obiettivo ${Amounts.fixedFractionString(Amounts.fromCents(g.targetCents))}"
            }
        }
        if (!outcome.first) return AuditRestoreResult.FAILED
        application.auditLog.appendRestored(entry.entityType, outcome.second ?: entry.summary)
        return AuditRestoreResult.OK
    }

    /** Conferma una bozza bancaria (S-83g + S-83n) con importo esatto in centesimi (`Long`) e gate S-92. */
    private val bankConfirmationMutex = Mutex()

    suspend fun saveBankConnection(accountId: String, connection: BankNotificationConnection, allowReading: Boolean): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        return runCatching { bankInboxStore.saveConnection(accountId, connection, allowReading) }.getOrDefault(false)
    }

    suspend fun saveBankAccountLink(link: BankAccountLink): Boolean {
        if (!fullAccessGate.allowWriteOrPrompt()) return false
        val dao = repository.dao
        val accounts = runCatching { dao.accounts() }.getOrNull() ?: return false
        if (repository.dao !== dao || BankAccountIdentity.eligible(accounts).none { it.id == link.accountId && !it.isArchived })
            return false
        val legacyEnabled = link.accountId in data.value.prefs.accountBankNotifIds
        return runCatching {
            bankInboxStore.saveAccountLink(link, requiresEnabled = true, legacyEnabled = legacyEnabled)
        }.getOrDefault(false)
    }

    suspend fun confirmBankDraft(
        draft: BankDraftItem,
        name: String,
        amountCents: Long,
        direction: String,
        categoryName: String,
        accountId: String?,
        enteredCurrency: String?,
        rememberAccount: Boolean,
        rememberMerchant: Boolean,
        wasLocked: Boolean = false,
        linkAccountToSource: Boolean = false,
        allowProbableQuickConfirm: Boolean = false,
    ): Boolean = bankConfirmationMutex.withLock {
        val memoryScope = bankInboxStore.memoryIdentity()?.scope
        if (!fullAccessGate.allowWriteOrPrompt()) return@withLock false
        if (draft.awaitsSettlement || amountCents <= 0L || (direction != "in" && direction != "out")) return@withLock false
        if (accountId == null) return@withLock false
        val current = bankInboxStore.state.value.activeDrafts.firstOrNull { it.id == draft.id } ?: return@withLock false
        if (current.awaitsSettlement || current.possibleDuplicateOfId != null ||
            current.eventAtEpochSeconds != draft.eventAtEpochSeconds || current.amountCents != draft.amountCents) return@withLock false
        if (enteredCurrency == null && (current.suggestsOwnTransfer || current.transferReferenceHash != null)) return@withLock false
        val confirmedCurrency = enteredCurrency ?: current.currency
        if (!data.value.prefs.currencyCode.equals(confirmedCurrency, ignoreCase = true)) return@withLock false
        val dao = repository.dao
        val liveAccounts = runCatching { dao.accounts() }.getOrNull() ?: return@withLock false
        if (liveAccounts.none { it.id == accountId && !it.isArchived }) return@withLock false
        val transactions = runCatching { dao.transactions() }.getOrNull() ?: return@withLock false
        if (repository.dao !== dao ||
            !data.value.prefs.currencyCode.equals(confirmedCurrency, ignoreCase = true) ||
            bankInboxStore.state.value.activeDrafts.firstOrNull { it.id == draft.id } != current
        ) return@withLock false
        val previous = transactions.firstOrNull { it.id == draft.id }
        if (previous != null) {
            afterTransactionSaved(previous)
            bankInboxStore.markConfirmed(draftId = draft.id, linkedTransactionId = previous.id,
                expectedMemoryScope = memoryScope, reinforceMemory = false,
                formatConfirmation = com.bucktrail.android.banknotif.engine.BankFormatConfirmation(
                    previous.amountCents,
                    confirmedCurrency.uppercase(java.util.Locale.ROOT),
                    if (previous.type == Amounts.TYPE_INCOME) "in" else "out",
                ))
            return@withLock true
        }
        val links = BankTransferDraft.relatedNotices(current, bankInboxStore.state.value.drafts)
            .filter { it.status == BankDraftStatus.CONFIRMED }
            .mapNotNull { it.linkedTransactionId?.lowercase() }.toSet()
        if (transactions.any { it.isTransfer && it.id.lowercase() in links }) return@withLock false
        val finalName = name.trim().ifEmpty { draft.displayName }
        val resolvedCat = categoryName.trim().ifEmpty { "Altro" }
        val catIcon = data.value.ledger.categories.firstOrNull { it.name == resolvedCat }?.icon ?: "tag.fill"
        val tx = TransactionEntity(
            id = draft.id,
            name = finalName,
            amountCents = amountCents,
            type = if (direction == "in") Amounts.TYPE_INCOME else Amounts.TYPE_EXPENSE,
            category = resolvedCat,
            categoryIcon = catIcon,
            date = draft.eventAtEpochSeconds * 1000L,
            isDone = true,
            notes = "",
            accountId = accountId,
        )
        val formatConfirmation = com.bucktrail.android.banknotif.engine.BankFormatConfirmation(
            amountCents, confirmedCurrency.uppercase(java.util.Locale.ROOT), direction,
        )
        val categories = data.value.ledger.categories
        val initialCategory = current.suggestedCategory ?: categories.firstOrNull()?.name ?: "Altro"
        val learnedCategoryId = categories.singleOrNull { it.name == resolvedCat }?.id
            ?.takeIf { rememberMerchant && resolvedCat != initialCategory }
        val learnedTitle = finalName.takeIf { rememberMerchant && finalName != current.displayName }
        val isDigitalAccount = BankAccountIdentity.eligible(liveAccounts).any { it.id == accountId }
        val observedAccounts = if (rememberAccount && isDigitalAccount) {
            current.accountEvidence?.localIdentifiers.orEmpty().map { it to accountId }
        } else emptyList()
        var associationSnapshot: com.bucktrail.android.banknotif.BankAccountAssociation? = null
        val ok = bankInboxStore.withAccountSnapshot { snapshot ->
            val reviewed = snapshot.activeDrafts.firstOrNull { it.id == draft.id }
            if (reviewed != current || repository.dao !== dao || bankInboxStore.memoryIdentity()?.scope != memoryScope)
                return@withAccountSnapshot false
            val rules = com.bucktrail.android.banknotif.BankDraftAccounts(liveAccounts, snapshot)
            val assoc = rules.resolveAssociation(current)
            associationSnapshot = assoc
            val match = BankAccountIdentity.resolve(current, snapshot.activeAccountLinks, liveAccounts)
            val quickAllowed = assoc.state == com.bucktrail.android.banknotif.BankAssociationState.VERIFIED ||
                (allowProbableQuickConfirm && assoc.state == com.bucktrail.android.banknotif.BankAssociationState.PROBABLE &&
                    assoc.accountId == accountId && assoc.inlineQuestion == null)
            if (match.link?.accountId?.let { it != accountId } == true ||
                (wasLocked && match.link?.accountId != accountId) ||
                BankAccountIdentity.reciprocal(current, snapshot, liveAccounts) != null ||
                (enteredCurrency == null && (!quickAllowed || current.accountEvidence?.settlement == true))) {
                return@withAccountSnapshot false
            }
            val contradictedVerified = assoc.state == com.bucktrail.android.banknotif.BankAssociationState.VERIFIED &&
                assoc.accountId != null && !assoc.accountId.equals(accountId, ignoreCase = true)
            val reinforcedProbable = assoc.state == com.bucktrail.android.banknotif.BankAssociationState.PROBABLE &&
                assoc.accountId.equals(accountId, ignoreCase = true)
            val contradictedProbable = assoc.state == com.bucktrail.android.banknotif.BankAssociationState.PROBABLE &&
                assoc.accountId != null && !assoc.accountId.equals(accountId, ignoreCase = true)
            val shouldRememberId = rememberAccount && isDigitalAccount &&
                assoc.state != com.bucktrail.android.banknotif.BankAssociationState.VERIFIED &&
                !current.accountEvidence?.localIdentifiers.isNullOrEmpty()
            val shouldLinkSource = linkAccountToSource && isDigitalAccount
            stageLearning(
                draft = current,
                transactionId = tx.id,
                scope = memoryScope,
                observedAccounts = observedAccounts,
                title = learnedTitle,
                categoryId = learnedCategoryId,
                direction = direction,
                remember = rememberMerchant || rememberAccount || isDigitalAccount,
                rememberMerchant = rememberMerchant,
                chosenAccountId = accountId.takeIf { isDigitalAccount },
                rememberIdentifier = shouldRememberId,
                linkAccountToSource = shouldLinkSource,
                contradictedVerifiedAccount = contradictedVerified,
                reinforcedProbableAccount = reinforcedProbable,
                contradictedProbableAccount = contradictedProbable,
                expectedProbableAccountId = assoc.accountId.takeIf { contradictedProbable },
                formatConfirmation = formatConfirmation,
            )
            saveTransaction(tx, isNew = true)
        }
        if (!ok || repository.dao !== dao) return@withLock false
        val assoc = associationSnapshot
        val contradictedVerified = assoc?.state == com.bucktrail.android.banknotif.BankAssociationState.VERIFIED &&
            assoc.accountId != null && !assoc.accountId.equals(accountId, ignoreCase = true)
        val reinforcedProbable = assoc?.state == com.bucktrail.android.banknotif.BankAssociationState.PROBABLE &&
            assoc.accountId.equals(accountId, ignoreCase = true)
        val contradictedProbable = assoc?.state == com.bucktrail.android.banknotif.BankAssociationState.PROBABLE &&
            assoc.accountId != null && !assoc.accountId.equals(accountId, ignoreCase = true)
        val shouldRememberId = rememberAccount && isDigitalAccount &&
            assoc?.state != com.bucktrail.android.banknotif.BankAssociationState.VERIFIED &&
            !current.accountEvidence?.localIdentifiers.isNullOrEmpty()
        bankInboxStore.markConfirmed(
            draftId = draft.id,
            linkedTransactionId = tx.id,
            accountId = accountId.takeIf { isDigitalAccount },
            observedAccounts = observedAccounts,
            learnedTitle = learnedTitle,
            learnedCategoryId = learnedCategoryId,
            learnedDirection = direction,
            expectedMemoryScope = memoryScope,
            reinforceMemory = rememberMerchant || rememberAccount || isDigitalAccount,
            rememberMerchantMemory = rememberMerchant,
            rememberIdentifier = shouldRememberId,
            linkAccountToSource = linkAccountToSource && isDigitalAccount,
            contradictedVerifiedAccount = contradictedVerified,
            reinforcedProbableAccount = reinforcedProbable,
            contradictedProbableAccount = contradictedProbable,
            expectedProbableAccountId = assoc?.accountId.takeIf { contradictedProbable },
            formatConfirmation = formatConfirmation,
        )
        true
    }

    internal suspend fun confirmBankRefund(
        draft: BankDraftItem,
        memoryScope: String,
        credit: com.bucktrail.android.memory.MemoryReuse.Credit,
        transaction: TransactionEntity,
        payment: SplitPaymentEntity,
    ): Boolean = bankConfirmationMutex.withLock {
        val currency = data.value.prefs.currencyCode
        if (!fullAccessGate.allowWriteOrPrompt() || draft.status != BankDraftStatus.PENDING ||
            draft.suggestsOwnTransfer || draft.transferReferenceHash != null ||
            draft.foreignAmount(currency) != null || draft.txMatchDismissed || draft.possibleDuplicateOfId != null ||
            bankInboxStore.memoryIdentity()?.scope != memoryScope ||
            transaction.id != draft.id || transaction.amountCents != draft.amountCents ||
            payment.transactionId != transaction.id || payment.kind != com.bucktrail.android.domain.SplitLimits.PAYMENT_KIND_MONEY ||
            !payment.splitId.equals(credit.splitId, ignoreCase = true) ||
            !payment.participantId.equals(credit.participantId, ignoreCase = true)
        ) return@withLock false
        val party = draft.merchantKey ?: return@withLock false
        val identity = bankInboxStore.memoryIdentity()
        val personIds = bankInboxStore.readReuse(identity) { it.personAliasTargets(party) } ?: return@withLock false

        val dao = repository.dao
        val saved = bankInboxStore.withAccountSnapshot { snapshot ->
            if (snapshot.activeDrafts.firstOrNull { it.id == draft.id } != draft ||
                bankInboxStore.memoryIdentity() != identity || repository.dao !== dao
            ) return@withAccountSnapshot false
            runCatching {
                application.database.withTransaction {
                    val live = com.bucktrail.android.data.LedgerState(
                        accounts = dao.accounts(), transactions = dao.transactions(),
                        splits = dao.splits(), splitPayments = dao.splitPayments(),
                    )
                    val account = transaction.accountId ?: return@withTransaction false
                    val association = com.bucktrail.android.banknotif.BankDraftAccounts(live.accounts, snapshot).resolveAssociation(draft)
                    if (association.accountId != account || association.inlineQuestion != null ||
                        live.accounts.none { it.id == account && !it.isArchived } ||
                        bankInboxStore.memoryIdentity() != identity || repository.dao !== dao ||
                        currency != data.value.prefs.currencyCode
                    ) return@withTransaction false
                    val previous = live.transactions.firstOrNull { it.id == draft.id }
                    if (previous != null) {
                        return@withTransaction previous.amountCents == transaction.amountCents &&
                            previous.accountId == account && live.splitPayments.any {
                                it.transactionId == previous.id && it.splitId == payment.splitId &&
                                    it.participantId == payment.participantId && it.kind == payment.kind
                            }
                    }
                    val current = com.bucktrail.android.memory.MemoryReuse.refundCredit(
                        draft, personIds, live.splitIndex(currency), currency,
                    ) ?: return@withTransaction false
                    if (current.splitId != credit.splitId || current.participantId != credit.participantId) return@withTransaction false
                    dao.saveReimbursementPayment(transaction, payment)
                    true
                }
            }.getOrDefault(false)
        }
        if (!saved || bankInboxStore.memoryIdentity() != identity) return@withLock false
        afterTransactionSaved(transaction)
        refreshSplitReminders()
        bankInboxStore.markConfirmed(draft.id, transaction.id, expectedMemoryScope = memoryScope,
            reinforceMemory = false, rememberMerchantMemory = false)
        true
    }

    suspend fun confirmBankTransfer(
        draft: BankDraftItem,
        amountCents: Long,
        debitId: String,
        creditId: String,
        currency: String,
        debitWasLocked: Boolean = false,
        creditWasLocked: Boolean = false,
        rememberAccounts: Boolean = true,
    ): Boolean = bankConfirmationMutex.withLock {
        val memoryScope = bankInboxStore.memoryIdentity()?.scope
        if (!fullAccessGate.allowWriteOrPrompt() || debitId.equals(creditId, ignoreCase = true) ||
            amountCents !in 1L..100_000_000_000L
        ) return@withLock false
        val current = bankInboxStore.state.value.activeDrafts.firstOrNull { it.id == draft.id }
            ?: return@withLock false
        if (current.eventAtEpochSeconds != draft.eventAtEpochSeconds || current.amountCents != draft.amountCents ||
            current.transferReferenceHash != draft.transferReferenceHash || current.currency != draft.currency ||
            current.awaitsSettlement || current.possibleDuplicateOfId != null
        ) return@withLock false

        val dao = repository.dao
        val accounts = runCatching { dao.accounts() }.getOrNull() ?: return@withLock false
        val debit = accounts.firstOrNull { it.id == debitId && !it.isArchived } ?: return@withLock false
        val credit = accounts.firstOrNull { it.id == creditId && !it.isArchived } ?: return@withLock false
        val rows = runCatching { dao.transactions() }.getOrNull() ?: return@withLock false
        if (repository.dao !== dao || !data.value.prefs.currencyCode.equals(currency, ignoreCase = true) ||
            bankInboxStore.state.value.activeDrafts.firstOrNull { it.id == draft.id } != current
        ) return@withLock false

        val drafts = bankInboxStore.state.value.drafts
        val confirmed = BankTransferDraft.relatedNotices(current, drafts).filter { it.status == BankDraftStatus.CONFIRMED }
        val linkedIds = confirmed.map { it.linkedTransactionId?.lowercase() }.toSet()
        val group = if (confirmed.isEmpty()) {
            BankTransferDraft.groupId(current, debitId, creditId)
        } else {
            val (savedDebit, savedCredit) = BankTransferDraft.recordedTransfer(current, drafts, rows)
                ?: return@withLock false
            if (savedDebit.accountId != debitId || savedCredit.accountId != creditId || savedDebit.amountCents != amountCents)
                return@withLock false
            savedDebit.transferGroupId
        }
        val sourceId = if (group == draft.id) draft.id else BankTransferDraft.legId(group, credit = false)
        val destinationId = BankTransferDraft.legId(group, credit = true)
        val existing = rows.filter {
            it.id.equals(draft.id, ignoreCase = true) || it.id.equals(sourceId, ignoreCase = true) ||
                it.id.equals(destinationId, ignoreCase = true) || it.transferGroupId.equals(group, ignoreCase = true)
        }
        if (confirmed.isNotEmpty() && existing.none { it.id.lowercase() in linkedIds }) return@withLock false
        val eligible = BankAccountIdentity.eligible(accounts)
        val evidence = current.accountEvidence
        val observations = if (rememberAccounts && confirmed.isEmpty()) buildList {
            val debitKey = evidence?.debit ?: evidence?.local?.takeIf { current.direction == "out" }
            val creditKey = evidence?.credit ?: evidence?.local?.takeIf { current.direction == "in" }
            if (debitKey != null && eligible.any { it.id == debitId }) add(debitKey to debitId)
            if (creditKey != null && eligible.any { it.id == creditId }) add(creditKey to creditId)
        } else emptyList()
        val source = bankInboxStore.withAccountSnapshot { snapshot ->
            val latest = snapshot.activeDrafts.firstOrNull { it.id == current.id }
            if (latest != current || repository.dao !== dao || bankInboxStore.memoryIdentity()?.scope != memoryScope ||
                !data.value.prefs.currencyCode.equals(currency, ignoreCase = true)
            ) return@withAccountSnapshot null

            val latestConfirmed = BankTransferDraft.relatedNotices(current, snapshot.drafts)
                .filter { it.status == BankDraftStatus.CONFIRMED }
            if (latestConfirmed != confirmed) return@withAccountSnapshot null
            val route = BankAccountIdentity.transfer(current, snapshot, accounts)
            if (!route.permits(debitId, creditId, debitWasLocked, creditWasLocked) ||
                (confirmed.isNotEmpty() &&
                    !BankAccountIdentity.agreesWithRoute(current, snapshot, accounts, debitId, creditId, requiresVerifiedEvidence = false))
            ) return@withAccountSnapshot null

            if (existing.isEmpty()) {
                val input = TransactionOps.TransferInput(debitId, debit.name, creditId, credit.name, amountCents,
                    current.eventAtEpochSeconds * 1000L, done = true, notes = "")
                val legs = TransactionOps.newTransfer(input, groupId = group).map { leg ->
                    leg.copy(
                        id = if (leg.type == Amounts.TYPE_EXPENSE) sourceId else destinationId,
                        name = TransferPresentation.DEFAULT_STORED_TITLE,
                    )
                }
                if (observations.isNotEmpty()) {
                    stageLearning(current, sourceId, memoryScope, observations, null, null, current.direction, rememberMerchant = false)
                }
                if (!runCatching { dao.upsertTransactions(legs) }.isSuccess) return@withAccountSnapshot null
                legs.first()
            } else {
                if (existing.size != 2 || existing.any { !it.isTransfer || !it.isDone || it.amountCents != amountCents ||
                        !it.transferGroupId.equals(group, ignoreCase = true) }
                ) return@withAccountSnapshot null
                val out = existing.firstOrNull { it.type == Amounts.TYPE_EXPENSE && it.accountId == debitId }
                    ?: return@withAccountSnapshot null
                if (existing.none { it.type == Amounts.TYPE_INCOME && it.accountId == creditId } ||
                    (confirmed.isEmpty() && out.id != draft.id &&
                        !BankTransferDraft.areNear(out.date / 1000L, current.eventAtEpochSeconds))
                ) return@withAccountSnapshot null
                out
            }
        } ?: return@withLock false
        if (repository.dao !== dao) return@withLock false

        val snapshot = bankInboxStore.state.value
        val counterpart = BankAccountIdentity.reciprocal(current, snapshot, accounts)
        val localId = if (current.direction == "out") debitId else creditId
        val remoteId = if (current.direction == "out") creditId else debitId
        if (counterpart != null && counterpart.status != BankDraftStatus.CONFIRMED && amountCents == current.amountCents &&
            currency.equals(current.currency, ignoreCase = true) &&
            BankAccountIdentity.resolve(current, snapshot.activeAccountLinks, accounts).link?.accountId == localId &&
            BankAccountIdentity.resolve(counterpart, snapshot.activeAccountLinks, accounts).link?.accountId == remoteId
        ) {
            bankInboxStore.markConfirmed(counterpart.id, source.id,
                expectedMemoryScope = memoryScope, reinforceMemory = false)
        }
        bankInboxStore.markConfirmed(current.id, source.id, observedAccounts = observations,
            expectedMemoryScope = memoryScope, reinforceMemory = observations.isNotEmpty() && existing.isEmpty(),
            rememberMerchantMemory = false)
        true
    }

    // MARK: - Strato 4 · Abbinamento trasferimenti (§28, S-83g2)

    suspend fun reconcileBankTransferPairs(
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        pruneExpired: Boolean = false,
    ): BankTransferPairingResult {
        val accounts = runCatching { repository.dao.accounts() }.getOrElse { data.value.ledger.accounts }
        return bankInboxStore.reconcileTransferPairs(
            accounts = accounts,
            nowEpochSeconds = nowEpochSeconds,
            pruneExpired = pruneExpired,
        )
    }

    suspend fun promoteBankTransferPair(pairId: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L) {
        bankInboxStore.promoteTransferPair(pairId, nowEpochSeconds)
        reconcileBankTransferPairs(nowEpochSeconds)
    }

    suspend fun promoteDraftsAsTransferPair(
        debitDraftId: String,
        creditDraftId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ) {
        bankInboxStore.promoteDraftsAsTransferPair(debitDraftId, creditDraftId, nowEpochSeconds)
        reconcileBankTransferPairs(nowEpochSeconds)
    }

    suspend fun rejectBankTransferPair(pairId: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L) {
        bankInboxStore.rejectTransferPair(pairId, nowEpochSeconds)
        reconcileBankTransferPairs(nowEpochSeconds)
    }

    /** Conferma una coppia di trasferimento (T01, T13, T14, T21). Idempotente. */
    suspend fun confirmBankTransferPair(
        pair: BankTransferPair,
        debitId: String,
        creditId: String,
        transferAmountCents: Long,
        dateMillis: Long,
        recordFeeAsExpense: Boolean = true,
        feeCategoryName: String = "Commissioni",
        currency: String? = null,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = bankConfirmationMutex.withLock {
        if (!fullAccessGate.allowWriteOrPrompt() || debitId.equals(creditId, ignoreCase = true) ||
            transferAmountCents !in 1L..100_000_000_000L
        ) return@withLock false

        val snapshot = bankInboxStore.state.value
        // m5: ricontrolla che la coppia esista ancora nello snapshot e non sia stata rifiutata
        val snapshotPair = BankTransferPairing.pairForConfirmation(snapshot, pair, hasExistingLegs = true)
            ?: return@withLock false
        val debitDraft = snapshot.drafts.firstOrNull { it.id == snapshotPair.debitDraftId } ?: return@withLock false
        val creditDraft = snapshot.drafts.firstOrNull { it.id == snapshotPair.creditDraftId } ?: return@withLock false
        val appCurrency = data.value.prefs.currencyCode
        val effectiveCurrency = currency ?: debitDraft.currency
        if (!appCurrency.equals(effectiveCurrency, ignoreCase = true) ||
            !debitDraft.currency.equals(creditDraft.currency, ignoreCase = true)
        ) return@withLock false

        val dao = repository.dao
        val accounts = runCatching { dao.accounts() }.getOrNull() ?: return@withLock false
        val debit = accounts.firstOrNull { it.id == debitId && !it.isArchived } ?: return@withLock false
        val credit = accounts.firstOrNull { it.id == creditId && !it.isArchived } ?: return@withLock false
        val categories = runCatching { dao.categories() }.getOrElse { emptyList() }
        val rows = runCatching { dao.transactions() }.getOrNull() ?: return@withLock false
        if (repository.dao !== dao) return@withLock false

        // Rispetta §27.2: se un lato è locked verificato, non può essere sovrascritto con altro conto
        val lockedDebit = BankAccountIdentity.resolve(debitDraft, snapshot.activeAccountLinks, accounts).link?.accountId
        val lockedCredit = BankAccountIdentity.resolve(creditDraft, snapshot.activeAccountLinks, accounts).link?.accountId
        if (lockedDebit != null && !lockedDebit.equals(debitId, ignoreCase = true)) return@withLock false
        if (lockedCredit != null && !lockedCredit.equals(creditId, ignoreCase = true)) return@withLock false

        val group = BankTransferPairing.pairGroupId(snapshotPair, debitDraft, creditDraft, debit.id, credit.id)
        val debitLegId = BankTransferDraft.legId(group, credit = false)
        val creditLegId = BankTransferDraft.legId(group, credit = true)
        val feeTxId = BankTransferPairing.feeTransactionId(group)
        val feeCents = snapshotPair.feeCents?.takeIf { recordFeeAsExpense && it > 0L }

        val existingLegs = rows.filter {
            it.id.equals(debitLegId, ignoreCase = true) || it.id.equals(creditLegId, ignoreCase = true) ||
                it.transferGroupId.equals(group, ignoreCase = true)
        }
        val source: TransactionEntity
        val destination: TransactionEntity
        if (existingLegs.isEmpty()) {
            if (BankTransferPairing.pairForConfirmation(snapshot, snapshotPair, hasExistingLegs = false) == null) {
                return@withLock false
            }
            if ((debitDraft.status != BankDraftStatus.PENDING && debitDraft.status != BankDraftStatus.INCOMPLETE) ||
                (creditDraft.status != BankDraftStatus.PENDING && creditDraft.status != BankDraftStatus.INCOMPLETE)
            ) return@withLock false

            val input = TransactionOps.TransferInput(
                debit.id, debit.name, credit.id, credit.name,
                transferAmountCents, dateMillis, done = true, notes = "",
            )
            val legs = TransactionOps.newTransfer(input, groupId = group).map { leg ->
                leg.copy(
                    id = if (leg.type == Amounts.TYPE_EXPENSE) debitLegId else creditLegId,
                    name = TransferPresentation.DEFAULT_STORED_TITLE,
                )
            }
            val toUpsert = buildList {
                addAll(legs)
                if (feeCents != null && rows.none { it.id.equals(feeTxId, ignoreCase = true) }) {
                    val (catName, catIcon) = BankTransferPairing.resolveFeeCategory(
                        categories = categories,
                        preferredCategory = feeCategoryName,
                        localizedCategory = res.getString(R.string.bank_notif_transfer_fee_category),
                    )
                    add(
                        TransactionEntity(
                            id = feeTxId,
                            accountId = debit.id,
                            name = res.getString(R.string.bank_notif_transfer_fee_name),
                            amountCents = feeCents,
                            type = Amounts.TYPE_EXPENSE,
                            category = catName,
                            categoryIcon = catIcon,
                            date = dateMillis,
                            isDone = true,
                            notes = "",
                        )
                    )
                }
            }
            if (!runCatching { dao.upsertTransactions(toUpsert) }.isSuccess) return@withLock false
            source = legs.first { it.type == Amounts.TYPE_EXPENSE }
            destination = legs.first { it.type == Amounts.TYPE_INCOME }
        } else {
            if (existingLegs.size != 2 || existingLegs.any {
                    !it.isTransfer || !it.isDone || it.amountCents != transferAmountCents ||
                        !it.transferGroupId.equals(group, ignoreCase = true)
                }
            ) return@withLock false
            source = existingLegs.firstOrNull { it.type == Amounts.TYPE_EXPENSE && it.accountId == debit.id }
                ?: return@withLock false
            destination = existingLegs.firstOrNull { it.type == Amounts.TYPE_INCOME && it.accountId == credit.id }
                ?: return@withLock false
        }

        val cpKey = BankTransferPairing.primaryCounterpartyKey(debitDraft, creditDraft)
        bankInboxStore.markTransferPairConfirmed(
            pairId = pair.id,
            debitDraftId = debitDraft.id,
            creditDraftId = creditDraft.id,
            debitTransactionId = source.id,
            creditTransactionId = destination.id,
            debitAccountId = debit.id,
            creditAccountId = credit.id,
            counterpartyKey = cpKey,
            nowEpochSeconds = nowEpochSeconds,
        )
        true
    }

    /** §28.6 (T10): trasforma in trasferimento un movimento ordinario E + bozza opposta in un unico salvataggio atomico. */
    suspend fun convertSingleSideToTransfer(
        draft: BankDraftItem,
        existingTransaction: TransactionEntity,
        debitId: String,
        creditId: String,
        splitIndex: SplitIndex = data.value.splitIndex,
        modifiedRemotelyIds: Set<String> = emptySet(),
        attachmentTransactionIds: Set<String> = emptySet(),
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankTransferConversionUndoToken? = bankConfirmationMutex.withLock {
        if (!fullAccessGate.allowWriteOrPrompt() || debitId.equals(creditId, ignoreCase = true)) return@withLock null
        if (existingTransaction.isTransfer || !existingTransaction.isDone) return@withLock null
        val isReimb = runCatching { UUID.fromString(existingTransaction.id) }.getOrNull()?.let { splitIndex.isReimbursement(it) } == true
        if (splitIndex.isSplitExpense(existingTransaction.id) || isReimb) return@withLock null
        if (existingTransaction.templateId.isNotBlank() || existingTransaction.recurringFrequency.isNotBlank()) return@withLock null
        if (existingTransaction.id in attachmentTransactionIds || existingTransaction.id in modifiedRemotelyIds) return@withLock null

        val snapshot = bankInboxStore.state.value
        val current = snapshot.activeDrafts.firstOrNull { it.id == draft.id } ?: return@withLock null
        val amountCents = current.amountCents?.takeIf { it > 0L } ?: return@withLock null
        if (existingTransaction.amountCents != amountCents) return@withLock null
        if (current.direction != "in" && current.direction != "out") return@withLock null
        if (!data.value.prefs.currencyCode.equals(current.currency, ignoreCase = true)) return@withLock null

        val dao = repository.dao
        val accounts = runCatching { dao.accounts() }.getOrNull() ?: return@withLock null
        val debit = accounts.firstOrNull { it.id == debitId && !it.isArchived } ?: return@withLock null
        val credit = accounts.firstOrNull { it.id == creditId && !it.isArchived } ?: return@withLock null
        // m2: tipo e conto di E devono essere coerenti con direction/debit/credit
        if (!BankTransferPairing.isSingleSideConversionConsistent(current, existingTransaction, debit.id, credit.id)) {
            return@withLock null
        }
        val expectedLocal = if (current.direction == "in") credit.id else debit.id
        val lockedLocal = BankAccountIdentity.resolve(current, snapshot.activeAccountLinks, accounts).link?.accountId
        if (lockedLocal != null && !lockedLocal.equals(expectedLocal, ignoreCase = true)) return@withLock null

        val group = BankTransferDraft.stableId(
            "bank-transfer-convert|${existingTransaction.id.lowercase()}|${current.id.lowercase()}|${debit.id.lowercase()}|${credit.id.lowercase()}"
        )
        val debitLegId = BankTransferDraft.legId(group, credit = false)
        val creditLegId = BankTransferDraft.legId(group, credit = true)
        val dateMillis = if (current.direction == "in") existingTransaction.date else current.eventAtEpochSeconds * 1000L
        val input = TransactionOps.TransferInput(
            debit.id, debit.name, credit.id, credit.name,
            amountCents, dateMillis, done = true, notes = "",
        )
        val legs = TransactionOps.newTransfer(input, groupId = group).map { leg ->
            leg.copy(
                id = if (leg.type == Amounts.TYPE_EXPENSE) debitLegId else creditLegId,
                name = TransferPresentation.DEFAULT_STORED_TITLE,
            )
        }
        val atomic = RecurringOps.Changes(
            upsertTransactions = legs,
            deleteTransactionIds = listOf(existingTransaction.id),
        )
        if (!runCatching { dao.applyRecurring(atomic) }.isSuccess) return@withLock null

        val linkedId = if (current.direction == "in") creditLegId else debitLegId
        val memoryEventId = "convert|${current.id}|${existingTransaction.id.lowercase()}"
        val memoryScope = bankInboxStore.memoryIdentity()?.scope
        bankInboxStore.markConfirmed(
            draftId = current.id,
            linkedTransactionId = linkedId,
            expectedMemoryScope = memoryScope,
            reinforceMemory = false,
            rememberMerchantMemory = false,
            nowEpochSeconds = nowEpochSeconds,
        )
        val cp = BankTransferPairing.normalizedCounterparty(current).takeIf { it.isNotEmpty() }
        bankInboxStore.recordLearnedTransferPair(debit.id, credit.id, cp, eventId = memoryEventId, at = nowEpochSeconds)

        BankTransferConversionUndoToken(
            draftId = current.id,
            memoryEventId = memoryEventId,
            debitLegId = debitLegId,
            creditLegId = creditLegId,
            originalTransaction = existingTransaction,
        )
    }

    /** §28.6 (T10): Annulla la conversione ripristinando E in modo atomico e riportando la bozza a `PENDING`. */
    suspend fun undoTransferConversion(token: BankTransferConversionUndoToken): Boolean = bankConfirmationMutex.withLock {
        val dao = repository.dao
        // B2: verifica che entrambi i lati siano ancora presenti e che E non sia già stato ripristinato
        val rows = runCatching { dao.transactions() }.getOrNull() ?: return@withLock false
        if (!BankTransferPairing.canUndoTransferConversion(token, rows)) return@withLock false
        val atomic = RecurringOps.Changes(
            upsertTransactions = listOf(token.originalTransaction),
            deleteTransactionIds = listOf(token.debitLegId, token.creditLegId),
        )
        if (!runCatching { dao.applyRecurring(atomic) }.isSuccess) return@withLock false
        bankInboxStore.revertDraftToPending(token.draftId, undoEventId = token.memoryEventId)
        true
    }

    /** §28.6 (T12): collega una bozza bancaria a un trasferimento manuale già registrato senza creare nuovi movimenti. */
    suspend fun linkNoticeToExistingTransfer(
        draft: BankDraftItem,
        transfer: Pair<TransactionEntity, TransactionEntity>,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = bankConfirmationMutex.withLock {
        val (debit, credit) = transfer
        val fromId = debit.accountId ?: return@withLock false
        val toId = credit.accountId ?: return@withLock false
        if (!debit.isTransfer || !credit.isTransfer || !debit.isDone || !credit.isDone ||
            debit.amountCents != credit.amountCents || fromId.equals(toId, ignoreCase = true)
        ) return@withLock false

        val snapshot = bankInboxStore.state.value
        val current = snapshot.activeDrafts.firstOrNull { it.id == draft.id } ?: return@withLock false
        if (current.amountCents != debit.amountCents) return@withLock false
        if (!data.value.prefs.currencyCode.equals(current.currency, ignoreCase = true)) return@withLock false

        val accounts = runCatching { repository.dao.accounts() }.getOrNull() ?: return@withLock false
        if (!BankAccountIdentity.agreesWithRoute(current, snapshot, accounts, fromId, toId, requiresVerifiedEvidence = false)) {
            return@withLock false
        }

        val linkedId = if (current.direction == "in") credit.id else debit.id
        val memoryScope = bankInboxStore.memoryIdentity()?.scope
        bankInboxStore.markConfirmed(
            draftId = current.id,
            linkedTransactionId = linkedId,
            expectedMemoryScope = memoryScope,
            reinforceMemory = false,
            rememberMerchantMemory = false,
            nowEpochSeconds = nowEpochSeconds,
        )
        true
    }

    // Preferenze
    fun setHomeAccounts(ids: List<String>) = viewModelScope.launch { prefs.setHomeAccounts(ids) }
    fun setHomeAccountSortMode(raw: String) = viewModelScope.launch { prefs.setHomeAccountSortMode(raw) }
    fun setAccountsTabOrderJson(json: String) = viewModelScope.launch {
        prefs.setAccountsTabOrderJson(json)
        runCatching {
            repository.dao.upsertAccountOrderConfig(
                com.bucktrail.android.data.AccountOrderConfigEntity(
                    key = com.bucktrail.android.domain.AccountsTabOrderState.STORAGE_KEY,
                    payloadJson = json,
                ),
            )
        }
    }
    fun setCurrency(code: String) = viewModelScope.launch { prefs.setCurrency(code) }
    fun setShowFixedExpenses(v: Boolean) = viewModelScope.launch { prefs.setShowFixedExpenses(v) }
    fun setShowFixedIncome(v: Boolean) = viewModelScope.launch { prefs.setShowFixedIncome(v) }
    fun setSplitsIncludeInForecast(v: Boolean) = viewModelScope.launch { prefs.setSplitsIncludeInForecast(v) }
    fun setSplitsReminderDays(days: Int) = viewModelScope.launch { prefs.setSplitsReminderDays(days); refreshSplitReminders() }
    fun setOverdueConfirmDelay(raw: String) = viewModelScope.launch { prefs.setOverdueConfirmDelay(raw) }
    fun setHomeOpenCreditsExpanded(expanded: Boolean) = viewModelScope.launch { prefs.setHomeOpenCreditsExpanded(expanded) }
    fun setTxFilters(min: String, max: String, useDates: Boolean) = viewModelScope.launch { prefs.setTxFilters(min, max, useDates) }

    // Notifiche, sicurezza, demo (§4.9)
    /** Avvisi automatici: spegnerli cancella tutto il programmato. */
    fun setNotifications(enabled: Boolean) = viewModelScope.launch {
        prefs.setNotifications(enabled)
        if (enabled) {
            refreshNotifications(force = true)
            refreshSplitReminders()
        } else {
            scheduler.cancelAll(data.value.ledger.goals.map { it.id })
            splitReminders.cancelAll()
        }
    }

    /** Ripianifica le scadenze obiettivi sui dati reali. */
    fun refreshNotifications(force: Boolean = false) {
        val state = data.value
        if (!state.loaded || state.ledger.demo || !(state.prefs.notificationsEnabled || force)) return
        scheduler.rescheduleGoals(state.ledger)
    }

    /** Ricalcola al ritorno in primo piano e quando cambiano movimenti o serie, anche da sync. */
    suspend fun observeMonthlyStart(zone: ZoneId) {
        data.filter { it.loaded }.map { state ->
            state.ledger.takeIf { state.prefs.notificationsEnabled && !it.demo }
        }.distinctUntilChanged { old, new ->
            old?.transactions == new?.transactions && old?.rules == new?.rules
        }.collect { ledger ->
            if (ledger == null) scheduler.cancelMonthlyStart()
            else scheduler.scheduleMonthlyStart(ledger, java.time.ZonedDateTime.now(zone))
        }
    }

    /** Ripianifica i promemoria crediti aperti (`split-*`) sui dati reali (§6.7; no-op in modalità demo). */
    fun refreshSplitReminders() {
        val state = data.value
        if (!state.loaded) return
        viewModelScope.launch(Dispatchers.Default) {
            val ledger = repository.snapshot()
            val plan = splitReminders.buildPlan(ledger, data.value.prefs) ?: return@launch
            splitReminders.apply(plan)
        }
    }

    fun setAppLock(enabled: Boolean) = viewModelScope.launch { prefs.setAppLock(enabled) }

    fun setDemoMode(enabled: Boolean) = viewModelScope.launch {
        // S-91r: la demo parte sempre fresca e, quando si spegne, torna allo stato iniziale.
        if (enabled) {
            application.setDemoMode(true)
            application.resetDemoData()
        } else {
            application.resetDemoData()
            application.setDemoMode(false)
        }
        entitlements.refresh(isDemo = enabled, userId = session.value?.userId)
    }

    /** Rigenera i dati demo (no-op se la demo è spenta: `resetDemoData` non tocca mai il database reale). */
    fun resetDemoNow() = viewModelScope.launch { runCatching { application.resetDemoData() } }

    /**
     * Assicura che il database DEMO abbia almeno una spesa pianificata scaduta per la tappa 1.2 («Da confermare»).
     * Non tocca MAI il database reale dell'utente (`ledger.demo` deve essere true).
     */
    /** Giro «Spese divise»: la demo deve avere un credito aperto, altrimenti le tappe 3.2/3.3 non hanno ancora. */
    fun ensureDemoOpenCreditIfNeeded() = viewModelScope.launch {
        runCatching {
            val snap = repository.snapshot()
            if (!snap.demo) return@launch
            val index = snap.splitIndex(data.value.prefs.currencyCode)
            val hasOpen = index.resultsBySplitId.values.any {
                it.isValid && it.status == com.bucktrail.android.domain.SplitStatus.OPEN && it.openCredit.signum() > 0
            }
            if (!hasOpen) application.resetDemoData()
        }
    }

    fun ensureDemoOverdueExpenseIfNeeded(today: java.time.LocalDate, zone: ZoneId) = viewModelScope.launch {
        runCatching {
            val snap = repository.snapshot()
            if (!snap.demo) return@launch
            val archivedIds = snap.accounts.filter { it.isArchived }.map { it.id }.toSet()
            val delay = OverdueConfirmDelay.fromRaw(data.value.prefs.overdueConfirmDelay)
            val existing = OverduePlannedMovements.list(snap.transactions, today, zone, archivedIds, delay)
            if (existing.isNotEmpty()) return@launch
            val account = snap.accounts.firstOrNull { !it.isArchived } ?: return@launch
            val pastDate = if (delay == OverdueConfirmDelay.END_OF_MONTH || delay == OverdueConfirmDelay.NEXT_MONTH) {
                today.withDayOfMonth(1).minusDays(5)
            } else {
                today.minusDays(8)
            }
            val sampleName = res.getString(R.string.guide_demo_overdue_name)
            val tx = TransactionEntity(
                id = UUID.randomUUID().toString(),
                accountId = account.id,
                name = sampleName,
                amountCents = 3490L,
                type = Amounts.TYPE_EXPENSE,
                category = "Abbonamenti",
                categoryIcon = Categories.iconFor("Abbonamenti"),
                date = pastDate.atTime(12, 0).atZone(zone).toInstant().toEpochMilli(),
                isDone = false,
                isFixed = true,
                createdAt = System.currentTimeMillis(),
            )
            repository.dao.upsertTransactions(listOf(tx))
        }
    }

    // Esportazioni e import dati: file temporanei in cache, condivisi col foglio di sistema
    private val res get() = application.resources

    val importFlow: ImportFlowModel by lazy {
        ImportFlowModel(
            applier = application.importApplier,
            scope = viewModelScope,
            strings = ResourcesImportStrings(application.resources),
            userEmail = { session.value?.email },
            currencyCode = { data.value.prefs.currencyCode },
        )
    }

    suspend fun exportCsv(): java.io.File = withContext(Dispatchers.Default) {
        val ledger = repository.snapshot()
        val labels = CsvExport.Labels(
            listOf(R.string.data, R.string.descrizione, R.string.importo, R.string.tipo, R.string.categoria, R.string.conto, R.string.fatto, R.string.ricorrenza).map(res::getString),
            res.getString(R.string.uscita), res.getString(R.string.entrata), res.getString(R.string.si), res.getString(R.string.no),
            splitHeaders = listOf(res.getString(R.string.csv_split_role), res.getString(R.string.csv_personal_share)),
            splitExpense = res.getString(R.string.csv_split_role_expense), reimbursement = res.getString(R.string.csv_split_role_reimbursement),
        ) { categoryLabel(it, res) }
        val splitIndex = ledger.splitIndex(data.value.prefs.currencyCode)
        val text = CsvExport.build(ledger.transactionData, ledger.accounts.associate { it.id to it.name }, zone, labels, splitIndex)
        ShareFiles.write(application, CsvExport.FILE_NAME, text.toByteArray(Charsets.UTF_8))
    }

    suspend fun exportJson(): java.io.File = withContext(Dispatchers.Default) {
        val l = repository.snapshot()
        val json = JsonExport.buildV2(
            accounts = l.accounts,
            transactions = l.transactions,
            budgets = l.budgets,
            goals = l.goals,
            categories = l.categories,
            recurringRules = l.rules,
            exportedAt = Instant.now(),
            userEmail = null,
            currencyCode = data.value.prefs.currencyCode,
            splits = l.splits,
            splitPayments = l.splitPayments,
        )
        ShareFiles.write(application, JsonExport.FILE_NAME, json.toByteArray(Charsets.UTF_8))
    }

    /** Report del mese (§4.5): valuta scelta nelle Impostazioni (diverge dall'anomalia iOS #4, che usa quella di sistema). */
    suspend fun exportPdf(month: YearMonth): java.io.File? = withContext(Dispatchers.Default) {
        runCatching {
            val ledger = repository.snapshot()
            val currency = data.value.prefs.currencyCode
            val all = ledger.transactions.sortedForDisplay(zone).map { it.toData() }
            val splitIndex = ledger.splitIndex(currency)
            val byMonth = Statistics.byMonth(all, zone, splitIndex)
            val dayMonth = java.time.format.DateTimeFormatter.ofPattern("d MMM", java.util.Locale.getDefault())
            val labels = PdfReport.Labels(
                res.getString(R.string.app_name), res.getString(R.string.uscite), res.getString(R.string.entrate), res.getString(R.string.netto),
                res.getString(R.string.rispetto_al_mese_precedente), res.getString(R.string.uscite_per_categoria), res.getString(R.string.movimenti),
                openCredits = res.getString(R.string.crediti_da_recuperare),
            ) { categoryLabel(it, res) }
            val pages = PdfReport.layout(
                month, Fmt.monthYear(month), PdfReport.transactionsOf(all, month, zone, splitIndex), Statistics.prevMonthSpent(byMonth, month), labels,
                { Fmt.currency(it, currency) }, { dayMonth.format(it) }, PdfReport.openCreditOf(all, month, zone, splitIndex),
            )
            val file = ShareFiles.target(application, PdfReport.fileName(month))
            PdfRenderer.write(pages, file)
            file
        }.getOrNull()
    }

    fun setHideBalance(value: Boolean) = viewModelScope.launch { prefs.setHideBalance(value) }

    fun iconForCategory(name: String, categories: List<com.bucktrail.android.data.CategoryEntity>): String =
        categories.firstOrNull { it.name == name }?.icon ?: Categories.iconFor(name)
}
