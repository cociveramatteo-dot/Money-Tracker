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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.DialogStatusBarEffect
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch

/**
 * Schermata di benvenuto in 4 pagine (S-91a, tavola `Benvenuto.png`, parità iOS `WelcomeView`).
 * Compare una sola volta per installazione, oppure da Guida → «Rivedi il benvenuto».
 * Illustrazioni Compose adattive (tema chiaro/scuro, 7 lingue, 360dp e fontScale fino a 2.0).
 */
@Composable
fun WelcomeDialog(onFinish: () -> Unit) {
    Dialog(
        onDismissRequest = onFinish,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false,
        ),
    ) {
        DialogStatusBarEffect()
        WelcomeScreenContent(onFinish = onFinish)
    }
}

@Composable
fun WelcomeScreenContent(onFinish: () -> Unit) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val pagerState = rememberPagerState(initialPage = 0, pageCount = { 4 })

    data class WelcomePage(val index: Int, val titleRes: Int, val bodyRes: Int)

    val pages = listOf(
        WelcomePage(0, R.string.guide_welcome_w1_title, R.string.guide_welcome_w1_body),
        WelcomePage(1, R.string.guide_welcome_w2_title, R.string.guide_welcome_w2_body),
        WelcomePage(2, R.string.guide_welcome_w3_title, R.string.guide_welcome_w3_body),
        WelcomePage(3, R.string.guide_welcome_w4_title, R.string.guide_welcome_w4_body),
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(c.paper)
            .systemBarsPadding()
            .testTag("welcome_screen"),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 600.dp)
                .fillMaxSize(),
        ) {
            // Top bar con «Salta» (≥48dp)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 4.dp),
                horizontalArrangement = Arrangement.End,
            ) {
                Box(
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onFinish()
                        }
                        .padding(horizontal = 14.dp)
                        .testTag("welcome_skip"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = stringResource(R.string.guide_skip),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.smoke,
                    )
                }
            }

            // 4 pagine scorrevoli
            HorizontalPager(
                state = pagerState,
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
            ) { pageIndex ->
                val page = pages[pageIndex]
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState())
                        .padding(bottom = 16.dp),
                ) {
                    WelcomeIllustrationCard(
                        pageIndex = page.index,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 24.dp)
                            .padding(top = 6.dp, bottom = 22.dp),
                    )
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 26.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Text(
                            text = stringResource(page.titleRes),
                            style = Typo.screenTitle,
                            color = c.ink,
                            modifier = Modifier
                                .semantics { heading() }
                                .testTag("welcome_title_${page.index}"),
                        )
                        Text(
                            text = stringResource(page.bodyRes),
                            style = Typo.rowName.copy(fontWeight = FontWeight.Normal),
                            color = c.smoke,
                            modifier = Modifier.testTag("welcome_body_${page.index}"),
                        )
                    }
                }
            }

            // Puntini + pulsante Avanti / Inizia
            val isLast = pagerState.currentPage == pages.lastIndex
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 26.dp)
                    .padding(top = 10.dp, bottom = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    repeat(pages.size) { idx ->
                        val active = idx == pagerState.currentPage
                        Box(
                            modifier = Modifier
                                .width(if (active) 18.dp else 6.dp)
                                .height(6.dp)
                                .clip(CircleShape)
                                .background(if (active) c.ink else c.fog),
                        )
                    }
                }

                val btnShape = RoundedCornerShape(Dim.buttonRadius.dp)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = Dim.buttonHeight.dp)
                        .clip(btnShape)
                        .background(c.ink)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            if (isLast) {
                                onFinish()
                            } else {
                                scope.launch { pagerState.animateScrollToPage(pagerState.currentPage + 1) }
                            }
                        }
                        .padding(horizontal = 20.dp, vertical = 14.dp)
                        .testTag(if (isLast) "welcome_start" else "welcome_next"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = stringResource(if (isLast) R.string.guide_welcome_start else R.string.guide_next),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.paper,
                    )
                }
            }
        }
    }
}

@Composable
private fun WelcomeIllustrationCard(pageIndex: Int, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val shape = RoundedCornerShape(26.dp)
    val density = LocalDensity.current
    // L'anteprima visiva mantiene proporzioni stabili anche con fontScale 2.0 (il testo reale sotto scala liberamente)
    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, 1.1f))) {
        Box(
            modifier = modifier
                .heightIn(min = 270.dp)
                .clip(shape)
                .background(c.paper)
                .border(1.dp, c.fog, shape)
                .padding(14.dp),
            contentAlignment = Alignment.Center,
        ) {
            when (pageIndex) {
                0 -> TrailIllustration()
                1 -> QuickAddIllustration()
                2 -> WhatIfIllustration()
                else -> PrivacyIllustration()
            }
        }
    }
}

