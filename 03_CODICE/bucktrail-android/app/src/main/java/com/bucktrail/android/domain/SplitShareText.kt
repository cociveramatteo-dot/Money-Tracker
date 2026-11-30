package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Testo dei promemoria da condividere (progetto S-80 §6.7, traduzione 1:1 di `SplitShareText`).
 * La condivisione esplicita include sempre l'importo reale; l'anteprima a video usa `money` oscurato se attivo.
 */
object SplitShareText {
    data class Line(
        val expenseName: String,
        val expenseDate: Instant,
        val remaining: BigDecimal,
    )

    data class Templates(
        val singleReminder: (personName: String, expenseName: String, shortDate: String, amount: String) -> String,
        val multiLine: (expenseName: String, shortDate: String, amount: String) -> String,
        val multiReminder: (personName: String, totalAmount: String, bullets: String) -> String,
    )

    /** Data breve `dd/MM` (o ordine locale con giorno e mese a due cifre). */
    fun shortDate(date: Instant, zone: ZoneId = ZoneId.systemDefault(), locale: Locale = Locale.getDefault()): String {
        val local = date.atZone(zone).toLocalDate()
        val pattern = when (locale.language) {
            "en" -> if (locale.country == "US") "MM/dd" else "dd/MM"
            "ja", "zh" -> "MM/dd"
            "de" -> "dd.MM."
            else -> "dd/MM"
        }
        return local.format(DateTimeFormatter.ofPattern(pattern, locale))
    }

    /** Una spesa → testo singolo; più spese → elenco puntato e totale. */
    fun message(
        personName: String,
        lines: List<Line>,
        templates: Templates,
        zone: ZoneId = ZoneId.systemDefault(),
        locale: Locale = Locale.getDefault(),
        money: (BigDecimal) -> String,
    ): String {
        val first = lines.firstOrNull() ?: return ""
        if (lines.size == 1) {
            return templates.singleReminder(
                personName,
                first.expenseName,
                shortDate(first.expenseDate, zone, locale),
                money(first.remaining),
            )
        }
        val total = lines.fold(BigDecimal.ZERO) { acc, line -> acc.add(line.remaining) }
        val bullets = lines.joinToString("\n") { line ->
            templates.multiLine(
                line.expenseName,
                shortDate(line.expenseDate, zone, locale),
                money(line.remaining),
            )
        }
        return templates.multiReminder(personName, money(total), bullets)
    }
}
