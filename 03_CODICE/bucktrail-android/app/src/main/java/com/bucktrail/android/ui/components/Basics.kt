package com.bucktrail.android.ui.components

import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bucktrail.android.domain.CategoryTint
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import com.bucktrail.android.ui.theme.colors

/** Bordo tratteggiato (chip secondari, icona pianificato, riga «Archiviati»). */
fun Modifier.dashedBorder(color: Color, radius: Dp, dash: Dp = 3.dp, gap: Dp = 3.dp, width: Dp = 1.dp): Modifier = drawBehind {
    val w = width.toPx()
    drawRoundRect(
        color = color, topLeft = androidx.compose.ui.geometry.Offset(w / 2, w / 2),
        size = Size(size.width - w, size.height - w), cornerRadius = CornerRadius(radius.toPx()),
        style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash.toPx(), gap.toPx()))),
    )
}

/** Card standard: `surface`, raggio 16, padding 16. */
@Composable
fun Card(
    modifier: Modifier = Modifier, radius: Dp = Dim.cardRadius.dp, padding: Dp = Dim.l.dp,
    border: Boolean = false, content: @Composable () -> Unit,
) {
    val c = Bt.colors
    Box(
        modifier.clip(RoundedCornerShape(radius)).background(c.surface)
            .then(if (border) Modifier.border(1.dp, c.fog, RoundedCornerShape(radius)) else Modifier).padding(padding),
    ) { content() }
}

/** Card scura (`hero`), scura anche nel tema chiaro. */
@Composable
fun HeroCard(modifier: Modifier = Modifier, radius: Dp = 24.dp, padding: Dp = 24.dp, content: @Composable () -> Unit) {
    Box(modifier.clip(RoundedCornerShape(radius)).background(Bt.colors.hero).padding(padding)) { content() }
}

@Composable
fun ThinDivider(modifier: Modifier = Modifier, color: Color = Bt.colors.fog) {
    Box(modifier.fillMaxWidth().height(0.5.dp).background(color))
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(text.uppercase(), style = Typo.sectionLabel, color = Bt.colors.smoke, modifier = modifier)
}

/** Barra di avanzamento h8 capsula; su hero track `heroDivider` e tacca bianca all'80%. */
@Composable
fun ProgressBar(progress: Float, color: Color, modifier: Modifier = Modifier, onHero: Boolean = false) {
    val c = Bt.colors
    val track = if (onHero) c.heroDivider else c.divider
    val shown = filling(progress.coerceIn(0f, 1f))
    Box(modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(track).drawBehind {
        drawRoundRect(color, size = Size(size.width * shown, size.height), cornerRadius = CornerRadius(size.height / 2))
        if (onHero) drawRect(Color.White, topLeft = androidx.compose.ui.geometry.Offset(size.width * 0.8f - 1.dp.toPx(), 0f), size = Size(2.dp.toPx(), size.height))
    })
}

/** Colore barra per stato budget: >= 100% danger, >= 80% planned, altrimenti accent. */
@Composable
fun budgetColor(progress: Double): Color {
    val c = Bt.colors
    return when { progress >= 1.0 -> c.danger; progress >= 0.8 -> c.planned; else -> c.accent }
}

/** Badge di stato budget: «Sforato» / «Soglia 80%» / «NN%». */
@Composable
fun BudgetStatus(progress: Double, over: String, threshold: String, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val (bg, fg, text) = when {
        progress >= 1.0 -> Triple(c.dangerSoft, c.danger, over)
        progress >= 0.8 -> Triple(c.plannedSoft, c.plannedText, threshold)
        else -> Triple(c.accentSoft, c.accent, Fmt.wholePercent(progress.coerceAtLeast(0.0)))
    }
    Text(text, style = Typo.caption, color = fg, modifier = modifier.clip(CircleShape).background(bg).padding(horizontal = 8.dp, vertical = 4.dp))
}

