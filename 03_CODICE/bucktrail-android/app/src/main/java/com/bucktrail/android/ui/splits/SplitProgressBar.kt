package com.bucktrail.android.ui.splits

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.bucktrail.android.ui.theme.Bt
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

sealed interface SplitProgressBarStyle {
    data class Open(val receivedFraction: Double) : SplitProgressBarStyle
    data object Settled : SplitProgressBarStyle
    data object Archived : SplitProgressBarStyle
}

/**
 * Barretta di avanzamento «Sentiero» per le spese divise (mockup 04–07, parità con `SplitProgressBar.swift`):
 * - Aperto: verde pieno (`accent`) per il ricevuto + tratteggio ambra (`planned`) per il residuo;
 * - Saldato: barra piena verde (`accent`);
 * - Archiviato: barra piena grigia (`fog`).
 */
@Composable
fun SplitProgressBar(
    style: SplitProgressBarStyle,
    modifier: Modifier = Modifier,
    height: Dp = 5.dp,
    accessibilityText: String? = null,
) {
    val c = Bt.colors
    val semMod = if (accessibilityText != null) {
        modifier.clearAndSetSemantics { contentDescription = accessibilityText }
    } else {
        modifier.clearAndSetSemantics { }
    }
    Canvas(semMod.fillMaxWidth().height(height)) {
        val w = size.width
        val h = size.height
        if (w <= 0f || h <= 0f) return@Canvas
        val radius = CornerRadius(h / 2f, h / 2f)

        when (style) {
            SplitProgressBarStyle.Settled -> {
                drawRoundRect(c.accent, topLeft = Offset.Zero, size = Size(w, h), cornerRadius = radius)
            }
            SplitProgressBarStyle.Archived -> {
                drawRoundRect(c.fog, topLeft = Offset.Zero, size = Size(w, h), cornerRadius = radius)
            }
            is SplitProgressBarStyle.Open -> {
                val fraction = if (style.receivedFraction.isFinite()) {
                    style.receivedFraction.coerceIn(0.0, 1.0).toFloat()
                } else 0f
                val gap = if (fraction > 0f && fraction < 1f) 5.dp.toPx() else 0f
                val greenWidth = if (fraction > 0f) max(h, (w - gap) * fraction) else 0f

                if (greenWidth > 0f) {
                    drawRoundRect(
                        color = c.accent,
                        topLeft = Offset.Zero,
                        size = Size(min(w, greenWidth), h),
                        cornerRadius = radius,
                    )
                }

                val dashStart = if (greenWidth > 0f) greenWidth + gap else 0f
                val remainingWidth = w - dashStart
                if (remainingWidth > 1f) {
                    val idealDash = 11.dp.toPx()
                    val dashGap = 4.dp.toPx()
                    val step = idealDash + dashGap
                    val count = max(1, floor((remainingWidth + dashGap) / step).toInt())
                    val totalGaps = max(0, count - 1) * dashGap
                    val dashWidth = max(h, (remainingWidth - totalGaps) / count)
                    var x = dashStart
                    for (i in 0 until count) {
                        val clampedW = min(dashWidth, w - x)
                        if (clampedW <= 0f) break
                        drawRoundRect(
                            color = c.planned,
                            topLeft = Offset(x, 0f),
                            size = Size(clampedW, h),
                            cornerRadius = radius,
                        )
                        x += dashWidth + dashGap
                    }
                }
            }
        }
    }
}
