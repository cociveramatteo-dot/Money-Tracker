package com.bucktrail.android.ui.splits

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.SplitEditorDraft
import com.bucktrail.android.domain.SplitEditorEvaluation
import com.bucktrail.android.domain.SplitEditorParticipant
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitMath
import com.bucktrail.android.domain.SplitValidationDetail
import com.bucktrail.android.domain.SplitValidationError
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.dashedBorder
import com.bucktrail.android.ui.forms.FormSwitch
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.text.NumberFormat
import java.util.Locale
import java.util.UUID

/**
 * Pannello riusabile «Diviso con altri» (progetto S-80 §6.1, mockup 01–03, parità con `SplitEditor.swift`).
 * Usato sia nel form movimento (`AddTransactionForm`) sia in «Segna come da rimborsare» (`MarkForReimbursementSheet`).
 */
@Composable
fun SplitEditor(
    draft: SplitEditorDraft,
    onDraftChange: (SplitEditorDraft) -> Unit,
    amount: BigDecimal?,
    evaluation: SplitEditorEvaluation,
    currencyCode: String,
    recentNames: List<String>,
    hasExistingSplit: Boolean,
    onRemoveDivision: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    val res = LocalContext.current.resources
    val focusManager = LocalFocusManager.current
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val symbol = Fmt.currencySymbol(currencyCode)

    var focusedParticipantId by remember { mutableStateOf<UUID?>(null) }
    var quotaFocused by remember { mutableStateOf(false) }
    var participantRemovalError by remember { mutableStateOf("") }

    val equalShares = remember(amount, draft.participants.size, draft.includeMe, currencyCode) {
        if (amount == null || amount.signum() <= 0) emptyList()
        else SplitMath.computeEqualShares(amount, draft.participants.size, draft.includeMe, currencyCode).participantShares
    }
    val equalShareText = remember(equalShares, currencyCode) {
        equalShares.firstOrNull()?.let { localizedEditableAmount(it, currencyCode) } ?: ""
    }

    // Mantiene `quotaText` allineato in modalità parti uguali al cambio di importo, persone o includi me.
    LaunchedEffect(amount, draft.participants.size, draft.includeMe, draft.mode, equalShareText) {
        if (draft.mode == SplitLimits.MODE_EQUAL && !quotaFocused && draft.quotaText != equalShareText) {
            onDraftChange(draft.copy(quotaText = equalShareText))
        }
    }

    val result = evaluation.result
    val hasError = evaluation.validationError != null
    val expenseAmount = amount ?: BigDecimal.ZERO
    val exceedsExpense = expenseAmount.signum() > 0 && evaluation.requestedOwed.compareTo(expenseAmount) > 0
    val shareToDisplay = if (exceedsExpense) expenseAmount else evaluation.requestedUserShare
    val duplicateNames = draft.hasDuplicateNames()
    val availableRecent = draft.availableRecentNames(recentNames, maxCount = 3)

    val userShareDescription = when {
        !draft.includeMe -> stringResource(R.string.split_user_not_included)
        draft.mode != SplitLimits.MODE_EQUAL -> stringResource(R.string.split_user_share_auto)
        else -> {
            val firstShare = equalShares.firstOrNull() ?: BigDecimal.ZERO
            val remainder = result.userShare.subtract(firstShare).max(BigDecimal.ZERO)
            stringResource(R.string.split_user_remainder, Fmt.currency(remainder, currencyCode))
        }
    }

    val peopleSummary = if (draft.includeMe) {
        pluralStringResource(R.plurals.split_people_with_me, draft.participants.size, draft.participants.size)
    } else {
        pluralStringResource(R.plurals.split_people_without_me, draft.participants.size, draft.participants.size)
    }

    val cardShape = RoundedCornerShape(20.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(cardShape)
            .background(c.surface)
            .border(1.dp, c.fog, cardShape)
            .padding(Dim.l.dp),
        verticalArrangement = Arrangement.spacedBy(Dim.l.dp),
    ) {
        // Testata riepilogo (Da ricevere / Tua quota)
        val bannerBg = if (hasError) c.dangerSoft else c.plannedSoft
        val bannerBorder = if (hasError) c.danger.copy(alpha = 0.5f) else c.planned.copy(alpha = 0.5f)
        val bannerFg = if (hasError) c.danger else c.plannedText
        val summaryShape = RoundedCornerShape(16.dp)
        val leftSummary: @Composable (Modifier) -> Unit = { m ->
            Column(m, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    stringResource(if (exceedsExpense) R.string.split_summary_exceeds else R.string.split_summary_receivable).uppercase(),
                    style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                    color = bannerFg,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                FitText(
                    Fmt.currency(if (hasError) evaluation.requestedOwed else result.openCredit, currencyCode),
                    Typo.heroAmountSm,
                    bannerFg,
                    modifier = Modifier.testTag("split_receivable_amount"),
                    minScale = 0.55f,
                )
            }
        }
        val rightSummary: @Composable (Alignment.Horizontal) -> Unit = { align ->
            Column(horizontalAlignment = align, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    stringResource(if (exceedsExpense) R.string.split_summary_expense_total else R.string.split_summary_effective),
                    style = Typo.caption,
                    color = c.smoke,
                    textAlign = if (align == Alignment.End) TextAlign.End else TextAlign.Start,
                    maxLines = 2,
                )
                Text(
                    Fmt.currency(shareToDisplay, currencyCode),
                    style = Typo.rowAmount,
                    color = c.ink,
                    maxLines = 1,
                    modifier = Modifier.testTag("split_user_share"),
                )
            }
        }

        Box(
            Modifier
                .fillMaxWidth()
                .guideAnchor(GuideAnchorId.ADD_TX_SPLIT_SUMMARY_BOX, cornerRadiusDp = 16f, paddingDp = 6f)
                .clip(summaryShape)
                .background(bannerBg)
                .border(1.dp, bannerBorder, summaryShape)
                .padding(Dim.l.dp),
        ) {
            if (largeFont) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    leftSummary(Modifier.fillMaxWidth())
                    rightSummary(Alignment.Start)
                }
            } else {
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
                ) {
                    leftSummary(Modifier.weight(1f))
                    rightSummary(Alignment.End)
                }
            }
        }

        if (evaluation.received.signum() > 0) {
            Text(
                stringResource(R.string.split_already_received, Fmt.currency(evaluation.received, currencyCode)),
                style = Typo.secondary,
                color = c.smoke,
                modifier = Modifier.testTag("split_already_received"),
            )
        }

        // Riga Quote personalizzate + pulsante «Parti uguali»
        if (draft.mode == SplitLimits.MODE_CUSTOM) {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(stringResource(R.string.split_custom_shares), style = Typo.rowName, color = c.ink)
                    Text(
                        stringResource(
                            R.string.split_custom_summary,
                            Fmt.currency(evaluation.requestedOwed, currencyCode),
                            Fmt.currency(evaluation.requestedUserShare, currencyCode),
                        ),
                        style = Typo.secondary,
                        color = c.smoke,
                    )
                }
                Row(
                    Modifier
                        .heightIn(min = 40.dp)
                        .clip(CircleShape)
                        .background(c.accentSoft)
                        .clickable(role = Role.Button) {
                            focusManager.clearFocus()
                            onDraftChange(draft.copy(mode = SplitLimits.MODE_EQUAL, quotaText = equalShareText))
                        }
                        .padding(horizontal = Dim.m.dp)
                        .testTag("btn_split_equal_parts"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(SfIcons.forName("arrow.counterclockwise"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                    Text(
                        stringResource(R.string.split_equal_parts),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.accent,
                        maxLines = 1,
                    )
                }
            }
        }

        // Includi me
        Row(
            Modifier.fillMaxWidth().padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(Modifier.weight(1f).padding(end = 12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(stringResource(R.string.split_include_me), style = Typo.rowName, color = c.ink)
                Text(userShareDescription, style = Typo.secondary, color = c.smoke)
            }
            FormSwitch(
                checked = draft.includeMe,
                onChange = { checked ->
                    val nextDraft = draft.copy(includeMe = checked)
                    val nextQuota = if (nextDraft.mode == SplitLimits.MODE_EQUAL && amount != null && amount.signum() > 0) {
                        SplitMath.computeEqualShares(amount, nextDraft.participants.size, checked, currencyCode)
                            .participantShares.firstOrNull()?.let { localizedEditableAmount(it, currencyCode) } ?: ""
                    } else nextDraft.quotaText
                    onDraftChange(nextDraft.copy(quotaText = nextQuota))
                },
                description = stringResource(R.string.split_include_me),
                modifier = Modifier.testTag("split_include_me"),
            )
        }

        ThinDivider(color = c.fog)

        // Persone stepper
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(stringResource(R.string.split_people), style = Typo.rowName, color = c.ink)
                Text(peopleSummary, style = Typo.secondary, color = c.smoke)
            }
            val stepperShape = RoundedCornerShape(14.dp)
            Row(
                Modifier
                    .clip(stepperShape)
                    .background(c.paper)
                    .border(1.dp, c.fog, stepperShape)
                    .padding(4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.xs.dp),
            ) {
                StepperButton(
                    icon = "minus",
                    enabled = draft.totalPeople > draft.minimumPeople,
                    description = stringResource(R.string.split_people),
                    modifier = Modifier.testTag("split_people_decrement"),
                ) {
                    val last = draft.participants.lastOrNull() ?: return@StepperButton
                    val received = evaluation.receivedByParticipant[last.id] ?: BigDecimal.ZERO
                    if (received.signum() > 0) {
                        val displayName = last.name.trim().ifEmpty {
                            res.getString(R.string.split_person_placeholder, draft.participants.size)
                        }
                        participantRemovalError = res.getString(
                            R.string.split_remove_participant_received,
                            displayName,
                            Fmt.currency(received, currencyCode),
                        )
                    } else {
                        participantRemovalError = ""
                        onDraftChange(draft.copy(participants = draft.participants.dropLast(1)))
                    }
                }
                Text(
                    "${draft.totalPeople}",
                    style = Typo.rowAmount,
                    color = c.ink,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.widthIn(min = 28.dp).testTag("split_people_count"),
                )
                StepperButton(
                    icon = "plus",
                    enabled = draft.totalPeople < SplitLimits.MAX_PARTICIPANTS,
                    description = stringResource(R.string.split_people),
                    modifier = Modifier.testTag("split_people_increment"),
                ) {
                    participantRemovalError = ""
                    val inherited = if (draft.mode == SplitLimits.MODE_CUSTOM) {
                        draft.participants.lastOrNull()?.owedText ?: draft.quotaText
                    } else {
                        equalShareText
                    }
                    onDraftChange(
                        draft.copy(participants = draft.participants + SplitEditorParticipant(owedText = inherited)),
                    )
                }
            }
        }

        // Quota a testa
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(Modifier.weight(1f).padding(end = 12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(stringResource(R.string.split_per_person), style = Typo.rowName, color = c.ink)
                if (draft.mode == SplitLimits.MODE_CUSTOM) {
                    Text(stringResource(R.string.split_customized_for_person), style = Typo.secondary, color = c.smoke)
                }
            }
            if (draft.mode == SplitLimits.MODE_EQUAL || quotaFocused) {
                val fieldShape = RoundedCornerShape(12.dp)
                Row(
                    Modifier
                        .widthIn(min = 104.dp)
                        .heightIn(min = 44.dp)
                        .clip(fieldShape)
                        .background(c.paper)
                        .border(1.dp, c.fog, fieldShape)
                        .padding(horizontal = Dim.m.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    BasicTextField(
                        value = draft.quotaText,
                        onValueChange = { raw -> onDraftChange(draft.copy(quotaText = raw.take(16))) },
                        singleLine = true,
                        textStyle = Typo.rowAmount.copy(color = c.ink, textAlign = TextAlign.End),
                        cursorBrush = SolidColor(c.accent),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                        modifier = Modifier
                            .widthIn(min = 64.dp, max = 110.dp)
                            .onFocusChanged { state ->
                                val wasFocused = quotaFocused
                                quotaFocused = state.isFocused
                                if (wasFocused && !state.isFocused && draft.mode == SplitLimits.MODE_EQUAL) {
                                    val parsed = Amounts.parse(draft.quotaText)
                                    val eq = equalShares.firstOrNull()
                                    if (parsed != null && eq != null && parsed.compareTo(eq) == 0) {
                                        onDraftChange(draft.copy(quotaText = equalShareText))
                                    } else if (parsed != null) {
                                        val formatted = localizedEditableAmount(parsed, currencyCode)
                                        onDraftChange(
                                            draft.copy(
                                                mode = SplitLimits.MODE_CUSTOM,
                                                quotaText = formatted,
                                                participants = draft.participants.map { it.copy(owedText = formatted) },
                                            ),
                                        )
                                    } else if (draft.quotaText.isNotBlank()) {
                                        onDraftChange(
                                            draft.copy(
                                                mode = SplitLimits.MODE_CUSTOM,
                                                participants = draft.participants.map { it.copy(owedText = draft.quotaText) },
                                            ),
                                        )
                                    } else {
                                        onDraftChange(draft.copy(quotaText = equalShareText))
                                    }
                                }
                            }
                            .testTag("tf_split_quota"),
                    )
                    Text(symbol, style = Typo.rowAmount, color = c.smoke)
                }
            } else {
                val badgeShape = RoundedCornerShape(12.dp)
                Box(
                    Modifier
                        .heightIn(min = 44.dp)
                        .clip(badgeShape)
                        .background(c.plannedSoft)
                        .border(1.dp, c.planned, badgeShape)
                        .padding(horizontal = Dim.m.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        stringResource(R.string.split_customized_badge),
                        style = Typo.rowName.copy(fontWeight = FontWeight.Medium),
                        color = c.plannedText,
                        maxLines = 1,
                    )
                }
            }
        }

        ThinDivider(color = c.fog)

        // Lista partecipanti
        Column(verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
            draft.participants.forEachIndexed { index, participant ->
                ParticipantRow(
                    index = index,
                    participant = participant,
                    draft = draft,
                    equalShare = equalShares.getOrNull(index),
                    sumExceeded = exceedsExpense,
                    currencyCode = currencyCode,
                    symbol = symbol,
                    largeFont = largeFont,
                    onFocusName = { focusedParticipantId = participant.id },
                    onNameChange = { newName ->
                        val updated = draft.participants.toMutableList()
                        updated[index] = participant.copy(name = newName.take(SplitLimits.MAX_PARTICIPANT_NAME_LENGTH))
                        onDraftChange(draft.copy(participants = updated))
                    },
                    onOwedChange = { newOwed ->
                        val clean = newOwed.take(32)
                        val updated = if (draft.mode == SplitLimits.MODE_EQUAL) {
                            draft.participants.mapIndexed { idx, p ->
                                if (idx == index) p.copy(owedText = clean)
                                else p.copy(owedText = equalShares.getOrNull(idx)?.let { localizedEditableAmount(it, currencyCode) } ?: "")
                            }
                        } else {
                            draft.participants.toMutableList().also { it[index] = participant.copy(owedText = clean) }
                        }
                        onDraftChange(draft.copy(mode = SplitLimits.MODE_CUSTOM, participants = updated))
                    },
                    onOwedBlur = {
                        if (draft.mode == SplitLimits.MODE_CUSTOM) {
                            val parsed = Amounts.parse(participant.owedText)
                            if (parsed != null && parsed.signum() >= 0 && parsed.compareTo(SplitLimits.MAX_AMOUNT) <= 0) {
                                val formatted = localizedEditableAmount(parsed, currencyCode)
                                if (formatted != participant.owedText) {
                                    val updated = draft.participants.toMutableList()
                                    updated[index] = participant.copy(owedText = formatted)
                                    onDraftChange(draft.copy(participants = updated))
                                }
                            }
                        }
                    },
                )
            }
        }

        // Usati di recente (solo quando non ci sono errori/duplicati)
        if (!duplicateNames && evaluation.validationError == null && evaluation.secondaryValidationError == null && availableRecent.isNotEmpty()) {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
            ) {
                Text(stringResource(R.string.split_recent_names), style = Typo.secondary, color = c.smoke)
                availableRecent.forEach { recentName ->
                    Box(
                        Modifier
                            .heightIn(min = 36.dp)
                            .clip(CircleShape)
                            .background(c.paper)
                            .dashedBorder(c.fog, 18.dp, 4.dp, 3.dp)
                            .clickable(role = Role.Button) {
                                val targetId = focusedParticipantId ?: draft.participants.firstOrNull { it.name.isBlank() }?.id
                                val idx = targetId?.let { id -> draft.participants.indexOfFirst { it.id == id } } ?: -1
                                if (idx >= 0) {
                                    val updated = draft.participants.toMutableList()
                                    updated[idx] = updated[idx].copy(name = recentName.take(SplitLimits.MAX_PARTICIPANT_NAME_LENGTH))
                                    onDraftChange(draft.copy(participants = updated))
                                }
                            }
                            .padding(horizontal = Dim.m.dp)
                            .testTag("split_recent_$recentName"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(recentName, style = Typo.secondary, color = c.smoke, maxLines = 1)
                    }
                }
            }
        }

        // Avviso non bloccante nomi doppi
        if (duplicateNames) {
            SplitNoticeBox(
                messages = listOf(stringResource(R.string.split_duplicate_names)),
                foreground = c.plannedText,
                border = c.planned,
                background = c.plannedSoft,
                modifier = Modifier.testTag("split_duplicate_warning"),
            )
        }

        // Errore rimozione persona con incassi
        if (participantRemovalError.isNotEmpty()) {
            Text(
                participantRemovalError,
                style = Typo.secondary,
                color = c.danger,
                modifier = Modifier.testTag("split_remove_participant_blocked"),
            )
        }

        // Errori bloccanti dettagliati (su chi e di quanto)
        val validationMessages = evaluation.validationDetails.map { detail ->
            when (detail) {
                SplitValidationDetail.MissingExpense -> res.getString(R.string.split_error_missing_expense)
                SplitValidationDetail.MinPeople -> res.getString(R.string.split_error_min_people)
                is SplitValidationDetail.SumExceeds -> res.getString(
                    R.string.split_error_sum_exceeds_detail,
                    Fmt.currency(detail.excess, currencyCode),
                    Fmt.currency(detail.requestedOwed, currencyCode),
                    Fmt.currency(detail.expenseAmount, currencyCode),
                )
                is SplitValidationDetail.InvalidQuoteForPerson -> {
                    val personLabel = detail.rawName.ifEmpty {
                        res.getString(R.string.split_person_placeholder, detail.index + 1)
                    }
                    res.getString(R.string.split_error_invalid_quote_detail, personLabel)
                }
                SplitValidationDetail.GenericInvalidQuote -> res.getString(R.string.split_error_invalid_quote)
            }
        }
        if (validationMessages.isNotEmpty()) {
            SplitNoticeBox(
                messages = validationMessages,
                foreground = c.danger,
                border = c.danger,
                background = c.dangerSoft,
                modifier = Modifier.testTag("split_validation_error"),
            )
        }

        // Avviso eccedenza in modifica
        if (result.totalExcess.signum() > 0) {
            Text(
                stringResource(R.string.split_excess_warning, Fmt.currency(result.totalExcess, currencyCode)),
                style = Typo.secondary,
                color = c.plannedText,
                modifier = Modifier.testTag("split_excess_warning"),
            )
        }

        // Togli divisione (solo in modifica di uno split esistente)
        if (hasExistingSplit) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 44.dp)
                    .clickable(role = Role.Button, onClick = onRemoveDivision)
                    .testTag("btn_remove_split"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(16.dp))
                Text(
                    stringResource(R.string.split_remove_division),
                    style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                    color = c.danger,
                )
            }
        }
    }
}

