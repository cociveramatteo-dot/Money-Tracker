package com.bucktrail.android.domain

import java.math.BigDecimal
import java.text.Normalizer
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale
import java.util.UUID

/** Riepilogo puro per persona dei crediti aperti (§6.6, casi 30–31). */
data class SplitPersonCreditItem(
    val splitId: UUID,
    val expenseTransactionId: UUID,
    val participantId: UUID,
    val participantOrder: Int,
    val remaining: BigDecimal,
)

data class SplitPersonSummary(
    /** Chiave univoca stabile: `"named:<norm>"` per nomi raggruppati, `"unnamed:<splitId>:<participantId>"` per senza nome. */
    val id: String,
    /** Nome mostrato (`""` se senza nome → la UI calcola «Persona N»). */
    val displayName: String,
    val isNamed: Boolean,
    val totalRemaining: BigDecimal,
    val items: List<SplitPersonCreditItem>,
)

/**
 * Punto unico per tutti i consumatori di spese divise (§4.5–§4.6, §8, caso 51, caso 52).
 * Traduzione 1:1 di `MoneyTracker/Splits/SplitIndex.swift` (zero Room, BigDecimal ovunque).
 */
class SplitIndex private constructor(
    val resultsBySplitId: Map<UUID, SplitResult>,
    val primarySplitIdByExpenseId: Map<UUID, UUID>,
    val allSplitIdsByExpenseId: Map<UUID, List<UUID>>,
    val reimbursementOutcomeByTxId: Map<UUID, SplitPaymentOutcome>,
    private val expensesById: Map<UUID, SplitTxSnapshot>,
) {
    // MARK: - Consumer API (§8)

    /**
     * Importo che conta in statistiche, budget e totali Movimenti/Fisse (§4.5, §8, Q1):
     * - uscita divisa valida → `S` (`countedExpense`);
     * - rimborso valido di uno split valido → `excess` (0 se nessuna eccedenza);
     * - tutto il resto (movimenti normali, split non validi/orfani) → `tx.amount`.
     */
    fun statsAmount(tx: SplitTxSnapshot): BigDecimal =
        statsAmount(tx.id, tx.amount)

    fun statsAmount(transactionId: UUID, originalAmount: BigDecimal): BigDecimal {
        val splitId = primarySplitIdByExpenseId[transactionId]
        if (splitId != null) {
            val result = resultsBySplitId[splitId]
            if (result != null && result.isValid) return result.countedExpense
        }
        val outcome = reimbursementOutcomeByTxId[transactionId]
        if (outcome != null) return outcome.excess
        return originalAmount
    }

    fun statsAmount(transactionId: String, originalAmount: BigDecimal): BigDecimal {
        val id = runCatching { UUID.fromString(transactionId) }.getOrNull() ?: return originalAmount
        return statsAmount(id, originalAmount)
    }

    fun isSplitExpense(transactionId: UUID): Boolean =
        primarySplitIdByExpenseId.containsKey(transactionId)

    fun isSplitExpense(transactionId: String): Boolean =
        runCatching { UUID.fromString(transactionId) }.getOrNull()?.let(::isSplitExpense) ?: false

    fun splitResultForExpense(transactionId: UUID): SplitResult? =
        primarySplitIdByExpenseId[transactionId]?.let { resultsBySplitId[it] }

    fun hasDuplicateSplits(expenseId: UUID): Boolean =
        (allSplitIdsByExpenseId[expenseId]?.size ?: 0) > 1

    fun isReimbursement(transactionId: UUID): Boolean =
        reimbursementOutcomeByTxId.containsKey(transactionId)

    fun reimbursementOutcome(transactionId: UUID): SplitPaymentOutcome? =
        reimbursementOutcomeByTxId[transactionId]

    fun result(splitId: UUID): SplitResult? =
        resultsBySplitId[splitId]

    /**
     * Crediti aperti inclusi nella previsione («a conti fatti», §4.6, A8, caso 22, caso 25):
     * somma `C` degli split validi, Aperti, il cui conto spesa è in `includedAccountIds`
     * e la cui spesa conta nella previsione del mese (`isDone` oppure pianificata nel mese di `projectionDay`).
     */
    fun openCredits(
        includedAccountIds: Set<UUID>,
        projectionDay: LocalDate,
        zone: ZoneId = ZoneId.systemDefault(),
    ): BigDecimal {
        val targetMonth = YearMonth.from(projectionDay)
        var total = BigDecimal.ZERO
        for (result in resultsBySplitId.values) {
            if (!result.isValid || result.status != SplitStatus.OPEN || result.openCredit.signum() <= 0) continue
            val expense = expensesById[result.expenseTransactionId] ?: continue
            val accountId = expense.accountId ?: continue
            if (accountId !in includedAccountIds) continue
            val countsInMonth = expense.isDone || YearMonth.from(expense.date.atZone(zone)) == targetMonth
            if (countsInMonth) {
                total = total.add(result.openCredit)
            }
        }
        return total
    }

    /**
     * Riepilogo per persona dei crediti aperti (§6.6, casi 30–31):
     * raggruppa per nome normalizzato (spazi/maiuscole/accenti ignorati); senza nome resta per spesa.
     */
    fun personSummaries(): List<SplitPersonSummary> {
        val namedDisplayByKey = LinkedHashMap<String, String>()
        val namedItemsByKey = LinkedHashMap<String, MutableList<SplitPersonCreditItem>>()
        val unnamedSummaries = ArrayList<SplitPersonSummary>()

        val openResults = resultsBySplitId.values
            .filter { it.isValid && it.status == SplitStatus.OPEN }
            .sortedWith(
                Comparator { lhs, rhs ->
                    val d1 = expensesById[lhs.expenseTransactionId]?.date ?: Instant.EPOCH
                    val d2 = expensesById[rhs.expenseTransactionId]?.date ?: Instant.EPOCH
                    val cmpDate = d2.compareTo(d1) // più recente prima
                    if (cmpDate != 0) cmpDate else lhs.splitId.toString().compareTo(rhs.splitId.toString())
                },
            )

        for (result in openResults) {
            for (p in result.participants) {
                if (p.remaining.signum() <= 0) continue
                val item = SplitPersonCreditItem(
                    splitId = result.splitId,
                    expenseTransactionId = result.expenseTransactionId,
                    participantId = p.id,
                    participantOrder = p.order,
                    remaining = p.remaining,
                )
                val trimmed = p.name.trim()
                if (trimmed.isEmpty()) {
                    unnamedSummaries.add(
                        SplitPersonSummary(
                            id = "unnamed:${result.splitId}:${p.id}",
                            displayName = "",
                            isNamed = false,
                            totalRemaining = p.remaining,
                            items = listOf(item),
                        ),
                    )
                } else {
                    val norm = normalizePersonName(trimmed)
                    if (!namedDisplayByKey.containsKey(norm)) {
                        namedDisplayByKey[norm] = trimmed
                    }
                    namedItemsByKey.getOrPut(norm) { ArrayList() }.add(item)
                }
            }
        }

        val namedSummaries = namedItemsByKey.map { (key, items) ->
            var total = BigDecimal.ZERO
            for (item in items) total = total.add(item.remaining)
            SplitPersonSummary(
                id = "named:$key",
                displayName = namedDisplayByKey[key] ?: key,
                isNamed = true,
                totalRemaining = total,
                items = items,
            )
        }.sortedWith(
            Comparator { lhs, rhs ->
                val cmpAmt = rhs.totalRemaining.compareTo(lhs.totalRemaining)
                if (cmpAmt != 0) cmpAmt else lhs.id.compareTo(rhs.id)
            },
        )

        return namedSummaries + unnamedSummaries
    }

    val isEmpty: Boolean get() = resultsBySplitId.isEmpty()

    companion object {
        private val combiningMarks = Regex("\\p{Mn}+")
        private val whitespace = Regex("\\s+")

        val EMPTY = SplitIndex(
            resultsBySplitId = emptyMap(),
            primarySplitIdByExpenseId = emptyMap(),
            allSplitIdsByExpenseId = emptyMap(),
            reimbursementOutcomeByTxId = emptyMap(),
            expensesById = emptyMap(),
        )

        fun build(
            splits: List<SplitSnapshot>,
            payments: List<SplitPaymentSnapshot>,
            transactions: List<SplitTxSnapshot>,
            currencyCode: String = "EUR",
        ): SplitIndex {
            if (splits.isEmpty()) return EMPTY
            return build(
                splits = splits,
                payments = payments,
                transactions = transactions,
                scale = SplitMath.fractionDigits(currencyCode),
            )
        }

        fun build(
            splits: List<SplitSnapshot>,
            payments: List<SplitPaymentSnapshot>,
            transactions: List<SplitTxSnapshot>,
            scale: Int,
        ): SplitIndex {
            if (splits.isEmpty()) return EMPTY

            // Deduplica movimenti per id in modo deterministico
            val txById = HashMap<UUID, SplitTxSnapshot>(transactions.size)
            for (tx in transactions) {
                txById[tx.id] = tx
            }

            // Ordine stabile degli split: (createdAt, id.toString()) — caso 51: vince lo split più vecchio
            val sortedSplits = deduplicateAndSortSplits(splits)

            // Raggruppa gli incassi per splitId in O(n)
            val paymentsBySplitId = HashMap<UUID, MutableList<SplitPaymentSnapshot>>()
            for (payment in payments) {
                paymentsBySplitId.getOrPut(payment.splitId) { ArrayList() }.add(payment)
            }

            val resultsBySplitId = LinkedHashMap<UUID, SplitResult>(sortedSplits.size)
            val primarySplitIdByExpenseId = HashMap<UUID, UUID>()
            val allSplitIdsByExpenseId = HashMap<UUID, MutableList<UUID>>()
            val reimbursementOutcomeByTxId = HashMap<UUID, SplitPaymentOutcome>()
            val claimedExpenseIds = HashSet<UUID>()
            // Insieme unico tra split diversi (S-80a1): un'entrata collegata a due split conta una sola volta
            val usedMoneyTransactionIds = HashSet<UUID>()

            for (split in sortedSplits) {
                allSplitIdsByExpenseId.getOrPut(split.expenseTransactionId) { ArrayList() }.add(split.id)
                val isDuplicate = !claimedExpenseIds.add(split.expenseTransactionId)
                val splitPayments = paymentsBySplitId[split.id] ?: emptyList()

                val result = SplitMath.evaluate(
                    split = split,
                    payments = splitPayments,
                    transactionsById = txById,
                    scale = scale,
                    isDuplicateForExpense = isDuplicate,
                    usedMoneyTransactionIds = usedMoneyTransactionIds,
                )
                resultsBySplitId[split.id] = result

                if (!isDuplicate) {
                    primarySplitIdByExpenseId[split.expenseTransactionId] = split.id
                }

                if (result.isValid) {
                    for (outcome in result.paymentOutcomes) {
                        if (outcome.kind == SplitLimits.PAYMENT_KIND_MONEY && outcome.isEffective) {
                            val txId = outcome.transactionId
                            if (txId != null && !reimbursementOutcomeByTxId.containsKey(txId)) {
                                reimbursementOutcomeByTxId[txId] = outcome
                            }
                        }
                    }
                }
            }

            return SplitIndex(
                resultsBySplitId = resultsBySplitId,
                primarySplitIdByExpenseId = primarySplitIdByExpenseId,
                allSplitIdsByExpenseId = allSplitIdsByExpenseId,
                reimbursementOutcomeByTxId = reimbursementOutcomeByTxId,
                expensesById = txById,
            )
        }

        fun normalizePersonName(raw: String): String {
            val collapsed = raw.trim().replace(whitespace, " ")
            val decomposed = Normalizer.normalize(collapsed, Normalizer.Form.NFD)
            val unaccented = combiningMarks.replace(decomposed, "")
            return buildString(unaccented.length) {
                // Convert each code point separately to expand ligatures and avoid contextual final sigma.
                unaccented.codePoints().forEachOrdered { codePoint ->
                    val character = String(Character.toChars(codePoint))
                    append(
                        when (codePoint) {
                            // Foundation keeps dotless i and these Cyrillic variants distinct.
                            0x0131, in 0x1C80..0x1C88 -> character
                            0x1E9E -> "ss" // Capital sharp S needs the same expansion as ß.
                            else -> character.uppercase(Locale.ROOT).lowercase(Locale.ROOT)
                        },
                    )
                }
            }
        }

        private fun deduplicateAndSortSplits(splits: List<SplitSnapshot>): List<SplitSnapshot> {
            val sorted = splits.sortedWith(
                compareBy<SplitSnapshot>({ it.createdAt }, { it.id.toString() }),
            )
            val seen = HashSet<UUID>(sorted.size)
            val unique = ArrayList<SplitSnapshot>(sorted.size)
            for (s in sorted) {
                if (seen.add(s.id)) unique.add(s)
            }
            return unique
        }
    }
}
