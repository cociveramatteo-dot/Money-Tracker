package com.bucktrail.android.ui.guide

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.ThinDivider
import androidx.compose.ui.unit.Dp
import com.bucktrail.android.ui.components.Tab
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.delay
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Overlay unificato per Giro guidato (velo + buco + bolla), Scelta capitolo, Fine capitolo e Mappe a pallini.
 * Va montato una volta sul root (`BucktrailApp`) e nello slot `overlay` dei fogli che ospitano tappe/mappe.
 */
@Composable
fun GuideHostOverlay(
    host: GuideTourHost,
    isDemoMode: Boolean,
    onSetDemoMode: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val controller = LocalGuideController.current ?: return
    val currentStep = controller.currentStep
    val activeMap = controller.activeMap
    val showStep = currentStep != null && currentStep.host == host
    val showMap = activeMap != null && activeMap.host == host
    val showPicker = host == GuideTourHost.ROOT && controller.isShowingChapterPicker
    val finishedChapter = if (host == GuideTourHost.ROOT) controller.completedChapterSummary else null

    if (!showStep && !showMap && !showPicker && finishedChapter == null) return

    Box(modifier = modifier.fillMaxSize().zIndex(100f)) {
        if (showStep) {
            val steps = controller.currentChapterSteps
            val index = controller.currentStepIndex
            BackHandler { controller.cancelTour(onSetDemoMode) }
            TourSpotlightLayer(
                step = currentStep,
                stepNumber = index + 1,
                totalSteps = max(1, steps.size),
                isLastStep = index + 1 >= steps.size,
                host = host,
                controller = controller,
                onSkip = { controller.cancelTour(onSetDemoMode) },
                onNext = { controller.advanceStep() },
                onBack = if (index > 0) ({ controller.previousStep() }) else null,
                onMissingAnchor = { controller.skipMissingAnchorIfNeeded(currentStep.id) },
            )
        }

        if (showMap) {
            BackHandler { controller.closeMap() }
            GuideMapOverlayLayer(
                map = GuideCatalog.map(activeMap),
                host = host,
                controller = controller,
                onSwitchSibling = activeMap.siblingMap?.let { sibling -> { controller.switchMap(sibling) } },
                onClose = { controller.closeMap() },
            )
        }

        if (showPicker) {
            BackHandler { controller.cancelTour(onSetDemoMode) }
            GuideChapterPickerOverlay(
                completedChapters = controller.completedChapters,
                onSelect = { chapter -> controller.startChapter(chapter, isDemoMode, onSetDemoMode) },
                onDismiss = { controller.cancelTour(onSetDemoMode) },
            )
        }

        if (finishedChapter != null) {
            BackHandler { controller.exitTourToUserData(onSetDemoMode) }
            GuideChapterDoneOverlay(
                chapter = finishedChapter,
                onNextChapter = finishedChapter.nextChapter?.let { next ->
                    { controller.startChapter(next, isDemoMode, onSetDemoMode) }
                },
                onReturnToUserData = { controller.exitTourToUserData(onSetDemoMode) },
            )
        }
    }
}

