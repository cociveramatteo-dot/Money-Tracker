package com.bucktrail.android.ui.shortcuts

import android.content.Context
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import kotlin.math.roundToInt

/** Giorni in cui l'app è stata aperta: solo sul telefono, nessun dato finanziario, nessuna modifica allo schema. */
object AppOpenLog {
    private const val PREFS = "bucktrail_app_open"
    private const val KEY = "appOpenDays"

    fun record(context: Context, day: LocalDate = LocalDate.now()) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val days = prefs.getStringSet(KEY, emptySet()).orEmpty()
        if (day.toString() in days) return
        prefs.edit().putStringSet(KEY, days + day.toString()).apply()
    }

    fun days(context: Context): Set<String> =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getStringSet(KEY, emptySet()).orEmpty().toSet()

    /** Esempio per la demo: qualche giorno saltato (i dati veri non si toccano). */
    fun sampleDays(today: LocalDate): Set<String> =
        (0 until 70).filter { it % 9 != 4 && it % 13 != 7 }.map { today.minusDays(it.toLong()).toString() }.toSet()
}

/** Un mese del calendario delle aperture (logica pura, coperta da test). */
data class AppOpenMonth(val leadingBlanks: Int, val days: List<Day>) {
    data class Day(val number: Int, val opened: Boolean, val isToday: Boolean, val isFuture: Boolean)

    val openedCount: Int get() = days.count { it.opened }
    val percent: Int get() = if (days.isEmpty()) 0 else (openedCount * 100.0 / days.size).roundToInt()

    companion object {
        fun of(month: YearMonth, today: LocalDate, opened: Set<String>, firstDayOfWeek: DayOfWeek) = AppOpenMonth(
            leadingBlanks = (month.atDay(1).dayOfWeek.value - firstDayOfWeek.value + 7) % 7,
            days = (1..month.lengthOfMonth()).map { number ->
                val date = month.atDay(number)
                Day(number, date.toString() in opened, date == today, date.isAfter(today))
            },
        )
    }
}
