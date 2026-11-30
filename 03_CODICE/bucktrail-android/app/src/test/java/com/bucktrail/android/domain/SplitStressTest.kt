package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import kotlin.random.Random

/** S-80s — prova ai limiti (§14.4, casi 29, 34, 52; §13 input ostili). Parità con `SplitStressTests.swift`. */
class SplitStressTest {
    private val base: Instant = Instant.ofEpochSecond(1_780_000_000)
    private val zone = ZoneId.of("Europe/Rome")

    private data class Dataset(
        val splits: List<SplitSnapshot>,
        val payments: List<SplitPaymentSnapshot>,
        val transactions: List<SplitTxSnapshot>,
    )

    private fun makeDataset(seed: Int, splitCount: Int = 500, paymentCount: Int = 5000): Dataset {
        val rng = Random(seed)
        val splits = ArrayList<SplitSnapshot>()
        val payments = ArrayList<SplitPaymentSnapshot>()
        val txs = ArrayList<SplitTxSnapshot>()
        val people = HashMap<UUID, List<UUID>>()
        val accountId = UUID.randomUUID()
        val names = listOf("Marco", "  marco ", "Anna", "Ünïcødé 👩‍👩‍👧", "")
        for (i in 0 until splitCount) {
            val expenseId = UUID.randomUUID()
            val amount = BigDecimal(rng.nextInt(100, 500_001)).movePointLeft(2)
            txs += SplitTxSnapshot(expenseId, amount, Amounts.TYPE_EXPENSE, base.plusSeconds(i * 3600L), accountId = accountId)
            val n = rng.nextInt(1, 6)
            val custom = rng.nextBoolean()
            var budget = amount
            val ps = (0 until n).map { o ->
                val owed = if (custom) {
                    val share = budget.divide(BigDecimal(n - o + 1), 2, java.math.RoundingMode.DOWN)
                    budget -= share
                    share
                } else {
                    null
                }
                SplitParticipantSnapshot(UUID.randomUUID(), names[o % 5], owed, if (rng.nextInt(10) == 0) base else null, o)
            }
            val splitId = UUID.randomUUID()
            people[splitId] = ps.map { it.id }
            splits += SplitSnapshot(
                id = splitId,
                expenseTransactionId = expenseId,
                mode = if (custom) SplitLimits.MODE_CUSTOM else SplitLimits.MODE_EQUAL,
                includeMe = if (custom) true else rng.nextBoolean(),
                participantsJson = SplitParticipantCodec.encode(ps),
                archivedAt = if (rng.nextInt(20) == 0) base else null,
                createdAt = base.plusSeconds(i.toLong()),
            )
        }
        for (k in 0 until paymentCount) {
            val split = splits[rng.nextInt(splits.size)]
            val roll = rng.nextInt(10)
            val pid = when (roll) {
                0 -> null
                1 -> UUID.randomUUID()
                else -> people.getValue(split.id).random(rng)
            }
            val amount = BigDecimal(rng.nextInt(1, 20_001)).movePointLeft(2)
            val date = base.plusSeconds(rng.nextLong(0, 1_000_000))
            if (rng.nextInt(4) == 0) {
                payments += SplitPaymentSnapshot(UUID.randomUUID(), split.id, pid, SplitLimits.PAYMENT_KIND_OFFSET, amount, null, date, base.plusSeconds(k.toLong()))
            } else {
                val txId = UUID.randomUUID()
                txs += SplitTxSnapshot(txId, amount, Amounts.TYPE_INCOME, date, isDone = rng.nextInt(15) != 0, accountId = accountId)
                val p = SplitPaymentSnapshot(UUID.randomUUID(), split.id, pid, SplitLimits.PAYMENT_KIND_MONEY, amount, txId, date, base.plusSeconds(k.toLong()))
                payments += p
                if (rng.nextInt(50) == 0) payments += p
            }
        }
        return Dataset(splits, payments, txs)
    }

    @Test
    fun indexBuildWith500SplitsAnd5000PaymentsIsFast() {
        val ds = makeDataset(0x5805)
        SplitIndex.build(ds.splits, ds.payments, ds.transactions, scale = 2)
        val timings = (0 until 5).map {
            val start = System.nanoTime()
            val idx = SplitIndex.build(ds.splits, ds.payments, ds.transactions, scale = 2)
            assertEquals(500, idx.resultsBySplitId.size)
            (System.nanoTime() - start) / 1_000_000.0
        }.sorted()
        println("S-80s Android indexBuild 500/5000 median ms: ${timings[2]} $timings")
        assertTrue("mediana ${timings[2]} ms", timings[2] < 500)
    }

