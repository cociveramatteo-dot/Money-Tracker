package com.bucktrail.android.store.ui

import android.app.Activity
import android.content.Intent
import android.net.Uri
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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.store.AccessState
import com.bucktrail.android.store.EntitlementPolicy
import com.bucktrail.android.store.EntitlementRepository
import com.bucktrail.android.store.FullAccessReason
import com.bucktrail.android.store.PaywallContext
import com.bucktrail.android.store.StoreConfig
import com.bucktrail.android.store.StoreFeedbackError
import com.bucktrail.android.store.TrialRemainingDisplay
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StorePaywallModal(
    context: PaywallContext,
    repository: EntitlementRepository,
    userId: String?,
    onDismiss: () -> Unit,
    onTryDemo: () -> Unit,
    onOpenExport: () -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Bt.colors.paper
    ) {
        StorePaywallContent(
            paywallContext = context,
            repository = repository,
            userId = userId,
            onDismiss = onDismiss,
            onTryDemo = onTryDemo,
            onOpenExport = onOpenExport
        )
    }
}

@Composable
fun StorePaywallContent(
    paywallContext: PaywallContext,
    repository: EntitlementRepository,
    userId: String?,
    onDismiss: () -> Unit,
    onTryDemo: () -> Unit,
    onOpenExport: () -> Unit
) {
    val c = Bt.colors
    val androidContext = LocalContext.current
    val activity = androidContext as? Activity
    val scope = rememberCoroutineScope()

    val access by repository.access.collectAsState()
    val pending by repository.purchasePending.collectAsState()
    val fullProduct by repository.fullProduct.collectAsState()
    val isBusy by repository.isBusy.collectAsState()
    val lastError by repository.lastError.collectAsState()
    val restoreSuccess by repository.restoreSuccess.collectAsState()

    val isFirstStart = paywallContext == PaywallContext.ONBOARDING || access == AccessState.NotStarted
    val isTrialActive = !isFirstStart && access is AccessState.Trial
    val priceText = fullProduct?.formattedPrice

    LaunchedEffect(Unit) {
        if (fullProduct == null) repository.loadProduct()
    }
    LaunchedEffect(access) {
        if (access is AccessState.Full || (access is AccessState.Trial && isFirstStart)) {
            onDismiss()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .navigationBarsPadding()
            .padding(horizontal = 20.dp, vertical = 12.dp)
            .testTag("store_paywall_sheet"),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        // Header close row
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Box(
                modifier = Modifier
                    .size(32.dp)
                    .clip(CircleShape)
                    .background(c.fog)
                    .clickable(onClick = onDismiss)
                    .testTag("store_paywall_close"),
                contentAlignment = Alignment.Center
            ) {
                Text("✕", color = c.smoke, style = Typo.secondary)
            }
        }

        // Hero card (Variante C Adaptive Sentiero)
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(22.dp))
                .background(c.surface)
                .border(1.dp, c.divider, RoundedCornerShape(22.dp))
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = stringResource(
                    when {
                        isFirstStart -> R.string.store_p1_title
                        isTrialActive -> R.string.store_p2_title
                        else -> R.string.store_p3_title
                    }
                ),
                style = Typo.screenTitle,
                color = c.ink
            )

            if (isFirstStart) {
                ValueBullet(stringResource(R.string.store_value_1))
                ValueBullet(stringResource(R.string.store_value_2))
                ValueBullet(stringResource(R.string.store_value_3))
            } else if (isTrialActive) {
                Text(
                    text = stringResource(R.string.store_p2_body),
                    style = Typo.rowName,
                    color = c.smoke
                )
            } else {
                Text(
                    text = stringResource(R.string.store_p3_body),
                    style = Typo.rowName,
                    color = c.smoke
                )
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.fog)
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = if (priceText != null) {
                        stringResource(
                            if (isFirstStart) R.string.store_p1_price_line else R.string.store_p3_price_line,
                            priceText
                        )
                    } else {
                        stringResource(R.string.store_price_unavailable)
                    },
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = c.ink
                )
                Text(
                    text = stringResource(R.string.store_after_trial_disclosure),
                    style = Typo.secondary,
                    color = c.smoke
                )
            }
        }

        if (pending) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.accentSoft)
                    .padding(12.dp)
                    .testTag("store_pending_banner")
            ) {
                Text(
                    text = stringResource(R.string.store_pending_message),
                    style = Typo.secondary,
                    color = c.ink
                )
            }
        }

        lastError?.let { err ->
            val msg = errorMessage(err)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .border(1.dp, c.danger.copy(alpha = 0.45f), RoundedCornerShape(14.dp))
                    .padding(12.dp)
            ) {
                Text(text = msg, style = Typo.secondary, color = c.danger)
            }
        }

        if (restoreSuccess) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.accentSoft)
                    .padding(12.dp)
            ) {
                Text(
                    text = stringResource(R.string.store_restore_success),
                    style = Typo.secondary,
                    color = c.accent
                )
            }
        }

        // Buttons
        if (isFirstStart) {
            PillActionButton(
                text = stringResource(R.string.store_start_trial_cta),
                primary = true,
                enabled = !isBusy,
                loading = isBusy,
                tag = "store_btn_startTrial"
            ) {
                repository.startLocalTrial()
            }
            BuyNowButton(
                priceText = priceText,
                primary = false,
                enabled = !isBusy && priceText != null && activity != null,
                loading = isBusy
            ) {
                activity?.let { act -> scope.launch { repository.purchaseFull(act, userId) } }
            }
        } else {
            BuyNowButton(
                priceText = priceText,
                primary = true,
                enabled = !isBusy && priceText != null && activity != null,
                loading = isBusy
            ) {
                activity?.let { act -> scope.launch { repository.purchaseFull(act, userId) } }
            }
            PillActionButton(
                text = stringResource(R.string.store_export_my_data),
                primary = false,
                enabled = !isBusy,
                loading = false,
                tag = "store_btn_exportData"
            ) {
                onDismiss()
                onOpenExport()
            }
        }

        // Secondary links
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterHorizontally)
        ) {
            Text(
                text = stringResource(R.string.store_restore_cta),
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = c.accent,
                modifier = Modifier
                    .clickable(enabled = !isBusy) { scope.launch { repository.restorePurchases() } }
                    .padding(vertical = 6.dp)
                    .testTag("store_btn_restore")
            )
            if (isFirstStart) {
                Text(
                    text = stringResource(R.string.store_try_demo_cta),
                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                    color = c.accent,
                    modifier = Modifier
                        .clickable {
                            onDismiss()
                            onTryDemo()
                        }
                        .padding(vertical = 6.dp)
                        .testTag("store_btn_demo")
                )
            } else {
                Text(
                    text = stringResource(R.string.store_not_now),
                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                    color = c.smoke,
                    modifier = Modifier
                        .clickable(onClick = onDismiss)
                        .padding(vertical = 6.dp)
                        .testTag("store_btn_notNow")
                )
            }
        }

        // Legal links
        val isIt = Locale.getDefault().language.lowercase().startsWith("it")
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)
        ) {
            Text(
                text = stringResource(R.string.auth_legal_privacy),
                style = Typo.caption,
                color = c.smoke,
                modifier = Modifier.clickable {
                    openUrl(androidContext, if (isIt) StoreConfig.PRIVACY_URL_IT else StoreConfig.PRIVACY_URL_EN)
                }
            )
            Text("·", style = Typo.caption, color = c.smoke)
            Text(
                text = stringResource(R.string.auth_legal_terms),
                style = Typo.caption,
                color = c.smoke,
                modifier = Modifier.clickable {
                    openUrl(androidContext, if (isIt) StoreConfig.TERMS_URL_IT else StoreConfig.TERMS_URL_EN)
                }
            )
        }
        Spacer(Modifier.height(8.dp))
    }
}

