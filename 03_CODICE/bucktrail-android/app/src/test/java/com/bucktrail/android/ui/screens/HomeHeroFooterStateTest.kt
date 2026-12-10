package com.bucktrail.android.ui.screens

import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.HomeProjection
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.SplitStatus
import com.bucktrail.android.domain.SplitTxSnapshot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

class HomeHeroFooterStateTest {

    @Test
    fun forecastOnWithPlannedAndCreditsShowsBoth() {
        val state = HomeHeroFooterState.make(
            plannedDelta = BigDecimal("-100.00"),
            expectedWithCredits = BigDecimal("926.66"),
            appliedCredits = BigDecimal("26.66"),
            openCreditsTotal = BigDecimal("26.66"),
        )
        assertTrue(state.hasFooter)
        assertEquals(0, BigDecimal("926.66").compareTo(state.expectedBalance))
        assertEquals(0, BigDecimal("26.66").compareTo(state.openCreditsTotal))
    }

    @Test
    fun forecastOffWithPlannedExcludesCreditsFromExpectedButKeepsBadge() {
        val state = HomeHeroFooterState.make(
            plannedDelta = BigDecimal("-100.00"),
            expectedWithCredits = BigDecimal("900.00"),
            appliedCredits = BigDecimal.ZERO,
            openCreditsTotal = BigDecimal("26.66"),
        )
        assertTrue(state.hasFooter)
        assertEquals(0, BigDecimal("900.00").compareTo(state.expectedBalance))
        assertEquals(0, BigDecimal("26.66").compareTo(state.openCreditsTotal))
    }

    @Test
    fun forecastOffWithoutPlannedOmitsRedundantExpectedBalance() {
        val state = HomeHeroFooterState.make(
            plannedDelta = BigDecimal.ZERO,
            expectedWithCredits = BigDecimal("1000.00"),
            appliedCredits = BigDecimal.ZERO,
            openCreditsTotal = BigDecimal("26.66"),
        )
        assertTrue(state.hasFooter)
        assertNull(state.expectedBalance)
        assertEquals(0, BigDecimal("26.66").compareTo(state.openCreditsTotal))
    }

    @Test
    fun forecastOnWithoutPlannedWithAppliedCreditsShowsExpectedAndBadge() {
        val state = HomeHeroFooterState.make(
            plannedDelta = BigDecimal.ZERO,
            expectedWithCredits = BigDecimal("1026.66"),
            appliedCredits = BigDecimal("26.66"),
            openCreditsTotal = BigDecimal("26.66"),
        )
        assertTrue(state.hasFooter)
        assertEquals(0, BigDecimal("1026.66").compareTo(state.expectedBalance))
        assertEquals(0, BigDecimal("26.66").compareTo(state.openCreditsTotal))
    }

    @Test
    fun zeroOpenCreditsHidesBadgeWithAndWithoutPlanned() {
        val withPlanned = HomeHeroFooterState.make(
            plannedDelta = BigDecimal("-50.00"),
            expectedWithCredits = BigDecimal("950.00"),
            appliedCredits = BigDecimal.ZERO,
            openCreditsTotal = BigDecimal.ZERO,
        )
        assertTrue(withPlanned.hasFooter)
        assertEquals(0, BigDecimal("950.00").compareTo(withPlanned.expectedBalance))
        assertNull(withPlanned.openCreditsTotal)

        val withoutPlanned = HomeHeroFooterState.make(
            plannedDelta = BigDecimal.ZERO,
            expectedWithCredits = BigDecimal("1000.00"),
            appliedCredits = BigDecimal.ZERO,
            openCreditsTotal = BigDecimal.ZERO,
        )
        assertFalse(withoutPlanned.hasFooter)
        assertNull(withoutPlanned.expectedBalance)
        assertNull(withoutPlanned.openCreditsTotal)
    }

