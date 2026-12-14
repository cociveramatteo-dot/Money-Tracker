package com.bucktrail.android.ui.components

import android.content.res.Resources
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.RecurringOps
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.categoryLabel
import java.time.Instant
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** R-09: componente unico riusabile per TUTTI gli alert di eliminazione su Android (parità iOS). */
data class DeleteConfirmation(
    val message: String,
    val tag: String = "alert_delete",
    val onConfirm: () -> Unit,
)

@Composable
fun DeleteConfirmationDialog(pending: DeleteConfirmation?, onDismiss: () -> Unit) {
    val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
    pending?.let { item ->
        BtAlert(
            title = stringResource(R.string.elimina),
            message = item.message,
            confirm = stringResource(R.string.elimina),
            onConfirm = {
                haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                onDismiss()
                item.onConfirm()
            },
            onDismiss = onDismiss,
            dismissLabel = stringResource(R.string.annulla),
            destructive = true,
            modifier = Modifier.testTag(item.tag),
        )
    }
}

object DeleteConfirmationBuilder {
    private fun fmtMoney(cents: Long, currency: String, hidden: Boolean): String =
        if (hidden) "•••• ${Fmt.currencySymbol(currency)}" else Fmt.currency(Amounts.fromCents(cents), currency)

    private fun fmtDate(epochMillis: Long, zone: ZoneId): String {
        val date = Instant.ofEpochMilli(epochMillis).atZone(zone).toLocalDate()
        val fmt = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault())
        return fmt.format(date)
    }

    private fun statusLabel(isDone: Boolean, res: Resources): String =
        res.getString(if (isDone) R.string.delete_status_done else R.string.delete_status_pending)

    fun transaction(
        t: TransactionEntity,
        currency: String,
        hidden: Boolean,
        zone: ZoneId,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation = DeleteConfirmation(
        message = res.getString(
            R.string.delete_confirm_transaction,
            t.name,
            fmtMoney(t.amountCents, currency, hidden),
            fmtDate(t.date, zone),
            statusLabel(t.isDone, res),
        ),
        tag = "alert_deleteTransaction",
        onConfirm = onConfirm,
    )

    fun transfer(
        t: TransactionEntity,
        allTransactions: List<TransactionEntity>,
        accounts: List<AccountEntity>,
        currency: String,
        hidden: Boolean,
        zone: ZoneId,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation {
        val twin = TransactionOps.twinsOf(t, allTransactions, zone).singleOrNull()
        val fallback = res.getString(R.string.conto)
        val accById = accounts.associateBy { it.id }
        val isOut = t.type == Amounts.TYPE_EXPENSE
        val fromName = if (isOut) accById[t.accountId]?.name ?: fallback else accById[twin?.accountId]?.name ?: fallback
        val toName = if (isOut) accById[twin?.accountId]?.name ?: fallback else accById[t.accountId]?.name ?: fallback
        return DeleteConfirmation(
            message = res.getString(
                R.string.delete_confirm_transfer,
                fmtMoney(t.amountCents, currency, hidden),
                fromName,
                toName,
                fmtDate(t.date, zone),
                statusLabel(t.isDone, res),
            ),
            tag = "alert_deleteTransfer",
            onConfirm = onConfirm,
        )
    }

    fun budget(
        b: BudgetEntity,
        accounts: List<AccountEntity>,
        currency: String,
        hidden: Boolean,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation {
        val name = if (b.category == "Tutti") {
            accounts.firstOrNull { it.id == b.accountId }?.name ?: res.getString(R.string.tutti)
        } else {
            b.category.split(",").filter { it.isNotBlank() }.joinToString(" + ") { categoryLabel(it.trim(), res) }
        }
        val period = Fmt.monthYear(YearMonth.of(b.year, b.month), Locale.getDefault())
        return DeleteConfirmation(
            message = res.getString(
                R.string.delete_confirm_budget,
                name,
                fmtMoney(b.monthlyLimitCents, currency, hidden),
                period,
            ),
            tag = "alert_deleteBudget",
            onConfirm = onConfirm,
        )
    }

    fun goal(
        g: GoalEntity,
        currency: String,
        hidden: Boolean,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation = DeleteConfirmation(
        message = res.getString(
            R.string.delete_confirm_goal,
            g.name,
            fmtMoney(g.currentCents, currency, hidden),
            fmtMoney(g.targetCents, currency, hidden),
        ),
        tag = "alert_deleteGoal",
        onConfirm = onConfirm,
    )

    fun recurrence(
        selection: RecurringOps.Selection,
        action: RecurringOps.Action,
        zone: ZoneId,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation? {
        val locale = res.configuration.locales[0]
        val originalDate = selection.occurrence.originalDate.atZone(zone).toLocalDate()
        val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)
        val (key, date) = when (action) {
            is RecurringOps.Action.Edit -> return null
            is RecurringOps.Action.Delete -> when (action.scope) {
                RecurringOps.Scope.OnlyThis ->
                    R.string.delete_recurrence_occurrence to format.format(selection.occurrence.date.atZone(zone).toLocalDate())
                RecurringOps.Scope.Following -> R.string.delete_recurrence_from to format.format(originalDate)
                RecurringOps.Scope.All ->
                    R.string.delete_recurrence_all to format.format(Instant.ofEpochMilli(selection.rule.startDate).atZone(zone).toLocalDate())
            }
            is RecurringOps.Action.Terminate ->
                (if (action.afterThis) R.string.delete_recurrence_after else R.string.delete_recurrence_from) to format.format(originalDate)
            RecurringOps.Action.SkipMonth ->
                R.string.delete_recurrence_month to Fmt.monthYear(YearMonth.from(originalDate), locale)
        }
        val message = res.getString(key, selection.rule.name, date)
        return DeleteConfirmation(
            message = "$message ${res.getString(R.string.delete_recurrence_keep_history)}",
            tag = "alert_deleteRecurrence",
            onConfirm = onConfirm,
        )
    }

    fun bankDraft(
        merchant: String,
        amountText: String?,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation = DeleteConfirmation(
        message = if (!amountText.isNullOrBlank()) {
            res.getString(R.string.delete_confirm_bank_draft_amount, merchant, amountText)
        } else {
            res.getString(R.string.delete_confirm_bank_draft, merchant)
        },
        tag = "alert_deleteBankDraft",
        onConfirm = onConfirm,
    )

    fun merchantRule(
        name: String,
        res: Resources,
        onConfirm: () -> Unit,
    ): DeleteConfirmation = DeleteConfirmation(
        message = res.getString(R.string.delete_confirm_merchant_rule, name),
        tag = "alert_deleteMerchantRule",
        onConfirm = onConfirm,
    )
}
