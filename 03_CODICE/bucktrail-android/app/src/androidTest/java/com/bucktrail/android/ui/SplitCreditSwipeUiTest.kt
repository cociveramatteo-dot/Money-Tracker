package com.bucktrail.android.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SwipeAction
import com.bucktrail.android.ui.components.SwipeableRow
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.BucktrailTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SplitCreditSwipeUiTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun swipingRevealsBothActionsAndInvokesOnlyTheTappedButton() {
        val clicks = mutableListOf<String>()
        rule.setContent {
            BucktrailTheme {
                val c = Bt.colors
                SwipeableRow(
                    deleteAction = SwipeAction("Elimina", SfIcons.forName("trash"), c.danger, c.onAccent),
                    onDelete = { clicks.add("delete"); false },
                    toggleAction = null, onToggle = {},
                    modifier = Modifier.testTag("expense"),
                    extraTrailingAction = SwipeAction("Modifica", SfIcons.forName("pencil"), c.ink, c.paper),
                    onExtraTrailingAction = { clicks.add("edit") },
                ) {
                    Box(Modifier.fillMaxWidth().height(64.dp)) { Text("Spesa non fissa") }
                }
            }
        }
        val row = rule.onNodeWithTag("expense")
        val edit = rule.onNodeWithText("Modifica")
        val delete = rule.onNodeWithText("Elimina")
        row.performTouchInput { swipeLeft() }
        edit.assertIsDisplayed()
        delete.assertIsDisplayed()
        rule.runOnIdle { assertEquals(emptyList<String>(), clicks) }
        edit.performClick()
        edit.assertDoesNotExist()
        rule.runOnIdle { assertEquals(listOf("edit"), clicks) }
        row.performTouchInput { swipeLeft() }
        delete.performClick()
        rule.runOnIdle { assertEquals(listOf("edit", "delete"), clicks) }
    }
}
