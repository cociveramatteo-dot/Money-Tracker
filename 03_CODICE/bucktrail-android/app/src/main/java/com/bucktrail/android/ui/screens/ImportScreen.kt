package com.bucktrail.android.ui.screens

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.R
import com.bucktrail.android.data.importer.ImportApplyResult
import com.bucktrail.android.domain.importer.ImportAccountMappingTarget
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportFormat
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportPlan
import com.bucktrail.android.ui.ImportFailure
import com.bucktrail.android.ui.ImportFlowModel
import com.bucktrail.android.ui.ImportFlowPhase
import com.bucktrail.android.ui.ImportFlowState
import com.bucktrail.android.ui.ImportStrings
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.DialogStatusBarEffect
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Fonts
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import java.util.UUID

// MARK: - Impostazioni › Dati: Sezione «Importazione dati» (§6.1, §6.3, parità ImportDataSection.swift)

@Composable
fun ImportDataSection(
    model: ImportFlowModel,
    refreshKey: Any? = null,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val openDocument = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri != null) model.loadFromUri(context, uri)
    }

    LaunchedEffect(refreshKey) {
        model.refresh()
    }

    ImportDataSectionContent(
        state = state,
        strings = model.strings,
        onPickFile = { openDocument.launch(arrayOf("*/*")) },
        onPrepareUndo = { scope.launch { model.prepareUndo() } },
        onCancelUndo = { model.cancelUndo() },
        onConfirmUndo = { scope.launch { model.confirmUndo() } },
        onDismissBanner = { model.dismissBanner() },
        onCancelPreview = { model.cancel() },
        onSetMode = { model.setMode(it) },
        onSetDuplicates = { model.setImportPossibleDuplicates(it) },
        onSetAccountTarget = { id, target -> model.setAccountTarget(target, id) },
        onSetFallbackAccount = { model.setFallbackAccount(it) },
        onApply = { scope.launch { model.apply() } },
    )
}

@Composable
internal fun ImportDataSectionContent(
    state: ImportFlowState,
    strings: ImportStrings,
    onPickFile: () -> Unit,
    onPrepareUndo: () -> Unit,
    onCancelUndo: () -> Unit,
    onConfirmUndo: () -> Unit,
    onDismissBanner: () -> Unit,
    onCancelPreview: () -> Unit,
    onSetMode: (ImportMode) -> Unit,
    onSetDuplicates: (Boolean) -> Unit,
    onSetAccountTarget: (UUID, ImportAccountMappingTarget) -> Unit,
    onSetFallbackAccount: (UUID) -> Unit,
    onApply: () -> Unit,
    bannerDurationMillis: Long = 8_000L,
) {
    val c = Bt.colors
    var isBannerDismissalDeferred by remember { mutableStateOf(false) }
    val latestUndoOpen by rememberUpdatedState(state.undoPreview != null)

    // S-71d1 fix #1: se allo scadere degli 8 s il dialogo Annulla è aperto e l'utente sceglie «Indietro»,
    // la chiusura del banner viene rimandata alla chiusura del dialogo.
    LaunchedEffect(state.undoPreview != null) {
        if (state.undoPreview == null && isBannerDismissalDeferred) {
            isBannerDismissalDeferred = false
            onDismissBanner()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = Dim.l.dp),
        verticalArrangement = Arrangement.spacedBy(Dim.l.dp),
    ) {
        SectionLabel(stringResource(R.string.import_section_title))
        Text(
            text = stringResource(R.string.import_section_desc),
            style = Typo.secondary,
            color = c.smoke,
        )

        val pickEnabled = state.unavailableReason == null && !state.isBusy
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Dim.buttonHeight.dp)
                .clip(RoundedCornerShape(Dim.buttonRadius.dp))
                .background(c.fog)
                .alpha(if (state.unavailableReason != null) 0.5f else 1f)
                .clickable(enabled = pickEnabled, role = Role.Button, onClick = onPickFile)
                .testTag("settings_importData"),
            contentAlignment = Alignment.Center,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
                modifier = Modifier.padding(horizontal = Dim.l.dp, vertical = Dim.m.dp),
            ) {
                Icon(
                    imageVector = SfIcons.forName("square.and.arrow.down"),
                    contentDescription = null,
                    tint = c.ink,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    text = stringResource(R.string.import_btn_pick),
                    style = Typo.rowName,
                    color = c.ink,
                )
            }
        }

        state.unavailableReason?.let { reason ->
            ImportInfoBox(
                text = reason,
                iconName = "lock.fill",
                modifier = Modifier.testTag("import_unavailableReason"),
            )
        }

        val bannerResult = state.bannerResult
        val activeJournal = state.activeJournal
        if (bannerResult != null) {
            ImportResultBanner(
                result = bannerResult,
                strings = strings,
                isBusy = state.isBusy,
                onUndo = onPrepareUndo,
                onExpired = {
                    if (latestUndoOpen) {
                        isBannerDismissalDeferred = true
                    } else {
                        onDismissBanner()
                    }
                },
                durationMillis = bannerDurationMillis,
            )
        } else if (activeJournal != null) {
            val shortDate = remember(activeJournal.appliedAt) {
                DateTimeFormatter.ofPattern("dd/MM", Locale.getDefault())
                    .format(activeJournal.appliedAt.atZone(ZoneId.systemDefault()))
            }
            val undoEnabled = !state.isBusy && state.unavailableReason == null
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Dim.touchTarget.dp)
                    .clickable(enabled = undoEnabled, role = Role.Button, onClick = onPrepareUndo)
                    .testTag("settings_undoImport"),
                contentAlignment = Alignment.CenterStart,
            ) {
                Text(
                    text = stringResource(R.string.import_undo_last_row, shortDate),
                    style = Typo.formOption.copy(textDecoration = TextDecoration.Underline),
                    color = if (undoEnabled) c.ink else c.smoke,
                )
            }
        }

        if (state.phase == ImportFlowPhase.Undoing) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
                modifier = Modifier.semantics(mergeDescendants = true) {},
            ) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    strokeWidth = 2.dp,
                    color = c.ink,
                )
                Text(
                    text = stringResource(R.string.import_undoing),
                    style = Typo.secondary,
                    color = c.smoke,
                )
            }
        }

        state.sectionMessage?.let { msg ->
            Text(
                text = msg,
                style = Typo.secondary,
                color = c.positive,
                modifier = Modifier.testTag("import_sectionMessage"),
            )
        }

        state.sectionFailure?.let { failure ->
            Text(
                text = failure.message,
                style = Typo.secondary,
                color = c.negative,
                modifier = Modifier.testTag("import_sectionFailure"),
            )
        }
    }

    if (state.isPreviewPresented) {
        ImportPreviewSheet(
            state = state,
            strings = strings,
            onCancel = onCancelPreview,
            onSetMode = onSetMode,
            onSetDuplicates = onSetDuplicates,
            onSetAccountTarget = onSetAccountTarget,
            onSetFallbackAccount = onSetFallbackAccount,
            onApply = onApply,
        )
    }

    state.undoPreview?.let { preview ->
        val message = remember(preview) {
            ImportFlowModel.undoConfirmationMessage(preview, strings)
        }
        AlertDialog(
            onDismissRequest = onCancelUndo,
            containerColor = c.surface,
            title = {
                Text(
                    text = stringResource(R.string.import_undo_dialog_title),
                    style = Typo.sectionTitle,
                    color = c.ink,
                )
            },
            text = {
                Text(
                    text = message,
                    style = Typo.formOption,
                    color = c.ink,
                    modifier = Modifier.testTag("import_undoConfirmMessage"),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = onConfirmUndo,
                    modifier = Modifier.testTag("import_undoConfirmAction"),
                ) {
                    Text(
                        text = stringResource(R.string.import_undo_dialog_confirm),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.danger,
                    )
                }
            },
            dismissButton = {
                TextButton(
                    onClick = onCancelUndo,
                    modifier = Modifier.testTag("import_undoConfirmCancel"),
                ) {
                    Text(
                        text = stringResource(R.string.import_back),
                        style = Typo.rowName,
                        color = c.ink,
                    )
                }
            },
        )
    }
}

