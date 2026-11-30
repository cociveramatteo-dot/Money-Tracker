package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

class SplitReminderPlannerTest {
    private val zone = ZoneId.of("Europe/Rome")

    @Test
    fun fireDateUsesMaxOfCreatedAtAndExpenseDateAtTenAmLocal() {
        val created = LocalDate.of(2026, 11, 20).atTime(18, 30).atZone(zone).toInstant()
        val expense = LocalDate.of(2026, 11, 25).atTime(9, 0).atZone(zone).toInstant()
        val fire = SplitReminderPlanner.fireDate(created, expense, 7, zone)
        val expected = LocalDate.of(2026, 12, 2).atTime(10, 0).atZone(zone).toInstant()
        assertEquals(expected, fire)
        assertNull(SplitReminderPlanner.fireDate(created, expense, 0, zone))
        assertNull(SplitReminderPlanner.fireDate(created, expense, 10, zone))
    }

    @Test
    fun planSchedulesOnlyFutureValidOpenCreditsAndRespectsHideAmounts() {
        val expOpenId = UUID.randomUUID()
        val expPastId = UUID.randomUUID()
        val expSettledId = UUID.randomUUID()
        val openSplitId = UUID.randomUUID()
        val pastSplitId = UUID.randomUUID()
        val settledSplitId = UUID.randomUUID()

        val dRecent = LocalDate.of(2026, 11, 28).atTime(12, 0).atZone(zone).toInstant()
        val dOld = LocalDate.of(2026, 10, 1).atTime(12, 0).atZone(zone).toInstant()
        val now = LocalDate.of(2026, 11, 30).atTime(9, 0).atZone(zone).toInstant()

        val splits = listOf(
            SplitSnapshot(
                id = openSplitId,
                expenseTransactionId = expOpenId,
                participantsJson = SplitParticipantCodec.encode(listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Marco", null, null, 0))),
                createdAt = dRecent,
            ),
            SplitSnapshot(
                id = pastSplitId,
                expenseTransactionId = expPastId,
                participantsJson = SplitParticipantCodec.encode(listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Anna", null, null, 0))),
                createdAt = dOld,
            ),
            SplitSnapshot(
                id = settledSplitId,
                expenseTransactionId = expSettledId,
                participantsJson = SplitParticipantCodec.encode(listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Luca", null, dRecent, 0))),
                createdAt = dRecent,
            ),
        )
        val txs = listOf(
            SplitTxSnapshot(expOpenId, BigDecimal("60.00"), Amounts.TYPE_EXPENSE, dRecent),
            SplitTxSnapshot(expPastId, BigDecimal("40.00"), Amounts.TYPE_EXPENSE, dOld),
            SplitTxSnapshot(expSettledId, BigDecimal("50.00"), Amounts.TYPE_EXPENSE, dRecent),
        )
        val index = SplitIndex.build(splits, emptyList(), txs)
        val expenses = mapOf(
            expOpenId to SplitReminderExpenseInfo(expOpenId, "Cena", dRecent),
            expPastId to SplitReminderExpenseInfo(expPastId, "Vecchia", dOld),
            expSettledId to SplitReminderExpenseInfo(expSettledId, "Saldata", dRecent),
        )
        val createdMap = splits.associate { it.id to it.createdAt }

        val visible = SplitReminderPlanner.plan(
            index = index,
            splitCreatedAt = createdMap,
            expenses = expenses,
            reminderDays = 7,
            hideAmounts = false,
            now = now,
            zone = zone,
            title = "Credito",
            bodyWithAmount = { n, a -> "$n:$a" },
            bodyHidden = { n -> "$n:hidden" },
            money = { "${it.toPlainString()} EUR" },
        )
        assertEquals(1, visible.size)
        assertEquals("split-${openSplitId.toString().lowercase()}", visible[0].identifier)
        assertEquals("Cena:30.00 EUR", visible[0].body)

        val hidden = SplitReminderPlanner.plan(
            index = index,
            splitCreatedAt = createdMap,
            expenses = expenses,
            reminderDays = 7,
            hideAmounts = true,
            now = now,
            zone = zone,
            title = "Credito",
            bodyWithAmount = { n, a -> "$n:$a" },
            bodyHidden = { n -> "$n:hidden" },
            money = { "${it.toPlainString()} EUR" },
        )
        assertEquals(1, hidden.size)
        assertEquals("Cena:hidden", hidden[0].body)
        assertFalse(hidden[0].body.contains("30.00"))
        assertTrue(SplitReminderPlanner.isValidReminderDays(14))
    }
}
