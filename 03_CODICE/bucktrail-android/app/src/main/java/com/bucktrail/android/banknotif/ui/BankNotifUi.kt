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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.BuildConfig
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.activeAccountLinks
import com.bucktrail.android.banknotif.BankAccountAssociation
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankAccountMatch
import com.bucktrail.android.banknotif.BankAccountMatchState
import com.bucktrail.android.banknotif.BankAssociationState
import com.bucktrail.android.banknotif.BankDraftAccounts
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInlineCardQuestion
import com.bucktrail.android.banknotif.BankProbableReason
import com.bucktrail.android.banknotif.BankTransferAccountMatch
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankTransferDraft
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.BankListenerRuntime
import com.bucktrail.android.banknotif.BankWalletPairKind
import com.bucktrail.android.banknotif.BankWalletPairMatch
import com.bucktrail.android.banknotif.BankWalletPairing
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
import java.text.DateFormat
import java.util.Date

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
internal fun BankReceptionToggle(store: BankInboxStore) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    var showDisableAlert by remember { mutableStateOf(false) }

    BankSettingsBlock(
        title = stringResource(R.string.bank_notif_enable_toggle),
        icon = "bell",
        tag = "bank_receiveNotifications",
        trailing = {
            Switch(
                checked = snap.enabled,
                onCheckedChange = { next ->
                    if (!next && snap.activeDrafts.isNotEmpty()) {
                        showDisableAlert = true
                    } else {
                        scope.launch { store.setEnabled(next) }
                    }
                },
            )
        },
    )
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
}