@Composable
private fun ParticipantRow(
    index: Int,
    participant: SplitEditorParticipant,
    draft: SplitEditorDraft,
    equalShare: BigDecimal?,
    sumExceeded: Boolean,
    currencyCode: String,
    symbol: String,
    largeFont: Boolean,
    onFocusName: () -> Unit,
    onNameChange: (String) -> Unit,
    onOwedChange: (String) -> Unit,
    onOwedBlur: () -> Unit,
) {
    val c = Bt.colors
    val focusManager = LocalFocusManager.current
    val invalidOwed = draft.isInvalidOwed(participant.owedText)
    val parsedOwed = Amounts.parse(participant.owedText)
    val exceedsOwed = draft.mode == SplitLimits.MODE_CUSTOM && sumExceeded && (parsedOwed?.signum() ?: 0) > 0
    val hasOwedError = invalidOwed || exceedsOwed
    val showCurrencySymbol = draft.mode == SplitLimits.MODE_EQUAL || !invalidOwed || parsedOwed != null
    val duplicateName = draft.isDuplicateName(participant)
    val trimmedName = participant.name.trim()
    val avatarText = trimmedName.firstOrNull()?.uppercaseChar()?.toString()
        ?: stringResource(R.string.split_person_avatar, index + 1)
    val placeholder = stringResource(R.string.split_person_placeholder, index + 1)
    val owedDisplay = if (draft.mode == SplitLimits.MODE_EQUAL) {
        equalShare?.let { localizedEditableAmount(it, currencyCode) } ?: ""
    } else {
        participant.owedText
    }
    var owedFocused by remember { mutableStateOf(false) }

    val nameField: @Composable (Modifier) -> Unit = { m ->
        val shape = RoundedCornerShape(14.dp)
        Box(
            m
                .heightIn(min = 48.dp)
                .clip(shape)
                .background(c.paper)
                .border(1.dp, if (duplicateName) c.planned else c.fog, shape)
                .padding(horizontal = Dim.m.dp),
            contentAlignment = Alignment.CenterStart,
        ) {
            if (participant.name.isEmpty()) {
                Text(placeholder, style = Typo.rowName, color = c.smoke.copy(alpha = 0.6f), maxLines = 1)
            }
            BasicTextField(
                value = participant.name,
                onValueChange = onNameChange,
                singleLine = true,
                textStyle = Typo.rowName.copy(color = c.ink),
                cursorBrush = SolidColor(c.accent),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                modifier = Modifier
                    .fillMaxWidth()
                    .onFocusChanged { if (it.isFocused) onFocusName() }
                    .testTag("tf_split_person_$index"),
            )
        }
    }

    val owedField: @Composable (Modifier) -> Unit = { m ->
        val shape = RoundedCornerShape(14.dp)
        val borderColor = when {
            hasOwedError -> c.danger
            draft.mode == SplitLimits.MODE_CUSTOM -> c.planned
            else -> c.fog
        }
        Row(
            m
                .heightIn(min = 48.dp)
                .clip(shape)
                .background(if (hasOwedError) c.dangerSoft else c.paper)
                .border(1.dp, borderColor, shape)
                .padding(horizontal = Dim.s.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                if (owedDisplay.isEmpty()) {
                    Text("0", style = Typo.rowAmount, color = c.smoke.copy(alpha = 0.45f))
                }
                BasicTextField(
                    value = owedDisplay,
                    onValueChange = onOwedChange,
                    singleLine = true,
                    textStyle = Typo.rowAmount.copy(color = if (hasOwedError) c.danger else c.ink, textAlign = TextAlign.End),
                    cursorBrush = SolidColor(c.accent),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                    modifier = Modifier
                        .fillMaxWidth()
                        .onFocusChanged { state ->
                            val was = owedFocused
                            owedFocused = state.isFocused
                            if (was && !state.isFocused) onOwedBlur()
                        }
                        .testTag("tf_split_owed_$index"),
                )
            }
            if (showCurrencySymbol) {
                Text(symbol, style = Typo.secondary, color = if (hasOwedError) c.danger else c.smoke)
            }
        }
    }

    val avatar: @Composable () -> Unit = {
        Box(
            Modifier
                .size(42.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(if (duplicateName) c.plannedSoft else c.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                avatarText,
                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                color = if (duplicateName) c.plannedText else c.accent,
                maxLines = 1,
            )
        }
    }

    if (largeFont) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
                avatar()
                nameField(Modifier.weight(1f))
            }
            owedField(Modifier.fillMaxWidth())
        }
    } else {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
        ) {
            avatar()
            nameField(Modifier.weight(1f))
            owedField(Modifier.width(102.dp))
        }
    }
}

