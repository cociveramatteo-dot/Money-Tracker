package com.bucktrail.android.ui.guide

import android.os.Build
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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.shortcuts.ShortcutSetup
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.PrimaryButton
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.delay

private enum class GuideSubPage {
    HUB,
    PRIMI_PASSI,
    MAPS,
    QUICK_ADD,
    GESTURES,
    E2E,
    TRIAL,
}

/**
 * Centro «Guida» aperto da Impostazioni → Guida (S-91a, tavola `Guida.png` pannello 2, parità iOS `GuideHubView`).
 * Ospita tutte le sottopagine (Primi passi, Mappe, Widget/Tile Android, Gesti utili, Protezione avanzata,
 * Prova e acquisto dietro flag) più «Rivedi il benvenuto» e «Rivedi i suggerimenti».
 */
@Composable
fun GuideHubSheet(
    progress: GuideGettingStartedProgress,
    isDemoMode: Boolean,
    onSetDemoMode: (Boolean) -> Unit,
    onOpenWalletSetup: () -> Unit,
    onCloseSettingsAndGuide: () -> Unit,
    onClose: () -> Unit,
) {
    val controller = LocalGuideController.current ?: return
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    var subPage by remember { mutableStateOf(GuideSubPage.HUB) }
    var showReplayWelcome by remember { mutableStateOf(false) }
    var tipsToastNonce by remember { mutableIntStateOf(0) }
    var tipsToastVisible by remember { mutableStateOf(false) }

    LaunchedEffect(tipsToastNonce) {
        if (tipsToastNonce > 0) {
            tipsToastVisible = true
            delay(2400L)
            tipsToastVisible = false
        }
    }

    val title = when (subPage) {
        GuideSubPage.HUB -> stringResource(R.string.guide_title)
        GuideSubPage.PRIMI_PASSI -> stringResource(R.string.guide_hub_gs_title)
        GuideSubPage.MAPS -> stringResource(R.string.guide_hub_maps_title)
        GuideSubPage.QUICK_ADD -> stringResource(R.string.guide_hub_quick_title)
        GuideSubPage.GESTURES -> stringResource(R.string.guide_hub_gestures_title)
        GuideSubPage.E2E -> stringResource(R.string.guide_hub_e2e_title)
        GuideSubPage.TRIAL -> stringResource(R.string.guide_hub_trial_title)
    }

    SheetPage(
        title = title,
        onDismiss = {
            if (subPage == GuideSubPage.HUB) onClose() else subPage = GuideSubPage.HUB
        },
        leading = if (subPage != GuideSubPage.HUB) ({
            BarAction(
                stringResource(R.string.guide_title),
                { subPage = GuideSubPage.HUB },
                pill = false,
                color = c.accent,
                modifier = Modifier.testTag("guide_subpage_back"),
            )
        }) else null,
        trailing = {
            BarAction(stringResource(R.string.chiudi), onClose, Modifier.testTag("guide_hub_close"))
        },
        largeTitle = subPage == GuideSubPage.HUB || subPage == GuideSubPage.GESTURES || subPage == GuideSubPage.MAPS,
        overlay = {
            if (tipsToastVisible) {
                Row(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(horizontal = 20.dp, vertical = 16.dp)
                        .shadow(8.dp, CircleShape)
                        .clip(CircleShape)
                        .background(c.hero)
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                        .semantics { liveRegion = LiveRegionMode.Polite }
                        .testTag("toast_tipsReset"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.heroAccent, modifier = Modifier.size(16.dp))
                    Text(
                        stringResource(R.string.guide_tips_reset_toast),
                        style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                        color = c.heroText,
                    )
                }
            }
        },
    ) {
        when (subPage) {
            GuideSubPage.HUB -> GuideHubMainContent(
                controller = controller,
                progress = progress,
                isDemoMode = isDemoMode,
                onSetDemoMode = onSetDemoMode,
                onOpenSubPage = { subPage = it },
                onOpenWalletSetup = {
                    onClose()
                    onOpenWalletSetup()
                },
                onCloseSettingsAndGuide = onCloseSettingsAndGuide,
                onReplayWelcome = { showReplayWelcome = true },
                onResetTips = {
                    haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                    controller.tips.resetAllTips()
                    tipsToastNonce++
                },
            )
            GuideSubPage.PRIMI_PASSI -> GuidePrimiPassiSubPage(
                controller = controller,
                progress = progress,
                onStartTour = {
                    onCloseSettingsAndGuide()
                    controller.startChapter(GuideChapterId.BASICS, isDemoMode, onSetDemoMode)
                },
                onShowInHome = {
                    controller.reopenGettingStarted()
                    onCloseSettingsAndGuide()
                },
            )
            GuideSubPage.MAPS -> GuideMapsSubPage(
                onOpenMap = { mapId ->
                    if (mapId.host == GuideTourHost.SETTINGS) {
                        onClose()
                        controller.openMap(mapId)
                    } else {
                        onCloseSettingsAndGuide()
                        controller.openMap(mapId)
                    }
                },
            )
            GuideSubPage.QUICK_ADD -> GuideQuickAddAndroidSubPage()
            GuideSubPage.GESTURES -> GuideUsefulGesturesSubPage()
            GuideSubPage.E2E -> GuideE2EInfoSubPage()
            GuideSubPage.TRIAL -> GuideTrialInfoSubPage()
        }
    }

    if (showReplayWelcome) {
        WelcomeDialog(onFinish = {
            showReplayWelcome = false
            controller.markWelcomeSeen()
        })
    }
}

