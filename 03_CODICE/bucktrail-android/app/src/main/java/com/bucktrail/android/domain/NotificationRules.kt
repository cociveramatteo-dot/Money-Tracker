package com.bucktrail.android.domain

import java.math.BigDecimal
import java.math.MathContext
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.ZonedDateTime

/** Regole delle notifiche (§5.5): chi e quando, senza dipendenze Android (testabile in JVM). */
object NotificationRules {
    const val ID_FIXED = "fixed_reminder"
    fun budgetId(id: String) = "budget_$id"
    fun goalId(id: String) = "goal_$id"
    fun balanceId(id: String) = "balance_$id"

    const val FIXED_HOUR = 9
    const val BUDGET_DELAY_MS = 2_000L
    const val BALANCE_DELAY_MS = 1_000L

    /** `pct` = spesa/limite (non limitata a 1): >= 1 «sforato», altrimenti «quasi esaurito» con `percent`. */
    data class BudgetAlert(
        val budgetId: String,
        val categoryRaw: String,
        val accountId: String?,
        val pct: Double,
        val exceeded: Boolean,
        val percent: Int,
    )

    /** Budget del mese con almeno l'80% utilizzato (limite > 0). Le spese contano `isDone && !isTransfer` come in Pianifica. */
    fun budgetAlerts(
        budgets: List<Budgeting.BudgetData>,
        transactions: List<TransactionData>,
        month: YearMonth,
        zone: ZoneId,
        splitIndex: SplitIndex = SplitIndex.EMPTY,
    ): List<BudgetAlert> =
        budgets.filter { it.month == month.monthValue && it.year == month.year }.mapNotNull { b ->
            if (b.monthlyLimit.signum() <= 0) return@mapNotNull null
            val spent = Budgeting.spent(b, month, transactions, zone, splitIndex)
            val pct = spent.divide(b.monthlyLimit, MathContext.DECIMAL128)
            if (pct.compareTo(BigDecimal("0.8")) >= 0) {
                BudgetAlert(
                    budgetId = b.id,
                    categoryRaw = b.category,
                    accountId = b.accountId,
                    pct = pct.toDouble(),
                    exceeded = pct.compareTo(BigDecimal.ONE) >= 0,
                    percent = pct.multiply(BigDecimal(100)).toInt(),
                )
            } else {
                null
            }
        }

    /** Spese fisse del mese ancora da segnare come pagate. */
    fun fixedPending(transactions: List<TransactionData>, month: YearMonth, zone: ZoneId): Int =
        transactions.count { it.isFixed && !it.isDone && YearMonth.from(it.date.atZone(zone)) == month }

    /** 7 giorni civili prima della scadenza, alla stessa ora; `null` se non è nel futuro. */
    fun goalReminderAt(deadline: Instant, now: Instant, zone: ZoneId): Instant? {
        val at = deadline.atZone(zone).minusDays(7).toInstant()
        return at.takeIf { it.isAfter(now) }
    }

    /** `saldo < soglia` con soglia > 0. */
    fun balanceBelow(balance: BigDecimal, threshold: BigDecimal?): Boolean =
        threshold != null && threshold.compareTo(BigDecimal.ZERO) > 0 && balance.compareTo(threshold) < 0

    /** Prossimo 1° del mese all'ora indicata, strettamente dopo `now`. */
    fun nextMonthly(now: ZonedDateTime, hour: Int): ZonedDateTime {
        val thisMonth = now.toLocalDate().withDayOfMonth(1).atTime(hour, 0).atZone(now.zone)
        return if (thisMonth.isAfter(now)) thisMonth else thisMonth.plusMonths(1)
    }

    /** Riepilogo delle spese in programma il 1° del prossimo mese civile, alle 09:00. */
    data class MonthlyStartSummary(
        val fireAt: ZonedDateTime,
        val targetMonth: YearMonth,
        val count: Int,
        val firstExpenseName: String,
        val firstExpenseDate: LocalDate,
    )

    private data class PlannedExpense(val day: LocalDate, val createdAt: Instant, val id: String, val name: String)

    fun monthlyStartSummary(
        transactions: List<TransactionData>,
        rules: List<RuleSnapshot>,
        now: ZonedDateTime,
    ): MonthlyStartSummary? {
        val targetMonth = YearMonth.from(now).plusMonths(1)
        val zone = now.zone
        val fireAt = targetMonth.atDay(1).atTime(FIXED_HOUR, 0).atZone(zone)
        val monthStart = targetMonth.atDay(1).atStartOfDay(zone).toInstant()
        val nextMonthStart = targetMonth.plusMonths(1).atDay(1).atStartOfDay(zone).toInstant()

        val monthTransactions = transactions.filter { it.date >= monthStart && it.date < nextMonthStart }
        val materializedIds = monthTransactions.mapTo(HashSet()) { it.id.lowercase() }
        val calc = RecurrenceCalculator(zone)
        val planned = buildList {
            for (tx in monthTransactions) {
                if (!tx.isDone && !tx.isTransfer && tx.type == Amounts.TYPE_EXPENSE) {
                    add(PlannedExpense(calc.day(tx.date), tx.createdAt, tx.id, tx.name))
                }
            }
            for (rule in rules) {
                if (rule.type != Amounts.TYPE_EXPENSE) continue
                for (occurrence in calc.occurrences(rule, monthStart, nextMonthStart)) {
                    val id = occurrence.id.toString()
                    if (id !in materializedIds) {
                        // La Home ordina prima i movimenti appena generati, a parità di giorno.
                        add(PlannedExpense(calc.day(occurrence.date), Instant.MAX, id.uppercase(), occurrence.name))
                    }
                }
            }
        }

        val order = compareBy<PlannedExpense> { it.day }
            .then(movementOrderOnSameDay({ it.createdAt }, { it.id }))
        val first = planned.minWithOrNull(order) ?: return null
        return MonthlyStartSummary(fireAt, targetMonth, planned.size, first.name, first.day)
    }
}
