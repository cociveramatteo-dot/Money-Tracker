package com.bucktrail.android.banknotif.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.forms.OptionRow
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankNotificationConnection
import com.bucktrail.android.banknotif.connection
import com.bucktrail.android.banknotif.connectionStatus
import com.bucktrail.android.banknotif.BankAccountLink
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Typo
import com.bucktrail.android.ui.accountTypeIcon
import com.bucktrail.android.ui.accountTypeRes
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

@Composable
internal fun BankSettingsBlock(
    title: String,
    icon: String,
    subtitle: String? = null,
    tint: Color = Bt.colors.ink,
    tag: String? = null,
    onClick: (() -> Unit)? = null,
    trailing: @Composable () -> Unit = {
        Icon(SfIcons.forName("chevron.right"), null, Modifier.size(14.dp), tint = Bt.colors.smoke)
    },
) {
    val c = Bt.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 60.dp).clip(RoundedCornerShape(14.dp)).background(c.fog)
            .then(if (tag == null) Modifier else Modifier.testTag(tag))
            .then(if (onClick == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onClick))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(SfIcons.forName(icon), null, Modifier.size(20.dp), tint = tint)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Typo.formOption, color = tint)
            subtitle?.let { Text(it, style = Typo.caption, color = c.smoke) }
        }
        trailing()
    }
}

@StringRes
internal fun BankIdentifierKind.labelRes() = when (this) {
    BankIdentifierKind.CARD -> R.string.bank_accounts_card
    BankIdentifierKind.ACCOUNT -> R.string.bank_accounts_identifier
    BankIdentifierKind.WALLET_CARD -> R.string.bank_accounts_wallet_card
    BankIdentifierKind.ALIAS -> R.string.bank_accounts_wallet_alias
    BankIdentifierKind.SOURCE_ONLY -> R.string.bank_accounts_source_only
}

