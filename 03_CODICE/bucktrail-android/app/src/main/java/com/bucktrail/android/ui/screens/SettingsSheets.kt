package com.bucktrail.android.ui.screens

import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import com.bucktrail.android.data.AppCacheCleaner
import com.bucktrail.android.data.AuditLog
import com.bucktrail.android.data.CacheSizeFormatter
import com.bucktrail.android.domain.AuditDiff
import com.bucktrail.android.export.ShareFiles
import com.bucktrail.android.notifications.rememberNotificationPermission
import com.bucktrail.android.security.Authenticator
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.theme.Dim
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.HomeAccountOrder
import com.bucktrail.android.domain.HomeAccountSortMode
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.accountTypeRes
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.RotatingAmountSortButton
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.forms.OptionRow
import androidx.compose.runtime.CompositionLocalProvider
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideHostOverlay
import com.bucktrail.android.ui.guide.GuideMapId
import com.bucktrail.android.ui.guide.GuideTourHost
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.LocalGuideHost
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Fonts
import com.bucktrail.android.ui.theme.Typo
import java.util.Currency

class SettingsActions(
    val onSetCurrency: (String) -> Unit, val onSetFixedExpenses: (Boolean) -> Unit, val onSetFixedIncome: (Boolean) -> Unit,
    val onSetNotifications: (Boolean) -> Unit, val onSetAppLock: (Boolean) -> Unit,
    val onSetDemo: (Boolean) -> Unit, val onExportCsv: suspend () -> File?, val onExportJson: suspend () -> File?,
    val onSetSplitsIncludeInForecast: (Boolean) -> Unit,
    val onSetSplitsReminderDays: (Int) -> Unit = {},
    val onSetOverdueConfirmDelay: (String) -> Unit = {},
    val onOpenBankSetup: () -> Unit = {},
    val onOpenAudit: () -> Unit, val onClose: () -> Unit,
)

