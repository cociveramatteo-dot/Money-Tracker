package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.BuildConfig
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankTransferDraft
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.BankListenerRuntime
import com.bucktrail.android.banknotif.KnownBankApps
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.math.BigDecimal

@Composable
fun BankHomeBanner(
    store: BankInboxStore,
    onOpenInbox: () -> Unit,
    modifier: Modifier = Modifier
) {
    val snap by store.state.collectAsStateWithLifecycle()
    val count = snap.activeDrafts.size
    if (count <= 0) return
    val c = Bt.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 10.dp)
            .testTag("bank_home_banner"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = if (count == 1) {
                    stringResource(R.string.bank_notif_home_banner_title_one)
                } else {
                    stringResource(R.string.bank_notif_home_banner_title, count)
                },
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = c.ink
            )
            Text(
                text = stringResource(R.string.bank_notif_beta_caption),
                style = Typo.caption,
                color = c.smoke
            )
        }
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(999.dp))
                .background(c.accent)
                .clickable(onClick = onOpenInbox)
                .padding(horizontal = 12.dp, vertical = 6.dp)
        ) {
            Text(
                text = stringResource(R.string.bank_notif_review_cta),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.onAccent
            )
        }
    }
}

@Composable
fun BankSettingsSection(
    store: BankInboxStore,
    onOpenInbox: () -> Unit,
    onOpenSetup: () -> Unit,
    onOpenMemory: () -> Unit
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    var showDisableAlert by remember { mutableStateOf(false) }
    var showClearAlert by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text(
            text = stringResource(R.string.bank_notif_settings_section),
            style = Typo.sectionTitle,
            color = c.ink
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = stringResource(R.string.bank_notif_enable_toggle),
                style = Typo.rowName,
                color = c.ink,
                modifier = Modifier.weight(1f)
            )
            Switch(
                checked = snap.enabled,
                onCheckedChange = { next ->
                    if (!next && snap.activeDrafts.isNotEmpty()) {
                        showDisableAlert = true
                    } else {
                        scope.launch { store.setEnabled(next) }
                    }
                }
            )
        }
        SettingsLinkRow(
            title = stringResource(R.string.bank_notif_open_inbox),
            trailing = "${snap.activeDrafts.size}",
            onClick = onOpenInbox
        )
        SettingsLinkRow(
            title = stringResource(R.string.bank_notif_open_guide_cta),
            trailing = "",
            onClick = onOpenSetup
        )
        SettingsLinkRow(
            title = stringResource(R.string.bank_notif_merchant_memory_row),
            trailing = "${snap.merchantMemory.size}",
            onClick = onOpenMemory
        )
        if (snap.drafts.isNotEmpty() || snap.merchantMemory.isNotEmpty()) {
            Text(
                text = stringResource(R.string.bank_notif_clear_all),
                style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                color = c.danger,
                modifier = Modifier
                    .clickable { showClearAlert = true }
                    .padding(vertical = 4.dp)
            )
        }
    }

    if (showDisableAlert) {
        AlertDialog(
            onDismissRequest = { showDisableAlert = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.bank_notif_disable_title), color = c.ink) },
            confirmButton = {
                Text(
                    text = stringResource(R.string.bank_notif_delete_drafts),
                    color = c.danger,
                    modifier = Modifier.clickable {
                        showDisableAlert = false
                        scope.launch { store.setEnabled(false, clearDraftsOnDisable = true) }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.bank_notif_keep_drafts),
                    color = c.accent,
                    modifier = Modifier.clickable {
                        showDisableAlert = false
                        scope.launch { store.setEnabled(false, clearDraftsOnDisable = false) }
                    }.padding(8.dp)
                )
            }
        )
    }
    if (showClearAlert) {
        AlertDialog(
            onDismissRequest = { showClearAlert = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.bank_notif_clear_all), color = c.ink) },
            confirmButton = {
                Text(
                    text = stringResource(R.string.elimina),
                    color = c.danger,
                    modifier = Modifier.clickable {
                        showClearAlert = false
                        scope.launch { store.clearAll() }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.annulla),
                    color = c.smoke,
                    modifier = Modifier.clickable { showClearAlert = false }.padding(8.dp)
                )
            }
        )
    }
}

