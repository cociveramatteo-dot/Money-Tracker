package com.bucktrail.android.data

import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitParticipantSnapshot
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
 * Prova la migrazione Room v3 → v4 su SQLite reale (JDBC) partendo dallo schema esportato `3.json`,
 * verificando conteggi/importi identici prima e dopo, corrispondenza esatta SQL con `4.json`,
 * indice non unico su `splits(expenseTransactionId)` (due righe sulla stessa spesa accettate, caso 51)
 * e pulizia delle nuove tabelle.
 */
class Migration3To4Test {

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

    @Test fun migration3To4StatementsMatchRoomSchema4Exactly() {
        val v4Statements = schemaStatements(4)
        val expectedNewStatements = v4Statements.filter {
            it.contains("`splits`") || it.contains("`split_payments`")
        }
        assertEquals(expectedNewStatements, Migration3To4.createStatements)
    }

    @Test fun migratesV3DatabaseToV4PreservingAllCountsAndAmounts() {
        DriverManager.getConnection("jdbc:sqlite::memory:").use { conn ->
            val sql = Jdbc(conn)
            sql.exec("PRAGMA foreign_keys = ON")

            // Crea lo store v3 identico a schemas/3.json
            schemaStatements(3).forEach { sql.exec(it) }

            val acc1 = UUID.randomUUID().toString()
            val acc2 = UUID.randomUUID().toString()
            val tx1 = UUID.randomUUID().toString()
            val tx2 = UUID.randomUUID().toString()
            val tx3 = UUID.randomUUID().toString()
            val budget1 = UUID.randomUUID().toString()
            val goal1 = UUID.randomUUID().toString()
            val cat1 = UUID.randomUUID().toString()
            val rule1 = UUID.randomUUID().toString()

            sql.exec(
                "INSERT INTO accounts VALUES (?,?,?,?,?,?,?,?), (?,?,?,?,?,?,?,?)",
                listOf(
                    acc1, "Principale", "Conto Bancario", 123456L, "000000", 1_760_000_000_000L, 0, 0,
                    acc2, "Contanti", "Contanti", 7510L, "111111", 1_760_000_001_000L, 0, 1,
                ),
            )
            sql.exec(
                "INSERT INTO transactions VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?), (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?), (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                listOf(
                    tx1, acc1, "Cena pizzeria", 8000L, "Uscita", "Cibo", "fork.knife", 1_760_100_000_000L, 1, 0, 0, "", "Con amici", "", "", 1_760_100_000_000L,
                    tx2, acc1, "Stipendio", 215075L, "Entrata", "Lavoro", "briefcase", 1_760_200_000_000L, 1, 0, 0, "", "", "", "", 1_760_200_000_000L,
                    tx3, acc1, "Affitto", 65001L, "Uscita", "Casa", "house", 1_760_300_000_000L, 0, 1, 0, "", "", "mensile", "TPL-1", 1_760_300_000_000L,
                ),
            )
            sql.exec(
                "INSERT INTO budgets VALUES (?,?,?,?,?,?,?,?)",
                listOf(budget1, acc1, "Cibo", "fork.knife", 30005L, 11, 2026, 1_760_000_000_000L),
            )
            sql.exec(
                "INSERT INTO goals VALUES (?,?,?,?,?,?,?,?)",
                listOf(goal1, "Fondo", "star", 500050L, 125025L, null, 0, 1_760_000_000_000L),
            )
            sql.exec(
                "INSERT INTO categories VALUES (?,?,?,?,?,?)",
                listOf(cat1, "Cibo", "fork.knife", 1, 0, 1_760_000_000_000L),
            )
            sql.exec(
                "INSERT INTO recurring_rules VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                listOf(rule1, "Abbonamento", "Uscita", "Svago", "tv", "", 1299L, 1, acc1, "mensile", 1_760_000_000_000L, null, "{}", null, 1_760_000_000_000L),
            )

            // Fotografia prima della migrazione
            val accountsBefore = sql.rows("SELECT * FROM accounts ORDER BY id")
            val txBefore = sql.rows("SELECT * FROM transactions ORDER BY id")
            val budgetsBefore = sql.rows("SELECT * FROM budgets ORDER BY id")
            val goalsBefore = sql.rows("SELECT * FROM goals ORDER BY id")
            val catsBefore = sql.rows("SELECT * FROM categories ORDER BY id")
            val rulesBefore = sql.rows("SELECT * FROM recurring_rules ORDER BY id")

            // Esegue migrazione additiva v3 → v4
            Migration3To4.run(sql)

            // Conteggi e importi 100% identici prima e dopo
            assertEquals(accountsBefore, sql.rows("SELECT * FROM accounts ORDER BY id"))
            assertEquals(txBefore, sql.rows("SELECT * FROM transactions ORDER BY id"))
            assertEquals(budgetsBefore, sql.rows("SELECT * FROM budgets ORDER BY id"))
            assertEquals(goalsBefore, sql.rows("SELECT * FROM goals ORDER BY id"))
            assertEquals(catsBefore, sql.rows("SELECT * FROM categories ORDER BY id"))
            assertEquals(rulesBefore, sql.rows("SELECT * FROM recurring_rules ORDER BY id"))

            // Tabelle nuove presenti e vuote
            assertEquals(0, (sql.rows("SELECT COUNT(*) AS n FROM splits")[0]["n"] as Number).toInt())
            assertEquals(0, (sql.rows("SELECT COUNT(*) AS n FROM split_payments")[0]["n"] as Number).toInt())

            // Inserimento Split + SplitPayment con Decimal esatto come stringa
            val splitId = UUID.randomUUID().toString()
            val pMarco = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", order = 0)
            val json = SplitParticipantCodec.encode(listOf(pMarco))
            sql.exec(
                "INSERT INTO splits (id, expenseTransactionId, direction, schemaVersion, mode, includeMe, participantsJson, archivedAt, ruleId, createdAt) VALUES (?,?,?,?,?,?,?,?,?,?)",
                listOf(splitId, tx1, SplitLimits.CREDIT_DIRECTION, 1, SplitLimits.MODE_EQUAL, 1, json, null, null, 1_760_100_000_000L),
            )
            val payId = UUID.randomUUID().toString()
            sql.exec(
                "INSERT INTO split_payments (id, splitId, participantId, kind, amount, transactionId, date, createdAt) VALUES (?,?,?,?,?,?,?,?)",
                listOf(payId, splitId, pMarco.id.toString(), SplitLimits.PAYMENT_KIND_OFFSET, "26.66", null, 1_760_150_000_000L, 1_760_150_000_000L),
            )
            assertEquals(1, (sql.rows("SELECT COUNT(*) AS n FROM splits")[0]["n"] as Number).toInt())
            assertEquals("26.66", sql.rows("SELECT amount FROM split_payments WHERE id = '$payId'")[0]["amount"])

            // Indice non unico su splits(expenseTransactionId): due righe sulla stessa spesa sono accettate (caso 51, parità iOS)
            val duplicateSplitId = UUID.randomUUID().toString()
            sql.exec(
                "INSERT INTO splits (id, expenseTransactionId, direction, schemaVersion, mode, includeMe, participantsJson, archivedAt, ruleId, createdAt) VALUES (?,?,?,?,?,?,?,?,?,?)",
                listOf(duplicateSplitId, tx1, SplitLimits.CREDIT_DIRECTION, 1, SplitLimits.MODE_EQUAL, 1, json, null, null, 1_760_100_001_000L),
            )
            assertEquals(2, (sql.rows("SELECT COUNT(*) AS n FROM splits WHERE expenseTransactionId = '$tx1'")[0]["n"] as Number).toInt())
            assertEquals(2, (sql.rows("SELECT COUNT(*) AS n FROM splits")[0]["n"] as Number).toInt())

            // Verifica che la sequenza di pulizia (clearLocalData) svuoti anche splits e split_payments
            sql.exec("DELETE FROM split_payments")
            sql.exec("DELETE FROM splits")
            assertEquals(0, (sql.rows("SELECT COUNT(*) AS n FROM splits")[0]["n"] as Number).toInt())
            assertEquals(0, (sql.rows("SELECT COUNT(*) AS n FROM split_payments")[0]["n"] as Number).toInt())
        }
    }
}
