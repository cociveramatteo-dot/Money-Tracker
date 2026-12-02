package com.bucktrail.android.domain

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.ui.MovementItem
import com.bucktrail.android.ui.MovementListLayout
import java.math.BigDecimal
import java.math.MathContext

/** R-08: ordinamento riusabile per Movimenti, Budget e Obiettivi (parità iOS `SortMenuButton.swift`). */
enum class MovementSortKey(val defaultAscending: Boolean) {
    DATE(false),
    AMOUNT(false),
    NAME(true),
    CATEGORY(true),
}

enum class BudgetSortKey(val defaultAscending: Boolean) {
    USAGE(false),
    LIMIT(false),
    NAME(true),
}

enum class GoalSortKey(val defaultAscending: Boolean) {
    DEADLINE(true),
    PROGRESS(false),
    TARGET(false),
    NAME(true),
}

data class SortSpec<K>(val key: K, val ascending: Boolean, val defaultKey: K, val defaultAscending: Boolean) {
    val isDefault: Boolean get() = key == defaultKey && ascending == defaultAscending

    fun select(newKey: K, newKeyDefaultAsc: Boolean): SortSpec<K> =
        if (key == newKey) copy(ascending = !ascending) else copy(key = newKey, ascending = newKeyDefaultAsc)

    companion object {
        fun defaultMovements() = SortSpec(MovementSortKey.DATE, MovementSortKey.DATE.defaultAscending, MovementSortKey.DATE, MovementSortKey.DATE.defaultAscending)
        fun defaultBudgets() = SortSpec(BudgetSortKey.USAGE, BudgetSortKey.USAGE.defaultAscending, BudgetSortKey.USAGE, BudgetSortKey.USAGE.defaultAscending)
        fun defaultGoals() = SortSpec(GoalSortKey.DEADLINE, GoalSortKey.DEADLINE.defaultAscending, GoalSortKey.DEADLINE, GoalSortKey.DEADLINE.defaultAscending)
    }
}

object ListSorting {
    fun sortTransactions(
        items: List<TransactionEntity>,
        spec: SortSpec<MovementSortKey>,
        categoryLabel: (String) -> String = { it },
    ): List<TransactionEntity> = items.sortedWith { lhs, rhs ->
        val raw = when (spec.key) {
            MovementSortKey.DATE -> {
                val c = lhs.date.compareTo(rhs.date)
                if (c != 0) c else lhs.createdAt.compareTo(rhs.createdAt)
            }
            MovementSortKey.AMOUNT -> lhs.amountCents.compareTo(rhs.amountCents)
            MovementSortKey.NAME -> lhs.name.compareTo(rhs.name, ignoreCase = true)
            MovementSortKey.CATEGORY -> {
                val c = categoryLabel(lhs.category).compareTo(categoryLabel(rhs.category), ignoreCase = true)
                if (c != 0) c else lhs.name.compareTo(rhs.name, ignoreCase = true)
            }
        }
        val directed = if (spec.ascending) raw else -raw
        when {
            directed != 0 -> directed
            lhs.date != rhs.date -> rhs.date.compareTo(lhs.date)
            else -> lhs.id.compareTo(rhs.id)
        }
    }

    fun sortMovementItems(
        items: List<MovementItem>,
        spec: SortSpec<MovementSortKey>,
        categoryLabel: (String) -> String = { it },
    ): List<MovementItem> = items.sortedWith { lhs, rhs ->
        val lName = when (lhs) { is MovementItem.Real -> lhs.tx.name; is MovementItem.Virtual -> lhs.occurrence.name }
        val rName = when (rhs) { is MovementItem.Real -> rhs.tx.name; is MovementItem.Virtual -> rhs.occurrence.name }
        val lCat = when (lhs) { is MovementItem.Real -> lhs.tx.category; is MovementItem.Virtual -> lhs.occurrence.category }
        val rCat = when (rhs) { is MovementItem.Real -> rhs.tx.category; is MovementItem.Virtual -> rhs.occurrence.category }
        val lAmt = when (lhs) { is MovementItem.Real -> lhs.tx.amountCents; is MovementItem.Virtual -> Amounts.toCents(lhs.occurrence.amount) }
        val rAmt = when (rhs) { is MovementItem.Real -> rhs.tx.amountCents; is MovementItem.Virtual -> Amounts.toCents(rhs.occurrence.amount) }

        val raw = when (spec.key) {
            MovementSortKey.DATE -> {
                val c = lhs.date.compareTo(rhs.date)
                if (c != 0) c else lhs.createdAt.compareTo(rhs.createdAt)
            }
            MovementSortKey.AMOUNT -> lAmt.compareTo(rAmt)
            MovementSortKey.NAME -> lName.compareTo(rName, ignoreCase = true)
            MovementSortKey.CATEGORY -> {
                val c = categoryLabel(lCat).compareTo(categoryLabel(rCat), ignoreCase = true)
                if (c != 0) c else lName.compareTo(rName, ignoreCase = true)
            }
        }
        val directed = if (spec.ascending) raw else -raw
        when {
            directed != 0 -> directed
            lhs.date != rhs.date -> rhs.date.compareTo(lhs.date)
            else -> lhs.id.compareTo(rhs.id)
        }
    }