@Composable
private fun GuideHubMainContent(
    controller: GuideController,
    progress: GuideGettingStartedProgress,
    isDemoMode: Boolean,
    onSetDemoMode: (Boolean) -> Unit,
    onOpenSubPage: (GuideSubPage) -> Unit,
    onOpenWalletSetup: () -> Unit,
    onCloseSettingsAndGuide: () -> Unit,
    onReplayWelcome: () -> Unit,
    onResetTips: () -> Unit,
) {
    val c = Bt.colors
    val cardShape = RoundedCornerShape(20.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 8.dp, bottom = 36.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        // Card 1: Giro, Primi passi, Mappe, Registrare senza aprire l'app, Wallet, Gesti, Protezione, Prova
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.divider, cardShape),
        ) {
            GuideHubRow(
                icon = "book",
                title = stringResource(R.string.guide_tour_title),
                subtitle = stringResource(R.string.guide_hub_tour_subtitle, GuideChapterId.entries.size, controller.completedChapters.size),
                tag = "guide_hub_tour",
                onClick = {
                    onCloseSettingsAndGuide()
                    controller.openTourChapterPicker(isDemoMode, onSetDemoMode)
                },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "checkmark.circle",
                title = stringResource(R.string.guide_hub_gs_title),
                subtitle = stringResource(R.string.guide_hub_gs_subtitle, progress.completedCount, progress.totalCount),
                tag = "guide_hub_primiPassi",
                onClick = { onOpenSubPage(GuideSubPage.PRIMI_PASSI) },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "map",
                title = stringResource(R.string.guide_hub_maps_title),
                subtitle = stringResource(R.string.guide_hub_maps_subtitle),
                tag = "guide_hub_maps",
                onClick = { onOpenSubPage(GuideSubPage.MAPS) },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "bolt",
                title = stringResource(R.string.guide_hub_quick_title),
                subtitle = stringResource(R.string.guide_hub_quick_subtitle),
                tag = "guide_hub_quickAdd",
                onClick = { onOpenSubPage(GuideSubPage.QUICK_ADD) },
            )
            if (GuideFeatures.isWalletFeatureEnabled) {
                ThinDivider(Modifier.padding(start = 62.dp), c.divider)
                GuideHubRow(
                    icon = "wallet.bifold",
                    title = stringResource(R.string.wallet_settings_title),
                    subtitle = stringResource(R.string.guide_hub_wallet_subtitle),
                    tag = "guide_hub_wallet",
                    onClick = onOpenWalletSetup,
                )
            }
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "hand.draw",
                title = stringResource(R.string.guide_hub_gestures_title),
                subtitle = stringResource(R.string.guide_hub_gestures_subtitle),
                tag = "guide_hub_gestures",
                onClick = { onOpenSubPage(GuideSubPage.GESTURES) },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "lock.shield",
                title = stringResource(R.string.guide_hub_e2e_title),
                subtitle = stringResource(R.string.guide_hub_e2e_subtitle),
                tag = "guide_hub_e2e",
                onClick = { onOpenSubPage(GuideSubPage.E2E) },
            )
            if (GuideFeatures.isTrialPurchaseEnabled) {
                ThinDivider(Modifier.padding(start = 62.dp), c.divider)
                GuideHubRow(
                    icon = "arrow.down.circle",
                    title = stringResource(R.string.guide_hub_trial_title),
                    subtitle = stringResource(R.string.guide_hub_trial_subtitle),
                    tag = "guide_hub_trial",
                    onClick = { onOpenSubPage(GuideSubPage.TRIAL) },
                )
            }
        }

        // Card 2: Rivedi il benvenuto & Rivedi i suggerimenti
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.divider, cardShape),
        ) {
            GuideHubRow(
                icon = "arrow.counterclockwise",
                title = stringResource(R.string.guide_hub_replay_welcome_title),
                subtitle = stringResource(R.string.guide_hub_replay_welcome_subtitle),
                tag = "guide_hub_replayWelcome",
                onClick = onReplayWelcome,
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            GuideHubRow(
                icon = "lightbulb",
                title = stringResource(R.string.guide_hub_reset_tips_title),
                subtitle = stringResource(R.string.guide_hub_reset_tips_subtitle),
                tag = "guide_hub_resetTips",
                onClick = onResetTips,
            )
        }

        Text(
            text = stringResource(R.string.guide_hub_footer_note),
            style = Typo.caption,
            color = c.smoke,
            modifier = Modifier.padding(horizontal = 8.dp),
        )
    }
}