/** Impostazioni (§4.9): Lingua, Valuta, Notifiche, Sicurezza, Home, Esportazione, Demo, Info, Account. */
@Composable
fun SettingsSheet(
    data: AppData, actions: SettingsActions, account: AccountSettings,
    protection: com.bucktrail.android.sync.e2e.E2EController.Status? = null,
    onProtection: () -> Unit = {},
    importFlow: com.bucktrail.android.ui.ImportFlowModel? = null,
    storeSection: (@Composable () -> Unit)? = null,
    bankSection: (@Composable () -> Unit)? = null,
    onOpenLearnedMemory: (() -> Unit)? = null,
    onOpenGuide: () -> Unit = {},
) {
    val c = Bt.colors
    val context = LocalContext.current
    var currencyMenu by remember { mutableStateOf(false) }
    var pendingCurrency by remember { mutableStateOf<String?>(null) }
    val version = remember {
        val info = runCatching { context.packageManager.getPackageInfo(context.packageName, 0) }.getOrNull()
        val name = info?.versionName?.takeIf { it.isNotBlank() } ?: com.bucktrail.android.BuildConfig.VERSION_NAME
        val code = if (info != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
        } else com.bucktrail.android.BuildConfig.VERSION_CODE.toLong()
        "$name ($code)"
    }
    val prefs = data.prefs
    val scope = rememberCoroutineScope()
    val activity = remember(context) { context.findFragmentActivity() }
    val lockAvailable = remember { Authenticator.isAvailable(context) }
    val appName = stringResource(R.string.app_name)
    val lockReason = stringResource(R.string.blocco_motivo)
    var permissionDenied by remember { mutableStateOf(false) }
    val askPermission = rememberNotificationPermission { granted -> if (granted) actions.onSetNotifications(true) else permissionDenied = true }
    var csv by remember { mutableStateOf<File?>(null) }
    var json by remember { mutableStateOf<File?>(null) }
    var csvBusy by remember { mutableStateOf(false) }
    var jsonBusy by remember { mutableStateOf(false) }
    var exportFailed by remember { mutableStateOf(false) }
    var cacheRefreshKey by remember { mutableIntStateOf(0) }
    var cacheToastMessage by remember { mutableStateOf<String?>(null) }
    var cacheToastNonce by remember { mutableIntStateOf(0) }
    LaunchedEffect(cacheToastNonce) {
        if (cacheToastMessage != null) {
            delay(2600L)
            cacheToastMessage = null
        }
    }
    DisposableEffect(Unit) { onDispose { ShareFiles.clear(context) } }
    val scrollState = rememberScrollState()
    val guideController = LocalGuideController.current
    com.bucktrail.android.ui.guide.GuideAutoScrollEffect(
        scrollState = scrollState,
        host = GuideTourHost.SETTINGS,
    )

    CompositionLocalProvider(LocalGuideHost provides GuideTourHost.SETTINGS) {
    SheetPage(
        stringResource(R.string.impostazioni), actions.onClose,
        scrollState = scrollState,
        leading = {
            if (guideController != null) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(CircleShape)
                        .clickable(role = Role.Button) { guideController.openMap(GuideMapId.SETTINGS_PART_1) }
                        .testTag("btn_settingsMap"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        SfIcons.forName("questionmark.circle"),
                        contentDescription = stringResource(R.string.guide_hub_maps_title),
                        tint = c.smoke,
                        modifier = Modifier.size(22.dp),
                    )
                }
            }
        },
        trailing = { BarAction(stringResource(R.string.chiudi), actions.onClose, Modifier.testTag("btn_closeSettings")) },
        largeTitle = true,
        overlay = {
            cacheToastMessage?.let { msg ->
                Row(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(horizontal = 20.dp, vertical = 16.dp)
                        .shadow(8.dp, CircleShape)
                        .clip(CircleShape)
                        .background(c.hero)
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                        .semantics { liveRegion = LiveRegionMode.Polite }
                        .testTag("toast_cacheCleaned"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.heroAccent, modifier = Modifier.size(16.dp))
                    Text(msg, style = Typo.secondary.copy(fontWeight = FontWeight.Medium), color = c.heroText)
                }
            }
            GuideHostOverlay(
                host = GuideTourHost.SETTINGS,
                isDemoMode = prefs.demoModeEnabled,
                onSetDemoMode = actions.onSetDemo,
            )
        },
    ) {
        Column(Modifier.padding(horizontal = 20.dp, vertical = 8.dp)) {
            if (storeSection != null) {
                storeSection()
                ThinDivider(color = c.fog)
            }
            // Lingua
            SettingsSection {
                SectionLabel(stringResource(R.string.lingua))
                Text(stringResource(R.string.la_lingua_dell_app_segue_le_preferenze_d), style = Typo.formOption, color = c.smoke)
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) {
                        val intent = if (Build.VERSION.SDK_INT >= 33) Intent(Settings.ACTION_APP_LOCALE_SETTINGS, Uri.fromParts("package", context.packageName, null))
                        else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                        runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                    },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(SfIcons.forName("gearshape"), null, tint = c.ink, modifier = Modifier.size(20.dp))
                        Text(stringResource(R.string.apri_impostazioni_lingua), style = Typo.formOption.copy(fontFamily = Fonts.formMedium, fontSize = 17.sp), color = c.ink)
                    }
                    Icon(SfIcons.forName("arrow.up"), null, tint = c.smoke, modifier = Modifier.size(16.dp).graphicsLayer { rotationZ = 45f })
                }
            }
            ThinDivider(color = c.fog)
            // Valuta
            SettingsSection {
                SectionLabel(stringResource(R.string.valuta))
                Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_CURRENCY_ROW, cornerRadiusDp = 12f, paddingDp = 4f)) {
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("picker_currency").clickable(role = Role.Button) { currencyMenu = true },
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Text(currencyLabel(prefs.currencyCode), style = Typo.formOption.copy(fontSize = 17.sp), color = c.ink)
                        Icon(SfIcons.forName("chevron.up.chevron.down"), null, tint = c.ink, modifier = Modifier.size(16.dp))
                    }
                    DropdownMenu(currencyMenu, { currencyMenu = false }) {
                        Fmt.currencies.forEach { code ->
                            DropdownMenuItem(
                                text = { Text(currencyLabel(code) + if (code == prefs.currencyCode) "  ✓" else "") },
                                onClick = { currencyMenu = false; if (code != prefs.currencyCode) pendingCurrency = code },
                            )
                        }
                    }
                }
            }
            ThinDivider(color = c.fog)
            // Notifiche
            SettingsSection {
                SectionLabel(stringResource(R.string.notifiche))
                OptionRow(stringResource(R.string.avvisi_automatici), stringResource(R.string.budget_quasi_esaurito_fissi_in_scadenza)) {
                    FormSwitch(
                        prefs.notificationsEnabled,
                        { on -> if (on) { permissionDenied = false; askPermission() } else actions.onSetNotifications(false) },
                        stringResource(R.string.avvisi_automatici), Modifier.testTag("toggle_notifications"),
                    )
                }
                if (permissionDenied) Text(stringResource(R.string.notifiche_permesso_negato), style = Typo.formOptionSub, color = c.danger)
                ThinDivider(color = c.fog)
                var overdueDelayMenu by remember { mutableStateOf(false) }
                val currentDelay = com.bucktrail.android.ui.OverdueConfirmDelay.fromRaw(prefs.overdueConfirmDelay)
                OptionRow(
                    stringResource(R.string.overdue_delay_title),
                    stringResource(R.string.overdue_delay_subtitle),
                ) {
                    Box {
                        Row(
                            Modifier
                                .heightIn(min = 44.dp)
                                .clickable(role = Role.Button) { overdueDelayMenu = true }
                                .testTag("settings_overdueDelay"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                stringResource(currentDelay.labelRes),
                                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                color = c.accent,
                            )
                            Icon(SfIcons.forName("chevron.up.chevron.down"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                        }
                        DropdownMenu(overdueDelayMenu, { overdueDelayMenu = false }) {
                            com.bucktrail.android.ui.OverdueConfirmDelay.entries.forEach { opt ->
                                DropdownMenuItem(
                                    text = { Text(stringResource(opt.labelRes) + if (opt == currentDelay) "  ✓" else "") },
                                    onClick = {
                                        overdueDelayMenu = false
                                        actions.onSetOverdueConfirmDelay(opt.raw)
                                    },
                                )
                            }
                        }
                    }
                }
            }
            ThinDivider(color = c.fog)
            // Sicurezza
            SettingsSection {
                SectionLabel(stringResource(R.string.sicurezza))
                OptionRow(
                    stringResource(R.string.blocco_app),
                    stringResource(if (lockAvailable) R.string.blocco_app_disponibile else R.string.blocco_app_non_disponibile),
                    Modifier.guideAnchor(GuideAnchorId.SETTINGS_APP_LOCK_ROW, cornerRadiusDp = 12f, paddingDp = 4f),
                ) {
                    FormSwitch(
                        prefs.appLockEnabled,
                        { on ->
                            if (on) actions.onSetAppLock(true)
                            else scope.launch {
                                // Spegnere una protezione richiede una nuova autenticazione (se disponibile).
                                val ok = !lockAvailable || activity == null || Authenticator.authenticate(activity, appName, lockReason)
                                if (ok) actions.onSetAppLock(false)
                            }
                        },
                        stringResource(R.string.blocco_app), Modifier.testTag("toggle_appLock"), enabled = lockAvailable,
                    )
                }
                ThinDivider(color = c.fog)
                if (com.bucktrail.android.BuildConfig.E2E_ENABLED && protection?.serverSupported == true) {
                    AdvancedProtectionRow(protection, onProtection)
                    ThinDivider(color = c.fog)
                }
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp).guideAnchor(GuideAnchorId.SETTINGS_AUDIT_LOG_ROW, cornerRadiusDp = 12f, paddingDp = 4f).clickable(role = Role.Button, onClick = actions.onOpenAudit).testTag("btn_auditLog"),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(stringResource(R.string.cronologia_modifiche), style = Typo.formOption, color = c.ink)
                    Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(14.dp))
                }
            }
            ThinDivider(color = c.fog)
            // Vibrazioni
            SettingsSection {
                val context = androidx.compose.ui.platform.LocalContext.current
                OptionRow(stringResource(R.string.vibrazioni), stringResource(R.string.vibrazioni_descrizione)) {
                    FormSwitch(
                        com.bucktrail.android.ui.theme.Haptics.isEnabled(context),
                        { com.bucktrail.android.ui.theme.Haptics.setEnabled(context, it) },
                        stringResource(R.string.vibrazioni), Modifier.testTag("toggle_haptics"),
                    )
                }
            }
            ThinDivider(color = c.fog)
            // Home
            SettingsSection {
                SectionLabel(stringResource(R.string.home))
                OptionRow(stringResource(R.string.spese_fisse_mensili), stringResource(R.string.mostra_il_totale_delle_spese_fisse_del_m)) {
                    FormSwitch(prefs.showFixedExpensesTotal, actions.onSetFixedExpenses, stringResource(R.string.spese_fisse_mensili))
                }
                OptionRow(stringResource(R.string.entrate_fisse_mensili), stringResource(R.string.mostra_il_totale_delle_entrate_fisse_del)) {
                    FormSwitch(prefs.showFixedIncomeTotal, actions.onSetFixedIncome, stringResource(R.string.entrate_fisse_mensili))
                }
            }
            ThinDivider(color = c.fog)
            // Crediti da recuperare (§6.8)
            SettingsSection {
                SectionLabel(stringResource(R.string.crediti_da_recuperare))
                OptionRow(stringResource(R.string.includi_nelle_previsioni), stringResource(R.string.somma_i_crediti_aperti_al_saldo_atteso_e)) {
                    FormSwitch(
                        prefs.splitsIncludeInForecast,
                        actions.onSetSplitsIncludeInForecast,
                        stringResource(R.string.includi_nelle_previsioni),
                        Modifier.testTag("toggle_includeSplitCreditsInForecast"),
                    )
                }
                ThinDivider(color = c.fog)
                var reminderMenu by remember { mutableStateOf(false) }
                val selectedDays = prefs.splitsReminderDays
                val reminderLabel = if (selectedDays in com.bucktrail.android.domain.SplitReminderPlanner.ALLOWED_DAYS) {
                    androidx.compose.ui.res.pluralStringResource(R.plurals.split_reminder_days, selectedDays, selectedDays)
                } else {
                    stringResource(R.string.split_off)
                }
                Box {
                    OptionRow(
                        stringResource(R.string.split_open_credits_reminder),
                        stringResource(R.string.split_reminder_setting_subtitle),
                        Modifier
                            .graphicsLayer { alpha = if (prefs.notificationsEnabled) 1f else 0.4f }
                            .clickable(enabled = prefs.notificationsEnabled, role = Role.Button) { reminderMenu = true }
                            .testTag("picker_splitReminderDays"),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(reminderLabel, style = Typo.formOption, color = c.ink)
                            Icon(SfIcons.forName("chevron.up.chevron.down"), null, tint = c.ink, modifier = Modifier.size(14.dp))
                        }
                    }
                    DropdownMenu(reminderMenu, { reminderMenu = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.split_off) + if (selectedDays == 0) "  ✓" else "") },
                            onClick = { reminderMenu = false; actions.onSetSplitsReminderDays(0) },
                        )
                        com.bucktrail.android.domain.SplitReminderPlanner.ALLOWED_DAYS.forEach { days ->
                            val label = androidx.compose.ui.res.pluralStringResource(R.plurals.split_reminder_days, days, days)
                            DropdownMenuItem(
                                text = { Text(label + if (selectedDays == days) "  ✓" else "") },
                                onClick = {
                                    reminderMenu = false
                                    actions.onSetSplitsReminderDays(days)
                                },
                            )
                        }
                    }
                }
            }
            ThinDivider(color = c.fog)
            // Esportazione dati
            SettingsSection {
                SectionLabel(stringResource(R.string.esportazione_dati))
                Text(stringResource(R.string.esporta_tutte_le_transazioni_in_formato), style = Typo.formOption.copy(fontSize = 13.sp), color = c.smoke)
                ExportButton(
                    csv, csvBusy, stringResource(R.string.genera_csv), stringResource(R.string.condividi_csv), primary = true, "btn_generateCsv",
                    onGenerate = { scope.launch { csvBusy = true; csv = actions.onExportCsv(); csvBusy = false; if (csv == null) exportFailed = true else cacheRefreshKey++ } },
                    onShare = { csv?.let { ShareFiles.share(context, it, "text/csv") } },
                )
                ThinDivider(color = c.fog)
                Text(stringResource(R.string.esporta_json_descrizione), style = Typo.formOption.copy(fontSize = 13.sp), color = c.smoke)
                ExportButton(
                    json, jsonBusy, stringResource(R.string.esporta_json_genera), stringResource(R.string.esporta_json_condividi), primary = false, "btn_generateJson",
                    onGenerate = { scope.launch { jsonBusy = true; json = actions.onExportJson(); jsonBusy = false; if (json == null) exportFailed = true else cacheRefreshKey++ } },
                    onShare = { json?.let { ShareFiles.share(context, it, "application/json") } },
                )
                if (exportFailed) Text(stringResource(R.string.esporta_errore), style = Typo.formOptionSub, color = c.danger)
            }
            if (importFlow != null) {
                ThinDivider(color = c.fog)
                Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_IMPORT_SECTION, cornerRadiusDp = 14f, paddingDp = 4f)) {
                    ImportDataSection(
                        model = importFlow,
                        refreshKey = Triple(prefs.demoModeEnabled, protection, data.ledger.generation),
                    )
                }
            }
            ThinDivider(color = c.fog)
            // Modalità demo
            SettingsSection {
                SectionLabel(stringResource(R.string.modalita_demo_68b79c))
                Text(stringResource(R.string.mostra_l_app_con_dati_di_esempio_senza_e), style = Typo.formOption.copy(fontSize = 13.sp), color = c.smoke)
                OptionRow(
                    stringResource(R.string.attiva_modalita_demo),
                    stringResource(R.string.i_tuoi_dati_reali_restano_intatti_e_priv),
                    Modifier.guideAnchor(GuideAnchorId.SETTINGS_DEMO_TOGGLE, cornerRadiusDp = 12f, paddingDp = 4f),
                ) {
                    FormSwitch(prefs.demoModeEnabled, actions.onSetDemo, stringResource(R.string.attiva_modalita_demo), Modifier.testTag("toggle_demoMode"), tint = c.planned)
                }
                if (prefs.demoModeEnabled) Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(c.fog.copy(alpha = 0.5f)).padding(12.dp),
                    verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(SfIcons.forName("info.circle.fill"), null, tint = c.planned, modifier = Modifier.size(14.dp).padding(top = 2.dp))
                    Text(stringResource(R.string.l_app_si_riavviera_con_dati_demo_per_tor), style = Typo.caption, color = c.smoke)
                }
            }
            ThinDivider(color = c.fog)
            // Guida (S-91a, tavola Guida.png pannello 1: sopra Pagamenti con il telefono)
            SettingsSection {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 58.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(c.surface)
                        .clickable(role = Role.Button, onClick = onOpenGuide)
                        .padding(horizontal = 14.dp, vertical = 12.dp)
                        .testTag("settings_guide_row"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(
                        Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(c.accentSoft),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(SfIcons.forName("book"), null, tint = c.accent, modifier = Modifier.size(18.dp))
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(stringResource(R.string.guide_title), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        Text(stringResource(R.string.guide_settings_row_subtitle), style = Typo.caption, color = c.smoke)
                    }
                    Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(15.dp))
                }
            }
            ThinDivider(color = c.fog)
            if (bankSection != null) {
                Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_WALLET_SECTION, cornerRadiusDp = 16f, paddingDp = 6f)) {
                    bankSection()
                }
                ThinDivider(color = c.fog)
            }
            if (com.bucktrail.android.banknotif.BankFeatureFlags.memoryPanelEnabled && onOpenLearnedMemory != null) {
                SettingsSection {
                    SectionLabel(stringResource(R.string.memory_panel_automations))
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 56.dp)
                            .clickable(role = Role.Button, onClick = onOpenLearnedMemory).testTag("memory_open"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Icon(SfIcons.forName("sparkles"), null, Modifier.size(22.dp), tint = c.accent)
                        Column(Modifier.weight(1f)) {
                            Text(stringResource(R.string.memory_panel_title), style = Typo.rowName, color = c.ink)
                            Text(stringResource(R.string.memory_panel_subtitle), style = Typo.caption, color = c.smoke)
                        }
                        Icon(SfIcons.forName("chevron.right"), null, Modifier.size(16.dp), tint = c.smoke)
                    }
                }
                ThinDivider(color = c.fog)
            }
            // Scorciatoie (equivalente Android di «Siri & Comandi rapidi», R-13)
            Column(Modifier.guideAnchor(GuideAnchorId.SETTINGS_SHORTCUTS_SECTION, cornerRadiusDp = 14f, paddingDp = 6f)) {
            SettingsSection {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    SectionLabel(stringResource(R.string.scorciatoie_sezione))
                    Text(stringResource(R.string.scorciatoie_extra_android), style = Typo.formOptionSub, color = c.smoke)
                }
                Text(stringResource(R.string.scorciatoie_testo), style = Typo.formOption.copy(fontSize = 13.sp), color = c.smoke)
                val pinWidget = remember { com.bucktrail.android.shortcuts.ShortcutSetup.canPinWidget(context) }
                if (pinWidget) Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_WIDGET_ROW, cornerRadiusDp = 14f, paddingDp = 6f)) {
                    ShortcutActivateRow(stringResource(R.string.scorciatoie_aggiungi_widget), "btn_pinWidget") {
                        com.bucktrail.android.shortcuts.ShortcutSetup.pinWidget(context)
                    }
                }
                if (Build.VERSION.SDK_INT >= 33) Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_QUICK_TILE_ROW, cornerRadiusDp = 14f, paddingDp = 6f)) {
                    ShortcutActivateRow(stringResource(R.string.scorciatoie_aggiungi_tile), "btn_addTile") {
                        com.bucktrail.android.shortcuts.ShortcutSetup.requestTile(context)
                    }
                }
                ShortcutActivateRow(
                    stringResource(
                        if (com.bucktrail.android.banknotif.BankFeatureFlags.genericNotificationsEnabled) R.string.siri_bank_automation_title
                        else R.string.wallet_notif_open_guide_cta
                    ),
                    "btn_shortcutsBankNotif",
                ) {
                    actions.onOpenBankSetup()
                }
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(c.fog.copy(alpha = 0.5f)).padding(12.dp), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(SfIcons.forName("lightbulb.fill"), null, tint = c.ink.copy(alpha = 0.5f), modifier = Modifier.size(14.dp).padding(top = 2.dp))
                    Text(stringResource(R.string.scorciatoie_suggerimento), style = Typo.caption, color = c.smoke)
                }
            }
            }
            ThinDivider(color = c.fog)
            // Info
            SettingsSection {
                SectionLabel(stringResource(R.string.info))
                OptionRow(stringResource(R.string.versione)) { Text(version, style = Typo.formOption, color = c.smoke) }
                OptionRow(stringResource(R.string.transazioni_totali)) { Text("${data.ledger.transactions.size}", style = Typo.formOption, color = c.smoke, modifier = Modifier.testTag("settings_txCount")) }
            }
            ThinDivider(color = c.fog)
            // Cache (S-93b, tra Info e Account, identico a iOS)
            Box(Modifier.guideAnchor(GuideAnchorId.SETTINGS_CACHE_SECTION, cornerRadiusDp = 14f, paddingDp = 6f)) {
                CacheSettingsSection(
                    refreshKey = cacheRefreshKey,
                    onCleaned = { freedBytes ->
                        csv = null
                        json = null
                        cacheToastMessage = if (freedBytes > 0L) {
                            context.getString(R.string.cache_cleaned_toast_format, CacheSizeFormatter.format(freedBytes))
                        } else {
                            context.getString(R.string.cache_cleaned_toast_simple)
                        }
                        cacheToastNonce++
                    },
                )
            }
            ThinDivider(color = c.fog)
            // Account (in fondo, come iOS)
            AccountSection(account)
        }
    }
    }

    pendingCurrency?.let { code ->
        Dialog(onDismissRequest = {}, properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false)) {
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.surface).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(Fmt.currencySymbol(code), style = Typo.formAmount.copy(fontFamily = Fonts.formUltraLight), color = c.ink)
                Text(currencyName(code), style = Typo.rowName, color = c.ink)
                Text(stringResource(R.string.il_simbolo_verra_aggiornato_ovunque_nell), style = Typo.formOption, color = c.smoke, textAlign = TextAlign.Center)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    BarAction(stringResource(R.string.annulla), { pendingCurrency = null }, pill = false)
                    BarAction(stringResource(R.string.conferma), { actions.onSetCurrency(code); pendingCurrency = null }, Modifier.testTag("btn_confirmCurrency"), bold = true, pill = false)
                }
            }
        }
    }
}

