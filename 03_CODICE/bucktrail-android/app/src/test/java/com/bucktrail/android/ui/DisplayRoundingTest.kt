package com.bucktrail.android.ui

import java.math.BigDecimal
import java.util.Locale
import org.junit.Assert.assertTrue
import org.junit.Test

/** QA-004: una sola regola per i soldi, «da 5 in su», anche in visualizzazione (il default di NumberFormat è «al pari»). */
class DisplayRoundingTest {
    private val it = Locale.ITALY

    @Test
    fun importiDaCinqueInSu() {
        val a = Fmt.currency(BigDecimal("12.345"), "EUR", it)
        val b = Fmt.currency(BigDecimal("-12.345"), "EUR", it)
        val c = Fmt.currency(BigDecimal("0.125"), "EUR", it)
        assertTrue(a, a.contains("12,35"))
        assertTrue(b, b.contains("12,35"))
        assertTrue(c, c.contains("0,13"))
    }

    @Test
    fun percentualiIntereDaCinqueInSu() {
        assertTrue(Fmt.wholePercent(0.125, it), Fmt.wholePercent(0.125, it).startsWith("13"))
        assertTrue(Fmt.wholePercent(0.375, it), Fmt.wholePercent(0.375, it).startsWith("38"))
        assertTrue(Fmt.wholePercent(0.005, it), Fmt.wholePercent(0.005, it).startsWith("1"))
    }
}
