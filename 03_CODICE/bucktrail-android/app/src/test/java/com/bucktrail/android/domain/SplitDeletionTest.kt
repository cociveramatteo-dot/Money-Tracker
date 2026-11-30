package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

class SplitDeletionTest {
    private val now = Instant.parse("2026-11-28T12:00:00Z")

    @Test
    fun inspectExpenseWithReimbursementsAndReimbursementDeletionPlan() {
        val accA = UUID.randomUUID()
        val accB = UUID.randomUUID()
        val expId = UUID.randomUUID()
        val reimbId = UUID.randomUUID()
        val splitId = UUID.randomUUID()
        val payId = UUID.randomUUID()
        val pMarco = UUID.randomUUID()
        val pAnna = UUID.randomUUID()

        val split = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expId,
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(
                    SplitParticipantSnapshot(pMarco, "Marco", null, null, 0),
                    SplitParticipantSnapshot(pAnna, "Anna", null, null, 1),
                ),
            ),
            createdAt = now,
        )
        val payment = SplitPaymentSnapshot(
            id = payId,
            splitId = splitId,
            participantId = pMarco,
            kind = SplitLimits.PAYMENT_KIND_MONEY,
            amount = BigDecimal("30.00"),
            transactionId = reimbId,
            date = now,
            createdAt = now,
        )
        val expSnap = SplitTxSnapshot(expId, BigDecimal("80.00"), Amounts.TYPE_EXPENSE, now, accountId = accA)
        val reimbSnap = SplitTxSnapshot(reimbId, BigDecimal("30.00"), Amounts.TYPE_INCOME, now, accountId = accB)
        val txInfos = listOf(
            SplitDeletion.TxInfo(expId, "Cena pizzeria", accA, expSnap),
            SplitDeletion.TxInfo(reimbId, "Rimborso · Cena pizzeria · Marco", accB, reimbSnap),
        )

        // 1. Deleting split expense with money reimbursement requires A9 choice
        val expPlan = SplitDeletion.inspectTransactionDeletion(
            transactionId = expId,
            splits = listOf(split),
            payments = listOf(payment),
            transactions = txInfos,
            personPlaceholder = { "Persona $it" },
            otherPaymentsLabel = "Altri incassi",
        )
        assertTrue(expPlan is SplitDeletion.TransactionDeletionPlan.SplitExpenseWithReimbursements)
        expPlan as SplitDeletion.TransactionDeletionPlan.SplitExpenseWithReimbursements
        assertEquals(listOf(reimbId), expPlan.linkedReimbursementTxIds)

        // 2. Deleting reimbursement recalculates credit after deletion (53.32)
        val reimbPlan = SplitDeletion.inspectTransactionDeletion(
            transactionId = reimbId,
            splits = listOf(split),
            payments = listOf(payment),
            transactions = txInfos,
            personPlaceholder = { "Persona $it" },
            otherPaymentsLabel = "Altri incassi",
        )
        assertTrue(reimbPlan is SplitDeletion.TransactionDeletionPlan.Reimbursement)
        reimbPlan as SplitDeletion.TransactionDeletionPlan.Reimbursement
        assertEquals("Marco", reimbPlan.payerName)
        assertEquals("Cena pizzeria", reimbPlan.expenseName)
        assertEquals(0, BigDecimal("53.32").compareTo(reimbPlan.creditAfterDeletion))

        // 3. RowLookup matches confirmation and detail target
        val index = SplitIndex.build(listOf(split), listOf(payment), listOf(expSnap, reimbSnap))
        val lookup = SplitDeletion.RowLookup(listOf(split), listOf(payment), setOf(expId, reimbId))
        assertTrue(lookup.requiresConfirmation(expId))
        assertTrue(lookup.requiresConfirmation(reimbId))
        assertEquals(splitId, lookup.detailTarget(expId, index))
        assertEquals(splitId, lookup.detailTarget(reimbId, index))
        assertNull(lookup.detailTarget(UUID.randomUUID(), index))

        // 4. Account deletion impact & cleanup (cases 19 & 20)
        val impactA = SplitDeletion.accountDeletionImpact(setOf(expId), listOf(split), listOf(payment))
        assertEquals(1, impactA.splitExpenseCount)
        assertEquals(0, impactA.reimbursementCount)
        assertTrue(impactA.hasSplitImpact)

        val cleanupA = SplitDeletion.planAccountDeletionCleanup(setOf(expId), listOf(split), listOf(payment))
        assertEquals(listOf(payId), cleanupA.deletePaymentIds)
        assertEquals(listOf(splitId), cleanupA.deleteSplitIds)

        // Deleting accB removes only the payment, keeping the split open!
        val impactB = SplitDeletion.accountDeletionImpact(setOf(reimbId), listOf(split), listOf(payment))
        assertEquals(0, impactB.splitExpenseCount)
        assertEquals(1, impactB.reimbursementCount)
        val cleanupB = SplitDeletion.planAccountDeletionCleanup(setOf(reimbId), listOf(split), listOf(payment))
        assertEquals(listOf(payId), cleanupB.deletePaymentIds)
        assertTrue(cleanupB.deleteSplitIds.isEmpty())
    }

    @Test
    fun inspectExpenseWithOffsetOnlyDoesNotRequireConfirmation() {
        val expId = UUID.randomUUID()
        val splitId = UUID.randomUUID()
        val payId = UUID.randomUUID()
        val pId = UUID.randomUUID()
        val split = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expId,
            participantsJson = SplitParticipantCodec.encode(listOf(SplitParticipantSnapshot(pId, "Marco", null, null, 0))),
            createdAt = now,
        )
        val offset = SplitPaymentSnapshot(
            id = payId,
            splitId = splitId,
            participantId = pId,
            kind = SplitLimits.PAYMENT_KIND_OFFSET,
            amount = BigDecimal("10.00"),
            transactionId = null,
            date = now,
            createdAt = now,
        )
        val expSnap = SplitTxSnapshot(expId, BigDecimal("40.00"), Amounts.TYPE_EXPENSE, now)
        val lookup = SplitDeletion.RowLookup(listOf(split), listOf(offset), setOf(expId))
        assertFalse(lookup.requiresConfirmation(expId))

        val plan = SplitDeletion.inspectTransactionDeletion(
            transactionId = expId,
            splits = listOf(split),
            payments = listOf(offset),
            transactions = listOf(SplitDeletion.TxInfo(expId, "Cena", null, expSnap)),
            personPlaceholder = { "Persona $it" },
            otherPaymentsLabel = "Altri incassi",
        )
        assertTrue(plan is SplitDeletion.TransactionDeletionPlan.SplitExpenseWithoutMoneyReimbursements)
    }
}
