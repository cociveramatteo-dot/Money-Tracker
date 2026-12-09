package com.bucktrail.android.ui.guide

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

/**
 * Riquadro suggerimento inline (S-91a, tavole `Tip1..3.png`, parità iOS `GuideTipCard`).
 * Vive nel flusso della pagina (la pagina scorre sotto, nessuna sovrapposizione con tab bar o FAB).
 */
@Composable
fun GuideTipCard(
    tip: GuideTipDefinition,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    onCta: (() -> Unit)? = null,
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val shape = RoundedCornerShape(18.dp)
    val closeDesc = stringResource(R.string.guide_tip_close_a11y)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .testTag("guide_tip_${tip.id.raw}"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .shadow(4.dp, shape, ambientColor = c.ink.copy(alpha = 0.08f), spotColor = c.ink.copy(alpha = 0.08f))
                .clip(shape)
                .background(c.surface)
                .border(1.dp, c.fog, shape),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 14.dp, top = 12.dp, bottom = 12.dp, end = 48.dp),
                horizontalArrangement = Arrangement.spacedBy(11.dp),
                verticalAlignment = Alignment.Top,
            ) {
                Box(
                    modifier = Modifier
                        .size(30.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(c.accentSoft),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName("lightbulb"), null, tint = c.accent, modifier = Modifier.size(16.dp))
                }
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(
                        text = stringResource(tip.titleRes),
                        style = Typo.rowName.copy(fontWeight = FontWeight.Bold),
                        color = c.ink,
                    )
                    Text(
                        text = stringResource(tip.bodyRes),
                        style = Typo.secondary,
                        color = c.smoke,
                    )
                    if (tip.ctaRes != null && onCta != null) {
                        Spacer(Modifier.height(5.dp))
                        Box(
                            modifier = Modifier
                                .heightIn(min = 38.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(c.accent)
                                .clickable(role = Role.Button) {
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    onCta()
                                }
                                .padding(horizontal = 14.dp, vertical = 8.dp)
                                .testTag("guide_tip_cta_${tip.id.raw}"),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = stringResource(tip.ctaRes),
                                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                color = c.onAccent,
                            )
                        }
                    }
                }
            }
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .size(48.dp)
                    .clickable(role = Role.Button) {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onDismiss()
                    }
                    .semantics { contentDescription = closeDesc }
                    .testTag("guide_tip_close_${tip.id.raw}"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(SfIcons.forName("xmark"), null, tint = c.smoke, modifier = Modifier.size(15.dp))
            }
        }
        if (tip.pointsDownward) {
            Canvas(
                modifier = Modifier
                    .offset(y = (-1).dp)
                    .size(width = 16.dp, height = 8.dp),
            ) {
                val p = Path().apply {
                    moveTo(0f, 0f)
                    lineTo(size.width / 2f, size.height)
                    lineTo(size.width, 0f)
                    close()
                }
                drawPath(p, color = c.surface)
                val stroke = Path().apply {
                    moveTo(0f, 0f)
                    lineTo(size.width / 2f, size.height)
                    lineTo(size.width, 0f)
                }
                drawPath(stroke, color = c.fog, style = Stroke(width = 1.dp.toPx()))
            }
        }
    }
}

/**
 * Wrapper collegato a `LocalGuideController`: mostra la card solo se le condizioni + regole globali
 * sono soddisfatte, registra la visualizzazione una volta alla comparsa e libera lo slot all'uscita.
 */
@Composable
fun GuideInlineTipSlot(
    id: GuideTipId,
    condition: Boolean,
    isDemoMode: Boolean,
    isPaywallOpen: Boolean = false,
    isModalSheetOpen: Boolean = false,
    modifier: Modifier = Modifier,
    onCta: (() -> Unit)? = null,
) {
    val controller = LocalGuideController.current ?: return
    val ctx = controller.tipContext(
        isDemoMode = isDemoMode,
        isPaywallOpen = isPaywallOpen,
        isModalSheetOpen = isModalSheetOpen,
    )
    // Un solo suggerimento alla volta (S-91r): compare solo la scheda ATTIVA; la prenotazione dello slot è qui sotto.
    val tips = controller.tips
    val revision = tips.revision
    val eligible = (ctx.forcedTipId != null || tips.activeTipId == id) &&
        tips.canShow(id, conditionMet = condition, context = ctx)
    LaunchedEffect(id, condition, isDemoMode, isModalSheetOpen, revision) {
        if (tips.activeTipId == null) tips.markDisplayedIfEligible(id, conditionMet = condition, context = ctx)
    }
    DisposableEffect(id) {
        onDispose { tips.releaseActiveSlot(id) }
    }
    if (eligible) {
        val def = GuideCatalog.tip(id)
        GuideTipCard(
            tip = def,
            onDismiss = { controller.tips.dismiss(id) },
            modifier = modifier,
            onCta = onCta?.let { action ->
                {
                    val inv = def.invalidatingAction
                    if (inv != null) controller.tips.recordAction(inv) else controller.tips.dismiss(id)
                    action()
                }
            },
        )
    }
}
