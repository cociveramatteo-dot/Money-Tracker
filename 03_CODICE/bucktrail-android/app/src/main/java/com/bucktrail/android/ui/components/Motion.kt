package com.bucktrail.android.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp

/**
 * Un solo ritmo per tutta l'app (come `Motion` su iOS): brevi, senza rimbalzi.
 * «Rimuovi animazioni» di Android le azzera da solo (scala della durata a 0).
 */
object Motion {
    const val MOVE = 320
    const val DRAW = 550
    const val POP = 240
    const val STAGGER = 22
}

/** Frazione che parte da zero alla prima comparsa e poi segue il valore. */
@Composable
fun filling(value: Float, delayMs: Int = 0): Float {
    var done by rememberSaveable { mutableStateOf(false) }
    val shown = remember { Animatable(if (done) value else 0f) }
    LaunchedEffect(value) {
        if (done) shown.animateTo(value, tween(Motion.MOVE, easing = FastOutSlowInEasing))
        else {
            shown.animateTo(value, tween(Motion.DRAW, 40 + delayMs, FastOutSlowInEasing))
            done = true
        }
    }
    return shown.value
}

/** Entrata in sequenza: dissolvenza e piccola salita. Non blocca i tocchi. */
fun Modifier.popIn(index: Int, rise: Int = 8, from: Float = 0.96f): Modifier = composed {
    var done by rememberSaveable { mutableStateOf(false) }
    val t = remember { Animatable(if (done) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!done) {
            t.animateTo(1f, tween(Motion.POP, minOf(index, 8) * Motion.STAGGER, FastOutSlowInEasing))
            done = true
        }
    }
    graphicsLayer {
        alpha = t.value
        translationY = (1f - t.value) * rise.dp.toPx()
        val s = from + (1f - from) * t.value
        scaleX = s
        scaleY = s
    }
}
