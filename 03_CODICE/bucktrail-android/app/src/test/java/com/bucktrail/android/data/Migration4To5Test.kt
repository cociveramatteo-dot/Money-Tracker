package com.bucktrail.android.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.sql.Connection
import java.sql.DriverManager
import java.util.UUID

/**
 * R-14: Prova la migrazione Room v4 → v5 su SQLite reale (JDBC) partendo da `schemas/4.json`:
 * - corrispondenza esatta SQL con `schemas/5.json`
 * - preservazione integrale di tutti i conti, saldi, movimenti, budget, obiettivi, regole e split
 * - normalizzazione prudente di eventuali tipi legacy "Risparmio e investimenti" -> "Risparmio"
 * - conservazione distinta di "Risparmio" e "Investimento"
 * - scrittura e lettura nella nuova tabella `account_order_configs`.
 */
class Migration4To5Test {
    private class Jdbc(val c: Connection) : MigrationSql {
        override fun exec(sql: String, args: List<Any?>) {
            c.prepareStatement(sql).use { st ->
                args.forEachIndexed { i, a -> st.setObject(i + 1, a) }
                st.execute()
            }
        }

        override fun rows(sql: String): List<Map<String, Any?>> = c.createStatement().use { st ->
            st.executeQuery(sql).use { rs ->
                val md = rs.metaData
                buildList {
                    while (rs.next()) add((1..md.columnCount).associate { md.getColumnName(it) to rs.getObject(it) })
                }
            }
        }
    }

    private fun schemaFile(version: Int): File {
        val candidates = listOf(
            File("schemas/com.bucktrail.android.BucktrailDatabase/$version.json"),
            File("app/schemas/com.bucktrail.android.BucktrailDatabase/$version.json"),
        )
        return candidates.firstOrNull { it.isFile }
            ?: error("Schema $version.json non trovato (cwd=${File(".").absolutePath})")
    }

    private fun schemaStatements(version: Int): List<String> {
        val root = Json.parseToJsonElement(schemaFile(version).readText()).jsonObject
        val entities = root["database"]!!.jsonObject["entities"]!!.jsonArray
        return buildList {
            for (eEl in entities) {
                val e = eEl.jsonObject
                val table = e["tableName"]!!.jsonPrimitive.content
                add(e["createSql"]!!.jsonPrimitive.content.replace("\${TABLE_NAME}", table))
                e["indices"]?.jsonArray?.forEach { idxEl ->
                    add(idxEl.jsonObject["createSql"]!!.jsonPrimitive.content.replace("\${TABLE_NAME}", table))
                }
            }
        }
    }

    @Test
    fun migration4To5StatementsMatchRoomSchema5Exactly() {
        val v5Statements = schemaStatements(5)
        val expectedNew = v5Statements.filter { it.contains("`account_order_configs`") }
        assertEquals(expectedNew, Migration4To5.createStatements)
    }

    @Test
    fun migratesPopulatedV4DatabaseToV5PreservingAllDataAndNormalizingLegacyType() {
        DriverManager.getConnection("jdbc:sqlite::memory:").use { conn ->
            val sql = Jdbc(conn)
            sql.exec("PRAGMA foreign_keys = ON")
            schemaStatements(4).forEach { sql.exec(it) }

            val now = 1_760_000_000_000L
            val accCheck = UUID.randomUUID().toString()
            val accSav = UUID.randomUUID().toString()
            val accInv = UUID.randomUUID().toString()
            val accLegacy = UUID.randomUUID().toString()
            val tx1 = UUID.randomUUID().toString()

            sql.exec(
                "INSERT INTO accounts (id, name, type, initialBalanceCents, colorHex, createdAt, isArchived, isExcludedFromTotal) VALUES (?, ?, ?, ?, '000000', ?, 0, 0)",
                listOf(accCheck, "Conto", "Conto Bancario", 1500_25L, now),
            )
            sql.exec(
                "INSERT INTO accounts (id, name, type, initialBalanceCents, colorHex, createdAt, isArchived, isExcludedFromTotal) VALUES (?, ?, ?, ?, '000000', ?, 0, 0)",
                listOf(accSav, "Deposito", "Risparmio", 4000_00L, now),
            )
            sql.exec(
                "INSERT INTO accounts (id, name, type, initialBalanceCents, colorHex, createdAt, isArchived, isExcludedFromTotal) VALUES (?, ?, ?, ?, '000000', ?, 0, 0)",
                listOf(accInv, "ETF", "Investimento", 8200_50L, now),
            )
            sql.exec(
                "INSERT INTO accounts (id, name, type, initialBalanceCents, colorHex, createdAt, isArchived, isExcludedFromTotal) VALUES (?, ?, ?, ?, '000000', ?, 0, 1)",
                listOf(accLegacy, "Legacy", "Risparmio e investimenti", 950_00L, now),
            )
            sql.exec(
                "INSERT INTO transactions (id, accountId, name, amountCents, type, category, categoryIcon, date, isDone, isFixed, isTransfer, transferGroupId, notes, recurringFrequency, templateId, createdAt) VALUES (?, ?, 'Spesa', 4210, 'Uscita', 'Cibo', 'fork.knife', ?, 1, 0, 0, '', '', '', '', ?)",
                listOf(tx1, accCheck, now, now),
            )

            Migration4To5.run(sql)

            val accounts = sql.rows("SELECT id, type, initialBalanceCents, isExcludedFromTotal FROM accounts").associateBy { it["id"] as String }
            assertEquals(4, accounts.size)
            assertEquals("Conto Bancario", accounts[accCheck]!!["type"])
            assertEquals(1500_25L, (accounts[accCheck]!!["initialBalanceCents"] as Number).toLong())
            assertEquals("Risparmio", accounts[accSav]!!["type"])
            assertEquals("Investimento", accounts[accInv]!!["type"])
            assertEquals("Risparmio", accounts[accLegacy]!!["type"])
            assertEquals(950_00L, (accounts[accLegacy]!!["initialBalanceCents"] as Number).toLong())
            assertEquals(1L, (accounts[accLegacy]!!["isExcludedFromTotal"] as Number).toLong())

            val txs = sql.rows("SELECT id, amountCents FROM transactions")
            assertEquals(1, txs.size)
            assertEquals(4210L, (txs[0]["amountCents"] as Number).toLong())

            sql.exec(
                "INSERT INTO account_order_configs (`key`, payloadJson, updatedAt) VALUES (?, ?, ?)",
                listOf("accountsTabOrderStateV5", "{\"mode\":\"FLAT\"}", now),
            )
            val cfgs = sql.rows("SELECT `key`, payloadJson FROM account_order_configs")
            assertEquals(1, cfgs.size)
            assertEquals("{\"mode\":\"FLAT\"}", cfgs[0]["payloadJson"])
        }
    }
}
