package com.bucktrail.android.ui

import android.graphics.Bitmap
import android.view.KeyEvent
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.isDisplayed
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
import com.bucktrail.android.domain.AccountType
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
            // S-83c: i collegamenti si attivano solo con «Ricevi bozze» acceso.
            app.bankInboxStore.setEnabled(true)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }

        rule.onNodeWithTag("tab_conti").performClick()
        val account = SemanticsMatcher("account row") {
            it.config.contains(SemanticsProperties.TestTag) &&
                it.config[SemanticsProperties.TestTag].startsWith("accountRow_")
        }
        rule.waitUntil(10_000) { rule.onAllNodes(account).fetchSemanticsNodes().isNotEmpty() }
        // S-83c: i contanti non hanno più il collegamento bancario, si apre un conto non contante.
        val bankAccountName = runBlocking {
            app.demoDatabase.dao().accounts().first { !it.isArchived && AccountType.from(it.type) != AccountType.Cash }.name
        }
        rule.onNodeWithTag("accountRow_$bankAccountName").performScrollTo().performClick()
        rule.onNodeWithTag("toggle_accountBankNotif").performScrollTo().performClick()
        // S-83c: la guida compare solo dopo aver scelto la banca.
        rule.onNodeWithTag("bank_connection_bank").performScrollTo().performClick()
        rule.onNodeWithText("UniCredit").performScrollTo().performClick()
        val consent = rule.onNodeWithTag("bank_connection_allow_reading")
        if (consent.isDisplayed()) consent.performClick()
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