@Composable
private fun CacheSettingsSection(
    refreshKey: Int,
    onCleaned: (Long) -> Unit,
) {
    val c = Bt.colors
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val cleaner = remember(context) { AppCacheCleaner.forContext(context) }
    var cacheBytes by remember { mutableStateOf<Long?>(null) }
    var isCleaning by remember { mutableStateOf(false) }

    LaunchedEffect(cleaner, refreshKey) {
        cacheBytes = cleaner.calculateSize()
    }

    val bytes = cacheBytes ?: 0L
    val canClean = !isCleaning && bytes > 0L
    val buttonLabel = when {
        isCleaning -> stringResource(R.string.cache_cleaning_progress)
        bytes > 0L -> stringResource(R.string.cache_clean_button_format, CacheSizeFormatter.format(bytes))
        else -> stringResource(R.string.cache_clean_empty)
    }
    val buttonBg = when {
        isCleaning -> c.ink.copy(alpha = 0.6f)
        canClean -> c.ink
        else -> c.fog
    }
    val buttonFg = if (isCleaning || canClean) c.surface else c.smoke

    SettingsSection {
        SectionLabel(stringResource(R.string.cache_section_title))
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = Dim.buttonHeight.dp)
                .clip(RoundedCornerShape(Dim.buttonRadius.dp))
                .background(buttonBg)
                .clickable(enabled = canClean, role = Role.Button) {
                    if (!canClean) return@clickable
                    scope.launch {
                        isCleaning = true
                        val result = cleaner.clean()
                        cacheBytes = result.remainingBytes
                        isCleaning = false
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        onCleaned(result.freedBytes)
                    }
                }
                .padding(horizontal = 16.dp, vertical = 12.dp)
                .testTag("btn_cleanCache"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            if (isCleaning) {
                CircularProgressIndicator(Modifier.size(18.dp), color = buttonFg, strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
            }
            Text(
                buttonLabel,
                style = Typo.primaryButton,
                color = buttonFg,
                textAlign = TextAlign.Center,
            )
        }
        Text(
            stringResource(R.string.cache_clean_explanation),
            style = Typo.caption,
            color = c.smoke,
            modifier = Modifier.testTag("label_cleanCacheExplanation"),
        )
    }
}

