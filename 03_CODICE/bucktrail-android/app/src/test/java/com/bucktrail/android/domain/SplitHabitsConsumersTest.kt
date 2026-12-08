package com.bucktrail.android.domain

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.DemoData
import com.bucktrail.android.data.PrefsState
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toData
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.ui.WhatIfScenario
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Test
import java.math.BigDecimal
import java.math.MathContext
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID

class SplitHabitsConsumersTest {
    private val zone = ZoneId.of("Europe/Rome")

    @Test
    fun habitsWithoutSplitsMatchTheExistingDetector() {
        val transactions = repeatedExpenses()
        assertEquals(
            RecurringSeriesDetector.detect(transactions, zone),
            SplitConsumers.habits(transactions, zone, SplitIndex.EMPTY),
        )
    }

    @Test
    fun habitsApplySplitAmountsAndExcludePureReimbursements() {
        val expenses = repeatedExpenses()
        val expense = expenses.last()
        val reimbursement = transaction(
            id = "00000000-0000-0000-0000-000000000004",
            name = expense.name,
            amount = "20",
            type = Amounts.TYPE_INCOME,
            date = "2026-11-20",
        )
        val index = splitIndex(expense, BigDecimal("20"), reimbursement)

        val habit = SplitConsumers.habits(expenses + reimbursement, zone, index).single()

        assertEquals(3, habit.count)
        assertEquals(0, BigDecimal("260").compareTo(habit.totalAmount))
        assertEquals(0, BigDecimal("260").divide(BigDecimal(3), MathContext.DECIMAL128).compareTo(habit.average))
        assertEquals(0, BigDecimal("60").compareTo(habit.lastAmount))
        assertEquals(true, habit.isVariableAmount)
    }

    @Test
    fun demoHabitsWithoutSplitsMatchTheI5LegacyValues() {
        val demo = DemoData.build(Instant.parse("2026-11-23T10:30:00Z"), zone, { it })
        val transactions = demo.transactions.map { it.toData() }

        assertEquals(
            RecurringSeriesDetector.detect(transactions, zone),
            SplitConsumers.habits(transactions, zone, SplitIndex.EMPTY),
        )
    }

    @Test
    fun fixedTotalsUseTheSplitExpenseAmount() {
        val expense = transaction(
            id = "00000000-0000-0000-0000-000000000011",
            name = "Affitto condiviso",
            amount = "80",
            date = "2026-11-20",
            isFixed = true,
        )
        val income = transaction(
            id = "00000000-0000-0000-0000-000000000012",
            name = "Stipendio",
            amount = "1000",
            type = Amounts.TYPE_INCOME,
            date = "2026-11-20",
            isFixed = true,
        )
        val index = splitIndex(expense, BigDecimal("30"))

        val totals = Statistics.fixedTotals(
            listOf(expense, income),
            YearMonth.of(2026, 11),
            zone,
            index,
        )

        assertEquals(0, BigDecimal("50").compareTo(totals.expenses))
        assertEquals(0, BigDecimal("1000").compareTo(totals.income))
    }