@Composable
private fun SettingsLinkRow(title: String, trailing: String, onClick: () -> Unit) {
    val c = Bt.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 6.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, style = Typo.rowName, color = c.ink)
        Text(if (trailing.isNotBlank()) "$trailing ›" else "›", style = Typo.secondary, color = c.smoke)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankInboxModal(
    store: BankInboxStore,
    accounts: List<AccountEntity>,
    categories: List<CategoryEntity>,
    currencyCode: String,
    isDemo: Boolean,
    transactions: List<com.bucktrail.android.data.TransactionEntity> = emptyList(),
    onConfirmDraft: suspend (
        draft: BankDraftItem,
        name: String,
        amountCents: Long,
        direction: String,
        categoryName: String,
        accountId: String?,
        enteredCurrency: String?,
        rememberAccount: Boolean,
        rememberMerchant: Boolean
    ) -> Boolean,
    onConfirmTransfer: suspend (BankDraftItem, Long, String, String, String) -> Boolean,
    onOpenSetup: () -> Unit,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val res = LocalContext.current.resources
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }
    val activeAccounts = remember(accounts) { accounts.filter { !it.isArchived } }
    var editingDraft by remember { mutableStateOf<BankDraftItem?>(null) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.bank_notif_inbox_title), style = Typo.sectionTitle, color = c.ink)
                Text(
                    text = stringResource(R.string.bank_notif_guide_short),
                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                    color = c.accent,
                    modifier = Modifier.clickable(onClick = onOpenSetup)
                )
            }

            if (snap.activeDrafts.isEmpty()) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(c.surface)
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(stringResource(R.string.bank_notif_empty_title), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                    Text(stringResource(R.string.bank_notif_empty_body), style = Typo.secondary, color = c.smoke)
                }
            } else {
                for (draft in snap.activeDrafts) {
                    val ownTransfer = draft.suggestsOwnTransfer || BankTransferDraft.counterpart(draft, snap.drafts) != null
                    val linkedAcc = activeAccounts.firstOrNull { it.id.equals(draft.suggestedAccountId, ignoreCase = true) }
                    val txMatch = if (ownTransfer || draft.txMatchDismissed || draft.status != BankDraftStatus.PENDING ||
                        draft.foreignAmount(currencyCode) != null) null
                        else remember(draft.id, transactions) { findTransactionMatch(draft, transactions) }
                    val canQuickConfirm = draft.status == BankDraftStatus.PENDING && draft.transferReferenceHash == null && !ownTransfer && !draft.preauthSuspect &&
                        draft.foreignAmount(currencyCode) == null &&
                        draft.direction != "unknown" &&
                        (draft.amountCents ?: 0L) > 0L &&
                        linkedAcc != null &&
                        draft.possibleDuplicateOfId == null &&
                        txMatch == null

                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(c.surface)
                            .border(1.dp, c.divider, RoundedCornerShape(18.dp))
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(Modifier.weight(1f)) {
                                Text(if (ownTransfer) stringResource(R.string.trasferimento) else draft.displayName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                                val dirLabel = when (draft.direction) {
                                    "in" -> stringResource(R.string.entrata)
                                    "out" -> stringResource(R.string.uscita)
                                    else -> stringResource(R.string.bank_notif_direction_unknown)
                                }
                                Text(
                                    "$dirLabel · ${draft.sourceLabel}${draft.last4?.let { " ••$it" }.orEmpty()}",
                                    style = Typo.caption,
                                    color = c.smoke
                                )
                            }
                            Text(
                                text = draft.foreignAmount(currencyCode)
                                    ?: draft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) }
                                    ?: stringResource(R.string.bank_notif_amount_missing),
                                style = Typo.rowAmount,
                                color = if (draft.direction == "in") c.accent else c.ink
                            )
                        }

                        if (draft.awaitsSettlement) {
                            WarningBadge(stringResource(R.string.bank_notif_awaits_settlement))
                        } else if (draft.preauthSuspect) {
                            WarningBadge(stringResource(R.string.bank_notif_preauth_warning))
                        }
                        draft.foreignAmount(currencyCode)?.let { fx ->
                            WarningBadge(stringResource(R.string.bank_notif_fx_notice, fx))
                        }
                        if (draft.possibleDuplicateOfId != null) {
                            WarningBadge(stringResource(R.string.bank_notif_possible_dup))
                        }

                        if (txMatch != null) {
                            WarningBadge(stringResource(R.string.bank_notif_dup_badge) + " · " + txMatch.name)
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (txMatch != null) {
                                SmallPill(stringResource(R.string.bank_notif_dup_is_this), primary = false) {
                                    scope.launch { store.markConfirmed(draft.id, txMatch.id) }
                                }
                                SmallPill(stringResource(R.string.bank_notif_dup_is_other), primary = true) {
                                    scope.launch { store.dismissTransactionMatch(draft.id) }
                                }
                            } else if (draft.possibleDuplicateOfId != null) {
                                SmallPill(stringResource(R.string.bank_notif_is_duplicate), primary = false) {
                                    scope.launch { store.dismissDraft(draft.id) }
                                }
                                SmallPill(stringResource(R.string.bank_notif_is_separate), primary = true) {
                                    scope.launch { store.clearPossibleDuplicateFlag(draft.id) }
                                }
                            } else {
                                if (canQuickConfirm && draft.amountCents != null) {
                                    SmallPill(stringResource(R.string.bank_notif_confirm_cta), primary = true) {
                                        scope.launch {
                                            onConfirmDraft(
                                                draft, draft.displayName, draft.amountCents, draft.direction,
                                                draft.suggestedCategory ?: "Altro", linkedAcc?.id, null, false, false
                                            )
                                        }
                                    }
                                }
                                SmallPill(stringResource(R.string.modifica), primary = false) {
                                    editingDraft = draft
                                }
                                SmallPill(stringResource(R.string.bank_notif_dismiss_cta), primary = false) {
                                    val amtText = draft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) }
                                    pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.bankDraft(
                                        merchant = draft.displayName,
                                        amountText = amtText,
                                        res = res,
                                    ) { scope.launch { store.dismissDraft(draft.id) } }
                                }
                            }
                        }
                    }
                }
            }

            if (BuildConfig.DEBUG || isDemo) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(c.fog.copy(alpha = 0.5f))
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(stringResource(R.string.bank_notif_sim_title), style = Typo.caption, color = c.smoke)
                    Text(
                        text = stringResource(R.string.bank_notif_sim_btn),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.accent,
                        modifier = Modifier.clickable {
                            scope.launch {
                                store.setEnabled(true)
                                store.ingest(
                                    NotificationEnvelope(
                                        channel = NotificationChannel.ANDROID_NOTIFICATION,
                                        sourceId = "com.unicredit",
                                        sourceLabel = "UniCredit",
                                        title = "Pagamento carta",
                                        subtitle = "",
                                        body = "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
                                        postedAtEpochSeconds = System.currentTimeMillis() / 1000L
                                    )
                                )
                            }
                        }
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }

    com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    editingDraft?.let { draft ->
        val recorded = BankTransferDraft.recordedTransfer(draft, snap.drafts, transactions)?.takeIf { (debit, credit) ->
            activeAccounts.any { it.id == debit.accountId } && activeAccounts.any { it.id == credit.accountId }
        }
        var transferNeedsReview by remember(draft.id) { mutableStateOf(false) }
        BankDraftEditorDialog(
            draft = draft,
            accounts = activeAccounts,
            categories = categories,
            currencyCode = currencyCode,
            counterpart = BankTransferDraft.counterpart(draft, snap.drafts),
            recordedRoute = recorded?.let { overrides ->
                activeAccounts.first { it.id == overrides.first.accountId } to
                    activeAccounts.first { it.id == overrides.second.accountId }
            },
            transferNeedsReview = transferNeedsReview,
            onConfirmTransfer = { cents, debitId, creditId ->
                scope.launch {
                    if (onConfirmTransfer(draft, cents, debitId, creditId, currencyCode)) editingDraft = null
                    else transferNeedsReview = true
                }
            },
            onDismiss = { editingDraft = null },
            onConfirm = { name, cents, dir, cat, accId, remAcc, remMerch ->
                scope.launch {
                    val ok = onConfirmDraft(draft, name, cents, dir, cat, accId, currencyCode, remAcc, remMerch)
                    if (ok) editingDraft = null
                    else if (draft.transferReferenceHash != null) transferNeedsReview = true
                }
            }
        )
    }
}

