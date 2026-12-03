package com.bucktrail.android.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.store.AccessState
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ReadOnlyUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun expiredAccessShowsPaywallBeforeOpeningWritableForms() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.database.dao()
        val account = AccountEntity(name = "ST · Solo lettura")
        val expense = TransactionEntity(
            accountId = account.id, name = "ST · Movimento sola lettura",
            amountCents = 1937, type = Amounts.TYPE_EXPENSE, date = System.currentTimeMillis(),
        )
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
            dao.upsert(account)
            dao.upsert(expense)
        }
        try {
            rule.runOnIdle { app.entitlements.setDebugForceState(AccessState.Expired) }
            val close = rule.onNodeWithTag("store_paywall_close")
            if (close.isDisplayed()) close.performClick()
            for ((tab, deniedForm) in listOf(
                "tab_home" to "btn_cancelAddTransaction",
                "tab_movimenti" to "btn_cancelAddTransaction",
                "tab_pianifica" to "tf_budgetLimit",
                "tab_conti" to "tf_accountName",
            )) {
                rule.onNodeWithTag(tab).performClick()
                rule.onNodeWithTag("fabButton").performClick()
                expectPaywall(deniedForm)
            }

            val accounts = rule.onNodeWithTag("accountRow_${account.name}")
            accounts.performScrollTo().performClick()
            expectPaywall("tf_accountName")

            rule.onNodeWithTag("tab_pianifica").performClick()
            rule.onNodeWithText(rule.activity.getString(R.string.obiettivi)).performClick()
            rule.onNodeWithTag("fabButton").performClick()
            expectPaywall("tf_goalName")
            assertEquals(expense, runBlocking { dao.transactions().single { it.id == expense.id } })
        } finally {
            rule.runOnIdle {
                app.fullAccessGate.dismissPaywall()
                app.entitlements.setDebugForceState(null)
            }
            runBlocking { dao.delete(account) }
        }
    }

    private fun expectPaywall(deniedForm: String) {
        rule.onNodeWithTag("store_paywall_sheet").assertIsDisplayed()
        rule.onNodeWithTag(deniedForm).assertDoesNotExist()
        captureStressScreen("st06", deniedForm)
        rule.onNodeWithTag("store_paywall_close").performClick()
    }
}
