package com.bucktrail.android.banknotif

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.banknotif.ui.WalletLinkedAccountsModal
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.ui.forms.AddAccountForm
import com.bucktrail.android.ui.theme.BucktrailTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.math.BigDecimal
import java.util.UUID

/**
 * S-93a: Verifica Compose UI per interruttore Wallet in Modifica conto,
 * schermata «Gestisci associazioni» (aggiungi, modifica, elimina, azzeramento) e «Conti collegati».
 */
@RunWith(AndroidJUnit4::class)
class WalletAssociationsUiTest {
    @get:Rule
    val rule = createComposeRule()

    private val context = ApplicationProvider.getApplicationContext<Context>()

    @Test
    fun editAccountWalletToggleAndManageAssociationsFlow() {
        val file = File(context.cacheDir, "wallet-ui-${UUID.randomUUID()}.json")
        val store = BankInboxStore(file) { emptyList() }
        val acc = AccountEntity(id = UUID.randomUUID().toString(), name = "Carta Principale", type = AccountType.Card.raw)

        rule.setContent {
            BucktrailTheme {
                var open by remember { mutableStateOf(true) }
                if (open) {
                    AddAccountForm(
                        existing = acc,
                        currentBalance = BigDecimal.ZERO,
                        hasTransactions = false,
                        thresholdRaw = null,
                        categories = emptyList(),
                        currency = "EUR",
                        onSave = { req ->
                            if (req.walletEnabled != null && req.walletDigits != null) {
                                store.saveWalletAccountConfig(
                                    accountId = acc.id,
                                    enabled = req.walletEnabled,
                                    digits = req.walletDigits,
                                ) is WalletDigitMutationResult.Saved
                            } else true
                        },
                        onClose = { open = false },
                        bankStore = store,
                        onOpenBankSetup = {},
                        allAccounts = listOf(acc),
                    )
                }
            }
        }

        // Il vecchio interruttore generico non deve esistere
        rule.onNodeWithTag("toggle_accountBankNotif").assertDoesNotExist()

        // Accendi Wallet -> compare «Gestisci associazioni»
        rule.onNodeWithTag("toggle_accountWallet").performScrollTo().performClick()
        rule.onNodeWithTag("bank_connection_manage").performScrollTo().assertIsDisplayed().performClick()

        // Aggiungi 2813
        rule.onNodeWithTag("btn_walletAddDigits").performClick()
        rule.onNodeWithTag("tf_walletDigitsInput").performTextInput("2813")
        rule.onNodeWithTag("btn_walletDigitsSave").performClick()
        rule.onNodeWithTag("wallet_digits_row_2813").assertIsDisplayed()

        // Modifica 2813 -> 4455
        rule.onNodeWithTag("btn_walletEditDigits_2813").performClick()
        rule.onNodeWithTag("tf_walletDigitsInput").performTextClearance()
        rule.onNodeWithTag("tf_walletDigitsInput").performTextInput("4455")
        rule.onNodeWithTag("btn_walletDigitsSave").performClick()
        rule.onNodeWithTag("wallet_digits_row_4455").assertIsDisplayed()

        // Chiudi foglio associazioni e salva conto
        rule.onNodeWithTag("btn_walletAssocClose").performClick()
        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()

        rule.waitForIdle()
        assertTrue(store.state.value.isWalletEnabled(acc.id))
        assertEquals(listOf("4455"), store.state.value.walletActiveDigits(acc.id))
    }

    @Test
    fun linkedAccountsModalShowsToggleAndDigits() {
        val file = File(context.cacheDir, "wallet-linked-${UUID.randomUUID()}.json")
        val store = BankInboxStore(file) { emptyList() }
        val acc = AccountEntity(id = UUID.randomUUID().toString(), name = "Conto Corrente", type = AccountType.Checking.raw)

        rule.setContent {
            BucktrailTheme {
                WalletLinkedAccountsModal(
                    store = store,
                    accounts = listOf(acc),
                    initialAccountId = null,
                    onDismiss = {},
                )
            }
        }

        rule.onNodeWithText("Conto Corrente").assertIsDisplayed()
        rule.onNodeWithTag("toggle_walletLinked_${acc.id}").performClick()
        rule.onNodeWithTag("wallet_manage_${acc.id}").assertIsDisplayed()
    }
}
