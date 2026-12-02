package com.bucktrail.android.ui

import java.io.File
import java.time.LocalDate
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class OverdueEndOfMonthTest {
    @Test
    fun monthEndAndExpenseOnLastDayUseDistinctThresholds() {
        val lastDays = listOf("2026-02-28", "2028-02-29", "2026-04-30", "2026-12-31", "2024-03-31")
        for (day in lastDays) {
            val end = LocalDate.parse(day)
            val previous = end.minusDays(1)
            val next = end.plusDays(1)
            val option = OverdueConfirmDelay.END_OF_MONTH

            assertFalse(day, option.isOverdue(previous, previous))
            assertTrue(day, option.isOverdue(previous, end))
            assertFalse(day, option.isOverdue(end, end))
            assertTrue(day, option.isOverdue(end, next))
            assertFalse(day, OverdueConfirmDelay.NEXT_MONTH.isOverdue(previous, end))
            assertTrue(day, OverdueConfirmDelay.NEXT_MONTH.isOverdue(previous, next))
        }
    }

    @Test
    fun savedPreferencesRetainTheirMeaning() {
        assertEquals(OverdueConfirmDelay.END_OF_MONTH, OverdueConfirmDelay.fromRaw("end_of_month"))
        assertEquals(OverdueConfirmDelay.NEXT_MONTH, OverdueConfirmDelay.fromRaw("next_month"))
        assertEquals(OverdueConfirmDelay.NEXT_DAY, OverdueConfirmDelay.fromRaw(""))
    }

    @Test
    fun labelExistsAndDiffersFromNextMonthInEveryLanguage() {
        val res = File("src/main/res")
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val builder = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        for (folder in folders) {
            val nodes = builder.parse(res.resolve("$folder/strings.xml")).getElementsByTagName("string")
            val strings = (0 until nodes.length).associate { index ->
                val node = nodes.item(index)
                node.attributes.getNamedItem("name").nodeValue to node.textContent.trim()
            }
            val label = strings["overdue_delay_end_of_month"]
            assertFalse(folder, label.isNullOrBlank())
            assertNotEquals(folder, strings["overdue_delay_next_month"], label)
        }
    }
}
