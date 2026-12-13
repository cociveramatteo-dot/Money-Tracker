package com.bucktrail.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.HomeProjection
import com.bucktrail.android.ui.screens.AccountActions
import com.bucktrail.android.ui.screens.AccountsScreen
import com.bucktrail.android.ui.screens.HomeScreen
import com.bucktrail.android.ui.screens.PlanActions
import com.bucktrail.android.ui.screens.PlanScreen
import com.bucktrail.android.ui.screens.StatisticsActions
import com.bucktrail.android.ui.screens.StatisticsScreen
import com.bucktrail.android.ui.screens.WhatIfSheet
import com.bucktrail.android.ui.theme.BucktrailTheme
import com.bucktrail.android.ui.theme.Bt
import java.time.LocalDate
import java.time.ZoneOffset
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class StressLedgerUiTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun sharedFixtureMatchesHandCalculatedScreenTotals() {
        val today = LocalDate.of(2024, 2, 29)
        val zone = ZoneOffset.UTC
        val date = today.atStartOfDay().toInstant(zone).toEpochMilli()
        val nextMonth = today.plusDays(1).atStartOfDay().toInstant(zone).toEpochMilli()
        val primary = AccountEntity(name = "ST04 A", initialBalanceCents = 100020)
        val savings = AccountEntity(name = "ST04 B", type = "Risparmio", initialBalanceCents = 30010)
        val excluded = AccountEntity(name = "ST04 C", type = "Investimento", initialBalanceCents = 900000, isExcludedFromTotal = true)
        val archived = AccountEntity(name = "ST04 D", initialBalanceCents = 800000, isArchived = true)
        fun movement(
            name: String, cents: Long, account: AccountEntity, category: String = "Altro",
            type: String = Amounts.TYPE_EXPENSE, done: Boolean = true, day: Long = date, group: String = "",
        ) = TransactionEntity(
            accountId = account.id, name = name, amountCents = cents, type = type, category = category,
            date = day, isDone = done, isTransfer = group.isNotEmpty(), transferGroupId = group,
        )
        val categoryBudget = BudgetEntity(category = "Cibo", categoryIcon = "fork.knife", monthlyLimitCents = 10000, month = 2, year = 2024)
        val accountBudget = BudgetEntity(accountId = primary.id, category = "Tutti", categoryIcon = "tray", monthlyLimitCents = 20000, month = 2, year = 2024)
        val ledger = LedgerState(
            accounts = listOf(primary, savings, excluded, archived),
            transactions = listOf(
                movement("ST04 Alimentari A", 1937, primary, "Cibo"),
                movement("ST04 Svago", 1044, primary, "Svago"),
                movement("ST04 Alimentari B", 719, savings, "Cibo"),
                movement("ST04 Entrata", 11755, primary, "Lavoro", Amounts.TYPE_INCOME),
                movement("ST04 Giro A", 3333, primary, group = "ST04"),
                movement("ST04 Giro B", 3333, savings, type = Amounts.TYPE_INCOME, group = "ST04"),
                movement("ST04 Prevista", 816, primary, "Cibo", done = false),
                movement("ST04 Mese prossimo", 20000, primary, "Cibo", done = false, day = nextMonth),
            ),
            budgets = listOf(categoryBudget, accountBudget),
            goals = listOf(
                GoalEntity(name = "ST04 Fondo", targetCents = 10000, currentCents = 2025),
                GoalEntity(name = "ST04 Viaggio", targetCents = 30000, currentCents = 7975),
            ),
        )
        val data = AppData(ledger = ledger, loaded = true)
        var screen by mutableIntStateOf(0)
        var planSegment by mutableIntStateOf(0)
        var planMonth by mutableIntStateOf(0)
        var whatIfOpen by mutableStateOf(false)
        val accountActions = AccountActions({}, {}, {}, { _, _ -> }, { _, _ -> }, {})
        val planActions = PlanActions({}, {}, {}, {}, {}, {})
        val projection = HomeProjection.make(ledger.accountData, ledger.transactionData, today, zone)
        val balances = Balance.included(ledger.accountData).associate { it.id to Balance.current(it, ledger.transactionData) }
        val baselines = WhatIfScenario.baselines(ledger.accounts, ledger.transactions, projection, balances, today, zone)
        rule.setContent {
            BucktrailTheme {
                Box(Modifier.fillMaxSize().background(Bt.colors.paper)) {
                    when (screen) {
                        0 -> HomeScreen(data, today, zone, {}, {}, {}, {}, {}, {}, {})
                        1 -> AccountsScreen(data, accountActions, today, zone)
                        2 -> PlanScreen(data, today, zone, planSegment, { planSegment = it }, planMonth, { planMonth = it }, planActions)
                        3 -> StatisticsScreen(data, today, zone, 0, {}, false, StatisticsActions({}, {}))
                    }
                    if (whatIfOpen) {
                        WhatIfSheet(baselines, "EUR", hidden = false, onClose = { whatIfOpen = false })
                    }
                }
            }
        }

        // Initial balances plus booked net 80.55. Planned 8.16 falls in February; 200.00 is March.
        rule.onNodeWithTag("home_actualBalance").assert(hasAmountDigits("138085"))
        rule.onNodeWithTag("home_expectedBalance").assert(hasAmountDigits("137269"))
        captureStressScreen("st04", "home")
        // «E se?» si apre dalle scorciatoie della barra; qui le schermate sono montate senza.
        rule.runOnIdle { whatIfOpen = true }
        rule.onNodeWithTag("whatIf.result.today.now").assert(hasAmountDigits("138085"))
        rule.onNodeWithTag("whatIf.result.end.now").assert(hasAmountDigits("137269"))
        captureStressScreen("st04", "what-if")
        rule.onNodeWithTag("whatIf.done").performClick()
        rule.runOnIdle { screen = 1 }
        rule.onNodeWithTag("accounts_total").assert(hasAmountDigits("138085"))
        rule.onNode(hasAmountDigits("137269")).assertIsDisplayed()
        captureStressScreen("st04", "accounts")

        rule.runOnIdle { screen = 2 }
        rule.onNodeWithTag("budget_heroAmount", useUnmergedTree = true).assert(hasAmountDigits("265610000"))
        rule.onNodeWithTag("budget_heroPct", useUnmergedTree = true).assert(hasPercent("27"))
        rule.onNodeWithTag("budgetRow_${categoryBudget.id}").assert(hasPercent("27"))
        rule.onNodeWithTag("budgetRow_${accountBudget.id}").assertDoesNotExist()
        captureStressScreen("st04", "budget-category")
        rule.onNodeWithTag("btn_budgetHeroFlip", useUnmergedTree = true).performScrollTo().performClick()
        rule.onNodeWithTag("budget_heroAmount", useUnmergedTree = true).assert(hasAmountDigits("298120000"))
        rule.onNodeWithTag("budget_heroPct", useUnmergedTree = true).assert(hasPercent("15"))
        rule.onNodeWithTag("budgetRow_${accountBudget.id}").assert(hasPercent("15"))
        rule.onNodeWithTag("budgetRow_${categoryBudget.id}").assertDoesNotExist()
        captureStressScreen("st04", "budget-account")
        val res = InstrumentationRegistry.getInstrumentation().targetContext.resources
        rule.onNodeWithText(res.getString(R.string.obiettivi)).performScrollTo().performClick()
        rule.onNode(hasAmountDigits("1000040000")).performScrollTo().assertIsDisplayed()
        captureStressScreen("st04", "goals")

        rule.runOnIdle { screen = 3 }
        for (cents in listOf("3700", "11755", "8055")) {
            rule.onNode(hasAmountDigits(cents)).performScrollTo().assertIsDisplayed()
        }
        captureStressScreen("st04", "statistics")
    }

    private fun hasAmountDigits(expected: String): SemanticsMatcher =
        SemanticsMatcher("monetary text with digits $expected") { node ->
            node.config.getOrNull(SemanticsProperties.Text)?.any {
                it.text.contains("€") && it.text.filter(Char::isDigit) == expected
            } == true
        }

    private fun hasPercent(expected: String): SemanticsMatcher =
        SemanticsMatcher("whole percentage $expected") { node ->
            node.config.getOrNull(SemanticsProperties.Text)?.any {
                it.text.contains("%") && it.text.filter(Char::isDigit) == expected
            } == true
        }
}
