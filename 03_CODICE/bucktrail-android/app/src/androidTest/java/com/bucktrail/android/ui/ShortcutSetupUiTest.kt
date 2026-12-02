package com.bucktrail.android.ui

import android.graphics.Bitmap
import android.view.KeyEvent
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.DemoSeeder
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ShortcutSetupUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun accountActivationOpensBankDisclosureAndSettingsOfferQuickAddTile() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }

        rule.onNodeWithTag("tab_conti").performClick()
        val account = SemanticsMatcher("account row") {
            it.config.contains(SemanticsProperties.TestTag) &&
                it.config[SemanticsProperties.TestTag].startsWith("accountRow_")
        }
        rule.waitUntil(10_000) { rule.onAllNodes(account).fetchSemanticsNodes().isNotEmpty() }
        rule.onAllNodes(account)[0].performScrollTo().performClick()
        rule.onNodeWithTag("toggle_accountBankNotif").performScrollTo().performClick()
        rule.onNodeWithTag("btn_accountBankNotifActivate").performScrollTo().assertIsDisplayed()
        capture("account")
        rule.onNodeWithTag("btn_accountBankNotifActivate").performClick()

        val disclosure = rule.activity.getString(R.string.bank_notif_android_disclosure_title)
        val chooseApps = rule.activity.getString(R.string.bank_notif_android_choose_apps)
        rule.onNodeWithText(disclosure).assertIsDisplayed()
        capture("bank-consent")
        rule.onNodeWithText(chooseApps).performScrollTo().assertIsDisplayed()
        capture("choose-banks")

        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        rule.onNodeWithTag("btn_cancelAddAccount").performClick()
        rule.onNodeWithTag("btn_openSettings").performClick()
        rule.onNodeWithTag("btn_addTile").performScrollTo().assertIsDisplayed()
        capture("quick-settings")
    }

    private fun capture(screen: String) {
        val label = InstrumentationRegistry.getArguments().getString("r17Mode") ?: return
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        rule.waitForIdle()
        instrumentation.waitForIdleSync()
        val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
        val dir = File(rule.activity.cacheDir, "r17").apply { mkdirs() }
        File(dir, "android-$screen-$label.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }
}