@Composable
private fun ValueBullet(text: String) {
    val c = Bt.colors
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
        Text("✓", style = Typo.rowName.copy(fontWeight = FontWeight.Bold), color = c.accent)
        Text(text, style = Typo.rowName, color = c.ink)
    }
}

@Composable
private fun BuyNowButton(
    priceText: String?,
    primary: Boolean,
    enabled: Boolean,
    loading: Boolean,
    onClick: () -> Unit
) {
    val label = if (priceText != null) {
        stringResource(R.string.store_buy_now_cta, priceText)
    } else {
        stringResource(R.string.store_price_unavailable)
    }
    val a11y = if (priceText != null) {
        stringResource(R.string.store_buy_now_a11y, priceText)
    } else label

    PillActionButton(
        text = label,
        primary = primary,
        enabled = enabled,
        loading = loading,
        tag = "store_btn_buyFull",
        contentDesc = a11y,
        onClick = onClick
    )
}

@Composable
private fun PillActionButton(
    text: String,
    primary: Boolean,
    enabled: Boolean,
    loading: Boolean,
    tag: String,
    contentDesc: String? = null,
    onClick: () -> Unit
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(999.dp)
    val bgColor = when {
        !enabled -> c.fog
        primary -> c.accent
        else -> c.surface
    }
    val borderColor = when {
        !enabled -> c.divider
        primary -> c.accent
        else -> c.divider
    }
    val fgColor = when {
        !enabled -> c.smoke
        primary -> c.onAccent
        else -> c.ink
    }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(bgColor)
            .border(1.dp, borderColor, shape)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 14.dp)
            .testTag(tag)
            .let { mod ->
                if (contentDesc != null) mod.semantics { contentDescription = contentDesc } else mod
            },
        contentAlignment = Alignment.Center
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (loading) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    strokeWidth = 2.dp,
                    color = fgColor
                )
            }
            Text(
                text = text,
                style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                color = fgColor,
                textAlign = TextAlign.Center
            )
        }
    }
}

