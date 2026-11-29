package com.bucktrail.android.domain

import com.bucktrail.android.data.DemoData
import com.bucktrail.android.data.PrefsState
import com.bucktrail.android.data.toData
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.ui.MovementSectionTotals
import com.bucktrail.android.ui.WhatIfScenario
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID

class SplitConsumersTest {
    private val zone = ZoneId.of("Europe/Rome")
    private val november = YearMonth.of(2026, 11)

    @Test
    fun demoWithNoSplitsMatchesLegacyConsumerValues() {
        val demo = DemoData.build(Instant.parse("2026-11-23T10:30:00Z"), zone, { it })
        val transactions = demo.transactions.map { it.toData() }
        val index = SplitIndex.EMPTY
        val previousByMonth = HashMap<YearMonth, Statistics.Totals>()
        for (tx in transactions) {
            if (!tx.isDone || tx.isTransfer) continue
            val month = YearMonth.from(tx.date.atZone(zone))
            val current = previousByMonth[month] ?: Statistics.Totals(BigDecimal.ZERO, BigDecimal.ZERO)
            previousByMonth[month] = if (tx.type == Amounts.TYPE_EXPENSE) {
                current.copy(expenses = current.expenses.add(tx.amount))
            } else {
                current.copy(income = current.income.add(tx.amount))
            }
        }
        assertEquals(previousByMonth, Statistics.byMonth(transactions, zone, index))

        for (budget in demo.budgets.map { it.toData() }) {
            val cats = Budgeting.categorySet(budget.category)
            val previousSpent = transactions.filter {
                it.isDone && it.type == Amounts.TYPE_EXPENSE && !it.isTransfer &&
                    YearMonth.from(it.date.atZone(zone)) == YearMonth.of(budget.year, budget.month) &&
                    (cats.isEmpty() || it.category in cats) &&
                    (budget.accountId == null || it.accountId == budget.accountId)
            }.fold(BigDecimal.ZERO) { total, tx -> total.add(tx.amount) }
            assertEquals(0, previousSpent.compareTo(Budgeting.spent(budget, YearMonth.of(budget.year, budget.month), transactions, zone, index)))
        }

        val previousMovementExpenses = demo.transactions.filter { !it.isTransfer && it.type == Amounts.TYPE_EXPENSE }
            .fold(BigDecimal.ZERO) { total, tx -> total.add(Amounts.fromCents(tx.amountCents)) }
        val previousMovementIncome = demo.transactions.filter { !it.isTransfer && it.type == Amounts.TYPE_INCOME }
            .fold(BigDecimal.ZERO) { total, tx -> total.add(Amounts.fromCents(tx.amountCents)) }
        val movementTotals = MovementSectionTotals.compute(demo.transactions, emptyList(), index)
        assertEquals(0, previousMovementExpenses.compareTo(movementTotals.expenses))
        assertEquals(0, previousMovementIncome.compareTo(movementTotals.income))

        val accounts = demo.accounts.map { it.toData() }
        val previousProjection = HomeProjection.make(accounts, transactions, LocalDate.of(2026, 11, 23), zone)
        val splitProjection = HomeProjection.make(accounts, transactions, LocalDate.of(2026, 11, 23), zone, index)
        assertEquals(previousProjection.total, splitProjection.total)
        assertEquals(previousProjection.trail, splitProjection.trail)
        assertEquals(previousProjection.plannedByAccount, splitProjection.plannedByAccount)
        assertEquals(0, previousProjection.expectedWithCredits.compareTo(previousProjection.trail.expectedBalance))

        val baselines = WhatIfScenario.baselines(
            demo.accounts,
            demo.transactions,
            splitProjection,
            Balance.included(accounts).associate { it.id to Balance.current(it, transactions) },
            LocalDate.of(2026, 11, 23),
            zone,
            index,
        )
        assertEquals(0, baselines.first().endOfMonth.compareTo(previousProjection.trail.expectedBalance))
    }