@Composable
private fun GuideHubRow(
    icon: String,
    title: String,
    subtitle: String,
    tag: String,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 58.dp)
            .clickable(role = Role.Button) {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                onClick()
            }
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            Icon(SfIcons.forName(icon), null, tint = c.accent, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
            Text(subtitle, style = Typo.caption, color = c.smoke)
        }
        Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(15.dp))
    }
}

@Composable
private fun GuidePrimiPassiSubPage(
    controller: GuideController,
    progress: GuideGettingStartedProgress,
    onStartTour: () -> Unit,
    onShowInHome: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        GuideGettingStartedCard(
            progress = controller.applyOverrides(progress),
            settingsList = true,
            onToggle = { id, done -> controller.setGettingStartedStep(id, done) },
            onRestart = { controller.restartGettingStarted() },
            onDismiss = null,
            onStartTour = onStartTour,
            onAddAccount = {},
            onAddExpense = {},
            onAddPlanned = {},
            onOpenWhatIf = {},
        )
        if (controller.isGettingStartedDismissed && !progress.isAllDone) {
            PrimaryButton(
                text = stringResource(R.string.guide_gs_show_in_home),
                onClick = onShowInHome,
            )
        }
    }
}

@Composable
private fun GuideMapsSubPage(onOpenMap: (GuideMapId) -> Unit) {
    val c = Bt.colors
    val cardShape = RoundedCornerShape(20.dp)
    val haptic = LocalHapticFeedback.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 8.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(
            text = stringResource(R.string.guide_maps_hub_intro),
            style = Typo.secondary,
            color = c.smoke,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.divider, cardShape),
        ) {
            GuideCatalog.allMaps.forEachIndexed { idx, map ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 56.dp)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onOpenMap(map.id)
                        }
                        .padding(horizontal = 14.dp, vertical = 12.dp)
                        .testTag("guide_maps_row_${map.id.raw}"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(
                        Modifier.size(34.dp).clip(CircleShape).background(c.accentSoft),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("${map.pins.size}", style = Typo.secondary.copy(fontWeight = FontWeight.Bold), color = c.accent)
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(stringResource(map.titleRes), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        Text(stringResource(map.subtitleRes), style = Typo.caption, color = c.smoke)
                    }
                    Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(15.dp))
                }
                if (idx < GuideCatalog.allMaps.lastIndex) {
                    ThinDivider(Modifier.padding(start = 60.dp), c.divider)
                }
            }
        }
    }
}