    @Test
    fun splitIndexForecastOnOffAndSettled() {
        val zone = ZoneId.of("Europe/Rome")
        val day = LocalDate.of(2026, 12, 4)
        val instant = day.atTime(12, 0).atZone(zone).toInstant()
        val accountId = UUID.randomUUID()
        val expenseId = UUID.randomUUID()
        val splitId = UUID.randomUUID()
        val participantId = UUID.randomUUID()

        val expenseTx = SplitTxSnapshot(
            id = expenseId,
            amount = BigDecimal("80.00"),
            type = Amounts.TYPE_EXPENSE,
            date = instant,
            isDone = true,
            isTransfer = false,
            accountId = accountId,
        )
        val openSplit = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expenseId,
            mode = SplitLimits.MODE_CUSTOM,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(participantId, "Anna", BigDecimal("26.66"), order = 0)),
            ),
            createdAt = instant,
        )

        val openIndex = SplitIndex.build(listOf(openSplit), emptyList(), listOf(expenseTx), "EUR")
        val openTotal = openIndex.resultsBySplitId.values
            .filter { it.isValid && it.status == SplitStatus.OPEN && it.openCredit.signum() > 0 }
            .fold(BigDecimal.ZERO) { acc, r -> acc.add(r.openCredit) }
        assertEquals(0, BigDecimal("26.66").compareTo(openTotal))

        val forecastOn = HomeProjection.forecastWithCredits(
            baseExpected = BigDecimal("900.00"),
            splitIndex = openIndex,
            includedAccountIds = setOf(accountId),
            projectionDay = day,
            includeInForecast = true,
            zone = zone,
        )
        assertEquals(0, BigDecimal("26.66").compareTo(forecastOn.appliedCredits))
        assertEquals(0, BigDecimal("926.66").compareTo(forecastOn.totalExpected))

        val forecastOff = HomeProjection.forecastWithCredits(
            baseExpected = BigDecimal("900.00"),
            splitIndex = openIndex,
            includedAccountIds = setOf(accountId),
            projectionDay = day,
            includeInForecast = false,
            zone = zone,
        )
        assertEquals(0, BigDecimal.ZERO.compareTo(forecastOff.appliedCredits))
        assertEquals(0, BigDecimal("900.00").compareTo(forecastOff.totalExpected))

        val paymentTxId = UUID.randomUUID()
        val paymentTx = SplitTxSnapshot(
            id = paymentTxId,
            amount = BigDecimal("26.66"),
            type = Amounts.TYPE_INCOME,
            date = instant,
            isDone = true,
            isTransfer = false,
            accountId = accountId,
        )
        val payment = SplitPaymentSnapshot(
            id = UUID.randomUUID(),
            splitId = splitId,
            participantId = participantId,
            kind = SplitLimits.PAYMENT_KIND_MONEY,
            transactionId = paymentTxId,
            amount = BigDecimal("26.66"),
            date = instant,
            createdAt = instant,
        )
        val settledIndex = SplitIndex.build(listOf(openSplit), listOf(payment), listOf(expenseTx, paymentTx), "EUR")
        val settledTotal = settledIndex.resultsBySplitId.values
            .filter { it.isValid && it.status == SplitStatus.OPEN && it.openCredit.signum() > 0 }
            .fold(BigDecimal.ZERO) { acc, r -> acc.add(r.openCredit) }
        assertEquals(0, BigDecimal.ZERO.compareTo(settledTotal))
    }

    @Test
    fun sentieroCompareSoloSeCeQualcosaDaPrevedere() {
        val vuoto = HomeHeroFooterState.make(BigDecimal.ZERO, BigDecimal("500"), BigDecimal.ZERO, BigDecimal.ZERO)
        assertEquals(false, vuoto.showsTrail(hasFixedExpenses = false))
        assertEquals(true, vuoto.showsTrail(hasFixedExpenses = true)) // spesa fissa anche già pagata
        val pianificato = HomeHeroFooterState.make(BigDecimal("-40"), BigDecimal("460"), BigDecimal.ZERO, BigDecimal.ZERO)
        assertEquals(true, pianificato.showsTrail(hasFixedExpenses = false))
        val credito = HomeHeroFooterState.make(BigDecimal.ZERO, BigDecimal("500"), BigDecimal.ZERO, BigDecimal("20"))
        assertEquals(true, credito.showsTrail(hasFixedExpenses = false)) // da recuperare, anche con previsione crediti spenta
    }
}