    @Test
    fun splitStatisticsBudgetsMovementTotalsAndForecastUseExactAmounts() {
        val accountId = UUID.randomUUID()
        val expenseId = UUID.randomUUID()
        val refundId = UUID.randomUUID()
        val splitId = UUID.randomUUID()
        val participantId = UUID.randomUUID()
        val expenseDate = Instant.parse("2026-11-20T11:00:00Z")
        val refundDate = Instant.parse("2026-12-03T11:00:00Z")
        val expense = TransactionData(
            expenseId.toString(), accountId.toString(), "Cena", BigDecimal("80.00"), Amounts.TYPE_EXPENSE,
            "Cibo", date = expenseDate,
        )
        val refund = TransactionData(
            refundId.toString(), accountId.toString(), "Rimborso", BigDecimal("10.00"), Amounts.TYPE_INCOME,
            "Cibo", date = refundDate,
        )
        val split = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expenseId,
            mode = SplitLimits.MODE_CUSTOM,
            includeMe = true,
            participantsJson = SplitParticipantCodec.encode(
                listOf(SplitParticipantSnapshot(participantId, "Marco", BigDecimal("30.00"), order = 0)),
            ),
        )
        val payment = SplitPaymentSnapshot(
            id = UUID.randomUUID(),
            splitId = splitId,
            participantId = participantId,
            amount = BigDecimal("10.00"),
            transactionId = refundId,
            date = refundDate,
        )
        val transactions = listOf(expense, refund)
        val index = SplitIndex.build(
            listOf(split),
            listOf(payment),
            transactions.mapNotNull { it.toSplitTxSnapshot() },
            scale = 2,
        )

        val byMonth = Statistics.byMonth(transactions, zone, index)
        assertEquals(0, BigDecimal("50.00").compareTo(Statistics.totalsOf(november, byMonth).expenses))
        assertEquals(0, BigDecimal.ZERO.compareTo(Statistics.totalsOf(YearMonth.of(2026, 12), byMonth).income))
        assertEquals(0, BigDecimal("50.00").compareTo(Statistics.categories(transactions, november, zone, index).single().amount))

        val budget = Budgeting.BudgetData("budget", null, "Cibo", BigDecimal("60.00"), 11, 2026)
        assertEquals(0, BigDecimal("50.00").compareTo(Budgeting.spent(budget, november, transactions, zone, index)))
        assertTrue(NotificationRules.budgetAlerts(listOf(budget), transactions, november, zone, index).isNotEmpty())

        val movementTotals = MovementSectionTotals.compute(
            listOf(
                com.bucktrail.android.data.TransactionEntity(
                    id = expense.id, accountId = accountId.toString(), name = expense.name, amountCents = 8_000,
                    type = Amounts.TYPE_EXPENSE, category = "Cibo", date = expenseDate.toEpochMilli(),
                ),
                com.bucktrail.android.data.TransactionEntity(
                    id = refund.id, accountId = accountId.toString(), name = refund.name, amountCents = 1_000,
                    type = Amounts.TYPE_INCOME, category = "Cibo", date = refundDate.toEpochMilli(),
                ),
            ),
            emptyList(),
            index,
        )
        assertEquals(0, BigDecimal("50.00").compareTo(movementTotals.expenses))
        assertEquals(0, BigDecimal.ZERO.compareTo(movementTotals.income))

        val account = AccountData(accountId.toString(), "Conto", AccountType.Checking.raw, BigDecimal("1000.00"))
        val projectionWithoutCredits = HomeProjection.make(listOf(account), transactions, LocalDate.of(2026, 11, 23), zone)
        val projectionWithCredits = HomeProjection.make(listOf(account), transactions, LocalDate.of(2026, 11, 23), zone, index)
        assertEquals(0, BigDecimal("20.00").compareTo(projectionWithCredits.appliedCredits))
        assertEquals(
            0,
            projectionWithoutCredits.trail.expectedBalance.add(BigDecimal("20.00"))
                .compareTo(projectionWithCredits.expectedWithCredits),
        )
        assertEquals(
            0,
            projectionWithoutCredits.trail.expectedBalance.compareTo(
                HomeProjection.make(listOf(account), transactions, LocalDate.of(2026, 11, 23), zone, index, false).expectedWithCredits,
            ),
        )
        assertTrue(PrefsState().splitsIncludeInForecast)
    }
}
