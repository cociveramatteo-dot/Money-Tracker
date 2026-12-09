package com.bucktrail.android.ui.forms

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.banknotif.BankAccountLink
import com.bucktrail.android.banknotif.BankFeatureFlags
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.BankNotificationConnection
import com.bucktrail.android.banknotif.connection
import com.bucktrail.android.banknotif.ui.BankConnectionControls
import com.bucktrail.android.banknotif.ui.BankSettingsBlock
import com.bucktrail.android.banknotif.ui.BankLinkedAccountsModal
import com.bucktrail.android.banknotif.ui.BankWalletAccountToggleCard
import com.bucktrail.android.banknotif.ui.WalletAccountOptionSection
import java.util.UUID
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.domain.AccountEditing
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Categories
import java.math.BigDecimal
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.accountTypeRes
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.PrimaryButton
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.CompositionLocalProvider
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideHostOverlay
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
import com.bucktrail.android.ui.guide.GuideTipId
import com.bucktrail.android.ui.guide.GuideTourHost
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.LocalGuideHost
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch

/** Esito del modulo conto: conto, rettifica opzionale, soglia (`null` = invariata), aggiunta a Home e collegamento notifiche (R-13). */
class AccountSaveRequest(
    val account: AccountEntity,
    val adjustment: TransactionEntity?,
    val threshold: String?,
    val addToHome: Boolean,
    val bankConnection: BankNotificationConnection? = null,
    val allowBankReading: Boolean = false,
    val bankLinks: List<BankAccountLink> = emptyList(),
    val walletEnabled: Boolean? = null,
    val walletCustomLast4: String? = null,
    val walletDigits: List<String>? = null,
    val walletMoveConflicts: Boolean = false,
)

internal fun bankDraftsBlockSave(
    hasBankControls: Boolean,
    hasDraftLinks: Boolean,
    receptionEnabled: Boolean,
    connectionEnabled: Boolean,
): Boolean = hasBankControls && hasDraftLinks && (!receptionEnabled || !connectionEnabled)

