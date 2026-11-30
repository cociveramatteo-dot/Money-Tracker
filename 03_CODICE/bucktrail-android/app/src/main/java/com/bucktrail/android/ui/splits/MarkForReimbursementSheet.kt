package com.bucktrail.android.ui.splits

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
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
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.SplitEditorDraft
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitMath
import com.bucktrail.android.domain.canMarkForReimbursement
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.CategoryIconBox
import com.bucktrail.android.ui.components.PrimaryButton
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.screens.amountValue
import com.bucktrail.android.ui.screens.localDate
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/**
 * «Segna come da rimborsare» (progetto S-80 §6.2, parità con `MarkForReimbursementSheet.swift`):
 * divide una spesa già salvata riusando `SplitEditor`. Crea solo lo `SplitEntity` (nessun campo nuovo su `TransactionEntity`, A1).
 */
@Composable
fun MarkForReimbursementSheet(
    transaction: TransactionEntity,
    splits: List<SplitEntity>,
    currencyCode: String,
    hideBalance: Boolean,
    today: LocalDate,
    zone: ZoneId,
    onSaveSplit: suspend (SplitEntity) -> Boolean,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val res = LocalContext.current.resources
    val scope = rememberCoroutineScope()

    val txAmount = remember(transaction.amountCents) { transaction.amountValue() }
    val txUuid = remember(transaction.id) { runCatching { UUID.fromString(transaction.id) }.getOrElse { UUID.randomUUID() } }
    val splitSnapshots = remember(splits) { splits.mapNotNull { it.toSnapshot() } }
    val recentNames = remember(splitSnapshots) { SplitEditorDraft.recentParticipantNames(splitSnapshots, limit = 8) }

    var draft by remember(transaction.id) {
        val base = SplitEditorDraft()
        val equalQuota = SplitMath.computeEqualShares(txAmount, base.participants.size, base.includeMe, currencyCode)
            .participantShares.firstOrNull()?.let { localizedEditableAmount(it, currencyCode) }.orEmpty()
        mutableStateOf(base.copy(quotaText = equalQuota))
    }
    var saving by remember { mutableStateOf(false) }
    var showError by remember { mutableStateOf(false) }

    val evaluation = remember(draft, txAmount, txUuid, transaction, currencyCode) {
        draft.evaluate(
            amount = txAmount,
            expenseId = txUuid,
            expenseDate = Instant.ofEpochMilli(transaction.date),
            isDone = transaction.isDone,
            templateId = transaction.templateId,
            recurringFrequency = transaction.recurringFrequency,
            existingSplit = null,
            payments = emptyList(),
            transactions = emptyList(),
            currencyCode = currencyCode,
        )
    }

    val isSaveDisabled = evaluation.validationError != null || saving

    fun isStillEligible(): Boolean {
        val snap = transaction.toSplitTxSnapshot() ?: return false
        val matching = splits.filter { it.expenseTransactionId.equals(transaction.id, ignoreCase = true) }
            .mapNotNull { it.toSnapshot() }
        val idx = SplitIndex.build(matching, emptyList(), listOf(snap), currencyCode)
        return idx.canMarkForReimbursement(snap)
    }

    SheetPage(
        title = stringResource(R.string.split_mark_for_reimbursement),
        onDismiss = { if (!saving) onClose() },
        leading = {
            BarAction(
                stringResource(R.string.annulla),
                { if (!saving) onClose() },
                pill = false,
                color = c.smoke,
                modifier = Modifier.testTag("btn_cancelMarkReimbursement"),
            )
        },
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = Dim.screenMargin.dp)
                .padding(top = Dim.l.dp, bottom = Dim.xxl.dp)
                .testTag("markReimbursement_sheet"),
            verticalArrangement = Arrangement.spacedBy(Dim.xl.dp),
        ) {
            // Testata spesa
            val amountText = if (hideBalance) "•••• ${Fmt.currencySymbol(currencyCode)}" else Fmt.currency(txAmount, currencyCode)
            val subtitle = listOf(categoryLabel(transaction.category, res), Fmt.dayMonth(transaction.localDate(zone), today, res))
                .filter { it.isNotEmpty() }
                .joinToString(" · ")
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(c.surface)
                    .padding(14.dp)
                    .semantics(mergeDescendants = true) {}
                    .testTag("markReimbursement_expense"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
            ) {
                CategoryIconBox(OverduePlannedMovements.resolvedCategoryIcon(transaction), transaction.category, size = 42.dp, radius = 13.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(transaction.name, style = Typo.rowName, color = c.ink)
                    Text(subtitle, style = Typo.caption, color = c.smoke)
                }
                Text("\u2212$amountText", style = Typo.rowAmount, color = c.ink, maxLines = 1, softWrap = false)
            }

            SplitEditor(
                draft = draft,
                onDraftChange = { draft = it },
                amount = txAmount,
                evaluation = evaluation,
                currencyCode = currencyCode,
                recentNames = recentNames,
                hasExistingSplit = false,
                onRemoveDivision = {},
            )

            Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
                PrimaryButton(
                    text = stringResource(R.string.split_save),
                    enabled = !isSaveDisabled,
                    modifier = Modifier.testTag("btn_saveMarkReimbursement"),
                    onClick = {
                        if (isSaveDisabled) return@PrimaryButton
                        if (!isStillEligible()) {
                            showError = true
                            return@PrimaryButton
                        }
                        saving = true
                        scope.launch {
                            val entity = SplitEntity.fromParticipants(
                                expenseTransactionId = transaction.id,
                                participants = draft.toParticipantsForSave(),
                                id = draft.id.toString(),
                                mode = draft.mode,
                                includeMe = draft.includeMe,
                            )
                            val ok = onSaveSplit(entity)
                            saving = false
                            if (ok) onClose() else showError = true
                        }
                    },
                )
                evaluation.validationError?.let { err ->
                    Text(
                        stringResource(R.string.split_save_blocked, stringResource(splitValidationErrorRes(err))),
                        style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                        color = c.danger,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().testTag("markReimbursement_saveBlocked"),
                    )
                }
            }
        }
    }

    if (showError) {
        BtAlert(
            title = stringResource(R.string.split_mark_error_title),
            message = stringResource(R.string.split_mark_error_message),
            confirm = stringResource(R.string.split_ok),
            onConfirm = { showError = false; onClose() },
            onDismiss = { showError = false; onClose() },
            dismissLabel = "",
            destructive = false,
        )
    }
}