    fun sortDayGroups(groups: List<MovementListLayout.DayGroup>, ascending: Boolean): List<MovementListLayout.DayGroup> {
        val ordered = if (ascending) groups.sortedBy { it.day } else groups.sortedByDescending { it.day }
        return ordered.map { g ->
            val items = g.items.sortedWith { lhs, rhs ->
                val c = lhs.date.compareTo(rhs.date)
                val d = if (c != 0) c else lhs.createdAt.compareTo(rhs.createdAt)
                if (ascending) d else -d
            }
            MovementListLayout.DayGroup(g.day, items)
        }
    }

    fun sortBudgets(
        items: List<BudgetEntity>,
        spentMap: Map<String, BigDecimal>,
        accounts: List<AccountEntity>,
        spec: SortSpec<BudgetSortKey>,
        categoryLabel: (String) -> String = { it },
    ): List<BudgetEntity> {
        fun nameOf(b: BudgetEntity): String {
            if (b.category == "Tutti") return accounts.firstOrNull { it.id == b.accountId }?.name ?: "Tutti"
            return b.category.split(",").filter { it.isNotBlank() }.joinToString(" + ") { categoryLabel(it.trim()) }
        }
        fun usageOf(b: BudgetEntity): BigDecimal {
            val lim = Amounts.fromCents(b.monthlyLimitCents)
            if (lim.signum() <= 0) return BigDecimal.ZERO
            return (spentMap[b.id] ?: BigDecimal.ZERO).divide(lim, MathContext.DECIMAL64)
        }
        return items.sortedWith { lhs, rhs ->
            val raw = when (spec.key) {
                BudgetSortKey.USAGE -> usageOf(lhs).compareTo(usageOf(rhs))
                BudgetSortKey.LIMIT -> lhs.monthlyLimitCents.compareTo(rhs.monthlyLimitCents)
                BudgetSortKey.NAME -> nameOf(lhs).compareTo(nameOf(rhs), ignoreCase = true)
            }
            val directed = if (spec.ascending) raw else -raw
            if (directed != 0) directed else nameOf(lhs).compareTo(nameOf(rhs), ignoreCase = true)
        }
    }

    fun sortGoals(items: List<GoalEntity>, spec: SortSpec<GoalSortKey>): List<GoalEntity> {
        fun progressOf(g: GoalEntity): Double =
            if (g.targetCents <= 0L) 0.0 else minOf(g.currentCents.toDouble() / g.targetCents.toDouble(), 1.0)
        return items.sortedWith { lhs, rhs ->
            if (spec.key == GoalSortKey.DEADLINE) {
                val ld = lhs.deadline
                val rd = rhs.deadline
                if (ld == null && rd != null) return@sortedWith 1
                if (ld != null && rd == null) return@sortedWith -1
                if (ld != null && rd != null && ld != rd) {
                    val c = ld.compareTo(rd)
                    return@sortedWith if (spec.ascending) c else -c
                }
                return@sortedWith lhs.name.compareTo(rhs.name, ignoreCase = true)
            }
            val raw = when (spec.key) {
                GoalSortKey.DEADLINE -> 0
                GoalSortKey.PROGRESS -> progressOf(lhs).compareTo(progressOf(rhs))
                GoalSortKey.TARGET -> lhs.targetCents.compareTo(rhs.targetCents)
                GoalSortKey.NAME -> lhs.name.compareTo(rhs.name, ignoreCase = true)
            }
            val directed = if (spec.ascending) raw else -raw
            if (directed != 0) directed else lhs.name.compareTo(rhs.name, ignoreCase = true)
        }
    }
}
