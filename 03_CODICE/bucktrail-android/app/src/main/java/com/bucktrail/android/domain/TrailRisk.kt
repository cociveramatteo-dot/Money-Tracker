package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId

/**
 * Un giorno del mese in cui i pianificati portano sotto zero un conto o il totale (`TrailRisk` iOS).
 * Funzione pura: legge saldi e pianificati, non cambia niente. I crediti da recuperare non contano.
 */
data class TrailRisk(
    val day: Int,
    /** Totale dei conti, solo se è negativo. */
    val total: BigDecimal?,
    val account: Shortfall?,
    val move: Move?,
    /** Primo giorno in cui il totale torna a zero o sopra. */
    val recoveryDay: Int?,
) {
    data class Account(val id: String, val name: String, val balance: BigDecimal)
    data class Planned(val accountId: String, val date: LocalDate, val amount: BigDecimal)
    data class Shortfall(val name: String, val balance: BigDecimal)
    /** Trasferimento che copre il buco senza mandare in rosso chi presta. */
    data class Move(val fromId: String, val fromName: String, val toId: String, val amount: BigDecimal)

    companion object {
        fun find(accounts: List<Account>, planned: List<Planned>, today: LocalDate): List<TrailRisk> {
            if (accounts.isEmpty() || planned.isEmpty()) return emptyList()
            val month = YearMonth.from(today)
            val monthStart = month.atDay(1)
            val lastDay = month.lengthOfMonth()
            val todayDay = today.dayOfMonth.coerceIn(1, lastDay)

            // Stessi giorni del sentiero: gli scaduti a oggi, quelli oltre il mese all'ultimo giorno.
            val changes = sortedMapOf<Int, MutableMap<String, BigDecimal>>()
            for (item in planned) {
                val raw = when {
                    YearMonth.from(item.date) == month -> item.date.dayOfMonth
                    item.date.isBefore(monthStart) -> 1
                    else -> lastDay
                }
                val perAccount = changes.getOrPut(maxOf(raw, todayDay)) { mutableMapOf() }
                perAccount[item.accountId] = (perAccount[item.accountId] ?: BigDecimal.ZERO).add(item.amount)
            }

            // Saldo di ogni conto a fine di ogni giorno con movimenti (più l'ultimo del mese).
            val days = (changes.keys + lastDay).toSortedSet().toList()
            val running = LinkedHashMap<String, BigDecimal>()
            accounts.forEach { running.putIfAbsent(it.id, it.balance) }
            val balances = ArrayList<Map<String, BigDecimal>>()
            for (day in days) {
                changes[day]?.forEach { (id, amount) -> if (running.containsKey(id)) running[id] = running.getValue(id).add(amount) }
                balances.add(LinkedHashMap(running))
            }
            val startTotal = accounts.fold(BigDecimal.ZERO) { a, b -> a.add(b.balance) }
            val totals = balances.map { b -> b.values.fold(BigDecimal.ZERO) { a, v -> a.add(v) } }

            return days.indices.mapNotNull { index ->
                val now = balances[index]
                val total = totals[index]
                val negativeTotal = if (total.signum() < 0 && total < startTotal) total else null
                // Sotto zero per colpa dei pianificati: chi era già in rosso e non peggiora non fa avviso.
                val short = accounts.mapNotNull { account ->
                    val balance = now[account.id] ?: return@mapNotNull null
                    if (balance.signum() < 0 && balance < account.balance) account to balance else null
                }.minByOrNull { it.second }
                if (negativeTotal == null && short == null) return@mapNotNull null

                var move: Move? = null
                if (negativeTotal == null && short != null) {
                    val debtor = short.first
                    val need = (balances.drop(index).mapNotNull { it[debtor.id] }.minOrNull() ?: BigDecimal.ZERO).negate()
                    // Il trasferimento si fa oggi: chi presta deve reggere anche i giorni prima del buco.
                    val donor = accounts.filter { it.id != debtor.id }
                        .map { a -> a to (balances.mapNotNull { it[a.id] }.minOrNull() ?: a.balance) }
                        .maxByOrNull { it.second }
                    if (need.signum() > 0 && donor != null && donor.second.min(donor.first.balance) >= need) {
                        move = Move(donor.first.id, donor.first.name, debtor.id, need)
                    }
                }
                val recovery = if (negativeTotal == null) null
                else days.indices.firstOrNull { it > index && totals[it].signum() >= 0 }?.let { days[it] }
                TrailRisk(days[index], negativeTotal, short?.let { Shortfall(it.first.name, it.second) }, move, recovery)
            }
        }
    }
}
