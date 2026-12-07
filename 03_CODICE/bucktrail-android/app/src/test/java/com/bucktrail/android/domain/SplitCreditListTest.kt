package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

class SplitCreditListTest {
    private val t1 = Instant.parse("2026-11-20T12:00:00Z")
    private val t2 = Instant.parse("2026-11-25T12:00:00Z")

    @Test
    fun segmentsCountsOpenTotalAndSearchWorkAsExpected() {
        val expOpenId = UUID.randomUUID()
        val expSettledId = UUID.randomUUID()
        val expArchivedId = UUID.randomUUID()
        val expOrphanId = UUID.randomUUID()

        val pMarco = UUID.randomUUID()
        val pAnna = UUID.randomUUID()
        val pLuca = UUID.randomUUID()

        val splitOpen = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expOpenId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(pMarco, "Nicolò", null, null, 0)),
            ),
            createdAt = t2,
        )
        val splitSettled = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expSettledId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(pAnna, "Anna", null, t2, 0)),
            ),
            createdAt = t1,
        )
        val splitArchived = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expArchivedId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(pLuca, "Luca", null, null, 0)),
            ),
            archivedAt = t2,
            createdAt = t1,
        )
        val splitOrphan = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expOrphanId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Ghost", null, null, 0)),
            ),
            createdAt = t1,
        )

        val txs = listOf(
            SplitTxSnapshot(expOpenId, BigDecimal("60.00"), Amounts.TYPE_EXPENSE, t2),
            SplitTxSnapshot(expSettledId, BigDecimal("40.00"), Amounts.TYPE_EXPENSE, t1),
            SplitTxSnapshot(expArchivedId, BigDecimal("20.00"), Amounts.TYPE_EXPENSE, t1),
        )
        val index = SplitIndex.build(listOf(splitOpen, splitSettled, splitArchived, splitOrphan), emptyList(), txs)
        val expenses = mapOf(
            expOpenId to SplitCreditExpenseInfo(expOpenId, "Cena pizzeria", t2, t2),
            expSettledId to SplitCreditExpenseInfo(expSettledId, "Biglietti treno", t1, t1),
            expArchivedId to SplitCreditExpenseInfo(expArchivedId, "Spesa grigliata", t1, t1),
        )

        val openList = index.creditList(SplitCreditSegment.OPEN, expenses)
        assertEquals(1, openList.results.size)
        assertEquals(splitOpen.id, openList.results[0].splitId)
        assertEquals(1, openList.count(SplitCreditSegment.OPEN))
        assertEquals(1, openList.count(SplitCreditSegment.SETTLED))
        assertEquals(1, openList.count(SplitCreditSegment.ARCHIVED))
        assertEquals(0, BigDecimal("30.00").compareTo(openList.openTotal))

        // Search by participant name ignoring accents
        val byPerson = index.creditList(SplitCreditSegment.OPEN, expenses, query = "nicolo")
        assertEquals(1, byPerson.results.size)

        // Search by expense name in settled segment
        val byExpense = index.creditList(SplitCreditSegment.SETTLED, expenses, query = "treno")
        assertEquals(1, byExpense.results.size)
        assertEquals(0, byExpense.count(SplitCreditSegment.OPEN))

        // Person summaries exclude orphans and aggregate cleanly
        val people = index.personSummaries(existingExpenseIds = expenses.keys)
        assertEquals(1, people.size)
        assertEquals(0, BigDecimal("30.00").compareTo(people.totalRemaining()))
        assertEquals(1, people.distinctSplitCount())
    }

    @Test
    fun canMarkForReimbursementEnforcesA11Eligibility() {
        val alreadySplitId = UUID.randomUUID()
        val eligibleId = UUID.randomUUID()
        val existingSplit = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = alreadySplitId,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(UUID.randomUUID(), "Marco", null, null, 0)),
            ),
            createdAt = t1,
        )
        val eligibleTx = SplitTxSnapshot(eligibleId, BigDecimal("50.00"), Amounts.TYPE_EXPENSE, t1)
        val alreadySplitTx = SplitTxSnapshot(alreadySplitId, BigDecimal("50.00"), Amounts.TYPE_EXPENSE, t1)
        val incomeTx = SplitTxSnapshot(UUID.randomUUID(), BigDecimal("50.00"), Amounts.TYPE_INCOME, t1)
        val transferTx = SplitTxSnapshot(UUID.randomUUID(), BigDecimal("50.00"), Amounts.TYPE_EXPENSE, t1, isTransfer = true)
        val recurringTemplateTx = SplitTxSnapshot(UUID.randomUUID(), BigDecimal("50.00"), Amounts.TYPE_EXPENSE, t1, templateId = UUID.randomUUID().toString())
        val recurringFreqTx = SplitTxSnapshot(UUID.randomUUID(), BigDecimal("50.00"), Amounts.TYPE_EXPENSE, t1, recurringFrequency = "mensile")

        val index = SplitIndex.build(listOf(existingSplit), emptyList(), listOf(eligibleTx, alreadySplitTx))
        assertTrue(index.canMarkForReimbursement(eligibleTx))
        assertFalse(index.canMarkForReimbursement(alreadySplitTx))
        assertFalse(index.canMarkForReimbursement(incomeTx))
        assertFalse(index.canMarkForReimbursement(transferTx))
        assertFalse(index.canMarkForReimbursement(recurringTemplateTx))
        assertFalse(index.canMarkForReimbursement(recurringFreqTx))
    }

    @Test
    fun creditListSearchAppliesUnicodeCaseFoldingAndCurrencyScaleMatchesIos() {
        val expGermanId = UUID.randomUUID()
        val expGreekId = UUID.randomUUID()
        val splitGerman = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expGermanId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(UUID.randomUUID(), "İpek Straße", null, null, 0)),
            ),
            createdAt = t2,
        )
        val splitGreek = SplitSnapshot(
            id = UUID.randomUUID(),
            expenseTransactionId = expGreekId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(UUID.randomUUID(), "ΟΣ", null, null, 0)),
            ),
            createdAt = t1,
        )

        // IQD su iOS Foundation NumberFormatter(.currency, en_US_POSIX) ha 0 decimali (minor unit 1); KWD ne ha 3.
        val txsIqd = listOf(
            SplitTxSnapshot(expGermanId, BigDecimal("100"), Amounts.TYPE_EXPENSE, t2),
            SplitTxSnapshot(expGreekId, BigDecimal("101"), Amounts.TYPE_EXPENSE, t1),
        )
        val indexIqd = SplitIndex.build(listOf(splitGerman, splitGreek), emptyList(), txsIqd, currencyCode = "IQD")
        assertEquals(0, BigDecimal("50").compareTo(indexIqd.result(splitGreek.id)!!.openCredit))
        assertEquals(0, BigDecimal("51").compareTo(indexIqd.result(splitGreek.id)!!.countedExpense))

        val indexKwd = SplitIndex.build(
            listOf(splitGerman),
            emptyList(),
            listOf(SplitTxSnapshot(expGermanId, BigDecimal("1.001"), Amounts.TYPE_EXPENSE, t2)),
            currencyCode = "KWD",
        )
        assertEquals(0, BigDecimal("0.500").compareTo(indexKwd.result(splitGerman.id)!!.openCredit))
        assertEquals(0, BigDecimal("0.501").compareTo(indexKwd.result(splitGerman.id)!!.countedExpense))

        val expenses = mapOf(
            expGermanId to SplitCreditExpenseInfo(expGermanId, "Oﬃce Café", t2, t2),
            expGreekId to SplitCreditExpenseInfo(expGreekId, "Viaggio", t1, t1),
        )
        assertEquals(listOf(splitGerman.id), indexIqd.creditList(SplitCreditSegment.OPEN, expenses, query = "STRASSE").results.map { it.splitId })
        assertEquals(listOf(splitGerman.id), indexIqd.creditList(SplitCreditSegment.OPEN, expenses, query = "STRAẞE").results.map { it.splitId })
        assertEquals(listOf(splitGerman.id), indexIqd.creditList(SplitCreditSegment.OPEN, expenses, query = "ipek").results.map { it.splitId })
        assertEquals(listOf(splitGerman.id), indexIqd.creditList(SplitCreditSegment.OPEN, expenses, query = "office cafe").results.map { it.splitId })
        assertEquals(listOf(splitGreek.id), indexIqd.creditList(SplitCreditSegment.OPEN, expenses, query = "οσ").results.map { it.splitId })
    }
}