@Composable
internal fun BankWalletAccountToggleCard(
    accountId: String,
    snapshot: BankInboxSnapshot,
    pendingEnabled: Boolean,
    onEnabledChange: (Boolean) -> Unit,
    pendingCustomLast4: String,
    onCustomLast4Change: (String) -> Unit,
    enabled: Boolean = true,
) {
    val c = Bt.colors
    val walletDigits = remember(snapshot.associationEdges, accountId) {
        snapshot.associationEdges
            .filter {
                it.accountId.equals(accountId, ignoreCase = true) &&
                    it.kind == BankIdentifierKind.WALLET_CARD &&
                    it.enabled &&
                    it.state in setOf("assumed", "verified")
            }
            .map { "••${it.suffix}" }
            .distinct()
            .sorted()
    }
    val subtitle = if (pendingEnabled && walletDigits.isNotEmpty()) {
        stringResource(R.string.bank_wallet_linked_digits, walletDigits.joinToString(", "))
    } else {
        stringResource(R.string.bank_wallet_toggle_hint)
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.fog.copy(alpha = 0.6f))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        val title = stringResource(R.string.bank_wallet_toggle_title)
        OptionRow(title, subtitle) {
            FormSwitch(
                checked = pendingEnabled,
                onChange = onEnabledChange,
                description = title,
                modifier = Modifier.testTag("toggle_accountWalletPay"),
                enabled = enabled,
            )
        }
        if (pendingEnabled) {
            OutlinedTextField(
                value = pendingCustomLast4,
                onValueChange = { raw ->
                    onCustomLast4Change(raw.filter(Char::isDigit).take(4))
                },
                label = { Text(stringResource(R.string.bank_wallet_custom_last4)) },
                singleLine = true,
                enabled = enabled,
                modifier = Modifier.fillMaxWidth().testTag("tf_walletCustomLast4"),
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankLinkedAccountsModal(
    store: BankInboxStore,
    accounts: List<AccountEntity>,
    initialAccountId: String?,
    onSaveLink: suspend (BankAccountLink) -> Boolean,
    onSaveConnection: suspend (String, BankNotificationConnection, Boolean) -> Boolean,
    onOpenSetup: () -> Unit,
    legacyBankLinks: Set<String> = emptySet(),
    onDismiss: () -> Unit,
    draftConnection: BankNotificationConnection? = null,
    draftLinks: List<BankAccountLink> = emptyList(),
    approvedSource: String? = null,
) {
    val c = Bt.colors
    val snap by store.state.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val eligible = remember(accounts) { BankAccountIdentity.eligible(accounts) }
    val links = remember(snap.accountLinks, snap.cardLinks, eligible, draftLinks) {
        BankAccountIdentity.catalogLinks(snap, eligible).filterNot { saved -> draftLinks.any { it.id == saved.id } } + draftLinks
    }
    val sources = remember(snap.sourceHealth, snap.allowedPackages, links) {
        (snap.allowedPackages.associateWith { it } + snap.sourceHealth.associate {
            BankAccountIdentity.sourceKey(it.sourceId) to it.sourceLabel
        } + links.filter { row -> snap.sourceHealth.none { BankAccountIdentity.sourceKey(it.sourceId) == row.sourceId } }
            .associate { it.sourceId to it.sourceId }).toSortedMap()
    }
    var selectedId by remember(initialAccountId) { mutableStateOf(initialAccountId) }
    val selected = eligible.firstOrNull { it.id == selectedId }
    val connectionFor: (String) -> BankNotificationConnection = { id ->
        draftConnection?.takeIf { id == initialAccountId } ?: snap.connection(id, id in legacyBankLinks)
    }
    var editor by remember { mutableStateOf<BankAccountLink?>(null) }
    var choosingBank by remember(selectedId, snap.enabled) { mutableStateOf(false) }
    var savingConnection by remember { mutableStateOf(false) }
    var connectionFailed by remember(selectedId) { mutableStateOf(false) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper,
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).imePadding().navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (selected == null) {
                Text(stringResource(R.string.bank_accounts_title), style = Typo.sectionTitle, color = c.ink)
                if (eligible.isEmpty()) Text(stringResource(R.string.bank_accounts_empty), style = Typo.caption, color = c.smoke)
                for (archived in listOf(false, true)) {
                    val visible = eligible.filter { it.isArchived == archived }.sortedBy { it.name.lowercase() }
                    if (archived && visible.isNotEmpty())
                        Text(stringResource(R.string.bank_accounts_archived), style = Typo.rowName, color = c.smoke)
                    visible.forEach { account ->
                        BankSettingsBlock(
                            title = account.name,
                            icon = accountTypeIcon(AccountType.from(account.type)),
                            subtitle = stringResource(accountTypeRes(AccountType.from(account.type))),
                            tag = "bank_linkedAccount_${account.id}",
                            onClick = { selectedId = account.id },
                        )
                        if (!archived) {
                            BankConnectionStatusLabel(snap.connectionStatus(snap.connection(account.id, account.id in legacyBankLinks)))
                        }
                    }
                }
            } else {
                TextButton(onClick = { if (draftConnection == null) selectedId = null else onDismiss() }) {
                    Text(stringResource(if (draftConnection == null) R.string.bank_accounts_title else R.string.chiudi))
                }
                Text(selected.name, style = Typo.sectionTitle, color = c.ink)
                Text(stringResource(accountTypeRes(AccountType.from(selected.type))), style = Typo.caption, color = c.smoke)
                val savedConnection = connectionFor(selected.id)
                val connection = if (choosingBank) BankNotificationConnection(enabled = true)
                    else savedConnection
                if (!selected.isArchived) {
                    BankConnectionControls(store, snap, connection, onChange = { update, allowReading ->
                        if (!savingConnection && snap.enabled) {
                            connectionFailed = false
                            if (draftConnection != null) {
                                scope.launch { onSaveConnection(selected.id, update, allowReading) }
                            } else if (update.enabled && !update.hasBank) {
                                choosingBank = true
                            } else if (!update.enabled && choosingBank) {
                                choosingBank = false
                            } else {
                                savingConnection = true
                                scope.launch {
                                    connectionFailed = !onSaveConnection(selected.id, update, allowReading)
                                    choosingBank = false
                                    savingConnection = false
                                }
                            }
                        }
                    }, onOpenSetup = onOpenSetup, saving = savingConnection, approvedSource = approvedSource)
                    if (connectionFailed) Text(stringResource(R.string.save_failed), color = c.danger)
                }
                val selectedLinks = links.filter { it.accountId.equals(selected.id, ignoreCase = true) }
                if (selectedLinks.isEmpty()) {
                    Text(stringResource(R.string.bank_accounts_no_links), style = Typo.caption, color = c.smoke)
                }
                // Come iOS: i conti archiviati non creano conflitti.
                val activeAccountIds = eligible.filterNot { it.isArchived }.map { it.id.lowercase(Locale.ROOT) }.toSet()
                selectedLinks.forEach { row ->
                    val conflicting = row.verified && row.enabled && links.any {
                        it.id != row.id && it.verified && it.enabled && it.accountId.lowercase(Locale.ROOT) in activeAccountIds &&
                            connectionFor(it.accountId).enabled && it.sourceId == row.sourceId &&
                            it.kind == row.kind && it.suffix == row.suffix && !it.accountId.equals(row.accountId, ignoreCase = true)
                    }
                    val isWalletLink = BankAccountIdentity.isWalletSource(row.sourceId)
                    val matchingEdge = snap.associationEdges.firstOrNull {
                        it.accountId.equals(row.accountId, ignoreCase = true) &&
                            it.sourceId == row.sourceId &&
                            it.kind == row.kind &&
                            it.suffix == row.suffix.orEmpty()
                    }
                    val isAssumed = matchingEdge?.state == "assumed"
                    val active = snap.enabled && (isWalletLink || savedConnection.enabled) && row.enabled && !selected.isArchived
                    val status = when {
                        !active -> R.string.bank_accounts_disabled
                        row.suspended || conflicting -> R.string.bank_accounts_conflict
                        row.verified -> R.string.bank_accounts_verified
                        isAssumed -> R.string.bank_accounts_assumed
                        else -> R.string.bank_accounts_observed
                    }
                    val mask = stringResource(row.kind.labelRes()) + row.suffix?.let { " ••••$it" }.orEmpty()
                    val lastSeen = row.lastSeenAtEpochSeconds?.takeIf { it in 1..253_402_300_799L }?.let { epoch ->
                        Instant.ofEpochSecond(epoch).atZone(ZoneId.systemDefault()).format(
                            DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT)
                        )
                    }
                    val details = listOfNotNull(
                        sources[row.sourceId] ?: row.sourceId, stringResource(status),
                        mask.takeIf { row.label != null },
                        lastSeen?.let { stringResource(R.string.bank_accounts_last_seen, it) },
                    ).joinToString(" · ")
                    BankSettingsBlock(
                        title = row.label ?: mask,
                        icon = if (active && row.verified && !row.suspended && !conflicting) "checkmark.shield" else "link",
                        subtitle = details,
                        tag = "bank_account_link_${row.id}",
                        onClick = if (selected.isArchived || !snap.enabled) null else ({ editor = row }),
                        trailing = {
                            if (!selected.isArchived && snap.enabled) Icon(SfIcons.forName("chevron.right"), null, Modifier.size(14.dp), tint = c.smoke)
                        },
                    )
                }
                if (!selected.isArchived && snap.enabled) {
                    BankSettingsBlock(
                        stringResource(R.string.bank_accounts_add), "plus", tag = "bank_addAccountLink",
                        onClick = { editor = BankAccountLink(sourceId = connection.source, kind = BankIdentifierKind.CARD, suffix = null, accountId = selected.id) },
                    )
                }
            }
        }
    }

    editor?.takeIf { snap.enabled }?.let { link ->
        BankAccountLinkEditor(
            link, sources, eligible.filterNot { it.isArchived },
            accountEnabled = { id -> snap.enabled && connectionFor(id).enabled },
            fixedAccount = draftConnection != null,
            onSave = onSaveLink,
            onOpenConnection = { id ->
                editor = null
                selectedId = id
            },
        ) { updated ->
            editor = null
            if (updated != null) selectedId = updated.accountId
        }
    }
}

