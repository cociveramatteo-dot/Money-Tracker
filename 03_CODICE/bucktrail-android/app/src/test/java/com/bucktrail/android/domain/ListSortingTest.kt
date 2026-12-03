package com.bucktrail.android.domain

import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.TransactionEntity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal

class ListSortingTest {
    @Test
    fun sortSpecTogglesOnSameKeyAndResetsDefaultOnNewKey() {
        var spec = SortSpec.defaultMovements()
        assertTrue(spec.isDefault)
        assertEquals(MovementSortKey.DATE, spec.key)
        assertFalse(spec.ascending)

        spec = spec.select(MovementSortKey.DATE, MovementSortKey.DATE.defaultAscending)
        assertTrue(spec.ascending)
        assertFalse(spec.isDefault)

        spec = spec.select(MovementSortKey.NAME, MovementSortKey.NAME.defaultAscending)
        assertEquals(MovementSortKey.NAME, spec.key)
        assertTrue(spec.ascending)

        spec = spec.select(MovementSortKey.NAME, MovementSortKey.NAME.defaultAscending)
        assertFalse(spec.ascending)
    }

    @Test
    fun sortTransactionsAllKeys() {
        val t1 = TransactionEntity("1", null, "Zaino", 8_000, "Uscita", category = "Shopping", date = 2000)
        val t2 = TransactionEntity("2", null, "Affitto", 95_000, "Uscita", category = "Casa", date = 1000)
        val t3 = TransactionEntity("3", null, "Bar", 350, "Uscita", category = "Cibo", date = 3000)
        val list = listOf(t1, t2, t3)

        assertEquals(listOf("Bar", "Zaino", "Affitto"), ListSorting.sortTransactions(list, SortSpec.defaultMovements()).map { it.name })
        assertEquals(listOf("Affitto", "Zaino", "Bar"), ListSorting.sortTransactions(list, SortSpec.defaultMovements().copy(ascending = true)).map { it.name })
        assertEquals(listOf("Affitto", "Bar", "Zaino"), ListSorting.sortTransactions(list, SortSpec.defaultMovements().select(MovementSortKey.NAME, true)).map { it.name })
        assertEquals(listOf("Affitto", "Zaino", "Bar"), ListSorting.sortTransactions(list, SortSpec.defaultMovements().select(MovementSortKey.AMOUNT, false)).map { it.name })
        assertEquals(listOf("Zaino", "Bar", "Affitto"), ListSorting.sortTransactions(list, SortSpec.defaultMovements().select(MovementSortKey.NAME, true).copy(ascending = false)).map { it.name })
        assertEquals(listOf(MovementSortKey.DATE, MovementSortKey.AMOUNT, MovementSortKey.NAME), MovementSortKey.entries)
    }

    @Test
    fun sortBudgetsAndGoals() {
        val b1 = BudgetEntity("b1", null, "Trasporti", monthlyLimitCents = 10_000, month = 12, year = 2026)
        val b2 = BudgetEntity("b2", null, "Cibo", monthlyLimitCents = 40_000, month = 12, year = 2026)
        val b3 = BudgetEntity("b3", null, "Svago", monthlyLimitCents = 20_000, month = 12, year = 2026)
        val spent = mapOf("b1" to BigDecimal("90"), "b2" to BigDecimal("100"), "b3" to BigDecimal("120"))

        assertEquals(listOf("Trasporti", "Svago", "Cibo"), ListSorting.sortBudgets(listOf(b1, b2, b3), spent, emptyList(), SortSpec.defaultBudgets()).map { it.category })
        assertEquals(listOf("Cibo", "Svago", "Trasporti"), ListSorting.sortBudgets(listOf(b1, b2, b3), spent, emptyList(), SortSpec.defaultBudgets().select(BudgetSortKey.LIMIT, false)).map { it.category })
        assertEquals(listOf("Cibo", "Svago", "Trasporti"), ListSorting.sortBudgets(listOf(b1, b2, b3), spent, emptyList(), SortSpec.defaultBudgets().select(BudgetSortKey.NAME, true)).map { it.category })

        val g1 = GoalEntity("g1", "Viaggio", targetCents = 200_000, currentCents = 150_000, deadline = 5000L)
        val g2 = GoalEntity("g2", "Auto", targetCents = 1_000_000, currentCents = 200_000, deadline = 2000L)
        val g3 = GoalEntity("g3", "Fondo", targetCents = 500_000, currentCents = 450_000, deadline = null)

        assertEquals(listOf("Auto", "Viaggio", "Fondo"), ListSorting.sortGoals(listOf(g1, g2, g3), SortSpec.defaultGoals()).map { it.name })
        assertEquals(listOf("Fondo", "Viaggio", "Auto"), ListSorting.sortGoals(listOf(g1, g2, g3), SortSpec.defaultGoals().select(GoalSortKey.PROGRESS, false)).map { it.name })
        assertEquals(listOf("Auto", "Fondo", "Viaggio"), ListSorting.sortGoals(listOf(g1, g2, g3), SortSpec.defaultGoals().select(GoalSortKey.TARGET, false)).map { it.name })
        assertEquals(listOf("Auto", "Fondo", "Viaggio"), ListSorting.sortGoals(listOf(g1, g2, g3), SortSpec.defaultGoals().select(GoalSortKey.NAME, true)).map { it.name })
    }
}