private enum class ArrowEdge { TOP, BOTTOM, NONE }

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TourSpotlightLayer(
    step: GuideTourStep,
    stepNumber: Int,
    totalSteps: Int,
    isLastStep: Boolean,
    host: GuideTourHost,
    controller: GuideController,
    onSkip: () -> Unit,
    onNext: () -> Unit,
    onBack: (() -> Unit)? = null,
    onMissingAnchor: () -> Unit,
) {
    val c = Bt.colors
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val veilColor = if (c.isDark) Color(0xAD050706) else Color(0xA3121614)
    val ringColor = c.heroAccent
    val statusTopPx = WindowInsets.statusBars.getTop(density).toFloat()
    val navBottomPx = WindowInsets.navigationBars.getBottom(density).toFloat()
    val imeBottomPx = WindowInsets.ime.getBottom(density).toFloat()

    var bubbleHeightPx by remember(step.id) { mutableIntStateOf(with(density) { 195.dp.roundToPx() }) }

    val entry = controller.anchors.recordFor(step.anchor, host)
        ?: step.fallbackAnchor?.let { controller.anchors.recordFor(it, host) }

    // Sicurezza: se l'ancora non compare entro 2.8s (es. dati demo modificati), salta senza bloccare il giro.
    LaunchedEffect(step.id) {
        delay(2800)
        val ready = controller.anchors.recordFor(step.anchor, host)
            ?: step.fallbackAnchor?.let { controller.anchors.recordFor(it, host) }
        if (ready == null) onMissingAnchor()
    }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val wPx = constraints.maxWidth.toFloat()
        val hPx = constraints.maxHeight.toFloat()
        val padMarginPx = with(density) { 4.dp.toPx() }

        val resolvedHole: Pair<Rect, Float>? = entry?.let { rec ->
            if (rec.rectInRoot.bottom <= 8f || rec.rectInRoot.top >= hPx - 8f) return@let null
            val padPx = with(density) { rec.paddingDp.dp.toPx() }
            val rPx = with(density) { (rec.cornerRadiusDp + min(rec.paddingDp, 4f)).dp.toPx() }
            val left = max(padMarginPx, rec.rectInRoot.left - padPx)
            val top = max(padMarginPx, rec.rectInRoot.top - padPx)
            val right = min(wPx - padMarginPx, rec.rectInRoot.right + padPx)
            val bottom = min(hPx - padMarginPx, rec.rectInRoot.bottom + padPx)
            if (right > left + 8f && bottom > top + 8f) {
                Rect(left, top, right, bottom) to rPx
            } else null
        }

        // 1. Velo scuro edge-to-edge con buco EvenOdd + anello verde #5FD19B
        Canvas(modifier = Modifier.fillMaxSize()) {
            if (resolvedHole != null) {
                val (holeRect, cornerPx) = resolvedHole
                val path = Path().apply {
                    fillType = PathFillType.EvenOdd
                    addRect(Rect(0f, 0f, size.width, size.height))
                    addRoundRect(RoundRect(holeRect, CornerRadius(cornerPx, cornerPx)))
                }
                drawPath(path, color = veilColor)
                drawRoundRect(
                    color = ringColor,
                    topLeft = Offset(holeRect.left, holeRect.top),
                    size = Size(holeRect.width, holeRect.height),
                    cornerRadius = CornerRadius(cornerPx, cornerPx),
                    style = Stroke(width = 2.dp.toPx()),
                )
            } else {
                drawRect(color = veilColor)
            }
        }

        // 2. Hit-testing selettivo: se allowHoleInteraction == true, i 4 quadranti fuori dal buco assorbono i tocchi
        // mentre l'interno del buco è 100% pass-through (gesti reali: swipe, tap ✓, tap ±, tap occhio, tap Da recuperare).
        if (resolvedHole != null && step.allowHoleInteraction) {
            val hole = resolvedHole.first
            val noRipple = remember { MutableInteractionSource() }
            val focusManager = androidx.compose.ui.platform.LocalFocusManager.current
            if (hole.top > 0f) {
                Box(
                    Modifier
                        .offset { IntOffset(0, 0) }
                        .size(with(density) { wPx.toDp() }, with(density) { hole.top.toDp() })
                        .clickable(interactionSource = noRipple, indication = null) { focusManager.clearFocus() },
                )
            }
            if (hPx - hole.bottom > 0f) {
                Box(
                    Modifier
                        .offset { IntOffset(0, hole.bottom.roundToInt()) }
                        .size(with(density) { wPx.toDp() }, with(density) { (hPx - hole.bottom).toDp() })
                        .clickable(interactionSource = noRipple, indication = null) { focusManager.clearFocus() },
                )
            }
            if (hole.left > 0f) {
                Box(
                    Modifier
                        .offset { IntOffset(0, hole.top.roundToInt()) }
                        .size(with(density) { hole.left.toDp() }, with(density) { hole.height.toDp() })
                        .clickable(interactionSource = noRipple, indication = null) { focusManager.clearFocus() },
                )
            }
            if (wPx - hole.right > 0f) {
                Box(
                    Modifier
                        .offset { IntOffset(hole.right.roundToInt(), hole.top.roundToInt()) }
                        .size(with(density) { (wPx - hole.right).toDp() }, with(density) { hole.height.toDp() })
                        .clickable(interactionSource = noRipple, indication = null) {},
                )
            }
        } else {
            val noRipple = remember { MutableInteractionSource() }
            Box(
                Modifier
                    .fillMaxSize()
                    .clickable(interactionSource = noRipple, indication = null) {},
            )
        }

        // 3. Bolla esplicativa con posizionamento intelligente (mai sotto barra navigazione / tab bar / tastiera / status bar)
        if (resolvedHole != null) {
            val hole = resolvedHole.first
            val largeFont = density.fontScale >= 1.35f
            val sideMarginDp = if (largeFont || maxWidth < 375.dp) 12.dp else 18.dp
            val bubbleWidthDp = if (largeFont) {
                (maxWidth - sideMarginDp * 2).coerceAtLeast(240.dp)
            } else {
                minOf(348.dp, (maxWidth - sideMarginDp * 2).coerceAtLeast(240.dp))
            }
            val bubbleWidthPx = with(density) { bubbleWidthDp.toPx() }
            val bubbleLeftPx = ((wPx - bubbleWidthPx) / 2f).coerceAtLeast(0f)

            val topLimitPx = statusTopPx + with(density) { 10.dp.toPx() }
            val reservedBottomDp = if (host == GuideTourHost.ROOT) 94.dp else 14.dp
            val bottomLimitPx = hPx - max(navBottomPx, imeBottomPx) - with(density) { reservedBottomDp.toPx() }
            val gapPx = with(density) { 16.dp.toPx() }
            val availableTotalPx = max(with(density) { 140.dp.toPx() }, bottomLimitPx - topLimitPx)
            val estHeightPx = min(bubbleHeightPx.toFloat(), availableTotalPx)

            val spaceBelow = bottomLimitPx - (hole.bottom + gapPx)
            val spaceAbove = (hole.top - gapPx) - topLimitPx

            val placeBelow = when (step.preferredPlacement) {
                GuideBubblePlacement.BELOW -> spaceBelow >= estHeightPx || spaceBelow >= spaceAbove
                GuideBubblePlacement.ABOVE -> !(spaceAbove >= estHeightPx || spaceAbove >= spaceBelow)
                GuideBubblePlacement.AUTO -> spaceBelow >= spaceAbove
            }

            val rawArrowX = hole.center.x - bubbleLeftPx
            val arrowMarginPx = with(density) { 26.dp.toPx() }
            val clampedArrowXPx = rawArrowX.coerceIn(arrowMarginPx, max(arrowMarginPx, bubbleWidthPx - arrowMarginPx))

            val minScrollablePx = with(density) { 150.dp.toPx() }
            val (bubbleTopPx, arrowEdge, maxBubbleHeightPx) = when {
                placeBelow && spaceBelow >= minScrollablePx ->
                    Triple(hole.bottom + gapPx, ArrowEdge.TOP, spaceBelow)
                !placeBelow && spaceAbove >= minScrollablePx -> {
                    val clampedH = min(estHeightPx, spaceAbove)
                    Triple(hole.top - gapPx - clampedH, ArrowEdge.BOTTOM, spaceAbove)
                }
                else -> {
                    val idealTop = if (placeBelow) {
                        min(bottomLimitPx - estHeightPx, hole.bottom + gapPx)
                    } else {
                        max(topLimitPx, hole.top - gapPx - estHeightPx)
                    }
                    val clampedTop = idealTop.coerceIn(topLimitPx, max(topLimitPx, bottomLimitPx - estHeightPx))
                    val edge = when {
                        clampedTop >= hole.bottom + with(density) { 4.dp.toPx() } -> ArrowEdge.TOP
                        clampedTop + estHeightPx <= hole.top - with(density) { 4.dp.toPx() } -> ArrowEdge.BOTTOM
                        else -> ArrowEdge.NONE
                    }
                    Triple(clampedTop, edge, availableTotalPx)
                }
            }

            val stepTitle = stringResource(step.titleRes)
            val announcement = stringResource(R.string.guide_step_announcement, stepNumber, totalSteps, stepTitle)
            val progressA11y = stringResource(R.string.guide_step_progress_a11y, stepNumber, totalSteps)
            val bubbleShape = RoundedCornerShape(20.dp)
            val arrowSizePx = with(density) { 14.dp.toPx() }

            Box(
                modifier = Modifier
                    .offset { IntOffset(bubbleLeftPx.roundToInt(), bubbleTopPx.roundToInt()) }
                    .width(bubbleWidthDp)
                    .onSizeChanged { sz ->
                        if (kotlin.math.abs(sz.height - bubbleHeightPx) > 2) bubbleHeightPx = sz.height
                    }
                    .semantics {
                        liveRegion = LiveRegionMode.Polite
                        contentDescription = announcement
                    }
                    .testTag("guide_tour_bubble_${step.id}"),
            ) {
                // Freccia romboidale centrata sull'elemento
                if (arrowEdge == ArrowEdge.TOP) {
                    Box(
                        Modifier
                            .offset { IntOffset((clampedArrowXPx - arrowSizePx / 2f).roundToInt(), with(density) { (-6).dp.roundToPx() }) }
                            .size(14.dp)
                            .rotate(45f)
                            .clip(RoundedCornerShape(3.dp))
                            .background(c.surface),
                    )
                } else if (arrowEdge == ArrowEdge.BOTTOM) {
                    Box(
                        Modifier
                            .align(Alignment.BottomStart)
                            .offset { IntOffset((clampedArrowXPx - arrowSizePx / 2f).roundToInt(), with(density) { 6.dp.roundToPx() }) }
                            .size(14.dp)
                            .rotate(45f)
                            .clip(RoundedCornerShape(3.dp))
                            .background(c.surface),
                    )
                }

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = with(density) { maxBubbleHeightPx.toDp() }.coerceAtLeast(150.dp))
                        .shadow(16.dp, bubbleShape)
                        .clip(bubbleShape)
                        .background(c.surface)
                        .border(1.dp, c.fog.copy(alpha = 0.7f), bubbleShape)
                        .verticalScroll(rememberScrollState())
                        .padding(start = 18.dp, end = 18.dp, top = 16.dp, bottom = 14.dp),
                ) {
                    Text(
                        text = stringResource(step.chapter.shortLabelRes).uppercase(),
                        style = Typo.caption.copy(fontSize = 11.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.4.sp),
                        color = c.accent,
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = stepTitle,
                        style = Typo.sectionTitle,
                        color = c.ink,
                        modifier = Modifier.semantics { heading() },
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = stringResource(step.bodyRes),
                        style = Typo.secondary,
                        color = c.smoke,
                    )

                    step.gestureRes?.let { gRes ->
                        Spacer(Modifier.height(10.dp))
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(12.dp))
                                .background(c.accentSoft)
                                .padding(horizontal = 12.dp, vertical = 7.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            Icon(SfIcons.forName("hand.point.up.left.fill"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                            Text(
                                text = stringResource(gRes),
                                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                color = c.accent,
                            )
                        }
                    }

                    Spacer(Modifier.height(14.dp))

                    val dotsComposable: @Composable () -> Unit = {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.semantics { contentDescription = progressA11y },
                        ) {
                            for (i in 1..totalSteps) {
                                Box(
                                    Modifier
                                        .width(if (i == stepNumber) 16.dp else 6.dp)
                                        .height(6.dp)
                                        .clip(CircleShape)
                                        .background(if (i == stepNumber) c.ink else c.fog),
                                )
                            }
                        }
                    }

                    val buttonsComposable: @Composable () -> Unit = {
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (onBack != null) {
                                Box(
                                    modifier = Modifier
                                        .size(48.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .clickable(role = Role.Button) {
                                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                            onBack()
                                        }
                                        .testTag("guide_tour_back"),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(
                                        SfIcons.forName("chevron.left"),
                                        contentDescription = stringResource(R.string.guide_back),
                                        tint = c.smoke,
                                        modifier = Modifier.size(18.dp),
                                    )
                                }
                            }
                            Box(
                                modifier = Modifier
                                    .heightIn(min = 48.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) {
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        onSkip()
                                    }
                                    .padding(horizontal = 12.dp)
                                    .testTag("guide_tour_skip"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = stringResource(R.string.guide_skip),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.smoke,
                                    maxLines = 1,
                                )
                            }
                            Box(
                                modifier = Modifier
                                    .heightIn(min = 48.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.ink)
                                    .clickable(role = Role.Button) {
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        onNext()
                                    }
                                    .padding(horizontal = 18.dp)
                                    .testTag(if (isLastStep) "guide_tour_finish" else "guide_tour_next"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = stringResource(if (isLastStep) R.string.guide_finish else R.string.guide_next),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.paper,
                                    maxLines = 1,
                                )
                            }
                        }
                    }

                    if (largeFont || bubbleWidthDp < 336.dp) {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            dotsComposable()
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { buttonsComposable() }
                        }
                    } else {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            dotsComposable()
                            buttonsComposable()
                        }
                    }
                }
            }
        }
    }
}