@Composable
private fun BankDraftEditorDialog(
    draft: BankDraftItem,
    accounts: List<AccountEntity>,
    categories: List<CategoryEntity>,
    currencyCode: String,
    counterpart: BankDraftItem?,
    recordedRoute: Pair<AccountEntity, AccountEntity>?,
    transferNeedsReview: Boolean,
    onConfirmTransfer: (Long, String, String) -> Unit,
    onDismiss: () -> Unit,
    onConfirm: (String, Long, String, String, String?, Boolean, Boolean) -> Unit
) {
    val c = Bt.colors
    var name by remember { mutableStateOf(draft.displayName) }
    var amountStr by remember(currencyCode) {
        mutableStateOf(draft.amountCents?.takeIf { draft.foreignAmount(currencyCode) == null }
            ?.let { Amounts.fromCents(it).toPlainString() }.orEmpty())
    }
    var direction by remember { mutableStateOf(draft.direction) }
    var selectedAccountId by remember {
        mutableStateOf(
            accounts.firstOrNull { it.id.equals(draft.suggestedAccountId, ignoreCase = true) }?.id
        )
    }
    var ownTransfer by remember { mutableStateOf(recordedRoute != null || draft.suggestsOwnTransfer || counterpart != null) }
    val localAccountId = accounts.firstOrNull { it.id.equals(draft.suggestedAccountId, ignoreCase = true) }?.id
    val otherAccountId = accounts.firstOrNull { it.id.equals(counterpart?.suggestedAccountId, ignoreCase = true) }?.id
    var debitId by remember { mutableStateOf(recordedRoute?.first?.id ?: if (draft.direction == "out") localAccountId else otherAccountId) }
    var creditId by remember { mutableStateOf(recordedRoute?.second?.id ?: if (draft.direction == "in") localAccountId else otherAccountId) }
    var selectedCategory by remember { mutableStateOf(draft.suggestedCategory ?: categories.firstOrNull()?.name ?: "Altro") }
    var rememberAccount by remember { mutableStateOf(true) }
    var rememberMerchant by remember { mutableStateOf(true) }

    val parsedCents: Long? = runCatching {
        val normalized = amountStr.trim().replace(",", ".")
        val bd = normalized.takeIf { it.matches(Regex("""[0-9]+(?:\.[0-9]{1,2})?""")) }
            ?.toBigDecimal() ?: return@runCatching null
        if (bd > BigDecimal.ZERO) Amounts.toCents(bd) else null
    }.getOrNull()

    val validTransfer = debitId != creditId && accounts.any { it.id == debitId } && accounts.any { it.id == creditId }
    val canConfirm = !draft.awaitsSettlement && draft.possibleDuplicateOfId == null && parsedCents != null &&
        if (ownTransfer) validTransfer else direction in setOf("in", "out") && accounts.any { it.id == selectedAccountId }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surface,
        title = { Text(stringResource(R.string.bank_notif_edit_title), color = c.ink) },
        text = {
            Column(
                Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                draft.cleanedMerchant?.takeUnless { ownTransfer }?.let { orig ->
                    Text("${stringResource(R.string.bank_notif_original_merchant)}: $orig", style = Typo.caption, color = c.smoke)
                }
                if (transferNeedsReview) WarningBadge(stringResource(R.string.bank_notif_transfer_review))
                if (draft.awaitsSettlement) WarningBadge(stringResource(R.string.bank_notif_awaits_settlement))
                draft.foreignAmount(currencyCode)?.let { WarningBadge(stringResource(R.string.bank_notif_fx_notice, it)) }
                if (recordedRoute != null) {
                    Text(stringResource(R.string.bank_notif_transfer_already_recorded), style = Typo.caption, color = c.ink)
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = ownTransfer, onCheckedChange = { ownTransfer = it })
                        Text(stringResource(R.string.trasferimento_tra_conti), style = Typo.caption, color = c.ink)
                    }
                }
                if (!ownTransfer) OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text(stringResource(R.string.nome)) })
                OutlinedTextField(value = amountStr, onValueChange = { amountStr = it }, label = { Text(stringResource(R.string.importo)) })
                if (recordedRoute != null) {
                    Text("${recordedRoute.first.name} → ${recordedRoute.second.name}", style = Typo.caption, color = c.ink)
                } else if (ownTransfer) {
                    DraftTransferAccount(stringResource(R.string.da), accounts, debitId) { debitId = it }
                    DraftTransferAccount(stringResource(R.string.a), accounts, creditId) { creditId = it }
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SmallPill(stringResource(R.string.uscita), primary = direction == "out") { direction = "out" }
                        SmallPill(stringResource(R.string.entrata), primary = direction == "in") { direction = "in" }
                    }
                    if (accounts.isNotEmpty()) {
                        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            accounts.forEach { acc ->
                                SmallPill(acc.name, primary = selectedAccountId == acc.id) { selectedAccountId = acc.id }
                            }
                        }
                    }
                    if (categories.isNotEmpty()) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            categories.take(4).forEach { cat ->
                                SmallPill(cat.name, primary = selectedCategory == cat.name) { selectedCategory = cat.name }
                            }
                        }
                    }
                    if (draft.last4 != null) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = rememberAccount, onCheckedChange = { rememberAccount = it })
                            Text(stringResource(R.string.bank_notif_remember_account), style = Typo.caption, color = c.ink)
                        }
                    }
                    if (draft.cleanedMerchant != null) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = rememberMerchant, onCheckedChange = { rememberMerchant = it })
                            Text(stringResource(R.string.bank_notif_remember_merchant), style = Typo.caption, color = c.ink)
                        }
                    }
                }
            }
        },
        confirmButton = {
            Text(
                text = stringResource(if (recordedRoute == null) R.string.bank_notif_confirm_cta else R.string.bank_notif_transfer_link),
                color = if (canConfirm) c.accent else c.smoke,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(enabled = canConfirm) {
                    val cents = parsedCents ?: return@clickable
                    if (ownTransfer) {
                        val from = debitId ?: return@clickable
                        val to = creditId ?: return@clickable
                        onConfirmTransfer(cents, from, to)
                    } else {
                        onConfirm(name, cents, direction, selectedCategory, selectedAccountId, rememberAccount, rememberMerchant)
                    }
                }.padding(8.dp)
            )
        },
        dismissButton = {
            Text(
                text = stringResource(R.string.annulla),
                color = c.smoke,
                modifier = Modifier.clickable(onClick = onDismiss).padding(8.dp)
            )
        }
    )
}

