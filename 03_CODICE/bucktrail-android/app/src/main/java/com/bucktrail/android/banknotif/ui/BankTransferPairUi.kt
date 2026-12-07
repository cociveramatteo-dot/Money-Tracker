package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankAssociationState
import com.bucktrail.android.banknotif.BankDraftAccounts
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankTransferPair
import com.bucktrail.android.banknotif.BankTransferPairReason
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

// MARK: - Strato 4 · Schede trasferimenti Compose (§28.4-28.6, mockup 06 & 07)

@Composable
internal fun pairReasonCaption(pair: BankTransferPair, debit: BankDraftItem, credit: BankDraftItem): String {
    val minutes = kotlin.math.abs(credit.eventAtEpochSeconds - debit.eventAtEpochSeconds) / 60L
    val timePart = if (minutes < 60L) "$minutes min" else "${minutes / 60L} h"
    return when (pair.reason) {
        BankTransferPairReason.SAME_REFERENCE -> stringResource(R.string.bank_notif_transfer_reason_ref)
        BankTransferPairReason.SELF_COUNTERPARTY -> if (!pair.reasonDetail.isNullOrEmpty()) {
            stringResource(R.string.bank_notif_transfer_reason_self_named, pair.reasonDetail, timePart)
        } else stringResource(R.string.bank_notif_transfer_reason_self)
        BankTransferPairReason.INSTITUTION_MATCH -> stringResource(
            R.string.bank_notif_transfer_reason_institution,
            pair.reasonDetail ?: credit.sourceLabel,
            timePart,
        )
        BankTransferPairReason.COUNTERPARTY_IDENTIFIER -> stringResource(R.string.bank_notif_transfer_reason_iban)
        BankTransferPairReason.LEARNED_PAIR -> stringResource(R.string.bank_notif_transfer_reason_learned)
        BankTransferPairReason.APPROX_WITH_FEE -> stringResource(R.string.bank_notif_transfer_reason_fee)
        BankTransferPairReason.USER_PROMOTED -> stringResource(R.string.bank_notif_transfer_reason_user)
        BankTransferPairReason.AMOUNT_AND_TIME -> stringResource(R.string.bank_notif_transfer_reason_amount_time, timePart)
    }
}

@Composable
internal fun FusedTransferPairCard(
    pair: BankTransferPair,
    debitDraft: BankDraftItem,
    creditDraft: BankDraftItem,
    accounts: List<AccountEntity>,
    rules: BankDraftAccounts,
    currencyCode: String,
    recordFeeAsExpense: Boolean,
    onToggleRecordFee: (Boolean) -> Unit,
    onConfirm: (debitId: String, creditId: String, amountCents: Long) -> Unit,
    onEdit: () -> Unit,
    onSeparate: () -> Unit,
) {
    val c = Bt.colors
    val debitAssoc = remember(debitDraft, rules) { rules.resolveAssociation(debitDraft) }
    val creditAssoc = remember(creditDraft, rules) { rules.resolveAssociation(creditDraft) }
    val debitAcc = accounts.firstOrNull { it.id == debitAssoc.accountId }
    val creditAcc = accounts.firstOrNull { it.id == creditAssoc.accountId }
    val hasFee = (pair.feeCents ?: 0L) > 0L
    val transferCents = if (hasFee) (creditDraft.amountCents ?: debitDraft.amountCents) else (debitDraft.amountCents ?: creditDraft.amountCents)
    val canConfirm = debitAcc != null && creditAcc != null && debitAcc.id != creditAcc.id &&
        (transferCents ?: 0L) > 0L &&
        debitDraft.foreignAmount(currencyCode) == null && creditDraft.foreignAmount(currencyCode) == null

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(c.surface)
            .border(1.4.dp, c.transfer, RoundedCornerShape(18.dp))
            .padding(14.dp)
            .testTag("bank_transfer_pair_fused_card"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.bank_notif_transfer_pair_badge),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.transfer,
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(c.transfer.copy(alpha = 0.12f))
                    .padding(horizontal = 10.dp, vertical = 4.dp),
            )
            if (transferCents != null) {
                Column(horizontalAlignment = Alignment.End) {
                    Text(
                        text = Fmt.currency(Amounts.fromCents(transferCents), currencyCode),
                        style = Typo.rowAmount,
                        color = c.transfer,
                    )
                    if (hasFee && pair.feeCents != null) {
                        Text(
                            text = stringResource(
                                R.string.bank_notif_transfer_fee_pill,
                                Fmt.currency(Amounts.fromCents(pair.feeCents), currencyCode),
                            ),
                            style = Typo.caption,
                            color = c.smoke,
                        )
                    }
                }
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = stringResource(R.string.bank_notif_transfer_pair_title),
                style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                color = c.ink,
            )
            Text(
                text = pairReasonCaption(pair, debitDraft, creditDraft),
                style = Typo.caption,
                color = c.smoke,
            )
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(c.fog.copy(alpha = 0.55f))
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = "${stringResource(R.string.bank_notif_transfer_from_short)}: ${debitAcc?.name ?: stringResource(R.string.bank_notif_transfer_choose_account)}",
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = if (debitAcc != null) c.ink else c.plannedText,
            )
            Text(
                text = "${stringResource(R.string.bank_notif_transfer_to_short)}: ${creditAcc?.name ?: stringResource(R.string.bank_notif_transfer_choose_account)}",
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = if (creditAcc != null) c.ink else c.plannedText,
            )
        }

        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = "↑ ${debitDraft.sourceLabel} · ${debitDraft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—"}",
                style = Typo.caption,
                color = c.smoke,
            )
            Text(
                text = "↓ ${creditDraft.sourceLabel} · ${creditDraft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—"}",
                style = Typo.caption,
                color = c.smoke,
            )
        }

        if (hasFee && pair.feeCents != null) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(
                        R.string.bank_notif_transfer_record_fee_toggle,
                        Fmt.currency(Amounts.fromCents(pair.feeCents), currencyCode),
                    ),
                    style = Typo.caption.copy(fontWeight = FontWeight.Medium),
                    color = c.ink,
                    modifier = Modifier.weight(1f),
                )
                Switch(checked = recordFeeAsExpense, onCheckedChange = onToggleRecordFee)
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (canConfirm && transferCents != null && debitAcc != null && creditAcc != null) {
                val confirmDebitId = debitAcc.id
                val confirmCreditId = creditAcc.id
                Text(
                    text = stringResource(R.string.bank_notif_confirm_cta),
                    style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                    color = c.onAccent,
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(c.transfer)
                        .clickable { onConfirm(confirmDebitId, confirmCreditId, transferCents) }
                        .padding(horizontal = 14.dp, vertical = 8.dp)
                        .testTag("bank_transfer_pair_confirm"),
                )
            }
            Text(
                text = stringResource(R.string.modifica),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.ink,
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(c.fog)
                    .clickable(onClick = onEdit)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .testTag("bank_transfer_pair_edit"),
            )
            Text(
                text = stringResource(R.string.bank_notif_transfer_separate),
                style = Typo.caption.copy(fontWeight = FontWeight.Medium),
                color = c.smoke,
                modifier = Modifier
                    .clickable(onClick = onSeparate)
                    .padding(horizontal = 10.dp, vertical = 8.dp)
                    .testTag("bank_transfer_pair_separate"),
            )
        }
    }
}