@Composable
private fun ShortcutActivateRow(label: String, tag: String, onClick: () -> Unit) {
    val c = Bt.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick).testTag(tag),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(label, style = Typo.formOption.copy(fontFamily = Fonts.formMedium), color = c.ink, modifier = Modifier.weight(1f))
        Box(
            Modifier
                .clip(RoundedCornerShape(50))
                .background(c.accent)
                .padding(horizontal = 12.dp, vertical = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.attiva), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.onAccent)
        }
    }
}

/** Genera → condividi: a riposo il pulsante crea il file, poi diventa «Condividi…» (come ShareLink iOS). */
@Composable
private fun ExportButton(file: File?, busy: Boolean, generate: String, share: String, primary: Boolean, tag: String, onGenerate: () -> Unit, onShare: () -> Unit) {
    val c = Bt.colors
    val bg = if (primary) c.ink else c.fog
    val fg = if (primary) c.surface else c.ink
    Row(
        Modifier.fillMaxWidth().height(52.dp).clip(RoundedCornerShape(14.dp)).background(if (busy) bg.copy(alpha = 0.6f) else bg)
            .clickable(enabled = !busy, role = Role.Button) { if (file != null) onShare() else onGenerate() }.testTag(tag),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center,
    ) {
        when {
            busy -> {
                CircularProgressIndicator(Modifier.size(18.dp), color = fg, strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.generazione_in_corso), style = Typo.primaryButton.copy(fontSize = if (primary) 17.sp else 15.sp), color = fg)
            }
            file != null -> {
                Icon(SfIcons.forName("square.and.arrow.up"), null, tint = fg, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(8.dp))
                Text(share, style = Typo.formOption.copy(fontFamily = Fonts.formMedium), color = fg)
            }
            else -> Text(generate, style = if (primary) Typo.primaryButton else Typo.formOption.copy(fontFamily = Fonts.formMedium), color = fg)
        }
    }
}

