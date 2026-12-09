package com.bucktrail.android.banknotif.ui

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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankFeatureFlags
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.BankListenerRuntime
import com.bucktrail.android.banknotif.KnownBankApps
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch

@Composable
fun BankHomeBanner(
    store: BankInboxStore,
    onOpenInbox: () -> Unit,
    modifier: Modifier = Modifier
) {
    val snap by store.state.collectAsStateWithLifecycle()
    val count = snap.visibleActiveDrafts.size
    if (count <= 0) return
    val c = Bt.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 10.dp)
            .testTag("bank_home_banner"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = if (BankFeatureFlags.genericNotificationsEnabled) {
                    if (count == 1) stringResource(R.string.bank_notif_home_banner_title_one)
                    else stringResource(R.string.bank_notif_home_banner_title, count)
                } else {
                    if (count == 1) stringResource(R.string.wallet_home_banner_title_one)
                    else stringResource(R.string.wallet_home_banner_title, count)
                },
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = c.ink
            )
            Text(
                text = stringResource(
                    if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_beta_caption
                    else R.string.wallet_caption
                ),
                style = Typo.caption,
                color = c.smoke
            )
        }
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(999.dp))
                .background(c.accent)
                .clickable(onClick = onOpenInbox)
                .padding(horizontal = 12.dp, vertical = 6.dp)
        ) {
            Text(
                text = stringResource(R.string.bank_notif_review_cta),
                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                color = c.onAccent
            )
        }
    }
}

@Composable
internal fun BankReceptionToggle(store: BankInboxStore) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    var showDisableAlert by remember { mutableStateOf(false) }

    BankSettingsBlock(
        title = stringResource(
            if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_enable_toggle
            else R.string.wallet_notif_enable_toggle
        ),
        icon = if (BankFeatureFlags.genericNotificationsEnabled) "bell" else "creditcard",
        tag = "bank_receiveNotifications",
        trailing = {
            Switch(
                checked = snap.enabled,
                onCheckedChange = { next ->
                    if (!next && snap.visibleActiveDrafts.isNotEmpty()) {
                        showDisableAlert = true
                    } else {
                        scope.launch { store.setEnabled(next) }
                    }
                },
            )
        },
    )
    if (showDisableAlert) {
        AlertDialog(
            onDismissRequest = { showDisableAlert = false },
            containerColor = c.surface,
            title = {
                Text(
                    stringResource(
                        if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_disable_title
                        else R.string.wallet_notif_disable_title
                    ),
                    color = c.ink,
                )
            },
            confirmButton = {
                Text(
                    text = stringResource(R.string.bank_notif_delete_drafts),
                    color = c.danger,
                    modifier = Modifier.clickable {
                        showDisableAlert = false
                        scope.launch { store.setEnabled(false, clearDraftsOnDisable = true) }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.bank_notif_keep_drafts),
                    color = c.accent,
                    modifier = Modifier.clickable {
                        showDisableAlert = false
                        scope.launch { store.setEnabled(false, clearDraftsOnDisable = false) }
                    }.padding(8.dp)
                )
            }
        )
    }
}

@Composable
fun BankSettingsSection(
    store: BankInboxStore,
    onOpenInbox: () -> Unit,
    onOpenSetup: () -> Unit,
    onOpenMemory: () -> Unit,
    onOpenLinkedAccounts: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    var showClearAlert by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text(
            text = stringResource(
                if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_settings_section
                else R.string.wallet_settings_title
            ),
            style = Typo.sectionTitle,
            color = c.ink
        )
        BankReceptionToggle(store)
        BankSettingsBlock(
            stringResource(
                if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_open_guide_cta
                else R.string.wallet_notif_open_guide_cta
            ),
            "gearshape",
            tag = "btn_bankOpenGuide",
            onClick = onOpenSetup,
        )
        BankSettingsBlock(
            stringResource(R.string.bank_notif_open_inbox), "tray", onClick = onOpenInbox,
            trailing = { Text("${snap.visibleActiveDrafts.size} ›", style = Typo.secondary, color = c.smoke) },
        )
        BankSettingsBlock(
            stringResource(R.string.bank_accounts_title), "link", tag = "bank_openLinkedAccounts",
            onClick = onOpenLinkedAccounts,
        )
        BankSettingsBlock(
            stringResource(R.string.bank_notif_merchant_memory_row), "bookmark", onClick = onOpenMemory,
            trailing = { Text("${snap.merchantMemory.size} ›", style = Typo.secondary, color = c.smoke) },
        )
        val hasStoredData = if (BankFeatureFlags.genericNotificationsEnabled) {
            snap.drafts.isNotEmpty() || snap.merchantMemory.isNotEmpty() || snap.accountLinks.isNotEmpty() ||
                snap.cardLinks.isNotEmpty() || snap.accountConnections.isNotEmpty()
        } else {
            snap.visibleActiveDrafts.isNotEmpty() || snap.merchantMemory.isNotEmpty() ||
                snap.walletAccounts.values.any { it.enabled || it.digits.isNotEmpty() }
        }
        if (hasStoredData) {
            BankSettingsBlock(
                stringResource(R.string.bank_notif_clear_all), "trash", tint = c.danger,
                onClick = { showClearAlert = true },
            )
        }
    }

    if (showClearAlert) {
        AlertDialog(
            onDismissRequest = { showClearAlert = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.bank_notif_clear_all), color = c.ink) },
            confirmButton = {
                Text(
                    text = stringResource(R.string.elimina),
                    color = c.danger,
                    modifier = Modifier.clickable {
                        showClearAlert = false
                        scope.launch { store.clearAll() }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.annulla),
                    color = c.smoke,
                    modifier = Modifier.clickable { showClearAlert = false }.padding(8.dp)
                )
            }
        )
    }
}


