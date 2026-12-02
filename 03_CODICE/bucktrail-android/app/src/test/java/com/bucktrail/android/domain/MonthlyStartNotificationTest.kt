package com.bucktrail.android.domain

import com.bucktrail.android.notifications.NotificationTexts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.Locale
import java.util.UUID
import javax.xml.parsers.DocumentBuilderFactory

class MonthlyStartNotificationTest {
    private val zone = ZoneId.of("Europe/Rome")
    private val nowNov = ZonedDateTime.of(2026, 11, 15, 10, 0, 0, 0, zone)

    private fun instant(year: Int, month: Int, day: Int, hour: Int = 12): Instant =
        ZonedDateTime.of(year, month, day, hour, 0, 0, 0, zone).toInstant()

    @Test
    fun zeroPlannedExpensesReturnsNull() {
        val txs = listOf(
            TransactionData("nov", "a", "Novembre", BigDecimal("50"), "Uscita", date = instant(2026, 11, 25), isDone = false),
            TransactionData("done", "a", "Pagata", BigDecimal("50"), "Uscita", date = instant(2026, 12, 3), isDone = true),
            TransactionData("tr", "a", "Giroconto", BigDecimal("100"), "Uscita", date = instant(2026, 12, 4), isDone = false, isTransfer = true),
            TransactionData("inc", "a", "Stipendio", BigDecimal("2000"), "Entrata", date = instant(2026, 12, 27), isDone = false),
        )
        assertNull(NotificationRules.monthlyStartSummary(txs, emptyList(), nowNov))
    }

    @Test
    fun countsManualAndVirtualRecurringWithoutDuplicatingMaterialized() {
        val calc = RecurrenceCalculator(zone)
        val ruleAffitto = RuleSnapshot(
            id = UUID.fromString("11111111-1111-1111-1111-111111111111"),
            name = "Affitto",
            amount = BigDecimal("700"),
            type = "Uscita",
            category = "Casa",
            categoryIcon = "house.fill",
            isFixed = true,
            frequency = "mensile",
            startDate = instant(2026, 11, 5),
        )
        val rulePaid = RuleSnapshot(
            id = UUID.fromString("22222222-2222-2222-2222-222222222222"),
            name = "Abbonamento",
            amount = BigDecimal("10"),
            type = "Uscita",
            category = "Abbonamenti",
            categoryIcon = "repeat",
            isFixed = true,
            frequency = "mensile",
            startDate = instant(2026, 11, 2),
        )
        val ruleIncome = RuleSnapshot(
            id = UUID.fromString("33333333-3333-3333-3333-333333333333"),
            name = "Stipendio",
            amount = BigDecimal("2000"),
            type = "Entrata",
            category = "Stipendio",
            categoryIcon = "eurosign",
            frequency = "mensile",
            startDate = instant(2026, 11, 1),
        )

        val decStart = YearMonth.of(2026, 12).atDay(1).atStartOfDay(zone).toInstant()
        val janStart = YearMonth.of(2027, 1).atDay(1).atStartOfDay(zone).toInstant()
        val paidOcc = calc.occurrences(rulePaid, decStart, janStart).single()

        val txs = listOf(
            TransactionData("m1", "a", "Bolletta", BigDecimal("80"), "Uscita", date = instant(2026, 12, 10), isFixed = true, isDone = false),
            TransactionData(paidOcc.id.toString(), "a", paidOcc.name, paidOcc.amount, "Uscita", date = paidOcc.date, isFixed = true, isDone = true),
        )

        val summary = NotificationRules.monthlyStartSummary(txs, listOf(ruleAffitto, rulePaid, ruleIncome), nowNov)
        assertNotNull(summary)
        summary!!
        assertEquals(YearMonth.of(2026, 12), summary.targetMonth)
        assertEquals(ZonedDateTime.of(2026, 12, 1, 9, 0, 0, 0, zone), summary.fireAt)
        assertEquals(2, summary.count)
        assertEquals("Affitto", summary.firstExpenseName)
        assertEquals(LocalDate.of(2026, 12, 5), summary.firstExpenseDate)
    }

    @Test
    fun formatsMonthAndDayAcrossLocales() {
        assertEquals("Dicembre", NotificationTexts.formatMonthName(YearMonth.of(2026, 12), Locale.ITALIAN))
        assertEquals("5 dicembre", NotificationTexts.formatDayMonth(LocalDate.of(2026, 12, 5), Locale.ITALIAN))
        assertEquals("December 5", NotificationTexts.formatDayMonth(LocalDate.of(2026, 12, 5), Locale.ENGLISH))
        assertEquals("5. Dezember", NotificationTexts.formatDayMonth(LocalDate.of(2026, 12, 5), Locale.GERMAN))
        assertEquals("12月5日", NotificationTexts.formatDayMonth(LocalDate.of(2026, 12, 5), Locale.JAPANESE))
    }

    @Test
    fun allThreeKeysExistInAllSevenAndroidLanguages() {
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val keys = listOf("notif_month_start_title", "notif_month_start_body_one", "notif_month_start_body_many")
        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val factory = DocumentBuilderFactory.newInstance()
        for (folder in folders) {
            val file = File(resDir, "$folder/strings.xml")
            assertTrue("Missing ${file.path}", file.exists())
            val doc = factory.newDocumentBuilder().parse(file)
            val nodes = doc.getElementsByTagName("string")
            val found = mutableMapOf<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val name = n.attributes?.getNamedItem("name")?.nodeValue ?: continue
                found[name] = n.textContent.trim()
            }
            for (key in keys) {
                assertTrue("Missing or empty '$key' in $folder", !found[key].isNullOrBlank())
            }
        }
    }
}
