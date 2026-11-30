package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

/** Segmento del filtro «Da rimborsare» in Movimenti (progetto S-80 §6.2, mockup 10). Predefinito: `OPEN`. */
enum class SplitCreditSegment(val raw: String) {
    OPEN("open"),
    SETTLED("settled"),
    ARCHIVED("archived"),
    ;

    companion object {
        /** Gli split non validi («Da sistemare») restano tra gli Aperti così l'utente li trova e li sistema; non contano nel totale (§4.2). */
        fun of(result: SplitResult): SplitCreditSegment = when (result.status) {
            SplitStatus.ARCHIVED -> ARCHIVED
            SplitStatus.SETTLED -> SETTLED
            SplitStatus.OPEN -> OPEN
        }
    }
}

/** Dati minimi della spesa per ordinare e cercare nel filtro, senza Room. */
data class SplitCreditExpenseInfo(
    val id: UUID,
    val name: String,
    val date: Instant,
    val createdAt: Instant,
)

/** Lista pronta per il filtro «Da rimborsare»: righe ordinate, conteggi per segmento e totale da recuperare. */
data class SplitCreditList(
    val results: List<SplitResult>,
    val countsBySegment: Map<SplitCreditSegment, Int>,
    /** Σ `C` dei crediti validi e aperti della lista (stesso valore della card Home senza ricerca). */
    val openTotal: BigDecimal,
) {
    fun count(segment: SplitCreditSegment): Int = countsBySegment[segment] ?: 0

    companion object {
        val EMPTY = SplitCreditList(emptyList(), emptyMap(), BigDecimal.ZERO)
    }
}

/**
 * Spese divise per il filtro «Da rimborsare» (§6.2):
 * - solo lo split principale di ogni spesa (caso 51) e solo se la spesa esiste ancora (orfani esclusi, A10);
 * - ricerca su nome della spesa o nome di una persona (spazi/maiuscole/accenti ignorati);
 * - ordine stabile: data spesa decrescente, poi `createdAt` decrescente, poi id.
 */
fun SplitIndex.creditList(
    segment: SplitCreditSegment,
    expenses: Map<UUID, SplitCreditExpenseInfo>,
    query: String = "",
): SplitCreditList {
    if (primarySplitIdByExpenseId.isEmpty() || expenses.isEmpty()) return SplitCreditList.EMPTY

    val normalizedQuery = SplitIndex.normalizePersonName(query)
    val counts = HashMap<SplitCreditSegment, Int>()
    val selected = ArrayList<Pair<SplitResult, SplitCreditExpenseInfo>>()
    var openTotal = BigDecimal.ZERO

    for ((expenseId, splitId) in primarySplitIdByExpenseId) {
        val expense = expenses[expenseId] ?: continue
        val result = resultsBySplitId[splitId] ?: continue
        if (normalizedQuery.isNotEmpty() && !matchesQuery(result, expense.name, normalizedQuery)) {
            continue
        }
        val resultSegment = SplitCreditSegment.of(result)
        counts[resultSegment] = (counts[resultSegment] ?: 0) + 1
        if (result.isValid && result.status == SplitStatus.OPEN) {
            openTotal = openTotal.add(result.openCredit)
        }
        if (resultSegment == segment) {
            selected.add(result to expense)
        }
    }

    val ordered = selected.sortedWith(
        Comparator { lhs, rhs ->
            val cmpDate = rhs.second.date.compareTo(lhs.second.date)
            if (cmpDate != 0) return@Comparator cmpDate
            val cmpCreated = rhs.second.createdAt.compareTo(lhs.second.createdAt)
            if (cmpCreated != 0) return@Comparator cmpCreated
            lhs.first.splitId.toString().compareTo(rhs.first.splitId.toString())
        },
    ).map { it.first }

    return SplitCreditList(results = ordered, countsBySegment = counts, openTotal = openTotal)
}

private fun matchesQuery(result: SplitResult, expenseName: String, normalizedQuery: String): Boolean {
    if (SplitIndex.normalizePersonName(expenseName).contains(normalizedQuery)) return true
    return result.participants.any { SplitIndex.normalizePersonName(it.name).contains(normalizedQuery) }
}

/** Riepilogo «Per persona» (§6.6) limitato alle spese che esistono ancora (orfani esclusi, A10). */
fun SplitIndex.personSummaries(existingExpenseIds: Set<UUID>): List<SplitPersonSummary> =
    personSummaries().mapNotNull { summary ->
        val items = summary.items.filter { it.expenseTransactionId in existingExpenseIds }
        if (items.isEmpty()) null
        else summary.copy(
            totalRemaining = items.fold(BigDecimal.ZERO) { acc, item -> acc.add(item.remaining) },
            items = items,
        )
    }

/** Totale da recuperare e numero di spese distinte del riepilogo (hero di `SplitPeopleScreen`). */
fun List<SplitPersonSummary>.totalRemaining(): BigDecimal =
    fold(BigDecimal.ZERO) { acc, summary -> acc.add(summary.totalRemaining) }

fun List<SplitPersonSummary>.distinctSplitCount(): Int =
    flatMap { summary -> summary.items.map { it.splitId } }.toSet().size

/**
 * «Segna come da rimborsare» (§6.2, A11, casi 43–45): solo uscite singole non già divise.
 * Escluse: entrate, trasferimenti, movimenti di una serie ricorrente, importi fuori limite,
 * spese che hanno già uno split (anche duplicato o non valido).
 */
fun SplitIndex.canMarkForReimbursement(tx: SplitTxSnapshot): Boolean =
    tx.type == Amounts.TYPE_EXPENSE &&
        !tx.isTransfer &&
        tx.templateId.isEmpty() &&
        tx.recurringFrequency.isEmpty() &&
        tx.amount.signum() > 0 &&
        tx.amount.compareTo(SplitLimits.MAX_AMOUNT) <= 0 &&
        allSplitIdsByExpenseId[tx.id] == null