@Composable
private fun TrailIllustration() {
    val c = Bt.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(c.hero)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(stringResource(R.string.saldo_attuale), style = Typo.caption, color = c.heroSecondary)
            FitText("22.289,81 €", Typo.heroAmountSm, c.heroText, minScale = 0.7f)
            Canvas(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(64.dp)
                    .padding(vertical = 4.dp),
            ) {
                val w = size.width
                val h = size.height
                val midX = w * 0.44f
                val realPath = Path().apply {
                    moveTo(4f, h * 0.25f)
                    cubicTo(w * 0.16f, h * 0.58f, w * 0.28f, h * 0.44f, midX, h * 0.56f)
                }
                drawPath(realPath, color = c.heroAccent, style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round))

                val planPath = Path().apply {
                    moveTo(midX, h * 0.56f)
                    lineTo(w - 8f, h * 0.64f)
                }
                drawPath(
                    planPath,
                    color = c.heroPlanned,
                    style = Stroke(
                        width = 2.5.dp.toPx(),
                        cap = StrokeCap.Round,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 10f)),
                    ),
                )
                drawCircle(c.heroAccent.copy(alpha = 0.26f), radius = 10.dp.toPx(), center = Offset(midX, h * 0.56f))
                drawCircle(c.heroAccent, radius = 5.dp.toPx(), center = Offset(midX, h * 0.56f))
                listOf(0.55f, 0.74f, 0.96f).forEach { f ->
                    drawCircle(c.heroPlanned, radius = 3.5.dp.toPx(), center = Offset(w * f, h * (0.56f + (f - 0.44f) * 0.15f)))
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Column {
                    Text(stringResource(R.string.saldo_atteso_a_fine_mese), style = Typo.caption, color = c.heroSecondary)
                    Text("21.685,08 €", style = Typo.rowAmount, color = c.heroPlanned)
                }
                Box(
                    Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(c.heroPlanned.copy(alpha = 0.14f))
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                ) {
                    Text("+26,66 €", style = Typo.caption.copy(fontWeight = FontWeight.Bold), color = c.heroPlanned)
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            MiniAccountTile(stringResource(R.string.demo_account_conto), "13.420,66 €", c.accent, Modifier.weight(1f))
            MiniAccountTile(stringResource(R.string.demo_account_risparmi), "7.662,00 €", c.transfer, Modifier.weight(1f))
        }
    }
}

@Composable
private fun MiniAccountTile(name: String, amount: String, dotColor: androidx.compose.ui.graphics.Color, modifier: Modifier) {
    val c = Bt.colors
    Column(
        modifier
            .clip(RoundedCornerShape(14.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(14.dp))
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Box(Modifier.size(8.dp).clip(RoundedCornerShape(2.dp)).background(dotColor))
            Text(name, style = Typo.caption, color = c.smoke, maxLines = 1)
        }
        FitText(amount, Typo.secondary.copy(fontWeight = FontWeight.Bold), c.ink, minScale = 0.7f)
    }
}

@Composable
private fun QuickAddIllustration() {
    val c = Bt.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(c.surface)
                .border(1.dp, c.divider, RoundedCornerShape(18.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(stringResource(R.string.importo).uppercase(), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
            Text("-€ 42,50", style = Typo.heroAmountSm, color = c.ink)
            Box(Modifier.fillMaxWidth().height(1.dp).background(c.divider))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.demo_tx_supermercato), style = Typo.rowName, color = c.ink)
                Box(
                    Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .background(c.accentSoft)
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                ) {
                    Text(stringResource(R.string.cibo), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accent)
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            QuickChipPill("widgets", stringResource(R.string.guide_quick_widget_title), Modifier.weight(1f))
            QuickChipPill("dashboard", stringResource(R.string.guide_step_5_1_title), Modifier.weight(1f))
        }
    }
}

@Composable
private fun QuickChipPill(icon: String, label: String, modifier: Modifier) {
    val c = Bt.colors
    Row(
        modifier
            .clip(RoundedCornerShape(14.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(14.dp))
            .padding(horizontal = 10.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(Modifier.size(28.dp).clip(RoundedCornerShape(8.dp)).background(c.accentSoft), contentAlignment = Alignment.Center) {
            Icon(SfIcons.forName(icon), null, tint = c.accent, modifier = Modifier.size(16.dp))
        }
        Text(label, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.ink, maxLines = 2)
    }
}

@Composable
private fun WhatIfIllustration() {
    val c = Bt.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(c.surface)
                .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(30.dp).clip(CircleShape).background(c.dangerSoft), contentAlignment = Alignment.Center) {
                    Text("−", style = Typo.rowName.copy(fontWeight = FontWeight.Bold), color = c.danger)
                }
                Text(stringResource(R.string.guide_demo_whatif_expense), style = Typo.rowName, color = c.ink)
            }
            Text("−450,00 €", style = Typo.rowAmount, color = c.danger)
        }
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(c.surface)
                .border(1.dp, c.fog, RoundedCornerShape(18.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(stringResource(R.string.saldo_atteso_a_fine_mese), style = Typo.caption, color = c.smoke)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("21.685 €", style = Typo.rowAmount, color = c.smoke)
                Text("→", style = Typo.secondary, color = c.smoke)
                Text("21.235 €", style = Typo.rowAmount, color = c.plannedText)
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(c.divider))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(stringResource(R.string.split_to_recover), style = Typo.caption, color = c.smoke)
                Text("+26,66 €", style = Typo.caption.copy(fontWeight = FontWeight.Bold), color = c.accent)
            }
        }
    }
}

@Composable
private fun PrivacyIllustration() {
    val c = Bt.colors
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(20.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft), contentAlignment = Alignment.Center) {
                Icon(SfIcons.forName("lock.shield"), null, tint = c.accent, modifier = Modifier.size(20.dp))
            }
            Column {
                Text(stringResource(R.string.guide_hub_e2e_title), style = Typo.rowName.copy(fontWeight = FontWeight.Bold), color = c.ink)
                Text(stringResource(R.string.guide_welcome_w4_card_sub), style = Typo.caption, color = c.smoke)
            }
        }
        Text(
            stringResource(R.string.guide_welcome_w4_card_body),
            style = Typo.secondary,
            color = c.smoke,
        )
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(c.dangerSoft)
                .padding(10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(SfIcons.forName("lock.shield"), null, tint = c.danger, modifier = Modifier.size(16.dp))
            Text(
                stringResource(R.string.guide_welcome_w4_card_warn),
                style = Typo.caption,
                color = c.danger,
            )
        }
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(c.ink)
                .padding(horizontal = 14.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("CSV", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.paper)
            Text("JSON", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.paper)
            Text("PDF", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.paper)
        }
    }
}