    @Test
    fun seriesDetailAndForecastRespectSplitsIncludeInForecastFalse() {
        val accountId = "00000000-0000-0000-0000-000000000100"
        val expenses = repeatedExpenses()
        val latest = expenses.last()
        // Spesa divisa con credito aperto (30 dovuti, 10 rimborsati -> 20 aperti)
        val reimbursement = transaction(
            id = "00000000-0000-0000-0000-000000000005",
            name = latest.name,
            amount = "10",
            type = Amounts.TYPE_INCOME,
            date = "2026-11-22",
        )
        val splitId = UUID.nameUUIDFromBytes("split:open:${latest.id}".toByteArray())
        val participantId = UUID.nameUUIDFromBytes("participant:open:${latest.id}".toByteArray())
        val split = SplitSnapshot(
            id = splitId,
            expenseTransactionId = UUID.fromString(latest.id),
            mode = SplitLimits.MODE_CUSTOM,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(participantId, "Marco", BigDecimal("30"), order = 0)),
            ),
        )
        val payment = SplitPaymentSnapshot(
            id = UUID.nameUUIDFromBytes("payment:open:${reimbursement.id}".toByteArray()),
            splitId = splitId,
            participantId = participantId,
            amount = BigDecimal("10"),
            transactionId = UUID.fromString(reimbursement.id),
            date = reimbursement.date,
        )
        val allTxs = expenses + reimbursement
        val index = SplitIndex.build(listOf(split), listOf(payment), allTxs.mapNotNull { it.toSplitTxSnapshot() }, scale = 2)

        val prefs = PrefsState(splitsIncludeInForecast = false)
        assertFalse(prefs.splitsIncludeInForecast)

        // Dettaglio serie (stessa risoluzione di RecurringSeriesDetailSheet): usa sempre statsAmount ed esclude il rimborso puro.
        val rawSeries = RecurringSeriesDetector.detect(expenses, zone).single()
        val detailSeries = SplitConsumers.habits(allTxs, zone, index).firstOrNull { it.id == rawSeries.id }
        assertNotNull(detailSeries)
        assertEquals(3, detailSeries!!.count)
        assertEquals(0, BigDecimal("250").compareTo(detailSeries.totalAmount)) // 100 + 100 + (80 - 30)
        assertEquals(0, BigDecimal("50").compareTo(detailSeries.lastAmount))

        // Previsione Home e WhatIf con splits.includeInForecast = false: i 20 € di credito aperto NON entrano nella previsione.
        val accountData = AccountData(accountId, "Conto", AccountType.Checking.raw, BigDecimal("1000"))
        val today = LocalDate.of(2026, 11, 25)
        val projectionOff = HomeProjection.make(listOf(accountData), allTxs, today, zone, index, includeInForecast = prefs.splitsIncludeInForecast)
        val projectionOn = HomeProjection.make(listOf(accountData), allTxs, today, zone, index, includeInForecast = true)
        assertEquals(0, BigDecimal.ZERO.compareTo(projectionOff.appliedCredits))
        assertEquals(0, projectionOff.trail.expectedBalance.compareTo(projectionOff.expectedWithCredits))
        assertEquals(0, BigDecimal("20").compareTo(projectionOn.appliedCredits))

        val accountEntity = AccountEntity(id = accountId, name = "Conto", type = AccountType.Checking.raw, initialBalanceCents = 100_000)
        val txEntities = allTxs.map {
            TransactionEntity(
                id = it.id,
                accountId = it.accountId,
                name = it.name,
                amountCents = it.amount.movePointRight(2).longValueExact(),
                type = it.type,
                category = it.category,
                date = it.date.toEpochMilli(),
            )
        }
        val balances = mapOf(accountId to Balance.current(accountData, allTxs))
        val baselinesOff = WhatIfScenario.baselines(listOf(accountEntity), txEntities, projectionOff, balances, today, zone, index, includeInForecast = false)
        val baselinesOn = WhatIfScenario.baselines(listOf(accountEntity), txEntities, projectionOn, balances, today, zone, index, includeInForecast = true)
        assertEquals(0, projectionOff.trail.expectedBalance.compareTo(baselinesOff.first().endOfMonth))
        assertEquals(0, projectionOn.expectedWithCredits.compareTo(baselinesOn.first().endOfMonth))
    }

    @Test
    fun habitsBreakEqualTotalTiesDeterministicallyById() {
        val zeta = listOf(
            transaction("00000000-0000-0000-0000-000000000021", "Zeta Club", "30", date = "2026-09-10"),
            transaction("00000000-0000-0000-0000-000000000022", "Zeta Club", "30", date = "2026-10-10"),
            transaction("00000000-0000-0000-0000-000000000023", "Zeta Club", "30", date = "2026-11-10"),
        )
        val alfa = listOf(
            transaction("00000000-0000-0000-0000-000000000031", "Alfa Gym", "30", date = "2026-09-10"),
            transaction("00000000-0000-0000-0000-000000000032", "Alfa Gym", "30", date = "2026-10-10"),
            transaction("00000000-0000-0000-0000-000000000033", "Alfa Gym", "30", date = "2026-11-10"),
        )

        val emptyForward = SplitConsumers.habits(zeta + alfa, zone, SplitIndex.EMPTY)
        val emptyReversed = SplitConsumers.habits(alfa + zeta, zone, SplitIndex.EMPTY)
        assertEquals(listOf("alfa gym|Casa|Uscita", "zeta club|Casa|Uscita"), emptyForward.map { it.id })
        assertEquals(emptyForward.map { it.id }, emptyReversed.map { it.id })

        val beta = listOf(
            transaction("00000000-0000-0000-0000-000000000041", "Beta Cena", "40", date = "2026-09-10"),
            transaction("00000000-0000-0000-0000-000000000042", "Beta Cena", "40", date = "2026-10-10"),
            transaction("00000000-0000-0000-0000-000000000043", "Beta Cena", "40", date = "2026-11-10"),
        )
        val gamma = listOf(
            transaction("00000000-0000-0000-0000-000000000051", "Gamma Pranzo", "20", date = "2026-09-10"),
            transaction("00000000-0000-0000-0000-000000000052", "Gamma Pranzo", "20", date = "2026-10-10"),
            transaction("00000000-0000-0000-0000-000000000053", "Gamma Pranzo", "20", date = "2026-11-10"),
        )
        val betaSplits = beta.map { tx ->
            val pid = UUID.nameUUIDFromBytes("p:${tx.id}".toByteArray())
            SplitSnapshot(
                id = UUID.nameUUIDFromBytes("s:${tx.id}".toByteArray()),
                expenseTransactionId = UUID.fromString(tx.id),
                mode = SplitLimits.MODE_EQUAL,
                includeMe = true,
                participantsJson = SplitParticipantCodec.encode(
                    listOf(SplitParticipantSnapshot(pid, "Marco", null, null, 0)),
                ),
            )
        }
        val splitIndex = SplitIndex.build(betaSplits, emptyList(), (gamma + beta).mapNotNull { it.toSplitTxSnapshot() }, scale = 2)
        val splitOrder1 = SplitConsumers.habits(gamma + beta, zone, splitIndex)
        val splitOrder2 = SplitConsumers.habits(beta + gamma, zone, splitIndex)
        assertEquals(listOf("beta cena|Casa|Uscita", "gamma pranzo|Casa|Uscita"), splitOrder1.map { it.id })
        assertEquals(splitOrder1.map { it.id }, splitOrder2.map { it.id })
        assertEquals(0, BigDecimal("60").compareTo(splitOrder1[0].totalAmount))
        assertEquals(0, BigDecimal("60").compareTo(splitOrder1[1].totalAmount))
    }

    private fun repeatedExpenses(): List<TransactionData> = listOf(
        transaction("00000000-0000-0000-0000-000000000001", "Caffè", "100", date = "2026-09-20"),
        transaction("00000000-0000-0000-0000-000000000002", "Caffè", "100", date = "2026-10-20"),
        transaction("00000000-0000-0000-0000-000000000003", "Caffè", "80", date = "2026-11-20"),
    )

    private fun transaction(
        id: String,
        name: String,
        amount: String,
        type: String = Amounts.TYPE_EXPENSE,
        date: String,
        isFixed: Boolean = false,
    ) = TransactionData(
        id = id,
        accountId = "00000000-0000-0000-0000-000000000100",
        name = name,
        amount = BigDecimal(amount),
        type = type,
        category = "Casa",
        date = Instant.parse("${date}T12:00:00Z"),
        isFixed = isFixed,
    )

    private fun splitIndex(
        expense: TransactionData,
        owed: BigDecimal,
        reimbursement: TransactionData? = null,
    ): SplitIndex {
        val expenseId = UUID.fromString(expense.id)
        val splitId = UUID.nameUUIDFromBytes("split:${expense.id}".toByteArray())
        val participantId = UUID.nameUUIDFromBytes("participant:${expense.id}".toByteArray())
        val split = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expenseId,
            mode = SplitLimits.MODE_CUSTOM,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(participantId, "Marco", owed, order = 0)),
            ),
        )
        val payments = reimbursement?.let {
            listOf(
                SplitPaymentSnapshot(
                    id = UUID.nameUUIDFromBytes("payment:${it.id}".toByteArray()),
                    splitId = splitId,
                    participantId = participantId,
                    amount = owed,
                    transactionId = UUID.fromString(it.id),
                    date = it.date,
                ),
            )
        }.orEmpty()
        val transactions = (listOf(expense) + listOfNotNull(reimbursement)).mapNotNull { it.toSplitTxSnapshot() }
        return SplitIndex.build(listOf(split), payments, transactions, scale = 2)
    }
}