    @Test
    fun invariantsHoldOnLargeDataset() {
        val ds = makeDataset(0xC0FFEE)
        val idx = SplitIndex.build(ds.splits, ds.payments, ds.transactions, scale = 2)
        var valid = 0
        for (r in idx.resultsBySplitId.values.filter { it.isValid }) {
            valid++
            assertEquals(0, (r.totalOwed + r.userShare).compareTo(r.expenseAmount))
            assertTrue(r.userShare.signum() >= 0 && r.openCredit.signum() >= 0 && r.totalExcess.signum() >= 0)
            assertTrue(r.countedExpense.signum() >= 0 && r.countedExpense <= r.expenseAmount)
            for (p in r.participants) {
                assertTrue(p.received.signum() >= 0 && p.received <= p.owed && p.remaining.signum() >= 0)
            }
            val lhs = (r.expenseAmount - r.totalMoneyEffective) - (r.countedExpense - r.totalExcess)
            assertEquals(0, lhs.compareTo(r.openCredit + r.totalOffsetApplied))
        }
        assertTrue(valid > 400)
    }

    @Test
    fun shuffledAndDuplicatedRowsGiveSameIndex() {
        val ds = makeDataset(0xBEEF, 120, 1200)
        val reference = SplitIndex.build(ds.splits, ds.payments, ds.transactions, scale = 2)
        val rng = Random(42)
        repeat(5) {
            val idx = SplitIndex.build(
                (ds.splits + ds.splits).shuffled(rng),
                (ds.payments + ds.payments).shuffled(rng),
                ds.transactions.shuffled(rng),
                scale = 2,
            )
            assertEquals(reference.resultsBySplitId, idx.resultsBySplitId)
            assertEquals(reference.reimbursementOutcomeByTxId, idx.reimbursementOutcomeByTxId)
        }
    }

    @Test
    fun hostileParticipantsJsonNeverCrashes() {
        val id = UUID.randomUUID().toString()
        val cases = listOf(
            "", "null", "{}", "[",
            "[".repeat(10_000),
            "[" + "{\"id\":\"$id\",\"order\":1},".repeat(2000) + "{}]",
            "[{\"id\":\"$id\",\"order\":0,\"owed\":\"1e999999\"}]",
            "[{\"id\":\"$id\",\"order\":0,\"owed\":\"NaN\"}]",
            "[{\"id\":\"$id\",\"order\":0,\"owed\":-5}]",
            "[{\"id\":\"$id\",\"order\":0,\"owed\":\"1000000000.01\"}]",
            "[{\"id\":\"$id\",\"order\":99999999999999999999999}]",
            "[{\"id\":\"non-uuid\",\"order\":0}]",
            "[{\"id\":\"$id\",\"order\":0,\"settledAt\":\"ieri\"}]",
            "[{\"id\":\"$id\",\"order\":0,\"owed\":\"10\"},{\"id\":\"$id\",\"order\":1,\"owed\":\"10\"}]",
        )
        val expenseId = UUID.randomUUID()
        val tx = mapOf(expenseId to SplitTxSnapshot(expenseId, BigDecimal("100"), Amounts.TYPE_EXPENSE, base))
        for (json in cases) {
            val r = SplitMath.evaluate(
                SplitSnapshot(id = UUID.randomUUID(), expenseTransactionId = expenseId, mode = SplitLimits.MODE_CUSTOM, participantsJson = json),
                emptyList(),
                tx,
                scale = 2,
            )
            assertFalse("atteso non valido: ${json.take(80)}", r.isValid)
            assertEquals(0, r.countedExpense.compareTo(BigDecimal("100")))
        }
    }

    @Test
    fun reminderPlanIsCappedWithHundredsOfOpenCredits() {
        val ds = makeDataset(0xA1A1, 500, 0)
        val idx = SplitIndex.build(ds.splits, emptyList(), ds.transactions, scale = 2)
        val plan = SplitReminderPlanner.plan(
            index = idx,
            splitCreatedAt = ds.splits.associate { it.id to it.createdAt },
            expenses = ds.transactions.associate { it.id to SplitReminderExpenseInfo(it.id, "Spesa", it.date) },
            reminderDays = 7,
            hideAmounts = false,
            now = base,
            zone = zone,
            title = "t",
            bodyWithAmount = { n, a -> "$n $a" },
            bodyHidden = { it },
            money = { it.toPlainString() },
        )
        assertEquals(SplitReminderPlanner.MAX_SCHEDULED, plan.size)
        assertEquals(plan.map { it.fireDate }.sorted(), plan.map { it.fireDate })
    }
}
