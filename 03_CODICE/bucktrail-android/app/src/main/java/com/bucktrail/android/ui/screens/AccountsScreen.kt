package com.bucktrail.android.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankConnectionStatus
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.connection
import com.bucktrail.android.banknotif.connectionStatus
import com.bucktrail.android.banknotif.ui.BankConnectionStatusLabel
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.toData
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.AccountData
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.HomeProjection
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.accountTypeCategoryProxy
import com.bucktrail.android.ui.accountTypeIcon
import com.bucktrail.android.ui.accountTypeRes
import com.bucktrail.android.ui.components.CategoryIconBox
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.HeroCard
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.PlainIconButton
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideEmptyStateView
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
import com.bucktrail.android.ui.guide.GuideTipId
import com.bucktrail.android.ui.guide.conditionalGuideAnchor
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import java.time.LocalDate
import java.time.ZoneId
import androidx.compose.ui.text.style.TextOverflow
import com.bucktrail.android.domain.AccountEditing
import com.bucktrail.android.domain.SwipeRules
import com.bucktrail.android.domain.SwipeTone
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.RoundIconButton
import com.bucktrail.android.ui.components.SwipeAction
import com.bucktrail.android.ui.components.SwipeableRow
import com.bucktrail.android.ui.components.dashedBorder

/** Azioni sui conti, raccolte per non allungare le firme. */
class AccountActions(
    val onAdd: () -> Unit, val onEdit: (AccountEntity) -> Unit, val onDelete: (AccountEntity) -> Unit,
    val onArchive: (AccountEntity, Boolean) -> Unit, val onExclude: (AccountEntity, Boolean) -> Unit,
    val onSettings: () -> Unit,
    val onSaveOrderJson: (String) -> Unit = {},
    val allowDelete: () -> Boolean = { true },
)