@Composable
fun StoreThankYouDialog(
    reason: FullAccessReason,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surface,
        title = {
            Text(
                text = stringResource(R.string.store_p5_title),
                style = Typo.sectionTitle,
                color = c.ink
            )
        },
        text = {
            Text(
                text = stringResource(
                    if (reason == FullAccessReason.OTHER_PLATFORM) R.string.store_p5_subtitle_other_platform_android
                    else R.string.store_p5_subtitle
                ),
                style = Typo.rowName,
                color = c.smoke
            )
        },
        confirmButton = {
            Text(
                text = stringResource(R.string.store_p5_cta),
                style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                color = c.accent,
                modifier = Modifier
                    .clickable(onClick = onDismiss)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
            )
        }
    )
}

@Composable
fun StoreHomeBanner(
    repository: EntitlementRepository,
    onOpenPaywall: (PaywallContext) -> Unit,
    modifier: Modifier = Modifier
) {
    if (!StoreConfig.isPaywallEnabled) return
    val c = Bt.colors
    val access by repository.access.collectAsState()
    val pending by repository.purchasePending.collectAsState()

    val bannerData: Triple<String, String?, PaywallContext?>? = when {
        pending -> Triple(stringResource(R.string.store_pending_short), null, null)
        access == AccessState.Expired -> Triple(
            stringResource(R.string.store_banner_readonly),
            stringResource(R.string.store_banner_unlock),
            PaywallContext.EXPIRED
        )
        access == AccessState.NotStarted -> Triple(
            stringResource(R.string.store_banner_not_started),
            stringResource(R.string.store_banner_start),
            PaywallContext.ONBOARDING
        )
        access is AccessState.Trial -> {
            val rem = (access as AccessState.Trial).remainingSeconds
            if (EntitlementPolicy.shouldShowHomeTrialBanner(rem)) {
                val txt = when (val disp = EntitlementPolicy.remainingDisplay(rem)) {
                    TrialRemainingDisplay.LessThanOneDay -> stringResource(R.string.store_trial_last_day)
                    is TrialRemainingDisplay.Days -> stringResource(R.string.store_trial_days_remaining, disp.count)
                }
                Triple(txt, stringResource(R.string.store_banner_buy), PaywallContext.SETTINGS_UPGRADE)
            } else null
        }
        else -> null
    }

    if (bannerData != null) {
        val (title, cta, ctx) = bannerData
        Row(
            modifier = modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(c.surface)
                .border(1.dp, c.divider, RoundedCornerShape(14.dp))
                .padding(horizontal = 14.dp, vertical = 10.dp)
                .testTag("store_home_banner"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = title,
                style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                color = c.ink,
                modifier = Modifier.weight(1f)
            )
            if (cta != null && ctx != null) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(c.accent)
                        .clickable { onOpenPaywall(ctx) }
                        .padding(horizontal = 12.dp, vertical = 6.dp)
                ) {
                    Text(
                        text = cta,
                        style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                        color = c.onAccent
                    )
                }
            }
        }
    }
}

