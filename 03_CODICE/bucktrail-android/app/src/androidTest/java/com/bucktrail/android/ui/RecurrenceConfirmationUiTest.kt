package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.R
import com.bucktrail.android.data.RecurringOps
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.domain.Occurrence
import com.bucktrail.android.ui.components.DeleteConfirmationBuilder
import com.bucktrail.android.ui.screens.RecurrenceEditorSheet
import com.bucktrail.android.ui.theme.BucktrailTheme
import java.io.File
import java.math.BigDecimal
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class RecurrenceConfirmationUiTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun eachScopeOpensTheR09AlertAndCancellationKeepsTheEditor() {
        val zone = ZoneOffset.UTC
        val series = RecurringRuleEntity(
            name = "Serie R28 17% • Überprüfung",
            type = "Uscita",
            category = "Casa",
            categoryIcon = "house",
            amountCents = 1250,
            frequency = "settimanale",
            startDate = Instant.parse("2026-12-15T12:00:00Z").toEpochMilli(),
        )
        val occurrence = Occurrence(
            UUID.fromString(series.id), "2026-12-29", Instant.parse("2026-12-29T12:00:00Z"),
            Instant.parse("2026-12-31T12:00:00Z"), BigDecimal("12.50"), "Override", series.category,
            series.categoryIcon, series.type, null, false, "", true,
        )
        val selection = RecurringOps.Selection(series, occurrence)
        val applied = mutableListOf<RecurringOps.Action>()
        rule.setContent {
            BucktrailTheme {
                RecurrenceEditorSheet(
                    selection, emptyList(), emptyList(), zone,
                    apply = { applied.add(it); AppViewModel.RecurrenceResult.Ok },
                    onClose = {},
                )
            }
        }
        val res = InstrumentationRegistry.getInstrumentation().targetContext.resources
        val picker = rule.onNodeWithTag("recurrence_scope")
        val scenarios = listOf(
            Triple("btn_deleteRecurrence", RecurringOps.Action.Delete(RecurringOps.Scope.OnlyThis), "only"),
            Triple("btn_deleteRecurrence", RecurringOps.Action.Delete(RecurringOps.Scope.Following), "following"),
            Triple("btn_deleteRecurrence", RecurringOps.Action.Delete(RecurringOps.Scope.All), "all"),
            Triple("btn_terminateFrom", RecurringOps.Action.Terminate(false), "from"),
            Triple("btn_terminateAfter", RecurringOps.Action.Terminate(true), "after"),
            Triple("btn_skipMonth", RecurringOps.Action.SkipMonth, "month"),
        )
        for ((index, scenario) in scenarios.withIndex()) {
            val (tag, action, screenshot) = scenario
            if (index in 1..2) {
                picker.performScrollTo().performClick()
                rule.onNodeWithTag("recurrence_scope_option_$index").performClick()
            }
            rule.onNodeWithTag(tag).performScrollTo().performClick()
            rule.onNodeWithTag("alert_deleteRecurrence").assertIsDisplayed()
            val expected = checkNotNull(DeleteConfirmationBuilder.recurrence(selection, action, zone, res) {})
            rule.onNodeWithText(expected.message).assertIsDisplayed()
            val confirm = rule.onNodeWithTag("alertConfirm")
            confirm.assertIsDisplayed()
            capture(screenshot)
            if (index == scenarios.lastIndex) {
                confirm.performClick()
            } else {
                // Il Dialog è la sola finestra attiva e contiene Annulla.
                rule.onNode(hasText(res.getString(R.string.annulla)) and hasAnyAncestor(hasTestTag("alert_deleteRecurrence")))
                    .performClick()
                rule.onNodeWithTag("alert_deleteRecurrence").assertDoesNotExist()
                rule.runOnIdle { assertEquals(emptyList<RecurringOps.Action>(), applied) }
            }
        }
        rule.runOnIdle { assertEquals(listOf(RecurringOps.Action.SkipMonth), applied) }
    }

    private fun capture(name: String) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val mode = InstrumentationRegistry.getArguments().getString("r28Mode") ?: return
        rule.waitForIdle()
        instrumentation.waitForIdleSync()
        // The native dialog window transitions outside the Compose test clock.
        Thread.sleep(350)
        val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        val directory = File(instrumentation.targetContext.cacheDir, "r28").apply { mkdirs() }
        File(directory, "android-$name-$mode.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }
}