/** Selettore a due o più «pillole» (track `fog`, segmento attivo `surface` con ombra leggera). */
@Composable
fun SegmentedPill(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, tags: List<String> = emptyList()) {
    val c = Bt.colors
    val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
    Row(modifier.fillMaxWidth().clip(CircleShape).background(c.fog).padding(4.dp)) {
        options.forEachIndexed { i, label ->
            val active = i == selected
            Box(
                Modifier.weight(1f).heightIn(min = 44.dp)
                    .then(if (active) Modifier.shadow(3.dp, CircleShape, ambientColor = c.ink.copy(alpha = 0.08f), spotColor = c.ink.copy(alpha = 0.08f)) else Modifier)
                    .clip(CircleShape).background(if (active) c.surface else Color.Transparent)
                    .clickable(role = Role.Tab) {
                        if (!active) haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
                        onSelect(i)
                    }
                    .semantics { this.selected = active; if (tags.size > i) contentDescription = label },
                contentAlignment = Alignment.Center,
            ) {
                Text(label, style = Typo.rowName.copy(fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium),
                    color = if (active) c.ink else c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** Chip capsula (pagina Ricorrenti, ecc.): attivo `ink`, inattivo `surface` + bordo; `secondary` = bordo tratteggiato. */
@Composable
fun FilterChip(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, secondary: Boolean = false) {
    val c = Bt.colors
    val base = modifier.heightIn(min = 44.dp).clip(CircleShape)
    val styled = when {
        selected -> base.background(c.ink)
        secondary -> base.background(c.surface).dashedBorder(c.filterBorder, 22.dp)
        else -> base.background(c.surface).border(1.dp, c.fog, CircleShape)
    }
    Box(styled.clickable(role = Role.Button, onClick = onClick).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
        Text(label, style = Typo.rowName.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium),
            color = if (selected) c.surface else c.ink, maxLines = 1)
    }
}

/** Chip tipo di Movimenti: raggio 12, h 34, attivo `ink`/testo `surface` SemiBold; icona opzionale (es. Da rimborsare). */
@Composable
fun TypeChip(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, leadingIcon: ImageVector? = null) {
    val c = Bt.colors
    val shape = RoundedCornerShape(12.dp)
    Row(
        modifier.heightIn(min = 34.dp).clip(shape)
            .then(if (selected) Modifier.background(c.ink) else Modifier.background(c.surface).border(1.dp, c.fog, shape))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (leadingIcon != null) {
            Icon(leadingIcon, null, tint = if (selected) c.surface else c.ink, modifier = Modifier.size(14.dp))
        }
        Text(label, style = Typo.secondary.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium),
            color = if (selected) c.surface else c.ink, maxLines = 1)
    }
}

/** Chip secondario (mese, categoria): raggio 10, h 32, bordo tratteggiato; categoria attiva = `accentSoft`. */
@Composable
fun SecondaryChip(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, active: Boolean = false, trailing: ImageVector? = null) {
    val c = Bt.colors
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier.heightIn(min = 32.dp).clip(shape)
            .then(if (active) Modifier.background(c.accentSoft) else Modifier.dashedBorder(c.filterBorder, 10.dp))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(label, style = Typo.secondary.copy(fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal),
            color = if (active) c.accent else c.ink, maxLines = 1)
        trailing?.let { Icon(it, null, tint = if (active) c.accent else c.ink, modifier = Modifier.size(16.dp)) }
    }
}

/** Pulsante icona 44x44, raggio 14, bordo `fog`, sfondo `surface`; badge numerico opzionale. */
@Composable
fun RoundIconButton(icon: ImageVector, description: String, onClick: () -> Unit, modifier: Modifier = Modifier, badge: Int = 0) {
    val c = Bt.colors
    val shape = RoundedCornerShape(14.dp)
    // Area toccabile 48dp (Android), pulsante disegnato 44 come iOS
    Box(modifier.size(48.dp).clickable(role = Role.Button, onClick = onClick).semantics { contentDescription = description }, contentAlignment = Alignment.Center) {
        Box(
            Modifier.matchParentSizeCompat().clip(shape).background(c.surface).border(1.dp, c.fog, shape),
            contentAlignment = Alignment.Center,
        ) { Icon(icon, null, tint = c.ink, modifier = Modifier.size(20.dp)) }
        if (badge > 0) Text(
            "$badge", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontSize = 11.sp), color = c.onAccent, textAlign = TextAlign.Center,
            modifier = Modifier.align(Alignment.TopEnd).padding(top = 0.dp).defaultMinSize18().clip(CircleShape).background(c.accent),
        )
    }
}

private fun Modifier.matchParentSizeCompat(): Modifier = this.size(Dim.touchTarget.dp)
private fun Modifier.defaultMinSize18(): Modifier = this.widthIn(min = 18.dp).heightIn(min = 18.dp)

/** Pulsante primario: h52, raggio 14, `ink` (30% se disabilitato). */
@Composable
fun PrimaryButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = Bt.colors
    Box(
        modifier.fillMaxWidth().height(Dim.buttonHeight.dp).clip(RoundedCornerShape(Dim.buttonRadius.dp))
            .background(if (enabled) c.ink else c.ink.copy(alpha = 0.3f))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Text(text, style = Typo.primaryButton, color = c.surface) }
}