@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankAndroidSetupModal(
    store: BankInboxStore,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val observed by BankListenerRuntime.observedPackages.collectAsStateWithLifecycle()
    var hasAccess by remember { mutableStateOf(BankListenerRuntime.isNotificationAccessGranted(context)) }
    LifecycleResumeEffect(context) {
        hasAccess = BankListenerRuntime.isNotificationAccessGranted(context)
        onPauseOrDispose {}
    }
    val selected = snap.allowedPackages.toSet()

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                stringResource(
                    if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_android_disclosure_title
                    else R.string.wallet_guide_title
                ),
                style = Typo.sectionTitle,
                color = c.ink,
            )
            Text(
                stringResource(
                    if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_android_disclosure_body
                    else R.string.wallet_guide_android_disclosure
                ),
                style = Typo.secondary,
                color = c.smoke,
            )

            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = stringResource(if (hasAccess) R.string.bank_notif_access_granted else R.string.bank_notif_access_missing),
                    style = Typo.rowName,
                    color = if (hasAccess) c.accent else c.ink
                )
                SmallPill(stringResource(R.string.bank_notif_android_open_access), primary = !hasAccess) {
                    scope.launch {
                        store.setDisclosureAccepted(true)
                        if (!BankFeatureFlags.genericNotificationsEnabled) {
                            store.setEnabled(true)
                        }
                    }
                    BankListenerRuntime.openNotificationListenerSettings(context)
                }
            }

            if (!BankFeatureFlags.genericNotificationsEnabled) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(c.surface)
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(stringResource(R.string.wallet_guide_android_step1), style = Typo.rowName, color = c.ink)
                    Text(stringResource(R.string.wallet_guide_android_step2), style = Typo.rowName, color = c.ink)
                    Text(stringResource(R.string.wallet_guide_android_step3), style = Typo.rowName, color = c.ink)
                }
                Text(stringResource(R.string.bank_notif_android_apk_hint), style = Typo.caption, color = c.smoke)
                Text(stringResource(R.string.wallet_guide_privacy_note), style = Typo.caption, color = c.smoke)
            } else {
                Text(stringResource(R.string.bank_notif_android_apk_hint), style = Typo.caption, color = c.smoke)

                Text(stringResource(R.string.bank_notif_android_choose_apps), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                if (KnownBankApps.hasPotentialDuplicateSelection(selected)) {
                    WarningBadge(stringResource(R.string.bank_notif_android_dup_warning))
                }

                val allOptions = KnownBankApps.entries.map { it.packageName to it.label } +
                    observed.filter { pkg -> KnownBankApps.entries.none { it.packageName == pkg } }.map { it to it }

                for ((pkg, label) in allOptions) {
                    val checked = pkg in selected
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clickable {
                                val next = if (checked) selected - pkg else selected + pkg
                                scope.launch { store.setAllowedPackages(next) }
                            }
                            .padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = checked,
                            onCheckedChange = { on ->
                                val next = if (on) selected + pkg else selected - pkg
                                scope.launch { store.setAllowedPackages(next) }
                            }
                        )
                        Column {
                            Text(label, style = Typo.rowName, color = c.ink)
                            Text(pkg, style = Typo.caption, color = c.smoke)
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankMerchantMemoryModal(
    store: BankInboxStore,
    onDismiss: () -> Unit
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val res = LocalContext.current.resources
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(stringResource(R.string.bank_notif_merchant_memory_row), style = Typo.sectionTitle, color = c.ink)
            if (snap.merchantMemory.isEmpty()) {
                Text(
                    stringResource(
                        if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_merchant_memory_empty
                        else R.string.wallet_notif_merchant_memory_empty
                    ),
                    style = Typo.secondary,
                    color = c.smoke,
                )
            } else {
                for (rule in snap.merchantMemory) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(c.surface)
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(rule.customName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                            Text(
                                "${rule.rawExample}${rule.categoryName?.let { " · $it" }.orEmpty()}",
                                style = Typo.caption,
                                color = c.smoke
                            )
                        }
                        Text(
                            text = stringResource(R.string.elimina),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.danger,
                            modifier = Modifier.clickable {
                                pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.merchantRule(
                                    name = rule.customName,
                                    res = res,
                                ) { scope.launch { store.deleteMerchantMemory(rule.merchantKey) } }
                            }
                        )
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
        com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    }
}

