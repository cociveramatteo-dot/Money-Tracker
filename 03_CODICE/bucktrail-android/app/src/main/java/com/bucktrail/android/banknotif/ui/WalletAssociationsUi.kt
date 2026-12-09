package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.WalletDigitMutationResult
import com.bucktrail.android.banknotif.normalizeWalletLast4
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.ui.accountTypeIcon
import com.bucktrail.android.ui.accountTypeRes
import com.bucktrail.android.ui.components.PrimaryButton
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.forms.OptionRow
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch

/**
 * S-93a · Blocco Wallet per singolo conto in «Modifica conto» / «Nuovo conto».
 * Sostituisce il vecchio blocco generico «Collega il conto tramite notifiche».
 */
@Composable
fun WalletAccountOptionSection(
    accountId: String,
    accountName: String,
    store: BankInboxStore,
    snapshot: BankInboxSnapshot,
    enabled: Boolean,
    digits: List<String>,
    otherAccountOwners: Map<String, Pair<String, String>>,
    onEnabledChange: (Boolean) -> Unit,
    onDigitsChange: (List<String>) -> Unit,
    onMoveConflict: (String, String) -> Unit,
    controlsEnabled: Boolean = true,
) {
    val c = Bt.colors
    var showManage by remember { mutableStateOf(false) }
    var showReception by remember { mutableStateOf(false) }

    val summary = when {
        !enabled -> stringResource(R.string.wallet_account_toggle_hint_off)
        digits.isEmpty() -> stringResource(R.string.wallet_account_no_digits)
        else -> digits.joinToString(", ") { "••$it" }
    }

    Column(
        modifier = Modifier.fillMaxWidth().testTag("account_walletSection"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        val title = stringResource(R.string.wallet_account_toggle_title)
        OptionRow(title, summary) {
            FormSwitch(
                checked = enabled,
                onChange = { next ->
                    if (next && !enabled) {
                        // Regola (d): riaccensione da spento -> azzera tutte le 4 cifre registrate
                        onDigitsChange(emptyList())
                    }
                    onEnabledChange(next)
                },
                description = title,
                modifier = Modifier.testTag("toggle_accountWallet"),
                enabled = controlsEnabled,
            )
        }

        if (enabled) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(c.fog.copy(alpha = 0.6f))
                    .clickable(enabled = controlsEnabled, role = Role.Button) { showManage = true }
                    .padding(horizontal = 12.dp, vertical = 10.dp)
                    .testTag("bank_connection_manage"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(SfIcons.forName("creditcard"), null, Modifier.size(18.dp), tint = c.accent)
                Text(
                    text = stringResource(R.string.wallet_manage_associations),
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = c.accent,
                    modifier = Modifier.weight(1f),
                )
                if (digits.isNotEmpty()) {
                    Text(
                        text = digits.size.toString(),
                        style = Typo.caption,
                        color = c.smoke,
                    )
                }
                Icon(SfIcons.forName("chevron.right"), null, Modifier.size(14.dp), tint = c.smoke)
            }

            if (!snapshot.enabled) {
                TextButton(
                    onClick = { showReception = true },
                    modifier = Modifier.testTag("wallet_open_reception_hint"),
                ) {
                    Text(
                        text = stringResource(R.string.wallet_reception_off_hint),
                        style = Typo.caption,
                        color = c.smoke,
                    )
                }
            }
        }
    }

    if (showManage) {
        WalletAssociationsModal(
            accountName = accountName,
            digits = digits,
            onAddDigits = { raw, moveConflict ->
                val clean = normalizeWalletLast4(raw) ?: return@WalletAssociationsModal WalletDigitUiResult.Invalid
                if (clean in digits) return@WalletAssociationsModal WalletDigitUiResult.DuplicateSame
                val conflict = otherAccountOwners[clean]
                if (conflict != null) {
                    if (!moveConflict) {
                        return@WalletAssociationsModal WalletDigitUiResult.Conflict(conflict.first, conflict.second)
                    }
                    onMoveConflict(clean, conflict.first)
                }
                onDigitsChange((digits + clean).distinct().sorted())
                onEnabledChange(true)
                WalletDigitUiResult.Saved
            },
            onEditDigits = { old, raw, moveConflict ->
                val clean = normalizeWalletLast4(raw) ?: return@WalletAssociationsModal WalletDigitUiResult.Invalid
                if (clean == old) return@WalletAssociationsModal WalletDigitUiResult.Saved
                if (clean in digits) return@WalletAssociationsModal WalletDigitUiResult.DuplicateSame
                val conflict = otherAccountOwners[clean]
                if (conflict != null) {
                    if (!moveConflict) {
                        return@WalletAssociationsModal WalletDigitUiResult.Conflict(conflict.first, conflict.second)
                    }
                    onMoveConflict(clean, conflict.first)
                }
                onDigitsChange((digits.filterNot { it == old } + clean).distinct().sorted())
                WalletDigitUiResult.Saved
            },
            onDeleteDigits = { target ->
                onDigitsChange(digits.filterNot { it == target })
            },
            onDismiss = { showManage = false },
        )
    }

    if (showReception) {
        AlertDialog(
            onDismissRequest = { showReception = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.wallet_settings_title), color = c.ink) },
            text = { BankReceptionToggle(store) },
            confirmButton = {
                TextButton(onClick = { showReception = false }) { Text(stringResource(R.string.chiudi)) }
            },
        )
    }
}

