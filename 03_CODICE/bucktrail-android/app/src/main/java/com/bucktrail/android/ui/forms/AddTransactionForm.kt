package com.bucktrail.android.ui.forms

import android.app.DatePickerDialog
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Categories
import com.bucktrail.android.domain.KeywordCategoryClassifier
import com.bucktrail.android.domain.LastUsedCategory
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitEditorDraft
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitMath
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.DialogStatusBarEffect
import com.bucktrail.android.ui.components.PrimaryButton
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.UnderlineSegment
import com.bucktrail.android.ui.splits.SplitEditor
import com.bucktrail.android.ui.splits.localizedEditableAmount
import com.bucktrail.android.ui.splits.splitValidationErrorRes
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideHostOverlay
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
import com.bucktrail.android.ui.guide.GuideTipId
import com.bucktrail.android.ui.guide.GuideTourHost
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.LocalGuideHost
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** Azione sullo split collegato al salvataggio del form movimento (§6.1). */
sealed interface SplitSaveAction {
    data object None : SplitSaveAction
    data class Upsert(val split: SplitEntity) : SplitSaveAction
    data class Remove(val choice: SplitDeletion.ExpenseDeletionChoice) : SplitSaveAction
}

private enum class TransactionFormKind(val raw: String) {
    NORMAL("normal"),
    RECURRING("recurring"),
    SPLIT("split"),
}

