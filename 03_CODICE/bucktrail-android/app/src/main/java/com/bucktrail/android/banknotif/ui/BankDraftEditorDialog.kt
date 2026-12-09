package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankAccountAssociation
import com.bucktrail.android.banknotif.BankFeatureFlags
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankAccountMatch
import com.bucktrail.android.banknotif.BankAccountMatchState
import com.bucktrail.android.banknotif.BankAssociationState
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankTransferAccountMatch
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankWalletPairing
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import java.text.DateFormat
import java.util.Date

internal data class RecordedBankTransfer(
    val route: Pair<AccountEntity, AccountEntity>?,
    val amountCents: Long,
    val date: Long,
    val amountCompatible: Boolean,
    val accountsCompatible: Boolean,
)

@Composable
internal fun BankDraftEditorDialog(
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
    val selectedAccountId = if (association.locked) association.accountId else manualAccountId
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
                } else if (BankFeatureFlags.genericNotificationsEnabled) {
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
                    if (!association.locked && !showAllAccounts &&
                        orderedCandidates.second.size > orderedCandidates.first.size
                    ) {
                        Text(
                            text = stringResource(R.string.bank_notif_other_account),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            modifier = Modifier.clickable { showAllAccounts = true }.padding(vertical = 2.dp),
                        )
                    }
                    if (!association.locked && (association.suggestLinkToSource || chosenOutsideScope) &&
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
                    if (firstLocalId != null && !association.locked) {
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
                            association.locked,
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
internal fun DraftTransferAccount(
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

