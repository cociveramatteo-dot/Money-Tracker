package com.bucktrail.android.banknotif

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BankTransferDraftTest {
    private val reference = BankTransferDraft.signals("Bonifico. TRN: AB12345678977").second
    private val debit = "a0000000-0000-4000-8000-000000000001"
    private val credit = "b0000000-0000-4000-8000-000000000001"

    private fun draft(id: String, direction: String, account: String) = BankDraftItem(
        id = id, status = BankDraftStatus.PENDING, channel = "iosNotification", sourceId = id,
        sourceLabel = id, direction = direction, kind = if (direction == "out") "transferOut" else "transferIn",
        amountCents = 2500, currency = "EUR", displayName = "Bonifico", suggestedAccountId = account,
        eventAtEpochSeconds = 1_796_047_500, createdAtEpochSeconds = 1_796_047_500,
        transferReferenceHash = reference,
    )

    @Test
    fun reciprocalNoticesResolveToTheSameTransferButDifferentRoutesDoNot() {
        val out = draft("out", "out", debit)
        val incoming = draft("in", "in", credit).copy(eventAtEpochSeconds = out.eventAtEpochSeconds + 600)
        assertEquals(out, BankTransferDraft.counterpart(incoming, listOf(out, incoming)))
        val transfer = BankTransferDraft.groupId(out, debit, credit)
        assertEquals(transfer, BankTransferDraft.groupId(incoming, debit.uppercase(), credit.uppercase()))
        assertNotEquals(transfer, BankTransferDraft.groupId(incoming, credit, debit))
        assertEquals(transfer, BankTransferDraft.groupId(incoming.copy(amountCents = null), debit, credit))
        assertEquals(transfer, BankTransferDraft.groupId(incoming.copy(currency = "USD"), debit, credit))
        assertEquals(incoming.id, BankTransferDraft.groupId(incoming.copy(transferReferenceHash = null), debit, credit))
        assertNotEquals(BankTransferDraft.legId(transfer, false), BankTransferDraft.legId(transfer, true))
        assertNull(BankTransferDraft.counterpart(incoming, listOf(out, out.copy(id = "other"))))
        assertNull(BankTransferDraft.counterpart(incoming, listOf(out.copy(suggestedAccountId = credit))))
        assertNull(BankTransferDraft.counterpart(incoming, listOf(out.copy(transferReferenceHash = null))))
        val withoutDirection = out.copy(direction = "unknown")
        assertNull(BankTransferDraft.counterpart(incoming, listOf(withoutDirection)))
        assertEquals(listOf(withoutDirection), BankTransferDraft.relatedNotices(incoming, listOf(withoutDirection)))
        assertEquals(listOf(out), BankTransferDraft.relatedNotices(incoming.copy(direction = "out"), listOf(out)))
    }

    @Test
    fun onlyAUniqueQualifiedReferenceMayLinkNotices() {
        assertEquals(true, BankTransferDraft.signals("Giroconto verso risparmi").first)
        assertNull(BankTransferDraft.signals("ID operazione ABC12345678").second)
        assertNull(BankTransferDraft.signals("TRN AB12345678977; TRN CD12345678977").second)
        assertNull(BankTransferDraft.signals("TRN 11111111111").second)
    }
    @Test
    fun transferReferenceNeverComesFromTheNarration() {
        for (marker in listOf("Causale: ", "Causale ", "Memo: ", "Payment purpose: ")) {
            val text = "Bonifico inviato 25,00 EUR. ${marker}TRN AB12345678977"
            assertNull(BankTransferDraft.signals(text).second)
            assertEquals(
                reference,
                BankTransferDraft.signals("Bonifico inviato 25,00 EUR. ${marker}ABC; TRN AB12345678977").second,
            )
        }
    }

    @Test
    fun recordedAmountIsReadOnlyOnlyWhenItMatchesTheNoticeInTheCurrentCurrency() {
        val notice = draft("out", "out", debit)
        assertTrue(BankTransferDraft.hasCompatibleRecordedAmount(notice, 2500, "eur"))
        assertFalse(BankTransferDraft.hasCompatibleRecordedAmount(notice, 2501, "EUR"))
        assertFalse(BankTransferDraft.hasCompatibleRecordedAmount(notice.copy(amountCents = null), 2500, "EUR"))
        assertFalse(BankTransferDraft.hasCompatibleRecordedAmount(notice.copy(currency = "USD"), 2500, "EUR"))
    }
}
