package com.bucktrail.android.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

class BackupV2ExportTest {
    @Test fun fullExportMatchesCanonicalFixtureAndRoundTrips() {
        val accountId = "11111111-1111-4111-8111-111111111111"
        val createdAt = Instant.parse("2026-01-02T03:04:05Z").toEpochMilli()
        val accounts = listOf(
            AccountEntity(
                id = accountId, name = "Conto", type = "Conto Bancario",
                initialBalanceCents = 123456, colorHex = "1A2B3C", createdAt = createdAt,
            ),
        )
        val categories = listOf(
            CategoryEntity(
                id = "22222222-2222-4222-8222-222222222222", name = "Casa",
                icon = "house.fill", isDefault = false, sortOrder = 2, createdAt = createdAt,
            ),
        )
        val transactions = listOf(
            TransactionEntity(
                id = "33333333-3333-4333-8333-333333333333", accountId = accountId,
                name = "Giroconto", amountCents = 1234, type = "Uscita", category = "Casa",
                categoryIcon = "house.fill", date = Instant.parse("2026-11-23T09:30:00Z").toEpochMilli(),
                isDone = true, isTransfer = true,
                transferGroupId = "44444444-4444-4444-8444-444444444444", notes = "Fixture",
                recurringFrequency = "mensile", templateId = "88888888-8888-4888-8888-888888888888",
                createdAt = Instant.parse("2026-11-23T10:00:00Z").toEpochMilli(),
            ),
        )
        val budgets = listOf(
            BudgetEntity(
                id = "55555555-5555-4555-8555-555555555555", accountId = accountId,
                category = "Casa", categoryIcon = "house.fill", monthlyLimitCents = 25050,
                month = 11, year = 2026, createdAt = createdAt,
            ),
        )
        val goals = listOf(
            GoalEntity(
                id = "66666666-6666-4666-8666-666666666666", name = "Vacanza", emoji = "target",
                targetCents = 90000, currentCents = 12345,
                deadline = Instant.parse("2027-12-31T00:00:00Z").toEpochMilli(),
                isCompleted = false, createdAt = createdAt,
            ),
        )
        val rules = listOf(
            RecurringRuleEntity(
                id = "77777777-7777-4777-8777-777777777777", name = "Affitto", type = "Uscita",
                category = "Casa", categoryIcon = "house.fill", notes = "Ricorrenza", amountCents = 1575,
                isFixed = true, accountId = accountId, frequency = "mensile",
                startDate = Instant.parse("2026-11-01T12:00:00Z").toEpochMilli(),
                endDate = Instant.parse("2027-11-01T12:00:00Z").toEpochMilli(),
                exceptionsJson = "{}", materializedThrough = Instant.parse("2026-11-22T12:00:00Z").toEpochMilli(),
                createdAt = createdAt,
            ),
        )
        val exportedAt = Instant.parse("2026-11-29T10:00:00Z")
        val json = JsonExport.buildV2(
            accounts = accounts,
            transactions = transactions,
            budgets = budgets,
            goals = goals,
            categories = categories,
            recurringRules = rules,
            exportedAt = exportedAt,
            userEmail = "backup@example.test",
            currencyCode = "EUR",
        )
        val actual = Json.parseToJsonElement(json) as JsonObject
        val fixture = javaClass.classLoader!!.getResourceAsStream("import/backup-v2-full.json")!!
            .bufferedReader().use { it.readText() }
        val expected = (Json.parseToJsonElement(fixture) as JsonObject).toMutableMap().apply {
            put("platform", JsonPrimitive("android"))
        }

        assertEquals(JsonObject(expected), actual)
        assertEquals(actual, Json.parseToJsonElement(actual.toString()))
    }
}
