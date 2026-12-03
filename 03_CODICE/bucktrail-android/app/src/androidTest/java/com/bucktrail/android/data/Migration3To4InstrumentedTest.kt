package com.bucktrail.android.data

import androidx.room.Room
import androidx.room.testing.MigrationTestHelper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailDatabase
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantSnapshot
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

/**
 * Test strumentato Room con `MigrationTestHelper` per la migrazione v3 → v4 (progetto S-80 §3.2, §9):
 * crea uno store v3 popolato, applica `Migration3To4`, valida lo schema v4 contro `4.json`,
 * apre poi lo store con Room alla versione corrente, controlla conteggi e importi
 * identici e verifica `clearLocalData()` sulle tabelle degli split.
 */
@RunWith(AndroidJUnit4::class)
class Migration3To4InstrumentedTest {
    private val dbName = "migration-3-to-4-test.db"

    @get:Rule
    val helper = MigrationTestHelper(
        InstrumentationRegistry.getInstrumentation(),
        BucktrailDatabase::class.java,
    )

    @Test fun migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData() = runBlocking {
        val accId = UUID.randomUUID().toString()
        val txId = UUID.randomUUID().toString()
        val budgetId = UUID.randomUUID().toString()
        val goalId = UUID.randomUUID().toString()
        val catId = UUID.randomUUID().toString()
        val ruleId = UUID.randomUUID().toString()

        helper.createDatabase(dbName, 3).use { db ->
            db.execSQL(
                "INSERT INTO accounts VALUES (?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(accId, "Principale", "Conto Bancario", 123456L, "000000", 1_760_000_000_000L, 0, 0),
            )
            db.execSQL(
                "INSERT INTO transactions VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(txId, accId, "Cena", 8000L, "Uscita", "Cibo", "fork.knife", 1_760_100_000_000L, 1, 0, 0, "", "", "", "", 1_760_100_000_000L),
            )
            db.execSQL(
                "INSERT INTO budgets VALUES (?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(budgetId, accId, "Cibo", "fork.knife", 30005L, 11, 2026, 1_760_000_000_000L),
            )
            db.execSQL(
                "INSERT INTO goals VALUES (?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(goalId, "Fondo", "star", 500050L, 125025L, null, 0, 1_760_000_000_000L),
            )
            db.execSQL(
                "INSERT INTO categories VALUES (?,?,?,?,?,?)",
                arrayOf<Any?>(catId, "Cibo", "fork.knife", 1, 0, 1_760_000_000_000L),
            )
            db.execSQL(
                "INSERT INTO recurring_rules VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(ruleId, "Abbonamento", "Uscita", "Svago", "tv", "", 1299L, 1, accId, "mensile", 1_760_000_000_000L, null, "{}", null, 1_760_000_000_000L),
            )
        }

        // Valida la migrazione v3 → v4 contro lo schema Room esportato 4.json
        helper.runMigrationsAndValidate(dbName, 4, true, Migration3To4.migration).close()

        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val roomDb = Room.databaseBuilder(ctx, BucktrailDatabase::class.java, dbName)
            .addMigrations(Migration3To4.migration, Migration4To5.migration)
            .build()
        try {
            val dao = roomDb.dao()
            assertEquals(1, dao.accounts().size)
            assertEquals(123456L, dao.accounts().first().initialBalanceCents)
            assertEquals(1, dao.transactions().size)
            assertEquals(8000L, dao.transactions().first().amountCents)
            assertEquals(1, dao.budgets().size)
            assertEquals(30005L, dao.budgets().first().monthlyLimitCents)
            assertEquals(1, dao.goals().size)
            assertEquals(500050L, dao.goals().first().targetCents)
            assertEquals(125025L, dao.goals().first().currentCents)
            assertEquals(1, dao.categories().size)
            assertEquals(1, dao.rules().size)
            assertEquals(1299L, dao.rules().first().amountCents)
            assertEquals(0, dao.splits().size)
            assertEquals(0, dao.splitPayments().size)

            // Scrittura, lettura e clearLocalData() sui nuovi modelli
            val pMarco = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", order = 0)
            val split = SplitEntity.fromParticipants(expenseTransactionId = txId, participants = listOf(pMarco))
            val payment = SplitPaymentEntity(
                splitId = split.id,
                participantId = pMarco.id.toString(),
                kind = SplitLimits.PAYMENT_KIND_OFFSET,
                amount = "40.00",
            )
            dao.upsert(split)
            dao.upsert(payment)
            assertEquals(1, dao.splits().size)
            assertEquals(1, dao.splitPayments().size)
            assertEquals("40.00", dao.splitPayments().first().amount)

            dao.clearLocalData()
            assertEquals(0, dao.splits().size)
            assertEquals(0, dao.splitPayments().size)
            assertEquals(0, dao.transactions().size)
            assertEquals(0, dao.accounts().size)
            assertEquals(1, dao.categories().size) // le categorie restano
        } finally {
            roomDb.close()
        }
    }
}
