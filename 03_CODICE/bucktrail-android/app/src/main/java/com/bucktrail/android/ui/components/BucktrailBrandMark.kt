package com.bucktrail.android.ui.components

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

// Animazione di apertura «Bucktrail» (T-SPLASH, approvata da Matteo il 2026-12-11), identica a iOS.
// Il logo è disegnato senza sfondo (lo sfondo lo dà il tema dell'utente). Il fotogramma finale è lo
// stesso logo che compare, statico, nelle schermate che prima usavano il cerchio a torta.

/** Un fotogramma dell'animazione; i tempi (ms) e le curve sono quelli del prototipo approvato. */
class BucktrailMarkFrame(
    val barScale: List<Float>,
    val barAlpha: List<Float>,
    val line: Float,
    val arrowScale: Float,
    val arrowAlpha: Float,
    val reveal: Float,
    val wordmark: Float,
    val shift: Float,
) {
    companion object {
        const val END = 3400.0
        const val HOLD = 450.0
        const val FADE = 350.0
        const val TOTAL = END + HOLD + FADE
        val Final = at(END)

        fun at(t: Double): BucktrailMarkFrame {
            fun clamp(x: Double) = min(1.0, max(0.0, x))
            fun pr(a: Double, b: Double) = clamp((t - a) / (b - a))
            fun out(x: Double) = 1 - (1 - x).pow(3)
            fun inOut(x: Double) = if (x < 0.5) 4 * x * x * x else 1 - (-2 * x + 2).pow(3) / 2
            fun back(x: Double): Double { val k = 1.4; return 1 + (k + 1) * (x - 1).pow(3) + k * (x - 1).pow(2) }
            val bars = (0..2).map { out(pr(250.0 + it * 150, 1050.0 + it * 150)) }
            val ap = pr(2000.0, 2400.0)
            return BucktrailMarkFrame(
                barScale = bars.map { it.toFloat() },
                barAlpha = bars.map { clamp(it * 4).toFloat() },
                line = inOut(pr(950.0, 2050.0)).toFloat(),
                arrowScale = (0.35 + 0.65 * back(ap)).toFloat(),
                arrowAlpha = clamp(ap * 3).toFloat(),
                reveal = out(pr(1800.0, 2500.0)).toFloat(),
                wordmark = out(pr(2300.0, 3300.0)).toFloat(),
                shift = (24 * (1 - inOut(pr(2200.0, 3100.0)))).toFloat(),
            )
        }
    }
}

/**
 * Un solo orologio per tutte le viste dell'apertura (quella a tutto schermo e quella dentro il velo
 * del blocco): restano sincronizzate e il «salta» vale per entrambe. Parte una volta per processo:
 * se l'app torna dallo stand-by l'animazione non riparte. Nei test strumentati è spenta.
 */
object OpeningGate {
    var finished by mutableStateOf(isDisabledForTests())
        private set
    private var startNanos = 0L
    private var offsetMs = 0.0
    private var started = false

    private fun isDisabledForTests() = runCatching { Class.forName("androidx.test.platform.app.InstrumentationRegistry") }.isSuccess

    fun elapsedMs(): Double = if (!started) 0.0 else (System.nanoTime() - startNanos) / 1_000_000.0 + offsetMs

    fun begin(reduceMotion: Boolean) {
        if (finished || started) return
        started = true
        startNanos = System.nanoTime()
        if (reduceMotion) offsetMs = BucktrailMarkFrame.END
    }

    /** Un tocco porta l'animazione subito al fotogramma finale. */
    fun skip() {
        if (finished || !started) return
        val now = elapsedMs()
        if (now < BucktrailMarkFrame.END) offsetMs += BucktrailMarkFrame.END - now
    }

    fun finish() { finished = true }
}

private class MarkColors(val bar: Color, val red: Color, val mid: Color, val green: Color, val amber: Color)

private fun markColors(dark: Boolean) = if (dark) {
    MarkColors(Color(0xFFE4E8E2), Color(0xFFE2573F), Color(0xFFD9A03A), Color(0xFF3FBF84), Color(0xFFDBA544))
} else {
    MarkColors(Color(0xFF2B2F2D), Color(0xFFB5251C), Color(0xFFD9A03A), Color(0xFF1F9A5E), Color(0xFFDBA544))
}

private fun trailPath() = Path().apply {
    moveTo(168f, 770f)
    cubicTo(250f, 700f, 310f, 625f, 350f, 617f)
    cubicTo(395f, 608f, 420f, 660f, 468f, 642f)
    cubicTo(525f, 620f, 550f, 535f, 625f, 525f)
    cubicTo(655f, 521f, 665f, 505f, 690f, 480f)
    lineTo(842f, 328f)
}

private fun arrowPath() = Path().apply {
    moveTo(886f, 286f); lineTo(869f, 358f); lineTo(811f, 302f); close()
}