@Composable
private fun ImportResultBanner(
    result: ImportApplyResult,
    strings: ImportStrings,
    isBusy: Boolean,
    onUndo: () -> Unit,
    onExpired: () -> Unit,
    durationMillis: Long,
) {
    val c = Bt.colors
    val latestOnExpired by rememberUpdatedState(onExpired)
    LaunchedEffect(result.journal?.id, result.backupFileName) {
        delay(durationMillis)
        latestOnExpired()
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Dim.cardRadius.dp))
            .background(c.accentSoft)
            .padding(Dim.m.dp)
            .testTag("import_banner"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        Icon(
            imageVector = SfIcons.forName("checkmark.circle.fill"),
            contentDescription = null,
            tint = c.positive,
            modifier = Modifier.size(20.dp),
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = ImportFlowModel.bannerText(result, strings),
                style = Typo.rowName,
                color = c.ink,
                modifier = Modifier.testTag("import_bannerText"),
            )
            // S-71s2: dati salvati ma diario non scritto → l'utente deve sapere che non potrà annullare.
            if (result.journal == null && result.counts.hasAnyChanges) {
                Text(
                    text = stringResource(R.string.import_banner_no_undo),
                    style = Typo.caption,
                    color = c.ink,
                    modifier = Modifier.testTag("import_bannerNoUndo"),
                )
            }
        }
        if (result.journal != null) {
            Box(
                modifier = Modifier
                    .heightIn(min = Dim.touchTarget.dp)
                    .clickable(enabled = !isBusy, role = Role.Button, onClick = onUndo)
                    .padding(horizontal = Dim.xs.dp)
                    .testTag("import_bannerUndo"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = stringResource(R.string.annulla),
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = if (isBusy) c.smoke else c.accent,
                )
            }
        }
    }
}

