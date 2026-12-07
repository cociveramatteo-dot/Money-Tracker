package com.bucktrail.android.ui.screens

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.MovementSwipeAction
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitStatus
import com.bucktrail.android.domain.SwipeRules
import com.bucktrail.android.domain.SwipeTone
import com.bucktrail.android.domain.canMarkForReimbursement
import com.bucktrail.android.ui.TransferPresentation
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.MovementRow
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SwipeAction
import com.bucktrail.android.ui.components.SwipeableRow
import com.bucktrail.android.ui.splits.SplitRowPresentation
import com.bucktrail.android.ui.theme.Bt
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/**
 * Riga movimento condivisa da Home e Movimenti (§4.2 + S-80 §6.2):
 * tap = dettaglio credito se spesa divisa/rimborso (altrimenti modifica/trasferimento),
 * swipe sinistra = elimina (tramite SplitDeletion), swipe destra = Conferma/Pianificato oppure «Segna come da rimborsare»,
 * pressione lunga = menu contestuale.
 */
@Composable
fun TransactionRow(
    t: TransactionEntity,
    accounts: List<AccountEntity>,
    currency: String,
    hidden: Boolean,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    recurring: Boolean = false,
    compact: Boolean = false,
    onEdit: (TransactionEntity) -> Unit,
    onDelete: (TransactionEntity) -> Unit,
    onToggleDone: ((TransactionEntity) -> Unit)? = null,
    onRecurrence: ((TransactionEntity) -> Unit)? = null,
    deleteOpensEditor: Boolean = false,
    homeMeta: Boolean = false,
    tagOverride: String? = null,
    splitIndex: SplitIndex = SplitIndex.EMPTY,
    rowLookup: SplitDeletion.RowLookup = SplitDeletion.RowLookup.EMPTY,
    onOpenSplit: ((UUID) -> Unit)? = null,
    onMarkForReimbursement: ((TransactionEntity) -> Unit)? = null,
    transfer: TransferPresentation? = null,
    transferAccounts: Map<String, AccountEntity> = emptyMap(),
) {
    val c = Bt.colors
    var menu by remember { mutableStateOf(false) }
    val date = t.localDate(zone)
    val planned = !t.isDone
    val title = transfer?.let { it.customTitle ?: res.getString(R.string.trasferimento) } ?: t.name
    val account = accountName(accounts, t.accountId)
    val category = categoryLabel(t.category, res)

    val fmtMoney: (BigDecimal) -> String = { v ->
        if (hidden) "•••• ${Fmt.currencySymbol(currency)}" else Fmt.currency(v, currency)
    }
    val splitPresentation = remember(t.id, splitIndex, hidden, currency) {
        SplitRowPresentation.make(t.id, splitIndex, res, fmtMoney)
    }
    val txUuid = remember(t.id) { runCatching { UUID.fromString(t.id) }.getOrNull() }
    val splitTargetId = remember(t.id, splitIndex, rowLookup) {
        if (onOpenSplit != null) rowLookup.detailTarget(t.id, splitIndex) else null
    }
    val canMark = remember(t, splitIndex, onMarkForReimbursement) {
        onMarkForReimbursement != null && (t.toSplitTxSnapshot()?.let { splitIndex.canMarkForReimbursement(it) } == true)
    }

    val meta = run {
        val splitResult = txUuid?.let { splitIndex.splitResultForExpense(it) }
        val reimbursementOutcome = txUuid?.let { splitIndex.reimbursementOutcome(it) }
        when {
            transfer != null -> transfer.route(transferAccounts)
            splitResult != null && splitResult.isValid -> when {
                splitResult.status == SplitStatus.ARCHIVED -> res.getString(R.string.split_archived)
                homeMeta -> category
                t.isDone -> category
                else -> "${if (t.isFixed) res.getString(R.string.fissa) else category} · ${Fmt.dayMonth(date, today, res)}"
            }
            reimbursementOutcome != null -> {
                val excessPart = if (reimbursementOutcome.excess.signum() > 0) {
                    res.getString(R.string.split_row_excess, fmtMoney(reimbursementOutcome.excess))
                } else ""
                listOf(account, excessPart).filter { it.isNotEmpty() }.joinToString(" · ")
            }
            homeMeta -> listOf(category, account, Fmt.dayMonth(date, today, res)).filter { it.isNotEmpty() }.joinToString(" · ")
            planned -> "${if (t.isFixed) res.getString(R.string.fissa) else category} · ${Fmt.dayMonth(date, today, res)}"
            else -> listOf(category, account).filter { it.isNotEmpty() }.joinToString(" · ")
        }
    }

    val canToggle = onToggleDone != null && (!t.isTransfer || (transfer?.debit != null && transfer.credit != null)) &&
        SwipeRules.canToggleDone(t.isFixed, t.isDone, date > today)
    val needsConfirm = (t.isTransfer && t.transferGroupId.isNotEmpty()) || deleteOpensEditor || rowLookup.requiresConfirmation(t.id)
    val swipeSpec = SwipeRules.movementSpec(
        canToggleDone = canToggle,
        isDone = t.isDone,
        canMarkForReimbursement = canMark,
    )
    val leadingDesc = swipeSpec.leading.firstOrNull()
    val leadingSwipe = leadingDesc?.let { desc ->
        val (bg, fg) = when (desc.tone) {
            SwipeTone.ACCENT -> c.accent to c.onAccent
            SwipeTone.SMOKE -> c.smoke to c.surface
            SwipeTone.PLANNED -> c.planned to c.onAccent
            SwipeTone.DANGER -> c.danger to c.onAccent
        }
        val label = when (desc.action) {
            MovementSwipeAction.CONFIRM -> stringResource(R.string.conferma)
            MovementSwipeAction.MARK_PLANNED -> stringResource(R.string.pianificato)
            MovementSwipeAction.MARK_FOR_REIMBURSEMENT -> stringResource(R.string.split_mark_for_reimbursement)
            MovementSwipeAction.DELETE -> stringResource(R.string.elimina)
        }
        SwipeAction(label, SfIcons.forName(desc.iconName), bg, fg)
    }
    val deleteSwipe = swipeSpec.trailing.firstOrNull()?.let { desc ->
        val bg = if (desc.tone == SwipeTone.DANGER) c.danger else c.smoke
        SwipeAction(stringResource(R.string.elimina), SfIcons.forName(desc.iconName), bg, c.onAccent)
    }
    val onLeadingSwipe: () -> Unit = {
        when (leadingDesc?.action) {
            MovementSwipeAction.CONFIRM, MovementSwipeAction.MARK_PLANNED -> onToggleDone?.invoke(t)
            MovementSwipeAction.MARK_FOR_REIMBURSEMENT -> onMarkForReimbursement?.invoke(t)
            MovementSwipeAction.DELETE, null -> Unit
        }
    }

    SwipeableRow(
        deleteAction = deleteSwipe,
        onDelete = { onDelete(t); false },
        toggleAction = leadingSwipe,
        onToggle = onLeadingSwipe,
        modifier = Modifier.testTag(tagOverride ?: "txRow_${t.id}"),
    ) {
        Box {
            MovementRow(
                title = title,
                meta = meta,
                amount = money(t.amountValue(), currency, hidden),
                kind = t.kind(),
                categoryName = if (transfer == null) t.category else "",
                categoryIcon = if (transfer == null) OverduePlannedMovements.resolvedCategoryIcon(t) else "arrow.left.arrow.right",
                planned = planned,
                recurring = recurring,
                compact = compact,
                compactSplitFooter = homeMeta,
                splitPresentation = splitPresentation,
                onClick = {
                    if (splitTargetId != null && onOpenSplit != null) onOpenSplit(splitTargetId) else onEdit(t)
                },
                onLongClick = { menu = true },
                modifier = Modifier.semantics {
                    contentDescription = "$title, " + (if (planned) res.getString(R.string.pianificato) else res.getString(R.string.fatto))
                    customActions = buildList {
                        if (splitTargetId != null) add(CustomAccessibilityAction(res.getString(R.string.modifica)) { onEdit(t); true })
                        if (canToggle) add(CustomAccessibilityAction(res.getString(if (planned) R.string.conferma else R.string.pianificato)) { onToggleDone?.invoke(t); true })
                        if (canMark) add(CustomAccessibilityAction(res.getString(R.string.split_mark_for_reimbursement)) { onMarkForReimbursement?.invoke(t); true })
                        add(CustomAccessibilityAction(res.getString(R.string.elimina)) { onDelete(t); true })
                    }
                },
            )
            DropdownMenu(menu, { menu = false }) {
                if (homeMeta || (!t.isTransfer && !recurring)) DropdownMenuItem(
                    text = { Text(stringResource(R.string.modifica)) },
                    leadingIcon = { Icon(SfIcons.forName("pencil"), null, modifier = Modifier.size(18.dp)) },
                    onClick = { menu = false; onEdit(t) },
                )
                if (canMark) DropdownMenuItem(
                    text = { Text(stringResource(R.string.split_mark_for_reimbursement)) },
                    leadingIcon = { Icon(SfIcons.forName("person.2.fill"), null, modifier = Modifier.size(18.dp)) },
                    modifier = Modifier.testTag("btn_markForReimbursement"),
                    onClick = { menu = false; onMarkForReimbursement?.invoke(t) },
                )
                if (recurring && onRecurrence != null) DropdownMenuItem(
                    text = { Text(stringResource(R.string.ricorrenza)) },
                    leadingIcon = { Icon(SfIcons.forName("repeat"), null, modifier = Modifier.size(18.dp)) },
                    onClick = { menu = false; onRecurrence(t) },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.elimina), color = c.danger) },
                    leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) },
                    onClick = { menu = false; onDelete(t) },
                )
            }
        }
    }
}
