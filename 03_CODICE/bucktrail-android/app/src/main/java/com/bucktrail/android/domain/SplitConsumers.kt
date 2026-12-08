package com.bucktrail.android.domain

import java.math.BigDecimal
import java.math.MathContext
import java.time.ZoneId
import java.util.UUID

/** Consumatori di `SplitIndex` senza accesso a Room. */
object SplitConsumers {
    /** Ordine deterministico identico a iOS (`SplitConsumers.swift`): totale assoluto decrescente, poi `id` crescente. */
    private val HABIT_ORDER = Comparator<RecurringSeries> { lhs, rhs ->
        val cmpTotal = rhs.totalAmount.abs().compareTo(lhs.totalAmount.abs())
        if (cmpTotal != 0) cmpTotal else lhs.id.compareTo(rhs.id)
    }

    /** Rileva le abitudini senza contare i rimborsi puri e usando gli importi statistici degli split. */
    fun habits(
        transactions: List<TransactionData>,
        zone: ZoneId,
        splitIndex: SplitIndex = SplitIndex.EMPTY,
    ): List<RecurringSeries> {
        if (splitIndex.isEmpty) {
            return RecurringSeriesDetector.detect(transactions, zone).sortedWith(HABIT_ORDER)
        }

        val eligible = transactions.filter { transaction ->
            val id = runCatching { UUID.fromString(transaction.id) }.getOrNull()
            id == null || !splitIndex.isReimbursement(id) ||
                splitIndex.statsAmount(transaction.id, transaction.amount).compareTo(BigDecimal.ZERO) > 0
        }
        return RecurringSeriesDetector.detect(eligible, zone).map { series ->
            val amounts = series.occurrences.map { splitIndex.statsAmount(it.id, it.amount) }
            val total = amounts.fold(BigDecimal.ZERO, BigDecimal::add)
            val count = amounts.size
            val average = if (count > 0) total.divide(BigDecimal(count), MathContext.DECIMAL128) else BigDecimal.ZERO
            val first = amounts.firstOrNull() ?: BigDecimal.ZERO

            series.copy(
                isVariableAmount = !amounts.all { it.compareTo(first) == 0 },
                totalAmount = total,
                average = average,
                lastAmount = amounts.lastOrNull() ?: BigDecimal.ZERO,
            )
        }.sortedWith(HABIT_ORDER)
    }
}