sealed interface WalletDigitUiResult {
    data object Saved : WalletDigitUiResult
    data object Invalid : WalletDigitUiResult
    data object DuplicateSame : WalletDigitUiResult
    data class Conflict(val otherAccountId: String, val otherAccountName: String) : WalletDigitUiResult
    data object Failed : WalletDigitUiResult
}

/**
 * S-93a · Schermata «Gestisci associazioni» per le ultime 4 cifre di un conto.
 * Riusata sia da «Modifica conto» sia da «Conti collegati».
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WalletAssociationsModal(
    accountName: String,
    digits: List<String>,
    onAddDigits: suspend (rawDigits: String, moveConflict: Boolean) -> WalletDigitUiResult,
    onEditDigits: suspend (oldDigits: String, newRawDigits: String, moveConflict: Boolean) -> WalletDigitUiResult,
    onDeleteDigits: suspend (digits: String) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    var showAddDialog by remember { mutableStateOf(false) }
    var editingOldDigits by remember { mutableStateOf<String?>(null) }
    var deletingDigits by remember { mutableStateOf<String?>(null) }
    var pendingConflict by remember { mutableStateOf<Triple<String?, String, String>?>(null) } // (old?, newDigits, otherAccountName)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .imePadding()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = accountName.ifBlank { stringResource(R.string.wallet_manage_associations) },
                    style = Typo.sectionTitle,
                    color = c.ink,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = onDismiss, modifier = Modifier.testTag("btn_walletAssocClose")) {
                    Text(stringResource(R.string.chiudi))
                }
            }

            Text(
                text = stringResource(R.string.wallet_digits_explanation),
                style = Typo.secondary,
                color = c.smoke,
            )

            if (digits.isEmpty()) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(c.surface)
                        .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                        .padding(16.dp)
                        .testTag("wallet_digits_empty"),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(
                        stringResource(R.string.wallet_digits_empty_title),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                    )
                    Text(
                        stringResource(R.string.wallet_digits_empty_body),
                        style = Typo.secondary,
                        color = c.smoke,
                    )
                }
            } else {
                digits.forEach { d ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(c.surface)
                            .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                            .padding(horizontal = 14.dp, vertical = 8.dp)
                            .testTag("wallet_digits_row_$d"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Icon(SfIcons.forName("creditcard"), null, Modifier.size(20.dp), tint = c.accent)
                        Text(
                            text = "•••• $d",
                            style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                            color = c.ink,
                            modifier = Modifier.weight(1f),
                        )
                        IconButton(
                            onClick = { editingOldDigits = d },
                            modifier = Modifier.testTag("btn_walletEditDigits_$d"),
                        ) {
                            Icon(SfIcons.forName("pencil"), stringResource(R.string.modifica), tint = c.accent)
                        }
                        IconButton(
                            onClick = { deletingDigits = d },
                            modifier = Modifier.testTag("btn_walletDeleteDigits_$d"),
                        ) {
                            Icon(SfIcons.forName("trash"), stringResource(R.string.elimina), tint = c.danger)
                        }
                    }
                }
            }

            PrimaryButton(
                text = stringResource(R.string.wallet_add_digits),
                modifier = Modifier.testTag("btn_walletAddDigits"),
                onClick = { showAddDialog = true },
            )
            Spacer(Modifier.height(8.dp))
        }
    }

    if (showAddDialog || editingOldDigits != null) {
        val oldDigits = editingOldDigits
        WalletDigitsInputDialog(
            initialDigits = oldDigits.orEmpty(),
            isEditing = oldDigits != null,
            onSubmit = { raw ->
                val res = if (oldDigits == null) onAddDigits(raw, false) else onEditDigits(oldDigits, raw, false)
                when (res) {
                    is WalletDigitUiResult.Saved -> {
                        showAddDialog = false
                        editingOldDigits = null
                        null
                    }
                    is WalletDigitUiResult.Invalid -> R.string.wallet_digits_invalid
                    is WalletDigitUiResult.DuplicateSame -> R.string.wallet_digits_duplicate_same
                    is WalletDigitUiResult.Conflict -> {
                        showAddDialog = false
                        editingOldDigits = null
                        val clean = normalizeWalletLast4(raw) ?: raw
                        pendingConflict = Triple(oldDigits, clean, res.otherAccountName)
                        null
                    }
                    is WalletDigitUiResult.Failed -> R.string.save_failed
                }
            },
            onDismiss = {
                showAddDialog = false
                editingOldDigits = null
            },
        )
    }

    pendingConflict?.let { (oldDigits, newDigits, otherAccountName) ->
        AlertDialog(
            onDismissRequest = { pendingConflict = null },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.wallet_digits_conflict_title), color = c.ink) },
            text = {
                Text(
                    stringResource(R.string.wallet_digits_conflict_message, newDigits, otherAccountName, accountName),
                    color = c.smoke,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingConflict = null
                    scope.launch {
                        if (oldDigits == null) onAddDigits(newDigits, true)
                        else onEditDigits(oldDigits, newDigits, true)
                    }
                }) {
                    Text(stringResource(R.string.wallet_digits_conflict_move_here, accountName), color = c.accent)
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingConflict = null }) {
                    Text(stringResource(R.string.wallet_digits_conflict_keep_other, otherAccountName), color = c.smoke)
                }
            },
        )
    }

    deletingDigits?.let { target ->
        AlertDialog(
            onDismissRequest = { deletingDigits = null },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.elimina), color = c.ink) },
            text = { Text(stringResource(R.string.wallet_digits_delete_confirm, target), color = c.smoke) },
            confirmButton = {
                TextButton(onClick = {
                    deletingDigits = null
                    scope.launch { onDeleteDigits(target) }
                }) {
                    Text(stringResource(R.string.elimina), color = c.danger)
                }
            },
            dismissButton = {
                TextButton(onClick = { deletingDigits = null }) {
                    Text(stringResource(R.string.annulla), color = c.smoke)
                }
            },
        )
    }
}

@Composable
private fun WalletDigitsInputDialog(
    initialDigits: String,
    isEditing: Boolean,
    onSubmit: suspend (String) -> Int?,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    var input by remember(initialDigits) { mutableStateOf(initialDigits) }
    var errorRes by remember { mutableStateOf<Int?>(null) }
    var saving by remember { mutableStateOf(false) }
    val valid = normalizeWalletLast4(input) != null

    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        containerColor = c.surface,
        title = {
            Text(
                stringResource(if (isEditing) R.string.wallet_edit_digits_title else R.string.wallet_add_digits),
                color = c.ink,
            )
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.wallet_digits_input_hint), style = Typo.secondary, color = c.smoke)
                OutlinedTextField(
                    value = input,
                    onValueChange = { raw ->
                        input = raw.filter { it in '0'..'9' }.take(4)
                        errorRes = null
                    },
                    prefix = { Text("•••• ") },
                    placeholder = { Text("1234") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth().testTag("tf_walletDigitsInput"),
                )
                errorRes?.let { resId ->
                    Text(
                        stringResource(resId),
                        style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                        color = c.danger,
                        modifier = Modifier.testTag("wallet_digits_input_error"),
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = valid && !saving,
                modifier = Modifier.testTag("btn_walletDigitsSave"),
                onClick = {
                    saving = true
                    scope.launch {
                        errorRes = onSubmit(input)
                        saving = false
                    }
                },
            ) {
                Text(stringResource(R.string.salva))
            }
        },
        dismissButton = {
            TextButton(enabled = !saving, onClick = onDismiss) {
                Text(stringResource(R.string.annulla))
            }
        },
    )
}

/**
 * S-93a · Schermata «Conti collegati» (Impostazioni → Pagamenti con il telefono → Conti collegati).
 * Mostra i conti attivi con interruttore acceso/spento e gestione ultime 4 cifre (stesso componente).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WalletLinkedAccountsModal(
    store: BankInboxStore,
    accounts: List<AccountEntity>,
    initialAccountId: String?,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val activeDigital = remember(accounts) {
        BankAccountIdentity.eligible(accounts)
            .filterNot { it.isArchived }
            .sortedBy { it.name.lowercase() }
    }
    val activeIds = remember(activeDigital) { activeDigital.map { it.id }.toSet() }
    var managingAccount by remember(initialAccountId, activeDigital) {
        mutableStateOf(activeDigital.firstOrNull { it.id == initialAccountId })
    }

    LaunchedEffect(activeIds) {
        store.migrateWalletAssociationsIfNeeded(activeAccountIds = activeIds)
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(stringResource(R.string.bank_accounts_title), style = Typo.sectionTitle, color = c.ink)
                TextButton(onClick = onDismiss, modifier = Modifier.testTag("btn_bankAccounts_close")) {
                    Text(stringResource(R.string.chiudi))
                }
            }

            if (activeDigital.isEmpty()) {
                Text(stringResource(R.string.bank_accounts_empty), style = Typo.secondary, color = c.smoke)
            } else {
                Text(
                    stringResource(R.string.wallet_linked_accounts_caption),
                    style = Typo.secondary,
                    color = c.smoke,
                )
                activeDigital.forEach { account ->
                    val isEnabled = snap.isWalletEnabled(account.id)
                    val digits = snap.walletActiveDigits(account.id)
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(c.surface)
                            .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                            .padding(horizontal = 14.dp, vertical = 10.dp)
                            .testTag("bank_linkedAccount_${account.id}"),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Row(
                            Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Icon(
                                SfIcons.forName(accountTypeIcon(AccountType.from(account.type))),
                                null,
                                Modifier.size(20.dp),
                                tint = c.accent,
                            )
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    account.name,
                                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.ink,
                                )
                                val sub = when {
                                    !isEnabled -> stringResource(accountTypeRes(AccountType.from(account.type)))
                                    digits.isEmpty() -> stringResource(R.string.wallet_account_no_digits)
                                    else -> digits.joinToString(", ") { "••$it" }
                                }
                                Text(
                                    sub,
                                    style = Typo.caption,
                                    color = if (isEnabled && digits.isNotEmpty()) c.accent else c.smoke,
                                )
                            }
                            FormSwitch(
                                checked = isEnabled,
                                onChange = { next ->
                                    scope.launch { store.setWalletAccountEnabled(account.id, next) }
                                },
                                description = account.name,
                                modifier = Modifier.testTag("toggle_walletLinked_${account.id}"),
                            )
                        }
                        if (isEnabled) {
                            ThinDivider(color = c.divider)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 44.dp)
                                    .clickable(role = Role.Button) { managingAccount = account }
                                    .testTag("wallet_manage_${account.id}"),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Icon(SfIcons.forName("creditcard"), null, Modifier.size(16.dp), tint = c.accent)
                                Text(
                                    stringResource(R.string.wallet_manage_associations),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.accent,
                                    modifier = Modifier.weight(1f),
                                )
                                Icon(SfIcons.forName("chevron.right"), null, Modifier.size(14.dp), tint = c.smoke)
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }

    managingAccount?.let { account ->
        val currentDigits = snap.walletActiveDigits(account.id)
        WalletAssociationsModal(
            accountName = account.name,
            digits = currentDigits,
            onAddDigits = { raw, moveConflict ->
                when (val res = store.addWalletDigits(raw, account.id, activeIds, moveConflict)) {
                    is WalletDigitMutationResult.Saved -> WalletDigitUiResult.Saved
                    is WalletDigitMutationResult.InvalidDigits -> WalletDigitUiResult.Invalid
                    is WalletDigitMutationResult.DuplicateInSameAccount -> WalletDigitUiResult.DuplicateSame
                    is WalletDigitMutationResult.ConflictWithAccount -> {
                        val otherName = activeDigital.firstOrNull { it.id.equals(res.accountId, ignoreCase = true) }?.name ?: ""
                        WalletDigitUiResult.Conflict(res.accountId, otherName)
                    }
                    is WalletDigitMutationResult.Failed -> WalletDigitUiResult.Failed
                }
            },
            onEditDigits = { old, raw, moveConflict ->
                when (val res = store.editWalletDigits(old, raw, account.id, activeIds, moveConflict)) {
                    is WalletDigitMutationResult.Saved -> WalletDigitUiResult.Saved
                    is WalletDigitMutationResult.InvalidDigits -> WalletDigitUiResult.Invalid
                    is WalletDigitMutationResult.DuplicateInSameAccount -> WalletDigitUiResult.DuplicateSame
                    is WalletDigitMutationResult.ConflictWithAccount -> {
                        val otherName = activeDigital.firstOrNull { it.id.equals(res.accountId, ignoreCase = true) }?.name ?: ""
                        WalletDigitUiResult.Conflict(res.accountId, otherName)
                    }
                    is WalletDigitMutationResult.Failed -> WalletDigitUiResult.Failed
                }
            },
            onDeleteDigits = { target ->
                store.removeWalletDigits(target, account.id)
            },
            onDismiss = { managingAccount = null },
        )
    }
}