/** Scelta del capitolo del Giro guidato (tavola `Giro1.png` pannello 1). */
@Composable
private fun GuideChapterPickerOverlay(
    completedChapters: Set<GuideChapterId>,
    onSelect: (GuideChapterId) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val sheetShape = RoundedCornerShape(topStart = 30.dp, topEnd = 30.dp)
    val closeDesc = stringResource(R.string.chiudi)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(if (c.isDark) Color(0x99050706) else Color(0x8C121614))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onDismiss)
            .testTag("guide_chapter_picker"),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 600.dp)
                .fillMaxWidth()
                .shadow(24.dp, sheetShape)
                .clip(sheetShape)
                .background(c.paper)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 22.dp),
        ) {
            Box(
                Modifier
                    .align(Alignment.CenterHorizontally)
                    .size(width = 40.dp, height = 5.dp)
                    .clip(CircleShape)
                    .background(c.fog),
            )
            Spacer(Modifier.height(12.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.guide_tour_title), style = Typo.wordmark, color = c.ink)
                    Text(stringResource(R.string.guide_tour_picker_subtitle), style = Typo.secondary, color = c.smoke)
                }
                Spacer(Modifier.width(8.dp))
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(CircleShape)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onDismiss()
                        }
                        .semantics { contentDescription = closeDesc }
                        .testTag("guide_chapter_picker_close"),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        Modifier.size(34.dp).clip(CircleShape).background(c.fog.copy(alpha = 0.6f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(SfIcons.forName("xmark"), null, tint = c.smoke, modifier = Modifier.size(15.dp))
                    }
                }
            }
            Spacer(Modifier.height(14.dp))
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                GuideChapterId.entries.forEach { chapter ->
                    val stepsCount = GuideCatalog.steps(chapter).size
                    val isDone = chapter in completedChapters
                    val isRec = chapter.isRecommended && !isDone
                    val rowShape = RoundedCornerShape(16.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 60.dp)
                            .clip(rowShape)
                            .background(c.surface)
                            .border(if (isRec) 2.dp else 1.dp, if (isRec) c.accent else c.divider, rowShape)
                            .clickable(role = Role.Button) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSelect(chapter)
                            }
                            .padding(horizontal = 14.dp, vertical = 12.dp)
                            .testTag("guide_chapter_${chapter.raw}"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(if (isDone || isRec) c.accent else c.accentSoft),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (isDone) {
                                Icon(SfIcons.forName("checkmark"), null, tint = c.onAccent, modifier = Modifier.size(14.dp))
                            } else {
                                Text(
                                    text = "${chapter.number}",
                                    style = Typo.secondary.copy(fontWeight = FontWeight.Bold),
                                    color = if (isRec) c.onAccent else c.accent,
                                )
                            }
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                Text(
                                    text = stringResource(chapter.titleRes),
                                    style = Typo.rowName.copy(fontWeight = FontWeight.Bold),
                                    color = c.ink,
                                    modifier = Modifier.weight(1f, fill = false),
                                )
                                if (isRec) {
                                    Text(
                                        text = stringResource(R.string.guide_recommended_badge),
                                        style = Typo.caption.copy(fontSize = 10.5.sp, fontWeight = FontWeight.Bold),
                                        color = c.accent,
                                        maxLines = 1,
                                    )
                                }
                            }
                            Text(
                                text = if (chapter == GuideChapterId.BASICS) {
                                    stringResource(R.string.guide_chapter_steps_1min, stepsCount)
                                } else {
                                    stringResource(R.string.guide_chapter_steps_count, stepsCount)
                                },
                                style = Typo.caption,
                                color = c.smoke,
                            )
                        }
                        Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                    }
                }
            }
        }
    }
}