/** Sottopagina «Registrare senza aprire l'app» specifica Android (tile, widget, pressione lunga icona). */
@Composable
private fun GuideQuickAddAndroidSubPage() {
    val c = Bt.colors
    val context = LocalContext.current
    val cardShape = RoundedCornerShape(20.dp)
    val canPinWidget = remember { ShortcutSetup.canPinWidget(context) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 10.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(
            text = stringResource(R.string.guide_quick_intro),
            style = Typo.secondary,
            color = c.smoke,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.divider, cardShape),
        ) {
            QuickAndroidInfoRow(
                icon = "dashboard",
                title = stringResource(R.string.guide_quick_tile_title),
                body = stringResource(R.string.guide_quick_tile_body),
                ctaLabel = if (Build.VERSION.SDK_INT >= 33) stringResource(R.string.guide_empty_add_cta) else null,
                onCta = { if (Build.VERSION.SDK_INT >= 33) ShortcutSetup.requestTile(context) },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            QuickAndroidInfoRow(
                icon = "widgets",
                title = stringResource(R.string.guide_quick_widget_title),
                body = stringResource(R.string.guide_quick_widget_body),
                ctaLabel = if (canPinWidget) stringResource(R.string.guide_empty_add_cta) else null,
                onCta = { ShortcutSetup.pinWidget(context) },
            )
            ThinDivider(Modifier.padding(start = 62.dp), c.divider)
            QuickAndroidInfoRow(
                icon = "hand.tap",
                title = stringResource(R.string.guide_quick_shortcut_title),
                body = stringResource(R.string.guide_quick_shortcut_body),
                ctaLabel = null,
                onCta = {},
            )
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(c.fog.copy(alpha = 0.5f))
                .padding(14.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Icon(SfIcons.forName("lightbulb.fill"), null, tint = c.smoke, modifier = Modifier.size(16.dp).padding(top = 2.dp))
            Text(stringResource(R.string.scorciatoie_suggerimento), style = Typo.caption, color = c.smoke)
        }
    }
}

@Composable
private fun QuickAndroidInfoRow(
    icon: String,
    title: String,
    body: String,
    ctaLabel: String?,
    onCta: () -> Unit,
) {
    val c = Bt.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(14.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            Icon(SfIcons.forName(icon), null, tint = c.accent, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = Typo.rowName.copy(fontWeight = FontWeight.Bold), color = c.ink)
            Text(body, style = Typo.secondary, color = c.smoke)
            if (ctaLabel != null) {
                Spacer(Modifier.height(4.dp))
                Box(
                    modifier = Modifier
                        .heightIn(min = 38.dp)
                        .clip(CircleShape)
                        .background(c.accent)
                        .clickable(role = Role.Button, onClick = onCta)
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(ctaLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.onAccent)
                }
            }
        }
    }
}

/** Gesti utili (tavola `Guida.png` pannello 3, allineati a `SwipeRules.kt`). */
@Composable
private fun GuideUsefulGesturesSubPage() {
    val c = Bt.colors
    val cardShape = RoundedCornerShape(20.dp)
    val items = listOf(
        Triple("hand.draw", R.string.guide_gestures_mov_title, R.string.guide_gestures_mov_body),
        Triple("hand.tap", R.string.guide_gestures_acc_title, R.string.guide_gestures_acc_body),
        Triple("checkmark", R.string.guide_gestures_overdue_title, R.string.guide_gestures_overdue_body),
        Triple("eye", R.string.guide_gestures_home_title, R.string.guide_gestures_home_body),
        Triple("person.2", R.string.guide_gestures_splits_title, R.string.guide_gestures_splits_body),
    )

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 10.dp, bottom = 32.dp)
            .testTag("guide_gestures_screen"),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(c.surface)
                .border(1.dp, c.divider, cardShape),
        ) {
            items.forEachIndexed { idx, (icon, titleRes, bodyRes) ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.Top,
                ) {
                    Box(
                        Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(SfIcons.forName(icon), null, tint = c.accent, modifier = Modifier.size(18.dp))
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(stringResource(titleRes), style = Typo.rowName.copy(fontWeight = FontWeight.Bold), color = c.ink)
                        Text(stringResource(bodyRes), style = Typo.secondary, color = c.smoke)
                    }
                }
                if (idx < items.lastIndex) {
                    ThinDivider(Modifier.padding(start = 62.dp), c.divider)
                }
            }
        }
    }
}

@Composable
private fun GuideE2EInfoSubPage() {
    val c = Bt.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 12.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(c.surface)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(stringResource(R.string.guide_e2e_what_title), style = Typo.sectionTitle, color = c.ink)
            Text(stringResource(R.string.guide_e2e_what_body), style = Typo.secondary, color = c.smoke)
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(c.dangerSoft)
                .padding(14.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.danger, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.guide_e2e_warning), style = Typo.secondary, color = c.danger)
        }
    }
}

@Composable
private fun GuideTrialInfoSubPage() {
    val c = Bt.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .padding(top = 12.dp, bottom = 32.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(c.surface)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(stringResource(R.string.store_p1_title), style = Typo.sectionTitle, color = c.ink)
            Text(stringResource(R.string.store_value_2), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.accent)
            Text(stringResource(R.string.store_after_trial_disclosure), style = Typo.secondary, color = c.smoke)
        }
    }
}