@Composable
private fun ImportInfoBox(
    text: String,
    iconName: String,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Dim.m.dp))
            .background(c.fog.copy(alpha = 0.5f))
            .padding(Dim.m.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
    ) {
        Icon(
            imageVector = SfIcons.forName(iconName),
            contentDescription = null,
            tint = c.smoke,
            modifier = Modifier
                .size(14.dp)
                .padding(top = 2.dp),
        )
        Text(
            text = text,
            style = Typo.caption,
            color = c.smoke,
            modifier = Modifier.weight(1f),
        )
    }
}

// MARK: - Foglio a tutta altezza di anteprima / lettura / errore (§6.2–6.3, parità ImportPreviewSheet.swift)

@Composable
fun ImportPreviewSheet(
    state: ImportFlowState,
    strings: ImportStrings,
    onCancel: () -> Unit,
    onSetMode: (ImportMode) -> Unit,
    onSetDuplicates: (Boolean) -> Unit,
    onSetAccountTarget: (UUID, ImportAccountMappingTarget) -> Unit,
    onSetFallbackAccount: (UUID) -> Unit,
    onApply: () -> Unit,
) {
    Dialog(
        onDismissRequest = { if (!state.isBusy) onCancel() },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnBackPress = !state.isBusy,
            dismissOnClickOutside = false,
        ),
    ) {
        DialogStatusBarEffect()
        ImportPreviewSheetSurface(
            state = state,
            strings = strings,
            onCancel = onCancel,
            onSetMode = onSetMode,
            onSetDuplicates = onSetDuplicates,
            onSetAccountTarget = onSetAccountTarget,
            onSetFallbackAccount = onSetFallbackAccount,
            onApply = onApply,
        )
    }
}

/** Superficie interna del foglio (esposta separatamente per test Compose light/dark/font grande). */
@Composable
internal fun ImportPreviewSheetSurface(
    state: ImportFlowState,
    strings: ImportStrings,
    onCancel: () -> Unit,
    onSetMode: (ImportMode) -> Unit,
    onSetDuplicates: (Boolean) -> Unit,
    onSetAccountTarget: (UUID, ImportAccountMappingTarget) -> Unit,
    onSetFallbackAccount: (UUID) -> Unit,
    onApply: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    var showReplaceConfirm by remember { mutableStateOf(false) }

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(c.paper)
            .systemBarsPadding()
            .imePadding()
            .wrapContentWidth(Alignment.CenterHorizontally)
            .widthIn(max = 640.dp)
            .fillMaxSize(),
    ) {
        Column(Modifier.fillMaxSize()) {
            // Barra superiore inline: titolo centrato + pulsante «Annulla»
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 56.dp)
                    .padding(horizontal = Dim.screenMargin.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.widthIn(min = 72.dp))
                Text(
                    text = stringResource(R.string.import_sheet_title),
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = c.ink,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    modifier = Modifier
                        .weight(1f)
                        .padding(horizontal = 4.dp)
                        .semantics { heading() },
                )
                Box(Modifier.widthIn(min = 72.dp), contentAlignment = Alignment.CenterEnd) {
                    BarAction(
                        text = stringResource(R.string.annulla),
                        onClick = onCancel,
                        enabled = !state.isBusy,
                        modifier = Modifier.testTag("import_cancel"),
                    )
                }
            }

            // Corpo scorrevole
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Dim.screenMargin.dp, vertical = Dim.l.dp),
                verticalArrangement = Arrangement.spacedBy(Dim.xl.dp),
            ) {
                when (val phase = state.phase) {
                    ImportFlowPhase.Idle, ImportFlowPhase.Reading -> ImportReadingView()
                    is ImportFlowPhase.Failed -> ImportFailureView(failure = phase.failure, onClose = onCancel)
                    ImportFlowPhase.Preview, ImportFlowPhase.Applying, ImportFlowPhase.Undoing -> {
                        val file = state.file
                        val plan = state.plan
                        if (file != null && plan != null) {
                            ImportPreviewContent(
                                state = state,
                                file = file,
                                plan = plan,
                                strings = strings,
                                onSetMode = onSetMode,
                                onSetDuplicates = onSetDuplicates,
                                onSetAccountTarget = onSetAccountTarget,
                                onSetFallbackAccount = onSetFallbackAccount,
                            )
                        }
                    }
                }
            }

            // Pulsante CTA fisso in basso
            if ((state.phase == ImportFlowPhase.Preview || state.phase == ImportFlowPhase.Applying) && state.plan != null) {
                ImportApplyFooter(
                    state = state,
                    plan = state.plan,
                    onClick = {
                        if (state.plan.mode == ImportMode.REPLACE) {
                            showReplaceConfirm = true
                        } else {
                            onApply()
                        }
                    },
                )
            }
        }

        // Velo bloccante durante l'applicazione atomica
        if (state.phase == ImportFlowPhase.Applying) {
            ImportApplyingOverlay()
        }
    }

    if (showReplaceConfirm && state.plan != null) {
        val plan = state.plan
        val confirmMessage = remember(plan) {
            ImportFlowModel.replaceConfirmationMessage(plan, strings)
        }
        AlertDialog(
            onDismissRequest = { showReplaceConfirm = false },
            containerColor = c.surface,
            title = {
                Text(
                    text = stringResource(R.string.import_replace_dialog_title),
                    style = Typo.sectionTitle,
                    color = c.ink,
                )
            },
            text = {
                Text(
                    text = confirmMessage,
                    style = Typo.formOption,
                    color = c.ink,
                    modifier = Modifier.testTag("import_replaceConfirmMessage"),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        showReplaceConfirm = false
                        onApply()
                    },
                    modifier = Modifier.testTag("import_replaceConfirmAction"),
                ) {
                    Text(
                        text = stringResource(R.string.import_mode_replace),
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.danger,
                    )
                }
            },
            dismissButton = {
                TextButton(
                    onClick = { showReplaceConfirm = false },
                    modifier = Modifier.testTag("import_replaceConfirmCancel"),
                ) {
                    Text(
                        text = stringResource(R.string.import_back),
                        style = Typo.rowName,
                        color = c.ink,
                    )
                }
            },
        )
    }
}