@Composable
private fun DraftTransferAccount(label: String, accounts: List<AccountEntity>, selection: String?, onSelect: (String) -> Unit) {
    Text(label, style = Typo.caption, color = Bt.colors.smoke)
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        accounts.forEach { account ->
            SmallPill(account.name, primary = selection == account.id) { onSelect(account.id) }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankAndroidSetupModal(
    store: BankInboxStore,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val observed by BankListenerRuntime.observedPackages.collectAsStateWithLifecycle()
    var hasAccess by remember { mutableStateOf(BankListenerRuntime.isNotificationAccessGranted(context)) }
    LifecycleResumeEffect(context) {
        hasAccess = BankListenerRuntime.isNotificationAccessGranted(context)
        onPauseOrDispose {}
    }
    val selected = snap.allowedPackages.toSet()

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(stringResource(R.string.bank_notif_android_disclosure_title), style = Typo.sectionTitle, color = c.ink)
            Text(stringResource(R.string.bank_notif_android_disclosure_body), style = Typo.secondary, color = c.smoke)

            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = stringResource(if (hasAccess) R.string.bank_notif_access_granted else R.string.bank_notif_access_missing),
                    style = Typo.rowName,
                    color = if (hasAccess) c.accent else c.ink
                )
                SmallPill(stringResource(R.string.bank_notif_android_open_access), primary = !hasAccess) {
                    scope.launch { store.setDisclosureAccepted(true) }
                    BankListenerRuntime.openNotificationListenerSettings(context)
                }
            }

            Text(stringResource(R.string.bank_notif_android_apk_hint), style = Typo.caption, color = c.smoke)

            Text(stringResource(R.string.bank_notif_android_choose_apps), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
            if (KnownBankApps.hasPotentialDuplicateSelection(selected)) {
                WarningBadge(stringResource(R.string.bank_notif_android_dup_warning))
            }

            val allOptions = KnownBankApps.entries.map { it.packageName to it.label } +
                observed.filter { pkg -> KnownBankApps.entries.none { it.packageName == pkg } }.map { it to it }

            for ((pkg, label) in allOptions) {
                val checked = pkg in selected
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable {
                            val next = if (checked) selected - pkg else selected + pkg
                            scope.launch { store.setAllowedPackages(next) }
                        }
                        .padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Checkbox(
                        checked = checked,
                        onCheckedChange = { on ->
                            val next = if (on) selected + pkg else selected - pkg
                            scope.launch { store.setAllowedPackages(next) }
                        }
                    )
                    Column {
                        Text(label, style = Typo.rowName, color = c.ink)
                        Text(pkg, style = Typo.caption, color = c.smoke)
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankMerchantMemoryModal(
    store: BankInboxStore,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val res = LocalContext.current.resources
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(stringResource(R.string.bank_notif_merchant_memory_row), style = Typo.sectionTitle, color = c.ink)
            if (snap.merchantMemory.isEmpty()) {
                Text(stringResource(R.string.bank_notif_merchant_memory_empty), style = Typo.secondary, color = c.smoke)
            } else {
                for (rule in snap.merchantMemory) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(c.surface)
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(rule.customName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                            Text(
                                "${rule.rawExample}${rule.categoryName?.let { " · $it" }.orEmpty()}",
                                style = Typo.caption,
                                color = c.smoke
                            )
                        }
                        Text(
                            text = stringResource(R.string.elimina),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.danger,
                            modifier = Modifier.clickable {
                                pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.merchantRule(
                                    name = rule.customName,
                                    res = res,
                                ) { scope.launch { store.deleteMerchantMemory(rule.merchantKey) } }
                            }
                        )
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
        com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    }
}

@Composable
private fun WarningBadge(text: String) {
    val c = Bt.colors
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(c.plannedSoft)
            .padding(horizontal = 10.dp, vertical = 5.dp)
    ) {
        Text(text, style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.plannedText)
    }
}

@Composable
private fun SmallPill(text: String, primary: Boolean, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (primary) c.accent else c.fog)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp)
    ) {
        Text(
            text = text,
            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
            color = if (primary) c.onAccent else c.ink
        )
    }
}