@Composable
fun GhostButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth().heightIn(min = Dim.touchTarget.dp).clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        Text(text, style = Typo.ghostButton, color = Bt.colors.smoke)
    }
}

/** Segmento Uscita/Entrata dei form: testo 15 semibold ink / regular smoke + riga 1.5 sotto. */
@Composable
fun UnderlineSegment(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = Bt.colors
    Row(modifier.fillMaxWidth()) {
        options.forEachIndexed { i, label ->
            val active = i == selected
            Column(
                Modifier.weight(1f).heightIn(min = 44.dp).clickable(enabled = enabled, role = Role.Tab) { onSelect(i) }.semantics { this.selected = active },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
            ) {
                Text(label, style = Typo.formOption.copy(fontSize = 15.sp, fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal), color = if (active) c.ink else c.smoke.copy(alpha = if (enabled) 1f else 0.45f))
                Spacer(Modifier.height(6.dp))
                Box(Modifier.fillMaxWidth().height(1.5.dp).background(if (active) c.ink else Color.Transparent))
            }
        }
    }
}

/** Stato vuoto: icona 40 ultraLight `fog`, titolo, sottotitolo, CTA sottolineata. */
@Composable
fun EmptyState(icon: ImageVector, title: String, subtitle: String? = null, cta: String? = null, onCta: (() -> Unit)? = null, modifier: Modifier = Modifier) {
    val c = Bt.colors
    Column(modifier.fillMaxWidth().padding(horizontal = 40.dp, vertical = 36.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        // iOS `EmptyStateView`: icona e testi a 16 pt, titolo/sottotitolo a 8 pt, CTA a 16 pt
        Icon(icon, null, tint = c.fog, modifier = Modifier.size(40.dp))
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, style = Typo.emptyTitle, color = c.ink, textAlign = TextAlign.Center)
            subtitle?.let { Text(it, style = Typo.emptySub, color = c.smoke, textAlign = TextAlign.Center) }
        }
        if (cta != null && onCta != null) Text(cta, style = Typo.emptyCta.copy(textDecoration = TextDecoration.Underline), color = c.ink,
            modifier = Modifier.heightIn(min = 44.dp).clickable(role = Role.Button, onClick = onCta))
    }
}

/** ‹ mese anno › (chevron 14 smoke, mese `rowName`). */
@Composable
fun MonthBar(
    label: String, onPrevious: () -> Unit, onNext: () -> Unit, previousDescription: String, nextDescription: String,
    modifier: Modifier = Modifier, onReset: (() -> Unit)? = null,
) {
    val c = Bt.colors
    var forward by remember { mutableStateOf(true) }
    val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
    fun tick() = haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
    val reset = androidx.compose.runtime.rememberUpdatedState(onReset)
    Row(modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
        Box(Modifier.size(48.dp).clickable(role = Role.Button) { forward = false; tick(); onPrevious() }.semantics { contentDescription = previousDescription }, contentAlignment = Alignment.Center) {
            Icon(SfIcons.forName("chevron.left"), null, tint = c.ink, modifier = Modifier.size(22.dp))
        }
        // Il nome del mese scorre nel verso del tempo; tieni premuto per tornare a oggi.
        androidx.compose.animation.AnimatedContent(
            targetState = label,
            transitionSpec = {
                val way = if (forward) 1 else -1
                (slideInHorizontally(tween(Motion.MOVE)) { way * it / 4 } + fadeIn(tween(Motion.MOVE))) togetherWith
                    (slideOutHorizontally(tween(Motion.MOVE)) { -way * it / 4 } + fadeOut(tween(Motion.MOVE / 2)))
            },
            label = "month",
            modifier = Modifier.pointerInput(Unit) {
                detectTapGestures(onLongPress = {
                    reset.value?.let { haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress); it() }
                })
            },
        ) { Text(it, style = Typo.rowName, color = c.ink, modifier = Modifier.padding(horizontal = 12.dp), textAlign = TextAlign.Center) }
        Box(Modifier.size(48.dp).clickable(role = Role.Button) { forward = true; tick(); onNext() }.semantics { contentDescription = nextDescription }, contentAlignment = Alignment.Center) {
            Icon(SfIcons.forName("chevron.right"), null, tint = c.ink, modifier = Modifier.size(22.dp))
        }
    }
}