// MARK: - Stati del foglio

@Composable
private fun ImportReadingView() {
    val c = Bt.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = Dim.xxl.dp)
            .semantics(mergeDescendants = true) {}
            .testTag("import_reading"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        CircularProgressIndicator(color = c.ink, strokeWidth = 2.5.dp)
        Text(
            text = stringResource(R.string.import_reading),
            style = Typo.formOption,
            color = c.smoke,
        )
    }
}

@Composable
private fun ImportApplyingOverlay() {
    val c = Bt.colors
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(c.paper.copy(alpha = 0.85f))
            .clickable(enabled = true, onClick = {})
            .semantics(mergeDescendants = true) {}
            .testTag("import_applying"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Dim.m.dp),
            modifier = Modifier.padding(Dim.xl.dp),
        ) {
            CircularProgressIndicator(color = c.ink, strokeWidth = 2.5.dp)
            Text(
                text = stringResource(R.string.import_applying),
                style = Typo.primaryButton,
                color = c.ink,
                textAlign = TextAlign.Center,
            )
            Text(
                text = stringResource(R.string.import_dont_close),
                style = Typo.secondary,
                color = c.smoke,
                textAlign = TextAlign.Center,
            )
        }
    }
}

// MARK: - Contenuto Anteprima (§6.2)

@Composable
private fun ImportPreviewContent(
    state: ImportFlowState,
    file: ImportFile,
    plan: ImportPlan,
    strings: ImportStrings,
    onSetMode: (ImportMode) -> Unit,
    onSetDuplicates: (Boolean) -> Unit,
    onSetAccountTarget: (UUID, ImportAccountMappingTarget) -> Unit,
    onSetFallbackAccount: (UUID) -> Unit,
) {
    ImportHeader(fileName = state.fileName, file = file)

    if (plan.warnings.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
            plan.warnings.forEach { warning ->
                ImportWarningBox(text = ImportFlowModel.warningText(warning, strings))
            }
        }
    }

    if (!state.isAppEmpty) {
        ImportModePicker(
            selectedMode = state.options.mode,
            canChooseReplace = state.canChooseReplace,
            isPlanning = state.isPlanning,
            onSetMode = onSetMode,
        )
    }

    val incoming = listOf(
        ImportCountItem(stringResource(R.string.movimenti), plan.transactionsToCreate.size + plan.transactionsToUpdate.size),
        ImportCountItem(stringResource(R.string.conti), plan.accountsToCreate.size + plan.accountsToUpdate.size),
        ImportCountItem(stringResource(R.string.categorie), plan.categoriesToCreate.size + plan.categoriesToUpdate.size),
        ImportCountItem(stringResource(R.string.budget), plan.budgetsToCreate.size + plan.budgetsToUpdate.size),
        ImportCountItem(stringResource(R.string.obiettivi), plan.goalsToCreate.size + plan.goalsToUpdate.size),
        ImportCountItem(stringResource(R.string.ricorrenze), plan.recurringRulesToCreate.size + plan.recurringRulesToUpdate.size),
        ImportCountItem(stringResource(R.string.import_count_splits), plan.splitsToCreate.size + plan.splitsToUpdate.size),
        ImportCountItem(stringResource(R.string.import_count_split_payments), plan.splitPaymentsToCreate.size),
    )
    ImportCountsSection(
        title = stringResource(R.string.import_incoming),
        items = incoming,
        tagPrefix = "import_incoming",
    )

    ImportSkippedSection(
        plan = plan,
        importPossibleDuplicates = state.options.importPossibleDuplicates,
        isPlanning = state.isPlanning,
        onSetDuplicates = onSetDuplicates,
    )

    if (plan.mode == ImportMode.ADD && !state.isAppEmpty) {
        ImportAccountChoices(
            appSnapshot = state.appSnapshot,
            file = file,
            plan = plan,
            isPlanning = state.isPlanning,
            onSetAccountTarget = onSetAccountTarget,
            onSetFallbackAccount = onSetFallbackAccount,
        )
    }

    if (plan.mode == ImportMode.REPLACE && plan.totalToDelete > 0) {
        ImportDeletionSection(plan = plan, app = state.appSnapshot)
    }
}