/** Schermata «Fatto» a fine capitolo (tavola `Giro2.png` pannello 2). */
@Composable
private fun GuideChapterDoneOverlay(
    chapter: GuideChapterId,
    onNextChapter: (() -> Unit)?,
    onReturnToUserData: () -> Unit,
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val cardShape = RoundedCornerShape(24.dp)
    val btnShape = RoundedCornerShape(14.dp)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(if (c.isDark) Color(0xA6050706) else Color(0x99121614))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
            .padding(horizontal = 24.dp)
            .testTag("guide_chapter_done_${chapter.raw}"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 350.dp)
                .fillMaxWidth()
                .shadow(24.dp, cardShape)
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.fog.copy(alpha = 0.6f), cardShape)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 22.dp, vertical = 26.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(
                Modifier.size(54.dp).clip(CircleShape).background(c.accentSoft),
                contentAlignment = Alignment.Center,
            ) {
                Icon(SfIcons.forName("checkmark"), null, tint = c.accent, modifier = Modifier.size(26.dp))
            }
            Spacer(Modifier.height(14.dp))
            Text(
                text = stringResource(chapter.doneTitleRes),
                style = Typo.wordmark,
                color = c.ink,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(8.dp))
            Text(
                text = stringResource(chapter.doneBodyRes),
                style = Typo.secondary,
                color = c.smoke,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                val next = chapter.nextChapter
                if (next != null && onNextChapter != null) {
                    val nextTitle = stringResource(next.titleRes)
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clip(btnShape)
                            .background(c.ink)
                            .clickable(role = Role.Button) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onNextChapter()
                            }
                            .padding(horizontal = 16.dp, vertical = 12.dp)
                            .testTag("guide_done_nextChapter"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = stringResource(R.string.guide_next_chapter_cta, nextTitle),
                            style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                            color = c.paper,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .clip(btnShape)
                        .background(c.surface)
                        .border(1.dp, c.fog, btnShape)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onReturnToUserData()
                        }
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                        .testTag("guide_done_returnData"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = stringResource(R.string.guide_return_to_data),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

/** Mappa a pallini numerati su coordinate reali (`GuideAnchorRegistry`) + legenda collassabile (Mappe1..5.png). */
@Composable
private fun GuideMapOverlayLayer(
    map: GuideMapDefinition,
    host: GuideTourHost,
    controller: GuideController,
    onSwitchSibling: (() -> Unit)?,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    var legendCollapsed by remember(map.id) { mutableStateOf(false) }
    var legendHeightPx by remember(map.id) { mutableIntStateOf(with(density) { 240.dp.roundToPx() }) }
    val navBottomPx = WindowInsets.navigationBars.getBottom(density).toFloat()
    val statusTopPx = WindowInsets.statusBars.getTop(density).toFloat()

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .testTag("guide_map_overlay_${map.id.raw}"),
    ) {
        val wPx = constraints.maxWidth.toFloat()
        val hPx = constraints.maxHeight.toFloat()
        // Stessa logica di «Primi passi»: aperta sopra la tab bar a 12 dp dai bordi; chiusa in pillola alta 58 a sinistra
        // del «+» (in Statistiche, senza «+», da bordo a bordo). In Impostazioni sempre da bordo a bordo.
        val isRoot = host == GuideTourHost.ROOT
        val pill = isRoot && legendCollapsed
        val hasFab = isRoot && map.id.tab != Tab.Statistics
        val legendBottomDp = if (!isRoot) 12 else if (legendCollapsed) com.bucktrail.android.ui.theme.Dim.fabBottom else com.bucktrail.android.ui.theme.Dim.tabBarReserved + 4
        val legendStartDp = if (pill) com.bucktrail.android.ui.theme.Dim.fabEnd else 12
        val legendEndDp = if (pill) (if (hasFab) com.bucktrail.android.ui.theme.Dim.fabEnd * 2 + com.bucktrail.android.ui.theme.Dim.fabSize else com.bucktrail.android.ui.theme.Dim.fabEnd) else 12
        val bottomPadPx = navBottomPx + with(density) { legendBottomDp.dp.toPx() }
        val legendTopY = hPx - bottomPadPx - legendHeightPx
        val pinMaxY = legendTopY - with(density) { 16.dp.toPx() }
        val pinMinY = statusTopPx + with(density) { 16.dp.toPx() }
        val pinMarginX = with(density) { 18.dp.toPx() }

        // Pallini numerati ancorati alle posizioni reali (solo sopra la legenda, mai tagliati)
        map.pins.forEach { pin ->
            val rec = controller.anchors.recordFor(pin.anchor, host)
            if (rec != null && rec.rectInRoot.width > 1f && rec.rectInRoot.height > 1f) {
                val rect = rec.rectInRoot
                if (rect.bottom > pinMinY && rect.top < pinMaxY) {
                    val raw = when (pin.placement) {
                        GuidePinPlacement.CENTER -> Offset(rect.center.x, rect.center.y)
                        GuidePinPlacement.TOP_TRAILING -> Offset(rect.right - with(density) { 4.dp.toPx() }, rect.top + with(density) { 4.dp.toPx() })
                        GuidePinPlacement.TRAILING_CENTER -> Offset(rect.right - with(density) { 10.dp.toPx() }, rect.center.y)
                        GuidePinPlacement.LEADING_CENTER -> Offset(rect.left + with(density) { 10.dp.toPx() }, rect.center.y)
                        GuidePinPlacement.TOP_LEADING -> Offset(rect.left + with(density) { 8.dp.toPx() }, rect.top + with(density) { 6.dp.toPx() })
                        GuidePinPlacement.EDGE_TOP_TRAILING -> Offset(rect.right - with(density) { 14.dp.toPx() }, rect.top - with(density) { 3.dp.toPx() })
                        GuidePinPlacement.BOTTOM_TRAILING -> Offset(rect.right - with(density) { 8.dp.toPx() }, rect.bottom - with(density) { 6.dp.toPx() })
                    }
                    if (raw.y <= pinMaxY) {
                        val isHighlighted = controller.highlightedMapPin == pin.number
                        val diameterDp = if (isHighlighted) 30.dp else 24.dp
                        val radiusPx = with(density) { (diameterDp / 2).toPx() }
                        val px = raw.x.coerceIn(pinMarginX, max(pinMarginX, wPx - pinMarginX))
                        val py = raw.y.coerceIn(pinMinY, max(pinMinY, pinMaxY))
                        val a11y = "${pin.number}. ${stringResource(pin.titleRes)}: ${stringResource(pin.bodyRes)}"
                        Box(
                            modifier = Modifier
                                .offset { IntOffset((px - radiusPx).roundToInt(), (py - radiusPx).roundToInt()) }
                                .size(diameterDp)
                                .shadow(5.dp, CircleShape)
                                .clip(CircleShape)
                                .background(c.accent)
                                .border(2.5.dp, c.surface, CircleShape)
                                .clickable(role = Role.Button) {
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    controller.highlightedMapPin = if (isHighlighted) null else pin.number
                                    if (legendCollapsed) legendCollapsed = false
                                }
                                .semantics { contentDescription = a11y }
                                .testTag("guide_map_pin_${pin.number}"),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = "${pin.number}",
                                style = Typo.caption.copy(fontSize = 12.5.sp, fontWeight = FontWeight.Bold),
                                color = c.onAccent,
                            )
                        }
                    }
                }
            }
        }

        // Scheda legenda collassabile in basso
        val legendShape = RoundedCornerShape(20.dp)
        val expandedFraction = if (maxHeight < 780.dp) 0.34f else 0.40f
        val maxLegendH = maxHeight * expandedFraction
        Column(
            modifier = Modifier
                .align(if (pill) Alignment.BottomStart else Alignment.BottomCenter)
                .padding(start = legendStartDp.dp, end = legendEndDp.dp)
                .padding(bottom = with(density) { bottomPadPx.toDp() })
                .widthIn(max = if (pill) Dp.Unspecified else 580.dp)
                .fillMaxWidth()
                .then(if (legendCollapsed) Modifier.height(58.dp) else Modifier)
                .onSizeChanged { sz ->
                    if (kotlin.math.abs(sz.height - legendHeightPx) > 2) legendHeightPx = sz.height
                }
                .shadow(14.dp, legendShape)
                .clip(legendShape)
                .background(c.surface)
                .border(1.dp, c.fog, legendShape),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 40.dp)
                        .testTag("guide_map_toggle")
                        .clickable(role = Role.Button) { legendCollapsed = !legendCollapsed },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                ) {
                    FitText(
                        text = stringResource(map.titleRes),
                        style = Typo.rowName.copy(fontWeight = FontWeight.Bold),
                        color = c.ink,
                        minScale = 0.56f,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Icon(
                        SfIcons.forName(if (legendCollapsed) "chevron.up" else "chevron.down"),
                        null,
                        tint = c.smoke,
                        modifier = Modifier.size(14.dp),
                    )
                }

                if (onSwitchSibling != null && map.id.pageIndexInPair != null) {
                    val page = map.id.pageIndexInPair!!
                    Box(
                        modifier = Modifier
                            .heightIn(min = 38.dp)
                            .clip(CircleShape)
                            .background(c.accentSoft)
                            .clickable(role = Role.Button) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onSwitchSibling()
                            }
                            .padding(horizontal = 10.dp)
                            .testTag("guide_map_switchPage"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "$page/2 · ${if (page == 1) "→" else "←"}",
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            maxLines = 1,
                        )
                    }
                }

                Box(
                    modifier = Modifier
                        .heightIn(min = 38.dp)
                        .clip(CircleShape)
                        .background(c.ink)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onClose()
                        }
                        .padding(horizontal = 12.dp)
                        .testTag("guide_map_close"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = stringResource(R.string.chiudi),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.paper,
                        maxLines = 1,
                    )
                }
            }

            if (!legendCollapsed) {
                ThinDivider(color = c.divider)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = (maxLegendH - 54.dp).coerceAtLeast(110.dp))
                        .verticalScroll(rememberScrollState()),
                ) {
                    map.pins.forEachIndexed { idx, pin ->
                        val isHighlighted = controller.highlightedMapPin == pin.number
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(if (isHighlighted) c.accentSoft.copy(alpha = 0.5f) else Color.Transparent)
                                .clickable(role = Role.Button) {
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    controller.highlightedMapPin = if (isHighlighted) null else pin.number
                                    controller.requestScroll(pin.anchor)
                                }
                                .padding(horizontal = 16.dp, vertical = 5.5.dp),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(11.dp),
                        ) {
                            Box(
                                Modifier.size(24.dp).clip(CircleShape).background(c.accent),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    "${pin.number}",
                                    style = Typo.caption.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold),
                                    color = c.onAccent,
                                )
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                Text(
                                    stringResource(pin.titleRes),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.Bold),
                                    color = c.ink,
                                )
                                Text(
                                    stringResource(pin.bodyRes),
                                    style = Typo.caption,
                                    color = c.smoke,
                                )
                            }
                        }
                        if (idx < map.pins.lastIndex) {
                            ThinDivider(Modifier.padding(start = 51.dp), c.divider)
                        }
                    }
                    map.noteRes?.let { nRes ->
                        Text(
                            text = stringResource(nRes),
                            style = Typo.caption,
                            color = c.smoke,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp).padding(bottom = 4.dp),
                        )
                    }
                }
            }
        }
    }
}
