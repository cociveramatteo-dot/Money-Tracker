package com.bucktrail.android.ui.guide

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

/** Scheda «Primi passi · X di 5» in Home (S-91a, tavola `Guida.png` pannello 4, parità iOS). */
@Composable
fun GuideGettingStartedCard(
    progress: GuideGettingStartedProgress,
    onDismiss: (() -> Unit)?,
    onStartTour: () -> Unit,
    onAddAccount: () -> Unit,
    onAddExpense: () -> Unit,
    onAddPlanned: () -> Unit,
    onOpenWhatIf: () -> Unit,
    modifier: Modifier = Modifier,
    settingsList: Boolean = false,
    onToggle: (String, Boolean) -> Unit = { _, _ -> },
    onRestart: (() -> Unit)? = null,
    /** Tendina dal basso (S-91r): si alza e si abbassa come la legenda delle Mappe. */
    panel: Boolean = false,
    expanded: Boolean = true,
    onToggleExpanded: (() -> Unit)? = null,
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val cardShape = RoundedCornerShape(20.dp)
    val animatedFraction by animateFloatAsState(targetValue = progress.fraction.coerceIn(0f, 1f), label = "gs_progress")
    val closeDesc = stringResource(R.string.guide_gs_close_a11y)
    val restartDesc = stringResource(R.string.guide_gs_restart_a11y)
    val doneA11y = stringResource(R.string.guide_done_a11y)
    val todoA11y = stringResource(R.string.guide_todo_a11y)

    data class StepRow(val id: String, val titleRes: Int, val isDone: Boolean, val action: () -> Unit)

    val rows = listOf(
        StepRow("tour", R.string.guide_gs_step1, progress.didCompleteBasicsTour, onStartTour),
        StepRow("accounts", R.string.guide_gs_step2, progress.hasAccount, onAddAccount),
        StepRow("expense", R.string.guide_gs_step3, progress.hasExpense, onAddExpense),
        StepRow("planned", R.string.guide_gs_step4, progress.hasPlannedOrFixed, onAddPlanned),
        StepRow("whatif", R.string.guide_gs_step5, progress.hasTriedWhatIf, onOpenWhatIf),
    )

    if (panel && !expanded && onToggleExpanded != null) {
        // Tendina chiusa: pillola alta come il «+», con titolo, avanzamento, freccia per aprire e X.
        val toggleDesc = stringResource(R.string.guide_gs_expand_a11y)
        Row(
            modifier = modifier
                .fillMaxWidth()
                .height(58.dp)
                .shadow(12.dp, cardShape, ambientColor = c.ink.copy(alpha = 0.18f), spotColor = c.ink.copy(alpha = 0.18f))
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.fog, cardShape)
                .clickable(role = Role.Button) {
                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onToggleExpanded()
                }
                .padding(start = 14.dp, end = 2.dp)
                .testTag("guide_primiPassi_card"),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text(
                    text = if (progress.isAllDone) stringResource(R.string.guide_gs_all_done)
                    else stringResource(R.string.guide_gs_header_format, progress.completedCount, progress.totalCount),
                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                    color = c.ink,
                    maxLines = 1,
                )
                Box(Modifier.fillMaxWidth().height(5.dp).clip(CircleShape).background(c.divider)) {
                    Box(Modifier.fillMaxWidth(animatedFraction).fillMaxHeight().clip(CircleShape).background(c.accent))
                }
            }
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .semantics { contentDescription = toggleDesc }
                    .testTag("guide_primiPassi_toggle"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(SfIcons.forName("chevron.up"), null, tint = c.smoke, modifier = Modifier.size(18.dp))
            }
            if (onDismiss != null) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onDismiss()
                        }
                        .semantics { contentDescription = closeDesc }
                        .testTag("guide_primiPassi_close"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName("xmark"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                }
            }
        }
        return
    }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .shadow(if (panel) 14.dp else 4.dp, cardShape, ambientColor = c.ink.copy(alpha = if (panel) 0.18f else 0.06f), spotColor = c.ink.copy(alpha = if (panel) 0.18f else 0.06f))
            .clip(cardShape)
            .background(c.surface)
            .border(1.dp, c.fog, cardShape)
            .padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 14.dp)
            .testTag("guide_primiPassi_card"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = if (progress.isAllDone) {
                    stringResource(R.string.guide_gs_all_done)
                } else {
                    stringResource(R.string.guide_gs_header_format, progress.completedCount, progress.totalCount)
                },
                style = Typo.sectionTitle,
                color = c.ink,
                modifier = Modifier.weight(1f),
            )
            if (panel && onToggleExpanded != null) {
                val toggleDesc = stringResource(if (expanded) R.string.guide_gs_collapse_a11y else R.string.guide_gs_expand_a11y)
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onToggleExpanded()
                        }
                        .semantics { contentDescription = toggleDesc }
                        .testTag("guide_primiPassi_toggle"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName(if (expanded) "chevron.down" else "chevron.up"), null, tint = c.smoke, modifier = Modifier.size(18.dp))
                }
            }
            if (settingsList && onRestart != null) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onRestart()
                        }
                        .semantics { contentDescription = restartDesc }
                        .testTag("guide_primiPassi_restart"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName("arrow.counterclockwise"), null, tint = c.smoke, modifier = Modifier.size(18.dp))
                }
            } else if (onDismiss != null) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onDismiss()
                        }
                        .semantics { contentDescription = closeDesc }
                        .testTag("guide_primiPassi_close"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName("xmark"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                }
            }
        }

        // Barra avanzamento
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(6.dp)
                .clip(CircleShape)
                .background(c.divider),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(animatedFraction)
                    .fillMaxHeight()
                    .clip(CircleShape)
                    .background(c.accent),
            )
        }

        if (!panel || expanded) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            rows.forEach { row ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .testTag("guide_primiPassi_row_${row.id}"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clickable(role = Role.Checkbox) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onToggle(row.id, !row.isDone)
                            }
                            .semantics { stateDescription = if (row.isDone) doneA11y else todoA11y }
                            .testTag("guide_primiPassi_check_${row.id}"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(22.dp)
                                .clip(CircleShape)
                                .then(
                                    if (row.isDone) Modifier.background(c.accent)
                                    else Modifier.border(1.5.dp, c.fog, CircleShape)
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (row.isDone) {
                                Icon(SfIcons.forName("checkmark"), null, tint = c.onAccent, modifier = Modifier.size(12.dp))
                            }
                        }
                    }
                    Text(
                        text = stringResource(row.titleRes),
                        style = Typo.secondary.copy(
                            fontWeight = if (row.isDone) FontWeight.Normal else FontWeight.SemiBold,
                            textDecoration = if (row.isDone) TextDecoration.LineThrough else TextDecoration.None,
                        ),
                        color = if (row.isDone) c.smoke else c.ink,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .clickable {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                if (settingsList || row.isDone) onToggle(row.id, !row.isDone) else row.action()
                            }
                            .padding(vertical = 10.dp),
                    )
                }
            }
        }
    }
}