/** Aggiungi / modifica movimento (§4.3 + S-80 §6.1), stile form: Inter al posto di SF Pro. */
@Composable
fun AddTransactionForm(
    existing: TransactionEntity?,
    accounts: List<AccountEntity>,
    categories: List<CategoryEntity>,
    history: List<TransactionEntity>,
    splits: List<SplitEntity>,
    splitPayments: List<SplitPaymentEntity>,
    currency: String,
    today: LocalDate,
    zone: ZoneId,
    classify: suspend (String) -> String,
    memoryCategory: suspend (String, String, List<CategoryEntity>) -> CategoryEntity? = { _, _, _ -> null },
    memoryAccount: suspend (String, String, Set<String>) -> String? = { _, _, _ -> null },
    memoryAmountCents: suspend (String, String) -> Long? = { _, _ -> null },
    memoryScope: String? = null,
    onManageCategories: () -> Unit,
    onUnlinkReimbursement: suspend (TransactionEntity) -> Unit,
    onSave: suspend (TransactionEntity, String, SplitSaveAction) -> Boolean,
    onClose: () -> Unit,
    initialSplitSelected: Boolean = false,
    isDemoMode: Boolean = false,
    onSetDemoMode: (Boolean) -> Unit = {},
) {
    val c = Bt.colors
    val context = LocalContext.current
    val res = context.resources
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()
    val active = remember(accounts, history) { sortAccountsByUsage(accounts.filter { !it.isArchived }, history) }
    val originalDate = existing?.let { Instant.ofEpochMilli(it.date).atZone(zone).toLocalDate() }

    val existingSplitEntity = remember(existing?.id, splits) {
        existing?.let { ex -> splits.firstOrNull { it.expenseTransactionId.equals(ex.id, ignoreCase = true) } }
    }
    val existingSplitSnapshot = remember(existingSplitEntity) { existingSplitEntity?.toSnapshot() }
    val paymentsForExistingSplit = remember(existingSplitEntity?.id, splitPayments) {
        if (existingSplitEntity == null) emptyList()
        else splitPayments.filter { it.splitId.equals(existingSplitEntity.id, ignoreCase = true) }
    }
    val splitSnapshots = remember(splits) { splits.mapNotNull { it.toSnapshot() } }
    val paymentSnapshotsForExisting = remember(paymentsForExistingSplit) { paymentsForExistingSplit.mapNotNull { it.toSnapshot() } }
    val txSnapshots = remember(history) { history.mapNotNull { it.toSplitTxSnapshot() } }

    val hasReceivedOnExistingSplit = remember(existingSplitSnapshot, paymentSnapshotsForExisting, txSnapshots, currency) {
        if (existingSplitSnapshot == null) false
        else {
            val idx = SplitIndex.build(listOf(existingSplitSnapshot), paymentSnapshotsForExisting, txSnapshots, currency)
            (idx.result(existingSplitSnapshot.id)?.totalReceived?.signum() ?: 0) > 0
        }
    }
    val splitIsLocked = existingSplitEntity != null && (
        hasReceivedOnExistingSplit || paymentsForExistingSplit.any { it.kind == SplitLimits.PAYMENT_KIND_MONEY }
    )

    // Casi 14 & 16: se stiamo modificando un'entrata collegata a un incasso di uno split attivo.
    val linkedReimbursementExpenseName = remember(existing?.id, existing?.type, splitPayments, splits, history) {
        if (existing == null || existing.type != Amounts.TYPE_INCOME) null
        else {
            val linkedPayments = splitPayments.filter {
                it.kind == SplitLimits.PAYMENT_KIND_MONEY && it.transactionId.equals(existing.id, ignoreCase = true)
            }
            if (linkedPayments.isEmpty()) null
            else {
                val splitsById = splits.associateBy { it.id.lowercase() }
                val txById = history.associateBy { it.id.lowercase() }
                linkedPayments.firstNotNullOfOrNull { p ->
                    val s = splitsById[p.splitId.lowercase()] ?: return@firstNotNullOfOrNull null
                    txById[s.expenseTransactionId.lowercase()]?.name
                }
            }
        }
    }
    val isLinkedReimbursement = linkedReimbursementExpenseName != null
    val isExistingRecurring = existing != null && (existing.templateId.isNotEmpty() || existing.recurringFrequency.isNotEmpty())

    val newTxId = rememberSaveable(existing?.id) { existing?.id ?: UUID.randomUUID().toString() }
    var income by rememberSaveable(existing?.id) { mutableStateOf(existing?.type == Amounts.TYPE_INCOME) }
    var amountText by rememberSaveable(existing?.id) { mutableStateOf(existing?.let { Amounts.editableString(Amounts.fromCents(it.amountCents)) }.orEmpty()) }
    var name by rememberSaveable(existing?.id) { mutableStateOf(existing?.name.orEmpty()) }
    var notes by rememberSaveable(existing?.id) { mutableStateOf(existing?.notes.orEmpty()) }
    var accountId by rememberSaveable(existing?.id) { mutableStateOf(existing?.accountId ?: active.firstOrNull()?.id) }
    var dateEpochDay by rememberSaveable(existing?.id) { mutableStateOf((originalDate ?: today).toEpochDay()) }
    var fixed by rememberSaveable(existing?.id) { mutableStateOf(existing?.isFixed ?: false) }
    var done by rememberSaveable(existing?.id) { mutableStateOf(existing?.isDone ?: true) }
    val wasPlannedOnOpen = rememberSaveable(existing?.id) { existing?.isDone == false }
    var chosenCategory by rememberSaveable(existing?.id) { mutableStateOf(existing?.category) }
    var suggested by rememberSaveable(existing?.id) { mutableStateOf<String?>(null) }
    var suggestedFromHistory by rememberSaveable(existing?.id) { mutableStateOf(false) }
    var rememberedCategory by remember(name, income, categories, memoryScope, chosenCategory) {
        mutableStateOf<CategoryEntity?>(null)
    }
    var categoryPicker by rememberSaveable { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var frequency by rememberSaveable(existing?.id) { mutableStateOf(existing?.recurringFrequency.orEmpty()) }
    var frequencyMenu by remember { mutableStateOf(false) }
    var formKind by rememberSaveable(existing?.id, initialSplitSelected) {
        mutableStateOf(
            when {
                existingSplitEntity != null || (existing == null && initialSplitSelected) -> TransactionFormKind.SPLIT
                existing != null && (existing.templateId.isNotEmpty() || existing.recurringFrequency.isNotEmpty()) -> TransactionFormKind.RECURRING
                else -> TransactionFormKind.NORMAL
            },
        )
    }
    var splitDraft by remember(existing?.id) {
        mutableStateOf(
            if (existingSplitSnapshot != null) {
                SplitEditorDraft.load(existingSplitSnapshot) ?: SplitEditorDraft(couldNotLoadExistingParticipants = true)
            } else {
                SplitEditorDraft()
            },
        )
    }
    var showSplitRemovalConfirmation by remember { mutableStateOf(false) }
    val date = LocalDate.ofEpochDay(dateEpochDay)

    // Suggerimento categoria, conto e importo tipico dalla memoria (debounce 280 ms, S-93a)
    var accountManuallyOverridden by remember(existing?.id) { mutableStateOf(false) }
    var accountSuggestedFromMemory by remember(existing?.id) { mutableStateOf(false) }
    var suggestedAmountCents by remember(existing?.id) { mutableStateOf<Long?>(null) }

    LaunchedEffect(name, income, categories, history.size, memoryScope, chosenCategory) {
        if (name.isBlank()) {
            suggested = null
            rememberedCategory = null
            suggestedAmountCents = null
            accountSuggestedFromMemory = false
            return@LaunchedEffect
        }
        delay(280)
        val dir = if (income) "in" else "out"
        if (existing == null) {
            if (!accountManuallyOverridden && active.isNotEmpty()) {
                val activeIds = active.map { it.id }.toSet()
                val recAcc = memoryAccount(name, dir, activeIds)
                if (recAcc != null && active.any { it.id == recAcc }) {
                    accountId = recAcc
                    accountSuggestedFromMemory = true
                }
            }
            if (amountText.isBlank()) {
                suggestedAmountCents = memoryAmountCents(name, dir)?.takeIf { it > 0L }
            } else {
                suggestedAmountCents = null
            }
        }
        if (chosenCategory != null) return@LaunchedEffect
        if (existing == null) {
            val fromMemory = memoryCategory(name, dir, categories)
            if (fromMemory != null) {
                rememberedCategory = null
                suggested = fromMemory.name
                suggestedFromHistory = true
                return@LaunchedEffect
            }
            rememberedCategory = null
        }
        val key = KeywordCategoryClassifier.fold(name.trim().split(" ").first())
        val past = history.filter { it.isDone && !it.isTransfer && it.id != existing?.id && KeywordCategoryClassifier.fold(it.name).contains(key) }
            .map { LastUsedCategory.Movement(it.name, it.category, Instant.ofEpochMilli(it.createdAt), it.isDone, it.isTransfer) }
        val fromHistory = LastUsedCategory.suggest(name.trim(), past, categories.map { it.name }.toSet())
        val result = fromHistory ?: if (name.trim().length > 2) classify(name.trim()) else null
        suggested = result?.takeIf { (fromHistory != null || it != Categories.OTHER) && categories.any { cat -> cat.name == it } }
        suggestedFromHistory = fromHistory != null
    }

    val amount = Amounts.parse(amountText)
    val expenseUuid = remember(newTxId) { runCatching { UUID.fromString(newTxId) }.getOrElse { UUID.randomUUID() } }
    val expenseDateInstant = remember(date, originalDate, existing?.date, zone) {
        if (existing != null && date == originalDate) Instant.ofEpochMilli(existing.date)
        else date.atTime(12, 0).atZone(zone).toInstant()
    }
    val splitEvaluation = remember(
        splitDraft, amount, expenseUuid, expenseDateInstant, done, existing?.templateId, frequency,
        existingSplitSnapshot, paymentSnapshotsForExisting, txSnapshots, currency,
    ) {
        splitDraft.evaluate(
            amount = amount,
            expenseId = expenseUuid,
            expenseDate = expenseDateInstant,
            isDone = done,
            templateId = existing?.templateId.orEmpty(),
            recurringFrequency = frequency,
            existingSplit = existingSplitSnapshot,
            payments = paymentSnapshotsForExisting,
            transactions = txSnapshots,
            currencyCode = currency,
        )
    }
    val recentSplitNames = remember(splitSnapshots) { SplitEditorDraft.recentParticipantNames(splitSnapshots, limit = 8) }

    val baseValid = name.isNotBlank() && Amounts.isValidInput(amount)
    val splitBlocked = formKind == TransactionFormKind.SPLIT && splitEvaluation.validationError != null
    val canSave = baseValid && !splitBlocked && !saving
    val shownCategory = chosenCategory ?: suggested

    fun performSave(removalChoice: SplitDeletion.ExpenseDeletionChoice? = null) {
        val parsedAmount = amount ?: return
        if (!Amounts.isValidInput(parsedAmount) || name.isBlank()) return
        val effectiveKind = if (removalChoice != null) TransactionFormKind.NORMAL else formKind
        if (effectiveKind == TransactionFormKind.SPLIT && splitEvaluation.validationError != null) return
        saving = true
        failed = false
        scope.launch {
            val category = shownCategory ?: Categories.OTHER
            val icon = categories.firstOrNull { it.name == category }?.icon
                ?: if (shownCategory == null) Categories.UNKNOWN_ICON else Categories.iconFor(category)
            val dateMillis = if (existing != null && date == originalDate) existing.date
            else date.atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
            val entity = (existing ?: TransactionEntity(id = newTxId, name = "", amountCents = 0, type = "", date = 0)).copy(
                accountId = accountId,
                name = name.trim(),
                amountCents = Amounts.toCents(parsedAmount),
                type = if (income) Amounts.TYPE_INCOME else Amounts.TYPE_EXPENSE,
                category = category,
                categoryIcon = icon,
                date = dateMillis,
                isDone = done,
                isFixed = fixed,
                notes = notes.trim(),
            )
            val splitAction: SplitSaveAction = when {
                effectiveKind == TransactionFormKind.SPLIT -> {
                    val participants = splitDraft.toParticipantsForSave()
                    val splitEntity = if (existingSplitEntity != null) {
                        SplitEntity.fromParticipants(
                            expenseTransactionId = entity.id,
                            participants = participants,
                            id = existingSplitEntity.id,
                            direction = existingSplitEntity.direction,
                            schemaVersion = existingSplitEntity.schemaVersion,
                            mode = splitDraft.mode,
                            includeMe = splitDraft.includeMe,
                            archivedAt = existingSplitEntity.archivedAt,
                            ruleId = existingSplitEntity.ruleId,
                            createdAt = existingSplitEntity.createdAt,
                        )
                    } else {
                        SplitEntity.fromParticipants(
                            expenseTransactionId = entity.id,
                            participants = participants,
                            id = splitDraft.id.toString(),
                            mode = splitDraft.mode,
                            includeMe = splitDraft.includeMe,
                        )
                    }
                    SplitSaveAction.Upsert(splitEntity)
                }
                existingSplitEntity != null -> SplitSaveAction.Remove(removalChoice ?: SplitDeletion.ExpenseDeletionChoice.KEEP_REIMBURSEMENTS)
                else -> SplitSaveAction.None
            }
            val effectiveFreq = if (effectiveKind == TransactionFormKind.RECURRING && existing == null) frequency else ""
            val ok = onSave(entity, effectiveFreq, splitAction)
            saving = false
            if (ok) onClose() else failed = true
        }
    }

    fun requestSplitRemoval() {
        if (existing == null || existingSplitEntity == null) return
        val txInfos = history.mapNotNull { t ->
            val snap = t.toSplitTxSnapshot() ?: return@mapNotNull null
            SplitDeletion.TxInfo(snap.id, t.name, snap.accountId, snap)
        }
        val plan = SplitDeletion.inspectTransactionDeletion(
            transactionId = expenseUuid,
            splits = splitSnapshots,
            payments = splitPayments.mapNotNull { it.toSnapshot() },
            transactions = txInfos,
            currencyCode = currency,
            personPlaceholder = { res.getString(R.string.split_person_placeholder, it) },
            otherPaymentsLabel = res.getString(R.string.split_other_payments),
        )
        if (plan is SplitDeletion.TransactionDeletionPlan.SplitExpenseWithReimbursements) {
            showSplitRemovalConfirmation = true
        } else {
            formKind = TransactionFormKind.NORMAL
        }
    }

    fun selectKind(kind: TransactionFormKind) {
        if (splitIsLocked && kind != TransactionFormKind.SPLIT) return
        if (kind == TransactionFormKind.SPLIT && income && existingSplitEntity == null) return
        if (kind == TransactionFormKind.SPLIT && isExistingRecurring && existingSplitEntity == null) return
        if (existing != null && kind != TransactionFormKind.SPLIT && (kind == TransactionFormKind.RECURRING) != isExistingRecurring) return
        focusManager.clearFocus()
        formKind = kind
        frequency = if (kind == TransactionFormKind.RECURRING) frequency.ifEmpty { "mensile" } else ""
        if (kind == TransactionFormKind.SPLIT) {
            var next = splitDraft.copy(couldNotLoadExistingParticipants = false)
            if (next.mode == SplitLimits.MODE_EQUAL && next.quotaText.isEmpty() && amount != null && amount.signum() > 0) {
                val q = SplitMath.computeEqualShares(amount, next.participants.size, next.includeMe, currency)
                    .participantShares.firstOrNull()?.let { localizedEditableAmount(it, currency) }.orEmpty()
                next = next.copy(quotaText = q)
            }
            splitDraft = next
        }
    }

    val scrollState = rememberScrollState()
    val guideController = LocalGuideController.current
    com.bucktrail.android.ui.guide.GuideAutoScrollEffect(
        scrollState = scrollState,
        host = GuideTourHost.ADD_TRANSACTION,
        topAnchors = setOf(
            GuideAnchorId.ADD_TX_AMOUNT_FIELD,
            GuideAnchorId.ADD_TX_NAME_AND_AMOUNT_AREA,
        ),
    )

    Dialog(onDismissRequest = { if (!saving) onClose() }, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        DialogStatusBarEffect()
        CompositionLocalProvider(LocalGuideHost provides GuideTourHost.ADD_TRANSACTION) {
        Box(Modifier.fillMaxSize()) {
        Column(
            Modifier
                .fillMaxSize()
                .background(c.paper)
                .systemBarsPadding()
                .imePadding()
                .wrapContentWidth(Alignment.CenterHorizontally)
                .widthIn(max = 640.dp)
                .fillMaxSize(),
        ) {
            // Barra superiore: Annulla · Titolo · Salva (parità iOS / mockup 01-03)
            val titleText = stringResource(if (existing == null) R.string.nuovo_movimento else R.string.split_edit_transaction)
            val largeFont = androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.3f
            if (largeFont) {
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    CancelPill({ if (!saving) onClose() }, Modifier.testTag("btn_cancelAddTransaction"))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.ADD_TX_TOP, "btn_addTxMapHelp")
                        BarAction(
                            stringResource(R.string.split_save),
                            onClick = { performSave() },
                            enabled = canSave,
                            bold = true,
                            pill = false,
                            color = if (canSave) c.accent else c.accent.copy(alpha = 0.4f),
                            modifier = Modifier.testTag("btn_saveTransactionTop"),
                        )
                    }
                }
                Text(
                    titleText,
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = c.ink,
                    maxLines = 2,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 4.dp).semantics { heading() },
                )
            } else {
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.widthIn(min = 76.dp), contentAlignment = Alignment.CenterStart) {
                        CancelPill({ if (!saving) onClose() }, Modifier.testTag("btn_cancelAddTransaction"))
                    }
                    Text(
                        titleText,
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                        textAlign = TextAlign.Center,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f).padding(horizontal = 8.dp).semantics { heading() },
                    )
                    Row(Modifier.widthIn(min = 76.dp), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                        com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.ADD_TX_TOP, "btn_addTxMapHelp")
                        BarAction(
                            stringResource(R.string.split_save),
                            onClick = { performSave() },
                            enabled = canSave,
                            bold = true,
                            pill = false,
                            color = if (canSave) c.accent else c.accent.copy(alpha = 0.4f),
                            modifier = Modifier.testTag("btn_saveTransactionTop"),
                        )
                    }
                }
            }

            Column(
                Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .verticalScroll(scrollState, enabled = !(LocalGuideController.current?.locksUnderlyingScroll ?: false))
                    .padding(horizontal = 20.dp, vertical = 16.dp)
                    .testTag("transaction_form_scroll"),
                verticalArrangement = Arrangement.spacedBy(28.dp),
            ) {
                CompositionLocalProvider(LocalOptionDivider provides true) {
                    UnderlineSegment(
                        options = listOf(stringResource(R.string.uscita), stringResource(R.string.entrata)),
                        selected = if (income) 1 else 0,
                        onSelect = { idx ->
                            val newIncome = idx == 1
                            income = newIncome
                            if (newIncome && formKind == TransactionFormKind.SPLIT && !splitIsLocked) {
                                formKind = TransactionFormKind.NORMAL
                            }
                        },
                        enabled = !splitIsLocked && !isLinkedReimbursement,
                    )

                    // Fascia «Rimborso collegato a «…»» + «Scollega» (casi 14 & 16)
                    if (linkedReimbursementExpenseName != null && existing != null) {
                        val bannerShape = RoundedCornerShape(14.dp)
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(bannerShape)
                                .background(c.accentSoft.copy(alpha = 0.6f))
                                .border(1.dp, c.accent.copy(alpha = 0.3f), bannerShape)
                                .padding(Dim.m.dp)
                                .testTag("split_linked_reimbursement_banner"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
                        ) {
                            Box(
                                Modifier.size(32.dp).clip(RoundedCornerShape(10.dp)).background(c.accentSoft),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(SfIcons.forName("arrow.uturn.down"), null, tint = c.accent, modifier = Modifier.size(16.dp))
                            }
                            Text(
                                stringResource(R.string.split_reimbursement_linked_to, linkedReimbursementExpenseName),
                                style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                                color = c.ink,
                                modifier = Modifier.weight(1f),
                            )
                            Box(
                                Modifier
                                    .heightIn(min = 36.dp)
                                    .clip(CircleShape)
                                    .background(c.surface)
                                    .border(1.dp, c.accent.copy(alpha = 0.4f), CircleShape)
                                    .clickable(role = Role.Button) {
                                        scope.launch { onUnlinkReimbursement(existing) }
                                    }
                                    .padding(horizontal = Dim.m.dp)
                                    .testTag("btn_unlink_reimbursement"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    stringResource(R.string.split_unlink_reimbursement),
                                    style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.accent,
                                    maxLines = 1,
                                )
                            }
                        }
                    }

                    // Importo + Descrizione (ancora combinata per tappa 1.3)
                    Column(
                        modifier = Modifier.guideAnchor(GuideAnchorId.ADD_TX_NAME_AND_AMOUNT_AREA, cornerRadiusDp = 20f, paddingDp = 10f),
                        verticalArrangement = Arrangement.spacedBy(28.dp),
                    ) {
                    // Importo
                    Column(
                        modifier = Modifier.guideAnchor(GuideAnchorId.ADD_TX_AMOUNT_FIELD, cornerRadiusDp = 16f, paddingDp = 6f),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        SectionLabel(stringResource(R.string.importo))
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text((if (income) "+" else "\u2212") + Fmt.currencySymbol(currency), style = Typo.formAmountSymbol, color = c.smoke, modifier = Modifier.heightIn(min = 56.dp))
                            Box(Modifier.weight(1f)) {
                                if (amountText.isEmpty()) Text("0", style = Typo.formAmount, color = c.smoke.copy(alpha = 0.45f))
                                BasicTextField(
                                    amountText, { amountText = it.take(14); if (it.isNotBlank()) suggestedAmountCents = null }, singleLine = true, textStyle = Typo.formAmount.copy(color = c.ink),
                                    cursorBrush = SolidColor(c.accent), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                    modifier = Modifier.fillMaxWidth().testTag("tf_amount"),
                                )
                            }
                        }
                        if (existing == null && amountText.isBlank()) {
                            suggestedAmountCents?.let { recCents ->
                                val recDecimal = Amounts.fromCents(recCents)
                                TextChip(
                                    stringResource(R.string.memory_amount_proposal, Fmt.currency(recDecimal, currency)),
                                    false,
                                    {
                                        amountText = Amounts.editableString(recDecimal)
                                        suggestedAmountCents = null
                                    },
                                    Modifier.testTag("memory_amount_proposal"),
                                )
                            }
                        }
                        FieldLine()
                    }

                    // Descrizione
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        SectionLabel(stringResource(R.string.descrizione))
                        Box {
                            if (name.isEmpty()) Text(stringResource(R.string.es_affitto_netflix_pizza), style = Typo.formDescription, color = c.smoke.copy(alpha = 0.45f))
                            BasicTextField(
                                name, { name = it.take(80) }, singleLine = true, textStyle = Typo.formDescription.copy(color = c.ink),
                                cursorBrush = SolidColor(c.accent), modifier = Modifier.fillMaxWidth().testTag("tf_name"),
                            )
                        }
                        FieldLine()
                    }
                    }

                    // Categoria
                    Column(
                        modifier = Modifier.guideAnchor(GuideAnchorId.ADD_TX_CATEGORY_ROW, cornerRadiusDp = 14f, paddingDp = 6f),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        SectionLabel(stringResource(R.string.categoria))
                        Row(
                            Modifier.fillMaxWidth().heightIn(min = 44.dp).testTag("btn_categoryPicker").clickable(role = Role.Button) { categoryPicker = true },
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(SfIcons.forName(shownCategory?.let { cat -> categories.firstOrNull { it.name == cat }?.icon ?: Categories.iconFor(cat) } ?: "circle.dotted"), null, tint = c.smoke, modifier = Modifier.size(14.dp))
                            Text(shownCategory?.let { categoryLabel(it) } ?: stringResource(R.string.scegli), style = Typo.formOption.copy(fontSize = 17.sp, fontWeight = FontWeight.Medium), color = if (shownCategory == null) c.smoke else c.ink)
                            if (chosenCategory == null && suggested != null) Text(stringResource(if (suggestedFromHistory) R.string.ultima_usata else R.string.suggerita), style = Typo.formOptionSub, color = c.smoke)
                            Box(Modifier.weight(1f))
                            Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(12.dp))
                        }
                        rememberedCategory?.let { proposal ->
                            TextChip(
                                stringResource(R.string.memory_category_proposal, categoryLabel(proposal.name)),
                                false,
                                { chosenCategory = proposal.name },
                                Modifier.testTag("memory_category_proposal"),
                            )
                        }
                        FieldLine()
                        // Tip T05: categoria ricordata
                        GuideInlineTipSlot(
                            id = GuideTipId.T05_CATEGORY,
                            condition = chosenCategory == null && suggested != null,
                            isDemoMode = isDemoMode,
                        )
                    }

                    // Conto
                    if (active.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            SectionLabel(stringResource(R.string.conto))
                            if (accountSuggestedFromMemory) {
                                Text(
                                    stringResource(R.string.memory_account_last_used),
                                    style = Typo.formOptionSub,
                                    color = c.smoke,
                                    modifier = Modifier.testTag("memory_account_suggested_label"),
                                )
                            }
                        }
                        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                            active.forEach { acc ->
                                TextChip(
                                    acc.name,
                                    accountId == acc.id,
                                    {
                                        accountManuallyOverridden = true
                                        accountSuggestedFromMemory = false
                                        accountId = if (accountId == acc.id) null else acc.id
                                    },
                                    Modifier.testTag("accountChip_${acc.name}"),
                                )
                            }
                        }
                    }

                    // Opzioni + Selettore Tipo + SplitEditor
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        SectionLabel(stringResource(R.string.opzioni))
                        OptionRow(
                            stringResource(if (income) R.string.entrata_fissa else R.string.spesa_fissa),
                            stringResource(R.string.appare_in_fissi_del_mese_nella_home),
                            Modifier.guideAnchor(GuideAnchorId.ADD_TX_FIXED_TOGGLE, cornerRadiusDp = 12f, paddingDp = 4f).testTag("toggle_isFixed"),
                        ) {
                            FormSwitch(fixed, { fixed = it; done = if (it) false else date <= today }, stringResource(if (income) R.string.entrata_fissa else R.string.spesa_fissa))
                        }
                        if (shouldShowDoneToggle(fixed, date, today, wasPlannedOnOpen)) OptionRow(stringResource(R.string.gia_effettuato), stringResource(R.string.togli_la_spunta_se_e_pianificata_ma_non), Modifier.testTag("toggle_isDone")) {
                            FormSwitch(done, { done = it }, stringResource(R.string.gia_effettuato))
                        }

                        // Selettore Tipo: Normale · Ricorrente · Diviso con altri
                        Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
                            SectionLabel(stringResource(R.string.split_form_type))
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clip(CircleShape)
                                    .background(c.fog.copy(alpha = 0.7f))
                                    .padding(4.dp),
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                TransactionFormKind.entries.forEach { kind ->
                                    if (kind != TransactionFormKind.SPLIT || !income || existingSplitEntity != null) {
                                        val disabled = (kind != TransactionFormKind.SPLIT && splitIsLocked) ||
                                            (kind == TransactionFormKind.SPLIT && isExistingRecurring && existingSplitEntity == null) ||
                                            (existing != null && kind != TransactionFormKind.SPLIT && (kind == TransactionFormKind.RECURRING) != isExistingRecurring)
                                        val selected = formKind == kind
                                        val labelRes = when (kind) {
                                            TransactionFormKind.NORMAL -> R.string.split_type_normal
                                            TransactionFormKind.RECURRING -> R.string.split_type_recurring
                                            TransactionFormKind.SPLIT -> R.string.split_type_split
                                        }
                                        val kindAnchor = when (kind) {
                                            TransactionFormKind.NORMAL -> GuideAnchorId.ADD_TX_TYPE_NORMAL
                                            TransactionFormKind.RECURRING -> GuideAnchorId.ADD_TX_TYPE_RECURRING
                                            TransactionFormKind.SPLIT -> GuideAnchorId.ADD_TX_TYPE_SPLIT
                                        }
                                        Box(
                                            Modifier
                                                .weight(1f)
                                                .heightIn(min = 44.dp)
                                                .guideAnchor(kindAnchor, cornerRadiusDp = 22f, paddingDp = 4f)
                                                .clip(CircleShape)
                                                .background(if (selected) c.surface else Color.Transparent)
                                                .then(if (selected) Modifier.border(1.dp, c.fog, CircleShape) else Modifier)
                                                .clickable(enabled = !disabled, role = Role.Tab) { selectKind(kind) }
                                                .padding(horizontal = 4.dp)
                                                .testTag("split_type_${kind.raw}"),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Text(
                                                stringResource(labelRes),
                                                style = Typo.secondary.copy(fontSize = 14.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal),
                                                color = when {
                                                    selected -> c.ink
                                                    disabled -> c.smoke.copy(alpha = 0.45f)
                                                    else -> c.smoke
                                                },
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                    }
                                }
                            }

                            if (splitIsLocked) {
                                Text(stringResource(R.string.split_locked_type_explanation), style = Typo.caption, color = c.smoke)
                            } else if (isExistingRecurring) {
                                Text(stringResource(R.string.split_recurring_not_supported), style = Typo.caption, color = c.smoke)
                            }

                            if (formKind == TransactionFormKind.SPLIT) {
                                SplitEditor(
                                    draft = splitDraft,
                                    onDraftChange = { splitDraft = it },
                                    amount = amount,
                                    evaluation = splitEvaluation,
                                    currencyCode = currency,
                                    recentNames = recentSplitNames,
                                    hasExistingSplit = existingSplitEntity != null,
                                    onRemoveDivision = ::requestSplitRemoval,
                                )
                            } else if (!income && existing == null) {
                                // Tip T07: «Hai pagato per altri?» dopo 5 spese salvate
                                GuideInlineTipSlot(
                                    id = GuideTipId.T07_SPLIT,
                                    condition = (guideController?.tips?.manualMovementsCount ?: 0) >= 5,
                                    isDemoMode = isDemoMode,
                                )
                            }
                        }

                        if (formKind == TransactionFormKind.RECURRING && existing == null) Box {
                            OptionRow(
                                stringResource(R.string.ricorrenza),
                                stringResource(R.string.crea_automaticamente_al_prossimo_periodo),
                                Modifier.testTag("picker_recurrence").clickable(role = Role.Button) { frequencyMenu = true },
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(stringResource(freqLabelRes(frequency)), style = Typo.formOption, color = c.ink)
                                    Icon(SfIcons.forName("chevron.up.chevron.down"), null, tint = c.ink, modifier = Modifier.size(14.dp))
                                }
                            }
                            DropdownMenu(frequencyMenu, { frequencyMenu = false }) {
                                listOf("settimanale", "mensile", "annuale").forEach { f ->
                                    DropdownMenuItem(text = { Text(stringResource(freqLabelRes(f)) + if (f == frequency) "  ✓" else "") }, onClick = { frequency = f; frequencyMenu = false })
                                }
                            }
                        }

                        ThinDivider(color = c.fog)

                        OptionRow(
                            stringResource(R.string.data),
                            titleColor = c.smoke,
                            modifier = Modifier
                                .guideAnchor(GuideAnchorId.ADD_TX_DATE_ROW, cornerRadiusDp = 12f, paddingDp = 4f)
                                .clickable(role = Role.Button) {
                                    DatePickerDialog(context, { _, y, m, d ->
                                        val picked = LocalDate.of(y, m + 1, d)
                                        dateEpochDay = picked.toEpochDay(); if (!fixed) done = picked <= today
                                    }, date.year, date.monthValue - 1, date.dayOfMonth).show()
                                },
                        ) { DatePill(date.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM))) }
                        // Tip T06: prima data futura
                        GuideInlineTipSlot(
                            id = GuideTipId.T06_FUTURE_DATE,
                            condition = date.isAfter(today),
                            isDemoMode = isDemoMode,
                        )
                    }

                    // Note
                    Column(
                        modifier = Modifier.guideAnchor(GuideAnchorId.ADD_TX_NOTES_FIELD, cornerRadiusDp = 14f, paddingDp = 4f),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        SectionLabel(stringResource(R.string.note))
                        Box {
                            if (notes.isEmpty()) Text(stringResource(R.string.aggiungi_una_nota), style = Typo.formNote, color = c.smoke.copy(alpha = 0.45f))
                            BasicTextField(
                                notes, { notes = it.take(500) }, maxLines = 3, textStyle = Typo.formNote.copy(color = c.ink),
                                cursorBrush = SolidColor(c.accent), modifier = Modifier.fillMaxWidth().testTag("tf_notes"),
                            )
                        }
                        FieldLine()
                    }

                    if (failed) Text(stringResource(R.string.save_failed), style = Typo.formOption, color = c.danger)
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        PrimaryButton(
                            stringResource(if (existing == null) R.string.split_save_transaction else R.string.split_update_transaction),
                            enabled = canSave,
                            modifier = Modifier.guideAnchor(GuideAnchorId.ADD_TX_SAVE_BUTTON, cornerRadiusDp = 14f, paddingDp = 6f).testTag("btn_saveTransaction"),
                            onClick = { performSave() },
                        )
                        val blockedError = splitEvaluation.validationError
                        if (formKind == TransactionFormKind.SPLIT && !canSave && blockedError != null) {
                            Text(
                                stringResource(R.string.split_save_blocked, stringResource(splitValidationErrorRes(blockedError))),
                                style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                                color = c.danger,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().testTag("split_save_blocked"),
                            )
                        }
                    }
                }
            }
        }
        GuideHostOverlay(
            host = GuideTourHost.ADD_TRANSACTION,
            isDemoMode = isDemoMode,
            onSetDemoMode = onSetDemoMode,
        )
        }
        }

        if (categoryPicker) CategoryPickerSheet(
            categories, shownCategory, onSelect = { chosenCategory = it; categoryPicker = false },
            onManage = onManageCategories, onClose = { categoryPicker = false },
        )

        // Dialogo di conferma rimozione divisione con rimborsi in denaro (A9 / §6.1)
        if (showSplitRemovalConfirmation) {
            AlertDialog(
                onDismissRequest = { showSplitRemovalConfirmation = false },
                containerColor = c.surface,
                shape = RoundedCornerShape(20.dp),
                title = { Text(stringResource(R.string.split_remove_confirmation), style = Typo.sectionTitle, color = c.ink) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(stringResource(R.string.split_remove_confirmation_message), style = Typo.secondary, color = c.smoke)
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 46.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.paper)
                                    .border(1.dp, c.fog, RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) {
                                        showSplitRemovalConfirmation = false
                                        formKind = TransactionFormKind.NORMAL
                                        performSave(SplitDeletion.ExpenseDeletionChoice.KEEP_REIMBURSEMENTS)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp)
                                    .testTag("btn_removeSplit_keepReimbursements"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(stringResource(R.string.split_keep_reimbursements), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.ink, textAlign = TextAlign.Center)
                            }
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 46.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.dangerSoft)
                                    .border(1.dp, c.danger.copy(alpha = 0.45f), RoundedCornerShape(12.dp))
                                    .clickable(role = Role.Button) {
                                        showSplitRemovalConfirmation = false
                                        formKind = TransactionFormKind.NORMAL
                                        performSave(SplitDeletion.ExpenseDeletionChoice.DELETE_REIMBURSEMENTS)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp)
                                    .testTag("btn_removeSplit_deleteReimbursements"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(stringResource(R.string.split_delete_reimbursements), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.danger, textAlign = TextAlign.Center)
                            }
                        }
                    }
                },
                confirmButton = {},
                dismissButton = {
                    BarAction(stringResource(R.string.annulla), { showSplitRemovalConfirmation = false }, pill = false)
                },
            )
        }
    }
}

private fun freqLabelRes(f: String) = when (f) {
    "settimanale" -> R.string.settimanale
    "mensile" -> R.string.mensile
    "annuale" -> R.string.annuale
    else -> R.string.nessuna
}

internal fun shouldShowDoneToggle(
    fixed: Boolean,
    date: LocalDate,
    today: LocalDate,
    wasPlannedOnOpen: Boolean,
): Boolean = fixed || date > today || wasPlannedOnOpen

internal fun sortAccountsByUsage(
    accounts: List<AccountEntity>,
    history: List<TransactionEntity>,
): List<AccountEntity> {
    val counts = history.mapNotNull { it.accountId }.groupingBy { it }.eachCount()
    return accounts.sortedByDescending { counts[it.id] ?: 0 }
}
