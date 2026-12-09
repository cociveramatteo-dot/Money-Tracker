package com.bucktrail.android.banknotif

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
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
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import org.junit.Assert.assertTrue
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

@org.junit.Ignore("ARCHIVIATO S-93a (2026-12-09): notifiche bancarie generiche archiviate per il lancio 1.0 (BankFeatureFlags.genericNotificationsEnabled = false)")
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
                        onSave = { request -> request.bankConnection?.let { store.saveConnection(account.id, it, request.allowBankReading, request.bankLinks) } ?: true },
                        onClose = { form = false },
                        bankStore = store,
                        onOpenBankSetup = {},
                        onManageBankConnection = { catalog = true },
                    )
                }
                if (catalog) {
                    BankLinkedAccountsModal(
                        store, listOf(account), account.id, { store.saveAccountLink(it, requiresEnabled = true) },
                        { id, update, allow -> store.saveConnection(id, update, allow) }, {},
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
        capture("s83c-android-consenso-lettura")
        rule.onNodeWithTag("bank_connection_cancel_reading").performClick()
        assertTrue(store.state.value.allowedPackages.isEmpty())
        rule.onNodeWithTag("bank_connection_bank").performScrollTo().performClick()
        rule.onNodeWithText("UniCredit").performScrollTo().performClick()
        rule.onNodeWithTag("bank_connection_allow_reading").performClick()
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
        val link = BankAccountLink(sourceId = "com.unicredit", kind = BankIdentifierKind.CARD,
            suffix = "2813", accountId = account.id, verified = true)
        runBlocking { assertTrue(store.saveAccountLink(link, requiresEnabled = true)) }
        val linkRow = rule.onNodeWithTag("bank_account_link_${link.id}")
        rule.onNodeWithText(context.getString(R.string.bank_accounts_verified), substring = true).assertExists()
        toggle.performScrollTo().performClick()
        text(R.string.bank_connection_off).assertExists()
        rule.onNodeWithText(context.getString(R.string.bank_accounts_disabled), substring = true).assertExists()
        linkRow.performScrollTo().performClick()
        rule.onNodeWithTag("bank_accounts_link_enabled").performScrollTo().assertIsNotEnabled().assertIsOff()
        val back = rule.onNodeWithTag("bank_accounts_back_to_connection")
        back.performScrollTo()
        capture("s83c-android-associazione-bloccata")
        back.performClick()
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss))
            .performSemanticsAction(SemanticsActions.Dismiss) { dismiss -> dismiss() }
        rule.waitUntil(5_000) { rule.onAllNodes(hasTestTag("btn_saveAccount")).fetchSemanticsNodes().isNotEmpty() }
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

    @Test
    fun newAccountCanStageAssociationBeforeItExists() {
        val store = BankInboxStore(File(context.cacheDir, "${UUID.randomUUID()}.json")) { emptyList() }
        runBlocking {
            store.setEnabled(true)
            store.setAllowedPackages(setOf("com.unicredit"))
        }
        rule.setContent {
            BucktrailTheme {
                var form by remember { mutableStateOf(true) }
                if (form) AddAccountForm(
                    null, BigDecimal.ZERO, false, null, emptyList(), "EUR",
                    onSave = { request ->
                        store.saveConnection(request.account.id, checkNotNull(request.bankConnection),
                            request.allowBankReading, request.bankLinks)
                    },
                    onClose = { form = false },
                    bankStore = store,
                    onOpenBankSetup = {},
                )
            }
        }
        rule.onNodeWithTag("tf_accountName").performScrollTo().performTextInput("Nuovo test")
        rule.onNodeWithTag("toggle_accountBankNotif").performScrollTo().performClick()
        rule.onNodeWithTag("bank_connection_bank").performScrollTo().performClick()
        rule.onNodeWithText("UniCredit").performScrollTo().performClick()
        rule.onNodeWithTag("bank_connection_manage").performScrollTo().performClick()
        rule.onNodeWithTag("bank_addAccountLink").performScrollTo().performClick()
        text(R.string.bank_accounts_suffix).performScrollTo().performTextInput("2813")
        text(R.string.bank_accounts_verify).performClick()
        rule.onNodeWithText(context.getString(R.string.bank_accounts_verified), substring = true).assertExists()
        assertTrue(store.state.value.accountConnections.isEmpty())
        assertTrue(store.state.value.accountLinks.isEmpty())
        capture("s83c-android-associazione-nuovo-conto")
        text(R.string.chiudi).performClick()
        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()
        rule.waitUntil(5_000) { store.state.value.activeAccountLinks.size == 1 }
        val saved = store.state.value.activeAccountLinks.single()
        assertTrue(store.state.value.connection(saved.accountId).enabled)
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