/** Quadrato icona categoria 38x38 raggio 12 (pianificato: nessun fill, bordo tratteggiato ambra). */
@Composable
fun CategoryIconBox(sfName: String, category: String, modifier: Modifier = Modifier, planned: Boolean = false, transfer: Boolean = false, size: Dp = 38.dp, radius: Dp = 12.dp) {
    val c = Bt.colors
    val tint = CategoryTint.tint(category).colors(c.isDark)
    val fg = when { planned -> c.plannedText; transfer -> c.transfer; else -> tint.foreground }
    val bg = when { planned -> Color.Transparent; transfer -> if (c.isDark) Color(0xFF1B2A3B) else Color(0xFFE4ECF6); else -> tint.background }
    Box(
        modifier.size(size).clip(RoundedCornerShape(radius)).background(bg)
            .then(if (planned) Modifier.dashedBorder(c.planned, radius) else Modifier),
        contentAlignment = Alignment.Center,
    ) { Icon(SfIcons.forName(if (transfer) "arrow.left.arrow.right" else sfName), null, tint = fg, modifier = Modifier.size(size * 0.5f)) }
}

enum class MovementKind { Expense, Income, Transfer }

/**
 * Riga movimento (§1.4 + S-80 §6.2): icona 38, titolo `rowName` (+ `repeat` se serie / badge split), metadati caption, importo a destra.
 * Colore importo: archiviato = smoke; pianificato = plannedText; uscita = ink; entrata = accent; trasferimento = transfer.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MovementRow(
    title: String, meta: String, amount: String, kind: MovementKind, categoryName: String, categoryIcon: String,
    modifier: Modifier = Modifier, planned: Boolean = false, recurring: Boolean = false, compact: Boolean = false,
    compactSplitFooter: Boolean = false,
    metaTail: String? = null, horizontalPadding: Dp = 14.dp,
    splitPresentation: com.bucktrail.android.ui.splits.SplitRowPresentation? = null,
    onClick: (() -> Unit)? = null, onLongClick: (() -> Unit)? = null,
) {
    val c = Bt.colors
    val role = splitPresentation?.role
    val isArchivedSplit = role is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Archived
    val isInvalidSplit = role is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Invalid
    val isReimbursement = role is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Reimbursement
    val color = when {
        isArchivedSplit -> c.smoke
        planned -> c.plannedText
        kind == MovementKind.Income -> c.accent
        kind == MovementKind.Transfer -> c.transfer
        else -> c.ink
    }
    val sign = when (kind) { MovementKind.Expense -> "\u2212"; MovementKind.Income -> "+"; MovementKind.Transfer -> "" }
    val largeFont = androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.6f

    val splitBadge: Pair<String, Color>? = when (role) {
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Open -> "person.2.fill" to c.planned
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Settled -> "person.2.fill" to c.accent
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Archived -> "person.2.fill" to c.smoke
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.ReadOnlyFuture -> "lock.fill" to c.smoke
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Invalid -> "person.2.fill" to c.danger
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Reimbursement, null -> null
    }

    val iconBox: @Composable () -> Unit = {
        when {
            isReimbursement -> Box(
                Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft),
                contentAlignment = Alignment.Center,
            ) { Icon(SfIcons.forName("arrow.uturn.down"), null, tint = c.accent, modifier = Modifier.size(19.dp)) }
            isInvalidSplit && !planned -> Box(
                Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(c.dangerSoft),
                contentAlignment = Alignment.Center,
            ) { Icon(SfIcons.forName(categoryIcon), null, tint = c.danger, modifier = Modifier.size(19.dp)) }
            isArchivedSplit && !planned -> Box(
                Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(c.divider),
                contentAlignment = Alignment.Center,
            ) { Icon(SfIcons.forName(categoryIcon), null, tint = c.smoke, modifier = Modifier.size(19.dp)) }
            else -> CategoryIconBox(categoryIcon, categoryName, planned = planned, transfer = kind == MovementKind.Transfer)
        }
    }

    val metadataContent: @Composable () -> Unit = {
        val highlighted = splitPresentation?.highlightedMetadata
        when {
            !highlighted.isNullOrEmpty() -> {
                if (largeFont) {
                    val prefix = if (meta.isEmpty()) "" else "$meta · "
                    Text(
                        androidx.compose.ui.text.buildAnnotatedString {
                            if (prefix.isNotEmpty()) {
                                pushStyle(androidx.compose.ui.text.SpanStyle(color = c.smoke))
                                append(prefix)
                                pop()
                            }
                            pushStyle(androidx.compose.ui.text.SpanStyle(color = c.ink, fontWeight = FontWeight.Medium))
                            append(highlighted)
                            pop()
                        },
                        style = Typo.caption.copy(fontFeatureSettings = "tnum"),
                        maxLines = 2,
                    )
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (meta.isNotEmpty()) {
                            Text(meta, style = Typo.caption, color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                            Text(" · ", style = Typo.caption, color = c.smoke, maxLines = 1, softWrap = false)
                        }
                        Text(highlighted, style = Typo.caption.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = c.ink, maxLines = 1, softWrap = false)
                    }
                }
            }
            !metaTail.isNullOrEmpty() -> {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(meta, style = Typo.caption, color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    Text(metaTail, style = Typo.caption, color = c.smoke, maxLines = 1, softWrap = false)
                }
            }
            else -> Text(meta, style = Typo.caption, color = c.smoke, maxLines = if (largeFont) 2 else 1, overflow = TextOverflow.Ellipsis)
        }
    }

    Column(
        modifier.fillMaxWidth()
            .then(if (onClick != null || onLongClick != null) Modifier.combinedClickable(onClick = { onClick?.invoke() }, onLongClick = onLongClick) else Modifier)
            .padding(horizontal = horizontalPadding, vertical = if (compact) 10.dp else Dim.rowVPad.dp),
        verticalArrangement = Arrangement.spacedBy(if (compactSplitFooter && splitPresentation != null) 5.dp else 8.dp),
    ) {
        if (largeFont) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                iconBox()
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(title, style = Typo.rowName, color = c.ink, modifier = Modifier.weight(1f, fill = false))
                        if (recurring) Icon(SfIcons.forName("repeat"), null, tint = c.smoke, modifier = Modifier.size(12.dp))
                        splitBadge?.let { (sym, col) -> Icon(SfIcons.forName(sym), null, tint = col, modifier = Modifier.size(13.dp)) }
                    }
                    metadataContent()
                    FitText(sign + amount, Typo.rowAmount, color, Modifier.fillMaxWidth(), minScale = 0.6f, textAlign = TextAlign.End)
                }
            }
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                iconBox()
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(title, style = Typo.rowName, color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                        if (recurring) Icon(SfIcons.forName("repeat"), null, tint = c.smoke, modifier = Modifier.size(12.dp))
                        splitBadge?.let { (sym, col) -> Icon(SfIcons.forName(sym), null, tint = col, modifier = Modifier.size(13.dp)) }
                    }
                    metadataContent()
                }
                Text(sign + amount, style = Typo.rowAmount, color = color, maxLines = 1, softWrap = false)
            }
        }

        if (splitPresentation != null && role !is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Reimbursement) {
            if (compactSplitFooter) {
                CompactSplitRowBar(
                    presentation = splitPresentation,
                    modifier = Modifier.padding(start = if (largeFont) 0.dp else 50.dp),
                )
            } else {
                SplitRowFooter(
                    presentation = splitPresentation,
                    largeFont = largeFont,
                    modifier = Modifier.padding(start = if (largeFont) 0.dp else 50.dp),
                )
            }
        }
    }
}

/** R-07: barra percentuale sottile (3 dp) integrata per «Ultimi movimenti» in Home. */
@Composable
private fun CompactSplitRowBar(
    presentation: com.bucktrail.android.ui.splits.SplitRowPresentation,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    when (val role = presentation.role) {
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Open -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Open(role.receivedFraction),
                    height = 3.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Settled -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Settled,
                    height = 3.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Archived -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Archived,
                    height = 3.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.ReadOnlyFuture -> {
            Row(
                modifier.clip(CircleShape).background(c.divider).padding(horizontal = 9.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(SfIcons.forName("lock.fill"), null, tint = c.smoke, modifier = Modifier.size(11.dp))
                Text(stringResource(com.bucktrail.android.R.string.split_future_readonly_title), style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.smoke, maxLines = 1)
            }
        }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Invalid -> Box(modifier) { NeedsAttentionPill() }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Reimbursement -> Unit
    }
}

@Composable
private fun SplitRowFooter(
    presentation: com.bucktrail.android.ui.splits.SplitRowPresentation,
    largeFont: Boolean,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    when (val role = presentation.role) {
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Open -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Open(role.receivedFraction),
                    height = 5.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                if (largeFont) {
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(role.receivedLabel, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke)
                        Text(role.remainingLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.plannedText)
                    }
                } else {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text(role.receivedLabel, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).padding(end = 6.dp))
                        Text(role.remainingLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.plannedText, maxLines = 1, softWrap = false)
                    }
                }
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Settled -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Settled,
                    height = 5.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.accent, modifier = Modifier.size(12.dp))
                        Text(role.summaryLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.accent, maxLines = 1)
                    }
                    Text("100%", style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke, maxLines = 1)
                }
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        is com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Archived -> {
            Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                com.bucktrail.android.ui.splits.SplitProgressBar(
                    style = com.bucktrail.android.ui.splits.SplitProgressBarStyle.Archived,
                    height = 5.dp,
                    accessibilityText = presentation.barAccessibilityLabel,
                )
                if (role.hasDuplicate) NeedsAttentionPill()
            }
        }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.ReadOnlyFuture -> {
            Row(
                modifier.clip(CircleShape).background(c.divider).padding(horizontal = 9.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(SfIcons.forName("lock.fill"), null, tint = c.smoke, modifier = Modifier.size(11.dp))
                Text(stringResource(com.bucktrail.android.R.string.split_future_readonly_title), style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.smoke, maxLines = 1)
            }
        }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Invalid -> {
            Box(modifier) { NeedsAttentionPill() }
        }
        com.bucktrail.android.ui.splits.SplitRowPresentation.Role.Reimbursement -> Unit
    }
}