@Composable
fun BankSettingsSection(
    store: BankInboxStore,
    onOpenInbox: () -> Unit,
    onOpenSetup: () -> Unit,
    onOpenMemory: () -> Unit,
    onOpenLinkedAccounts: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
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
        BankReceptionToggle(store)
        BankSettingsBlock(stringResource(R.string.bank_notif_open_guide_cta), "gearshape", onClick = onOpenSetup)
        BankSettingsBlock(
            stringResource(R.string.bank_notif_open_inbox), "tray", onClick = onOpenInbox,
            trailing = { Text("${snap.activeDrafts.size} ›", style = Typo.secondary, color = c.smoke) },
        )
        BankSettingsBlock(
            stringResource(R.string.bank_accounts_title), "link", tag = "bank_openLinkedAccounts",
            onClick = onOpenLinkedAccounts,
        )
        BankSettingsBlock(
            stringResource(R.string.bank_notif_merchant_memory_row), "bookmark", onClick = onOpenMemory,
            trailing = { Text("${snap.merchantMemory.size} ›", style = Typo.secondary, color = c.smoke) },
        )
        if (snap.drafts.isNotEmpty() || snap.merchantMemory.isNotEmpty() || snap.accountLinks.isNotEmpty() ||
            snap.cardLinks.isNotEmpty() || snap.accountConnections.isNotEmpty()
        ) {
            BankSettingsBlock(
                stringResource(R.string.bank_notif_clear_all), "trash", tint = c.danger,
                onClick = { showClearAlert = true },
            )
        }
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
        rememberMerchant: Boolean,
        wasLocked: Boolean,
    ) -> Boolean,
    onConfirmTransfer: suspend (BankDraftItem, Long, String, String, String, Boolean, Boolean, Boolean) -> Boolean,
    onManageAssociation: (String?) -> Unit,
    onOpenSetup: () -> Unit,
    onDismiss: () -> Unit,
    onConfirmDraftExtended: (suspend (
        draft: BankDraftItem,
        name: String,
        amountCents: Long,
        direction: String,
        categoryName: String,
        accountId: String?,
        enteredCurrency: String?,
        rememberAccount: Boolean,
        rememberMerchant: Boolean,
        wasLocked: Boolean,
        linkAccountToSource: Boolean,
        allowProbableQuickConfirm: Boolean,
    ) -> Boolean)? = null,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val activeDrafts = remember(snap.drafts) { snap.activeDrafts }
    val res = LocalContext.current.resources
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }
    val activeAccounts = remember(accounts) { accounts.filter { !it.isArchived } }
    val activeDigitalIds = remember(accounts) { BankAccountIdentity.eligible(accounts).filterNot { it.isArchived }.map { it.id }.toSet() }
    val rules = remember(accounts, snap) { BankDraftAccounts(accounts, snap) }
    val walletPairs = remember(rules) { rules.walletPairs() }
    val pairedIds = remember(walletPairs) { walletPairs.flatMap { listOf(it.walletDraftId, it.bankDraftId) }.toSet() }
    val standaloneDrafts = remember(activeDrafts, pairedIds) { activeDrafts.filterNot { it.id in pairedIds } }
    var editingDraft by remember { mutableStateOf<BankDraftItem?>(null) }
    var showConfirmAllAlert by remember { mutableStateOf(false) }

    LaunchedEffect(activeDrafts.size, activeDigitalIds) {
        if (activeDrafts.isNotEmpty()) {
            store.reconcileWalletPairs(activeDigitalIds)
        }
    }

    val confirmDraftCall: suspend (
        BankDraftItem, String, Long, String, String, String?, String?, Boolean, Boolean, Boolean, Boolean, Boolean
    ) -> Boolean = { d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked, linkSrc, allowProb ->
        if (onConfirmDraftExtended != null) {
            onConfirmDraftExtended(d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked, linkSrc, allowProb)
        } else {
            onConfirmDraft(d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked)
        }
    }

    val readyForConfirmAll = remember(standaloneDrafts, rules, currencyCode, transactions, accounts) {
        standaloneDrafts.filter { d ->
            val assoc = rules.resolveAssociation(d)
            val ownTransfer = d.suggestsOwnTransfer ||
                BankTransferDraft.recordedTransfer(d, snap.drafts, transactions) != null ||
                BankAccountIdentity.reciprocal(d, snap, accounts) != null
            val txMatch = if (ownTransfer || d.txMatchDismissed || d.status != BankDraftStatus.PENDING ||
                d.foreignAmount(currencyCode) != null
            ) null else findTransactionMatch(d.copy(suggestedAccountId = assoc.accountId), transactions)
            d.status == BankDraftStatus.PENDING &&
                d.transferReferenceHash == null &&
                d.accountEvidence?.settlement != true &&
                !ownTransfer &&
                !d.preauthSuspect &&
                d.foreignAmount(currencyCode) == null &&
                d.direction != "unknown" &&
                (d.amountCents ?: 0L) > 0L &&
                d.possibleDuplicateOfId == null &&
                txMatch == null &&
                assoc.eligibleForConfirmAll
        }
    }
    val excludedFromConfirmAllCount = remember(standaloneDrafts, readyForConfirmAll, rules, walletPairs) {
        val readyIds = readyForConfirmAll.map { it.id }.toSet()
        standaloneDrafts.count { d ->
            d.status == BankDraftStatus.PENDING && d.id !in readyIds &&
                rules.resolveAssociation(d).state == BankAssociationState.PROBABLE
        } + walletPairs.size
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.bank_notif_inbox_title), style = Typo.sectionTitle, color = c.ink)
                    Text(
                        text = stringResource(R.string.bank_notif_guide_short),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.accent,
                        modifier = Modifier.clickable(onClick = onOpenSetup)
                    )
                }
            }

            if (activeDrafts.isEmpty()) {
                item {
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
                }
            } else {
                if (walletPairs.isNotEmpty()) {
                    item(key = "wallet_pairs_excluded_banner") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(c.surface)
                                .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                                .padding(12.dp)
                                .testTag("bank_wallet_pairs_excluded_banner"),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.Top,
                        ) {
                            Text(
                                text = stringResource(R.string.bank_wallet_pair_excluded_banner),
                                style = Typo.caption,
                                color = c.ink,
                            )
                        }
                    }
                }

                if (readyForConfirmAll.size > 1 || (readyForConfirmAll.isNotEmpty() && excludedFromConfirmAllCount > 0)) {
                    item(key = "confirm_all_section") {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(c.accent)
                                    .clickable { showConfirmAllAlert = true }
                                    .padding(vertical = 12.dp)
                                    .testTag("bank_confirm_all_btn"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = stringResource(R.string.bank_notif_confirm_all_btn, readyForConfirmAll.size),
                                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.onAccent,
                                )
                            }
                            if (excludedFromConfirmAllCount > 0) {
                                Text(
                                    text = stringResource(R.string.bank_notif_confirm_all_excluded, excludedFromConfirmAllCount),
                                    style = Typo.caption,
                                    color = c.smoke,
                                    modifier = Modifier.testTag("bank_confirm_all_excluded_note"),
                                )
                            }
                        }
                    }
                }

                items(walletPairs, key = { "wp_${it.id}" }) { pair ->
                    val wallet = activeDrafts.firstOrNull { it.id == pair.walletDraftId }
                    val bank = activeDrafts.firstOrNull { it.id == pair.bankDraftId }
                    if (wallet != null && bank != null) {
                        WalletPairCard(
                            pair = pair,
                            wallet = wallet,
                            bank = bank,
                            accounts = accounts,
                            rules = rules,
                            currencyCode = currencyCode,
                            onKeepOne = { verifyDevice ->
                                scope.launch {
                                    store.keepOneWalletPair(wallet.id, bank.id, verifyDeviceCard = verifyDevice)
                                }
                            },
                            onSeparate = {
                                scope.launch { store.separateWalletPair(wallet.id, bank.id) }
                            },
                            onEditBank = { editingDraft = bank },
                        )
                    }
                }

                items(standaloneDrafts, key = { it.id }) { draft ->
                    val association = remember(draft, rules) { rules.resolveAssociation(draft) }
                    val ownTransfer = remember(draft, snap, transactions, accounts) {
                        draft.suggestsOwnTransfer ||
                            BankTransferDraft.recordedTransfer(draft, snap.drafts, transactions) != null ||
                            BankAccountIdentity.reciprocal(draft, snap, accounts) != null
                    }
                    val linkedAcc = activeAccounts.firstOrNull { it.id == association.accountId }
                    val txMatch = if (ownTransfer || draft.txMatchDismissed || draft.status != BankDraftStatus.PENDING ||
                        draft.foreignAmount(currencyCode) != null) null
                        else remember(draft, linkedAcc?.id, transactions) {
                            findTransactionMatch(draft.copy(suggestedAccountId = linkedAcc?.id), transactions)
                        }
                    val canQuickConfirm = draft.status == BankDraftStatus.PENDING &&
                        draft.transferReferenceHash == null &&
                        !ownTransfer &&
                        !draft.preauthSuspect &&
                        draft.foreignAmount(currencyCode) == null &&
                        draft.direction != "unknown" &&
                        (draft.amountCents ?: 0L) > 0L &&
                        linkedAcc != null &&
                        association.inlineQuestion == null &&
                        draft.accountEvidence?.settlement != true &&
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

                        if (draft.accountEvidence?.settlement == true) {
                            WarningBadge(stringResource(R.string.bank_account_statement_review))
                        }
                        if (draft.awaitsSettlement) {
                            WarningBadge(stringResource(R.string.bank_notif_awaits_settlement))
                        } else if (draft.preauthSuspect) {
                            WarningBadge(stringResource(R.string.bank_notif_preauth_warning))
                        }
                        if (draft.amountUpdated) {
                            WarningBadge(stringResource(R.string.bank_notif_amount_updated))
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

                        if (!ownTransfer) {
                            when {
                                association.state == BankAssociationState.VERIFIED && linkedAcc != null -> {
                                    Text(
                                        stringResource(R.string.bank_account_identified, linkedAcc.name),
                                        style = Typo.caption,
                                        color = c.smoke,
                                    )
                                }
                                association.state == BankAssociationState.PROBABLE && linkedAcc != null -> {
                                    val question = association.inlineQuestion
                                    if (question != null) {
                                        InlineCardQuestionBox(
                                            draft = draft,
                                            account = linkedAcc,
                                            question = question,
                                            onAccept = {
                                                scope.launch {
                                                    store.verifyIdentifierLink(
                                                        sourceId = draft.sourceId,
                                                        kind = question.identifier.kind,
                                                        suffix = question.identifier.suffix,
                                                        accountId = question.accountId,
                                                    )
                                                }
                                            },
                                            onChangeAccount = { editingDraft = draft },
                                        )
                                    } else {
                                        ProbableAccountSummary(draft = draft, account = linkedAcc, association = association)
                                    }
                                }
                                association.state == BankAssociationState.CONFLICT -> {
                                    WarningBadge(stringResource(R.string.bank_account_conflict_hint))
                                }
                            }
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
                                            confirmDraftCall(
                                                draft, draft.displayName, draft.amountCents, draft.direction,
                                                draft.suggestedCategory ?: "Altro", linkedAcc?.id, null,
                                                false, false,
                                                association.state == BankAssociationState.VERIFIED,
                                                false,
                                                association.state == BankAssociationState.PROBABLE,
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
                item {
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
            }
            item { Spacer(Modifier.height(12.dp)) }
        }
    }

    com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    if (showConfirmAllAlert) {
        val totalCents = readyForConfirmAll.sumOf { it.amountCents ?: 0L }
        AlertDialog(
            onDismissRequest = { showConfirmAllAlert = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.bank_notif_confirm_all_title), color = c.ink) },
            text = {
                Text(
                    stringResource(
                        R.string.bank_notif_confirm_all_message,
                        readyForConfirmAll.size,
                        Fmt.currency(Amounts.fromCents(totalCents), currencyCode),
                    ),
                    color = c.smoke,
                )
            },
            confirmButton = {
                Text(
                    text = stringResource(R.string.bank_notif_confirm_cta),
                    color = c.accent,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable {
                        showConfirmAllAlert = false
                        val batch = readyForConfirmAll.toList()
                        scope.launch {
                            for (d in batch) {
                                val assoc = rules.resolveAssociation(d)
                                val cents = d.amountCents ?: continue
                                val accId = assoc.accountId ?: continue
                                confirmDraftCall(
                                    d, d.displayName, cents, d.direction,
                                    d.suggestedCategory ?: "Altro", accId, null,
                                    false, false,
                                    assoc.state == BankAssociationState.VERIFIED,
                                    false,
                                    assoc.state == BankAssociationState.PROBABLE && assoc.consolidated,
                                )
                            }
                        }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.annulla),
                    color = c.smoke,
                    modifier = Modifier.clickable { showConfirmAllAlert = false }.padding(8.dp)
                )
            }
        )
    }
    editingDraft?.let { draft ->
        val transferMatch = BankAccountIdentity.transfer(draft, snap, accounts)
        val association = rules.resolveAssociation(draft)
        val scopeIds = rules.scopeAccountIds(draft.sourceId)
        val recorded = BankTransferDraft.recordedTransfer(draft, snap.drafts, transactions)?.let { (debit, credit) ->
            val from = activeAccounts.firstOrNull { it.id == debit.accountId }
            val destination = activeAccounts.firstOrNull { it.id == credit.accountId }
            val route = if (from != null && destination != null) from to destination else null
            RecordedBankTransfer(
                route = route,
                amountCents = debit.amountCents,
                date = debit.date,
                amountCompatible = BankTransferDraft.hasCompatibleRecordedAmount(draft, debit.amountCents, currencyCode),
                accountsCompatible = route != null &&
                    transferMatch.permits(route.first.id, route.second.id, debitWasLocked = false, creditWasLocked = false) &&
                    BankAccountIdentity.agreesWithRoute(draft, snap, accounts, route.first.id, route.second.id, requiresVerifiedEvidence = false),
            )
        }
        var transferNeedsReview by remember(draft.id) { mutableStateOf(false) }
        BankDraftEditorDialog(
            draft = draft,
            accounts = activeAccounts,
            categories = categories,
            currencyCode = currencyCode,
            matched = BankAccountIdentity.resolve(draft, snap.activeAccountLinks, accounts),
            association = association,
            scopeIds = scopeIds,
            transferMatch = transferMatch,
            hasCounterpart = BankAccountIdentity.reciprocal(draft, snap, accounts) != null,
            onManageAssociation = {
                editingDraft = null
                onManageAssociation(it)
            },
            recorded = recorded,
            transferNeedsReview = transferNeedsReview,
            onConfirmTransfer = { cents, debitId, creditId, debitLocked, creditLocked, rememberAccounts ->
                scope.launch {
                    if (onConfirmTransfer(draft, cents, debitId, creditId, currencyCode, debitLocked, creditLocked, rememberAccounts))
                        editingDraft = null
                    else transferNeedsReview = true
                }
            },
            onDismiss = { editingDraft = null },
            onConfirm = { name, cents, dir, cat, accId, remAcc, remMerch, wasLocked, linkToSource ->
                scope.launch {
                    val ok = confirmDraftCall(
                        draft, name, cents, dir, cat, accId, currencyCode, remAcc, remMerch, wasLocked, linkToSource, false,
                    )
                    if (ok) editingDraft = null
                    else transferNeedsReview = true
                }
            }
        )
    }
}

