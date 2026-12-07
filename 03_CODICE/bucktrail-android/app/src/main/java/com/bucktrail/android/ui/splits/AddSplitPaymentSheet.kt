package com.bucktrail.android.ui.splits

import android.app.DatePickerDialog
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitPaymentLogic
import com.bucktrail.android.domain.SplitResult
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.CategoryIconBox
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.dashedBorder
import com.bucktrail.android.ui.forms.DatePill
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.screens.amountValue
import com.bucktrail.android.ui.screens.localDate
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/**
 * Foglio «Registra incasso» (§6.5, mockup 08, A5, A12, A13, casi 5, 9, 18, 21, 26–29 — parità con `AddSplitPaymentSheet.swift`).
 */
internal data class BankSplitPayment(
    val transactionId: String,
    val accountId: String,
    val amountCents: Long,
    val dateMillis: Long,
)

@Composable
internal fun AddSplitPaymentSheet(
    split: SplitEntity,
    expense: TransactionEntity,
    result: SplitResult,
    accounts: List<AccountEntity>,
    currencyCode: String,
    today: LocalDate,
    zone: ZoneId,
    initialParticipantId: UUID? = null,
    bankPayment: BankSplitPayment? = null,
    onCreateCashAccount: suspend () -> AccountEntity?,
    onSave: suspend (reimbursementTx: TransactionEntity?, payment: SplitPaymentEntity) -> Boolean,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val context = LocalContext.current
    val res = context.resources
    val scope = rememberCoroutineScope()
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val symbol = Fmt.currencySymbol(currencyCode)

    val participants = result.participants
    val manualPayment = bankPayment == null
    val availableAccounts = remember(accounts) { accounts.filter { !it.isArchived } }
    val hasCashAccount = remember(availableAccounts) {
        availableAccounts.any { AccountType.from(it.type) == AccountType.Cash }
    }

    var selectedParticipantId by remember(split.id, initialParticipantId) {
        mutableStateOf(SplitPaymentLogic.defaultParticipantId(participants, initialParticipantId))
    }
    val selectedParticipant = participants.firstOrNull { it.id == selectedParticipantId } ?: participants.firstOrNull()

    var amountText by remember(split.id, initialParticipantId) {
        val rem = bankPayment?.let { Amounts.fromCents(it.amountCents) } ?: selectedParticipant?.remaining
        mutableStateOf(if (rem != null && rem.signum() > 0) localizedEditableAmount(rem, currencyCode) else "")
    }
    var selectedAccountId by remember(split.id, expense.accountId) {
        val expAcc = availableAccounts.firstOrNull { it.id == expense.accountId }
        mutableStateOf(bankPayment?.accountId ?: expAcc?.id ?: availableAccounts.firstOrNull()?.id)
    }
    var dateEpochDay by remember(split.id) {
        mutableLongStateOf(bankPayment?.let { java.time.Instant.ofEpochMilli(it.dateMillis).atZone(zone).toLocalDate().toEpochDay() }
            ?: today.toEpochDay())
    }
    var isOffset by remember(split.id) { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var bankPaymentUnavailable by remember { mutableStateOf(false) }

    // Se il conto selezionato sparisce/viene archiviato, ripiega sul primo attivo
    LaunchedEffect(availableAccounts) {
        if (manualPayment && selectedAccountId != null && availableAccounts.none { it.id == selectedAccountId }) {
            selectedAccountId = availableAccounts.firstOrNull()?.id
        }
    }

    val selectedAccount = availableAccounts.firstOrNull { it.id == selectedAccountId }
    val validation = SplitPaymentLogic.evaluate(
        amountText = amountText,
        participantRemaining = selectedParticipant?.remaining,
        hasSelectedParticipant = selectedParticipant != null,
        hasSelectedAccount = selectedAccount != null,
        isOffset = isOffset,
    )
    val canSave = !validation.isSaveDisabled && !saving
    val paymentDate = LocalDate.ofEpochDay(dateEpochDay)

    fun save() {
        val parsed = validation.parsedAmount ?: return
        val participant = selectedParticipant ?: return
        if (!canSave) return
        saving = true
        scope.launch {
            val safeDate = SplitPaymentLogic.clampPaymentDate(paymentDate, today)
            val now = System.currentTimeMillis()
            val dateMillis = if (bankPayment != null) minOf(bankPayment.dateMillis, now)
            else if (safeDate == today) now
            else safeDate.atTime(12, 0).atZone(zone).toInstant().toEpochMilli()

            val ok = if (isOffset) {
                val payment = SplitPaymentEntity(
                    splitId = split.id,
                    participantId = participant.id.toString(),
                    kind = SplitLimits.PAYMENT_KIND_OFFSET,
                    amount = Amounts.fixedFractionString(parsed),
                    transactionId = null,
                    date = dateMillis,
                )
                onSave(null, payment)
            } else {
                val acc = selectedAccount
                if (acc == null) {
                    saving = false
                    return@launch
                }
                val participantName = SplitDeletion.participantDisplayName(participant.name, participant.order) {
                    res.getString(R.string.split_person_placeholder, it)
                }
                val txTitle = res.getString(R.string.split_reimbursement_title_format, expense.name, participantName)
                val reimbTx = TransactionEntity(
                    id = bankPayment?.transactionId ?: UUID.randomUUID().toString(),
                    accountId = acc.id,
                    name = txTitle,
                    amountCents = Amounts.toCents(parsed),
                    type = Amounts.TYPE_INCOME,
                    category = expense.category,
                    categoryIcon = expense.categoryIcon,
                    date = dateMillis,
                    isDone = true,
                    isFixed = false,
                    notes = "",
                )
                val payment = SplitPaymentEntity(
                    splitId = split.id,
                    participantId = participant.id.toString(),
                    kind = SplitLimits.PAYMENT_KIND_MONEY,
                    amount = Amounts.fixedFractionString(parsed),
                    transactionId = reimbTx.id,
                    date = dateMillis,
                )
                onSave(reimbTx, payment)
            }
            saving = false
            if (ok) onClose()
            else if (!manualPayment) bankPaymentUnavailable = true
        }
    }

    SheetPage(
        title = stringResource(R.string.split_record_payment),
        onDismiss = { if (!saving) onClose() },
        leading = {
            BarAction(
                stringResource(R.string.annulla),
                { if (!saving) onClose() },
                pill = false,
                color = c.smoke,
                modifier = Modifier.testTag("btn_cancelSplitPayment"),
            )
        },
        trailing = {
            BarAction(
                stringResource(R.string.split_save),
                onClick = ::save,
                enabled = canSave,
                bold = true,
                pill = false,
                color = if (canSave) c.accent else c.smoke,
                modifier = Modifier.testTag("btn_saveSplitPaymentTop"),
            )
        },
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 12.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            // Context card
            val totalParts = participants.size + if (split.includeMe) 1 else 0
            val ctxSubtitle = res.getString(
                R.string.split_payment_context_subtitle,
                Fmt.dayMonth(expense.localDate(zone), today, res),
                Fmt.currency(expense.amountValue(), currencyCode),
                totalParts,
            )
            val remainingBadge = res.getString(R.string.split_payment_remaining_badge, Fmt.currency(result.openCredit, currencyCode))
            val ctxShape = RoundedCornerShape(16.dp)
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(ctxShape)
                    .background(c.surface)
                    .border(1.dp, c.fog.copy(alpha = 0.6f), ctxShape)
                    .padding(14.dp)
                    .semantics(mergeDescendants = true) {},
            ) {
                if (largeFont) {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(expense.name, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        Text(ctxSubtitle, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke)
                        Text(remainingBadge, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.plannedText)
                    }
                } else {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        CategoryIconBox(OverduePlannedMovements.resolvedCategoryIcon(expense), expense.category, size = 38.dp, radius = 12.dp)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(expense.name, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(ctxSubtitle, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text(remainingBadge, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.plannedText, maxLines = 1, softWrap = false)
                    }
                }
            }

            // Da chi
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionLabel(stringResource(R.string.split_from_whom))
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    participants.forEach { p ->
                        val isSelected = p.id == selectedParticipant?.id
                        val pName = SplitDeletion.participantDisplayName(p.name, p.order) { res.getString(R.string.split_person_placeholder, it) }
                        val chipText = if (p.remaining.signum() > 0) "$pName · ${Fmt.currency(p.remaining, currencyCode)}" else pName
                        Box(
                            Modifier
                                .heightIn(min = 40.dp)
                                .clip(CircleShape)
                                .background(if (isSelected) c.ink else c.surface)
                                .then(if (isSelected) Modifier else Modifier.border(1.dp, c.fog, CircleShape))
                                .clickable(enabled = manualPayment, role = Role.Button) {
                                    selectedParticipantId = p.id
                                    amountText = if (p.remaining.signum() > 0) localizedEditableAmount(p.remaining, currencyCode) else ""
                                }
                                .semantics { selected = isSelected }
                                .padding(horizontal = 14.dp)
                                .testTag("chip_splitPayment_payer_${p.order}"),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                chipText,
                                style = Typo.secondary.copy(fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium, fontFeatureSettings = "tnum"),
                                color = if (isSelected) c.surface else c.ink,
                                maxLines = 1,
                            )
                        }
                    }
                }
            }

            // Importo ricevuto + avviso eccedenza / errore offset
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionLabel(stringResource(R.string.split_payment_amount_label))
                val amountInputRow: @Composable () -> Unit = {
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("+$symbol", style = Typo.sectionTitle, color = c.accent, modifier = Modifier.padding(bottom = 6.dp))
                        Box(Modifier.weight(1f)) {
                            if (amountText.isEmpty()) Text("0", style = Typo.heroAmountSm, color = c.smoke.copy(alpha = 0.45f))
                            BasicTextField(
                                value = amountText,
                                onValueChange = { amountText = it.take(16) },
                                readOnly = !manualPayment,
                                singleLine = true,
                                textStyle = Typo.heroAmountSm.copy(color = c.ink),
                                cursorBrush = SolidColor(c.accent),
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                modifier = Modifier.fillMaxWidth().testTag("tf_splitPayment_amount"),
                            )
                        }
                        if (!largeFont && selectedParticipant != null) {
                            Text(
                                stringResource(R.string.split_payment_owed_hint, Fmt.currency(selectedParticipant.remaining, currencyCode)),
                                style = Typo.caption.copy(fontFeatureSettings = "tnum"),
                                color = c.smoke,
                                maxLines = 1,
                                softWrap = false,
                                modifier = Modifier.padding(bottom = 6.dp),
                            )
                        }
                    }
                }
                amountInputRow()
                if (largeFont && selectedParticipant != null) {
                    Text(
                        stringResource(R.string.split_payment_owed_hint, Fmt.currency(selectedParticipant.remaining, currencyCode)),
                        style = Typo.caption.copy(fontFeatureSettings = "tnum"),
                        color = c.smoke,
                    )
                }
                ThinDivider(color = c.fog)

                if (validation.offsetExceedsRemaining && selectedParticipant != null) {
                    val shape = RoundedCornerShape(14.dp)
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(shape)
                            .background(c.dangerSoft)
                            .border(1.dp, c.danger.copy(alpha = 0.45f), shape)
                            .padding(12.dp)
                            .testTag("splitPayment_offsetError"),
                        verticalAlignment = Alignment.Top,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.danger, modifier = Modifier.padding(top = 2.dp).size(15.dp))
                        Text(
                            stringResource(R.string.split_offset_exceeds_remaining, Fmt.currency(selectedParticipant.remaining, currencyCode)),
                            style = Typo.caption.copy(fontWeight = FontWeight.Medium),
                            color = c.danger,
                        )
                    }
                } else if (validation.excessAmount.signum() > 0 && selectedParticipant != null) {
                    val pName = SplitDeletion.participantDisplayName(selectedParticipant.name, selectedParticipant.order) {
                        res.getString(R.string.split_person_placeholder, it)
                    }
                    val shape = RoundedCornerShape(14.dp)
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(shape)
                            .background(c.plannedSoft)
                            .border(1.dp, c.planned.copy(alpha = 0.45f), shape)
                            .padding(12.dp)
                            .semantics(mergeDescendants = true) {}
                            .testTag("splitPayment_excessWarning"),
                        verticalAlignment = Alignment.Top,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.plannedText, modifier = Modifier.padding(top = 2.dp).size(15.dp))
                        Text(
                            stringResource(
                                R.string.split_payment_excess_warning,
                                pName,
                                Fmt.currency(selectedParticipant.remaining, currencyCode),
                                Fmt.currency(validation.excessAmount, currencyCode),
                            ),
                            style = Typo.caption.copy(fontWeight = FontWeight.Medium),
                            color = c.plannedText,
                        )
                    }
                }
            }

            // Conto di accredito (nascosto se compensato)
            if (!isOffset) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionLabel(stringResource(R.string.split_payment_account_label))
                    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        availableAccounts.forEach { acc ->
                            val isSelected = acc.id == selectedAccountId
                            val shape = RoundedCornerShape(12.dp)
                            Box(
                                Modifier
                                    .heightIn(min = 40.dp)
                                    .clip(shape)
                                    .background(if (isSelected) c.ink else c.surface)
                                    .then(if (isSelected) Modifier else Modifier.border(1.dp, c.fog, shape))
                                    .clickable(enabled = manualPayment, role = Role.Button) { selectedAccountId = acc.id }
                                    .semantics { selected = isSelected }
                                    .padding(horizontal = 14.dp)
                                    .testTag("chip_splitPayment_account_${acc.name}"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    acc.name,
                                    style = Typo.secondary.copy(fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium),
                                    color = if (isSelected) c.surface else c.ink,
                                    maxLines = 1,
                                )
                            }
                        }
                    }

                    if (!hasCashAccount && manualPayment) {
                        val shape = RoundedCornerShape(14.dp)
                        Row(
                            Modifier
                                .heightIn(min = 42.dp)
                                .clip(shape)
                                .background(c.surface)
                                .dashedBorder(c.accent, 14.dp, 4.dp, 3.dp)
                                .clickable(role = Role.Button) {
                                    scope.launch {
                                        val created = onCreateCashAccount()
                                        if (created != null) selectedAccountId = created.id
                                    }
                                }
                                .padding(horizontal = 14.dp)
                                .testTag("btn_createCashAccount"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Icon(SfIcons.forName("plus"), null, tint = c.accent, modifier = Modifier.size(15.dp))
                            Text(
                                stringResource(R.string.split_create_cash_account),
                                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                color = c.accent,
                            )
                        }
                    }
                }
            }

            // Data incasso (A12: solo fino a oggi)
            val dateCardShape = RoundedCornerShape(16.dp)
            val formattedDate = remember(paymentDate, today) {
                val base = paymentDate.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
                if (paymentDate == today) "${res.getString(R.string.oggi)}, $base" else base
            }
            val openDatePicker = {
                val dlg = DatePickerDialog(
                    context,
                    { _, y, m, d ->
                        val picked = SplitPaymentLogic.clampPaymentDate(LocalDate.of(y, m + 1, d), today)
                        dateEpochDay = picked.toEpochDay()
                    },
                    paymentDate.year,
                    paymentDate.monthValue - 1,
                    paymentDate.dayOfMonth,
                )
                dlg.datePicker.maxDate = today.atTime(23, 59, 59).atZone(zone).toInstant().toEpochMilli()
                dlg.show()
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(dateCardShape)
                    .background(c.surface)
                    .border(1.dp, c.fog.copy(alpha = 0.6f), dateCardShape)
                    .clickable(enabled = manualPayment, role = Role.Button, onClick = openDatePicker)
                    .padding(14.dp)
                    .testTag("dp_splitPayment_date"),
            ) {
                if (largeFont) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(stringResource(R.string.split_payment_date_title), style = Typo.rowName, color = c.ink)
                        Text(stringResource(R.string.split_payment_date_subtitle), style = Typo.caption, color = c.smoke)
                        DatePill(formattedDate)
                    }
                } else {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                        Column(Modifier.weight(1f).padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(stringResource(R.string.split_payment_date_title), style = Typo.rowName, color = c.ink)
                            Text(stringResource(R.string.split_payment_date_subtitle), style = Typo.caption, color = c.smoke)
                        }
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Icon(SfIcons.forName("calendar"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                            Text(formattedDate, style = Typo.rowName.copy(fontWeight = FontWeight.Medium), color = c.ink)
                        }
                    }
                }
            }

            // Senza movimento di denaro (compensato)
            if (manualPayment) {
                val offsetShape = RoundedCornerShape(16.dp)
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(offsetShape)
                        .background(c.surface)
                        .border(1.dp, c.fog.copy(alpha = 0.6f), offsetShape)
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(stringResource(R.string.split_without_money_offset), style = Typo.rowName, color = c.ink)
                        Text(stringResource(R.string.split_payment_offset_subtitle), style = Typo.caption, color = c.smoke)
                    }
                    FormSwitch(
                        checked = isOffset,
                        onChange = { isOffset = it },
                        description = stringResource(R.string.split_without_money_offset),
                        tint = c.accent,
                        modifier = Modifier.testTag("toggle_splitPayment_offset"),
                    )
                }

            }
            if (bankPaymentUnavailable) {
                Text(stringResource(R.string.memory_refund_unavailable), style = Typo.caption, color = c.danger)
            }

            // Primary CTA (green accent, mockup 08)
            val ctaLabel = validation.parsedAmount?.let {
                stringResource(R.string.split_payment_cta_with_amount, Fmt.currency(it, currencyCode))
            } ?: stringResource(R.string.split_record_payment)
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(Dim.buttonHeight.dp)
                    .clip(RoundedCornerShape(Dim.buttonRadius.dp))
                    .background(if (canSave) c.accent else c.accent.copy(alpha = 0.35f))
                    .clickable(enabled = canSave, role = Role.Button, onClick = ::save)
                    .testTag("btn_saveSplitPayment"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    ctaLabel,
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                    color = c.onAccent,
                    maxLines = 1,
                )
            }
        }
    }
}
