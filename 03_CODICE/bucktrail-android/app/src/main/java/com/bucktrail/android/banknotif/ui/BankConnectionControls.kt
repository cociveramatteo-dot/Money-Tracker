package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankConnectionStatus
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.BankListenerRuntime
import com.bucktrail.android.banknotif.BankNotificationConnection
import com.bucktrail.android.banknotif.KnownBankApps
import com.bucktrail.android.banknotif.connectionStatus
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.forms.OptionRow
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

@Composable
internal fun BankConnectionStatusLabel(status: BankConnectionStatus) {
    val (label, color) = when (status) {
        BankConnectionStatus.OFF -> R.string.bank_connection_off to Bt.colors.smoke
        BankConnectionStatus.WAITING -> R.string.bank_connection_waiting to Bt.colors.plannedText
        BankConnectionStatus.CONNECTED -> R.string.bank_connection_connected to Bt.colors.accent
    }
    Text(stringResource(label), Modifier.testTag("bank_connection_status"), style = Typo.caption, color = color)
}

@Composable
internal fun BankConnectionControls(
    store: BankInboxStore,
    snapshot: BankInboxSnapshot,
    connection: BankNotificationConnection,
    onChange: (BankNotificationConnection, Boolean) -> Unit,
    onOpenSetup: () -> Unit,
    saving: Boolean = false,
    approvedSource: String? = null,
) {
    val status = snapshot.connectionStatus(connection)
    var chooseBank by remember { mutableStateOf(false) }
    var showReception by remember { mutableStateOf(false) }
    var otherBank by remember { mutableStateOf(false) }
    var packageName by remember { mutableStateOf("") }
    var permissionCandidate by remember(snapshot.enabled) { mutableStateOf<BankNotificationConnection?>(null) }
    val requestChange: (BankNotificationConnection) -> Unit = { update ->
        if (update.enabled && update.hasBank && update.source !in snapshot.allowedPackages && update.source != approvedSource) {
            permissionCandidate = update
        } else {
            onChange(update, update.enabled && update.source == approvedSource)
        }
    }
    val observed by BankListenerRuntime.observedPackages.collectAsStateWithLifecycle()
    val options = (KnownBankApps.entries.associate { it.packageName to it.label } +
        (snapshot.allowedPackages + observed).associateWith(KnownBankApps::labelForPackage))
        .filterKeys { BankNotificationConnection(source = it).hasBank }
        .toList().sortedBy { it.second.lowercase() }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.testTag("account_bankNotifCard")) {
        val title = stringResource(R.string.account_bank_notif_toggle)
        OptionRow(title) {
            FormSwitch(
                checked = snapshot.enabled && connection.enabled,
                onChange = { requestChange(connection.copy(enabled = it)) },
                description = title,
                modifier = Modifier.testTag("toggle_accountBankNotif"),
                enabled = snapshot.enabled && !saving,
            )
        }
        BankConnectionStatusLabel(status)
        if (!snapshot.enabled) {
            TextButton(
                onClick = { showReception = true },
                modifier = Modifier.testTag("bank_connection_open_reception"),
            ) { Text(stringResource(R.string.bank_connection_enable_hint)) }
        } else if (connection.enabled) {
            BankSettingsBlock(
                if (connection.hasBank) KnownBankApps.labelForPackage(connection.source)
                else stringResource(R.string.bank_connection_choose),
                "building.columns", tag = "bank_connection_bank",
                onClick = { if (!saving) chooseBank = true },
            )
            if (status == BankConnectionStatus.WAITING && connection.hasBank) {
                TextButton(onClick = onOpenSetup, modifier = Modifier.testTag("btn_accountBankNotifActivate")) {
                    Text(stringResource(R.string.bank_notif_open_guide_cta))
                }
            }
        }
    }

    if (showReception) {
        AlertDialog(
            onDismissRequest = { showReception = false },
            title = { Text(stringResource(R.string.bank_notif_settings_section)) },
            text = { BankReceptionToggle(store) },
            confirmButton = {
                TextButton(onClick = { showReception = false }) { Text(stringResource(R.string.chiudi)) }
            },
        )
    }
    if (chooseBank && snapshot.enabled) {
        AlertDialog(
            onDismissRequest = { chooseBank = false },
            title = { Text(stringResource(R.string.bank_connection_choose)) },
            text = {
                Column(Modifier.heightIn(max = 320.dp).verticalScroll(rememberScrollState())) {
                    options.forEach { (id, name) ->
                        TextButton(onClick = {
                            chooseBank = false
                            requestChange(BankNotificationConnection(enabled = true, source = id))
                        }) { Text(name) }
                    }
                    TextButton(onClick = {
                        chooseBank = false
                        packageName = ""
                        otherBank = true
                    }) { Text(stringResource(R.string.bank_connection_other)) }
                }
            },
            confirmButton = {
                TextButton(onClick = { chooseBank = false }) { Text(stringResource(R.string.annulla)) }
            },
        )
    }
    if (otherBank && snapshot.enabled) {
        val candidate = BankNotificationConnection(enabled = true, source = packageName.trim())
        AlertDialog(
            onDismissRequest = { otherBank = false },
            title = { Text(stringResource(R.string.bank_connection_other)) },
            text = {
                OutlinedTextField(
                    value = packageName, onValueChange = { packageName = it.take(120) },
                    label = { Text(stringResource(R.string.bank_accounts_source_id)) }, singleLine = true,
                )
            },
            confirmButton = {
                TextButton(enabled = candidate.hasBank, onClick = {
                    otherBank = false
                    requestChange(candidate)
                }) { Text(stringResource(R.string.salva)) }
            },
            dismissButton = {
                TextButton(onClick = { otherBank = false }) { Text(stringResource(R.string.annulla)) }
            },
        )
    }

    permissionCandidate?.let { candidate ->
        AlertDialog(
            onDismissRequest = { permissionCandidate = null },
            title = { Text(stringResource(R.string.bank_connection_allow_title)) },
            text = { Text(stringResource(R.string.bank_connection_allow_message, KnownBankApps.labelForPackage(candidate.source))) },
            confirmButton = {
                TextButton(
                    modifier = Modifier.testTag("bank_connection_allow_reading"),
                    onClick = {
                        permissionCandidate = null
                        onChange(candidate, true)
                    },
                ) { Text(stringResource(R.string.bank_connection_allow_action)) }
            },
            dismissButton = {
                TextButton(
                    onClick = { permissionCandidate = null },
                    modifier = Modifier.testTag("bank_connection_cancel_reading"),
                ) { Text(stringResource(R.string.annulla)) }
            },
        )
    }
}
