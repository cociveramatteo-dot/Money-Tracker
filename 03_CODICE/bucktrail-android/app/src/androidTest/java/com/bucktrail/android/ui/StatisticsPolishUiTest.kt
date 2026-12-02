package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class StatisticsPolishUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun localizedMonthRangeCanBeSelected() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
        }
        rule.onNodeWithTag("tab_statistiche").performClick()
        val range = rule.onNodeWithTag("statistics_range_12")
        val label = rule.activity.getString(R.string.statistics_range_months, 12)
        range.performScrollTo().assertIsDisplayed().assertTextContains(label)
        range.performClick().assertIsSelected()

        val labelMode = InstrumentationRegistry.getArguments().getString("r19Mode") ?: return
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        rule.waitForIdle()
        instrumentation.waitForIdleSync()
        val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        val dir = File(app.cacheDir, "r19").apply { mkdirs() }
        File(dir, "android-statistics-$labelMode.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }
}