@Composable
fun StoreSettingsSection(
    repository: EntitlementRepository,
    onOpenPaywall: () -> Unit
) {
    if (!StoreConfig.isPaywallEnabled) return
    val c = Bt.colors
    val androidContext = LocalContext.current
    val scope = rememberCoroutineScope()
    val access by repository.access.collectAsState()
    val pending by repository.purchasePending.collectAsState()
    val fullProduct by repository.fullProduct.collectAsState()
    val isBusy by repository.isBusy.collectAsState()
    val lastError by repository.lastError.collectAsState()
    val restoreSuccess by repository.restoreSuccess.collectAsState()

    val isUnlocked = access is AccessState.Full && (access as AccessState.Full).reason != FullAccessReason.DEMO
    val statusText = when (val a = access) {
        AccessState.Loading -> stringResource(R.string.store_status_loading)
        is AccessState.Full -> when (a.reason) {
            FullAccessReason.DEMO -> stringResource(R.string.store_status_demo)
            FullAccessReason.OTHER_PLATFORM -> stringResource(R.string.store_status_other_platform_android)
            else -> stringResource(R.string.store_status_purchased)
        }
        is AccessState.Trial -> when (val d = EntitlementPolicy.remainingDisplay(a.remainingSeconds)) {
            TrialRemainingDisplay.LessThanOneDay -> stringResource(R.string.store_trial_less_than_day)
            is TrialRemainingDisplay.Days -> stringResource(R.string.store_trial_days_remaining, d.count)
        }
        AccessState.NotStarted -> stringResource(R.string.store_status_not_started)
        AccessState.Expired -> stringResource(R.string.store_status_expired)
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text(
            text = stringResource(R.string.store_settings_section),
            style = Typo.sectionTitle,
            color = c.ink
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(stringResource(R.string.store_settings_status_label), style = Typo.rowName, color = c.smoke)
            Text(statusText, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
        }
        if (pending) {
            Text(stringResource(R.string.store_pending_message), style = Typo.secondary, color = c.accent)
        }
        lastError?.let {
            Text(errorMessage(it), style = Typo.secondary, color = c.danger)
        }
        if (restoreSuccess) {
            Text(stringResource(R.string.store_restore_success), style = Typo.secondary, color = c.accent)
        }
        if (!isUnlocked) {
            val btnLabel = fullProduct?.formattedPrice?.let {
                stringResource(R.string.store_buy_now_cta, it)
            } ?: stringResource(R.string.store_settings_unlock_cta)
            PillActionButton(
                text = btnLabel,
                primary = true,
                enabled = !isBusy,
                loading = false,
                tag = "store_settings_buyButton",
                onClick = onOpenPaywall
            )
        }
        Text(
            text = stringResource(R.string.store_restore_cta),
            style = Typo.rowName.copy(fontWeight = FontWeight.Medium),
            color = c.ink,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(enabled = !isBusy) { scope.launch { repository.restorePurchases() } }
                .padding(vertical = 6.dp)
                .testTag("store_settings_restoreButton")
        )
        Text(
            text = stringResource(R.string.store_manage_google_play),
            style = Typo.rowName.copy(fontWeight = FontWeight.Medium),
            color = c.accent,
            modifier = Modifier
                .fillMaxWidth()
                .clickable { openUrl(androidContext, StoreConfig.PLAY_SUBSCRIPTIONS_URL) }
                .padding(vertical = 6.dp)
                .testTag("store_settings_managePlay")
        )
    }
}

@Composable
private fun errorMessage(err: StoreFeedbackError): String = when (err) {
    StoreFeedbackError.OFFLINE_PURCHASE -> stringResource(R.string.store_error_offline)
    StoreFeedbackError.UNVERIFIED_PURCHASE -> stringResource(R.string.store_error_unverified)
    StoreFeedbackError.PRODUCT_UNAVAILABLE -> stringResource(R.string.store_price_unavailable)
    StoreFeedbackError.RESTORE_NOT_FOUND -> stringResource(R.string.store_restore_not_found_android)
    StoreFeedbackError.RESTORE_FAILED -> stringResource(R.string.store_restore_failed)
    StoreFeedbackError.GENERIC_ERROR -> stringResource(R.string.store_error_generic)
    StoreFeedbackError.BILLING_NOT_CONFIGURED -> stringResource(R.string.store_not_configured)
}

private fun openUrl(context: android.content.Context, url: String) {
    runCatching {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }
}
