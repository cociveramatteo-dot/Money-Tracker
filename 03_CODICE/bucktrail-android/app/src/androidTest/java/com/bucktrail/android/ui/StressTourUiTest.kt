package com.bucktrail.android.ui

import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Giro visivo dello stress test (2026-12-10). Lingua/tema/scala font si impostano con adb; `-e stressMode <nome>` dà il nome agli screenshot. */
@RunWith(AndroidJUnit4::class)
class StressTourUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private fun shot(step: String) {
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(1_000)
        rule.waitForIdle()
        val mode = androidx.test.platform.app.InstrumentationRegistry.getArguments().getString("stressMode") ?: "x"
        val ui = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().uiAutomation
        fun run(cmd: String) = android.os.ParcelFileDescriptor.AutoCloseInputStream(ui.executeShellCommand(cmd)).use { it.readBytes() }
        run("mkdir -p /data/local/tmp/stress")
        run("screencap -p /data/local/tmp/stress/$mode-$step.png")
    }

    @Test
    fun visualTour() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking { app.prefs.setNotifications(false); app.setDemoMode(true) }
        rule.waitForIdle()
        for (tab in listOf("home", "movimenti", "statistiche", "pianifica", "conti")) {
            rule.onNodeWithTag("tab_$tab").performClick()
            Thread.sleep(1500)
            shot(tab)
        }
        rule.onNodeWithTag("tab_movimenti").performClick()
        rule.onNodeWithTag("fabButton").performClick()
        Thread.sleep(1000)
        shot("fab-menu")
        rule.onNodeWithTag("btn_openSettings").performClick()
        Thread.sleep(1500)
        shot("impostazioni")
    }
}
