package com.bucktrail.android.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

class JsonExportAccountOrderTest {
    @Test fun v2AccountsAreOrderedByCreationDateThenId() {
        val accounts = listOf(
            AccountEntity(id = "later", name = "Più recente", createdAt = 2),
            AccountEntity(id = "b", name = "Seconda", createdAt = 1),
            AccountEntity(id = "a", name = "Prima", createdAt = 1),
        )
        val root = Json.parseToJsonElement(
            JsonExport.buildV2(
                accounts = accounts,
                transactions = emptyList(),
                budgets = emptyList(),
                goals = emptyList(),
                categories = emptyList(),
                recurringRules = emptyList(),
                exportedAt = Instant.parse("2026-11-29T10:00:00Z"),
                userEmail = null,
                currencyCode = "EUR",
            ),
        ).jsonObject
        val exportedAccounts = root.getValue("accounts").jsonArray

        assertEquals(listOf("A", "B", "LATER"), exportedAccounts.map { it.jsonObject.getValue("id").jsonPrimitive.content })
        assertEquals(listOf("0", "1", "2"), exportedAccounts.map { it.jsonObject.getValue("sortOrder").jsonPrimitive.content })
    }
}
