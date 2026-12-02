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
    const val ID_MONTHLY_REPORT = "monthly_report"
    fun budgetId(id: String) = "budget_$id"
    fun goalId(id: String) = "goal_$id"
    fun balanceId(id: String) = "balance_$id"

    const val FIXED_HOUR = 9
    const val REPORT_HOUR = 10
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

    /** Riepilogo delle spese in programma nel mese del prossimo 1° del mese alle 09:00 (S-93). */
    data class MonthlyStartSummary(
        val fireAt: ZonedDateTime,
        val targetMonth: YearMonth,
        val count: Int,
        val firstExpenseName: String,
        val firstExpenseDate: LocalDate,
    )

    /**
     * Calcola conteggio e prima spesa in programma per il mese bersaglio (il mese di `nextMonthly(now, FIXED_HOUR)`).
     * Include spese reali non ancora pagate (`!isDone && !isTransfer && type == "Uscita"`) e occorrenze
     * di `RecurringRule` dello stesso mese non ancora materializzate. Restituisce `null` se 0 spese.
     */
    fun monthlyStartSummary(
        transactions: List<TransactionData>,
        rules: List<RuleSnapshot>,
        now: ZonedDateTime,
    ): MonthlyStartSummary? {
        val fireAt = nextMonthly(now, FIXED_HOUR)
        val targetMonth = YearMonth.from(fireAt)
        val zone = now.zone
        val monthStart = targetMonth.atDay(1).atStartOfDay(zone).toInstant()
        val nextMonthStart = targetMonth.plusMonths(1).atDay(1).atStartOfDay(zone).toInstant()

        val monthTxs = transactions.filter { !it.date.isBefore(monthStart) && it.date.isBefore(nextMonthStart) }
        val materializedIds = monthTxs.mapTo(HashSet()) { it.id.lowercase() }

        val planned = ArrayList<Pair<Instant, String>>()
        for (tx in monthTxs) {
            if (!tx.isDone && !tx.isTransfer && tx.type == "Uscita") {
                planned.add(tx.date to tx.name)
            }
        }
        if (rules.isNotEmpty()) {
            val calc = RecurrenceCalculator(zone)
            for (rule in rules) {
                if (rule.type != "Uscita") continue
                for (occ in calc.occurrences(rule, monthStart, nextMonthStart)) {
                    if (occ.id.toString().lowercase() !in materializedIds) {
                        planned.add(occ.date to occ.name)
                    }
                }
            }
        }

        if (planned.isEmpty()) return null
        planned.sortWith(compareBy<Pair<Instant, String>>({ it.first }, { it.second.lowercase() }))
        val first = planned.first()
        return MonthlyStartSummary(
            fireAt = fireAt,
            targetMonth = targetMonth,
            count = planned.size,
            firstExpenseName = first.second,
            firstExpenseDate = first.first.atZone(zone).toLocalDate(),
        )
    }
}