@Composable
internal fun SuggestedTransferPairCard(
    pair: BankTransferPair,
    debitDraft: BankDraftItem,
    creditDraft: BankDraftItem,
    currencyCode: String,
    onPromote: () -> Unit,
    onReject: () -> Unit,
) {
    val c = Bt.colors
    val dash = remember { PathEffect.dashPathEffect(floatArrayOf(14f, 10f), 0f) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(c.transfer.copy(alpha = 0.05f))
            .drawBehind {
                drawRoundRect(
                    color = c.transfer,
                    cornerRadius = CornerRadius(20.dp.toPx()),
                    style = Stroke(width = 1.2.dp.toPx(), pathEffect = dash),
                )
            }
            .padding(14.dp)
            .testTag("bank_transfer_pair_suggested_frame"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = stringResource(R.string.bank_notif_transfer_suggested_banner),
            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
            color = c.transfer,
        )
        val suggestedFee = pair.feeCents?.takeIf { it > 0L }
        if (suggestedFee != null) {
            Text(
                text = stringResource(
                    R.string.bank_notif_transfer_suggested_fee_note,
                    Fmt.currency(Amounts.fromCents(suggestedFee), currencyCode),
                ),
                style = Typo.caption,
                color = c.smoke,
            )
        }
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(c.surface)
                .border(1.dp, c.divider, RoundedCornerShape(12.dp))
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = "↑ ${debitDraft.sourceLabel} · ${debitDraft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—"}",
                style = Typo.secondary,
                color = c.ink,
            )
            Text(
                text = "↓ ${creditDraft.sourceLabel} · ${creditDraft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—"}",
                style = Typo.secondary,
                color = c.ink,
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                text = stringResource(R.string.bank_notif_transfer_yes_cta),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.onAccent,
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(c.transfer)
                    .clickable(onClick = onPromote)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .testTag("bank_transfer_suggested_yes"),
            )
            Text(
                text = stringResource(R.string.bank_notif_transfer_no_cta),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.ink,
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(c.surface)
                    .border(1.dp, c.divider, RoundedCornerShape(999.dp))
                    .clickable(onClick = onReject)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .testTag("bank_transfer_suggested_no"),
            )
        }
    }
}

