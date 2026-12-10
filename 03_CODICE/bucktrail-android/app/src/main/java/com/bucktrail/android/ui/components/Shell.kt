package com.bucktrail.android.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo

enum class Tab(val id: String, val sfIcon: String) {
    Home("tab_home", "house"), Movements("tab_movimenti", "list.bullet"), Statistics("tab_statistiche", "chart.bar"),
    Plan("tab_pianifica", "scope"), Accounts("tab_conti", "creditcard"),
}

/** Tab bar flottante: capsula raggio 24, h 66, margini 14, offset 20, pill attiva 44x28 `accentSoft`. */
@Composable
fun FloatingTabBar(selected: Tab, labels: Map<Tab, String>, onSelect: (Tab) -> Unit, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val shape = RoundedCornerShape(24.dp)
    // La barra ha altezza fissa (66): il testo cresce al massimo 1.2x, come le tab di sistema in iOS
    val density = androidx.compose.ui.platform.LocalDensity.current
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density.density, minOf(density.fontScale, 1.2f))) {
    Row(
        modifier.navigationBarsPadding().padding(horizontal = Dim.tabBarSideMargin.dp).padding(bottom = Dim.tabBarBottom.dp)
            .fillMaxWidth().height(Dim.tabBarHeight.dp)
            .tintedShadow(14.dp, shape, c.ink.copy(alpha = 0.10f)).clip(shape).background(c.surface),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Tab.entries.forEach { tab ->
            val active = tab == selected
            // La pillola dell'icona attiva compare con una molla (e l'icona fa un piccolo rimbalzo).
            val pop by animateFloatAsState(if (active) 1f else 0f, spring(dampingRatio = 0.55f, stiffness = 380f), label = "tab_pop")
            val tabHaptic = LocalHapticFeedback.current
            Column(
                Modifier.weight(1f).height(Dim.tabBarHeight.dp).testTag(tab.id)
                    .clickable(role = Role.Tab) {
                        if (!active) tabHaptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onSelect(tab)
                    }.semantics { this.selected = active },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
            ) {
                Box(
                    Modifier.size(44.dp, 28.dp)
                        .graphicsLayer { val k = 0.82f + 0.18f * pop; scaleX = k; scaleY = k }
                        .clip(RoundedCornerShape(14.dp)).background(c.accentSoft.copy(alpha = c.accentSoft.alpha * pop.coerceIn(0f, 1f))),
                    contentAlignment = Alignment.Center,
                ) { Icon(SfIcons.forName(tab.sfIcon), null, tint = if (active) c.ink else c.smoke, modifier = Modifier.size(20.dp)) }
                FitText(labels.getValue(tab), if (active) Typo.tabLabelActive else Typo.tabLabel, if (active) c.ink else c.smoke, Modifier.padding(horizontal = 2.dp), minScale = 0.5f)
            }
        }
    }
    }
}

/** FAB squircle 58x58 raggio 20, `accent`, ombra accent 35%; sparisce con scala .7 + fade. */
@Composable
fun FabButton(description: String, visible: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, open: Boolean = false) {
    val c = Bt.colors
    val shape = RoundedCornerShape(Dim.fabRadius.dp)
    val haptic = LocalHapticFeedback.current
    AnimatedVisibility(
        visible = visible, modifier = modifier,
        enter = fadeIn(spring()) + scaleIn(spring(dampingRatio = 0.7f), initialScale = 0.7f),
        exit = fadeOut() + scaleOut(targetScale = 0.7f),
    ) {
        // Gira tutto il quadrato (ombra compresa) di 45°: il «+» diventa «×» e poi torna a posto.
        val turn by animateFloatAsState(if (open) 45f else 0f, spring(dampingRatio = 0.74f, stiffness = 300f), label = "fab_turn")
        Box(
            Modifier.size(Dim.fabSize.dp).graphicsLayer { rotationZ = turn }
                .tintedShadow(12.dp, shape, c.accent.copy(alpha = 0.35f)).clip(shape).background(c.accent)
                .testTag("fabButton").semantics { contentDescription = description }
                .clickable(role = Role.Button) { haptic.performHapticFeedback(HapticFeedbackType.LongPress); onClick() },
            contentAlignment = Alignment.Center,
        ) {
            Icon(SfIcons.forName("plus"), null, tint = c.onAccent, modifier = Modifier.size(26.dp))
        }
    }
}

