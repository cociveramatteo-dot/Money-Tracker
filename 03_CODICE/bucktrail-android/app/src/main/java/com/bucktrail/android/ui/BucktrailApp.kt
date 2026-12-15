package com.bucktrail.android.ui

import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.zIndex
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import com.bucktrail.android.data.toData
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.bucktrail.android.R
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.export.ShareFiles
import com.bucktrail.android.notifications.rememberNotificationPermission
import com.bucktrail.android.ui.components.DemoBanner
import com.bucktrail.android.ui.components.SyncBanner
import com.bucktrail.android.ui.screens.AccountSettings
import com.bucktrail.android.ui.screens.AuthActions
import com.bucktrail.android.ui.screens.AuthFlow
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import com.bucktrail.android.ui.screens.AuditLogSheet
import com.bucktrail.android.ui.screens.StatisticsActions
import com.bucktrail.android.ui.screens.StatisticsScreen
import kotlinx.coroutines.launch
import java.time.YearMonth
import com.bucktrail.android.ui.components.FabButton
import com.bucktrail.android.ui.components.FloatingTabBar
import com.bucktrail.android.ui.shortcuts.TabShortcut
import com.bucktrail.android.ui.components.Tab
import com.bucktrail.android.ui.forms.AddAccountForm
import com.bucktrail.android.ui.forms.AddTransferForm
import com.bucktrail.android.ui.forms.CategoryManagementSheet
import com.bucktrail.android.ui.forms.AddTransactionForm
import com.bucktrail.android.ui.screens.AccountActions
import com.bucktrail.android.ui.screens.AccountsScreen
import com.bucktrail.android.ui.screens.BudgetHistorySheet
import com.bucktrail.android.ui.screens.PlanActions
import com.bucktrail.android.ui.screens.PlanScreen
import com.bucktrail.android.ui.forms.AddBudgetForm
import com.bucktrail.android.ui.forms.AddGoalForm
import com.bucktrail.android.ui.screens.RecurrenceEditorSheet
import com.bucktrail.android.ui.screens.HomeAccountOrderSheet
import com.bucktrail.android.ui.screens.MovementActions
import com.bucktrail.android.ui.screens.SettingsActions
import com.bucktrail.android.ui.screens.AdvancedProtectionSheet
import com.bucktrail.android.ui.screens.SettingsSheet
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.UndoBar
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.ui.screens.HomeScreen
import com.bucktrail.android.ui.screens.MovementsScreen
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.ui.splits.AddSplitPaymentSheet
import com.bucktrail.android.ui.splits.MarkForReimbursementSheet
import com.bucktrail.android.ui.splits.PendingSplitDeletion
import com.bucktrail.android.ui.splits.SplitDeletionDialogs
import com.bucktrail.android.ui.splits.SplitDetailActions
import com.bucktrail.android.ui.splits.SplitDetailScreen
import com.bucktrail.android.ui.splits.SplitPeopleScreen
import androidx.compose.runtime.CompositionLocalProvider
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideChapterId
import com.bucktrail.android.ui.guide.GuideController
import com.bucktrail.android.ui.guide.GuideFeatures
import com.bucktrail.android.ui.guide.GuideGettingStartedProgress
import com.bucktrail.android.ui.guide.GuideHostOverlay
import com.bucktrail.android.ui.guide.GuideHubSheet
import com.bucktrail.android.ui.guide.GuidePrefsStore
import com.bucktrail.android.ui.guide.GuideTipAction
import com.bucktrail.android.ui.guide.GuideTourGesture
import com.bucktrail.android.ui.guide.GuideTourHost
import com.bucktrail.android.ui.components.FabMenu
import com.bucktrail.android.ui.components.SavedCheckOverlay
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.LocalGuideHost
import com.bucktrail.android.ui.guide.WelcomeDialog
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import kotlinx.coroutines.delay
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** Radice dell'app: 5 tab con tab bar flottante, FAB contestuale e form a pagina intera. */
@Composable
fun BucktrailApp(vm: AppViewModel = viewModel()) {
    val c = Bt.colors
    val data by vm.data.collectAsStateWithLifecycle()
    val undo by vm.undo.collectAsStateWithLifecycle()
    val owner = LocalLifecycleOwner.current
    val clock by produceState(LocalDate.now() to ZoneId.systemDefault(), owner) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) { value = LocalDate.now() to ZoneId.systemDefault(); delay(30_000) }
        }
    }
    val (today, zone) = clock
    var tab by rememberSaveable { mutableStateOf(Tab.Home) }
    // "tx:new" | "tx:<id>" | "transfer:new" | "transfer:<id>" | "account:new" | "account:<id>" | null
    var editor by rememberSaveable { mutableStateOf<String?>(null) }
    var settingsOpen by rememberSaveable { mutableStateOf(false) }
    var learnedMemoryOpen by rememberSaveable { mutableStateOf(false) }
    var bankInboxOpen by rememberSaveable { mutableStateOf(false) }
    var bankSetupOpen by rememberSaveable { mutableStateOf(false) }
    var bankMemoryOpen by rememberSaveable { mutableStateOf(false) }
    var bankLinkedAccountsOpen by rememberSaveable { mutableStateOf(false) }
    var bankLinkedAccountsFromEditor by rememberSaveable { mutableStateOf(false) }
    val bankSnapshot by vm.bankInboxStore.state.collectAsStateWithLifecycle()
    var bankLinkedAccountId by rememberSaveable { mutableStateOf<String?>(null) }
    var bankLinkedAccountsFromInbox by rememberSaveable { mutableStateOf(false) }
    var homeOrderOpen by rememberSaveable { mutableStateOf(false) }
    var whatIfOpen by rememberSaveable { mutableStateOf(false) }
    var categoriesOpen by rememberSaveable { mutableStateOf(false) }
    var pendingTransferDelete by remember { mutableStateOf<TransactionEntity?>(null) }
    var pendingSplitDeletion by remember { mutableStateOf<PendingSplitDeletion?>(null) }
    var selectedSplitId by rememberSaveable { mutableStateOf<String?>(null) }
    var splitPeopleOpen by rememberSaveable { mutableStateOf(false) }
    var markingTxId by rememberSaveable { mutableStateOf<String?>(null) }
    var paymentTarget by remember { mutableStateOf<Triple<String, String, UUID?>?>(null) }
    var requestedMovementsSection by remember { mutableStateOf<MovementSection?>(null) }
    var fabMenu by remember { mutableStateOf(false) }
    var openPanel by remember { mutableStateOf<Tab?>(null) }
    var requestedShortcut by remember { mutableStateOf<TabShortcut?>(null) }
    var planSegment by rememberSaveable { mutableStateOf(0) }
    var planMonth by rememberSaveable { mutableStateOf(0) }
    var historyOpen by rememberSaveable { mutableStateOf(false) }
    var auditOpen by rememberSaveable { mutableStateOf(false) }
    var authOpen by rememberSaveable { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    val session by vm.session.collectAsStateWithLifecycle()
    val syncStatus by vm.syncStatus.collectAsStateWithLifecycle()
    val needsSyncDecision by vm.needsSyncDecision.collectAsStateWithLifecycle()
    val deleteConfirmation by vm.syncDeleteConfirmation.collectAsStateWithLifecycle()
    LaunchedEffect(session) { if (session != null) authOpen = false }
    var statsMonth by rememberSaveable { mutableStateOf(0) }
    var generatingPdf by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val guideController = remember(context) { GuideController(GuidePrefsStore(context.applicationContext), scope) }
    androidx.compose.runtime.DisposableEffect(guideController) {
        if (GuideFeatures.isRunningInstrumentationTest) {
            GuideFeatures.activeControllerForTest = guideController
        }
        onDispose {
            if (GuideFeatures.activeControllerForTest === guideController) {
                GuideFeatures.activeControllerForTest = null
            }
        }
    }
    var guideHubOpen by rememberSaveable { mutableStateOf(false) }
    var addTxPreselectSplit by rememberSaveable { mutableStateOf(false) }
    var homeOpenRecorded by remember { mutableStateOf(false) }
    var recurrence by remember { mutableStateOf<com.bucktrail.android.data.RecurringOps.Selection?>(null) }
    var searching by remember { mutableStateOf(false) }
    val labels = mapOf(
        Tab.Home to stringResource(R.string.home), Tab.Movements to stringResource(R.string.movimenti),
        Tab.Statistics to stringResource(R.string.statistiche), Tab.Plan to stringResource(R.string.pianifica), Tab.Accounts to stringResource(R.string.conti),
    )
    val fabDescription = when (tab) {
        Tab.Home, Tab.Movements -> stringResource(R.string.nuovo_movimento)
        Tab.Plan -> stringResource(if (planSegment == 0) R.string.nuovo_budget else R.string.nuovo_obiettivo)
        Tab.Accounts -> stringResource(R.string.nuovo_conto)
        Tab.Statistics -> ""
    }
    val fabVisible = tab != Tab.Statistics && !(tab == Tab.Movements && searching) && openPanel != Tab.Statistics
    val ledger = data.ledger
    val protectionUser = session?.userId
    val protectionSync = if (com.bucktrail.android.BuildConfig.E2E_ENABLED &&
        protectionUser != null && data.loaded && !ledger.demo
    ) vm.protectionSync else null
    val protection = protectionSync?.protection?.collectAsStateWithLifecycle()?.value
        ?.takeIf { it.userId == protectionUser }
    var protectionOpen by remember(protectionUser) { mutableStateOf(false) }
    var unlockOpen by remember(protectionUser) { mutableStateOf(false) }
    var unlockPrompted by rememberSaveable(protectionUser) { mutableStateOf(false) }
    if (protectionSync != null) {
        LaunchedEffect(protection?.lockReason, protectionOpen) {
            if (protection?.lockReason != null && !unlockPrompted && !protectionOpen) {
                unlockPrompted = true
                unlockOpen = true
            }
        }
    } else if (protectionOpen || unlockOpen) {
        LaunchedEffect(Unit) { protectionOpen = false; unlockOpen = false }
    }
    val writeGate = vm.fullAccessGate
    val openEditor: (String) -> Unit = { target -> writeGate.guardWrite { editor = target } }
    val selectRecurrence: (com.bucktrail.android.data.RecurringOps.Selection) -> Unit = { selection ->
        writeGate.guardWrite { recurrence = selection }
    }
    val edit: (TransactionEntity) -> Unit = edit@ { t ->
        if (!writeGate.allowWriteOrPrompt()) return@edit
        if (t.isTransfer) {
            if (TransactionOps.twinsOf(t, ledger.transactions, zone).isNotEmpty()) editor = "transfer:${t.id}"
        } else {
            val resolved = com.bucktrail.android.data.RecurringOps.resolve(t, ledger.rules, zone)
            if (resolved != null) {
                recurrence = resolved
            } else {
                editor = "tx:${t.id}"
            }
        }
    }
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }
    var pendingPostpone by remember { mutableStateOf<TransactionEntity?>(null) }
    var reschedulingTx by remember { mutableStateOf<TransactionEntity?>(null) }
    val res = context.resources
    // R-09: OGNI eliminazione passa per l'alert nativo con titolo «Elimina», descrizione specifica e tasto rosso.
    val requestDelete: (TransactionEntity) -> Unit = delete@ { t ->
        if (!writeGate.allowWriteOrPrompt()) return@delete
        val transferTwin = TransactionOps.twinsOf(t, ledger.transactions, zone).singleOrNull()
        if (transferTwin != null) {
            pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.transfer(
                t = t,
                allTransactions = ledger.transactions,
                accounts = ledger.accounts,
                currency = data.prefs.currencyCode,
                hidden = data.prefs.hideBalance,
                zone = zone,
                res = res,
            ) {
                vm.deleteConfirmedTransfer(t.id, transferTwin.id)
            }
        } else {
            val resolvedRule = com.bucktrail.android.data.RecurringOps.resolve(t, ledger.rules, zone)
            if (resolvedRule != null) {
                recurrence = resolvedRule
            } else when (val plan = vm.inspectTransactionDeletion(t)) {
                SplitDeletion.TransactionDeletionPlan.Standard -> {
                    pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.transaction(
                        t = t,
                        currency = data.prefs.currencyCode,
                        hidden = data.prefs.hideBalance,
                        zone = zone,
                        res = res,
                    ) { vm.deleteTransactions(listOf(t)) }
                }
                is SplitDeletion.TransactionDeletionPlan.SplitExpenseWithReimbursements -> {
                    pendingSplitDeletion = PendingSplitDeletion.SplitExpenseWithReimbursements(
                        expenseId = plan.expenseId,
                        splitIds = plan.splitIds,
                        paymentIds = plan.paymentIds,
                        linkedReimbursementTxIds = plan.linkedReimbursementTxIds,
                    )
                }
                is SplitDeletion.TransactionDeletionPlan.SplitExpenseWithoutMoneyReimbursements -> {
                    pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.transaction(
                        t = t,
                        currency = data.prefs.currencyCode,
                        hidden = data.prefs.hideBalance,
                        zone = zone,
                        res = res,
                    ) {
                        vm.deleteSplitExpense(
                            expenseId = plan.expenseId,
                            splitIds = plan.splitIds,
                            paymentIds = plan.paymentIds,
                            linkedReimbursementTxIds = emptyList(),
                            choice = SplitDeletion.ExpenseDeletionChoice.KEEP_REIMBURSEMENTS,
                        )
                    }
                }
                is SplitDeletion.TransactionDeletionPlan.Reimbursement -> {
                    pendingSplitDeletion = PendingSplitDeletion.Reimbursement(
                        transactionId = plan.transactionId,
                        paymentIds = plan.paymentIds,
                        payerName = plan.payerName,
                        expenseName = plan.expenseName,
                        creditAfterDeletion = plan.creditAfterDeletion,
                    )
                }
                is SplitDeletion.TransactionDeletionPlan.OrphanReimbursement -> {
                    pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.transaction(
                        t = t,
                        currency = data.prefs.currencyCode,
                        hidden = data.prefs.hideBalance,
                        zone = zone,
                        res = res,
                    ) { vm.deleteReimbursementTransaction(plan.transactionId, plan.paymentIds) }
                }
            }
        }
    }
    val openSplit: (UUID) -> Unit = { selectedSplitId = it.toString() }
    val openMarkForReimbursement: (TransactionEntity) -> Unit = { t -> writeGate.guardWrite { markingTxId = t.id } }
    val requestPostpone: (TransactionEntity) -> Unit = { t -> writeGate.guardWrite { pendingPostpone = t } }
    val toggleDone: (TransactionEntity) -> Unit = { t ->
        if (!t.isDone) {
            guideController.tips.recordAction(GuideTipAction.CONFIRMED_OVERDUE)
            guideController.handleInteractiveGesture(GuideTourGesture.CONFIRM_OVERDUE)
        }
        vm.toggleDone(t)
        if (!t.isDone) com.bucktrail.android.ui.components.SavedPulse.saved()
    }
    val openRecurrence: (TransactionEntity) -> Unit = { t ->
        com.bucktrail.android.data.RecurringOps.resolve(t, ledger.rules, zone)?.let(selectRecurrence) ?: requestDelete(t)
    }
    val presentedPaywall by vm.fullAccessGate.presentedPaywall.collectAsStateWithLifecycle()
    val justUnlocked by vm.entitlements.justUnlockedReason.collectAsStateWithLifecycle()
    val accessState by vm.entitlements.access.collectAsStateWithLifecycle()
    LaunchedEffect(presentedPaywall) {
        if (presentedPaywall != null) guideController.paywallShownInSession = true
    }
    LaunchedEffect(guideController.loaded, data.loaded, ledger.demo) {
        if (guideController.loaded && data.loaded && !ledger.demo && !homeOpenRecorded) {
            homeOpenRecorded = true
            guideController.tips.recordHomeOpen()
        }
    }
    // Override deterministici per i test UI di S-91a
    LaunchedEffect(guideController.loaded, data.loaded) {
        if (!guideController.loaded || !data.loaded) return@LaunchedEffect
        if (GuideFeatures.forcedOpenGuidaInTest) {
            GuideFeatures.forcedOpenGuidaInTest = false
            guideHubOpen = true
        }
        GuideFeatures.forcedTourChapterInTest?.let { ch ->
            GuideFeatures.forcedTourChapterInTest = null
            guideController.startChapter(ch, ledger.demo, vm::setDemoMode)
        }
        GuideFeatures.forcedMapIdInTest?.let { mapId ->
            GuideFeatures.forcedMapIdInTest = null
            guideController.openMap(mapId)
        }
    }
    // Orchestrazione comandi di navigazione dal Giro guidato e dalle Mappe
    LaunchedEffect(guideController.requestedTab) {
        guideController.requestedTab?.let { target ->
            tab = target
            searching = false
            guideController.requestedTab = null
        }
    }
    LaunchedEffect(guideController.requestedPlanningSegment) {
        guideController.requestedPlanningSegment?.let { seg ->
            planSegment = seg
            guideController.requestedPlanningSegment = null
        }
    }
    LaunchedEffect(guideController.requestedDismissSheetsToken) {
        if (guideController.requestedDismissSheetsToken > 0) {
            editor = null
            addTxPreselectSplit = false
            whatIfOpen = false
            settingsOpen = false
            guideHubOpen = false
            homeOrderOpen = false
            categoriesOpen = false
            selectedSplitId = null
            splitPeopleOpen = false
            historyOpen = false
            auditOpen = false
            bankInboxOpen = false
            bankSetupOpen = false
            bankLinkedAccountsOpen = false
            bankMemoryOpen = false
        }
    }
    LaunchedEffect(guideController.requestedOpenAddTransaction) {
        if (guideController.requestedOpenAddTransaction) {
            addTxPreselectSplit = guideController.requestedAddTxPreselectSplit
            editor = "tx:new"
            guideController.requestedOpenAddTransaction = false
        }
    }
    LaunchedEffect(guideController.requestedOpenWhatIf) {
        if (guideController.requestedOpenWhatIf) {
            whatIfOpen = true
            guideController.requestedOpenWhatIf = false
        }
    }
    LaunchedEffect(guideController.requestedEditFirstAccount, ledger.accounts.size) {
        if (guideController.requestedEditFirstAccount) {
            val firstAcc = ledger.accounts.firstOrNull { !it.isArchived }
            if (firstAcc != null) {
                editor = "account:${firstAcc.id}"
                guideController.requestedEditFirstAccount = false
            }
        }
    }
    LaunchedEffect(guideController.requestedOpenFirstSplitDetail, ledger.splits.size) {
        if (guideController.requestedOpenFirstSplitDetail) {
            val firstSplit = data.splitIndex.resultsBySplitId.values
                .firstOrNull { it.isValid && it.status == com.bucktrail.android.domain.SplitStatus.OPEN }
                ?.splitId
                ?: ledger.splits.firstOrNull()?.id?.let { runCatching { UUID.fromString(it) }.getOrNull() }
            if (firstSplit != null) {
                selectedSplitId = firstSplit.toString()
                guideController.requestedOpenFirstSplitDetail = false
            }
        }
    }
    LaunchedEffect(guideController.requestedOpenSettings) {
        if (guideController.requestedOpenSettings) {
            settingsOpen = true
            guideController.requestedOpenSettings = false
        }
    }
    LaunchedEffect(guideController.requestedOpenGuida) {
        if (guideController.requestedOpenGuida) {
            guideHubOpen = true
            guideController.requestedOpenGuida = false
        }
    }
    // Le Mappe si aprono sempre sui dati demo (S-91r): ogni elemento numerato esiste a prescindere dai dati dell'utente.
    SideEffect {
        guideController.demoIsOn = { ledger.demo }
        guideController.setDemo = { vm.setDemoMode(it) }
        guideController.demoReset = { vm.resetDemoNow() }
    }
    LaunchedEffect(guideController.tourPreparationNonce, ledger.demo) {
        if (guideController.tourPreparationNonce > 0 && ledger.demo) {
            vm.resetDemoNow().join()
            vm.ensureDemoOverdueExpenseIfNeeded(today, zone).join()
            if (guideController.activeChapter == GuideChapterId.SPLITS) vm.ensureDemoOpenCreditIfNeeded().join()
        }
    }
    val isModalSheetOpen = editor != null || settingsOpen || guideHubOpen || whatIfOpen || homeOrderOpen ||
        categoriesOpen || selectedSplitId != null || splitPeopleOpen || historyOpen || auditOpen || authOpen ||
        recurrence != null || bankInboxOpen || bankSetupOpen || bankLinkedAccountsOpen || bankMemoryOpen
    val isPaywallOpen = presentedPaywall != null
    // La mappa «?» si chiude da sola (come «Chiudi», demo compresa) se cambio scheda o chiudo Impostazioni.
    LaunchedEffect(tab) {
        val m = guideController.activeMap
        if (m != null && m.host == GuideTourHost.ROOT && m.tab != null && m.tab != tab) guideController.closeMap()
    }
    LaunchedEffect(settingsOpen) {
        if (!settingsOpen && guideController.activeMap?.host == GuideTourHost.SETTINGS) guideController.closeMap()
    }
    val gettingStartedProgress = remember(
        guideController.completedChapters,
        guideController.hasTriedWhatIf,
        guideController.gettingStartedOverrides,
        ledger.accounts,
        ledger.transactions,
    ) {
        val auto = GuideGettingStartedProgress(
            didCompleteBasicsTour = GuideChapterId.BASICS in guideController.completedChapters,
            hasAccount = ledger.accounts.any { !it.isArchived },
            hasExpense = ledger.transactions.any { it.type == com.bucktrail.android.domain.Amounts.TYPE_EXPENSE && !it.isTransfer },
            hasPlannedOrFixed = ledger.transactions.any { !it.isDone || it.isFixed || it.recurringFrequency.isNotEmpty() || it.templateId.isNotEmpty() },
            hasTriedWhatIf = guideController.hasTriedWhatIf,
        )
        guideController.applyOverrides(auto)
    }
    var primiPassiExpanded by rememberSaveable { mutableStateOf(false) }
    var primiPassiLinger by remember { mutableStateOf(false) }
    LaunchedEffect(gettingStartedProgress.isAllDone, ledger.demo) {
        if (gettingStartedProgress.isAllDone && !ledger.demo && !guideController.isGettingStartedDismissed) {
            primiPassiLinger = true
            kotlinx.coroutines.delay(1800)
            primiPassiLinger = false
            guideController.dismissGettingStarted()
        }
    }
    // copie mancanti delle serie: all'avvio, a ogni cambio giorno e quando cambiano le regole
    LaunchedEffect(data.loaded, today, ledger.rules.size) { vm.materializeDue() }

    // Permesso notifiche al primo avvio (la preferenza non esiste ancora) e ripianificazione degli avvisi programmati.
    val askNotifications = rememberNotificationPermission { vm.setNotifications(it) }
    LaunchedEffect(data.loaded, data.prefs.notificationsDecided) { if (data.loaded && !data.prefs.notificationsDecided) askNotifications() }
    LaunchedEffect(owner, today, zone) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) { vm.observeMonthlyStart(zone) }
    }
    LaunchedEffect(data.loaded, today, data.prefs.notificationsEnabled, ledger.demo) { vm.refreshNotifications() }
    LaunchedEffect(
        data.loaded, today, ledger.splits, ledger.splitPayments, ledger.transactions,
        data.prefs.notificationsEnabled, data.prefs.splitsReminderDays, data.prefs.hideBalance, data.prefs.currencyCode, ledger.demo,
    ) { vm.refreshSplitReminders() }

    CompositionLocalProvider(
        LocalGuideController provides guideController,
        LocalGuideHost provides GuideTourHost.ROOT,
    ) {
    Box(Modifier.fillMaxSize().background(c.paper)) {
    Column(Modifier.fillMaxSize().background(c.paper).wrapContentWidth(androidx.compose.ui.Alignment.CenterHorizontally).widthIn(max = 640.dp).fillMaxSize().then(if (ledger.demo) Modifier.statusBarsPadding() else Modifier)) {
    if (ledger.demo) DemoBanner()
    Box(Modifier.fillMaxWidth().weight(1f)) {
        Refreshable(enabled = session != null && !ledger.demo, refreshing = refreshing, onRefresh = { scope.launch { refreshing = true; vm.refresh(); refreshing = false } }) {
        when (tab) {
            Tab.Home -> HomeScreen(data, today, zone,
                onToggleHide = {
                    guideController.handleInteractiveGesture(GuideTourGesture.TAP_EYE)
                    vm.setHideBalance(!data.prefs.hideBalance)
                },
                onEdit = edit, onDelete = requestDelete,
                onSeeAllMovements = { tab = Tab.Movements }, onManageAccounts = { tab = Tab.Accounts },
                onOpenSettings = { settingsOpen = true }, onOpenAccountOrder = { homeOrderOpen = true },
                onOpenTransfer = { openEditor("transfer:new") },
                onToggleDone = toggleDone,
                onPostpone = requestPostpone,
                onToggleOpenCreditsExpanded = { expanded ->
                    if (expanded) guideController.handleInteractiveGesture(GuideTourGesture.TAP_OPEN_CREDITS)
                    vm.setHomeOpenCreditsExpanded(expanded)
                },
                onOpenSplit = openSplit,
                onOpenReimbursements = { requestedMovementsSection = MovementSection.ToReimburse; tab = Tab.Movements },
                onOpenSplitPeople = { splitPeopleOpen = true },
                onMarkForReimbursement = openMarkForReimbursement,
                onAddFirstExpense = {
                    writeGate.guardWrite {
                        if (ledger.accounts.none { !it.isArchived }) editor = "account:new" else editor = "tx:new"
                    }
                },
                onStartDemoTour = { guideController.openTourChapterPicker(ledger.demo, vm::setDemoMode) },
                onOpenQuickAddGuide = { guideHubOpen = true },
                onOpenWalletGuide = { bankSetupOpen = true },
                onAddAccountFromGettingStarted = { openEditor("account:new") },
                onAddPlannedFromGettingStarted = { openEditor("tx:new") },
                isPaywallOpen = isPaywallOpen,
                isModalSheetOpen = isModalSheetOpen,
                topBanner = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        com.bucktrail.android.store.ui.StoreHomeBanner(
                            repository = vm.entitlements,
                            onOpenPaywall = { vm.fullAccessGate.openPaywall(it) },
                            modifier = Modifier.padding(horizontal = Dim.screenMargin.dp),
                        )
                        com.bucktrail.android.banknotif.ui.BankHomeBanner(
                            store = vm.bankInboxStore,
                            onOpenInbox = { bankInboxOpen = true },
                            modifier = Modifier.padding(horizontal = Dim.screenMargin.dp),
                        )
                    }
                })
            Tab.Movements -> MovementsScreen(
                data, today, zone,
                requestedShortcut = requestedShortcut,
                onConsumeShortcut = { requestedShortcut = null },
                actions = MovementActions(
                    onEdit = { t ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_MOVEMENT_ROW)
                        edit(t)
                    },
                    onDelete = { t ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_MOVEMENT_ROW)
                        guideController.handleInteractiveGesture(GuideTourGesture.SWIPE_MOVEMENT_LEFT)
                        requestDelete(t)
                    },
                    onToggleDone = toggleDone,
                    onSetFilters = vm::setTxFilters,
                    onSettings = { settingsOpen = true },
                    onRecurrence = openRecurrence,
                    onSelectRule = selectRecurrence,
                    onOpenSplit = openSplit,
                    onOpenSplitPeople = { splitPeopleOpen = true },
                    onMarkForReimbursement = openMarkForReimbursement,
                    onPostpone = requestPostpone,
                ),
                onSearchActiveChange = { searching = it },
                requestedSection = requestedMovementsSection,
                onConsumeRequestedSection = { requestedMovementsSection = null },
                onAddMovement = {
                    writeGate.guardWrite {
                        if (ledger.accounts.none { !it.isArchived }) editor = "account:new" else editor = "tx:new"
                    }
                },
                isPaywallOpen = isPaywallOpen,
                isModalSheetOpen = isModalSheetOpen,
            )
            Tab.Statistics -> StatisticsScreen(
                data, today, zone, statsMonth, { statsMonth = it }, generatingPdf,
                StatisticsActions(
                    onSettings = { settingsOpen = true },
                    onPdf = {
                        scope.launch {
                            generatingPdf = true
                            val file = vm.exportPdf(YearMonth.from(today).plusMonths(statsMonth.toLong()))
                            generatingPdf = false
                            if (file != null) ShareFiles.share(context, file, "application/pdf")
                        }
                    },
                    onEditTransaction = edit,
                    onDeleteTransaction = requestDelete,
                ),
                onWatchDemoFromHabits = { guideController.openTourChapterPicker(ledger.demo, vm::setDemoMode) },
                isPaywallOpen = isPaywallOpen,
                isModalSheetOpen = isModalSheetOpen,
            )
            Tab.Plan -> PlanScreen(
                data, today, zone, planSegment, { planSegment = it }, planMonth, { planMonth = it },
                PlanActions(
                    onSettings = { settingsOpen = true },
                    onAddBudget = { openEditor("budget:new") },
                    onAddGoal = { openEditor("goal:new") },
                    onEditGoal = { openEditor("goal:${it.id}") },
                    onDeleteBudget = { b ->
                        writeGate.guardWrite {
                            pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.budget(
                                b = b, accounts = ledger.accounts, currency = data.prefs.currencyCode, hidden = data.prefs.hideBalance, res = res
                            ) { vm.deleteBudget(b) }
                        }
                    },
                    onDeleteGoal = { g ->
                        writeGate.guardWrite {
                            pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.goal(
                                g = g, currency = data.prefs.currencyCode, hidden = data.prefs.hideBalance, res = res
                            ) { vm.deleteGoal(g) }
                        }
                    },
                ),
            )
            Tab.Accounts -> AccountsScreen(
                data, AccountActions(
                    onAdd = { openEditor("account:new") },
                    onEdit = { a ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_ACCOUNT_ROW)
                        openEditor("account:${a.id}")
                    },
                    onDelete = { a ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_ACCOUNT_ROW)
                        guideController.handleInteractiveGesture(GuideTourGesture.SWIPE_ACCOUNT_LEFT)
                        vm.deleteAccount(a)
                    },
                    onArchive = { a, v ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_ACCOUNT_ROW)
                        vm.setAccountArchived(a, v)
                    },
                    onExclude = { a, v ->
                        guideController.tips.recordAction(GuideTipAction.INTERACTED_ACCOUNT_ROW)
                        vm.setAccountExcluded(a, v)
                    },
                    onSettings = { settingsOpen = true },
                    onSaveOrderJson = vm::setAccountsTabOrderJson,
                    allowDelete = {
                        guideController.handleInteractiveGesture(GuideTourGesture.SWIPE_ACCOUNT_LEFT)
                        writeGate.allowWriteOrPrompt()
                    },
                ),
                today = today,
                zone = zone,
                bankSnapshot = bankSnapshot,
                isPaywallOpen = isPaywallOpen,
                isModalSheetOpen = isModalSheetOpen,
            )
        }
        }
        if (session != null && !ledger.demo) SyncBanner(syncStatus, Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 8.dp))
        fun perform(shortcut: TabShortcut) {
            openPanel = null
            searching = false
            when (shortcut) {
                TabShortcut.WhatIf -> {
                    // Nella tappa «prova» il tocco fa solo avanzare il giro.
                    if (guideController.currentStep?.expectedGesture == GuideTourGesture.TAP_WHAT_IF) {
                        guideController.handleInteractiveGesture(GuideTourGesture.TAP_WHAT_IF)
                    } else {
                        guideController.markTriedWhatIf()
                        tab = Tab.Home
                        whatIfOpen = true
                    }
                }
                TabShortcut.Reimburse -> { requestedMovementsSection = MovementSection.ToReimburse; tab = Tab.Movements }
                TabShortcut.Search, TabShortcut.ToConfirm, TabShortcut.FixedExpenses, TabShortcut.FixedIncome -> {
                    requestedShortcut = shortcut
                    tab = Tab.Movements
                }
                TabShortcut.NewBudget -> { tab = Tab.Plan; planSegment = 0; openEditor("budget:new") }
                TabShortcut.NewGoal -> { tab = Tab.Plan; planSegment = 1; openEditor("goal:new") }
                TabShortcut.BudgetHistory -> { tab = Tab.Plan; planSegment = 0; historyOpen = true }
                TabShortcut.NewAccount -> { tab = Tab.Accounts; openEditor("account:new") }
                TabShortcut.Transfer -> openEditor("transfer:new")
            }
        }
        LaunchedEffect(tab) { openPanel = null }
        LaunchedEffect(guideController.requestedDismissSheetsToken) { openPanel = null }
        LaunchedEffect(guideController.guidePanel) { openPanel = guideController.guidePanel }
        androidx.activity.compose.BackHandler(openPanel != null) { openPanel = null }
        // Velo sotto il pannello: un tocco fuori lo richiude.
        androidx.compose.animation.AnimatedVisibility(openPanel != null, enter = androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.fadeOut()) {
            Box(
                Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.28f))
                    .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) { openPanel = null }
                    .testTag("shortcutPanelDismiss"),
            )
        }
        FloatingTabBar(
            selected = tab,
            openPanel = openPanel,
            labels = labels,
            onSelect = { tab = it; searching = false },
            onOpenPanel = { fabMenu = false; openPanel = it },
            onClosePanel = { openPanel = null },
            modifier = Modifier.align(Alignment.BottomCenter),
            showsAdd = fabVisible,
        )
        // Durante la chiusura il pannello conserva il contenuto dell'ultima scheda aperta.
        var lastPanel by remember { mutableStateOf(Tab.Home) }
        openPanel?.let { lastPanel = it }
        androidx.compose.animation.AnimatedVisibility(
            openPanel != null,
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding()
                .padding(start = Dim.tabBarSideMargin.dp, end = (Dim.tabBarSideMargin + if (fabVisible) Dim.fabSize + Dim.tabBarGap else 0).dp, bottom = (Dim.tabBarBottom + Dim.tabBarHeight + 10).dp),
            enter = androidx.compose.animation.fadeIn() + androidx.compose.animation.slideInVertically(androidx.compose.animation.core.spring(dampingRatio = 0.82f, stiffness = 380f)) { it / 4 },
            exit = androidx.compose.animation.fadeOut() + androidx.compose.animation.slideOutVertically { it / 4 },
        ) {
            val archivedIds = ledger.accounts.filter { it.isArchived }.map { it.id }.toSet()
            com.bucktrail.android.ui.shortcuts.TabShortcutPanel(
                tab = lastPanel,
                title = labels.getValue(lastPanel),
                overdueCount = if (lastPanel == Tab.Movements) OverduePlannedMovements.list(ledger.transactions, today, zone, archivedIds, OverdueConfirmDelay.fromRaw(data.prefs.overdueConfirmDelay)).size else 0,
                hasSplits = ledger.splits.isNotEmpty(),
                demo = ledger.demo,
                onSelect = ::perform,
                onClose = { openPanel = null },
            )
        }
        // «Primi passi» come tendina dal basso (S-91r): si alza e si abbassa, X per chiudere, sparisce da sola a fine lista.
        val psSpec = androidx.compose.animation.core.spring<androidx.compose.ui.unit.Dp>(dampingRatio = 0.85f, stiffness = 300f)
        // Il «+» ora è sulla riga della barra: «Primi passi» sta sopra, a tutta larghezza.
        val psStart = 12.dp
        val psEnd = 12.dp
        val psBottom = (Dim.tabBarReserved + 4).dp
        if ((guideController.shouldShowGettingStartedCard(gettingStartedProgress, ledger.demo) || primiPassiLinger) &&
            !guideController.isTourActive && guideController.activeMap == null && !isModalSheetOpen && openPanel == null
        ) {
            com.bucktrail.android.ui.guide.GuideGettingStartedCard(
                progress = gettingStartedProgress,
                panel = true,
                expanded = primiPassiExpanded,
                onToggleExpanded = { primiPassiExpanded = !primiPassiExpanded },
                onToggle = { id, done -> guideController.setGettingStartedStep(id, done) },
                onDismiss = { guideController.dismissGettingStarted() },
                onStartTour = { guideController.openTourChapterPicker(ledger.demo, vm::setDemoMode) },
                onAddAccount = { tab = Tab.Accounts },
                onAddExpense = { writeGate.guardWrite { editor = if (ledger.accounts.none { !it.isArchived }) "account:new" else "tx:new" } },
                onAddPlanned = { writeGate.guardWrite { editor = "tx:new" } },
                onOpenWhatIf = {
                    guideController.markTriedWhatIf()
                    whatIfOpen = true
                },
                // Chiusa: pillola a sinistra del «+» (stessa altezza e stessi margini). Aperta: sopra la tab bar, copre il «+».
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .zIndex(2f)
                    .navigationBarsPadding()
                    .padding(start = psStart, end = psEnd, bottom = psBottom),
            )
        }
        undo?.let { u ->
            UndoBar(
                stringResource(if (u.series) R.string.serie_eliminata else if (u.transactions.size > 1) R.string.movimenti_eliminati else R.string.movimento_eliminato), stringResource(R.string.annulla), u.key,
                onAction = vm::undoDelete, onTimeout = { vm.dismissUndo(u.key) },
                modifier = Modifier.align(Alignment.BottomStart).navigationBarsPadding().padding(start = Dim.cardMargin.dp, end = 96.dp, bottom = (Dim.tabBarReserved + 6).dp),
            )
        }
        androidx.compose.runtime.LaunchedEffect(tab) { fabMenu = false }
        SavedCheckOverlay()
        FabMenu(
            open = fabMenu && fabVisible,
            onDismiss = { fabMenu = false },
            items = listOf(
                Triple(stringResource(R.string.spesa_entrata), com.bucktrail.android.ui.components.SfIcons.forName("plus.circle")) { fabMenu = false; openEditor("tx:new") },
                Triple(stringResource(R.string.trasferimento_tra_conti), com.bucktrail.android.ui.components.SfIcons.forName("arrow.left.arrow.right")) { fabMenu = false; openEditor("transfer:new") },
            ),
        )
        Box(
            Modifier
                .align(Alignment.BottomEnd)
                .navigationBarsPadding()
                // Centrato sulla barra, che è più alta di lui.
                .padding(end = Dim.fabEnd.dp, bottom = (Dim.fabBottom + (Dim.tabBarHeight - Dim.fabSize) / 2).dp)
                .guideAnchor(GuideAnchorId.FAB_BUTTON, cornerRadiusDp = 20f, paddingDp = 6f),
        ) {
            FabButton(fabDescription, fabVisible, open = fabMenu, onClick = {
                writeGate.guardWrite {
                    when (tab) {
                        Tab.Home, Tab.Movements -> if (ledger.accounts.none { !it.isArchived }) editor = "account:new" else fabMenu = !fabMenu
                        Tab.Accounts -> editor = "account:new"
                        Tab.Plan -> editor = if (planSegment == 0) "budget:new" else "goal:new"
                        else -> Unit
                    }
                }
            })
        }
    }
    }
    // Overlay edge-to-edge (copre status bar, DemoBanner, tab bar e navigation bar)
    GuideHostOverlay(
        host = GuideTourHost.ROOT,
        isDemoMode = ledger.demo,
        onSetDemoMode = vm::setDemoMode,
    )
    }

    if (splitPeopleOpen) {
        SplitPeopleScreen(
            data = data,
            today = today,
            zone = zone,
            onSelectSplit = openSplit,
            onClose = { splitPeopleOpen = false },
        )
    }

    selectedSplitId?.let { idStr ->
        val splitUuid = runCatching { UUID.fromString(idStr) }.getOrNull()
        if (splitUuid == null) {
            LaunchedEffect(idStr) { selectedSplitId = null }
        } else {
            SplitDetailScreen(
                splitId = splitUuid,
                data = data,
                today = today,
                zone = zone,
                actions = SplitDetailActions(
                    onEditExpense = edit,
                    onRecordPayment = { s, exp, _, pid ->
                        writeGate.guardWrite { paymentTarget = Triple(s.id, exp.id, pid) }
                    },
                    onSetParticipantSettled = vm::setParticipantSettled,
                    onSettleAllRemaining = vm::settleAllRemaining,
                    onReopenAllManualSettled = vm::reopenAllManualSettled,
                    onSetArchived = vm::setSplitArchived,
                    onDeletePayment = vm::deleteSplitPayment,
                    onDeleteDuplicates = vm::deleteDuplicateSplits,
                ),
                onClose = { selectedSplitId = null },
                onSetDemoMode = vm::setDemoMode,
            )
        }
    }

    paymentTarget?.let { (sId, expId, initialPid) ->
        val splitEntity = ledger.splits.firstOrNull { it.id.equals(sId, ignoreCase = true) }
        val expenseEntity = ledger.transactions.firstOrNull { it.id.equals(expId, ignoreCase = true) }
        val splitUuid = runCatching { UUID.fromString(sId) }.getOrNull()
        val splitResult = splitUuid?.let { data.splitIndex.result(it) }
        if (splitEntity == null || expenseEntity == null || splitResult == null) {
            LaunchedEffect(sId) { paymentTarget = null }
        } else {
            AddSplitPaymentSheet(
                split = splitEntity,
                expense = expenseEntity,
                result = splitResult,
                accounts = ledger.accounts,
                currencyCode = data.prefs.currencyCode,
                today = today,
                zone = zone,
                initialParticipantId = initialPid,
                onCreateCashAccount = vm::createCashAccount,
                onSave = vm::saveReimbursementPayment,
                onClose = { paymentTarget = null },
            )
        }
    }

    markingTxId?.let { txId ->
        val tx = ledger.transactions.firstOrNull { it.id == txId }
        if (tx == null) {
            LaunchedEffect(txId) { markingTxId = null }
        } else {
            MarkForReimbursementSheet(
                transaction = tx,
                splits = ledger.splits,
                currencyCode = data.prefs.currencyCode,
                hideBalance = data.prefs.hideBalance,
                today = today,
                zone = zone,
                onSaveSplit = vm::saveSplitOnly,
                onClose = { markingTxId = null },
            )
        }
    }

    val noopClose = { editor = null; addTxPreselectSplit = false }
    when (val e = editor) {
        null -> Unit
        "account:new" -> AddAccountForm(null, java.math.BigDecimal.ZERO, false, null, ledger.categories, data.prefs.currencyCode,
            onSave = { vm.saveAccount(it.account, it.adjustment, it.threshold, it.addToHome, it.bankConnection, it.allowBankReading, it.bankLinks, it.walletEnabled, it.walletCustomLast4, it.walletDigits, it.walletMoveConflicts) }, onClose = noopClose,
            bankStore = vm.bankInboxStore, onOpenBankSetup = { bankSetupOpen = true }, allAccounts = ledger.accounts,
            isDemoMode = ledger.demo, onSetDemoMode = vm::setDemoMode)
        "budget:new" -> AddBudgetForm(
            java.time.YearMonth.from(today).plusMonths(planMonth.toLong()), ledger.categories, ledger.accounts, data.prefs.currencyCode,
            onSave = { vm.saveBudget(it) }, onClose = noopClose,
        )
        "goal:new" -> AddGoalForm(null, data.prefs.currencyCode, today, zone, onSave = { vm.saveGoal(it) }, onClose = noopClose)
        "tx:new" -> TransactionEditor(null, data, vm, today, zone, { categoriesOpen = true }, noopClose,
            initialSplitSelected = addTxPreselectSplit,
            onManualSaved = { isSplit ->
                if (!ledger.demo) {
                    guideController.tips.recordManualMovementSaved()
                    if (isSplit) guideController.tips.recordAction(GuideTipAction.SAVED_SPLIT_EXPENSE)
                }
            },
        )
        "transfer:new" -> AddTransferForm(null, null, ledger.accounts, data.prefs.currencyCode, today, zone, onSave = { vm.saveTransactions(it).also { ok -> if (ok) com.bucktrail.android.ui.components.SavedPulse.saved(transfer = true) } }, onClose = noopClose)
        else -> when {
            e.startsWith("goal:") -> {
                val goal = ledger.goals.firstOrNull { it.id == e.removePrefix("goal:") }
                if (goal == null) LaunchedEffect(Unit) { editor = null }
                else AddGoalForm(goal, data.prefs.currencyCode, today, zone, onSave = { vm.saveGoal(it) }, onClose = noopClose)
            }
            e.startsWith("account:") -> {
                val account = ledger.accounts.firstOrNull { it.id == e.removePrefix("account:") }
                if (account == null) LaunchedEffect(Unit) { editor = null } else {
                    val txs = ledger.transactionData
                    AddAccountForm(
                        account, Balance.current(account.toData(), txs), ledger.transactions.any { it.accountId == account.id },
                        data.prefs.balanceThresholds[account.id], ledger.categories, data.prefs.currencyCode,
                        onSave = {
                            if (it.adjustment != null) guideController.tips.recordAction(GuideTipAction.ADJUSTED_ACCOUNT_BALANCE)
                            vm.saveAccount(it.account, it.adjustment, it.threshold, false, it.bankConnection, it.allowBankReading, it.bankLinks, it.walletEnabled, it.walletCustomLast4, it.walletDigits, it.walletMoveConflicts)
                        }, onClose = noopClose,
                        onOpenBankSetup = { bankSetupOpen = true },
                        bankStore = vm.bankInboxStore,
                        legacyBankLink = account.id in data.prefs.accountBankNotifIds,
                        onManageBankConnection = {
                            bankLinkedAccountId = account.id
                            bankLinkedAccountsFromEditor = true
                            bankLinkedAccountsOpen = true
                        },
                        allAccounts = ledger.accounts,
                        isDemoMode = ledger.demo,
                        onSetDemoMode = vm::setDemoMode,
                    )
                }
            }
            e.startsWith("transfer:") -> {
                val leg = ledger.transactions.firstOrNull { it.id == e.removePrefix("transfer:") }
                val twin = leg?.let { TransactionOps.twinsOf(it, ledger.transactions, zone).singleOrNull() }
                if (leg == null || twin == null) LaunchedEffect(Unit) { editor = null } else {
                    val (outLeg, inLeg) = if (leg.type == com.bucktrail.android.domain.Amounts.TYPE_EXPENSE) leg to twin else twin to leg
                    AddTransferForm(outLeg, inLeg, ledger.accounts, data.prefs.currencyCode, today, zone, onSave = { vm.updateExistingTransfer(it).also { ok -> if (ok) com.bucktrail.android.ui.components.SavedPulse.saved(transfer = true) } }, onClose = noopClose)
                }
            }
            else -> {
                val existing = ledger.transactions.firstOrNull { it.id == e.removePrefix("tx:") }
                if (existing != null) TransactionEditor(existing, data, vm, today, zone, { categoriesOpen = true }, noopClose)
                else LaunchedEffect(Unit) { editor = null }
            }
        }
    }

    recurrence?.let { sel ->
        RecurrenceEditorSheet(sel, ledger.accounts, ledger.categories, zone, apply = { vm.applyRecurrence(it, sel.rule, sel.occurrence.originalDate) }, onClose = { recurrence = null })
    }
    if (historyOpen) BudgetHistorySheet(data, today, zone) { historyOpen = false }
    if (settingsOpen) SettingsSheet(
        data, SettingsActions(
            vm::setCurrency, vm::setShowFixedExpenses, vm::setShowFixedIncome, vm::setNotifications, vm::setAppLock,
            vm::setDemoMode, { runCatching { vm.exportCsv() }.getOrNull() }, { runCatching { vm.exportJson() }.getOrNull() },
            onSetSplitsIncludeInForecast = vm::setSplitsIncludeInForecast,
            onSetSplitsReminderDays = vm::setSplitsReminderDays,
            onSetOverdueConfirmDelay = vm::setOverdueConfirmDelay,
            onOpenBankSetup = { settingsOpen = false; bankSetupOpen = true },
            onOpenAudit = { auditOpen = true }, onClose = { settingsOpen = false },
        ),
        AccountSettings(
            email = session?.email,
            configured = vm.syncConfigured,
            onSignIn = { authOpen = true },
            onSignOut = { vm.signOut().join() },
            onDelete = { vm.deleteAccount() },
            providers = session?.providers.orEmpty(),
            onChangePassword = vm::changePassword,
            onSendReset = vm::resetPassword,
        ),
        protection = protection, onProtection = { protectionOpen = true }, importFlow = vm.importFlow,
        storeSection = {
            com.bucktrail.android.store.ui.StoreSettingsSection(
                repository = vm.entitlements,
                onOpenPaywall = {
                    settingsOpen = false
                    vm.fullAccessGate.openPaywall(com.bucktrail.android.store.PaywallContext.SETTINGS_UPGRADE)
                },
            )
        },
        onOpenLearnedMemory = if (com.bucktrail.android.banknotif.BankFeatureFlags.memoryPanelEnabled) {
            { learnedMemoryOpen = true }
        } else null,
        onOpenGuide = { guideHubOpen = true },
        bankSection = {
            com.bucktrail.android.banknotif.ui.BankSettingsSection(
                store = vm.bankInboxStore,
                onOpenInbox = { settingsOpen = false; bankInboxOpen = true },
                onOpenSetup = { settingsOpen = false; bankSetupOpen = true },
                onOpenMemory = { settingsOpen = false; bankMemoryOpen = true },
                onOpenLinkedAccounts = {
                    settingsOpen = false
                    bankLinkedAccountId = null
                    bankLinkedAccountsFromInbox = false
                    bankLinkedAccountsOpen = true
                },
            )
        },
    )
    if (com.bucktrail.android.banknotif.BankFeatureFlags.memoryPanelEnabled && settingsOpen && learnedMemoryOpen) {
        vm.bankInboxStore.memoryIdentity()?.let { identity ->
            androidx.compose.runtime.key(identity) {
                com.bucktrail.android.ui.screens.MemorySettingsScreen(vm.bankInboxStore, identity, data.ledger) {
                    learnedMemoryOpen = false
                }
            }
        }
    }
    if ((protectionOpen || unlockOpen) && protectionSync != null && protectionUser != null) {
        androidx.compose.runtime.key(protectionUser) {
            AdvancedProtectionSheet(protectionSync, protectionUser, protection, unlockInitially = unlockOpen,
                onSignOut = { vm.signOut() }) {
                protectionOpen = false
                unlockOpen = false
            }
        }
    }
    if (authOpen && session == null) AuthFlow(
        AuthActions(
            signIn = vm::signIn,
            signUp = vm::signUp,
            resetPassword = vm::resetPassword,
            onClose = { authOpen = false },
            signInWithGoogle = vm::signInWithGoogle,
            startAppleSignIn = vm::startAppleSignIn,
            lastLoginMethod = vm::lastLoginMethod,
        ),
    )
    if (needsSyncDecision) BtAlert(
        stringResource(R.string.sync_decisione_titolo), stringResource(R.string.sync_decisione_messaggio), stringResource(R.string.sync_usa_cloud),
        onConfirm = { vm.resolveSyncDecision(true) }, onDismiss = { vm.resolveSyncDecision(false) }, dismissLabel = stringResource(R.string.annulla), destructive = false,
        modifier = Modifier.testTag("alert_syncDecision"),
    )
    deleteConfirmation?.let { c ->
        BtAlert(
            stringResource(R.string.sync_cancella_titolo), stringResource(R.string.sync_cancella_messaggio, c.deletions, c.baseline), stringResource(R.string.sync_cancella_conferma),
            onConfirm = { vm.resolveSyncDeleteConfirmation(true) }, onDismiss = { vm.resolveSyncDeleteConfirmation(false) }, dismissLabel = stringResource(R.string.sync_ripristina),
            modifier = Modifier.testTag("alert_syncDeleteConfirmation"),
        )
    }
    if (auditOpen) {
        val app = context.applicationContext as com.bucktrail.android.BucktrailApplication
        AuditLogSheet(
            load = { app.auditLog.readAll() },
            onRestore = { entry -> vm.restoreAuditEntry(entry) },
            onClose = { auditOpen = false },
        )
    }
    if (homeOrderOpen) {
        val balances = remember(ledger.accounts, ledger.transactions) {
            val txs = ledger.transactionData
            Balance.included(ledger.accountData).associate { it.id to Balance.current(it, txs) }
        }
        HomeAccountOrderSheet(
            ledger.accounts.filter { it.id in balances }.sortedByDescending { balances[it.id] }, data.prefs.homeAccountIds,
            onSave = vm::setHomeAccounts, onClose = { homeOrderOpen = false },
            balances = balances,
            currency = data.prefs.currencyCode,
            initialSortMode = data.prefs.homeAccountSortMode,
            onSaveSortMode = vm::setHomeAccountSortMode,
        )
    }
    if (whatIfOpen) {
        val baselines = remember(
            ledger.accounts,
            ledger.transactions,
            ledger.splits,
            ledger.splitPayments,
            data.prefs.currencyCode,
            data.prefs.splitsIncludeInForecast,
            today,
            zone,
        ) {
            val txs = ledger.transactionData
            val accs = ledger.accountData
            val proj = com.bucktrail.android.domain.HomeProjection.make(accs, txs, today, zone)
            val balances = Balance.included(accs).associate { it.id to Balance.current(it, txs) }
            WhatIfScenario.baselines(
                ledger.accounts,
                ledger.transactions,
                proj,
                balances,
                today,
                zone,
                data.splitIndex,
                data.prefs.splitsIncludeInForecast,
            )
        }
        com.bucktrail.android.ui.screens.WhatIfSheet(
            baselines = baselines,
            currency = data.prefs.currencyCode,
            hidden = data.prefs.hideBalance,
            onClose = { whatIfOpen = false },
            isDemoMode = ledger.demo,
            onSetDemoMode = vm::setDemoMode,
        )
    }
    if (categoriesOpen) CategoryManagementSheet(
        ledger.categories, usageCount = { name -> ledger.transactions.count { it.category == name } },
        onSave = { cat, name, icon -> vm.saveCategory(cat, name, icon) }, onDelete = { vm.deleteCategory(it) }, onClose = { categoriesOpen = false },
    )
    com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    SplitDeletionDialogs(
        pending = pendingSplitDeletion,
        currencyCode = data.prefs.currencyCode,
        hideBalance = data.prefs.hideBalance,
        onDeleteExpense = { pending, choice ->
            pendingSplitDeletion = null
            vm.deleteSplitExpense(
                expenseId = pending.expenseId,
                splitIds = pending.splitIds,
                paymentIds = pending.paymentIds,
                linkedReimbursementTxIds = pending.linkedReimbursementTxIds,
                choice = choice,
            )
        },
        onDeleteReimbursement = { pending ->
            pendingSplitDeletion = null
            vm.deleteReimbursementTransaction(pending.transactionId, pending.paymentIds)
        },
        onDismiss = { pendingSplitDeletion = null },
    )

    // S-92g: Paywall P1-P5 & Thank You dialog
    LaunchedEffect(accessState) {
        if (accessState == com.bucktrail.android.store.AccessState.Expired && !vm.entitlements.hasShownExpiredModal()) {
            vm.entitlements.markExpiredModalShown()
            vm.fullAccessGate.openPaywall(com.bucktrail.android.store.PaywallContext.EXPIRED)
        }
    }
    presentedPaywall?.let { paywallCtx ->
        com.bucktrail.android.store.ui.StorePaywallModal(
            context = paywallCtx,
            repository = vm.entitlements,
            userId = session?.userId,
            onDismiss = { vm.fullAccessGate.dismissPaywall() },
            onTryDemo = { vm.setDemoMode(true) },
            onOpenExport = { settingsOpen = true },
        )
    }
    justUnlocked?.let { reason ->
        com.bucktrail.android.store.ui.StoreThankYouDialog(
            reason = reason,
            onDismiss = { vm.entitlements.consumeThankYou() },
        )
    }
    if (bankInboxOpen) {
        com.bucktrail.android.banknotif.ui.BankInboxModal(
            store = vm.bankInboxStore,
            accounts = ledger.accounts,
            categories = ledger.categories,
            currencyCode = data.prefs.currencyCode,
            isDemo = ledger.demo,
            transactions = ledger.transactions,
            onConfirmDraft = { d, n, c, dir, cat, acc, cur, remA, remM, lock ->
                vm.confirmBankDraft(d, n, c, dir, cat, acc, cur, remA, remM, lock)
            },
            onConfirmDraftExtended = vm::confirmBankDraft,
            onConfirmTransfer = vm::confirmBankTransfer,
            onManageAssociation = { accountId ->
                bankInboxOpen = false
                bankLinkedAccountId = accountId
                bankLinkedAccountsFromInbox = true
                bankLinkedAccountsOpen = true
            },
            onOpenSetup = { bankInboxOpen = false; bankSetupOpen = true },
            onDismiss = { bankInboxOpen = false },
            splitIndex = data.splitIndex,
            onConfirmTransferPair = { pair, debitId, creditId, amountCents, dateMillis, recordFee ->
                vm.confirmBankTransferPair(pair, debitId, creditId, amountCents, dateMillis, recordFeeAsExpense = recordFee)
            },
            onConvertSingleSideToTransfer = { draft, existing, debitId, creditId ->
                vm.convertSingleSideToTransfer(draft, existing, debitId, creditId)
            },
            onUndoTransferConversion = vm::undoTransferConversion,
            onLinkNoticeToExistingTransfer = { draft, transfer ->
                vm.linkNoticeToExistingTransfer(draft, transfer)
            },
            splits = ledger.splits,
            onConfirmRefund = vm::confirmBankRefund,
        )
    }
    if (bankLinkedAccountsOpen) {
        if (com.bucktrail.android.banknotif.BankFeatureFlags.genericNotificationsEnabled) {
            com.bucktrail.android.banknotif.ui.BankLinkedAccountsModal(
                store = vm.bankInboxStore,
                accounts = ledger.accounts,
                initialAccountId = bankLinkedAccountId,
                onSaveLink = vm::saveBankAccountLink,
                onSaveConnection = vm::saveBankConnection,
                onOpenSetup = { bankSetupOpen = true },
                legacyBankLinks = data.prefs.accountBankNotifIds,
                onDismiss = {
                    bankLinkedAccountsOpen = false
                    when {
                        bankLinkedAccountsFromEditor -> bankLinkedAccountsFromEditor = false
                        bankLinkedAccountsFromInbox -> bankInboxOpen = true
                        else -> settingsOpen = true
                    }
                },
            )
        } else {
            com.bucktrail.android.banknotif.ui.WalletLinkedAccountsModal(
                store = vm.bankInboxStore,
                accounts = ledger.accounts,
                initialAccountId = bankLinkedAccountId,
                onDismiss = {
                    bankLinkedAccountsOpen = false
                    when {
                        bankLinkedAccountsFromEditor -> bankLinkedAccountsFromEditor = false
                        bankLinkedAccountsFromInbox -> bankInboxOpen = true
                        else -> settingsOpen = true
                    }
                },
            )
        }
    }
    if (bankSetupOpen) {
        com.bucktrail.android.banknotif.ui.BankAndroidSetupModal(
            store = vm.bankInboxStore,
            onDismiss = { bankSetupOpen = false },
        )
    }
    if (bankMemoryOpen) {
        com.bucktrail.android.banknotif.ui.BankMerchantMemoryModal(
            store = vm.bankInboxStore,
            onDismiss = { bankMemoryOpen = false },
        )
    }
    pendingPostpone?.let { tx ->
        com.bucktrail.android.ui.components.PostponeOverdueDialog(
            transactionName = tx.name,
            onReschedule = {
                pendingPostpone = null
                reschedulingTx = tx
            },
            onDelete = {
                pendingPostpone = null
                requestDelete(tx)
            },
            onDismiss = { pendingPostpone = null },
        )
    }
    reschedulingTx?.let { tx ->
        com.bucktrail.android.ui.components.RescheduleDateSheet(
            transactionName = tx.name,
            originalDate = java.time.Instant.ofEpochMilli(tx.date).atZone(zone).toLocalDate(),
            today = today,
            onSave = { newDate -> vm.rescheduleTransaction(tx, newDate, zone) },
            onClose = { reschedulingTx = null },
        )
    }

    // Centro Guida (S-91a)
    if (guideHubOpen) {
        GuideHubSheet(
            progress = gettingStartedProgress,
            isDemoMode = ledger.demo,
            onSetDemoMode = vm::setDemoMode,
            onOpenWalletSetup = { settingsOpen = false; bankSetupOpen = true },
            onCloseSettingsAndGuide = { guideHubOpen = false; settingsOpen = false },
            onClose = { guideHubOpen = false },
        )
    }

    // Benvenuto iniziale (una volta per installazione, S-91a)
    if (guideController.shouldShowInitialWelcome || guideController.isPresentingWelcome) {
        WelcomeDialog(onFinish = { guideController.markWelcomeSeen() })
    }
    }
}

