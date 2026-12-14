package com.bucktrail.android.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import kotlinx.coroutines.delay

private const val HOLD_MILLIS = 1000L
private const val RING_DELAY_MILLIS = 250L

/**
 * Barra Sentiero: sole icone, con il «+» sulla stessa riga in un blocco a parte (lo disegna il chiamante nel posto lasciato libero).
 * Tocco = cambia scheda; pressione di un secondo = scorciatoie di quella scheda (l'icona scivola a sinistra e resta sola).
 */
@Composable
fun FloatingTabBar(
    selected: Tab,
    openPanel: Tab?,
    labels: Map<Tab, String>,
    onSelect: (Tab) -> Unit,
    onOpenPanel: (Tab) -> Unit,
    onClosePanel: () -> Unit,
    modifier: Modifier = Modifier,
    showsAdd: Boolean = true,
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(Dim.fabRadius.dp)
    // Dove il «+» non c'è la barra arriva al margine destro, uguale a quello sinistro; senza rimbalzo.
    val endPadding by animateDpAsState(
        if (showsAdd) (Dim.tabBarSideMargin + Dim.fabSize + Dim.tabBarGap).dp else Dim.tabBarSideMargin.dp,
        androidx.compose.animation.core.tween(400, easing = androidx.compose.animation.core.FastOutSlowInEasing), label = "tab_bar_width",
    )
    Box(
        modifier.navigationBarsPadding().padding(start = Dim.tabBarSideMargin.dp, end = endPadding)
            .padding(bottom = Dim.tabBarBottom.dp).fillMaxWidth().height(Dim.tabBarHeight.dp)
            .guideAnchor(GuideAnchorId.TAB_BAR, cornerRadiusDp = Dim.fabRadius.toFloat(), paddingDp = 5f)
            .tintedShadow(14.dp, shape, c.ink.copy(alpha = 0.10f)).clip(shape).background(c.surface),
    ) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
            val itemWidth = maxWidth / Tab.entries.size
            Row {
                Tab.entries.forEach { tab ->
                    val lone = openPanel == tab
                    val hidden = openPanel != null && !lone
                    val shift by animateDpAsState(if (lone) -itemWidth * tab.ordinal else 0.dp, spring(dampingRatio = 0.84f, stiffness = 130f), label = "tab_shift")
                    val fade by animateFloatAsState(if (hidden) 0f else 1f, spring(stiffness = 500f), label = "tab_fade")
                    TabBarButton(
                        tab = tab,
                        label = labels.getValue(tab),
                        active = if (openPanel == null) tab == selected else lone,
                        enabled = !hidden,
                        onTap = { if (openPanel != null) onClosePanel() else onSelect(tab) },
                        onHold = { onOpenPanel(tab) },
                        modifier = Modifier.width(itemWidth).offset(x = shift).alpha(fade),
                    )
                }
            }
        }
    }
}

/** Una voce della barra: icona a contorno, piena quando è la scheda attiva; cerchietto durante la tenuta. */
@Composable
private fun TabBarButton(tab: Tab, label: String, active: Boolean, enabled: Boolean, onTap: () -> Unit, onHold: () -> Unit, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val tap by rememberUpdatedState(onTap)
    val hold by rememberUpdatedState(onHold)
    val wasActive by rememberUpdatedState(active)
    var pressing by remember { mutableStateOf(false) }
    val ring = remember { Animatable(0f) }
    LaunchedEffect(pressing) {
        if (pressing) {
            delay(RING_DELAY_MILLIS)
            ring.animateTo(1f, tween((HOLD_MILLIS - RING_DELAY_MILLIS).toInt(), easing = LinearEasing))
        } else {
            ring.snapTo(0f)
        }
    }
    val shortcuts = stringResource(R.string.shortcuts_a11y)
    Box(
        modifier.height(Dim.tabBarHeight.dp).testTag(tab.id)
            .pointerInput(enabled) {
                if (!enabled) return@pointerInput
                awaitEachGesture {
                    awaitFirstDown()
                    pressing = true
                    // null = tempo scaduto (tenuta), true = alzato (tocco), false = dito scivolato via.
                    val lifted = withTimeoutOrNull(HOLD_MILLIS) { waitForUpOrCancellation() != null }
                    pressing = false
                    when (lifted) {
                        null -> {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            hold()
                            waitForUpOrCancellation()?.consume()
                        }
                        true -> {
                            if (!wasActive) haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            tap()
                        }
                        false -> Unit
                    }
                }
            }
            .then(
                if (!enabled) Modifier else Modifier.semantics(mergeDescendants = true) {
                    contentDescription = label
                    role = Role.Tab
                    selected = active
                    onClick { tap(); true }
                    onLongClick(shortcuts) { hold(); true }
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        if (ring.value > 0f) {
            val color = c.ink
            Canvas(Modifier.size(44.dp)) {
                val stroke = 2.5.dp.toPx()
                drawArc(color, -90f, 360f * ring.value, false, Offset(stroke / 2, stroke / 2), Size(size.width - stroke, size.height - stroke), style = Stroke(stroke, cap = StrokeCap.Round))
            }
        }
        Icon(SfIcons.forName(if (active) tab.sfSelected else tab.sfIcon), null, tint = if (active) c.ink else c.smoke, modifier = Modifier.size(24.dp))
    }
}
