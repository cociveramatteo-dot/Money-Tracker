package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.auth.PasswordChangeFailure
import com.bucktrail.android.ui.screens.ChangePasswordDialog
import com.bucktrail.android.ui.theme.BucktrailTheme
import java.io.File
import kotlinx.coroutines.delay
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Cambio password: criteri in tempo reale, «Conferma» spento finché non è tutto giusto, errore e successo. Salva i mockup. */
@RunWith(AndroidJUnit4::class)
class ChangePasswordUiTest {
    @get:Rule val rule = createComposeRule()
    private var sentReset: String? = null

    private fun show(hasPassword: Boolean = true) = rule.setContent {
        BucktrailTheme {
            ChangePasswordDialog(
                email = "matteo@esempio.it", hasPassword = hasPassword,
                onChange = { cur, _ -> delay(300); if (cur == "Vecchia-1") null else PasswordChangeFailure.WrongCurrent },
                onSendReset = { sentReset = it }, onClose = {},
            )
        }
    }

    private fun shot(name: String) {
        val inst = InstrumentationRegistry.getInstrumentation()
        rule.waitForIdle(); inst.waitForIdleSync(); Thread.sleep(500)
        val bmp = checkNotNull(inst.uiAutomation.takeScreenshot())
        val dir = File(inst.targetContext.cacheDir, "pwd").apply { mkdirs() }
        File(dir, "android-$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bmp.recycle()
    }

    @Test fun criteriaMismatchWrongCurrentThenSuccess() {
        show()
        rule.onNodeWithTag("btn_changePwdConfirm").assertIsNotEnabled()
        shot("02-vuoto")
        rule.onNodeWithTag("field_changePwdCurrent").performTextInput("Sbagliata-1")
        rule.onNodeWithTag("field_changePwdNew").performTextInput("ciao12")
        rule.onNodeWithTag("field_changePwdRepeat").performTextInput("ciao")
        rule.onNodeWithTag("changePwd_mismatch").assertExists()
        rule.onNodeWithTag("btn_changePwdConfirm").assertIsNotEnabled()
        shot("03-criteri-parziali")

        rule.onNodeWithTag("field_changePwdNew").performTextReplacement("Ciao-1234")
        rule.onNodeWithTag("field_changePwdRepeat").performTextReplacement("Ciao-1234")
        rule.onNodeWithTag("btn_changePwdConfirm").assertIsEnabled()
        // occhio: la password si vede
        rule.onNodeWithTag("field_changePwdNew_toggle").performClick()
        shot("04-pronto")
        rule.onNodeWithTag("btn_changePwdConfirm").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTagCount("changePwd_error") > 0 }
        shot("05-attuale-errata")

        rule.onNodeWithTag("field_changePwdCurrent").performTextReplacement("Vecchia-1")
        rule.onNodeWithTag("btn_changePwdConfirm").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTagCount("changePwd_done") > 0 }
        Thread.sleep(1_000)
        shot("06-fatto")
    }

    @Test fun forgotPasswordOpensTheSheetWithTheAccountEmailAndSendsTheLink() {
        show()
        rule.onNodeWithTag("btn_changePwdForgot").performClick()
        rule.waitUntil(3_000) { rule.onAllNodesWithTagCount("field_resetEmail") > 0 }
        shot("07-password-dimenticata")
        rule.onNodeWithTag("alertConfirm").performClick()
        rule.waitUntil(3_000) { sentReset != null }
        assertEquals("matteo@esempio.it", sentReset)
    }

    @Test fun accountWithoutAPasswordGetsTheSetPasswordPanel() {
        show(hasPassword = false)
        rule.onNodeWithTag("btn_changePwdSocialSend").performClick()
        rule.waitUntil(3_000) { sentReset != null }
        shot("08-account-social")
    }

    private fun androidx.compose.ui.test.junit4.ComposeContentTestRule.onAllNodesWithTagCount(tag: String) =
        onAllNodes(androidx.compose.ui.test.hasTestTag(tag)).fetchSemanticsNodes().size
}