private data class RecordedBankTransfer(
    val route: Pair<AccountEntity, AccountEntity>?,
    val amountCents: Long,
    val date: Long,
    val amountCompatible: Boolean,
    val accountsCompatible: Boolean,
)

@Composable
private fun BankDraftEditorDialog(
    draft: BankDraftItem,
    accounts: List<AccountEntity>,
    categories: List<CategoryEntity>,
    currencyCode: String,
    matched: BankAccountMatch,
    association: BankAccountAssociation,
    scopeIds: Set<String>,
    transferMatch: BankTransferAccountMatch,
    hasCounterpart: Boolean,
    onManageAssociation: (String?) -> Unit,
    recorded: RecordedBankTransfer?,
    transferNeedsReview: Boolean,
    onConfirmTransfer: (Long, String, String, Boolean, Boolean, Boolean) -> Unit,
    onDismiss: () -> Unit,
    onConfirm: (String, Long, String, String, String?, Boolean, Boolean, Boolean, Boolean) -> Unit
) {
    val c = Bt.colors
    var name by remember { mutableStateOf(draft.displayName) }
    var amountStr by remember(currencyCode) {
        mutableStateOf(draft.amountCents?.takeIf { draft.foreignAmount(currencyCode) == null }
            ?.let { Amounts.fromCents(it).toPlainString() }.orEmpty())
    }
    var direction by remember { mutableStateOf(draft.direction) }
    // §27.2: preselezione SOLO per verified (bloccato) o probable (modificabile); mai in choose/conflict.
    var manualAccountId by remember(draft.id) {
        mutableStateOf(if (association.state == BankAssociationState.PROBABLE) association.accountId else null)
    }
    var showAllAccounts by remember(draft.id) { mutableStateOf(association.scopeEmpty) }
    val selectedAccountId = if (association.locked) association.accountId else (matched.link?.accountId ?: manualAccountId)
    val digitalAccounts = remember(accounts) { BankAccountIdentity.eligible(accounts) }
    val orderedCandidates = remember(digitalAccounts, association.candidates) {
        val byId = digitalAccounts.associateBy { it.id }
        val ranked = association.candidates.mapNotNull { byId[it] }
        val extras = digitalAccounts.filter { acc -> ranked.none { it.id == acc.id } }
        ranked to (ranked + extras)
    }
    val visibleAccountOptions = if (showAllAccounts || orderedCandidates.first.isEmpty()) orderedCandidates.second else orderedCandidates.first
    val chosenOutsideScope = selectedAccountId != null && selectedAccountId !in scopeIds &&
        BankAccountIdentity.isConcreteSource(draft.sourceId) && !BankWalletPairing.isWalletDraft(draft)
    var linkAccountToSource by remember(draft.id, association.suggestLinkToSource) {
        mutableStateOf(association.suggestLinkToSource || chosenOutsideScope)
    }
    var ownTransferRequested by remember(draft.id) { mutableStateOf(draft.suggestsOwnTransfer || hasCounterpart) }
    val ownTransfer = recorded != null || hasCounterpart || ownTransferRequested
    var manualDebitId by remember(draft.id) { mutableStateOf<String?>(null) }
    var manualCreditId by remember(draft.id) { mutableStateOf<String?>(null) }
    val debitId = if (recorded != null) recorded.route?.first?.id else transferMatch.debit.link?.accountId ?: manualDebitId
    val creditId = if (recorded != null) recorded.route?.second?.id else transferMatch.credit.link?.accountId ?: manualCreditId
    var reviewedAmount by remember(draft.id, recorded?.amountCents, currencyCode) { mutableStateOf("") }
    var selectedCategory by remember { mutableStateOf(draft.suggestedCategory ?: categories.firstOrNull()?.name ?: "Altro") }
    var rememberAccount by remember(draft.id) { mutableStateOf(association.defaultRememberIdentifier || draft.accountEvidence?.local != null) }
    var rememberMerchant by remember { mutableStateOf(true) }

    val parsedCents = if (recorded?.amountCompatible == true) recorded.amountCents else runCatching {
        val input = if (recorded == null) amountStr else reviewedAmount
        val normalized = input.trim().replace(",", ".")
        val bd = normalized.takeIf { it.matches(Regex("""[0-9]+(?:\.[0-9]{1,2})?""")) }
            ?.toBigDecimal() ?: return@runCatching null
        if (Amounts.isValidInput(bd)) Amounts.toCents(bd) else null
    }.getOrNull()

    val validTransfer = debitId != creditId && accounts.any { it.id == debitId } && accounts.any { it.id == creditId } &&
        if (recorded != null) recorded.accountsCompatible && parsedCents == recorded.amountCents else !transferMatch.hasConflict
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
                if (transferNeedsReview) WarningBadge(
                    stringResource(if (ownTransfer) R.string.bank_notif_transfer_review else R.string.bank_account_recheck)
                )
                if (draft.accountEvidence?.settlement == true) {
                    WarningBadge(stringResource(R.string.bank_account_statement_review))
                }
                if (draft.awaitsSettlement) WarningBadge(stringResource(R.string.bank_notif_awaits_settlement))
                draft.foreignAmount(currencyCode)?.let { WarningBadge(stringResource(R.string.bank_notif_fx_notice, it)) }
                if (recorded != null || hasCounterpart) {
                    Text(stringResource(if (recorded != null) R.string.bank_notif_transfer_already_recorded
                    else R.string.trasferimento_tra_conti), style = Typo.caption, color = c.ink)
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = ownTransfer, onCheckedChange = { ownTransferRequested = it })
                        Text(stringResource(R.string.trasferimento_tra_conti), style = Typo.caption, color = c.ink)
                    }
                }
                if (!ownTransfer) OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text(stringResource(R.string.nome)) })
                if (recorded != null) {
                    val recordedDate = remember(recorded.date) {
                        DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(recorded.date))
                    }
                    Text(stringResource(R.string.bank_notif_transfer_recorded_amount), style = Typo.caption, color = c.smoke)
                    Text(Fmt.currency(Amounts.fromCents(recorded.amountCents), currencyCode), style = Typo.rowAmount, color = c.ink)
                    Text(recordedDate, style = Typo.caption, color = c.smoke)
                    recorded.route?.let { route ->
                        Text("${route.first.name} → ${route.second.name}", style = Typo.caption, color = c.ink)
                    }
                    if (!recorded.accountsCompatible) {
                        if (draft.accountEvidence?.ambiguous == true) {
                            WarningBadge(stringResource(R.string.bank_account_recheck))
                        } else {
                            WarningBadge(stringResource(R.string.bank_account_conflict_hint))
                            Text(
                                stringResource(R.string.bank_account_manage),
                                modifier = Modifier.clickable { onManageAssociation(recorded.route?.first?.id) },
                                style = Typo.caption,
                                color = c.accent,
                            )
                        }
                    }
                    if (!recorded.amountCompatible) {
                        WarningBadge(stringResource(R.string.bank_notif_transfer_amount_review))
                        OutlinedTextField(
                            value = reviewedAmount,
                            onValueChange = { reviewedAmount = it },
                            label = { Text(stringResource(R.string.bank_notif_transfer_amount_to_confirm)) },
                        )
                    }
                } else {
                    OutlinedTextField(value = amountStr, onValueChange = { amountStr = it },
                        label = { Text(stringResource(R.string.importo)) })
                }
                if (recorded == null && ownTransfer) {
                    DraftTransferAccount(
                        stringResource(R.string.da), accounts.filter { it.id != creditId || it.id == debitId },
                        debitId, transferMatch.debit, onManageAssociation,
                        allowManualOnConflict = false,
                    ) { manualDebitId = it }
                    DraftTransferAccount(
                        stringResource(R.string.a), accounts.filter { it.id != debitId || it.id == creditId },
                        creditId, transferMatch.credit, onManageAssociation,
                        allowManualOnConflict = false,
                    ) { manualCreditId = it }
                    if (draft.accountEvidence?.let { evidence ->
                            !evidence.ambiguous && !evidence.settlement &&
                                listOf(evidence.local, evidence.debit, evidence.credit).any { it != null }
                        } == true
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = rememberAccount, onCheckedChange = { rememberAccount = it })
                            Text(stringResource(R.string.bank_account_keep_observation), style = Typo.caption, color = c.ink)
                        }
                    }
                } else if (recorded == null) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SmallPill(stringResource(R.string.uscita), primary = direction == "out") { direction = "out" }
                        SmallPill(stringResource(R.string.entrata), primary = direction == "in") { direction = "in" }
                    }
                    DraftTransferAccount(
                        label = stringResource(R.string.conto),
                        accounts = visibleAccountOptions,
                        selection = selectedAccountId,
                        match = matched,
                        onManage = onManageAssociation,
                    ) { chosen ->
                        manualAccountId = chosen
                        if (chosen !in scopeIds) linkAccountToSource = true
                    }
                    if (!association.locked && matched.link == null && !showAllAccounts &&
                        orderedCandidates.second.size > orderedCandidates.first.size
                    ) {
                        Text(
                            text = stringResource(R.string.bank_notif_other_account),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            modifier = Modifier.clickable { showAllAccounts = true }.padding(vertical = 2.dp),
                        )
                    }
                    if (!association.locked && matched.link == null && (association.suggestLinkToSource || chosenOutsideScope) &&
                        BankAccountIdentity.isConcreteSource(draft.sourceId) && !BankWalletPairing.isWalletDraft(draft)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = linkAccountToSource, onCheckedChange = { linkAccountToSource = it })
                            Text(
                                stringResource(R.string.bank_notif_link_account_to_source, draft.sourceLabel),
                                style = Typo.caption,
                                color = c.ink,
                            )
                        }
                    }
                    if (categories.isNotEmpty()) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            categories.take(4).forEach { cat ->
                                SmallPill(cat.name, primary = selectedCategory == cat.name) { selectedCategory = cat.name }
                            }
                        }
                    }
                    val firstLocalId = draft.accountEvidence?.localIdentifiers?.firstOrNull()
                    if (firstLocalId != null && !association.locked && matched.link == null) {
                        val rememberLabel = if (firstLocalId.kind == BankIdentifierKind.ALIAS) {
                            stringResource(R.string.bank_notif_remember_alias, firstLocalId.suffix)
                        } else {
                            stringResource(R.string.bank_notif_remember_card_suffix, firstLocalId.suffix)
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = rememberAccount, onCheckedChange = { rememberAccount = it })
                            Text(rememberLabel, style = Typo.caption, color = c.ink)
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
                text = stringResource(if (recorded == null) R.string.bank_notif_confirm_cta else R.string.bank_notif_transfer_link),
                color = if (canConfirm) c.accent else c.smoke,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(enabled = canConfirm) {
                    val cents = parsedCents ?: return@clickable
                    if (ownTransfer) {
                        val from = debitId ?: return@clickable
                        val to = creditId ?: return@clickable
                        onConfirmTransfer(cents, from, to, transferMatch.debit.link != null,
                            transferMatch.credit.link != null, rememberAccount)
                    } else {
                        onConfirm(
                            name, cents, direction, selectedCategory, selectedAccountId,
                            rememberAccount, rememberMerchant,
                            association.locked || matched.link != null,
                            linkAccountToSource && (association.suggestLinkToSource || chosenOutsideScope),
                        )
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
private fun DraftTransferAccount(
    label: String,
    accounts: List<AccountEntity>,
    selection: String?,
    match: BankAccountMatch,
    onManage: (String?) -> Unit,
    allowManualOnConflict: Boolean = true,
    onSelect: (String) -> Unit,
) {
    val c = Bt.colors
    Text(label, style = Typo.caption, color = c.smoke)
    val linked = match.link
    if (linked != null) {
        val account = accounts.firstOrNull { it.id == linked.accountId }
        if (account != null) {
            val evidence = stringResource(linked.kind.labelRes()) + linked.suffix?.let { " ••••$it" }.orEmpty()
            Text(stringResource(R.string.bank_account_locked, account.name, evidence), style = Typo.formOption, color = c.ink,
                modifier = Modifier.testTag("bank_lockedAccount"))
            SmallPill(stringResource(R.string.bank_account_manage), primary = false) { onManage(account.id) }
            return
        }
    }
    if (match.state == BankAccountMatchState.CONFLICT) {
        WarningBadge(stringResource(R.string.bank_account_conflict_hint))
        SmallPill(stringResource(R.string.bank_account_manage), primary = false) { onManage(null) }
        if (!allowManualOnConflict) return
    }
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        accounts.forEach { account ->
            SmallPill(account.name, primary = selection == account.id) { onSelect(account.id) }
        }
    }
}

/** §27.2.3 / A05 · Box ambra tratteggiato con domanda in linea «La carta ••2813 è di Conto Fineco?» (mockup 04). */
@Composable
private fun InlineCardQuestionBox(
    draft: BankDraftItem,
    account: AccountEntity,
    question: BankInlineCardQuestion,
    onAccept: () -> Unit,
    onChangeAccount: () -> Unit,
) {
    val c = Bt.colors
    val questionText = if (question.identifier.kind == BankIdentifierKind.ALIAS) {
        stringResource(R.string.bank_notif_inline_alias_question, question.identifier.suffix, account.name)
    } else {
        stringResource(R.string.bank_notif_inline_card_question, question.identifier.suffix, account.name)
    }
    val strokeColor = c.planned
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.plannedSoft)
            .drawBehind {
                val stroke = Stroke(
                    width = 1.2.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f),
                )
                drawRoundRect(
                    color = strokeColor,
                    cornerRadius = CornerRadius(14.dp.toPx()),
                    style = stroke,
                )
            }
            .padding(12.dp)
            .testTag("bank_inline_card_question_${draft.id}"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(account.name, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
            Text(stringResource(R.string.bank_notif_probable_badge), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.plannedText)
        }
        Text(questionText, style = Typo.secondary, color = c.ink)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SmallPill(stringResource(R.string.bank_notif_inline_yes_remember), primary = true, onClick = onAccept)
            SmallPill(stringResource(R.string.bank_notif_inline_change_account), primary = false, onClick = onChangeAccount)
        }
    }
}

