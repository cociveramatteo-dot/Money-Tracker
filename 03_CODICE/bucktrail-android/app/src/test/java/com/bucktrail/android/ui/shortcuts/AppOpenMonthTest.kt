package com.bucktrail.android.ui.shortcuts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth

class AppOpenMonthTest {
    private val today = LocalDate.of(2026, 12, 13)

    @Test
    fun countsOpenedDaysOverAllDaysOfTheMonth() {
        val month = AppOpenMonth.of(YearMonth.of(2026, 12), today, setOf("2026-12-01", "2026-12-13", "2026-11-30"), DayOfWeek.MONDAY)
        assertEquals(31, month.days.size)
        assertEquals(2, month.openedCount)
        assertEquals(6, month.percent)
        assertEquals(1, month.leadingBlanks) // il 1° dicembre 2026 è martedì
        assertTrue(month.days[12].isToday)
        assertTrue(month.days[13].isFuture)
    }

    @Test
    fun leadingBlanksFollowTheFirstDayOfWeek() {
        val month = AppOpenMonth.of(YearMonth.of(2026, 12), today, emptySet(), DayOfWeek.SUNDAY)
        assertEquals(2, month.leadingBlanks)
        assertEquals(0, month.percent)
    }
}