/** Foglio «Cronologia modifiche» (§4.11 + R-06): voci più recenti prima e «Ripristina» sulle voci ripristinabili. */
@Composable
fun AuditLogSheet(
    load: () -> List<AuditLog.Entry>,
    onRestore: suspend (AuditLog.Entry) -> com.bucktrail.android.ui.AppViewModel.AuditRestoreResult = { com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.NOT_RESTORABLE },
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    var entries by remember { mutableStateOf(load()) }
    var pendingRestore by remember { mutableStateOf<AuditLog.Entry?>(null) }
    var restoredBanner by remember { mutableStateOf(false) }
    var errorRes by remember { mutableStateOf<Int?>(null) }
    val locale = java.util.Locale.getDefault()
    val zone = java.time.ZoneId.systemDefault()
    val format = remember { java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM, java.time.format.FormatStyle.SHORT).withLocale(locale) }

    SheetPage(
        stringResource(R.string.cronologia_modifiche), onClose,
        trailing = { BarAction(stringResource(R.string.chiudi), onClose, Modifier.testTag("btn_closeAudit")) },
    ) {
        if (restoredBanner) {
            Row(
                Modifier.fillMaxWidth().background(c.accentSoft).padding(horizontal = 20.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.positive, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.cronologia_ripristino_completato), style = Typo.formOption.copy(fontSize = 13.sp), color = c.ink)
            }
            ThinDivider(color = c.fog)
        }
        if (entries.isEmpty()) EmptyState(SfIcons.forName("clock.arrow.circlepath"), stringResource(R.string.cronologia_vuota_titolo), stringResource(R.string.cronologia_vuota_sottotitolo), modifier = Modifier.padding(top = 60.dp))
        entries.forEach { e ->
            Column {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
                ) {
                    Icon(
                        SfIcons.forName(when (e.action) {
                            "created" -> "plus.circle"
                            "deleted" -> "trash"
                            "restored" -> "arrow.counterclockwise"
                            else -> "pencil.circle"
                        }),
                        null,
                        tint = if (e.action == "restored") c.positive else c.smoke,
                        modifier = Modifier.size(20.dp),
                    )
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(if (e.summary == AuditDiff.DELETED_SUMMARY) entityLabel(e.entityType) else e.summary, style = Typo.formOption.copy(fontSize = 14.sp), color = c.ink)
                        val action = stringResource(when (e.action) {
                            "created" -> R.string.cronologia_creato
                            "deleted" -> R.string.cronologia_eliminato
                            "restored" -> R.string.cronologia_ripristinato
                            else -> R.string.cronologia_modificato
                        })
                        Text("$action · ${format.format(java.time.Instant.ofEpochMilli(e.timestamp).atZone(zone))}", style = Typo.formOptionSub, color = c.smoke)
                    }
                    if (e.isRestorable) {
                        Row(
                            Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(c.fog)
                                .clickable { pendingRestore = e }
                                .padding(horizontal = 10.dp, vertical = 6.dp)
                                .testTag("audit_restore_${e.id}"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Icon(SfIcons.forName("arrow.uturn.left"), null, tint = c.ink, modifier = Modifier.size(13.dp))
                            Text(stringResource(R.string.ripristina), style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.ink)
                        }
                    }
                }
                ThinDivider(color = c.fog)
            }
        }
    }

    pendingRestore?.let { entry ->
        val label = if (entry.summary == AuditDiff.DELETED_SUMMARY) entityLabel(entry.entityType) else entry.summary
        val msg = if (entry.action == "deleted") {
            stringResource(R.string.cronologia_ripristina_elimina_msg, label)
        } else {
            stringResource(R.string.cronologia_ripristina_modifica_msg, label)
        }
        BtAlert(
            title = stringResource(R.string.ripristina),
            message = msg,
            confirm = stringResource(R.string.ripristina),
            dismissLabel = stringResource(R.string.annulla),
            destructive = false,
            onDismiss = { pendingRestore = null },
            onConfirm = {
                val target = entry
                pendingRestore = null
                scope.launch {
                    when (onRestore(target)) {
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.OK -> {
                            entries = load()
                            restoredBanner = true
                        }
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.READ_ONLY -> Unit
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.DEMO_BLOCKED -> errorRes = R.string.cronologia_ripristina_err_demo
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.ALREADY_EXISTS -> errorRes = R.string.cronologia_ripristina_err_esiste
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.ITEM_MISSING -> errorRes = R.string.cronologia_ripristina_err_mancante
                        com.bucktrail.android.ui.AppViewModel.AuditRestoreResult.MISSING_ACCOUNT -> errorRes = R.string.cronologia_ripristina_err_conto
                        else -> errorRes = R.string.cronologia_ripristina_err_generico
                    }
                }
            },
        )
    }

    errorRes?.let { resId ->
        BtAlert(
            title = stringResource(R.string.cronologia_ripristina_err_titolo),
            message = stringResource(resId),
            confirm = stringResource(R.string.ok),
            dismissLabel = "",
            destructive = false,
            onDismiss = { errorRes = null },
            onConfirm = { errorRes = null },
        )
    }
}