/** §27.2 / A01, A02, W02 · Badge conto probabile con progresso e motivazione. */
@Composable
private fun ProbableAccountSummary(
    draft: BankDraftItem,
    account: AccountEntity,
    association: BankAccountAssociation,
) {
    val c = Bt.colors
    val badgeLabel = if (association.reason == BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE && !association.consolidated) {
        "${account.name} · " + stringResource(R.string.bank_notif_probable_progress, association.confirmationsCount)
    } else {
        "${account.name} · " + stringResource(R.string.bank_notif_probable_badge)
    }
    val subtitle = when (association.reason) {
        BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE ->
            stringResource(R.string.bank_notif_probable_unique_source, draft.sourceLabel)
        BankProbableReason.ASSUMED_WALLET_CARD ->
            stringResource(R.string.bank_notif_probable_wallet_assumed)
        BankProbableReason.OBSERVED_IDENTIFIER ->
            stringResource(R.string.bank_notif_probable_observed)
        else -> null
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        WarningBadge(badgeLabel)
        if (subtitle != null) {
            Text(subtitle, style = Typo.caption, color = c.smoke)
        }
    }
}

/** §27.4 · Scheda unica «Stesso pagamento · Wallet e <banca>» (conforme al mockup 08-wallet-banca-tieni-uno). */
@Composable
private fun WalletPairCard(
    pair: BankWalletPairMatch,
    wallet: BankDraftItem,
    bank: BankDraftItem,
    accounts: List<AccountEntity>,
    rules: BankDraftAccounts,
    currencyCode: String,
    onKeepOne: (Triple<String, String, String>?) -> Unit,
    onSeparate: () -> Unit,
    onEditBank: () -> Unit,
) {
    val c = Bt.colors
    val bankAccount = pair.bankAccountId?.let { id -> accounts.firstOrNull { it.id.equals(id, ignoreCase = true) } }
    val inheritedTitle = if (pair.inheritsMerchantFromWallet) wallet.displayName else bank.displayName
    val timeStr = remember(bank.eventAtEpochSeconds) {
        DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(bank.eventAtEpochSeconds * 1000L))
    }
    val walletVerified = rules.resolveAssociation(wallet).state == BankAssociationState.VERIFIED ||
        pair.autoVerifyWalletSuffix != null
    val titleBadge = if (pair.kind == BankWalletPairKind.EXACT) {
        stringResource(R.string.bank_wallet_pair_title, bank.sourceLabel)
    } else {
        stringResource(R.string.bank_wallet_pair_possible_title, bank.sourceLabel)
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(18.dp))
            .padding(14.dp)
            .testTag("bank_wallet_pair_card"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            WarningBadge(titleBadge)
            if (pair.deviceCardQuestion != null && bank.amountCents != null) {
                Text(Fmt.currency(Amounts.fromCents(bank.amountCents), currencyCode), style = Typo.rowAmount, color = c.ink)
            } else {
                Text(timeStr, style = Typo.caption, color = c.smoke)
            }
        }

        if (pair.conflictOnBoth) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(c.dangerSoft)
                    .padding(12.dp)
                    .testTag("bank_wallet_pair_conflict_banner"),
            ) {
                Text(stringResource(R.string.bank_wallet_pair_conflict), style = Typo.caption, color = c.danger)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SmallPill(stringResource(R.string.modifica), primary = false, onClick = onEditBank)
                SmallPill(stringResource(R.string.bank_wallet_pair_separate), primary = false, onClick = onSeparate)
            }
        } else if (pair.deviceCardQuestion != null) {
            val q = pair.deviceCardQuestion
            val accountName = bankAccount?.name ?: bank.sourceLabel
            Text(
                "$inheritedTitle · $timeStr · ${wallet.sourceLabel} ••${q.walletSuffix} + ${bank.sourceLabel} ••${q.bankSuffix}",
                style = Typo.caption,
                color = c.smoke,
            )
            val strokeColor = c.planned
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.plannedSoft)
                    .drawBehind {
                        drawRoundRect(
                            color = strokeColor,
                            cornerRadius = CornerRadius(14.dp.toPx()),
                            style = Stroke(1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f)),
                        )
                    }
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    stringResource(R.string.bank_wallet_device_question, q.walletSuffix, q.bankSuffix, accountName),
                    style = Typo.secondary,
                    color = c.ink,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SmallPill(stringResource(R.string.bank_wallet_device_yes_keep), primary = true) {
                        onKeepOne(Triple(q.walletSourceId, q.walletSuffix, q.bankAccountId))
                    }
                    SmallPill(stringResource(R.string.bank_wallet_device_no), primary = false, onClick = onSeparate)
                }
            }
        } else {
            // Scheda banca (resta questa · più dati)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .border(1.2.dp, c.accent, RoundedCornerShape(14.dp))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(inheritedTitle, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        val sub = buildString {
                            append(bank.sourceLabel)
                            bank.last4?.let { append(" · ••$it") }
                            bankAccount?.let { append(" · ${it.name}") }
                        }
                        Text(sub, style = Typo.caption, color = c.smoke)
                    }
                    bank.amountCents?.let { cents ->
                        Text(Fmt.currency(Amounts.fromCents(cents), currencyCode), style = Typo.rowAmount, color = c.ink)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(c.accentSoft)
                            .padding(horizontal = 8.dp, vertical = 3.dp),
                    ) {
                        Text(
                            stringResource(R.string.bank_wallet_pair_keep_badge),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                        )
                    }
                    if (pair.inheritsMerchantFromWallet) {
                        Text(stringResource(R.string.bank_wallet_pair_merchant_inherited), style = Typo.caption, color = c.smoke)
                    }
                }
            }

            // Scheda Wallet (segnata come doppione)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.fog.copy(alpha = 0.55f))
                    .padding(12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        wallet.sourceLabel + (wallet.last4?.let { " · ••$it" }.orEmpty()),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                    )
                    Text(
                        stringResource(
                            if (walletVerified) R.string.bank_wallet_pair_dup_verified_subtitle
                            else R.string.bank_wallet_pair_dup_subtitle
                        ),
                        style = Typo.caption,
                        color = c.smoke,
                    )
                }
                wallet.amountCents?.let { cents ->
                    Text(Fmt.currency(Amounts.fromCents(cents), currencyCode), style = Typo.secondary, color = c.smoke)
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SmallPill(stringResource(R.string.bank_wallet_pair_keep_one), primary = true) { onKeepOne(null) }
                SmallPill(stringResource(R.string.bank_wallet_pair_separate), primary = false, onClick = onSeparate)
            }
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