/** Nuovo / modifica conto (§4.7 + R-13): tipo, nome, saldo attuale, esclusione dal totale, avviso saldo basso, notifiche bancarie. */
@Composable
fun AddAccountForm(
    existing: AccountEntity?, currentBalance: BigDecimal, hasTransactions: Boolean, thresholdRaw: String?, categories: List<CategoryEntity>,
    currency: String, onSave: suspend (AccountSaveRequest) -> Boolean, onClose: () -> Unit,
    bankStore: BankInboxStore,
    onOpenBankSetup: () -> Unit,
    onManageBankConnection: (() -> Unit)? = null,
    legacyBankLink: Boolean = false,
    allAccounts: List<AccountEntity> = emptyList(),
    isDemoMode: Boolean = false,
    onSetDemoMode: (Boolean) -> Unit = {},
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val adjustmentName = stringResource(R.string.rettifica_saldo)
    val initialThreshold = AccountEditing.threshold(thresholdRaw)?.let { Amounts.editableString(it) }.orEmpty()
    var type by rememberSaveable { mutableStateOf(existing?.type ?: AccountType.Checking.raw) }
    var name by rememberSaveable { mutableStateOf(existing?.name.orEmpty()) }
    var balance by rememberSaveable { mutableStateOf(if (existing != null && currentBalance.signum() != 0) Amounts.editableString(currentBalance) else "") }
    var excluded by rememberSaveable { mutableStateOf(existing?.isExcludedFromTotal ?: false) }
    var threshold by rememberSaveable { mutableStateOf(initialThreshold) }
    val bankSnapshot by bankStore.state.collectAsStateWithLifecycle()
    var bankEnabledEdit by rememberSaveable { mutableStateOf<Boolean?>(null) }
    var bankSourceEdit by rememberSaveable { mutableStateOf("") }
    var approvedSource by rememberSaveable { mutableStateOf<String?>(null) }
    var draftLinks by remember { mutableStateOf(emptyList<BankAccountLink>()) }
    var draftCatalog by remember { mutableStateOf(false) }
    val savedWalletEnabled = remember(bankSnapshot.associationEdges, existing?.id) {
        val id = existing?.id ?: return@remember false
        bankSnapshot.associationEdges.any {
            it.accountId.equals(id, ignoreCase = true) &&
                it.kind == BankIdentifierKind.WALLET_CARD &&
                it.enabled &&
                it.state in setOf("assumed", "verified")
        }
    }
    var walletEnabledEdit by rememberSaveable { mutableStateOf<Boolean?>(null) }
    var walletCustomLast4 by rememberSaveable { mutableStateOf("") }
    val effectiveWalletEnabled = walletEnabledEdit ?: savedWalletEnabled
    val initialWalletCfg = remember(bankSnapshot.walletAccounts, existing?.id) {
        existing?.let { bankSnapshot.walletConfig(it.id) } ?: com.bucktrail.android.banknotif.WalletAccountConfig()
    }
    var walletV2Enabled by rememberSaveable(existing?.id) { mutableStateOf(initialWalletCfg.enabled) }
    var walletV2Digits by remember(existing?.id) { mutableStateOf(if (initialWalletCfg.enabled) initialWalletCfg.digits else emptyList()) }
    var walletMovedConflictDigits by remember(existing?.id) { mutableStateOf(emptySet<String>()) }
    var walletV2Synced by remember(existing?.id) { mutableStateOf(false) }
    androidx.compose.runtime.LaunchedEffect(existing?.id, allAccounts.size) {
        if (!BankFeatureFlags.genericNotificationsEnabled) {
            val activeIds = allAccounts.filterNot { it.isArchived || AccountType.from(it.type) == AccountType.Cash }.map { it.id }.toSet()
            bankStore.migrateWalletAssociationsIfNeeded(activeAccountIds = activeIds.ifEmpty { null })
            if (!walletV2Synced) {
                existing?.let {
                    val cfg = bankStore.state.value.walletConfig(it.id)
                    walletV2Enabled = cfg.enabled
                    walletV2Digits = if (cfg.enabled) cfg.digits else emptyList()
                }
                walletV2Synced = true
            }
        }
    }
    val changeConnection: (BankNotificationConnection, Boolean) -> Unit = { update, allowReading ->
        if (allowReading || update.source != bankSourceEdit) approvedSource = update.source.takeIf { allowReading }
        bankEnabledEdit = update.enabled
        bankSourceEdit = update.source
    }
    val bankEdit = bankEnabledEdit?.let { BankNotificationConnection(it, bankSourceEdit) }
    val connection = bankEdit ?: existing?.let { bankSnapshot.connection(it.id, legacyBankLink) }
        ?: BankNotificationConnection()
    val accountId = rememberSaveable(existing?.id) { existing?.id ?: UUID.randomUUID().toString() }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val value = if (balance.isBlank()) BigDecimal.ZERO else Amounts.parse(balance)
    val hasBankControls = AccountType.from(type) != AccountType.Cash && existing?.isArchived != true
    val draftLinksBlockSave = bankDraftsBlockSave(
        hasBankControls = hasBankControls,
        hasDraftLinks = draftLinks.isNotEmpty(),
        receptionEnabled = bankSnapshot.enabled,
        connectionEnabled = connection.enabled,
    )
    val valid = name.isNotBlank() && Amounts.isValidBalance(value) &&
        (!BankFeatureFlags.genericNotificationsEnabled ||
            ((!hasBankControls || !bankSnapshot.enabled || bankEdit?.enabled != true || bankEdit.hasBank) && !draftLinksBlockSave))

    val scrollState = rememberScrollState()
    val guideController = LocalGuideController.current
    androidx.compose.runtime.LaunchedEffect(guideController?.requestedScrollNonce) {
        if (guideController?.requestedScrollAnchor == GuideAnchorId.EDIT_ACCOUNT_BALANCE_AREA) {
            scrollState.animateScrollTo((scrollState.maxValue * 0.45f).toInt())
        }
    }

    CompositionLocalProvider(LocalGuideHost provides GuideTourHost.EDIT_ACCOUNT) {
    FullScreenForm(
        onDismiss = { if (!saving) onClose() },
        cancelTag = "btn_cancelAddAccount",
        scrollState = scrollState,
        overlay = {
            GuideHostOverlay(
                host = GuideTourHost.EDIT_ACCOUNT,
                isDemoMode = isDemoMode,
                onSetDemoMode = onSetDemoMode,
            )
        },
    ) {
        Text(stringResource(if (existing == null) R.string.nuovo_conto else R.string.modifica_conto), style = Typo.sheetTitle, color = c.ink)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            SectionLabel(stringResource(R.string.tipo))
            AccountType.entries.forEachIndexed { i, t ->
                if (i > 0) ThinDivider(color = c.fog)
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.RadioButton) { type = t.raw }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(stringResource(accountTypeRes(t)), style = if (type == t.raw) Typo.formOption.copy(fontFamily = com.bucktrail.android.ui.theme.Fonts.formSemibold) else Typo.formOption, color = c.ink)
                    if (type == t.raw) Icon(SfIcons.forName("checkmark"), null, tint = c.ink, modifier = Modifier.size(18.dp))
                }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SectionLabel(stringResource(R.string.nome))
            Box {
                if (name.isEmpty()) Text(stringResource(R.string.es_carta_unicredit_portafoglio), style = Typo.formDescription, color = c.smoke.copy(alpha = 0.45f))
                BasicTextField(name, { name = it.take(60) }, singleLine = true, textStyle = Typo.formDescription.copy(color = c.ink),
                    cursorBrush = SolidColor(c.accent), modifier = Modifier.fillMaxWidth().testTag("tf_accountName"))
            }
            FieldLine()
        }
        Column(
            modifier = Modifier.guideAnchor(GuideAnchorId.EDIT_ACCOUNT_BALANCE_AREA, cornerRadiusDp = 16f, paddingDp = 10f),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            SectionLabel(stringResource(R.string.saldo_attuale))
            Text(stringResource(R.string.inserisci_il_saldo_che_hai_adesso_su_que), style = Typo.formOptionSub, color = c.smoke)
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(Fmt.currencySymbol(currency), style = Typo.formAmountSymbol, color = c.smoke)
                Box(Modifier.weight(1f)) {
                    if (balance.isEmpty()) Text("0", style = Typo.formAmount, color = c.smoke.copy(alpha = 0.45f))
                    BasicTextField(balance, { balance = it.take(14) }, singleLine = true, textStyle = Typo.formAmount.copy(color = c.ink),
                        cursorBrush = SolidColor(c.accent), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        modifier = Modifier.fillMaxWidth().testTag("tf_accountBalance"))
                }
            }
            FieldLine()
        }
        if (existing != null) {
            GuideInlineTipSlot(
                id = GuideTipId.T08_RECONCILE,
                condition = true,
                isDemoMode = isDemoMode,
            )
        }
        Column {
            SectionLabel(stringResource(R.string.opzioni))
            OptionRow(stringResource(R.string.escludi_dal_totale), stringResource(R.string.non_viene_contato_nel_saldo_totale_dei_c)) {
                FormSwitch(excluded, { excluded = it }, stringResource(R.string.escludi_dal_totale))
            }
            OptionRow(stringResource(R.string.avviso_saldo_basso), stringResource(R.string.ricevi_una_notifica_quando_il_saldo_scen)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(Fmt.currencySymbol(currency), style = Typo.formOption, color = c.smoke)
                    Box(Modifier.width(80.dp)) {
                        if (threshold.isEmpty()) Text("0", style = Typo.formOption.copy(textAlign = TextAlign.End), color = c.fog, modifier = Modifier.fillMaxWidth())
                        BasicTextField(threshold, { threshold = it.take(12) }, singleLine = true,
                            textStyle = Typo.formOption.copy(color = c.ink, textAlign = TextAlign.End, fontFamily = com.bucktrail.android.ui.theme.Fonts.formMedium),
                            cursorBrush = SolidColor(c.accent), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            modifier = Modifier.fillMaxWidth().testTag("tf_accountThreshold"))
                    }
                }
            }
            ThinDivider(color = c.fog)
            if (hasBankControls) {
                Spacer(Modifier.height(8.dp))
                if (BankFeatureFlags.genericNotificationsEnabled) {
                    BankConnectionControls(
                        bankStore, bankSnapshot, connection,
                        onChange = changeConnection,
                        onOpenSetup = onOpenBankSetup,
                        saving = saving,
                        approvedSource = approvedSource,
                    )
                    if (bankSnapshot.enabled) {
                        Spacer(Modifier.height(12.dp))
                        BankWalletAccountToggleCard(
                            accountId = accountId,
                            snapshot = bankSnapshot,
                            pendingEnabled = effectiveWalletEnabled,
                            onEnabledChange = { walletEnabledEdit = it },
                            pendingCustomLast4 = walletCustomLast4,
                            onCustomLast4Change = { walletCustomLast4 = it },
                            enabled = !saving,
                        )
                        Spacer(Modifier.height(12.dp))
                        BankSettingsBlock(
                            stringResource(R.string.bank_account_manage), "link", tag = "bank_connection_manage",
                            onClick = {
                                if (bankEdit == null && draftLinks.isEmpty() && onManageBankConnection != null) {
                                    onManageBankConnection()
                                } else {
                                    draftCatalog = true
                                }
                            },
                        )
                    }
                } else {
                    val otherOwners = remember(allAccounts, bankSnapshot.walletAccounts, accountId, walletMovedConflictDigits) {
                        buildMap<String, Pair<String, String>> {
                            for (acc in allAccounts) {
                                if (acc.isArchived || AccountType.from(acc.type) == AccountType.Cash || acc.id.equals(accountId, ignoreCase = true)) continue
                                for (d in bankSnapshot.walletActiveDigits(acc.id)) {
                                    if (d !in walletMovedConflictDigits) put(d, acc.id to acc.name)
                                }
                            }
                        }
                    }
                    WalletAccountOptionSection(
                        accountId = accountId,
                        accountName = name.ifBlank { stringResource(R.string.nuovo_conto) },
                        store = bankStore,
                        snapshot = bankSnapshot,
                        enabled = walletV2Enabled,
                        digits = walletV2Digits,
                        otherAccountOwners = otherOwners,
                        onEnabledChange = { walletV2Enabled = it },
                        onDigitsChange = { walletV2Digits = it },
                        onMoveConflict = { d, _ -> walletMovedConflictDigits = walletMovedConflictDigits + d },
                        controlsEnabled = !saving,
                    )
                }
            }
        }
        if (failed) Text(stringResource(R.string.save_failed), style = Typo.formOption, color = c.danger)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (draftLinksBlockSave) {
                Text(stringResource(R.string.bank_notif_draft_links_save_hint), style = Typo.formOptionSub, color = c.smoke)
            }
            PrimaryButton(stringResource(if (existing == null) R.string.aggiungi else R.string.salva), enabled = valid && !saving, modifier = Modifier.testTag("btn_saveAccount"), onClick = {
                saving = true; failed = false
                scope.launch {
                    val newValue = checkNotNull(value)
                    var adjustment: TransactionEntity? = null
                    val account = if (existing == null) {
                        AccountEntity(id = accountId, name = name.trim(), type = type, initialBalanceCents = Amounts.toCents(newValue), isExcludedFromTotal = excluded)
                    } else {
                        var initial = existing.initialBalanceCents
                        when (val change = AccountEditing.balanceChange(hasTransactions, currentBalance, newValue)) {
                            is AccountEditing.BalanceChange.SetInitial -> initial = Amounts.toCents(change.value)
                            is AccountEditing.BalanceChange.Adjust -> adjustment = TransactionOps.adjustment(
                                existing.id, change, adjustmentName, categories.firstOrNull { it.name == Categories.ADJUSTMENT }?.icon ?: "arrow.triangle.2.circlepath", System.currentTimeMillis(),
                            )
                            AccountEditing.BalanceChange.None -> Unit
                        }
                        existing.copy(name = name.trim(), type = type, initialBalanceCents = initial, isExcludedFromTotal = excluded)
                    }
                    val saveBank = hasBankControls && bankSnapshot.enabled
                    val cleanCustomLast4 = BankIdentifierKind.WALLET_CARD.suffix(walletCustomLast4)
                    val walletChanged = walletEnabledEdit != null || cleanCustomLast4 != null
                    val ok = onSave(
                        if (BankFeatureFlags.genericNotificationsEnabled) {
                            AccountSaveRequest(
                                account, adjustment, threshold.trim(), addToHome = existing == null && !excluded,
                                bankConnection = connection.takeIf { saveBank && (bankEdit != null || draftLinks.isNotEmpty()) },
                                allowBankReading = saveBank && approvedSource == connection.source,
                                bankLinks = if (saveBank) draftLinks else emptyList(),
                                walletEnabled = effectiveWalletEnabled.takeIf { saveBank && walletChanged },
                                walletCustomLast4 = cleanCustomLast4.takeIf { saveBank && effectiveWalletEnabled },
                            )
                        } else {
                            AccountSaveRequest(
                                account, adjustment, threshold.trim(), addToHome = existing == null && !excluded,
                                walletEnabled = walletV2Enabled.takeIf { hasBankControls },
                                walletDigits = walletV2Digits.takeIf { hasBankControls },
                                walletMoveConflicts = walletMovedConflictDigits.isNotEmpty(),
                            )
                        }
                    )
                    saving = false
                    if (ok) onClose() else failed = true
                }
            })
        }
    }
    }
    if (draftCatalog) {
        val preview = AccountEntity(
            id = accountId, name = name.ifBlank { stringResource(R.string.nuovo_conto) }, type = type,
        )
        BankLinkedAccountsModal(
            bankStore, listOf(preview), accountId,
            onSaveLink = { update ->
                draftLinks = draftLinks.filterNot { it.id == update.id } + update
                true
            },
            onSaveConnection = { _, update, allowReading ->
                changeConnection(update, allowReading)
                true
            },
            onOpenSetup = onOpenBankSetup,
            onDismiss = { draftCatalog = false },
            draftConnection = connection,
            draftLinks = draftLinks,
            approvedSource = approvedSource,
        )
    }
}
