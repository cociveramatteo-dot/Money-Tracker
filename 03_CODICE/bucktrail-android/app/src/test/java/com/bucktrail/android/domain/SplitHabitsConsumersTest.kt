package com.bucktrail.android.domain

import com.bucktrail.android.data.DemoData
import com.bucktrail.android.data.toData
import com.bucktrail.android.data.toSplitTxSnapshot
import org.junit.Assert.assertEquals
import org.junit.Test
import java.math.BigDecimal
import java.math.MathContext
import java.time.Instant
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