/** Il logo senza sfondo, disegnato nelle coordinate dell'icona (finestra 770×560). */
@Composable
fun BucktrailLogo(frame: BucktrailMarkFrame = BucktrailMarkFrame.Final, width: Dp = 130.dp, modifier: Modifier = Modifier) {
    val dark = Bt.colors.isDark
    val trail = remember { trailPath() }
    val arrow = remember { arrowPath() }
    val trailLength = remember { PathMeasure().apply { setPath(trail, false) }.length }
    Canvas(
        modifier
            .width(width)
            .height(width * 560f / 770f)
            // Livello a parte: la linea «scava» lo spazio vuoto attorno a sé con BlendMode.Clear.
            .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen),
    ) {
        val s = size.width / 770f
        val col = markColors(dark)
        withTransform({
            scale(s, s, Offset.Zero)
            translate(-140f, -260f)
        }) {
            drawBars(frame, col)
            if (frame.line > 0.003f) {
                val seg = Path()
                PathMeasure().apply { setPath(trail, false) }.getSegment(0f, trailLength * frame.line, seg, true)
                // Scavo attorno alla linea.
                drawPath(seg, Color.Black, style = Stroke(80f, cap = StrokeCap.Round, join = StrokeJoin.Round), blendMode = BlendMode.Clear)
                // Linea: dal rosso all'ambra al verde.
                drawPath(
                    seg,
                    Brush.linearGradient(
                        0f to col.red, 0.5f to col.mid, 1f to col.green,
                        start = Offset(168f, 770f), end = Offset(842f, 328f),
                    ),
                    style = Stroke(28f, cap = StrokeCap.Round, join = StrokeJoin.Round),
                )
            }
            if (frame.arrowAlpha > 0f) {
                withTransform({
                    translate(840f, 330f)
                    scale(frame.arrowScale, frame.arrowScale, Offset.Zero)
                    translate(-840f, -330f)
                }) {
                    drawPath(arrow, col.green, alpha = frame.arrowAlpha)
                    drawPath(arrow, col.green, alpha = frame.arrowAlpha, style = Stroke(8f, join = StrokeJoin.Round))
                }
            }
        }
    }
}

private fun DrawScope.drawBars(f: BucktrailMarkFrame, col: MarkColors) {
    fun grown(i: Int, block: DrawScope.() -> Unit) = withTransform({
        translate(0f, 800f)
        scale(1f, max(f.barScale[i], 0.001f), Offset.Zero)
        translate(0f, -800f)
    }) { block() }

    grown(0) { drawRoundRect(col.bar, Offset(230f, 540f), Size(140f, 260f), CornerRadius(42f), alpha = f.barAlpha[0]) }
    grown(1) { drawRoundRect(col.bar, Offset(442f, 420f), Size(140f, 380f), CornerRadius(42f), alpha = f.barAlpha[1]) }
    // Terza barra: nasce come le altre; al contatto con la freccia si colora di verde e ambra
    // con un'onda che parte dal punto di contatto.
    grown(2) {
        val a = f.barAlpha[2]
        val barClip = Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(Rect(Offset(653f, 300f), Size(141f, 500f)), CornerRadius(42f))) }
        clipPath(barClip) {
            drawRect(col.bar, Offset(640f, 290f), Size(170f, 520f), alpha = a)
            if (f.reveal > 0f) {
                val r = f.reveal * 470f
                val centre = Offset(790f, 368f)
                val circle = Path().apply { addOval(Rect(centre, r)) }
                clipPath(circle) {
                    drawRect(col.amber, Offset(640f, 290f), Size(170f, 520f), alpha = a)
                    val poly = Path().apply { moveTo(640f, 290f); lineTo(810f, 290f); lineTo(810f, 348f); lineTo(640f, 518f); close() }
                    drawPath(poly, col.green, alpha = a)
                }
                if (f.reveal < 1f) drawPath(circle, col.green.copy(alpha = 0.7f * (1 - f.reveal)), style = Stroke(7f))
            }
        }
    }
}

/** Logo con la scritta «Bucktrail» sotto (Space Grotesk Bold, come il titolo dell'app). */
@Composable
fun BucktrailBrandMark(
    frame: BucktrailMarkFrame = BucktrailMarkFrame.Final,
    logoWidth: Dp = 130.dp,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier.semantics { contentDescription = "Bucktrail" },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(20.dp),
    ) {
        BucktrailLogo(frame, logoWidth, Modifier.offset(y = frame.shift.dp))
        val w = frame.wordmark
        androidx.compose.material3.Text(
            "Bucktrail",
            style = Typo.wordmark.copy(letterSpacing = (0.16f * (1 - w) - 0.02f).em),
            color = Bt.colors.ink,
            modifier = Modifier
                .offset(y = (12f * (1 - w)).dp)
                .alpha(w)
                .blur((6f * (1 - w)).dp, BlurredEdgeTreatment.Unbounded),
        )
    }
}

/**
 * Animazione a tutto schermo: sta sopra a tutto, anche prima del blocco biometrico e del login.
 * Un tocco la porta subito alla fine; poi si dissolve nella schermata successiva.
 */
@Composable
fun BucktrailOpeningOverlay(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var tick by remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        val reduce = runCatching {
            Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        }.getOrDefault(false)
        OpeningGate.begin(reduce)
        while (!OpeningGate.finished) {
            androidx.compose.runtime.withFrameNanos { tick = it }
            if (OpeningGate.elapsedMs() >= BucktrailMarkFrame.TOTAL) OpeningGate.finish()
        }
    }
    @Suppress("UNUSED_EXPRESSION") tick
    val t = OpeningGate.elapsedMs()
    val fadeStart = BucktrailMarkFrame.END + BucktrailMarkFrame.HOLD
    val alpha = (1 - min(1.0, max(0.0, (t - fadeStart) / BucktrailMarkFrame.FADE))).toFloat()
    Box(
        modifier
            .fillMaxSize()
            .alpha(alpha)
            .background(Bt.colors.paper)
            .pointerInput(Unit) { detectTapGestures { OpeningGate.skip() } },
        contentAlignment = Alignment.Center,
    ) {
        BucktrailBrandMark(BucktrailMarkFrame.at(t))
    }
}