@Composable
private fun NeedsAttentionPill() {
    val c = Bt.colors
    Row(
        Modifier.clip(RoundedCornerShape(8.dp)).background(c.dangerSoft).padding(horizontal = 9.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.danger, modifier = Modifier.size(11.dp))
        Text(stringResource(com.bucktrail.android.R.string.split_needs_fixing), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.danger, maxLines = 1)
    }
}

/** Ombra colorata (API 28+ rispetta i colori; sotto resta quella di default). */
fun Modifier.tintedShadow(elevation: Dp, shape: Shape, color: Color): Modifier =
    shadow(elevation, shape, clip = false, ambientColor = color, spotColor = color)

@Composable
fun HorizontalScrollRow(modifier: Modifier = Modifier, spacing: Dp = 8.dp, content: @Composable () -> Unit) {
    Row(modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(spacing), verticalAlignment = Alignment.CenterVertically) { content() }
}

/** Testo a una riga che riduce il corpo (fino a `minScale`) se non entra, come `minimumScaleFactor` iOS. */
@Composable
fun FitText(text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier, minScale: Float = 0.6f, textAlign: TextAlign? = null) {
    val fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale
    val scale = androidx.compose.runtime.remember(text, style.fontSize, fontScale) { androidx.compose.runtime.mutableFloatStateOf(1f) }
    Text(
        text, color = color, maxLines = 1, softWrap = false, textAlign = textAlign, modifier = modifier,
        // al limite del ridimensionamento meglio «…» di un importo tagliato in silenzio (sembrerebbe un altro numero)
        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
        style = style.copy(fontSize = style.fontSize * scale.floatValue, letterSpacing = style.letterSpacing),
        onTextLayout = {
            if ((it.hasVisualOverflow || it.didOverflowWidth) && scale.floatValue > minScale) {
                scale.floatValue = (scale.floatValue * 0.92f).coerceAtLeast(minScale)
            }
        },
    )
}

