package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TrailRiskTest {
    private val today = LocalDate.of(2026, 12, 15)
    private fun d(v: String) = BigDecimal(v)
    private val checking = TrailRisk.Account("c", "Conto", d("1000"))
    private val card = TrailRisk.Account("p", "Carta", d("100"))

    @Test fun nothingPlannedGivesNoAlerts() {
        assertTrue(TrailRisk.find(listOf(checking), emptyList(), today).isEmpty())
    }

    @Test fun accountGoingNegativeIsReportedWithAMoveFromTheRichOne() {
        val risks = TrailRisk.find(
            listOf(checking, card),
            listOf(TrailRisk.Planned("p", today.withDayOfMonth(21), d("-300"))),
            today,
        )
        val first = risks.first()
        assertEquals(21, first.day)
        assertEquals("Carta", first.account?.name)
        assertNull(first.total)
        val move = first.move
        assertNotNull(move)
        assertEquals("c", move!!.fromId)
        assertEquals(0, move.amount.compareTo(d("200")))
    }

    @Test fun anAccountAlreadyInTheRedThatDoesNotWorsenMakesNoAlert() {
        val red = TrailRisk.Account("r", "Rosso", d("-50"))
        val risks = TrailRisk.find(listOf(red, checking), listOf(TrailRisk.Planned("c", today.withDayOfMonth(20), d("-10"))), today)
        assertTrue(risks.isEmpty())
    }

    @Test fun lenderMustHoldAllTheDaysBeforeTheHole() {
        val risks = TrailRisk.find(
            listOf(checking, card),
            listOf(
                TrailRisk.Planned("c", today.withDayOfMonth(16), d("-950")),
                TrailRisk.Planned("p", today.withDayOfMonth(21), d("-300")),
            ),
            today,
        )
        val atCardHole = risks.first { it.account?.name == "Carta" }
        assertNull(atCardHole.move)
    }

    @Test fun totalBelowZeroIsReportedWithRecovery() {
        val risks = TrailRisk.find(
            listOf(checking),
            listOf(
                TrailRisk.Planned("c", today.withDayOfMonth(18), d("-1200")),
                TrailRisk.Planned("c", today.withDayOfMonth(25), d("500")),
                TrailRisk.Planned("c", today.withDayOfMonth(27), d("300")),
            ),
            today,
        )
        val first = risks.first()
        assertEquals(18, first.day)
        assertEquals(0, first.total!!.compareTo(d("-200")))
        assertEquals(25, first.recoveryDay)
    }
}
