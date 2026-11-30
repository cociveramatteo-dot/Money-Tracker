package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import java.util.UUID

class SplitShareTextAndPaymentLogicTest {
    private val templates = SplitShareText.Templates(
        singleReminder = { p, e, d, a -> "Ciao $p! Per «$e» del $d mi devi ancora $a. Grazie!" },
        multiLine = { e, d, a -> "• $e ($d): $a" },
        multiReminder = { p, t, b -> "Ciao $p! Mi devi ancora $t:\n$b\nGrazie!" },
    )

    @Test
    fun shareTextFormatsSingleAndMultipleLines() {
        val zone = ZoneId.of("Europe/Rome")
        val d1 = LocalDate.of(2026, 11, 28).atTime(12, 0).atZone(zone).toInstant()
        val d2 = LocalDate.of(2026, 11, 24).atTime(12, 0).atZone(zone).toInstant()

        val single = SplitShareText.message(
            personName = "Anna",
            lines = listOf(SplitShareText.Line("Cena pizzeria", d1, BigDecimal("26.66"))),
            templates = templates,
            zone = zone,
            locale = Locale.ITALY,
        ) { "${it.toPlainString()} €" }
        assertEquals("Ciao Anna! Per «Cena pizzeria» del 28/11 mi devi ancora 26.66 €. Grazie!", single)

        val multi = SplitShareText.message(
            personName = "Anna",
            lines = listOf(
                SplitShareText.Line("Cena pizzeria", d1, BigDecimal("26.66")),
                SplitShareText.Line("Biglietti concerto", d2, BigDecimal("20.00")),
            ),
            templates = templates,
            zone = zone,
            locale = Locale.ITALY,
        ) { "${it.toPlainString()} €" }
        assertTrue(multi.contains("46.66 €"))
        assertTrue(multi.contains("• Cena pizzeria (28/11): 26.66 €"))
        assertTrue(multi.contains("• Biglietti concerto (24/11): 20.00 €"))
    }

    @Test
    fun paymentSheetLogicHandlesExcessOffsetCapAndDateClamp() {
        // Money with excess (30 on 26.66 remaining -> 3.34 excess, allowed)
        val excess = SplitPaymentLogic.evaluate(
            amountText = "30,00",
            participantRemaining = BigDecimal("26.66"),
            hasSelectedParticipant = true,
            hasSelectedAccount = true,
            isOffset = false,
        )
        assertFalse(excess.isSaveDisabled)
        assertFalse(excess.offsetExceedsRemaining)
        assertEquals(0, BigDecimal("3.34").compareTo(excess.excessAmount))

        // Money without account -> blocked
        val noAccount = SplitPaymentLogic.evaluate(
            amountText = "26.66",
            participantRemaining = BigDecimal("26.66"),
            hasSelectedParticipant = true,
            hasSelectedAccount = false,
            isOffset = false,
        )
        assertTrue(noAccount.isSaveDisabled)

        // Offset exceeding remaining -> blocked
        val offsetTooHigh = SplitPaymentLogic.evaluate(
            amountText = "30.00",
            participantRemaining = BigDecimal("26.66"),
            hasSelectedParticipant = true,
            hasSelectedAccount = false,
            isOffset = true,
        )
        assertTrue(offsetTooHigh.offsetExceedsRemaining)
        assertTrue(offsetTooHigh.isSaveDisabled)
        assertEquals(0, BigDecimal.ZERO.compareTo(offsetTooHigh.excessAmount))

        // Offset within remaining -> allowed even with no account
        val offsetOk = SplitPaymentLogic.evaluate(
            amountText = "20.00",
            participantRemaining = BigDecimal("26.66"),
            hasSelectedParticipant = true,
            hasSelectedAccount = false,
            isOffset = true,
        )
        assertFalse(offsetOk.offsetExceedsRemaining)
        assertFalse(offsetOk.isSaveDisabled)

        // Future date clamped to today (A12)
        val today = LocalDate.of(2026, 11, 30)
        assertEquals(today, SplitPaymentLogic.clampPaymentDate(today.plusDays(3), today))
        assertEquals(today.minusDays(2), SplitPaymentLogic.clampPaymentDate(today.minusDays(2), today))

        // Default participant picks first with remaining > 0
        val pSettled = SplitParticipantResult(UUID.randomUUID(), "Marco", 0, BigDecimal("26.66"), BigDecimal("26.66"), BigDecimal.ZERO, BigDecimal.ZERO, BigDecimal.ZERO, null)
        val pOpen = SplitParticipantResult(UUID.randomUUID(), "Anna", 1, BigDecimal("26.66"), BigDecimal.ZERO, BigDecimal("26.66"), BigDecimal.ZERO, BigDecimal.ZERO, null)
        assertEquals(pOpen.id, SplitPaymentLogic.defaultParticipantId(listOf(pSettled, pOpen), null))
        assertEquals(pSettled.id, SplitPaymentLogic.defaultParticipantId(listOf(pSettled, pOpen), pSettled.id))
    }
}
