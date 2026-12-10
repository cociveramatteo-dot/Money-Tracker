package com.bucktrail.android.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.AuditRestoreCodec
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.HomeAccountSortMode
import com.bucktrail.android.store.AccessState
import com.bucktrail.android.store.FullAccessReason
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class RefinementMenusUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()
    private val app get() = rule.activity.application as BucktrailApplication

    @Test
    fun homeOrderingPersistsAcrossActivityRecreation() {
        val previous = runBlocking { app.prefs.state.first().homeAccountSortMode }
        runBlocking {
            app.prefs.setNotifications(false)
            app.prefs.setHomeAccountSortMode(HomeAccountSortMode.CUSTOM.raw)
            app.setDemoMode(true)
        }
        try {
            rule.onNodeWithTag("btn_homeAccountOrder").performScrollTo().performClick()
            rule.onNodeWithTag("homeSort_custom").assertIsSelected()
            val name = rule.onNodeWithTag("homeSort_name")
            name.performClick()
            name.assertIsSelected()
            name.performClick()
            val balance = rule.onNodeWithTag("homeSort_balance")
            balance.performClick()
            balance.assertIsSelected()
            balance.performClick()
            captureStressScreen("rifiniture", "home-order")
            rule.onNodeWithTag("btn_doneHomeAccounts").performClick()
            rule.waitUntil(5_000) {
                runBlocking { app.prefs.state.first().homeAccountSortMode == HomeAccountSortMode.BALANCE_ASC.raw }
            }
            rule.activityRule.scenario.recreate()
            rule.onNodeWithTag("btn_homeAccountOrder").performScrollTo().performClick()
            balance.assertIsSelected()
            rule.onNodeWithTag("homeSort_custom").performClick().assertIsSelected()
            rule.onNodeWithTag("btn_doneHomeAccounts").performClick()
            rule.waitUntil(5_000) {
                runBlocking { app.prefs.state.first().homeAccountSortMode == HomeAccountSortMode.CUSTOM.raw }
            }
        } finally {
            runBlocking { app.prefs.setHomeAccountSortMode(previous) }
        }
    }

    @Test
    fun settingsShowsBankBetweenDemoAndShortcutsAndCurrentVersion() {
        // Voce «Notifiche banca» archiviata per la 1.0 (S-93a): il test torna attivo con il flag.
        assumeTrue(com.bucktrail.android.banknotif.BankFeatureFlags.genericNotificationsEnabled)
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
        }
        rule.onNodeWithTag("btn_openSettings").performClick()
        val bank = rule.onNodeWithText(rule.activity.getString(R.string.bank_notif_settings_section))
        val demo = rule.onNodeWithTag("toggle_demoMode")
        val shortcuts = rule.onNodeWithText(rule.activity.getString(R.string.scorciatoie_sezione), ignoreCase = true)
        val version = rule.onNodeWithText("2.0 (3)")
        bank.performScrollTo().assertIsDisplayed()
        assertTrue(demo.getUnclippedBoundsInRoot().top < bank.getUnclippedBoundsInRoot().top)
        assertTrue(bank.getUnclippedBoundsInRoot().top < shortcuts.getUnclippedBoundsInRoot().top)
        captureStressScreen("rifiniture", "settings-bank")
        version.performScrollTo().assertIsDisplayed()
        captureStressScreen("rifiniture", "settings-version")
        rule.onNodeWithTag("btn_closeSettings").performClick()
    }

    @Test
    fun restoringAnEditedMovementThroughAuditWritesTheOriginalValue() {
        val dao = app.database.dao()
        val expense = TransactionEntity(
            name = "ST · Prima della modifica",
            amountCents = 1937,
            type = Amounts.TYPE_EXPENSE,
            date = System.currentTimeMillis(),
        )
        val updated = expense.copy(name = "ST · Dopo la modifica", amountCents = 4289)
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
        }
        rule.runOnIdle {
            app.entitlements.setDebugForceState(AccessState.Full(FullAccessReason.DEMO))
        }
        try {
            runBlocking { dao.upsert(expense) }
            rule.waitUntil(5_000) {
                app.auditLog.readAll().any { it.action == "created" && it.summary.contains(expense.name) }
            }
            runBlocking { dao.upsert(updated) }
            fun restoreEntry() = app.auditLog.readAll().firstOrNull {
                it.action == "updated" && it.restoreJson == AuditRestoreCodec.encodeTransaction(expense)
            }
            rule.waitUntil(5_000) { restoreEntry() != null }
            rule.onNodeWithTag("btn_openSettings").performClick()
            rule.onNodeWithTag("btn_auditLog").performScrollTo().performClick()
            rule.onNodeWithTag("audit_restore_${checkNotNull(restoreEntry()).id}").performScrollTo().performClick()
            val confirm = rule.onNodeWithTag("alertConfirm")
            confirm.assertIsDisplayed()
            captureStressScreen("rifiniture", "audit-restore")
            confirm.performClick()
            rule.waitUntil(5_000) {
                runBlocking { dao.transactions().singleOrNull { it.id == expense.id } == expense }
            }
            assertTrue(app.auditLog.readAll().any { it.action == "restored" && it.summary.contains(expense.name) })
        } finally {
            runBlocking { dao.delete(expense) }
            rule.runOnIdle { app.entitlements.setDebugForceState(null) }
        }
    }
}
