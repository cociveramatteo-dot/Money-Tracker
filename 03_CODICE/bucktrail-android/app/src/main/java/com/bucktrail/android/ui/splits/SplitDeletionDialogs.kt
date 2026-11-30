package com.bucktrail.android.ui.splits

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.util.UUID

/** Stato osservabile per guidare i dialoghi di conferma eliminazione spese divise / rimborsi (A9 & caso 13). */
sealed interface PendingSplitDeletion {
    data class SplitExpenseWithReimbursements(
        val expenseId: UUID,
        val splitIds: List<UUID>,
        val paymentIds: List<UUID>,
        val linkedReimbursementTxIds: List<UUID>,
    ) : PendingSplitDeletion

    data class Reimbursement(
        val transactionId: UUID,
        val paymentIds: List<UUID>,
        val payerName: String,
        val expenseName: String,
        val creditAfterDeletion: BigDecimal,
    ) : PendingSplitDeletion
}

@Composable
fun SplitDeletionDialogs(
    pending: PendingSplitDeletion?,
    currencyCode: String,
    hideBalance: Boolean,
    onDeleteExpense: (PendingSplitDeletion.SplitExpenseWithReimbursements, SplitDeletion.ExpenseDeletionChoice) -> Unit,
    onDeleteReimbursement: (PendingSplitDeletion.Reimbursement) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    when (pending) {
        null -> Unit
        is PendingSplitDeletion.SplitExpenseWithReimbursements -> {
            AlertDialog(
                onDismissRequest = onDismiss,
                containerColor = c.surface,
                shape = RoundedCornerShape(20.dp),
                modifier = Modifier.testTag("alert_deleteSplitExpense"),
                title = { Text(stringResource(R.string.split_delete_expense_title), style = Typo.sectionTitle, color = c.ink) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(stringResource(R.string.split_delete_expense_message), style = Typo.secondary, color = c.smoke)
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 46.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.paper)
                                    .border(1.dp, c.fog, RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) {
                                        onDeleteExpense(pending, SplitDeletion.ExpenseDeletionChoice.KEEP_REIMBURSEMENTS)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp)
                                    .testTag("btn_splitDelete_keepReimbursements"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    stringResource(R.string.split_keep_reimbursements),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.ink,
                                    textAlign = TextAlign.Center,
                                )
                            }
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 46.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.dangerSoft)
                                    .border(1.dp, c.danger.copy(alpha = 0.45f), RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) {
                                        onDeleteExpense(pending, SplitDeletion.ExpenseDeletionChoice.DELETE_REIMBURSEMENTS)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp)
                                    .testTag("btn_splitDelete_deleteReimbursements"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    stringResource(R.string.split_delete_reimbursements),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.danger,
                                    textAlign = TextAlign.Center,
                                )
                            }
                        }
                    }
                },
                confirmButton = {},
                dismissButton = { BarAction(stringResource(R.string.annulla), onDismiss, pill = false) },
            )
        }
        is PendingSplitDeletion.Reimbursement -> {
            val creditText = if (hideBalance) "•••• ${Fmt.currencySymbol(currencyCode)}" else Fmt.currency(pending.creditAfterDeletion, currencyCode)
            BtAlert(
                title = stringResource(R.string.split_delete_reimbursement_title),
                message = stringResource(
                    R.string.split_delete_reimbursement_message,
                    pending.payerName,
                    pending.expenseName,
                    creditText,
                ),
                confirm = stringResource(R.string.elimina),
                onConfirm = { onDeleteReimbursement(pending) },
                onDismiss = onDismiss,
                dismissLabel = stringResource(R.string.annulla),
                destructive = true,
                modifier = Modifier.testTag("alert_deleteReimbursement"),
            )
        }
    }
}