@Composable
private fun ImportHeader(fileName: String, file: ImportFile) {
    val c = Bt.colors
    val formatText = when (file.format) {
        ImportFormat.BACKUP_V2 -> stringResource(R.string.import_format_v2)
        ImportFormat.LEGACY_V1 -> stringResource(R.string.import_format_v1)
        ImportFormat.CSV -> stringResource(R.string.import_format_csv)
    }
    val subtitle = remember(formatText, file.exportedAt) {
        val exported = file.exportedAt ?: return@remember formatText
        val dateText = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT)
            .withLocale(Locale.getDefault())
            .format(exported.atZone(ZoneId.systemDefault()))
        "$formatText · $dateText"
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(Dim.xs.dp),
        modifier = Modifier
            .semantics(mergeDescendants = true) {}
            .testTag("import_header"),
    ) {
        Text(
            text = fileName,
            style = Typo.primaryButton,
            color = c.ink,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = subtitle,
            style = Typo.secondary,
            color = c.smoke,
        )
    }
}

@Composable
private fun ImportModePicker(
    selectedMode: ImportMode,
    canChooseReplace: Boolean,
    isPlanning: Boolean,
    onSetMode: (ImportMode) -> Unit,
) {
    val c = Bt.colors
    Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
        SectionLabel(stringResource(R.string.import_what_to_do))
        ImportModeRow(
            title = stringResource(R.string.import_mode_add),
            subtitle = null,
            isSelected = selectedMode == ImportMode.ADD,
            isEnabled = !isPlanning,
            onClick = { onSetMode(ImportMode.ADD) },
            modifier = Modifier.testTag("import_mode_add"),
        )
        ImportModeRow(
            title = stringResource(R.string.import_mode_replace),
            subtitle = stringResource(R.string.import_mode_replace_sub),
            isSelected = selectedMode == ImportMode.REPLACE,
            isEnabled = canChooseReplace && !isPlanning,
            onClick = { onSetMode(ImportMode.REPLACE) },
            modifier = Modifier.testTag("import_mode_replace"),
        )
        if (!canChooseReplace) {
            Text(
                text = stringResource(R.string.import_err_csv_only_add),
                style = Typo.caption,
                color = c.smoke,
            )
        }
    }
}

@Composable
private fun ImportModeRow(
    title: String,
    subtitle: String?,
    isSelected: Boolean,
    isEnabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(Dim.cardRadius.dp)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(c.surface)
            .border(1.dp, if (isSelected) c.accent else c.divider, shape)
            .alpha(if (isEnabled) 1f else 0.5f)
            .clickable(enabled = isEnabled, role = Role.RadioButton, onClick = onClick)
            .padding(Dim.m.dp)
            .semantics(mergeDescendants = true) { selected = isSelected },
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        Icon(
            imageVector = SfIcons.forName(if (isSelected) "largecircle.fill.circle" else "circle"),
            contentDescription = null,
            tint = if (isSelected) c.accent else c.smoke,
            modifier = Modifier.size(22.dp),
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                text = title,
                style = Typo.rowName,
                color = c.ink,
            )
            if (subtitle != null) {
                Text(
                    text = subtitle,
                    style = Typo.caption,
                    color = c.smoke,
                )
            }
        }
    }
}

private data class ImportCountItem(val label: String, val value: Int)

/** Riga etichetta → valore; con font grande (`fontScale >= 1.5f`, AX-XL) impila in colonna per non troncare mai i numeri. */
@Composable
internal fun ImportCountRow(
    label: String,
    value: Int,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val formatted = remember(value) { NumberFormat.getIntegerInstance(Locale.getDefault()).format(value) }
    if (largeFont) {
        Column(
            modifier = modifier
                .fillMaxWidth()
                .semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(text = label, style = Typo.formOption, color = c.ink)
            Text(text = formatted, style = Typo.rowAmount, color = c.ink)
        }
    } else {
        Row(
            modifier = modifier
                .fillMaxWidth()
                .semantics(mergeDescendants = true) {},
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
        ) {
            Text(text = label, style = Typo.formOption, color = c.ink, modifier = Modifier.weight(1f))
            Text(text = formatted, style = Typo.rowAmount, color = c.ink, maxLines = 1)
        }
    }
}

@Composable
private fun ImportCountsSection(
    title: String,
    items: List<ImportCountItem>,
    tagPrefix: String,
) {
    val c = Bt.colors
    val visible = items.filter { it.value > 0 }
    Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
        SectionLabel(title)
        if (visible.isEmpty()) {
            Text(
                text = stringResource(R.string.import_no_new_data),
                style = Typo.formOption,
                color = c.smoke,
            )
        } else {
            visible.forEachIndexed { index, item ->
                ImportCountRow(
                    label = item.label,
                    value = item.value,
                    modifier = Modifier.testTag("${tagPrefix}_$index"),
                )
            }
        }
    }
}