/** Pillola «MODALITÀ DEMO» (§4.12): `eye.fill`, monospace 11 bold, fondo `plannedSoft`, testo `plannedText`, ombra leggera. */
@Composable
fun DemoBanner(modifier: Modifier = Modifier) {
    val c = Bt.colors
    Box(modifier.fillMaxWidth().padding(vertical = 4.dp), contentAlignment = Alignment.Center) {
        Row(
            Modifier.tintedShadow(6.dp, CircleShape, c.ink.copy(alpha = 0.12f)).clip(CircleShape).background(c.plannedSoft).padding(horizontal = 12.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Icon(SfIcons.forName("eye"), null, tint = c.plannedText, modifier = Modifier.size(11.dp))
            Text(
                stringResource(com.bucktrail.android.R.string.modalita_demo), color = c.plannedText, maxLines = 1,
                style = Typo.caption.copy(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = 11.sp, letterSpacing = 0.5.sp),
            )
        }
    }
}

/** Banner sync (§1.4): capsula `ink` 85%, testo `paper` 11 medium, mai rosso, non cliccabile. `null` = nascosto (idle). */
@Composable
fun SyncBanner(status: com.bucktrail.android.sync.SyncStatus, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val content: Pair<String?, Int>? = when (status) {
        com.bucktrail.android.sync.SyncStatus.Idle -> null
        com.bucktrail.android.sync.SyncStatus.Syncing -> null to com.bucktrail.android.R.string.sync_in_corso
        is com.bucktrail.android.sync.SyncStatus.WaitingForRetry -> "clock.arrow.circlepath" to com.bucktrail.android.R.string.sync_in_sospeso
        com.bucktrail.android.sync.SyncStatus.Offline -> "wifi.slash" to com.bucktrail.android.R.string.sync_offline
    }
    androidx.compose.animation.AnimatedVisibility(content != null, modifier, enter = androidx.compose.animation.fadeIn() + androidx.compose.animation.slideInVertically { -it }, exit = androidx.compose.animation.fadeOut() + androidx.compose.animation.slideOutVertically { -it }) {
        val (icon, label) = content ?: return@AnimatedVisibility
        Row(
            Modifier.tintedShadow(5.dp, CircleShape, androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.14f)).clip(CircleShape).background(c.ink.copy(alpha = 0.85f)).padding(horizontal = 12.dp, vertical = 6.dp)
                .testTag("syncBanner"),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (icon == null) androidx.compose.material3.CircularProgressIndicator(Modifier.size(10.dp), color = c.paper, strokeWidth = 1.5.dp)
            else Icon(SfIcons.forName(icon), null, tint = c.paper, modifier = Modifier.size(10.dp))
            Text(stringResource(label), style = Typo.caption.copy(fontWeight = FontWeight.Medium, fontSize = 11.sp), color = c.paper, maxLines = 1)
        }
    }
}

/** Pulsante icona senza contenitore (gear, storico): 44x44, icona `ink` (iOS: tutte le schermate tranne la Home). */
@Composable
fun PlainIconButton(icon: String, description: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.size(48.dp).clickable(role = Role.Button, onClick = onClick).semantics { contentDescription = description }, contentAlignment = Alignment.Center) {
        Icon(SfIcons.forName(icon), null, tint = Bt.colors.ink, modifier = Modifier.size(19.dp))
    }
}
