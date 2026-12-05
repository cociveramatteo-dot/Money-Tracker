package com.bucktrail.android.banknotif

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.ui.BankLinkedAccountsModal
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.ui.forms.AddAccountForm
import com.bucktrail.android.ui.theme.BucktrailTheme
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.math.BigDecimal
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class BankNotificationConnectionUiTest {
    @get:Rule val rule = createComposeRule()
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private fun text(id: Int) = rule.onNodeWithText(context.getString(id))

    @Test
    fun accountsAndCatalogShareConnectionAndReceptionSetting() {
        val file = File(context.cacheDir, "${UUID.randomUUID()}.json")
        val store = BankInboxStore(file) { emptyList() }
        val account = AccountEntity(id = "current", name = "Conto Corrente")
        rule.setContent {
            BucktrailTheme {
                var catalog by remember { mutableStateOf(false) }
                var form by remember { mutableStateOf(true) }
                TextButton(onClick = { form = true }) { Text("Apri conto") }
                if (form && !catalog) {
                    AddAccountForm(
                        account, BigDecimal.ZERO, false, null, emptyList(), "EUR",
                        onSave = { request -> request.bankConnection?.let { store.saveConnection(account.id, it) } ?: true },
                        onClose = { form = false },
                        bankStore = store,
                        onOpenBankSetup = {},
                        onManageBankConnection = { catalog = true },
                    )
                }
                if (catalog) {
                    BankLinkedAccountsModal(
                        store, listOf(account), account.id, { store.saveAccountLink(it, requiresEnabled = true) },
                        store::saveConnection, {},
                        onDismiss = { catalog = false },
                    )
                }
            }
        }

        val toggle = rule.onNodeWithTag("toggle_accountBankNotif")
        toggle.performScrollTo().assertIsNotEnabled().assertIsOff()
        rule.onNodeWithTag("bank_connection_open_reception").performScrollTo()
        capture("s83c-android-ricezione-bloccata")
        rule.onNodeWithTag("bank_connection_open_reception").performScrollTo().performClick()
        // The global control is a separate switch inside the settings row.
        rule.onNode(isToggleable() and isEnabled() and hasAnyAncestor(hasTestTag("bank_receiveNotifications"))).performClick()
        text(R.string.chiudi).performClick()

        toggle.performScrollTo().assertIsEnabled().assertIsOff()
        rule.onNodeWithTag("bank_connection_manage").performScrollTo()
        capture("s83c-android-spento")
        toggle.performClick()
        rule.onNodeWithTag("bank_connection_bank").performScrollTo().performClick()
        rule.onNodeWithText("UniCredit").performScrollTo().performClick()
        text(R.string.bank_connection_waiting).performScrollTo()
        rule.onNodeWithTag("btn_accountBankNotifActivate").performScrollTo()
        capture("s83c-android-in-attesa")
        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()
        rule.onNodeWithText("Apri conto").performClick()
        val manage = rule.onNodeWithTag("bank_connection_manage")
        manage.performScrollTo().performClick()
        text(R.string.bank_connection_waiting).assertExists()

        runBlocking {
            store.ingest(
                NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, "com.unicredit", "UniCredit",
                    "", "", "Avviso di prova", System.currentTimeMillis() / 1000),
                fromListener = true,
            )
        }
        text(R.string.bank_connection_connected).assertExists()
        toggle.performScrollTo().performClick()
        text(R.string.bank_connection_off).assertExists()
        InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("input keyevent 4").close()
        text(R.string.bank_connection_off).performScrollTo()
        toggle.performScrollTo().assertIsOff().performClick()
        text(R.string.bank_connection_connected).performScrollTo()
        rule.onNodeWithTag("btn_saveAccount").performScrollTo()
        capture("s83c-android-collegato")

        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()
        rule.onNodeWithText("Apri conto").performClick()
        manage.performScrollTo().performClick()
        text(R.string.bank_connection_connected).assertExists()
    }

    private fun capture(name: String) {
        rule.waitForIdle()
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val output = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir")
        val folder = output?.let(::File) ?: File(instrumentation.targetContext.filesDir, "s83c")
        check(folder.isDirectory || folder.mkdirs())
        val automation = instrumentation.uiAutomation
        automation.waitForIdle(450, 3_000)
        checkNotNull(automation.takeScreenshot()).also { bitmap ->
            File(folder, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            bitmap.recycle()
        }
    }
}
