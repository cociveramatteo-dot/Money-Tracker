package com.bucktrail.android.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.domain.BalanceTrail
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

/**
 * Il saldo come sentiero: tratto pieno verde fino a oggi, tratteggio ambra dal punto di oggi alla fine del mese.
 * Nessuna cifra (non va oscurata) e nascosta a TalkBack: l'informazione sta già nei testi.
 */
@Composable
fun TrailView(
    trail: BalanceTrail, firstLabel: String, todayLabel: String, lastLabel: String, modifier: Modifier = Modifier,
    dayLabel: (Int) -> String = { it.toString() }, moneyText: (java.math.BigDecimal) -> String = { it.toPlainString() },
    riskLinesByDay: Map<Int, List<String>> = emptyMap(),
) {
    val c = Bt.colors
    Column(modifier.fillMaxWidth().clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // Il sentiero si traccia dal primo del mese a oggi e poi avanti.
        val drawn = filling(1f)
        // Punti toccabili: oggi, i pianificati e la fine del mese. Un tocco apre la nuvoletta, un tocco altrove (o 4 secondi) la chiude.
        val stops = remember(trail) { (listOf(trail.actual.last()) + trail.plannedMarks + listOfNotNull(trail.projected.lastOrNull())).distinctBy { it.day } }
        var selected by remember(trail) { mutableStateOf<Int?>(null) }
        androidx.compose.runtime.LaunchedEffect(selected) { if (selected != null) { kotlinx.coroutines.delay(4000); selected = null } }
        selected?.let { day ->
            val stop = stops.firstOrNull { it.day == day }
            if (stop != null) {
                val risky = riskLinesByDay[day]
                Column(
                    Modifier.fillMaxWidth().clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                        .background(if (risky != null) c.danger.copy(alpha = 0.18f) else c.heroText.copy(alpha = 0.12f))
                        .padding(horizontal = 12.dp, vertical = 6.dp).testTag("home_trailBubble"),
                ) {
                    Text(dayLabel(stop.day) + " · " + moneyText(stop.balance), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.heroText)
                    risky?.forEach { Text(it, style = Typo.caption, color = c.heroText) }
                }
            }
        }
        Canvas(Modifier.fillMaxWidth().height(56.dp).testTag("home_trailChart").pointerInput(stops) {
            detectTapGestures { p ->
                val inset = 12.dp.toPx()
                fun x(day: Int) = inset + (if (trail.daysInMonth > 1) (day - 1f) / (trail.daysInMonth - 1f) else 0f) * (size.width - 2 * inset)
                val nearest = stops.minByOrNull { kotlin.math.abs(x(it.day) - p.x) }
                selected = if (nearest != null && kotlin.math.abs(x(nearest.day) - p.x) <= 32.dp.toPx() && selected != nearest.day) nearest.day else null
            }
        }.drawWithContent {
            clipRect(right = size.width * drawn) { this@drawWithContent.drawContent() }
        }) {
            val inset = 12.dp.toPx()
            val vInset = 8.dp.toPx()
            val all = trail.actual + trail.projected
            val min = all.minOf { it.balance.toDouble() }
            val max = all.maxOf { it.balance.toDouble() }
            val span = max - min
            fun x(day: Int) = inset + (if (trail.daysInMonth > 1) (day - 1f) / (trail.daysInMonth - 1f) else 0f) * (size.width - 2 * inset)
            fun y(v: java.math.BigDecimal) =
                if (span <= 0.0) size.height / 2 else (vInset + (1 - (v.toDouble() - min) / span) * (size.height - 2 * vInset)).toFloat()

            val real = Path()
            trail.actual.forEachIndexed { i, p -> if (i == 0) real.moveTo(x(p.day), y(p.balance)) else real.lineTo(x(p.day), y(p.balance)) }
            drawPath(real, c.heroAccent, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            val todayPoint = trail.actual.last()
            val tx = x(todayPoint.day); val ty = y(todayPoint.balance)

            if (trail.hasPlanned) {
                val dashed = Path().apply {
                    moveTo(tx, ty)
                    trail.projected.filter { it.day > trail.today }.forEach { lineTo(x(it.day), y(it.balance)) }
                    if (trail.today == trail.daysInMonth) trail.projected.lastOrNull()?.let { lineTo(x(it.day), y(it.balance)) }
                }
                drawPath(dashed, c.heroPlanned, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(1f, 7.dp.toPx()))))
                trail.plannedMarks.filter { it.day != trail.today && it.day != trail.daysInMonth }.forEach {
                    drawCircle(c.hero, 4.dp.toPx(), Offset(x(it.day), y(it.balance)))
                    drawCircle(c.heroPlanned, 4.dp.toPx(), Offset(x(it.day), y(it.balance)), style = Stroke(2.dp.toPx()))
                }
                trail.projected.lastOrNull()?.let { drawCircle(c.heroPlanned, 4.5.dp.toPx(), Offset(x(it.day), y(it.balance))) }
            }
            drawCircle(c.heroAccent.copy(alpha = 0.18f), 12.dp.toPx(), Offset(tx, ty))
            drawCircle(c.heroAccent, 5.5.dp.toPx(), Offset(tx, ty))
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(firstLabel, style = Typo.caption, color = c.heroSecondary)
            Text(todayLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.heroAccent)
            Text(lastLabel, style = Typo.caption, color = c.heroSecondary)
        }
    }
}