@Composable
private fun entityLabel(type: String): String = when (type) {
    AuditDiff.TRANSACTION -> stringResource(R.string.cronologia_movimento)
    AuditDiff.ACCOUNT -> stringResource(R.string.conto)
    AuditDiff.BUDGET -> stringResource(R.string.budget)
    AuditDiff.GOAL -> stringResource(R.string.obiettivo)
    else -> type
}

internal fun Context.findFragmentActivity(): FragmentActivity? {
    var ctx = this
    while (ctx is ContextWrapper) { if (ctx is FragmentActivity) return ctx; ctx = ctx.baseContext }
    return null
}

private fun currencyName(code: String): String = runCatching { Currency.getInstance(code).displayName }.getOrDefault(code)
private fun currencyLabel(code: String): String = "${Fmt.currencySymbol(code)}  ${currencyName(code)}"

@Composable
private fun SettingsSection(content: @Composable () -> Unit) {
    Column(Modifier.padding(vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { content() }
}

/** «Conti in home» (`HomeAccountOrderSheet` + R-14): scelta, modalità di ordinamento, pallini colorati e trascinamento. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HomeAccountOrderSheet(
    accounts: List<AccountEntity>,
    saved: List<String>,
    onSave: (List<String>) -> Unit,
    onClose: () -> Unit,
    balances: Map<String, java.math.BigDecimal> = emptyMap(),
    currency: String = "EUR",
    initialSortMode: String = "custom",
    onSaveSortMode: (String) -> Unit = {},
) {
    val c = Bt.colors
    val ids = remember(accounts) { accounts.map { it.id } }
    var state by remember { mutableStateOf(HomeAccountOrder.load(saved, ids)) }
    var sortMode by remember(initialSortMode) { mutableStateOf(HomeAccountSortMode.fromRaw(initialSortMode)) }
    var dragId by remember { mutableStateOf<String?>(null) }
    var dragOffset by remember { mutableFloatStateOf(0f) }
    val byId = remember(accounts) { accounts.associateBy { it.id } }
    val rowPx = with(androidx.compose.ui.platform.LocalDensity.current) { 64.dp.toPx() }
    val shownDesc = stringResource(R.string.conti_in_home_selezionato)
    val hiddenDesc = stringResource(R.string.conti_in_home_nascosto)
    val upLabel = stringResource(R.string.sposta_su)
    val downLabel = stringResource(R.string.sposta_giu)

    val displayedIds = remember(state.items, sortMode, balances, byId) {
        val list = state.items.mapNotNull { byId[it] }
        when (sortMode) {
            HomeAccountSortMode.CUSTOM -> state.items
            HomeAccountSortMode.BALANCE_DESC ->
                list.sortedWith(compareByDescending<AccountEntity> { balances[it.id] ?: java.math.BigDecimal.ZERO }.thenBy { it.name.lowercase() }).map { it.id }
            HomeAccountSortMode.BALANCE_ASC ->
                list.sortedWith(compareBy<AccountEntity> { balances[it.id] ?: java.math.BigDecimal.ZERO }.thenBy { it.name.lowercase() }).map { it.id }
            HomeAccountSortMode.NAME_ASC ->
                list.sortedBy { it.name.lowercase() }.map { it.id }
            HomeAccountSortMode.NAME_DESC ->
                list.sortedByDescending { it.name.lowercase() }.map { it.id }
        }
    }

    SheetPage(
        stringResource(R.string.conti_in_home), onClose,
        largeTitle = LocalDensity.current.fontScale >= 1.5f,
        leading = { BarAction(stringResource(R.string.annulla), onClose) },
        trailing = {
            BarAction(
                stringResource(R.string.fine),
                {
                    onSaveSortMode(sortMode.raw)
                    onSave(HomeAccountOrder.save(state))
                    onClose()
                },
                Modifier.testTag("btn_doneHomeAccounts"),
                bold = true,
            )
        },
    ) {
        FlowRow(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            HomeSortPill(stringResource(R.string.account_sort_custom), "homeSort_custom", sortMode == HomeAccountSortMode.CUSTOM) {
                sortMode = HomeAccountSortMode.CUSTOM
            }
            val balanceActive = sortMode == HomeAccountSortMode.BALANCE_ASC || sortMode == HomeAccountSortMode.BALANCE_DESC
            val balanceAscending = sortMode == HomeAccountSortMode.BALANCE_ASC
            val direction = stringResource(if (balanceAscending) R.string.ordine_crescente else R.string.ordine_decrescente)
            RotatingAmountSortButton(
                isActive = balanceActive,
                isAscending = balanceAscending,
                tag = "homeSort_balance",
                label = stringResource(R.string.saldo).replaceFirstChar { it.titlecase() },
                modifier = Modifier.semantics {
                    selected = balanceActive
                    if (balanceActive) stateDescription = direction
                },
            ) {
                sortMode = if (sortMode == HomeAccountSortMode.BALANCE_DESC) HomeAccountSortMode.BALANCE_ASC else HomeAccountSortMode.BALANCE_DESC
            }
            val nameLabel = stringResource(when (sortMode) {
                HomeAccountSortMode.NAME_ASC -> R.string.account_sort_name_asc
                HomeAccountSortMode.NAME_DESC -> R.string.account_sort_name_desc
                else -> R.string.nome
            })
            HomeSortPill(nameLabel, "homeSort_name", sortMode == HomeAccountSortMode.NAME_ASC || sortMode == HomeAccountSortMode.NAME_DESC) {
                sortMode = if (sortMode == HomeAccountSortMode.NAME_ASC) HomeAccountSortMode.NAME_DESC else HomeAccountSortMode.NAME_ASC
            }
        }
        ThinDivider(color = c.fog)

        displayedIds.forEachIndexed { index, id ->
            val acc = byId[id] ?: return@forEachIndexed
            key(id) {
                val checked = id in state.shown
                val dragging = dragId == id
                val dotColor = com.bucktrail.android.ui.components.accountGroupDotColor(
                    com.bucktrail.android.domain.AccountCategoryGroup.groupForRawType(acc.type),
                )
                Column(Modifier.graphicsLayer { translationY = if (dragging) dragOffset else 0f; shadowElevation = if (dragging) 12f else 0f }.background(c.paper)) {
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 20.dp).testTag("homeAccountRow_${acc.name}")
                            .semantics {
                                customActions = listOf(
                                    CustomAccessibilityAction(upLabel) {
                                        sortMode = HomeAccountSortMode.CUSTOM
                                        state = state.copy(items = HomeAccountOrder.move(displayedIds, index, index - 1)); true
                                    },
                                    CustomAccessibilityAction(downLabel) {
                                        sortMode = HomeAccountSortMode.CUSTOM
                                        state = state.copy(items = HomeAccountOrder.move(displayedIds, index, index + 1)); true
                                    },
                                )
                            },
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Box(
                            Modifier.size(44.dp).clickable(role = Role.Checkbox) { state = HomeAccountOrder.toggle(state, id) }
                                .semantics { stateDescription = if (checked) shownDesc else hiddenDesc },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(SfIcons.forName(if (checked) "checkmark.circle.fill" else "circle"), null, tint = if (checked) c.ink else c.smoke, modifier = Modifier.size(22.dp))
                        }
                        Box(Modifier.size(9.dp).clip(androidx.compose.foundation.shape.CircleShape).background(dotColor))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(acc.name, style = Typo.rowName, color = c.ink, maxLines = 1)
                            Text(stringResource(accountTypeRes(AccountType.from(acc.type))), style = Typo.caption, color = c.smoke)
                        }
                        balances[acc.id]?.let { bal ->
                            Text(Fmt.currency(bal, currency), style = Typo.secondary.copy(fontFeatureSettings = "tnum"), color = c.smoke)
                        }
                        if (sortMode == HomeAccountSortMode.CUSTOM) {
                            Box(
                                Modifier.size(44.dp).pointerInput(id) {
                                    detectDragGestures(
                                        onDragStart = { dragId = id; dragOffset = 0f },
                                        onDragEnd = { dragId = null; dragOffset = 0f }, onDragCancel = { dragId = null; dragOffset = 0f },
                                    ) { change, amount ->
                                        change.consume()
                                        dragOffset += amount.y
                                        val from = state.items.indexOf(id)
                                        val target = when {
                                            dragOffset > rowPx / 2 -> from + 1
                                            dragOffset < -rowPx / 2 -> from - 1
                                            else -> from
                                        }
                                        if (target != from && target in state.items.indices) {
                                            state = state.copy(items = HomeAccountOrder.move(state.items, from, target))
                                            dragOffset -= (target - from) * rowPx
                                        }
                                    }
                                },
                                contentAlignment = Alignment.Center,
                            ) { Icon(SfIcons.forName("line.3.horizontal"), null, tint = c.smoke, modifier = Modifier.size(22.dp)) }
                        }
                    }
                    ThinDivider(Modifier.padding(horizontal = 20.dp), c.fog)
                }
            }
        }
    }
}

@Composable
private fun HomeSortPill(label: String, tag: String, active: Boolean, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        Modifier
            .clip(CircleShape)
            .background(if (active) c.accent else c.fog)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { selected = active }
            .padding(horizontal = 10.dp, vertical = 6.dp)
            .testTag(tag),
    ) {
        Text(label, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = if (active) c.onAccent else c.ink)
    }
}
