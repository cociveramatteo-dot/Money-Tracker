package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.lifecycle.ViewModelProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PlannedExpenseSwipeUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun rightSwipeConfirmsFixedExpenseAndCanPlanItAgain() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val zone = ZoneId.systemDefault()
        val accountId = runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.accounts().first { !it.isArchived }.id
        }
        val expense = TransactionEntity(
            name = "ST-01 · Spesa fissa",
            accountId = accountId,
            type = Amounts.TYPE_EXPENSE,
            amountCents = 1937,
            date = LocalDate.now(zone).atTime(12, 0).atZone(zone).toInstant().toEpochMilli(),
            isDone = false,
            isFixed = true,
        )
        runBlocking { dao.upsertTransactions(listOf(expense)) }
        try {
            rule.onNodeWithTag("tab_movimenti").performClick()
            rule.onNodeWithTag("txFilterBlock_Fisse").performClick()
            val search = rule.onNodeWithTag("tf_searchTransactions")
            search.performClick().performTextInput(expense.name)
            search.performImeAction()
            val row = rule.onNodeWithTag("txRow_${expense.id}")
            for (done in listOf(true, false)) {
                row.assertIsDisplayed()
                row.performTouchInput { swipe(Offset(width * 0.10f, centerY), Offset(width * 0.90f, centerY), 360) }
                rule.waitUntil(5_000) {
                    runBlocking { dao.transactions().singleOrNull { it.id == expense.id }?.isDone == done }
                }
                val state = rule.activity.getString(if (done) R.string.fatto else R.string.pianificato)
                rule.waitUntil(5_000) {
                    rule.onAllNodes(hasContentDescription("${expense.name}, $state")).fetchSemanticsNodes().isNotEmpty()
                }
                row.assertIsDisplayed()
                assertEquals(expense.copy(isDone = done), runBlocking {
                    dao.transactions().single { it.id == expense.id }
                })
                capture(if (done) "confirmed" else "planned")
            }
        } finally {
            runBlocking { dao.deleteTransactions(listOf(expense.id)) }
        }
    }

    @Test
    fun rightSwipeOnOverdueFixedExpenseOpensPostponeWithoutMutatingTheExpense() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val zone = ZoneId.systemDefault()
        val expense = TransactionEntity(
            name = "ST-01 · Fissa scaduta",
            type = Amounts.TYPE_EXPENSE,
            amountCents = 1937,
            date = LocalDate.now(zone).minusDays(1).atTime(12, 0).atZone(zone).toInstant().toEpochMilli(),
            isDone = false,
            isFixed = true,
        )
        val previousDelay = runBlocking { app.prefs.state.first().overdueConfirmDelay }
        runBlocking {
            app.prefs.setNotifications(false)
            app.prefs.setOverdueConfirmDelay("next_day")
            app.setDemoMode(true)
            dao.upsertTransactions(listOf(expense))
        }
        try {
            rule.onNodeWithTag("tab_movimenti").performClick()
            val row = rule.onNodeWithText(expense.name)
            row.performScrollTo().assertIsDisplayed()
            row.performTouchInput { swipe(Offset(width * 0.10f, centerY), Offset(width * 0.95f, centerY), 220) }
            rule.onNodeWithTag("btn_postponeReschedule").assertIsDisplayed()
            capture("postpone")
            rule.onNodeWithText(rule.activity.getString(R.string.annulla)).performClick()
            row.assertIsDisplayed()
            assertEquals(expense, runBlocking { dao.transactions().single { it.id == expense.id } })
        } finally {
            runBlocking {
                dao.deleteTransactions(listOf(expense.id))
                app.prefs.setOverdueConfirmDelay(previousDelay)
            }
        }
    }

    @Test
    fun confirmingAStaleRowDoesNotRecreateItAfterItsAccountWasDeleted() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val account = AccountEntity(name = "ST-01 · Conto eliminato", initialBalanceCents = 0)
        val staleExpense = TransactionEntity(
            name = "ST-01 · Fissa su conto eliminato",
            accountId = account.id,
            type = Amounts.TYPE_EXPENSE,
            amountCents = 1937,
            date = System.currentTimeMillis(),
            isDone = false,
            isFixed = true,
        )
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.upsert(account)
            dao.upsert(staleExpense)
            dao.delete(account)
        }

        // A gesture can finish with the row captured before Room publishes the deletion.
        val write = rule.runOnIdle {
            ViewModelProvider(rule.activity)[AppViewModel::class.java].toggleDone(staleExpense)
        }
        runBlocking { write.join() }
        assertEquals(null, runBlocking { dao.transactions().singleOrNull { it.id == staleExpense.id } })
    }

    @Test
    fun confirmingATransferUpdatesBothLegsAndPreservesConcurrentEdits() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val out = TransactionEntity(
            name = "ST-01 · Uscita",
            type = Amounts.TYPE_EXPENSE,
            amountCents = 1937,
            date = System.currentTimeMillis(),
            isDone = false,
            isTransfer = true,
            transferGroupId = "ST-01-TRANSFER",
        )
        val incoming = out.copy(
            id = java.util.UUID.randomUUID().toString(),
            name = "ST-01 · Entrata",
            type = Amounts.TYPE_INCOME,
            transferGroupId = "st-01-transfer",
        )
        val updated = out.copy(notes = "Nota salvata mentre la riga era aperta")
        val rows = listOf(updated, incoming)
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.upsertTransactions(rows)
        }
        try {
            val write = rule.runOnIdle {
                ViewModelProvider(rule.activity)[AppViewModel::class.java].toggleDone(out)
            }
            runBlocking { write.join() }
            val ids = rows.map { it.id }.toSet()
            val saved = runBlocking { dao.transactions().filter { it.id in ids }.toSet() }
            assertEquals(rows.map { it.copy(isDone = true) }.toSet(), saved)
        } finally {
            runBlocking { dao.deleteTransactions(rows.map { it.id }) }
        }
    }

    @Test
    fun groupedOperationsRequireOneCoherentTransferPair() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val out = TransactionEntity(
            name = "Uscita",
            type = Amounts.TYPE_EXPENSE,
            amountCents = 2_500,
            date = System.currentTimeMillis(),
            isDone = false,
            isTransfer = true,
            transferGroupId = "AMBIGUOUS-TRANSFER",
        )
        val credit = out.copy(
            id = java.util.UUID.randomUUID().toString(),
            type = Amounts.TYPE_INCOME,
            transferGroupId = out.transferGroupId.lowercase(),
        )
        val unrelated = out.copy(id = java.util.UUID.randomUUID().toString(), name = "Spesa", isTransfer = false)
        val rows = listOf(out, credit, unrelated)
        val ids = rows.map { it.id }
        runBlocking {
            dao.upsertTransactions(rows)
            try {
                dao.setTransactionDone(out.id, true)
                assertEquals(emptyList<TransactionEntity>(), dao.deleteConfirmedTransfer(out.id, credit.id))
                val renamed = listOf(out, credit).map { it.copy(name = "Altro titolo") }
                assertEquals(false, dao.updateExistingTransfer(renamed[0], renamed[1]))
                assertEquals(rows.toSet(), dao.transactions().filter { it.id in ids }.toSet())

                dao.delete(unrelated)
                assertTrue(dao.updateExistingTransfer(renamed[0], renamed[1]))
                dao.setTransactionDone(out.id, true)
                val completed = renamed.map { it.copy(isDone = true) }.toSet()
                assertEquals(completed, dao.deleteConfirmedTransfer(out.id, credit.id).toSet())
                assertTrue(dao.transactions().none { it.id in ids })
            } finally {
                dao.deleteTransactions(ids)
            }
        }
    }

    @Test
    fun reschedulingAnOverdueExpensePreservesAnEditMadeAfterTheCalendarOpened() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val zone = ZoneId.systemDefault()
        val tomorrow = LocalDate.now(zone).plusDays(1)
        val expense = TransactionEntity(
            name = "ST-07 · Fissa scaduta",
            type = Amounts.TYPE_EXPENSE,
            amountCents = 1937,
            date = tomorrow.minusDays(2).atTime(12, 0).atZone(zone).toInstant().toEpochMilli(),
            isDone = false,
            isFixed = true,
        )
        val edited = expense.copy(notes = "Nota salvata mentre il calendario era aperto")
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.upsert(edited)
        }
        try {
            val write = rule.runOnIdle {
                ViewModelProvider(rule.activity)[AppViewModel::class.java].rescheduleTransaction(expense, tomorrow, zone)
            }
            runBlocking { write.join() }
            val rescheduled = edited.copy(date = tomorrow.atTime(12, 0).atZone(zone).toInstant().toEpochMilli())
            assertEquals(rescheduled, runBlocking {
                dao.transactions().single { it.id == expense.id }
            })
            val confirmed = rescheduled.copy(isDone = true)
            runBlocking { dao.upsert(confirmed) }
            val staleWrite = rule.runOnIdle {
                ViewModelProvider(rule.activity)[AppViewModel::class.java].rescheduleTransaction(expense, tomorrow.plusDays(2), zone)
            }
            runBlocking { staleWrite.join() }
            assertEquals(confirmed, runBlocking { dao.transactions().single { it.id == expense.id } })
        } finally {
            runBlocking { dao.delete(expense) }
        }
    }

    private fun capture(state: String) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val mode = InstrumentationRegistry.getArguments().getString("st01Mode") ?: return
        rule.waitForIdle()
        instrumentation.waitForIdleSync()
        val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        val directory = File(instrumentation.targetContext.cacheDir, "st01").apply { mkdirs() }
        File(directory, "android-$mode-$state.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }
}
