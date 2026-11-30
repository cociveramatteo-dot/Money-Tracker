package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

class SplitEditorModelTest {
    private val now = Instant.parse("2026-11-28T12:00:00Z")

    @Test
    fun equalModeComputesV1SharesAndUserRemainder() {
        val draft = SplitEditorDraft(
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participants = listOf(
                SplitEditorParticipant(name = "Marco"),
                SplitEditorParticipant(name = "Anna"),
            ),
        )
        val eval = draft.evaluate(
            amount = BigDecimal("80.00"),
            expenseId = UUID.randomUUID(),
            expenseDate = now,
            isDone = true,
        )
        assertNull(eval.validationError)
        assertTrue(eval.validationDetails.isEmpty())
        assertEquals(0, BigDecimal("53.32").compareTo(eval.requestedOwed))
        assertEquals(0, BigDecimal("26.68").compareTo(eval.requestedUserShare))
        assertEquals(0, BigDecimal("53.32").compareTo(eval.result.openCredit))
    }

    @Test
    fun missingExpenseAmountBlocksSave() {
        val draft = SplitEditorDraft()
        val eval = draft.evaluate(
            amount = null,
            expenseId = UUID.randomUUID(),
            expenseDate = now,
            isDone = true,
        )
        assertEquals(SplitValidationError.MISSING_EXPENSE, eval.validationError)
        assertEquals(listOf(SplitValidationDetail.MissingExpense), eval.validationDetails)
    }

    @Test
    fun minPeopleBlocksWhenOnlyOnePersonWithoutMe() {
        val draft = SplitEditorDraft(
            includeMe = false,
            participants = listOf(SplitEditorParticipant(name = "Marco")),
        )
        val eval = draft.evaluate(
            amount = BigDecimal("50.00"),
            expenseId = UUID.randomUUID(),
            expenseDate = now,
            isDone = true,
        )
        assertEquals(SplitValidationError.MIN_PEOPLE, eval.validationError)
        assertEquals(listOf(SplitValidationDetail.MinPeople), eval.validationDetails)
    }

    @Test
    fun customModeReportsExactPersonWithInvalidQuoteAndExcessAmount() {
        val draft = SplitEditorDraft(
            mode = SplitLimits.MODE_CUSTOM,
            includeMe = true,
            participants = listOf(
                SplitEditorParticipant(name = "Marco", owedText = "45.00"),
                SplitEditorParticipant(name = "Anna", owedText = "40.00"),
                SplitEditorParticipant(name = "", owedText = "12,5a"),
            ),
        )
        val eval = draft.evaluate(
            amount = BigDecimal("80.00"),
            expenseId = UUID.randomUUID(),
            expenseDate = now,
            isDone = true,
        )
        assertEquals(SplitValidationError.INVALID_QUOTE, eval.validationError)
        assertEquals(SplitValidationError.SUM_EXCEEDS, eval.secondaryValidationError)
        assertEquals(2, eval.validationDetails.size)

        val sumErr = eval.validationDetails[0] as SplitValidationDetail.SumExceeds
        assertEquals(0, BigDecimal("5.00").compareTo(sumErr.excess))
        assertEquals(0, BigDecimal("85.00").compareTo(sumErr.requestedOwed))
        assertEquals(0, BigDecimal("80.00").compareTo(sumErr.expenseAmount))

        val personErr = eval.validationDetails[1] as SplitValidationDetail.InvalidQuoteForPerson
        assertEquals(2, personErr.index)
        assertEquals("", personErr.rawName)
    }

    @Test
    fun duplicateNamesDetectedIgnoringCaseAccentsAndSpaces() {
        val p1 = SplitEditorParticipant(name = "  Nicolò ")
        val p2 = SplitEditorParticipant(name = "nicolo")
        val draft = SplitEditorDraft(participants = listOf(p1, p2))
        assertTrue(draft.hasDuplicateNames())
        assertTrue(draft.isDuplicateName(p1))
        assertTrue(draft.isDuplicateName(p2))
    }

    @Test
    fun recentParticipantNamesAreOrderedNewestFirstAndDeduplicated() {
        val older = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = UUID.randomUUID(),
            participantsJson = SplitParticipantCodec.encode(
                listOf(
                    SplitParticipantSnapshot(UUID.randomUUID(), "Marco", null, null, 0),
                    SplitParticipantSnapshot(UUID.randomUUID(), "Luca", null, null, 1),
                ),
            ),
            createdAt = Instant.parse("2026-11-01T10:00:00Z"),
        )
        val newer = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = UUID.randomUUID(),
            participantsJson = SplitParticipantCodec.encode(
                listOf(
                    SplitParticipantSnapshot(UUID.randomUUID(), "Anna", null, null, 0),
                    SplitParticipantSnapshot(UUID.randomUUID(), "marco", null, null, 1),
                ),
            ),
            createdAt = Instant.parse("2026-11-20T10:00:00Z"),
        )
        val recent = SplitEditorDraft.recentParticipantNames(listOf(older, newer), limit = 8)
        assertEquals(listOf("Anna", "marco", "Luca"), recent)

        val draft = SplitEditorDraft(participants = listOf(SplitEditorParticipant(name = "Anna"), SplitEditorParticipant(name = "")))
        assertEquals(listOf("marco", "Luca"), draft.availableRecentNames(recent))
        assertFalse(draft.hasDuplicateNames())
    }
}
