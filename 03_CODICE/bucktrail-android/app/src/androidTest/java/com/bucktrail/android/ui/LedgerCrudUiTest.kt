package com.bucktrail.android.ui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.longClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.store.AccessState
import com.bucktrail.android.store.FullAccessReason
import java.util.UUID
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LedgerCrudUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()
    private val app get() = rule.activity.application as BucktrailApplication
    private val dao get() = app.demoDatabase.dao()
    private val token = "ST-${UUID.randomUUID().toString().take(6)}"

    @Before
    fun enterDemo() {
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
        }
        rule.runOnIdle { app.entitlements.setDebugForceState(AccessState.Full(FullAccessReason.DEMO)) }
    }

    @After
    fun removeFixture() {
        runBlocking {
            val accounts = dao.accounts().filter { it.name.startsWith(token) }
            val accountIds = accounts.map { it.id }.toSet()
            dao.budgets().filter { it.category == token || it.accountId in accountIds }.forEach { dao.delete(it) }
            accounts.forEach { dao.delete(it) }
            dao.categories().filter { it.name == token }.forEach { dao.delete(it) }
            dao.transactions().filter { it.name.startsWith(token) || it.notes == token }.forEach { dao.delete(it) }
            dao.goals().filter { it.name.startsWith(token) }.forEach { dao.delete(it) }
        }
        rule.runOnIdle { app.entitlements.setDebugForceState(null) }
    }

    @Test
    fun transactionAddsEditsDeletesAndUndoesFromMovements() {
        rule.onNodeWithTag("tab_movimenti").performClick()
        openFabMenu(R.string.spesa_entrata)
        val save = rule.onNodeWithTag("btn_saveTransactionTop")
        save.assertIsNotEnabled()
        rule.onNodeWithTag("tf_amount").performTextInput("19,37")
        rule.onNodeWithTag("tf_name").performTextInput(token)
        save.performClick()
        rule.waitUntil(5_000) { expense()?.amountCents == 1937L }
        val created = checkNotNull(expense())

        search(token)
        val row = rule.onNodeWithTag("txRow_${created.id}")
        row.performTouchInput { click(center) }
        rule.onNodeWithTag("tf_amount").performTextReplacement("28,23")
        save.performClick()
        rule.waitUntil(5_000) { expense()?.amountCents == 2823L }
        assertEquals(created.copy(amountCents = 2823L), expense())

        repeat(2) { attempt ->
            row.assertIsDisplayed().performTouchInput { swipeLeft() }
            rule.onNodeWithTag("alert_deleteTransaction").assertIsDisplayed()
            captureStressScreen("flussi", "delete-transaction")
            if (attempt == 0) {
                rule.onNodeWithText(rule.activity.getString(R.string.annulla)).performClick()
                assertEquals(2823L, expense()?.amountCents)
            } else {
                rule.onNodeWithTag("alertConfirm").performClick()
            }
        }
        rule.waitUntil(5_000) { expense() == null }
        rule.onNodeWithText(rule.activity.getString(R.string.annulla)).performClick()
        rule.waitUntil(5_000) { expense()?.amountCents == 2823L }
    }

    @Test
    fun transferCreatesBothLegsAndRightSwipeConfirmsBoth() {
        val accounts = runBlocking { dao.observeAccounts().first().filter { !it.isArchived }.take(2) }
        assertEquals(2, accounts.size)
        rule.onNodeWithTag("tab_movimenti").performClick()
        openFabMenu(R.string.trasferimento_tra_conti)
        rule.onNodeWithTag("tf_amount").performTextInput("33,33")
        rule.onNodeWithTag("tf_notes").performScrollTo().performTextInput(token)
        rule.onNodeWithContentDescription(rule.activity.getString(R.string.gia_effettuato)).performScrollTo().performClick()
        val done = rule.onNodeWithTag("btn_saveTransfer")
        done.performScrollTo().performClick()
        fun legs() = runBlocking { dao.transactions().filter { it.isTransfer && it.notes == token } }
        rule.waitUntil(5_000) { legs().size == 2 }
        val stored = legs()
        val outgoing = stored.single { it.type == Amounts.TYPE_EXPENSE }
        assertTrue(stored.all { it.amountCents == 3333L && !it.isDone && it.transferGroupId == outgoing.transferGroupId })
        assertEquals(accounts.map { it.id }.toSet(), stored.map { it.accountId }.toSet())

        // La ricerca usa il titolo mostrato (localizzato), non il nome salvato: indipendente dalla lingua dell'emulatore.
        search(rule.activity.getString(R.string.trasferimento))
        val row = rule.onNodeWithTag("txRow_${outgoing.id}")
        row.assertIsDisplayed().performTouchInput {
            swipe(Offset(width * 0.1f, centerY), Offset(width * 0.9f, centerY), 360)
        }
        rule.waitUntil(5_000) { legs().size == 2 && legs().all { it.isDone } }
        captureStressScreen("flussi", "transfer-confirm")
        row.performTouchInput { swipeLeft() }
        rule.onNodeWithTag("alert_deleteTransfer").assertIsDisplayed()
        rule.onNodeWithTag("alertConfirm").performClick()
        rule.waitUntil(5_000) { legs().isEmpty() }
    }

    @Test
    fun accountCanBeCreatedEditedArchivedAndRestored() {
        rule.onNodeWithTag("tab_conti").performClick()
        rule.onNodeWithTag("fabButton").performClick()
        rule.onNodeWithTag("tf_accountName").performTextInput(token)
        rule.onNodeWithTag("tf_accountBalance").performScrollTo().performTextInput("120,50")
        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()
        fun account() = runBlocking { dao.accounts().singleOrNull { it.name.startsWith(token) } }
        rule.waitUntil(5_000) { account()?.initialBalanceCents == 12050L }

        val row = rule.onNodeWithTag("accountRow_$token")
        row.performScrollTo().performClick()
        val renamed = "$token edited"
        rule.onNodeWithTag("tf_accountName").performTextReplacement(renamed)
        rule.onNodeWithTag("btn_saveAccount").performScrollTo().performClick()
        rule.waitUntil(5_000) { account()?.name == renamed }
        val updated = rule.onNodeWithTag("accountRow_$renamed")
        updated.performScrollTo().performTouchInput { longClick() }
        rule.onNodeWithTag("account_archive").performClick()
        rule.waitUntil(5_000) { account()?.isArchived == true }
        rule.onNodeWithTag("accounts_archived").performScrollTo().performClick()
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
            .performTouchInput { swipeUp() }
        rule.onNodeWithText(renamed).performScrollTo().performTouchInput { longClick() }
        captureStressScreen("flussi", "account-archived")
        rule.onNodeWithTag("account_restore").performClick()
        rule.waitUntil(5_000) { account()?.isArchived == false }
        assertEquals(12050L, account()?.initialBalanceCents)
    }

    @Test
    fun createsAndDeletesBudgetsOnBothSides() {
        val account = AccountEntity(name = "$token Conto")
        val category = CategoryEntity(name = token, icon = "circle.dotted")
        runBlocking {
            dao.upsert(account)
            dao.upsert(category)
        }
        fun budgets() = runBlocking { dao.budgets().filter { it.category == token || it.accountId == account.id } }
        rule.onNodeWithTag("tab_pianifica").performClick()
        val fab = rule.onNodeWithTag("fabButton")
        fab.performClick()
        rule.onNodeWithTag("budgetCat_$token").performScrollTo().performClick()
        rule.onNodeWithTag("tf_budgetLimit").performScrollTo().performTextInput("100,25")
        rule.onNodeWithTag("btn_saveBudget").performScrollTo().performClick()
        rule.waitUntil(5_000) { budgets().singleOrNull()?.monthlyLimitCents == 10025L }
        val categoryBudget = checkNotNull(budgets().singleOrNull())

        fab.performClick()
        rule.onNodeWithTag("budgetAccount_${account.name}").performScrollTo().performClick()
        rule.onNodeWithTag("tf_budgetLimit").performScrollTo().performTextInput("200,50")
        rule.onNodeWithTag("btn_saveBudget").performScrollTo().performClick()
        rule.waitUntil(5_000) { budgets().any { it.accountId == account.id && it.monthlyLimitCents == 20050L } }
        val accountBudget = budgets().single { it.accountId == account.id }
        assertEquals("Tutti", accountBudget.category)

        for (budget in listOf(categoryBudget, accountBudget)) {
            if (budget.accountId != null) {
                rule.onNodeWithTag("btn_budgetHeroFlip", useUnmergedTree = true).performScrollTo().performClick()
            }
            longPressPlanningRow("budgetRow_${budget.id}")
            rule.onNodeWithTag("btn_deleteBudget").performClick()
            rule.onNodeWithTag("alert_deleteBudget").assertIsDisplayed()
            captureStressScreen("flussi", if (budget.accountId == null) "budget-category-delete" else "budget-account-delete")
            rule.onNodeWithTag("alertConfirm").performClick()
            rule.waitUntil(5_000) { budgets().none { it.id == budget.id } }
        }
    }

    @Test
    fun goalCanBeCreatedUpdatedAndDeleted() {
        rule.onNodeWithTag("tab_pianifica").performClick()
        rule.onNodeWithText(rule.activity.getString(R.string.obiettivi)).performClick()
        rule.onNodeWithTag("fabButton").performClick()
        rule.onNodeWithTag("tf_goalName").performTextInput(token)
        rule.onNodeWithTag("tf_goalTarget").performScrollTo().performTextInput("100")
        rule.onNodeWithTag("tf_goalSavings").performScrollTo().performTextInput("23,45")
        rule.onNodeWithTag("btn_saveGoal").performScrollTo().performClick()
        fun goal() = runBlocking { dao.goals().singleOrNull { it.name == token } }
        rule.waitUntil(5_000) { goal()?.currentCents == 2345L }
        val created = checkNotNull(goal())
        assertEquals(10000L, created.targetCents)
        rule.onNodeWithTag("goal_add_${created.id}").performScrollTo().performClick()
        rule.onNodeWithTag("tf_goalSavings").performScrollTo().performTextReplacement("39,99")
        rule.onNodeWithTag("btn_saveGoal").performScrollTo().performClick()
        rule.waitUntil(5_000) { goal()?.currentCents == 6344L }
        longPressPlanningRow("goalRow_${created.id}")
        rule.onNodeWithTag("btn_deleteGoal").performClick()
        rule.onNodeWithTag("alert_deleteGoal").assertIsDisplayed()
        captureStressScreen("flussi", "goal-delete")
        rule.onNodeWithTag("alertConfirm").performClick()
        rule.waitUntil(5_000) { goal() == null }
    }

    private fun expense(): TransactionEntity? = runBlocking { dao.transactions().singleOrNull { it.name == token } }

    private fun longPressPlanningRow(tag: String) {
        val row = rule.onNodeWithTag(tag)
        row.performScrollTo()
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
            .performTouchInput { swipeUp(startY = height * 0.76f, endY = height * 0.61f) }
        row.performScrollTo().performTouchInput { longClick(Offset(width * 0.18f, centerY)) }
    }

    private fun search(name: String) {
        rule.onNodeWithTag("tf_searchTransactions").performClick().performTextInput(name)
        rule.onNodeWithTag("tf_searchTransactions").performImeAction()
    }

    private fun openFabMenu(label: Int) {
        rule.onNodeWithTag("fabButton").performClick()
        rule.onNodeWithText(rule.activity.getString(label)).performClick()
    }
}
