package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId

/**
 * Saldo, serie del mese e pianificati per conto della Home (funzione pura; la usano anche il widget e lo Scorciatoie).
 * Competenza mensile (S-41): una spesa fissa singola futura non fatta di un altro mese non entra nel saldo atteso di questo.
 */
data class HomeProjection(
    val total: BigDecimal,
    val trail: BalanceTrail,
    val plannedByAccount: Map<String?, BigDecimal>,
    val expectedWithCredits: BigDecimal = trail.expectedBalance,
    val appliedCredits: BigDecimal = BigDecimal.ZERO,
    val projectionDay: LocalDate = LocalDate.now(),
    /** Almeno una spesa fissa con data nel mese (anche già pagata): serve a decidere se mostrare il sentiero. */
    val hasFixedExpenses: Boolean = false,
) {
    data class ForecastAdjustment(val totalExpected: BigDecimal, val appliedCredits: BigDecimal)

    companion object {
        fun forecastWithCredits(
            baseExpected: BigDecimal,
            splitIndex: SplitIndex,
            includedAccountIds: Set<java.util.UUID>,
            projectionDay: LocalDate,
            includeInForecast: Boolean = true,
            zone: ZoneId = ZoneId.systemDefault(),
        ): ForecastAdjustment {
            if (!includeInForecast) return ForecastAdjustment(baseExpected, BigDecimal.ZERO)
            val credits = splitIndex.openCredits(includedAccountIds, projectionDay, zone)
            return ForecastAdjustment(baseExpected.add(credits), credits)
        }

        fun countsInMonth(t: TransactionData, month: YearMonth, zone: ZoneId): Boolean {
            if (t.isDone) return true
            if (t.isTransfer) return false
            val isSingleOneOff = t.templateId.isEmpty() && t.recurringFrequency.isEmpty()
            if (!isSingleOneOff) return true
            return YearMonth.from(t.date.atZone(zone)) == month
        }

        fun make(
            accounts: List<AccountData>,
            txs: List<TransactionData>,
            today: LocalDate,
            zone: ZoneId,
            splitIndex: SplitIndex = SplitIndex.EMPTY,
            includeInForecast: Boolean = true,
        ): HomeProjection {
            val month = YearMonth.from(today)
            val included = Balance.included(accounts)
            val ids = included.map { it.id }.toSet()
            val entries = txs.filter { it.accountId in ids && countsInMonth(it, month, zone) }
            val total = Balance.total(accounts, txs)
            val trail = BalanceTrail.make(total, entries.map { BalanceTrail.Entry(it.date, it.signedAmount, it.isDone) }, today.atTime(12, 0).atZone(zone).toInstant(), zone)
            val planned = entries.filter { !it.isDone }.groupBy { it.accountId }
                .mapValues { (_, v) -> v.fold(BigDecimal.ZERO) { a, t -> a + t.signedAmount } }
            val accountIds = included.mapNotNull { runCatching { java.util.UUID.fromString(it.id) }.getOrNull() }.toSet()
            val adjustment = forecastWithCredits(trail.expectedBalance, splitIndex, accountIds, today, includeInForecast, zone)
            val hasFixed = entries.any { it.isFixed && YearMonth.from(it.date.atZone(zone)) == month }
            return HomeProjection(total, trail, planned, adjustment.totalExpected, adjustment.appliedCredits, today, hasFixed)
        }
    }
}
