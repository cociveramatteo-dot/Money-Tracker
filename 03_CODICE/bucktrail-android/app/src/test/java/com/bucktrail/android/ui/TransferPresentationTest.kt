package com.bucktrail.android.ui

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.data.toData
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.HomeProjection
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TransferPresentationTest {
    private val from = AccountEntity("from", "Intesa", "Conto Bancario", initialBalanceCents = 10_000)
    private val to = AccountEntity("to", "PayPal", "Conto Bancario", initialBalanceCents = 5_000, isExcludedFromTotal = true)
    private val today = LocalDate.of(2026, 12, 4)
    private val zone = ZoneId.of("UTC")
    private val date = today.atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
    private val input = TransactionOps.TransferInput(from.id, from.name, to.id, to.name, 2500, date, false, "")

    @Test
    fun oneRowRetainsRouteAndOptionalTitleForLegacyAndNewTransfers() {
        val (debit, incoming) = TransactionOps.newTransfer(input, groupId = "GROUP")
        val credit = incoming.copy(date = date + 3600000, transferGroupId = "group")
        val legacy = TransferPresentation.Index(listOf(credit, debit), zone)
        assertEquals(listOf(debit), legacy.oneRowPerTransfer(listOf(credit, debit)))
        assertEquals(listOf(debit), legacy.oneRowPerTransfer(listOf(credit)))
        assertNull(legacy.presentationFor(debit)?.customTitle)
        assertEquals("Intesa → PayPal", legacy.presentationFor(credit)?.route(mapOf(from.id to from, to.id to to)))
        val named = listOf(debit.copy(name = "Fondo viaggio"), credit.copy(name = "Fondo viaggio"))
        assertEquals("Fondo viaggio", TransferPresentation.Index(named, zone).presentationFor(named[1])?.customTitle)

        val mismatched = listOf(debit, credit.copy(amountCents = 2000))
        assertEquals(mismatched, TransferPresentation.Index(mismatched, zone).oneRowPerTransfer(mismatched))
    }

    @Test
    fun plannedTransferDoesNotMoveForecastEvenWithDestinationOutsideTotal() {
        val accounts = listOf(from.toData(), to.toData())
        val rows = TransactionOps.newTransfer(input)
        val pending = rows.map { it.toData() }
        assertEquals(0, BigDecimal("100").compareTo(HomeProjection.make(accounts, pending, today, zone).trail.expectedBalance))
        assertEquals(0, BigDecimal("50").compareTo(Balance.expectedInMonth(accounts[1], pending, today, zone)))
        val done = rows.map { it.copy(isDone = true).toData() }
        assertEquals(0, BigDecimal("75").compareTo(Balance.current(accounts[0], done)))
        assertEquals(0, BigDecimal("75").compareTo(Balance.current(accounts[1], done)))
    }
}
