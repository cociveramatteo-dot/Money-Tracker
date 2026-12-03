package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal

class BudgetHeroFlipR11Test {
    @Test
    fun separatesCategoryAndAccountBudgetsNeverSummingTogether() {
        val catFood = Budgeting.BudgetData("b1", null, "Cibo", BigDecimal("300.00"), 12, 2026)
        val catMulti = Budgeting.BudgetData("b2", null, "Casa,Trasporti", BigDecimal("200.00"), 12, 2026)
        val accRevolut = Budgeting.BudgetData("b3", "acc-1", "Tutti", BigDecimal("1000.00"), 12, 2026)

        assertFalse(Budgeting.isAccountBudget(catFood.category))
        assertFalse(Budgeting.isAccountBudget(catMulti.category))
        assertTrue(Budgeting.isAccountBudget(accRevolut.category))

        val spent = mapOf(
            "b1" to BigDecimal("150.00"),
            "b2" to BigDecimal("100.00"),
            "b3" to BigDecimal("400.00"),
        )
        val summary = Budgeting.heroSummary(listOf(catFood, catMulti, accRevolut), spent)

        assertEquals(2, summary.categories.count)
        assertEquals(0, BigDecimal("250.00").compareTo(summary.categories.used))
        assertEquals(0, BigDecimal("500.00").compareTo(summary.categories.total))
        assertEquals(0.5, summary.categories.progress, 0.0001)

        assertEquals(1, summary.accounts.count)
        assertEquals(0, BigDecimal("400.00").compareTo(summary.accounts.used))
        assertEquals(0, BigDecimal("1000.00").compareTo(summary.accounts.total))
        assertEquals(0.4, summary.accounts.progress, 0.0001)
    }

    @Test
    fun emptySideHasZeroCountAndZeroProgress() {
        val catOnly = Budgeting.BudgetData("b1", null, "Cibo", BigDecimal("300.00"), 12, 2026)
        val summary = Budgeting.heroSummary(listOf(catOnly), mapOf("b1" to BigDecimal("75.00")))
        assertEquals(1, summary.categories.count)
        assertEquals(0, summary.accounts.count)
        assertEquals(0.0, summary.accounts.progress, 0.0001)
    }
}
