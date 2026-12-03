package com.bucktrail.android.ui

import android.os.SystemClock
import android.util.Log
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.R
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.screens.MovementActions
import com.bucktrail.android.ui.screens.MovementsScreen
import com.bucktrail.android.ui.theme.BucktrailTheme
import com.bucktrail.android.ui.theme.Bt
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.UUID
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MovementListLoadUiTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun twoThousandMovementsRemainVirtualizedInDateAndNameOrder() {
        val today = LocalDate.of(2026, 12, 3)
        val zone = ZoneOffset.UTC
        val date = today.atTime(12, 0).toInstant(zone).toEpochMilli()
        val rows = List(2_000) { index ->
            TransactionEntity(
                id = UUID(0, index.toLong()).toString(),
                name = "Carico ${index.toString().padStart(4, '0')}",
                amountCents = 100,
                type = Amounts.TYPE_EXPENSE,
                date = date,
                createdAt = date + index,
            )
        }
        val data = AppData(ledger = LedgerState(transactions = rows.reversed()), loaded = true)
        val actions = MovementActions({}, {}, {}, { _, _, _ -> }, {})
        val list = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
        val transactionTags = SemanticsMatcher("transaction row tags") {
            it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("txRow_") == true
        }

        val start = SystemClock.elapsedRealtime()
        rule.setContent {
            BucktrailTheme {
                Box(Modifier.fillMaxSize().background(Bt.colors.paper)) {
                    MovementsScreen(data, today, zone, actions)
                }
            }
        }
        rule.onNodeWithTag("txRow_${rows.last().id}").assertIsDisplayed()
        assertVirtualized(transactionTags, "data", start)
        captureStressScreen("st03", "date-start")

        // Index zero is the section heading. With date descending, index 1950 is row 50.
        list.performScrollToIndex(1_950)
        rule.onNodeWithTag("txRow_${rows[50].id}").assertIsDisplayed()
        val swipeStart = SystemClock.elapsedRealtime()
        list.performTouchInput { swipeUp() }
        rule.waitForIdle()
        Log.i("BucktrailMovementLoad", "gesture=scroll elapsedMs=${SystemClock.elapsedRealtime() - swipeStart}")
        captureStressScreen("st03", "date-deep")
        list.performScrollToIndex(0)
        val res = InstrumentationRegistry.getInstrumentation().targetContext.resources
        val sortStart = SystemClock.elapsedRealtime()
        rule.onNodeWithTag("btn_txSort").performScrollTo().performClick()
        rule.onNodeWithText(res.getString(R.string.nome)).performClick()
        rule.onNodeWithTag("txRow_${rows.first().id}").assertIsDisplayed()
        assertVirtualized(transactionTags, "nome", sortStart)
        list.performScrollToIndex(1_950)
        rule.onNodeWithTag("txRow_${rows[1_949].id}").assertIsDisplayed()
        captureStressScreen("st03", "name-deep")
    }

    private fun assertVirtualized(matcher: SemanticsMatcher, sort: String, start: Long) {
        val count = rule.onAllNodes(matcher).fetchSemanticsNodes().size
        Log.i("BucktrailMovementLoad", "sort=$sort composed=$count elapsedMs=${SystemClock.elapsedRealtime() - start}")
        assertTrue("Ordine $sort: $count righe composte in una sola schermata", count in 1..100)
    }
}
