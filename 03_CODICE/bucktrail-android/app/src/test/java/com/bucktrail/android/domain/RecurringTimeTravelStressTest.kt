package com.bucktrail.android.domain

import com.bucktrail.android.domain.RecurringMaterializer.RuleState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID

/** Stress test «avanti nel tempo» (2026-12-10), gemello di RecurringTimeTravelStressTests.swift: 4 anni di vita dell'app. */
class RecurringTimeTravelStressTest {
    private val zone = ZoneId.of("Europe/Rome")
    private val calc = RecurrenceCalculator(zone)
    private fun date(y: Int, m: Int, d: Int): Instant = LocalDate.of(y, m, d).atTime(12, 0).atZone(zone).toInstant()

    private val rentId = UUID.fromString("00000000-0000-4000-8000-000000000001")
    private val gymId = UUID.fromString("00000000-0000-4000-8000-000000000002")
    private val taxId = UUID.fromString("00000000-0000-4000-8000-000000000003")
    private val rules = listOf(
        RuleSnapshot(rentId, "Affitto31", BigDecimal("12.34"), "Uscita", "Casa", "house", isFixed = true, frequency = "mensile", startDate = date(2026, 1, 31)),
        RuleSnapshot(gymId, "Palestra", BigDecimal("12.34"), "Uscita", "Casa", "house", isFixed = true, frequency = "settimanale", startDate = date(2026, 1, 5)),
        RuleSnapshot(taxId, "Bollo", BigDecimal("12.34"), "Uscita", "Casa", "house", isFixed = true, frequency = "annuale", startDate = date(2024, 2, 29)),
    )

    /** Simula il DB: copie esistenti + watermark per regola. */
    private class Sim {
        val rows = LinkedHashMap<UUID, Pair<UUID, Instant>>() // occurrenceId -> (ruleId, date)
        val watermarks = HashMap<UUID, Instant>()
    }

    private fun open(sim: Sim, now: Instant) {
        val states = rules.map { r ->
            RuleState(r, sim.watermarks[r.id], sim.rows.filter { it.value.first == r.id }.keys.toSet())
        }
        val plan = RecurringMaterializer.plan(states, now, calc)
        for (o in plan.toInsert) {
            assertTrue("doppione ${o.id}", !sim.rows.containsKey(o.id))
            sim.rows[o.id] = o.ruleId to o.date
        }
        sim.watermarks.putAll(plan.watermarks)
        // idempotenza: subito dopo, nessuna nuova copia
        val again = RecurringMaterializer.plan(rules.map { r ->
            RuleState(r, sim.watermarks[r.id], sim.rows.filter { it.value.first == r.id }.keys.toSet())
        }, now, calc)
        assertTrue("seconda apertura deve essere vuota", again.toInsert.isEmpty())
    }

    @Test fun openingEveryMonthForFourYearsKeepsMonthEndsAndNoDuplicates() {
        val sim = Sim()
        var now = date(2026, 1, 15)
        repeat(48) { open(sim, now); now = now.atZone(zone).plusMonths(1).toInstant() }
        val monthly = sim.rows.values.filter { it.first == rentId }.map { it.second.atZone(zone).toLocalDate() }
        assertEquals(48, monthly.size)
        for (d in monthly) assertEquals("giorno errato $d", minOf(31, d.lengthOfMonth()), d.dayOfMonth)
        val yearly = sim.rows.values.filter { it.first == taxId }.groupBy { it.second.atZone(zone).year }
        for ((year, items) in yearly) assertEquals("bollo $year", 1, items.size)
    }

    @Test fun tenMonthPauseEqualsContinuousUse() {
        val continuous = Sim()
        var now = date(2026, 1, 15)
        while (!now.isAfter(date(2026, 12, 15))) { open(continuous, now); now = now.atZone(zone).plusMonths(1).toInstant() }
        val paused = Sim()
        open(paused, date(2026, 1, 15)); open(paused, date(2026, 12, 15))
        assertTrue(continuous.rows.size > 50)
        assertEquals(continuous.rows.keys, paused.rows.keys)
    }

    @Test fun veryLongPauseIsBounded() {
        val sim = Sim()
        open(sim, date(2026, 1, 15)); open(sim, date(2031, 6, 15))
        val monthly = sim.rows.values.filter { it.first == rentId }
        assertTrue(monthly.size <= 38)
        assertTrue(monthly.any { it.second.atZone(zone).year == 2031 })
    }

    @Test fun weeklyAcrossDstAndNewYearHasNoGapsOrDuplicates() {
        val sim = Sim()
        var now = date(2026, 1, 1)
        repeat(52 * 3) { open(sim, now); now = now.atZone(zone).plusWeeks(1).toInstant() }
        val weekly = sim.rows.values.filter { it.first == gymId }.map { it.second.atZone(zone).toLocalDate() }.sorted()
        assertTrue(weekly.size > 140)
        for ((a, b) in weekly.zipWithNext()) assertEquals("intervallo $a→$b", 7L, ChronoUnit.DAYS.between(a, b))
    }
}