@Composable
private fun BankAccountLinkEditor(
    initial: BankAccountLink,
    sources: Map<String, String>,
    accounts: List<AccountEntity>,
    accountEnabled: (String) -> Boolean,
    fixedAccount: Boolean,
    onSave: suspend (BankAccountLink) -> Boolean,
    onOpenConnection: (String) -> Unit,
    onClose: (BankAccountLink?) -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    var source by remember(initial.id) { mutableStateOf(initial.sourceId) }
    var kind by remember(initial.id) { mutableStateOf(initial.kind) }
    var suffix by remember(initial.id) { mutableStateOf(initial.suffix.orEmpty()) }
    var label by remember(initial.id) { mutableStateOf(initial.label.orEmpty()) }
    var accountId by remember(initial.id) { mutableStateOf(initial.accountId) }
    var enabled by remember(initial.id) { mutableStateOf(initial.enabled) }
    var confirmScope by remember(initial.id) { mutableStateOf(false) }
    var saving by remember(initial.id) { mutableStateOf(false) }
    var failed by remember(initial.id) { mutableStateOf(false) }
    val candidate = initial.copy(
        sourceId = source, kind = kind, suffix = suffix, label = label,
        accountId = accountId, verified = true, enabled = enabled, suspended = false,
        updatedAtEpochSeconds = System.currentTimeMillis() / 1000L,
    ).validated()
    val connectionEnabled = accountEnabled(accountId)
    val valid = connectionEnabled && candidate != null && accounts.any { it.id == accountId } &&
        (candidate.sourceId in sources || BankNotificationConnection(source = source.trim()).hasBank) &&
        (kind != BankIdentifierKind.SOURCE_ONLY || confirmScope || !enabled)

    AlertDialog(
        onDismissRequest = { if (!saving) onClose(null) },
        containerColor = c.surface,
        title = { Text(stringResource(R.string.bank_accounts_link), color = c.ink) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (failed) Text(stringResource(R.string.save_failed), style = Typo.caption, color = c.danger)
                Text(stringResource(R.string.bank_accounts_sources), style = Typo.caption, color = c.smoke)
                sources.forEach { (id, name) ->
                    TextButton(onClick = { source = id; confirmScope = false }) {
                        Text(if (id == source) "✓ $name" else name, style = Typo.formOption)
                    }
                }
                OutlinedTextField(
                    value = source, onValueChange = { source = it.take(200); confirmScope = false },
                    label = { Text(stringResource(R.string.bank_accounts_source_id)) }, singleLine = true,
                )
                Text(stringResource(R.string.tipo), style = Typo.caption, color = c.smoke)
                BankIdentifierKind.entries.forEach { option ->
                    TextButton(onClick = { kind = option; confirmScope = false }) {
                        val title = stringResource(option.labelRes())
                        Text(if (option == kind) "✓ $title" else title, style = Typo.formOption)
                    }
                }
                if (kind != BankIdentifierKind.SOURCE_ONLY) {
                    val maxLen = if (kind == BankIdentifierKind.ALIAS) 40 else 4
                    OutlinedTextField(
                        value = suffix, onValueChange = { suffix = it.take(maxLen) },
                        label = { Text(stringResource(R.string.bank_accounts_suffix)) }, singleLine = true,
                    )
                } else if (enabled && connectionEnabled) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = confirmScope, onCheckedChange = { confirmScope = it })
                        Text(stringResource(R.string.bank_accounts_source_scope), style = Typo.caption, color = c.ink)
                    }
                }
                OutlinedTextField(
                    value = label, onValueChange = { label = it.take(60) },
                    label = { Text(stringResource(R.string.bank_accounts_alias)) }, singleLine = true,
                )
                if (!fixedAccount) {
                    Text(stringResource(R.string.conto), style = Typo.caption, color = c.smoke)
                    accounts.forEach { account ->
                        TextButton(onClick = { accountId = account.id; confirmScope = false }) {
                            Text(if (accountId == account.id) "✓ ${account.name}" else account.name, style = Typo.formOption)
                        }
                    }
                }
                val switchTitle = stringResource(R.string.bank_accounts_enable_link)
                OptionRow(switchTitle) {
                    FormSwitch(
                        checked = connectionEnabled && enabled,
                        onChange = { enabled = it },
                        description = switchTitle,
                        modifier = Modifier.testTag("bank_accounts_link_enabled"),
                        enabled = connectionEnabled && !saving,
                    )
                }
                if (!connectionEnabled) {
                    TextButton(onClick = { onOpenConnection(accountId) }, modifier = Modifier.testTag("bank_accounts_back_to_connection")) {
                        Text(stringResource(R.string.bank_accounts_enable_connection_hint), color = c.accent)
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = valid && !saving,
                onClick = {
                    candidate?.let {
                        saving = true
                        scope.launch {
                            if (onSave(it)) onClose(it) else failed = true
                            saving = false
                        }
                    }
                },
            ) { Text(stringResource(R.string.bank_accounts_verify)) }
        },
        dismissButton = { TextButton(enabled = !saving, onClick = { onClose(null) }) { Text(stringResource(R.string.annulla)) } },
    )
}