/** Possibile doppione di una bozza con i movimenti già registrati (§8.3); `null` se nessuno combacia. */
internal fun findTransactionMatch(
    draft: BankDraftItem,
    transactions: List<com.bucktrail.android.data.TransactionEntity>
): com.bucktrail.android.data.TransactionEntity? {
    val cents = draft.amountCents ?: return null
    val dir = com.bucktrail.android.banknotif.engine.MovementDirection.entries
        .firstOrNull { it.wireName == draft.direction } ?: return null
    if (dir == com.bucktrail.android.banknotif.engine.MovementDirection.UNKNOWN) return null
    val byId = transactions.associateBy { it.id }
    val matches = com.bucktrail.android.banknotif.engine.BankNotificationEngine.findExistingTransactionMatches(
        direction = dir,
        amountCents = cents,
        eventAtEpochSeconds = draft.eventAtEpochSeconds,
        accountId = draft.suggestedAccountId,
        cleanedMerchant = draft.cleanedMerchant,
        transactions = transactions.map {
            com.bucktrail.android.banknotif.engine.ExistingTxForDedup(
                id = it.id,
                name = it.name,
                direction = if (it.type == com.bucktrail.android.domain.Amounts.TYPE_INCOME)
                    com.bucktrail.android.banknotif.engine.MovementDirection.IN
                else com.bucktrail.android.banknotif.engine.MovementDirection.OUT,
                amountCents = it.amountCents,
                accountId = it.accountId,
                dateEpochSeconds = it.date / 1000L,
                isDone = it.isDone,
                isTransfer = it.isTransfer
            )
        }
    )
    return matches.firstOrNull()?.let { byId[it.id] }
}
