package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class OverdueEndOfMonthUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun newAndExistingOptionsAreVisibleAndMonthEndIsSaved() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.prefs.setOverdueConfirmDelay("next_day")
            app.setDemoMode(true)
        }

        val monthEnd = rule.activity.getString(R.string.overdue_delay_end_of_month)
        val nextMonth = rule.activity.getString(R.string.overdue_delay_next_month)
        val picker = rule.onNodeWithTag("settings_overdueDelay")
        val settings = rule.onNodeWithTag("btn_openSettings")
        settings.performClick()
        picker.performScrollTo().performClick()
        rule.onNodeWithText(nextMonth).assertIsDisplayed()
        rule.onNodeWithText(monthEnd).assertIsDisplayed()
        capture("menu")
        rule.onNodeWithText(monthEnd).performSemanticsAction(SemanticsActions.OnClick)
        runBlocking {
            withTimeout(5_000) {
                app.prefs.state.first { it.overdueConfirmDelay == "end_of_month" }
            }
        }
        picker.assertIsDisplayed().assertTextContains(monthEnd)

        rule.onNodeWithTag("btn_closeSettings").performClick()
        settings.performClick()
        picker.performScrollTo().assertIsDisplayed().assertTextContains(monthEnd)
        capture("selected")
    }

    private fun capture(screen: String) {
        val label = InstrumentationRegistry.getArguments().getString("r18Mode") ?: return
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        rule.waitForIdle()
        instrumentation.waitForIdleSync()
        val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        val dir = File(rule.activity.cacheDir, "r18").apply { mkdirs() }
        File(dir, "android-$screen-$label.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }
}