@Composable
private fun StepperButton(
    icon: String,
    enabled: Boolean,
    description: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(10.dp)
    Box(
        modifier
            .size(40.dp)
            .clip(shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(36.dp)
                .clip(shape)
                .background(c.surface)
                .border(1.dp, c.fog.copy(alpha = 0.7f), shape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                SfIcons.forName(icon),
                contentDescription = description,
                tint = if (enabled) c.ink else c.smoke.copy(alpha = 0.5f),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

@Composable
private fun SplitNoticeBox(
    messages: List<String>,
    foreground: Color,
    border: Color,
    background: Color,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(background)
            .border(1.dp, border.copy(alpha = 0.45f), shape)
            .padding(Dim.m.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Dim.s.dp),
    ) {
        Icon(
            SfIcons.forName("exclamationmark.triangle.fill"),
            contentDescription = null,
            tint = foreground,
            modifier = Modifier.padding(top = 2.dp).size(15.dp),
        )
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            messages.forEach { msg ->
                Text(msg, style = Typo.secondary.copy(fontWeight = FontWeight.Medium), color = foreground)
            }
        }
    }
}

internal fun splitValidationErrorRes(error: SplitValidationError): Int = when (error) {
    SplitValidationError.MISSING_EXPENSE -> R.string.split_error_missing_expense
    SplitValidationError.MIN_PEOPLE -> R.string.split_error_min_people
    SplitValidationError.INVALID_QUOTE -> R.string.split_error_invalid_quote
    SplitValidationError.SUM_EXCEEDS -> R.string.split_error_sum_exceeds
}

internal fun localizedEditableAmount(value: BigDecimal, currencyCode: String, locale: Locale = Locale.getDefault()): String {
    val digits = SplitMath.fractionDigits(currencyCode)
    val nf = NumberFormat.getNumberInstance(locale).apply {
        isGroupingUsed = false
        minimumFractionDigits = digits
        maximumFractionDigits = digits
    }
    return nf.format(value)
}