@Composable
internal fun AmbiguousTransferChoiceCard(
    anchor: BankDraftItem,
    candidates: List<BankDraftItem>,
    currencyCode: String,
    onPickCandidate: (BankDraftItem) -> Unit,
) {
    val c = Bt.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(c.transfer.copy(alpha = 0.06f))
            .border(1.dp, c.transfer, RoundedCornerShape(18.dp))
            .padding(14.dp)
            .testTag("bank_transfer_ambiguous_card"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = stringResource(R.string.bank_notif_transfer_which_title),
            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
            color = c.transfer,
        )
        Text(
            text = "${anchor.sourceLabel} · ${anchor.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—"}",
            style = Typo.caption,
            color = c.smoke,
        )
        candidates.forEach { cand ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(c.surface)
                    .border(1.dp, c.divider, RoundedCornerShape(12.dp))
                    .clickable { onPickCandidate(cand) }
                    .padding(10.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("${cand.sourceLabel} · ${cand.displayName}", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                Text(
                    cand.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) } ?: "—",
                    style = Typo.caption,
                    color = c.smoke,
                )
            }
        }
    }
}

@Composable
internal fun TransferPairEditorDialog(
    pair: BankTransferPair,
    debitDraft: BankDraftItem,
    creditDraft: BankDraftItem,
    accounts: List<AccountEntity>,
    rules: BankDraftAccounts,
    currencyCode: String,
    initialRecordFee: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (debitId: String, creditId: String, amountCents: Long, recordFee: Boolean) -> Unit,
) {
    val c = Bt.colors
    val digital = remember(accounts) { BankAccountIdentity.eligible(accounts).filterNot { it.isArchived } }
    val debitAssoc = remember(debitDraft, rules) { rules.resolveAssociation(debitDraft) }
    val creditAssoc = remember(creditDraft, rules) { rules.resolveAssociation(creditDraft) }
    // Regola d'oro §27.2: precompila SOLO se verified o probable; nel dubbio (choose/conflict) resta null.
    var debitId by remember(pair.id) {
        mutableStateOf(if (debitAssoc.state == BankAssociationState.VERIFIED || debitAssoc.state == BankAssociationState.PROBABLE) debitAssoc.accountId else null)
    }
    var creditId by remember(pair.id) {
        mutableStateOf(if (creditAssoc.state == BankAssociationState.VERIFIED || creditAssoc.state == BankAssociationState.PROBABLE) creditAssoc.accountId else null)
    }
    var recordFee by remember(pair.id) { mutableStateOf(initialRecordFee) }
    val effectiveDebit = if (debitAssoc.locked) debitAssoc.accountId else debitId
    val effectiveCredit = if (creditAssoc.locked) creditAssoc.accountId else creditId
    val hasFee = (pair.feeCents ?: 0L) > 0L
    val transferCents = if (hasFee) (creditDraft.amountCents ?: debitDraft.amountCents) else (debitDraft.amountCents ?: creditDraft.amountCents)
    val canSave = effectiveDebit != null && effectiveCredit != null && effectiveDebit != effectiveCredit &&
        (transferCents ?: 0L) > 0L

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.bank_notif_transfer_pair_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.verticalScroll(rememberScrollState())) {
                Text(stringResource(R.string.bank_notif_transfer_from_short), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
                if (debitAssoc.locked && debitAssoc.accountId != null) {
                    Text(accounts.firstOrNull { it.id == debitAssoc.accountId }?.name ?: "—", style = Typo.secondary, color = c.ink)
                } else {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        digital.forEach { acc ->
                            val selected = debitId == acc.id
                            Text(
                                text = acc.name,
                                style = Typo.caption.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal),
                                color = if (selected) c.onAccent else c.ink,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(if (selected) c.transfer else c.fog)
                                    .clickable { debitId = acc.id }
                                    .padding(horizontal = 10.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
                Text(stringResource(R.string.bank_notif_transfer_to_short), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
                if (creditAssoc.locked && creditAssoc.accountId != null) {
                    Text(accounts.firstOrNull { it.id == creditAssoc.accountId }?.name ?: "—", style = Typo.secondary, color = c.ink)
                } else {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        digital.forEach { acc ->
                            val selected = creditId == acc.id
                            Text(
                                text = acc.name,
                                style = Typo.caption.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal),
                                color = if (selected) c.onAccent else c.ink,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(if (selected) c.transfer else c.fog)
                                    .clickable { creditId = acc.id }
                                    .padding(horizontal = 10.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
                if (hasFee && pair.feeCents != null) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = stringResource(
                                R.string.bank_notif_transfer_record_fee_toggle,
                                Fmt.currency(Amounts.fromCents(pair.feeCents), currencyCode),
                            ),
                            style = Typo.caption,
                            color = c.ink,
                            modifier = Modifier.weight(1f),
                        )
                        Switch(checked = recordFee, onCheckedChange = { recordFee = it })
                    }
                }
            }
        },
        confirmButton = {
            Text(
                text = stringResource(R.string.bank_notif_confirm_cta),
                color = if (canSave) c.transfer else c.smoke,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clickable(enabled = canSave) {
                        if (effectiveDebit != null && effectiveCredit != null && transferCents != null) {
                            onConfirm(effectiveDebit, effectiveCredit, transferCents, recordFee)
                        }
                    }
                    .padding(8.dp),
            )
        },
        dismissButton = {
            Text(
                text = stringResource(R.string.annulla),
                color = c.smoke,
                modifier = Modifier.clickable(onClick = onDismiss).padding(8.dp),
            )
        },
    )
}
