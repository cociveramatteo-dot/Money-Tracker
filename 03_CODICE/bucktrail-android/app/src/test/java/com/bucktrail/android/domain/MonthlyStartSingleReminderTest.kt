package com.bucktrail.android.domain

import com.bucktrail.android.notifications.NotificationTexts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import java.math.BigDecimal
import java.time.ZonedDateTime
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory

class MonthlyStartSingleReminderTest {
    private val now = ZonedDateTime.parse("2026-11-28T12:00+01:00[Europe/Rome]")
    private val december = now.plusMonths(1).withDayOfMonth(1)

    private fun expense(name: String, date: ZonedDateTime, created: ZonedDateTime = now, paid: Boolean = false) =
        TransactionData(
            name, "account", name, BigDecimal.TEN, Amounts.TYPE_EXPENSE,
            date = date.toInstant(), isDone = paid, createdAt = created.toInstant(),
        )

    @Test
    fun ignoresOtherMonthsAndPaidExpenses() {
        val entries = listOf(
            expense("November", now.plusDays(1)),
            expense("Paid", december.plusDays(4), paid = true),
            expense("January", december.plusMonths(1)),
        )
        assertNull(NotificationRules.monthlyStartSummary(entries, emptyList(), now))
    }

    @Test
    fun picksEarliestDayUsingHomeOrderWithinThatDay() {
        val firstDay = december.plusDays(4)
        val entries = listOf(
            expense("November", now.plusDays(1)),
            expense("Alfa", firstDay.withHour(8), created = now.minusDays(1)),
            expense("Zeta", firstDay.withHour(21)),
        ) + (5L..10L).map { expense("Expense $it", december.plusDays(it)) }
        val reminder = requireNotNull(NotificationRules.monthlyStartSummary(entries, emptyList(), now))
        assertEquals(december.withHour(9), reminder.fireAt)
        assertEquals(8, reminder.count)
        assertEquals("Zeta", reminder.firstExpenseName)
        assertEquals(firstDay.toLocalDate(), reminder.firstExpenseDate)
    }

    @Test
    fun openingOnFirstBeforeNineTargetsTheNextCalendarMonth() {
        val january = december.plusMonths(1)
        val entries = listOf(expense("December", december.plusDays(4)), expense("January", january.plusDays(4)))
        val reminder = requireNotNull(
            NotificationRules.monthlyStartSummary(entries, emptyList(), december.withHour(8)),
        )
        assertEquals(january.withHour(9), reminder.fireAt)
        assertEquals("January", reminder.firstExpenseName)
    }

    @Test
    fun formatsSingularAndPluralWithLocalMonthAndDay() {
        val checks = listOf(
            Copy("values", Locale.ITALIAN, "Dicembre è iniziato", "1 spesa", "8 spese", " il 5 dicembre"),
            Copy("values-en", Locale.ENGLISH, "December has started", "1 expense", "8 expenses", " on December 5"),
            Copy("values-de", Locale.GERMAN, "Dezember hat begonnen", "1 geplante Ausgabe", "8 geplante Ausgaben", " am 5. Dezember"),
            Copy("values-ja", Locale.JAPANESE, "12月が始まりました", "1件", "8件", "（12月5日）"),
        )
        val root = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val parser = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        val rent = expense("Affitto", december.plusDays(4))
        for (copy in checks) {
            val xml = parser.parse(File(root, "${copy.folder}/strings.xml"))
            val title = xml.elements("string").single { it.getAttribute("name") == "notif_month_start_title" }
            val plural = xml.elements("plurals").single { it.getAttribute("name") == "notif_month_start_body" }
            val forms = plural.elements("item").associate { it.getAttribute("quantity") to it.textContent }
            for ((count, fragment) in listOf(1 to copy.singular, 8 to copy.plural)) {
                val entries = listOf(rent) + (1 until count).map {
                    expense("Expense $it", december.plusDays(4 + it.toLong()))
                }
                val reminder = requireNotNull(NotificationRules.monthlyStartSummary(entries, emptyList(), now))
                val content = NotificationTexts.buildMonthlyStart(
                    reminder.targetMonth, reminder.count, reminder.firstExpenseName, reminder.firstExpenseDate, copy.locale,
                    title = { String.format(copy.locale, title.textContent, it) },
                    body = { quantity, firstName, firstDate ->
                        val form = if (quantity == 1) forms["one"] ?: forms.getValue("other") else forms.getValue("other")
                        String.format(copy.locale, form, quantity, firstName, firstDate)
                    },
                )
                assertEquals(copy.title, content.title)
                org.junit.Assert.assertTrue(content.body, fragment in content.body)
                org.junit.Assert.assertTrue(content.body, "Affitto" in content.body)
                org.junit.Assert.assertTrue(content.body, content.body.endsWith(copy.date))
            }
        }
    }

    private data class Copy(
        val folder: String, val locale: Locale, val title: String, val singular: String, val plural: String, val date: String,
    )

    private fun org.w3c.dom.Document.elements(tag: String): List<Element> =
        documentElement.elements(tag)

    private fun Element.elements(tag: String): List<Element> {
        val nodes = getElementsByTagName(tag)
        return (0 until nodes.length).map { nodes.item(it) as Element }
    }
}