@Composable
private fun TransactionEditor(
    existing: TransactionEntity?, data: AppData, vm: AppViewModel, today: LocalDate, zone: ZoneId, onManageCategories: () -> Unit, onClose: () -> Unit,
    initialSplitSelected: Boolean = false,
    onManualSaved: (Boolean) -> Unit = {},
) {
    val ledger = data.ledger
    AddTransactionForm(
        existing = existing,
        accounts = ledger.accounts,
        categories = ledger.categories,
        history = ledger.transactions,
        splits = ledger.splits,
        splitPayments = ledger.splitPayments,
        currency = data.prefs.currencyCode,
        today = today,
        zone = zone,
        classify = vm::classify,
        memoryCategory = vm::rememberedCategory,
        memoryAccount = vm::rememberedAccount,
        memoryAmountCents = vm::rememberedAmountCents,
        memoryScope = vm.bankInboxStore.memoryIdentity()?.scope,
        onManageCategories = onManageCategories,
        onUnlinkReimbursement = vm::unlinkReimbursement,
        onSave = { t, frequency, splitAction ->
            val ok = vm.saveTransactionWithSplit(t, frequency, splitAction, isNew = existing == null)
            if (ok) com.bucktrail.android.ui.components.SavedPulse.saved()
            if (ok && existing == null) onManualSaved(splitAction is com.bucktrail.android.ui.forms.SplitSaveAction.Upsert)
            ok
        },
        onClose = onClose,
        initialSplitSelected = initialSplitSelected,
        isDemoMode = ledger.demo,
        onSetDemoMode = vm::setDemoMode,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Refreshable(enabled: Boolean, refreshing: Boolean, onRefresh: () -> Unit, content: @Composable () -> Unit) {
    if (enabled) PullToRefreshBox(refreshing, onRefresh, Modifier.fillMaxSize()) { content() } else content()
}