@Composable
private fun ImportSkippedSection(
    plan: ImportPlan,
    importPossibleDuplicates: Boolean,
    isPlanning: Boolean,
    onSetDuplicates: (Boolean) -> Unit,
) {
    val c = Bt.colors
    val present = plan.alreadyPresent.total
    val duplicates = plan.possibleDuplicates.total
    val invalid = plan.invalidRows.size
    if (present + duplicates + invalid == 0 && !importPossibleDuplicates) return

    var showInvalidDetails by remember { mutableStateOf(false) }

    Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
        SectionLabel(stringResource(R.string.import_skipped))
        if (present > 0) {
            ImportCountRow(
                label = stringResource(R.string.import_already_present),
                value = present,
                modifier = Modifier.testTag("import_alreadyPresent"),
            )
        }
        if (duplicates > 0 || importPossibleDuplicates) {
            ImportCountRow(
                label = stringResource(R.string.import_possible_duplicates),
                value = duplicates,
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Dim.touchTarget.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
            ) {
                Text(
                    text = stringResource(R.string.import_toggle_duplicates),
                    style = Typo.formOption,
                    color = c.ink,
                    modifier = Modifier.weight(1f),
                )
                FormSwitch(
                    checked = importPossibleDuplicates,
                    onChange = onSetDuplicates,
                    description = stringResource(R.string.import_toggle_duplicates),
                    modifier = Modifier.testTag("import_toggleDuplicates"),
                    enabled = !isPlanning,
                )
            }
        }
        if (invalid > 0) {
            ImportCountRow(
                label = stringResource(R.string.import_invalid_rows),
                value = invalid,
            )
            ImportDisclosure(
                title = stringResource(R.string.import_details),
                expanded = showInvalidDetails,
                onToggle = { showInvalidDetails = !showInvalidDetails },
            ) {
                SelectionContainer {
                    Column(verticalArrangement = Arrangement.spacedBy(Dim.xs.dp)) {
                        plan.invalidRows.take(100).forEach { row ->
                            Text(
                                text = "${stringResource(invalidEntityLabelRes(row.entity))} #${row.index + 1} · " +
                                    stringResource(invalidReasonLabelRes(row.reason)),
                                style = Typo.caption,
                                color = c.smoke,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ImportWarningBox(text: String) {
    val c = Bt.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Dim.m.dp))
            .background(c.plannedSoft)
            .padding(Dim.m.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
    ) {
        Icon(
            imageVector = SfIcons.forName("exclamationmark.triangle.fill"),
            contentDescription = null,
            tint = c.planned,
            modifier = Modifier
                .size(15.dp)
                .padding(top = 1.dp),
        )
        Text(
            text = text,
            style = Typo.secondary,
            color = c.plannedText,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun ImportAccountChoices(
    appSnapshot: ImportAppSnapshot?,
    file: ImportFile,
    plan: ImportPlan,
    isPlanning: Boolean,
    onSetAccountTarget: (UUID, ImportAccountMappingTarget) -> Unit,
    onSetFallbackAccount: (UUID) -> Unit,
) {
    val c = Bt.colors
    val appAccounts = remember(appSnapshot) {
        (appSnapshot?.accounts ?: emptyList()).filter { !it.isArchived }
    }
    val fallbackId = plan.fallbackAccountId
    val needsFallback = fallbackId != null && file.transactions.any { it.accountId == null }
    if (plan.accountMappings.isEmpty() && !needsFallback) return

    val createNewLabel = stringResource(R.string.import_create_new_account)

    Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
        SectionLabel(stringResource(R.string.conti))

        plan.accountMappings.forEach { mapping ->
            val currentLabel = if (mapping.createsNewAccount) {
                createNewLabel
            } else {
                appAccounts.firstOrNull { it.id == mapping.targetAccountId }?.name ?: createNewLabel
            }
            var expanded by remember(mapping.fileAccountId) { mutableStateOf(false) }
            ImportPickerRow(
                label = mapping.fileAccountName,
                selectedLabel = currentLabel,
                enabled = !isPlanning,
                expanded = expanded,
                onExpand = { expanded = true },
                onDismiss = { expanded = false },
            ) {
                appAccounts.forEach { acc ->
                    DropdownMenuItem(
                        text = { Text(acc.name + if (!mapping.createsNewAccount && mapping.targetAccountId == acc.id) "  ✓" else "", color = c.ink) },
                        onClick = {
                            expanded = false
                            onSetAccountTarget(mapping.fileAccountId, ImportAccountMappingTarget.Existing(acc.id))
                        },
                    )
                }
                DropdownMenuItem(
                    text = { Text(createNewLabel + if (mapping.createsNewAccount) "  ✓" else "", color = c.ink) },
                    onClick = {
                        expanded = false
                        onSetAccountTarget(mapping.fileAccountId, ImportAccountMappingTarget.CreateNew)
                    },
                )
            }
        }

        if (needsFallback) {
            val choices = remember(appAccounts, plan.accountsToCreate) {
                val existingIds = appAccounts.map { it.id }.toSet()
                appAccounts + plan.accountsToCreate.filter { it.id !in existingIds }
            }
            val currentName = choices.firstOrNull { it.id == fallbackId }?.name.orEmpty()
            var expanded by remember { mutableStateOf(false) }
            ImportPickerRow(
                label = stringResource(R.string.import_no_account_tx),
                selectedLabel = currentName,
                enabled = !isPlanning,
                expanded = expanded,
                onExpand = { expanded = true },
                onDismiss = { expanded = false },
            ) {
                choices.forEach { acc ->
                    DropdownMenuItem(
                        text = { Text(acc.name + if (acc.id == fallbackId) "  ✓" else "", color = c.ink) },
                        onClick = {
                            expanded = false
                            onSetFallbackAccount(acc.id)
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun ImportPickerRow(
    label: String,
    selectedLabel: String,
    enabled: Boolean,
    expanded: Boolean,
    onExpand: () -> Unit,
    onDismiss: () -> Unit,
    menuContent: @Composable () -> Unit,
) {
    val c = Bt.colors
    val largeFont = LocalDensity.current.fontScale >= 1.5f

    val trigger: @Composable () -> Unit = {
        Box {
            Row(
                modifier = Modifier
                    .heightIn(min = Dim.touchTarget.dp)
                    .clickable(enabled = enabled, role = Role.Button, onClick = onExpand)
                    .padding(vertical = Dim.xs.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    text = selectedLabel,
                    style = Typo.formOption,
                    color = if (enabled) c.ink else c.smoke,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Icon(
                    imageVector = SfIcons.forName("chevron.up.chevron.down"),
                    contentDescription = null,
                    tint = c.smoke,
                    modifier = Modifier.size(14.dp),
                )
            }
            DropdownMenu(expanded = expanded, onDismissRequest = onDismiss, containerColor = c.surface) {
                menuContent()
            }
        }
    }

    if (largeFont) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(text = label, style = Typo.formOption, color = c.ink)
            trigger()
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
        ) {
            Text(text = label, style = Typo.formOption, color = c.ink, modifier = Modifier.weight(1f))
            trigger()
        }
    }
}

@Composable
private fun ImportDeletionSection(
    plan: ImportPlan,
    app: ImportAppSnapshot?,
) {
    val c = Bt.colors
    var expanded by remember { mutableStateOf(false) }

    val deletedLines = remember(plan.transactionsToDelete, app) {
        if (app == null) emptyList()
        else {
            val ids = plan.transactionsToDelete.toSet()
            val fmt = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(Locale.getDefault())
            val zone = ZoneId.systemDefault()
            app.transactions
                .filter { it.id in ids }
                .sortedByDescending { it.date }
                .take(50)
                .map { "${fmt.format(it.date.atZone(zone))} · ${it.name}" }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Dim.cardRadius.dp))
            .background(c.dangerSoft)
            .padding(Dim.m.dp)
            .testTag("import_deletions"),
        verticalArrangement = Arrangement.spacedBy(Dim.s.dp),
    ) {
        SectionLabel(stringResource(R.string.import_will_delete))
        if (plan.transactionsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.movimenti), plan.transactionsToDelete.size)
        }
        if (plan.accountsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.conti), plan.accountsToDelete.size)
        }
        if (plan.categoriesToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.categorie), plan.categoriesToDelete.size)
        }
        if (plan.budgetsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.budget), plan.budgetsToDelete.size)
        }
        if (plan.goalsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.obiettivi), plan.goalsToDelete.size)
        }
        if (plan.recurringRulesToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.ricorrenze), plan.recurringRulesToDelete.size)
        }
        if (plan.splitsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.import_count_splits), plan.splitsToDelete.size)
        }
        if (plan.splitPaymentsToDelete.isNotEmpty()) {
            ImportCountRow(stringResource(R.string.import_count_split_payments), plan.splitPaymentsToDelete.size)
        }
        if (deletedLines.isNotEmpty()) {
            ImportDisclosure(
                title = stringResource(R.string.import_view_deletions),
                expanded = expanded,
                onToggle = { expanded = !expanded },
                modifier = Modifier.testTag("import_viewDeletions"),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(Dim.xs.dp)) {
                    deletedLines.forEach { line ->
                        Text(text = line, style = Typo.caption, color = c.smoke)
                    }
                    if (plan.transactionsToDelete.size > deletedLines.size) {
                        val extra = NumberFormat.getIntegerInstance(Locale.getDefault())
                            .format(plan.transactionsToDelete.size - deletedLines.size)
                        Text(text = "+ $extra", style = Typo.caption, color = c.smoke)
                    }
                }
            }
        }
    }
}