/** Menu del «+»: sfondo che sfuma e voci che escono a cascata sopra il bottone; toccando fuori si richiude. */
@Composable
fun BoxScope.FabMenu(open: Boolean, onDismiss: () -> Unit, items: List<Triple<String, androidx.compose.ui.graphics.vector.ImageVector, () -> Unit>>) {
    val c = Bt.colors
    AnimatedVisibility(open, enter = fadeIn(), exit = fadeOut()) {
        Box(
            Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f))
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onDismiss)
                .testTag("fabMenuDismiss"),
        )
    }
    Column(
        Modifier.align(Alignment.BottomEnd).navigationBarsPadding()
            .padding(end = Dim.fabEnd.dp, bottom = (Dim.fabBottom + Dim.fabSize + 12).dp),
        horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val shape = RoundedCornerShape(20.dp)
        items.forEachIndexed { index, (title, icon, action) ->
            // La voce più vicina al «+» (ultima) esce per prima.
            val delay = (items.lastIndex - index) * 50
            AnimatedVisibility(
                open,
                enter = fadeIn(spring(stiffness = 400f)) + slideInVertically(spring(dampingRatio = 0.74f, stiffness = 300f)) { it / 2 } + scaleIn(spring(dampingRatio = 0.74f, stiffness = 300f), initialScale = 0.85f, transformOrigin = androidx.compose.ui.graphics.TransformOrigin(1f, 1f)),
                exit = fadeOut() + slideOutVertically { it / 2 },
            ) {
                Row(
                    Modifier.heightIn(min = 50.dp).tintedShadow(12.dp, shape, Color.Black.copy(alpha = 0.18f)).clip(shape).background(c.surface)
                        .border(1.dp, c.fog, shape).clickable(role = Role.Button) { action() }.padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Icon(icon, null, tint = c.ink, modifier = Modifier.size(20.dp))
                    Text(title, style = Typo.secondary.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.ink)
                }
            }
        }
    }
}

/** Importo che scorre da un valore all'altro quando cambia (nessuna animazione alla prima comparsa). */
@Composable
fun rollingMoney(value: java.math.BigDecimal, format: (java.math.BigDecimal) -> String): String {
    val target = value.toFloat()
    val anim = remember { androidx.compose.animation.core.Animatable(target) }
    androidx.compose.runtime.LaunchedEffect(target) {
        if (anim.value != target) anim.animateTo(target, androidx.compose.animation.core.tween(450, easing = androidx.compose.animation.core.FastOutSlowInEasing))
    }
    return if (anim.isRunning) format(java.math.BigDecimal(anim.value.toDouble()).setScale(2, java.math.RoundingMode.HALF_EVEN)) else format(value)
}


private var homeCascadePlayed = false

/** Le sezioni della Home entrano una dopo l'altra (dissolvenza + piccola salita) alla prima apertura dopo l'avvio. */
@Composable
fun Modifier.cascadeIn(index: Int): Modifier {
    val shown = remember { androidx.compose.animation.core.Animatable(if (homeCascadePlayed) 1f else 0f) }
    androidx.compose.runtime.LaunchedEffect(Unit) {
        if (shown.value < 1f) {
            kotlinx.coroutines.delay(index * 60L)
            shown.animateTo(1f, androidx.compose.animation.core.tween(450, easing = androidx.compose.animation.core.FastOutSlowInEasing))
        }
        if (index == 0) {
            kotlinx.coroutines.delay(1500)
            homeCascadePlayed = true
        }
    }
    return graphicsLayer { alpha = shown.value; translationY = (1f - shown.value) * 18.dp.toPx() }
}

/** Contatore dei salvataggi riusciti: fa comparire il «tick» verde (`SavedCheckOverlay`). */
object SavedPulse { var count by androidx.compose.runtime.mutableIntStateOf(0) }

/** Tick verde sopra la tab bar per un istante dopo un salvataggio; non intercetta tocchi. */
@Composable
fun BoxScope.SavedCheckOverlay() {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    var visible by remember { androidx.compose.runtime.mutableStateOf(false) }
    val pulse = SavedPulse.count
    androidx.compose.runtime.LaunchedEffect(pulse) {
        if (pulse == 0) return@LaunchedEffect
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        visible = true
        kotlinx.coroutines.delay(1100)
        visible = false
    }
    AnimatedVisibility(
        visible, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = (Dim.tabBarReserved + 24).dp),
        enter = fadeIn() + scaleIn(spring(dampingRatio = 0.55f, stiffness = 380f), initialScale = 0.4f),
        exit = fadeOut() + scaleOut(targetScale = 0.8f),
    ) {
        Box(Modifier.size(58.dp).tintedShadow(14.dp, androidx.compose.foundation.shape.CircleShape, c.accent.copy(alpha = 0.35f)).clip(androidx.compose.foundation.shape.CircleShape).background(c.accent), contentAlignment = Alignment.Center) {
            Icon(SfIcons.forName("checkmark"), null, tint = c.onAccent, modifier = Modifier.size(26.dp))
        }
    }
}
