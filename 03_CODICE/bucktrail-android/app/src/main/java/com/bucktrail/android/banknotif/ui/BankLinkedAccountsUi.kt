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
    BankIdentifierKind.SOURCE_ONLY -> R.string.bank_accounts_source_only
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankLinkedAccountsModal(
    store: BankInboxStore,
    accounts: List<AccountEntity>,
    initialAccountId: String?,
    onSaveLink: suspend (BankAccountLink) -> Boolean,
    onSaveConnection: suspend (String, BankNotificationConnection) -> Boolean,
    onOpenSetup: () -> Unit,
    legacyBankLinks: Set<String> = emptySet(),
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    val snap by store.state.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val eligible = remember(accounts) { BankAccountIdentity.eligible(accounts) }
    val links = remember(snap.accountLinks, snap.cardLinks, eligible) { BankAccountIdentity.catalogLinks(snap, eligible) }
    val sources = remember(snap.sourceHealth, snap.allowedPackages, links) {
        (snap.allowedPackages.associateWith { it } + snap.sourceHealth.associate {
            BankAccountIdentity.sourceKey(it.sourceId) to it.sourceLabel
        } + links.filter { row -> snap.sourceHealth.none { BankAccountIdentity.sourceKey(it.sourceId) == row.sourceId } }
            .associate { it.sourceId to it.sourceId }).toSortedMap()
    }
    var selectedId by remember(initialAccountId) { mutableStateOf(initialAccountId) }
    val selected = eligible.firstOrNull { it.id == selectedId }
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
                TextButton(onClick = { selectedId = null }) { Text(stringResource(R.string.bank_accounts_title)) }
                Text(selected.name, style = Typo.sectionTitle, color = c.ink)
                Text(stringResource(accountTypeRes(AccountType.from(selected.type))), style = Typo.caption, color = c.smoke)
                val connection = if (choosingBank) BankNotificationConnection(enabled = true)
                    else snap.connection(selected.id, selected.id in legacyBankLinks)
                if (!selected.isArchived) {
                    BankConnectionControls(store, snap, connection, onChange = { update ->
                        if (!savingConnection && snap.enabled) {
                            connectionFailed = false
                            if (update.enabled && !update.hasBank) {
                                choosingBank = true
                            } else if (!update.enabled && choosingBank) {
                                choosingBank = false
                            } else {
                                savingConnection = true
                                scope.launch {
                                    connectionFailed = !onSaveConnection(selected.id, update)
                                    choosingBank = false
                                    savingConnection = false
                                }
                            }
                        }
                    }, onOpenSetup = onOpenSetup, saving = savingConnection)
                    if (connectionFailed) Text(stringResource(R.string.save_failed), color = c.danger)
                }
                val selectedLinks = links.filter { it.accountId.equals(selected.id, ignoreCase = true) }
                if (selectedLinks.isEmpty()) {
                    Text(stringResource(R.string.bank_accounts_no_links), style = Typo.caption, color = c.smoke)
                }
                selectedLinks.forEach { row ->
                    val conflicting = row.verified && row.enabled && links.any {
                        it.id != row.id && it.verified && it.enabled && it.sourceId == row.sourceId &&
                            it.kind == row.kind && it.suffix == row.suffix && !it.accountId.equals(row.accountId, ignoreCase = true)
                    }
                    val status = when {
                        !snap.enabled || !row.enabled -> R.string.bank_accounts_disabled
                        row.suspended || conflicting -> R.string.bank_accounts_conflict
                        row.verified -> R.string.bank_accounts_verified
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
                        icon = if (snap.enabled && row.verified && row.enabled && !row.suspended && !conflicting) "checkmark.shield" else "link",
                        subtitle = details,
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
        BankAccountLinkEditor(link, sources, eligible.filterNot { it.isArchived }, onSaveLink) { updated ->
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
    onSave: suspend (BankAccountLink) -> Boolean,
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
    val valid = candidate != null && accounts.any { it.id == accountId } &&
        (candidate.sourceId in sources || candidate.sourceId.matches(Regex("[a-z][a-z0-9_]*(\\.[a-z][a-z0-9_]*)+"))) &&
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
                    OutlinedTextField(
                        value = suffix, onValueChange = { suffix = it.take(4) },
                        label = { Text(stringResource(R.string.bank_accounts_suffix)) }, singleLine = true,
                    )
                } else if (enabled) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = confirmScope, onCheckedChange = { confirmScope = it })
                        Text(stringResource(R.string.bank_accounts_source_scope), style = Typo.caption, color = c.ink)
                    }
                }
                OutlinedTextField(
                    value = label, onValueChange = { label = it.take(60) },
                    label = { Text(stringResource(R.string.bank_accounts_alias)) }, singleLine = true,
                )
                Text(stringResource(R.string.conto), style = Typo.caption, color = c.smoke)
                accounts.forEach { account ->
                    TextButton(onClick = { accountId = account.id; confirmScope = false }) {
                        Text(if (accountId == account.id) "✓ ${account.name}" else account.name, style = Typo.formOption)
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = enabled, onCheckedChange = { enabled = it })
                    Text(stringResource(R.string.bank_accounts_enable_link), style = Typo.caption, color = c.ink)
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
