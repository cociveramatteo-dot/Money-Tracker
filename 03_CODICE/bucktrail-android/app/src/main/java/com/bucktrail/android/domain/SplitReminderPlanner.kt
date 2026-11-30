package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** Promemoria locale per un credito aperto (progetto S-80 §6.7). Valore puro, senza Android. */
data class SplitReminderRequest(
    val identifier: String,
    val splitId: UUID,
    val fireDate: Instant,
    val title: String,
    val body: String,
)

/** Dati della spesa necessari al promemoria (nessun nome di persona: §13, dati di terzi). */
data class SplitReminderExpenseInfo(
    val id: UUID,
    val name: String,
    val date: Instant,
)

/**
 * Calcolo puro dei promemoria dei crediti aperti (§6.7, §6.8, traduzione 1:1 di `SplitReminderPlanner.swift`):
 * una notifica per credito valido e aperto, alla data `max(createdAt, data spesa) + X giorni` alle 10:00 locali.
 */
object SplitReminderPlanner {
    const val IDENTIFIER_PREFIX: String = "split-"

    /** Scelte ammesse in Impostazioni (Q3): 0 = Spento. */
    val ALLOWED_DAYS: List<Int> = listOf(7, 14, 30)
    const val FIRE_HOUR: Int = 10

    /**
     * Tetto dei promemoria programmati (S-80s, parità iOS): AlarmManager accetta al massimo 500 allarmi per app
     * e iOS 64 notifiche in attesa. Si programmano solo i più vicini; gli altri entrano nel piano man mano.
     */
    const val MAX_SCHEDULED: Int = 20

    fun identifier(splitId: UUID): String = IDENTIFIER_PREFIX + splitId.toString().lowercase()

    fun isValidReminderDays(days: Int): Boolean = days in ALLOWED_DAYS

    /** Data del promemoria: inizio del giorno di `max(createdAt, expenseDate)` + `days`, alle 10:00 locali. */
    fun fireDate(
        splitCreatedAt: Instant,
        expenseDate: Instant,
        days: Int,
        zone: ZoneId = ZoneId.systemDefault(),
    ): Instant? {
        if (!isValidReminderDays(days)) return null
        val latest = if (splitCreatedAt.isAfter(expenseDate)) splitCreatedAt else expenseDate
        val anchorDay = latest.atZone(zone).toLocalDate()
        val targetDay = anchorDay.plusDays(days.toLong())
        return targetDay.atTime(FIRE_HOUR, 0).atZone(zone).toInstant()
    }

    /** Piano completo dei promemoria, ordinato per data e poi identificatore (deterministico). */
    fun plan(
        index: SplitIndex,
        splitCreatedAt: Map<UUID, Instant>,
        expenses: Map<UUID, SplitReminderExpenseInfo>,
        reminderDays: Int,
        hideAmounts: Boolean,
        now: Instant,
        zone: ZoneId = ZoneId.systemDefault(),
        title: String,
        bodyWithAmount: (expenseName: String, formattedAmount: String) -> String,
        bodyHidden: (expenseName: String) -> String,
        money: (BigDecimal) -> String,
    ): List<SplitReminderRequest> {
        if (!isValidReminderDays(reminderDays) || index.primarySplitIdByExpenseId.isEmpty()) return emptyList()

        val requests = ArrayList<SplitReminderRequest>()
        for ((expenseId, splitId) in index.primarySplitIdByExpenseId) {
            val result = index.resultsBySplitId[splitId] ?: continue
            if (!result.isValid || result.status != SplitStatus.OPEN || result.openCredit.signum() <= 0) continue
            val expense = expenses[expenseId] ?: continue
            val createdAt = splitCreatedAt[splitId] ?: continue
            val fire = fireDate(createdAt, expense.date, reminderDays, zone) ?: continue
            if (!fire.isAfter(now)) continue

            val body = if (hideAmounts) {
                bodyHidden(expense.name)
            } else {
                bodyWithAmount(expense.name, money(result.openCredit))
            }
            requests.add(
                SplitReminderRequest(
                    identifier = identifier(splitId),
                    splitId = splitId,
                    fireDate = fire,
                    title = title,
                    body = body,
                ),
            )
        }
        return requests.sortedWith(
            compareBy<SplitReminderRequest> { it.fireDate }.thenBy { it.identifier },
        ).take(MAX_SCHEDULED)
    }
}