@Composable
private fun ImportApplyFooter(
    state: ImportFlowState,
    plan: ImportPlan,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val count = state.transactionsToImportCount
    val title = when {
        !plan.hasAnyChanges -> stringResource(R.string.import_nothing_to_import)
        count > 0 -> pluralStringResource(R.plurals.import_cta_transactions, count, count)
        else -> stringResource(R.string.import_cta_generic)
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(c.paper)
            .padding(horizontal = Dim.screenMargin.dp, vertical = Dim.m.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Dim.buttonHeight.dp)
                .clip(RoundedCornerShape(Dim.buttonRadius.dp))
                .background(c.ink.copy(alpha = if (state.canApply) 1f else 0.3f))
                .clickable(enabled = state.canApply, role = Role.Button, onClick = onClick)
                .padding(horizontal = Dim.l.dp, vertical = Dim.s.dp)
                .testTag("import_apply"),
            contentAlignment = Alignment.Center,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
            ) {
                if (state.isPlanning) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(16.dp),
                        strokeWidth = 2.dp,
                        color = c.paper,
                    )
                }
                Text(
                    text = title,
                    style = Typo.primaryButton,
                    color = c.paper,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

// MARK: - Vista errore + dettagli copiabili (§6.3, parità ImportFailureView)

@Composable
private fun ImportFailureView(
    failure: ImportFailure,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val context = LocalContext.current
    var expanded by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(false) }

    Column(verticalArrangement = Arrangement.spacedBy(Dim.l.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
        ) {
            Icon(
                imageVector = SfIcons.forName("exclamationmark.circle.fill"),
                contentDescription = null,
                tint = c.negative,
                modifier = Modifier
                    .size(20.dp)
                    .padding(top = 1.dp),
            )
            Text(
                text = failure.message,
                style = Typo.rowName,
                color = c.ink,
                modifier = Modifier
                    .weight(1f)
                    .testTag("import_failureMessage"),
            )
        }

        ImportDisclosure(
            title = stringResource(R.string.import_details),
            expanded = expanded,
            onToggle = { expanded = !expanded },
            modifier = Modifier.testTag("import_failureDetails"),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
                SelectionContainer {
                    Text(
                        text = failure.code,
                        style = Typo.caption,
                        color = c.smoke,
                        modifier = Modifier.testTag("import_failureCode"),
                    )
                }
                Box(
                    modifier = Modifier
                        .heightIn(min = Dim.touchTarget.dp)
                        .clickable(role = Role.Button) {
                            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                            cm?.setPrimaryClip(ClipData.newPlainText("import-error", failure.code))
                            copied = true
                        }
                        .testTag("import_copyDetails"),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    Text(
                        text = stringResource(if (copied) R.string.import_copied else R.string.import_copy_details),
                        style = Typo.secondary.copy(fontFamily = Fonts.formMedium),
                        color = c.ink,
                    )
                }
            }
        }

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Dim.buttonHeight.dp)
                .clip(RoundedCornerShape(Dim.buttonRadius.dp))
                .background(c.ink)
                .clickable(role = Role.Button, onClick = onClose)
                .testTag("import_failureClose"),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = stringResource(R.string.chiudi),
                style = Typo.primaryButton,
                color = c.paper,
            )
        }
    }
}

