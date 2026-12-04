package com.bucktrail.android.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.PrefsState
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.ui.screens.HomeScreen
import com.bucktrail.android.ui.theme.BucktrailTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class HomeHeroCreditsUiTest {
    @get:Rule val rule = createComposeRule()

    private val zone = ZoneId.of("Europe/Rome")
    private val today = LocalDate.of(2026, 12, 4)

    private fun buildData(
        includeInForecast: Boolean = true,
        hideBalance: Boolean = false,
        withPlanned: Boolean = true,
        withOpenCredit: Boolean = true,
        settled: Boolean = false,
    ): AppData {
        val accountId = UUID.randomUUID().toString()
        val nowMs = today.atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
        val futureMs = today.plusDays(5).atTime(12, 0).atZone(zone).toInstant().toEpochMilli()

        val account = AccountEntity(
            id = accountId,
            name = "Conto",
            type = "Conto Bancario",
            initialBalanceCents = 100000L,
            createdAt = nowMs,
        )

        val txs = mutableListOf<TransactionEntity>()
        val splits = mutableListOf<SplitEntity>()
        val payments = mutableListOf<SplitPaymentEntity>()

        if (withPlanned) {
            txs.add(
                TransactionEntity(
                    id = UUID.randomUUID().toString(),
                    accountId = accountId,
                    name = "Affitto",
                    amountCents = 10000L,
                    type = Amounts.TYPE_EXPENSE,
                    category = "Casa",
                    date = futureMs,
                    isDone = false,
                    isFixed = true,
                    createdAt = nowMs,
                ),
            )
        }

        if (withOpenCredit) {
            val expenseId = UUID.randomUUID().toString()
            val splitId = UUID.randomUUID().toString()
            val participantId = UUID.randomUUID()
            txs.add(
                TransactionEntity(
                    id = expenseId,
                    accountId = accountId,
                    name = "Cena",
                    amountCents = 8000L,
                    type = Amounts.TYPE_EXPENSE,
                    category = "Ristoranti",
                    date = nowMs,
                    isDone = true,
                    createdAt = nowMs,
                ),
            )
            splits.add(
                SplitEntity.fromParticipants(
                    id = splitId,
                    expenseTransactionId = expenseId,
                    participants = listOf(
                        SplitParticipantSnapshot(participantId, "Anna", BigDecimal("26.66"), order = 0),
                    ),
                    mode = SplitLimits.MODE_CUSTOM,
                    includeMe = true,
                    createdAt = nowMs,
                ),
            )
            if (settled) {
                val paymentTxId = UUID.randomUUID().toString()
                txs.add(
                    TransactionEntity(
                        id = paymentTxId,
                        accountId = accountId,
                        name = "Rimborso Anna",
                        amountCents = 2666L,
                        type = Amounts.TYPE_INCOME,
                        category = "Altro",
                        date = nowMs,
                        isDone = true,
                        createdAt = nowMs,
                    ),
                )
                payments.add(
                    SplitPaymentEntity(
                        id = UUID.randomUUID().toString(),
                        splitId = splitId,
                        participantId = participantId.toString(),
                        kind = SplitLimits.PAYMENT_KIND_MONEY,
                        amount = "26.66",
                        transactionId = paymentTxId,
                        date = nowMs,
                        createdAt = nowMs,
                    ),
                )
            }
        }

        val ledger = LedgerState(
            accounts = listOf(account),
            transactions = txs,
            splits = splits,
            splitPayments = payments,
        )
        val prefs = PrefsState(
            hideBalance = hideBalance,
            currencyCode = "EUR",
            splitsIncludeInForecast = includeInForecast,
        )
        return AppData(ledger = ledger, prefs = prefs, loaded = true)
    }

    @Test
    fun forecastOffWithPlannedShowsClickableBadgeAndExcludesCreditsFromExpected() {
        var openedReimbursements = 0
        val data = buildData(includeInForecast = false, withPlanned = true, withOpenCredit = true)
        rule.setContent {
            BucktrailTheme {
                HomeScreen(
                    data = data,
                    today = today,
                    zone = zone,
                    onToggleHide = {},
                    onEdit = {},
                    onDelete = {},
                    onSeeAllMovements = {},
                    onManageAccounts = {},
                    onOpenSettings = {},
                    onOpenAccountOrder = {},
                    onOpenReimbursements = { openedReimbursements++ },
                )
            }
        }
        // 1000 - 80 (done) - 100 (planned) = 820 (excludes +26.66 credit)
        rule.onNodeWithTag("home_expectedBalance").assertIsDisplayed().assertTextContains("820", substring = true)
        val badge = rule.onNodeWithTag("home_openCredits")
        badge.assertIsDisplayed()
            .assertHasClickAction()
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button))
            .assertTextContains("26", substring = true)
        badge.performClick()
        rule.runOnIdle { assertEquals(1, openedReimbursements) }
    }

    @Test
    fun forecastOffWithoutPlannedShowsOnlyBadgeWithoutRedundantExpected() {
        var openedReimbursements = 0
        val data = buildData(includeInForecast = false, withPlanned = false, withOpenCredit = true)
        rule.setContent {
            BucktrailTheme {
                HomeScreen(
                    data = data,
                    today = today,
                    zone = zone,
                    onToggleHide = {},
                    onEdit = {},
                    onDelete = {},
                    onSeeAllMovements = {},
                    onManageAccounts = {},
                    onOpenSettings = {},
                    onOpenAccountOrder = {},
                    onOpenReimbursements = { openedReimbursements++ },
                )
            }
        }
        rule.onNodeWithTag("home_expectedBalance").assertDoesNotExist()
        val badge = rule.onNodeWithTag("home_openCredits")
        badge.assertIsDisplayed().assertHasClickAction().assertTextContains("26", substring = true)
        badge.performClick()
        rule.runOnIdle { assertEquals(1, openedReimbursements) }
    }

    @Test
    fun settledCreditsHideBadge() {
        val data = buildData(includeInForecast = true, withPlanned = true, withOpenCredit = true, settled = true)
        rule.setContent {
            BucktrailTheme {
                HomeScreen(
                    data = data,
                    today = today,
                    zone = zone,
                    onToggleHide = {},
                    onEdit = {},
                    onDelete = {},
                    onSeeAllMovements = {},
                    onManageAccounts = {},
                    onOpenSettings = {},
                    onOpenAccountOrder = {},
                )
            }
        }
        rule.onNodeWithTag("home_expectedBalance").assertIsDisplayed()
        rule.onNodeWithTag("home_openCredits").assertDoesNotExist()
    }

    @Test
    fun hiddenBalanceAndLargeFontKeepBadgeStackedAndClickable() {
        var openedReimbursements = 0
        val data = buildData(includeInForecast = true, hideBalance = true, withPlanned = true, withOpenCredit = true)
        rule.setContent {
            val baseDensity = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(baseDensity.density, fontScale = 1.6f)) {
                BucktrailTheme {
                    HomeScreen(
                        data = data,
                        today = today,
                        zone = zone,
                        onToggleHide = {},
                        onEdit = {},
                        onDelete = {},
                        onSeeAllMovements = {},
                        onManageAccounts = {},
                        onOpenSettings = {},
                        onOpenAccountOrder = {},
                        onOpenReimbursements = { openedReimbursements++ },
                    )
                }
            }
        }
        val expected = rule.onNodeWithTag("home_expectedBalance").assertIsDisplayed()
        val badge = rule.onNodeWithTag("home_openCredits").assertIsDisplayed().assertHasClickAction()
        badge.assert(SemanticsMatcher("hides real digits") { node ->
            val texts = node.config.getOrElse(SemanticsProperties.Text) { emptyList() }.joinToString(" ") { it.text }
            !texts.contains("26") && texts.contains("•")
        })
        val expectedBounds = expected.getUnclippedBoundsInRoot()
        val badgeBounds = badge.getUnclippedBoundsInRoot()
        assertTrue("Badge should stack under expected balance at large font", badgeBounds.top >= expectedBounds.bottom)
        badge.performClick()
        rule.runOnIdle { assertEquals(1, openedReimbursements) }
    }
}