/** Conti (§4.7): hero «Patrimonio totale / A conti fatti», gruppi Liquidità e Risparmio e investimenti, archiviati. */
@Composable
fun AccountsScreen(
    data: AppData,
    actions: AccountActions,
    today: LocalDate = LocalDate.now(),
    zone: ZoneId = ZoneId.systemDefault(),
    bankSnapshot: BankInboxSnapshot = BankInboxSnapshot(),
    isPaywallOpen: Boolean = false,
    isModalSheetOpen: Boolean = false,
) {
    val c = Bt.colors
    val ledger = data.ledger
    val hidden = data.prefs.hideBalance
    val currency = data.prefs.currencyCode
    val splitIndex = data.splitIndex
    val calc = remember(ledger.accounts, ledger.transactions, ledger.splits, ledger.splitPayments, today, zone, splitIndex, data.prefs.splitsIncludeInForecast) {
        val txs = ledger.transactionData
        val accounts = ledger.accountData
        val includedIds = accounts.asSequence()
            .filter { !it.isArchived && !it.isExcludedFromTotal }
            .mapNotNull { runCatching { java.util.UUID.fromString(it.id) }.getOrNull() }
            .toSet()
        val forecast = HomeProjection.forecastWithCredits(
            Balance.totalExpectedInMonth(accounts, txs, today, zone),
            splitIndex,
            includedIds,
            today,
            data.prefs.splitsIncludeInForecast,
            zone,
        )
        object {
            val total = Balance.total(accounts, txs)
            val future = forecast.totalExpected
            val appliedCredits = forecast.appliedCredits
            val current = accounts.associate { it.id to Balance.current(it, txs) }
            val futureBy = accounts.associate { it.id to Balance.expectedInMonth(it, txs, today, zone) }
            val txCount = ledger.transactions.groupingBy { it.accountId }.eachCount()
        }
    }
    val active = ledger.accounts.filter { !it.isArchived }
    val archived = ledger.accounts.filter { it.isArchived }
    var showArchived by rememberSaveable { mutableStateOf(false) }
    var showOrderSheet by remember { mutableStateOf(false) }
    var toDelete by remember { mutableStateOf<AccountEntity?>(null) }
    val orderState = remember(data.prefs.accountsTabOrderJson) {
        com.bucktrail.android.domain.AccountsTabOrderState.decode(data.prefs.accountsTabOrderJson)
    }
    val connectionStatuses = active.filter { AccountType.from(it.type) != AccountType.Cash }.associate { account ->
        account.id to bankSnapshot.connectionStatus(bankSnapshot.connection(account.id, account.id in data.prefs.accountBankNotifIds))
    }
    val ctx = AccountRowContext(calc.current, calc.futureBy, currency, hidden, data.prefs.balanceThresholds, connectionStatuses, actions) {
        if (actions.allowDelete()) toDelete = it
    }

    Column(Modifier.verticalScroll(rememberScrollState(), enabled = !(com.bucktrail.android.ui.guide.LocalGuideController.current?.locksUnderlyingScroll ?: false)).padding(bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp)) {
        PageHeader(stringResource(R.string.conti)) {
            com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.ACCOUNTS, "btn_accountsMapHelp")
            if (active.isNotEmpty() || archived.isNotEmpty()) {
                PlainIconButton(
                    "arrow.up.arrow.down",
                    stringResource(R.string.account_order_title),
                    { showOrderSheet = true },
                    Modifier.guideAnchor(GuideAnchorId.ACCOUNTS_ORDER_BUTTON, cornerRadiusDp = 14f, paddingDp = 4f).testTag("btn_accountsOrder"),
                )
            }
            PlainIconButton("gearshape", stringResource(R.string.impostazioni), actions.onSettings, Modifier.testTag("btn_openSettings"))
        }
        Column(Modifier.padding(horizontal = Dim.cardMargin.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            HeroCard(Modifier.fillMaxWidth().layout { m, cs ->
                // Spazio sotto la card = 10dp, come tra la card Budget e i budget (18 di colonna − 8).
                val p = m.measure(cs)
                layout(p.width, (p.height - 8.dp.roundToPx()).coerceAtLeast(0)) { p.place(0, 0) }
            }.guideAnchor(GuideAnchorId.ACCOUNTS_HERO_CARD, cornerRadiusDp = 24f, paddingDp = 6f), padding = 0.dp) {
                Column(Modifier.padding(horizontal = 20.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.patrimonio_totale), style = Typo.secondary, color = c.heroSecondary)
                    FitText(money(calc.total, currency, hidden), Typo.heroAmountSm, c.heroText, Modifier.testTag("accounts_total"))
                    Spacer(Modifier.height(6.dp))
                    Box(Modifier.fillMaxWidth().height(1.dp).background(c.heroDivider))
                    Spacer(Modifier.height(4.dp))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.a_conti_fatti), style = Typo.secondary, color = c.heroSecondary, modifier = Modifier.weight(1f).padding(end = 8.dp))
                        FitText(money(calc.future, currency, hidden), Typo.rowAmount, c.heroPlanned, Modifier.weight(1f), minScale = 0.6f, textAlign = androidx.compose.ui.text.style.TextAlign.End)
                    }
                    if (calc.appliedCredits.compareTo(BigDecimal.ZERO) > 0) {
                        Row(
                            Modifier.fillMaxWidth().padding(top = 2.dp).testTag("accounts_openCredits"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            Icon(SfIcons.forName("person.2.fill"), null, tint = c.heroPlanned, modifier = Modifier.size(12.dp))
                            Text(
                                stringResource(R.string.di_cui_da_recuperare, money(calc.appliedCredits, currency, hidden)),
                                style = Typo.caption.copy(fontFeatureSettings = "tnum"),
                                color = c.heroPlanned,
                            )
                        }
                    }
                }
            }
            if (active.size >= 2) {
                GuideInlineTipSlot(
                    id = GuideTipId.T09_ACCOUNTS,
                    condition = true,
                    isDemoMode = ledger.demo,
                    isPaywallOpen = isPaywallOpen,
                    isModalSheetOpen = isModalSheetOpen,
                )
            }
            if (active.isEmpty() && archived.isEmpty()) {
                GuideEmptyStateView(
                    title = stringResource(R.string.guide_empty_accounts_title),
                    bodyText = stringResource(R.string.guide_empty_accounts_body),
                    primaryTitle = stringResource(R.string.guide_empty_accounts_cta),
                    onPrimaryClick = actions.onAdd,
                    primaryTag = "guide_empty_acc_add",
                )
            } else {
                if (orderState.mode == com.bucktrail.android.domain.AccountsDisplayMode.FLAT) {
                    val flatOrdered = com.bucktrail.android.domain.AccountOrdering.orderList(
                        accounts = active,
                        sortMode = orderState.flatSortMode,
                        customIds = orderState.flatCustomIds,
                        id = { it.id },
                        name = { it.name },
                        balance = { calc.current[it.id] ?: BigDecimal.ZERO },
                        isExcluded = { it.isExcludedFromTotal },
                    )
                    if (flatOrdered.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface)) {
                            flatOrdered.forEachIndexed { i, acc ->
                                key(acc.id) {
                                    if (i > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                                    Box(Modifier.conditionalGuideAnchor(i == 0, GuideAnchorId.ACCOUNTS_FIRST_ROW, cornerRadiusDp = 18f, paddingDp = 4f, lockHorizontal = true)) {
                                        AccountRow(acc, ctx, archivedRow = false)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    val groups = com.bucktrail.android.domain.AccountOrdering.orderedGroups(
                        activeAccounts = active,
                        state = orderState,
                        id = { it.id },
                        name = { it.name },
                        group = { com.bucktrail.android.domain.AccountCategoryGroup.groupForRawType(it.type) },
                        balance = { calc.current[it.id] ?: BigDecimal.ZERO },
                        isExcluded = { it.isExcludedFromTotal },
                    )
                    groups.forEachIndexed { groupIdx, (group, groupAccounts) ->
                        AccountGroup(
                            title = com.bucktrail.android.ui.components.accountGroupLabel(group),
                            accounts = groupAccounts,
                            ctx = ctx,
                            preOrdered = true,
                            anchorFirstRow = groupIdx == 0,
                        )
                    }
                }
                if (archived.isNotEmpty()) {
                    val orderedArchived = com.bucktrail.android.domain.AccountOrdering.orderList(
                        accounts = archived,
                        sortMode = orderState.archivedSortMode,
                        customIds = orderState.archivedCustomIds,
                        id = { it.id },
                        name = { it.name },
                        balance = { calc.current[it.id] ?: BigDecimal.ZERO },
                        isExcluded = { it.isExcludedFromTotal },
                    )
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        ArchivedToggle(orderedArchived.size, showArchived, { showArchived = !showArchived })
                        if (showArchived) {
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface)) {
                                orderedArchived.forEachIndexed { i, acc ->
                                    key(acc.id) {
                                        if (i > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                                        AccountRow(acc, ctx, archivedRow = true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showOrderSheet) {
        com.bucktrail.android.ui.components.AccountsOrderSheet(
            activeAccounts = active,
            archivedAccounts = archived,
            balances = calc.current,
            currency = currency,
            hidden = hidden,
            initialJson = data.prefs.accountsTabOrderJson,
            onSave = actions.onSaveOrderJson,
            onClose = { showOrderSheet = false },
        )
    }

    toDelete?.let { acc ->
        val count = calc.txCount[acc.id] ?: 0
        val impact = remember(acc.id, ledger.transactions, ledger.splits, ledger.splitPayments) {
            val accTxIds = ledger.transactions.asSequence()
                .filter { it.accountId == acc.id }
                .mapNotNull { runCatching { java.util.UUID.fromString(it.id) }.getOrNull() }
                .toSet()
            com.bucktrail.android.domain.SplitDeletion.accountDeletionImpact(
                accountTransactionIds = accTxIds,
                splits = ledger.splits.mapNotNull { it.toSnapshot() },
                payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
            )
        }
        val impactMessage = if (impact.hasSplitImpact) {
            val splitsText = pluralStringResource(
                R.plurals.split_account_delete_splits_count,
                impact.splitExpenseCount,
                impact.splitExpenseCount,
            )
            val reimbText = pluralStringResource(
                R.plurals.split_account_delete_reimbursements_count,
                impact.reimbursementCount,
                impact.reimbursementCount,
            )
            stringResource(R.string.split_account_delete_impact, splitsText, reimbText)
        } else null
        val baseMessage = if (count == 0) {
            stringResource(R.string.delete_confirm_account_empty, acc.name)
        } else {
            pluralStringResource(R.plurals.delete_confirm_account_with_txs, count, acc.name, count)
        }
        val fullMessage = listOfNotNull(baseMessage, impactMessage).joinToString(" ")
        BtAlert(
            title = stringResource(R.string.elimina),
            message = fullMessage,
            confirm = stringResource(R.string.elimina),
            onConfirm = { toDelete = null; actions.onDelete(acc) }, onDismiss = { toDelete = null }, dismissLabel = stringResource(R.string.annulla),
            modifier = Modifier.testTag("alert_deleteAccount"),
        )
    }
}

private class AccountRowContext(
    val current: Map<String, BigDecimal>, val future: Map<String, BigDecimal>, val currency: String, val hidden: Boolean,
    val thresholds: Map<String, String>, val bankStatuses: Map<String, BankConnectionStatus>, val actions: AccountActions, val requestDelete: (AccountEntity) -> Unit,
)

@Composable
private fun ArchivedToggle(count: Int, expanded: Boolean, onClick: () -> Unit) {
    val c = Bt.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("accounts_archived").dashedBorder(c.filterBorder, 16.dp, 5.dp, 4.dp)
            .clip(RoundedCornerShape(16.dp)).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(R.string.archiviati), style = Typo.rowName, color = c.smoke, modifier = Modifier.weight(1f))
        Text("$count", style = Typo.rowAmount, color = c.smoke)
        Icon(SfIcons.forName(if (expanded) "chevron.up" else "chevron.down"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun AccountGroup(title: String, accounts: List<AccountEntity>, ctx: AccountRowContext, preOrdered: Boolean = false, anchorFirstRow: Boolean = false) {
    if (accounts.isEmpty()) return
    val c = Bt.colors
    val ordered = if (preOrdered) accounts else AccountEditing.includedFirst(accounts) { it.isExcludedFromTotal }
    val total = accounts.filter { !it.isExcludedFromTotal }.fold(BigDecimal.ZERO) { a, acc -> a + (ctx.current[acc.id] ?: BigDecimal.ZERO) }
    Column {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(title, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.smoke, modifier = Modifier.weight(1f).padding(end = 8.dp))
            FitText(money(total, ctx.currency, ctx.hidden), Typo.secondary.copy(fontWeight = FontWeight.SemiBold), c.smoke, Modifier.weight(1f), minScale = 0.6f, textAlign = androidx.compose.ui.text.style.TextAlign.End)
        }
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface)) {
            ordered.forEachIndexed { i, acc ->
                key(acc.id) {
                    if (i > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                    Box(Modifier.conditionalGuideAnchor(anchorFirstRow && i == 0, GuideAnchorId.ACCOUNTS_FIRST_ROW, cornerRadiusDp = 18f, paddingDp = 4f, lockHorizontal = true)) {
                        AccountRow(acc, ctx, archivedRow = false)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AccountRow(account: AccountEntity, ctx: AccountRowContext, archivedRow: Boolean) {
    val c = Bt.colors
    val current = ctx.current[account.id] ?: BigDecimal.ZERO
    val future = ctx.future[account.id] ?: BigDecimal.ZERO
    val hidden = ctx.hidden
    val type = AccountType.from(account.type)
    val excluded = account.isExcludedFromTotal
    val threshold = AccountEditing.threshold(ctx.thresholds[account.id])
    val below = !hidden && AccountEditing.isBelowThreshold(current, threshold)
    var menu by remember { mutableStateOf(false) }
    val smoke = archivedRow
    val labelRestore = stringResource(R.string.ripristina)
    val labelDeleteForever = stringResource(R.string.elimina_definitivamente)
    val labelEdit = stringResource(R.string.modifica)
    val labelArchive = stringResource(R.string.archivia)
    val labelDelete = stringResource(R.string.elimina)
    // S-91u: swipe centralizzato via SwipeRules, uniforme a Movimenti (sinistra = Elimina con conferma; nessuno swipe destra; tap = Modifica; menu lungo = azioni).
    val swipeSpec = SwipeRules.accountSpec(isArchived = archivedRow)
    val deleteSwipe = swipeSpec.trailing.firstOrNull()?.let { desc ->
        val bg = if (desc.tone == SwipeTone.DANGER) c.danger else c.smoke
        SwipeAction(labelDelete, SfIcons.forName(desc.iconName), bg, c.onAccent)
    }
    SwipeableRow(
        deleteAction = deleteSwipe,
        onDelete = { ctx.requestDelete(account); false },
        toggleAction = null, onToggle = {},
        modifier = Modifier.testTag("accountRow_${account.name}"),
    ) {
        Box {
            Row(
                Modifier.fillMaxWidth().combinedClickable(onClick = { ctx.actions.onEdit(account) }, onLongClick = { menu = true })
                    .semantics {
                        customActions = if (archivedRow) {
                            listOf(
                                CustomAccessibilityAction(labelRestore) { ctx.actions.onArchive(account, false); true },
                                CustomAccessibilityAction(labelDeleteForever) { ctx.requestDelete(account); true },
                            )
                        } else {
                            listOf(
                                CustomAccessibilityAction(labelEdit) { ctx.actions.onEdit(account); true },
                                CustomAccessibilityAction(labelArchive) { ctx.actions.onArchive(account, true); true },
                                CustomAccessibilityAction(labelDelete) { ctx.requestDelete(account); true },
                            )
                        }
                    }
                    .padding(horizontal = 14.dp, vertical = Dim.rowVPad.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                CategoryIconBox(accountTypeIcon(type), accountTypeCategoryProxy(type), radius = 13.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        Text(account.name, style = Typo.rowName, color = if (smoke) c.smoke else c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    }
                    when {
                        excluded -> Text(stringResource(R.string.escluso_dal_totale), style = Typo.caption, color = c.smoke, maxLines = 1)
                        below -> Text(stringResource(R.string.sotto_la_soglia_di, Fmt.currency(checkNotNull(threshold), ctx.currency)),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.plannedText, maxLines = 2)
                        else -> Text(stringResource(accountTypeRes(type)), style = Typo.caption, color = c.smoke, maxLines = 1)
                    }
                    if (com.bucktrail.android.banknotif.BankFeatureFlags.genericNotificationsEnabled) {
                        ctx.bankStatuses[account.id]?.takeUnless { it == BankConnectionStatus.OFF }?.let {
                            BankConnectionStatusLabel(it)
                        }
                    }
                }
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(money(current, ctx.currency, hidden), style = Typo.rowAmount, color = if (excluded || smoke) c.smoke else c.ink, maxLines = 1, softWrap = false)
                    if ((future - current).abs() > BigDecimal("0.001") && !hidden) Text("→ " + Fmt.currency(future, ctx.currency), style = Typo.caption, color = c.plannedText, maxLines = 1, softWrap = false)
                }
            }
            DropdownMenu(menu, { menu = false }) {
                if (archivedRow) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.ripristina)) }, leadingIcon = { Icon(SfIcons.forName("arrow.uturn.left"), null, modifier = Modifier.size(18.dp)) }, modifier = Modifier.testTag("account_restore"), onClick = { menu = false; ctx.actions.onArchive(account, false) })
                    DropdownMenuItem(text = { Text(stringResource(R.string.elimina_definitivamente), color = c.danger) }, leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) }, onClick = { menu = false; ctx.requestDelete(account) })
                } else {
                    DropdownMenuItem(text = { Text(stringResource(R.string.modifica)) }, leadingIcon = { Icon(SfIcons.forName("pencil"), null, modifier = Modifier.size(18.dp)) }, modifier = Modifier.testTag("account_edit"), onClick = { menu = false; ctx.actions.onEdit(account) })
                    DropdownMenuItem(
                        text = { Text(stringResource(if (excluded) R.string.includi_nel_totale else R.string.escludi_dal_totale)) }, modifier = Modifier.testTag("account_exclude"), leadingIcon = { Icon(SfIcons.forName("eye.slash"), null, modifier = Modifier.size(18.dp)) }, 
                        onClick = { menu = false; ctx.actions.onExclude(account, !excluded) },
                    )
                    DropdownMenuItem(text = { Text(stringResource(R.string.archivia)) }, leadingIcon = { Icon(SfIcons.forName("archivebox"), null, modifier = Modifier.size(18.dp)) }, modifier = Modifier.testTag("account_archive"), onClick = { menu = false; ctx.actions.onArchive(account, true) })
                    DropdownMenuItem(text = { Text(stringResource(R.string.elimina), color = c.danger) }, leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) }, onClick = { menu = false; ctx.requestDelete(account) })
                }
            }
        }
    }
}