@Composable
private fun ImportDisclosure(
    title: String,
    expanded: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val c = Bt.colors
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Dim.touchTarget.dp)
                .clickable(role = Role.Button, onClick = onToggle),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(text = title, style = Typo.secondary, color = c.ink)
            Icon(
                imageVector = SfIcons.forName(if (expanded) "chevron.down" else "chevron.right"),
                contentDescription = null,
                tint = c.smoke,
                modifier = Modifier.size(14.dp),
            )
        }
        if (expanded) {
            content()
        }
    }
}

// Righe di «Dettagli» dei non validi tradotte (Commissione S-71s giro 2): prima comparivano i codici interni in inglese.

@StringRes
internal fun invalidEntityLabelRes(kind: ImportInvalidRow.EntityKind): Int = when (kind) {
    ImportInvalidRow.EntityKind.ACCOUNT -> R.string.conto
    ImportInvalidRow.EntityKind.CATEGORY -> R.string.categoria
    ImportInvalidRow.EntityKind.TRANSACTION -> R.string.import_entity_transaction
    ImportInvalidRow.EntityKind.RECURRING_RULE -> R.string.ricorrenza
    ImportInvalidRow.EntityKind.BUDGET -> R.string.budget
    ImportInvalidRow.EntityKind.GOAL -> R.string.obiettivo
    ImportInvalidRow.EntityKind.SPLIT -> R.string.import_entity_split
    ImportInvalidRow.EntityKind.SPLIT_PAYMENT -> R.string.import_entity_split_payment
}

@StringRes
internal fun invalidReasonLabelRes(reason: ImportInvalidRow.Reason): Int = when (reason) {
    ImportInvalidRow.Reason.INVALID_ID -> R.string.import_reason_invalid_id
    ImportInvalidRow.Reason.DUPLICATE_ID_IN_FILE -> R.string.import_reason_duplicate_id_in_file
    ImportInvalidRow.Reason.MISSING_NAME -> R.string.import_reason_missing_name
    ImportInvalidRow.Reason.INVALID_AMOUNT -> R.string.import_reason_invalid_amount
    ImportInvalidRow.Reason.INVALID_DATE -> R.string.import_reason_invalid_date
    ImportInvalidRow.Reason.INVALID_TYPE -> R.string.import_reason_invalid_type
    ImportInvalidRow.Reason.INVALID_ACCOUNT_TYPE -> R.string.import_reason_invalid_account_type
    ImportInvalidRow.Reason.INVALID_FREQUENCY -> R.string.import_reason_invalid_frequency
    ImportInvalidRow.Reason.INVALID_MONTH_OR_YEAR -> R.string.import_reason_invalid_month_or_year
    ImportInvalidRow.Reason.INVALID_FIELDS -> R.string.import_reason_invalid_fields
}
