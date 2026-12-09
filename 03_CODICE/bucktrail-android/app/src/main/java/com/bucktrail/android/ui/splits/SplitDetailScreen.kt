package com.bucktrail.android.ui.splits

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.CategoryTint
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantResult
import com.bucktrail.android.domain.SplitPaymentOutcome
import com.bucktrail.android.domain.SplitResult
import com.bucktrail.android.domain.SplitShareText
import com.bucktrail.android.domain.SplitStatus
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.SwipeAction
import com.bucktrail.android.ui.components.SwipeableRow
import com.bucktrail.android.ui.components.dashedBorder
import com.bucktrail.android.ui.screens.accountName
import com.bucktrail.android.ui.screens.localDate
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.CompositionLocalProvider
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideHostOverlay
import com.bucktrail.android.ui.guide.GuideTourHost
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.LocalGuideHost
import com.bucktrail.android.ui.guide.conditionalGuideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import com.bucktrail.android.ui.theme.colors
import java.math.BigDecimal
import java.math.MathContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID
import kotlin.math.roundToInt

/** Azioni mutative sul dettaglio credito (§5, §6.4). */
class SplitDetailActions(
    val onEditExpense: (TransactionEntity) -> Unit,
    val onRecordPayment: (SplitEntity, TransactionEntity, SplitResult, UUID?) -> Unit,
    val onSetParticipantSettled: (SplitEntity, UUID, Boolean) -> Unit,
    val onSettleAllRemaining: (SplitEntity, SplitResult) -> Unit,
    val onReopenAllManualSettled: (SplitEntity) -> Unit,
    val onSetArchived: (SplitEntity, Boolean) -> Unit,
    val onDeletePayment: (SplitPaymentEntity) -> Unit,
    val onDeleteDuplicates: (expenseId: UUID, keepingSplitId: UUID) -> Unit,
)

/**
 * Dettaglio completo di una spesa divisa / credito da recuperare (§6.4, mockup 07, casi 9–11, 33–34, 51, A14).
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
fun SplitDetailScreen(
    splitId: UUID,
    data: AppData,
    today: LocalDate,
    zone: ZoneId,
    actions: SplitDetailActions,
    onClose: () -> Unit,
    onSetDemoMode: (Boolean) -> Unit = {},
) {
    val c = Bt.colors
    val context = LocalContext.current
    val res = context.resources
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val ledger = data.ledger
    val currency = data.prefs.currencyCode
    val hidden = data.prefs.hideBalance
    val splitIndex = data.splitIndex

    fun moneyText(value: BigDecimal): String =
        if (hidden) "•••• ${Fmt.currencySymbol(currency)}" else Fmt.currency(value, currency)

    val splitIdStr = splitId.toString()
    val split = ledger.splits.firstOrNull { it.id.equals(splitIdStr, ignoreCase = true) }
    val expense = split?.let { s -> ledger.transactions.firstOrNull { it.id.equals(s.expenseTransactionId, ignoreCase = true) } }
    val result = splitIndex.result(splitId)

    // §6.4 Orfani: se la spesa o lo split non esistono più il dettaglio si chiude subito.
    if (split == null || expense == null || result == null) {
        LaunchedEffect(Unit) { onClose() }
        return
    }

    var paymentToDelete by remember { mutableStateOf<SplitPaymentEntity?>(null) }

    val paymentsForSplit = remember(ledger.splitPayments, split.id) {
        ledger.splitPayments
            .filter { it.splitId.equals(split.id, ignoreCase = true) }
            .sortedWith(
                Comparator { lhs, rhs ->
                    val cmpDate = rhs.date.compareTo(lhs.date)
                    if (cmpDate != 0) return@Comparator cmpDate
                    val cmpCreated = rhs.createdAt.compareTo(lhs.createdAt)
                    if (cmpCreated != 0) return@Comparator cmpCreated
                    lhs.id.compareTo(rhs.id)
                },
            )
    }
    val outcomeByPaymentId = remember(result) {
        result.paymentOutcomes.associateBy { it.paymentId.toString().lowercase() }
    }
    val txById = remember(ledger.transactions) {
        ledger.transactions.associateBy { it.id.lowercase() }
    }
    val expenseUuid = remember(expense.id) { runCatching { UUID.fromString(expense.id) }.getOrNull() }
    val hasDuplicate = expenseUuid?.let { splitIndex.hasDuplicateSplits(it) } == true
    val primarySplitId = expenseUuid?.let { splitIndex.primarySplitIdByExpenseId[it] }

    val scrollState = rememberScrollState()
    val guideController = LocalGuideController.current
    com.bucktrail.android.ui.guide.GuideAutoScrollEffect(
        scrollState = scrollState,
        host = GuideTourHost.SPLIT_DETAIL,
    )

    CompositionLocalProvider(LocalGuideHost provides GuideTourHost.SPLIT_DETAIL) {
    SheetPage(
        title = stringResource(R.string.split_detail_title),
        onDismiss = onClose,
        scrollState = scrollState,
        overlay = {
            GuideHostOverlay(
                host = GuideTourHost.SPLIT_DETAIL,
                isDemoMode = ledger.demo,
                onSetDemoMode = onSetDemoMode,
            )
        },
        leading = {
            BarAction(
                stringResource(R.string.chiudi),
                onClose,
                pill = false,
                color = c.smoke,
                modifier = Modifier.testTag("btn_splitDetail_close"),
            )
        },
        trailing = {
            if (!result.isReadOnlyFuture) {
                BarAction(
                    stringResource(R.string.modifica),
                    { actions.onEditExpense(expense) },
                    bold = true,
                    pill = false,
                    color = c.accent,
                    modifier = Modifier.testTag("btn_splitDetail_editTop"),
                )
            }
        },
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(top = 12.dp, bottom = 32.dp)
                .testTag("split_detail_list"),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // Testata (mockup 07)
            HeaderCard(
                expense = expense,
                accounts = ledger.accounts,
                result = result,
                today = today,
                zone = zone,
                res = res,
                money = ::moneyText,
                largeFont = largeFont,
            )

            // Banner A14 / caso 51 / §4.2 / caso 34
            if (result.isReadOnlyFuture) {
                InfoBanner(
                    icon = "lock.fill",
                    title = stringResource(R.string.split_future_readonly_title),
                    message = stringResource(R.string.split_future_readonly_message),
                    fg = c.smoke,
                    bg = c.surface,
                    border = c.fog,
                )
            } else if (expenseUuid != null && primarySplitId != null && hasDuplicate) {
                ActionBanner(
                    title = stringResource(R.string.split_needs_fixing),
                    message = stringResource(R.string.split_duplicate_message),
                    buttonLabel = stringResource(R.string.split_delete_duplicate),
                    buttonTag = "btn_splitDetail_deleteDuplicate",
                    onAction = { actions.onDeleteDuplicates(expenseUuid, primarySplitId) },
                )
            }

            if (!result.isValid && !result.isReadOnlyFuture) {
                ActionBanner(
                    title = stringResource(R.string.split_needs_fixing),
                    message = stringResource(R.string.split_invalid_message),
                    buttonLabel = stringResource(R.string.split_fix),
                    buttonTag = "btn_splitDetail_fix",
                    onAction = { actions.onEditExpense(expense) },
                )
            } else if (result.hasExcess) {
                InfoBanner(
                    icon = "exclamationmark.triangle.fill",
                    title = stringResource(R.string.split_received_more_than_owed),
                    message = stringResource(R.string.split_excess_warning, moneyText(result.totalExcess)),
                    fg = c.plannedText,
                    bg = c.plannedSoft,
                    border = c.planned.copy(alpha = 0.4f),
                )
            }

            // PERSONE
            if (result.isValid && result.participants.isNotEmpty()) {
                val totalParts = result.participants.count() + if (split.includeMe) 1 else 0
                val modeLabel = if (split.mode == SplitLimits.MODE_EQUAL) {
                    pluralStringResource(R.plurals.split_detail_equal_parts, totalParts, totalParts)
                } else {
                    pluralStringResource(R.plurals.split_detail_custom_parts, totalParts, totalParts)
                }
                val peopleHeader = stringResource(R.string.split_detail_people_header, result.participants.size)
                Spacer(Modifier.height(4.dp))
                if (largeFont) {
                    Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        SectionLabel(peopleHeader)
                        Text(modeLabel, style = Typo.caption, color = c.smoke)
                    }
                } else {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                        SectionLabel(peopleHeader)
                        Text(modeLabel, style = Typo.caption, color = c.smoke, maxLines = 1)
                    }
                }

                val cardShape = RoundedCornerShape(18.dp)
                Column(
                    Modifier.fillMaxWidth().clip(cardShape).background(c.surface).border(1.dp, c.fog.copy(alpha = 0.6f), cardShape),
                ) {
                    val firstUnsettledId = result.participants.firstOrNull { !it.isSettled }?.id
                    result.participants.forEachIndexed { idx, participant ->
                        if (idx > 0) Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(c.divider))
                        ParticipantDetailRow(
                            participant = participant,
                            result = result,
                            res = res,
                            money = ::moneyText,
                            largeFont = largeFont,
                            anchorActionsRow = participant.id == firstUnsettledId,
                            onRecordPayment = { actions.onRecordPayment(split, expense, result, participant.id) },
                            onShareReminder = { displayName ->
                                val msg = SplitShareText.message(
                                    personName = displayName,
                                    lines = listOf(
                                        SplitShareText.Line(
                                            expenseName = expense.name,
                                            expenseDate = Instant.ofEpochMilli(expense.date),
                                            remaining = participant.remaining,
                                        ),
                                    ),
                                    templates = SplitShareIntent.templates(res),
                                    zone = zone,
                                ) { Fmt.currency(it, currency) }
                                SplitShareIntent.shareText(context, msg)
                            },
                            onMarkSettled = { actions.onSetParticipantSettled(split, participant.id, true) },
                            onReopen = { actions.onSetParticipantSettled(split, participant.id, false) },
                        )
                    }
                }
            }

            // INCASSI REGISTRATI
            Spacer(Modifier.height(4.dp))
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                SectionLabel(stringResource(R.string.split_detail_payments_header, paymentsForSplit.size))
                if (paymentsForSplit.isNotEmpty() && !result.isReadOnlyFuture) {
                    Text(stringResource(R.string.split_detail_swipe_delete), style = Typo.caption, color = c.smoke, maxLines = 1)
                }
            }

            if (paymentsForSplit.isEmpty()) {
                Box(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.surface).padding(16.dp),
                ) {
                    Text(stringResource(R.string.split_detail_no_payments), style = Typo.secondary, color = c.smoke)
                }
            } else {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.surface)) {
                    paymentsForSplit.forEachIndexed { index, payment ->
                        key(payment.id) {
                            if (index > 0) Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(c.divider))
                            var menu by remember { mutableStateOf(false) }
                            val rowBody: @Composable () -> Unit = {
                                Box {
                                    PaymentDetailRow(
                                        payment = payment,
                                        outcome = outcomeByPaymentId[payment.id.lowercase()],
                                        participants = result.participants,
                                        txById = txById,
                                        accounts = ledger.accounts,
                                        zone = zone,
                                        res = res,
                                        money = ::moneyText,
                                        largeFont = largeFont,
                                        onLongClick = if (!result.isReadOnlyFuture) ({ menu = true }) else null,
                                    )
                                    DropdownMenu(menu, { menu = false }) {
                                        DropdownMenuItem(
                                            text = { Text(stringResource(R.string.elimina), color = c.danger) },
                                            leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) },
                                            onClick = { menu = false; paymentToDelete = payment },
                                        )
                                    }
                                }
                            }
                            if (!result.isReadOnlyFuture) {
                                SwipeableRow(
                                    deleteAction = SwipeAction(stringResource(R.string.elimina), SfIcons.forName("trash"), c.danger, c.onAccent),
                                    onDelete = { paymentToDelete = payment; false },
                                    toggleAction = null,
                                    onToggle = {},
                                ) { rowBody() }
                            } else {
                                rowBody()
                            }
                        }
                    }
                }
            }

            // AZIONI IN FONDO
            if (!result.isReadOnlyFuture) {
                Spacer(Modifier.height(4.dp))
                BottomActionsRow(
                    result = result,
                    largeFont = largeFont,
                    onFix = { actions.onEditExpense(expense) },
                    onEdit = { actions.onEditExpense(expense) },
                    onSettleAll = { actions.onSettleAllRemaining(split, result) },
                    onReopen = { actions.onReopenAllManualSettled(split) },
                    onArchive = { actions.onSetArchived(split, true) },
                    onRestore = { actions.onSetArchived(split, false) },
                )
            }
        }
    }
    }

    paymentToDelete?.let { payment ->
        val isOffset = payment.kind == SplitLimits.PAYMENT_KIND_OFFSET
        BtAlert(
            title = stringResource(R.string.split_delete_payment_title),
            message = stringResource(if (isOffset) R.string.split_delete_offset_message else R.string.split_delete_money_payment_message),
            confirm = stringResource(R.string.elimina),
            onConfirm = {
                paymentToDelete = null
                actions.onDeletePayment(payment)
            },
            onDismiss = { paymentToDelete = null },
            dismissLabel = stringResource(R.string.annulla),
            destructive = true,
            modifier = Modifier.testTag("alert_deletePayment"),
        )
    }
}

@Composable
private fun HeaderCard(
    expense: TransactionEntity,
    accounts: List<AccountEntity>,
    result: SplitResult,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
) {
    val c = Bt.colors
    val tint = CategoryTint.tint(expense.category).colors(c.isDark)
    val symbol = OverduePlannedMovements.resolvedCategoryIcon(expense)
    val accName = accountName(accounts, expense.accountId)
    val catLabel = categoryLabel(expense.category, res)
    val subtitle = listOf(Fmt.dayMonth(expense.localDate(zone), today, res), accName, catLabel)
        .filter { it.isNotEmpty() }
        .joinToString(" · ")

    val iconBg = when {
        result.isReadOnlyFuture -> c.divider
        !result.isValid -> c.dangerSoft
        result.status == SplitStatus.ARCHIVED -> c.divider
        else -> tint.background
    }
    val iconFg = when {
        result.isReadOnlyFuture -> c.smoke
        !result.isValid -> c.danger
        result.status == SplitStatus.ARCHIVED -> c.smoke
        else -> tint.foreground
    }

    val progressStyle = when (result.status) {
        SplitStatus.ARCHIVED -> SplitProgressBarStyle.Archived
        SplitStatus.SETTLED -> SplitProgressBarStyle.Settled
        SplitStatus.OPEN -> {
            val frac = if (result.totalOwed.signum() > 0) {
                result.totalReceived.divide(result.totalOwed, MathContext.DECIMAL64).toDouble()
            } else 0.0
            SplitProgressBarStyle.Open(frac)
        }
    }
    val pct = when {
        !result.isValid || result.totalOwed.signum() <= 0 -> 0
        result.status == SplitStatus.SETTLED -> 100
        else -> (result.totalReceived.divide(result.totalOwed, MathContext.DECIMAL64).toDouble() * 100.0).roundToInt().coerceIn(0, 100)
    }

    val shape = RoundedCornerShape(20.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(c.surface).border(1.dp, c.fog.copy(alpha = 0.6f), shape).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(44.dp).clip(RoundedCornerShape(14.dp)).background(iconBg), contentAlignment = Alignment.Center) {
                Icon(SfIcons.forName(symbol), null, tint = iconFg, modifier = Modifier.size(20.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    expense.name,
                    style = Typo.sectionTitle,
                    color = c.ink,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("splitDetail_expenseName"),
                )
                Text(subtitle, style = Typo.caption, color = c.smoke, maxLines = if (largeFont) 2 else 1, overflow = TextOverflow.Ellipsis)
            }
            StatusBadge(result)
        }

        // 3 KPI tiles
        val totalLabel = stringResource(R.string.split_detail_total_expense)
        val shareLabel = stringResource(R.string.split_detail_your_share)
        val remainLabel = stringResource(R.string.split_to_recover)
        val remainColor = if (result.openCredit.signum() > 0) c.plannedText else c.smoke
        if (largeFont) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiTile(totalLabel, money(result.expenseAmount), c.ink, Modifier.fillMaxWidth().testTag("splitDetail_kpi_total"))
                KpiTile(shareLabel, money(result.countedExpense), c.ink, Modifier.fillMaxWidth().testTag("splitDetail_kpi_share"))
                KpiTile(remainLabel, money(result.openCredit), remainColor, Modifier.fillMaxWidth().testTag("splitDetail_kpi_remaining"))
            }
        } else {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiTile(totalLabel, money(result.expenseAmount), c.ink, Modifier.weight(1f).testTag("splitDetail_kpi_total"))
                KpiTile(shareLabel, money(result.countedExpense), c.ink, Modifier.weight(1f).testTag("splitDetail_kpi_share"))
                KpiTile(remainLabel, money(result.openCredit), remainColor, Modifier.weight(1f).testTag("splitDetail_kpi_remaining"))
            }
        }

        if (result.isValid) {
            val receivedFormatted = money(result.totalReceived)
            val barA11y = res.getString(R.string.split_received_of, receivedFormatted, money(result.totalOwed))
            SplitProgressBar(style = progressStyle, height = 6.dp, accessibilityText = barA11y)
            val pctColor = when (result.status) {
                SplitStatus.SETTLED -> c.accent
                SplitStatus.ARCHIVED -> c.smoke
                SplitStatus.OPEN -> c.plannedText
            }
            val attributed = remember(barA11y, receivedFormatted, result.totalReceived, c.smoke, c.accent) {
                buildAnnotatedString {
                    append(barA11y)
                    addStyle(SpanStyle(color = c.smoke), 0, barA11y.length)
                    if (result.totalReceived.signum() > 0) {
                        val idx = barA11y.indexOf(receivedFormatted)
                        if (idx >= 0) {
                            addStyle(SpanStyle(color = c.accent, fontWeight = FontWeight.SemiBold), idx, idx + receivedFormatted.length)
                        }
                    }
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(attributed, style = Typo.caption.copy(fontFeatureSettings = "tnum"), modifier = Modifier.weight(1f).padding(end = 8.dp))
                Text("$pct%", style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = pctColor)
            }
        }
    }
}

@Composable
private fun KpiTile(title: String, value: String, valueColor: Color, modifier: Modifier = Modifier) {
    val c = Bt.colors
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(c.paper)
            .padding(horizontal = 10.dp, vertical = 10.dp)
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(title, style = Typo.caption, color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis)
        FitText(value, Typo.rowAmount, valueColor, minScale = 0.7f)
    }
}

@Composable
private fun StatusBadge(result: SplitResult) {
    val c = Bt.colors
    val tag = Modifier.testTag("splitDetail_statusBadge")
    when {
        result.isReadOnlyFuture -> Row(
            tag.clip(CircleShape).background(c.divider).padding(horizontal = 10.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(SfIcons.forName("lock.fill"), null, tint = c.smoke, modifier = Modifier.size(11.dp))
            Text(stringResource(R.string.split_future_readonly_title), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
        }
        !result.isValid -> Row(
            tag.clip(CircleShape).background(c.dangerSoft).padding(horizontal = 10.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.danger, modifier = Modifier.size(11.dp))
            Text(stringResource(R.string.split_needs_fixing), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.danger)
        }
        result.status == SplitStatus.OPEN -> Box(
            tag.clip(CircleShape).background(c.plannedSoft).dashedBorder(c.planned, 20.dp, 4.dp, 3.dp).padding(horizontal = 10.dp, vertical = 5.dp),
        ) {
            Text(stringResource(R.string.split_status_open), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.plannedText)
        }
        result.status == SplitStatus.SETTLED -> Row(
            tag.clip(CircleShape).background(c.accentSoft).padding(horizontal = 10.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.accent, modifier = Modifier.size(12.dp))
            Text(stringResource(R.string.split_settled), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accent)
        }
        else -> Box(tag.clip(CircleShape).background(c.divider).padding(horizontal = 10.dp, vertical = 5.dp)) {
            Text(stringResource(R.string.split_archived), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ParticipantDetailRow(
    participant: SplitParticipantResult,
    result: SplitResult,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    anchorActionsRow: Boolean = false,
    onRecordPayment: () -> Unit,
    onShareReminder: (displayName: String) -> Unit,
    onMarkSettled: () -> Unit,
    onReopen: () -> Unit,
) {
    val c = Bt.colors
    val displayName = SplitDeletion.participantDisplayName(participant.name, participant.order) {
        res.getString(R.string.split_person_placeholder, it)
    }
    val avatarLabel = participant.name.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "${participant.order + 1}"
    val baseSub = res.getString(R.string.split_person_owed_received, money(participant.owed), money(participant.received))
    val subtitle = if (participant.excess.signum() > 0) "$baseSub (+${money(participant.excess)})" else baseSub

    val statusPill: @Composable () -> Unit = {
        if (participant.isSettled) {
            Row(
                Modifier.clip(CircleShape).background(c.accentSoft).padding(horizontal = 10.dp, vertical = 5.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(SfIcons.forName("checkmark.circle.fill"), null, tint = c.accent, modifier = Modifier.size(12.dp))
                Text(stringResource(R.string.split_settled), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accent, maxLines = 1)
            }
        } else {
            Box(Modifier.clip(CircleShape).background(c.plannedSoft).padding(horizontal = 10.dp, vertical = 5.dp)) {
                Text(money(participant.remaining), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = c.plannedText, maxLines = 1)
            }
        }
    }

    val avatar: @Composable () -> Unit = {
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(11.dp)).background(if (participant.isSettled) c.accentSoft else c.plannedSoft),
            contentAlignment = Alignment.Center,
        ) {
            Text(avatarLabel, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = if (participant.isSettled) c.accent else c.plannedText)
        }
    }

    Column(
        Modifier.fillMaxWidth().padding(16.dp).testTag("splitDetail_person_${participant.order}"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (largeFont) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    avatar()
                    Text(displayName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                }
                statusPill()
                Text(subtitle, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke)
            }
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                avatar()
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(displayName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                    Text(subtitle, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke)
                }
                statusPill()
            }
        }

        if (!result.isReadOnlyFuture && result.status != SplitStatus.ARCHIVED) {
            if (!participant.isSettled) {
                FlowRow(
                    modifier = Modifier.conditionalGuideAnchor(anchorActionsRow, GuideAnchorId.SPLIT_DETAIL_REGISTER_PAYMENT_ROW, cornerRadiusDp = 12f, paddingDp = 6f),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    // Registra incasso (verde pieno)
                    Box(
                        Modifier
                            .heightIn(min = 36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(c.accent)
                            .clickable(role = Role.Button, onClick = onRecordPayment)
                            .padding(horizontal = 10.dp)
                            .testTag("btn_splitDetail_recordPayment_${participant.order}"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(stringResource(R.string.split_record_payment), style = Typo.tabLabelActive, color = c.onAccent, maxLines = 1)
                    }
                    // Promemoria (share)
                    Row(
                        Modifier
                            .heightIn(min = 36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(c.paper)
                            .border(1.dp, c.fog, RoundedCornerShape(10.dp))
                            .clickable(role = Role.Button) { onShareReminder(displayName) }
                            .padding(horizontal = 9.dp)
                            .testTag("btn_splitDetail_reminder_${participant.order}"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Icon(SfIcons.forName("square.and.arrow.up"), null, tint = c.ink, modifier = Modifier.size(12.dp))
                        Text(stringResource(R.string.split_reminder), style = Typo.tabLabelActive, color = c.ink, maxLines = 1)
                    }
                    // Segna saldato
                    Row(
                        Modifier
                            .heightIn(min = 36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(c.paper)
                            .border(1.dp, c.fog, RoundedCornerShape(10.dp))
                            .clickable(role = Role.Button, onClick = onMarkSettled)
                            .padding(horizontal = 9.dp)
                            .testTag("btn_splitDetail_markSettled_${participant.order}"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Icon(SfIcons.forName("checkmark"), null, tint = c.ink, modifier = Modifier.size(12.dp))
                        Text(stringResource(R.string.split_mark_settled), style = Typo.tabLabelActive, color = c.ink, maxLines = 1)
                    }
                }
            } else if (participant.settledAt != null) {
                Row(
                    Modifier
                        .heightIn(min = 36.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(c.paper)
                        .border(1.dp, c.fog, RoundedCornerShape(10.dp))
                        .clickable(role = Role.Button, onClick = onReopen)
                        .padding(horizontal = 12.dp)
                        .testTag("btn_splitDetail_reopenPerson_${participant.order}"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                ) {
                    Icon(SfIcons.forName("arrow.counterclockwise"), null, tint = c.ink, modifier = Modifier.size(12.dp))
                    Text(stringResource(R.string.split_reopen), style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.ink)
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PaymentDetailRow(
    payment: SplitPaymentEntity,
    outcome: SplitPaymentOutcome?,
    participants: List<SplitParticipantResult>,
    txById: Map<String, TransactionEntity>,
    accounts: List<AccountEntity>,
    zone: ZoneId,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    onLongClick: (() -> Unit)?,
) {
    val c = Bt.colors
    val isOffset = payment.kind == SplitLimits.PAYMENT_KIND_OFFSET
    val linkedTx = payment.transactionId?.lowercase()?.let { txById[it] }
    val payerName = run {
        val pid = payment.participantId?.let { runCatching { UUID.fromString(it) }.getOrNull() }
        val p = pid?.let { id -> participants.firstOrNull { it.id == id } }
        if (p != null) SplitDeletion.participantDisplayName(p.name, p.order) { res.getString(R.string.split_person_placeholder, it) }
        else res.getString(R.string.split_other_payments)
    }
    val placeName = if (isOffset) {
        res.getString(R.string.split_offset)
    } else {
        linkedTx?.accountId?.let { accountName(accounts, it).takeIf { n -> n.isNotEmpty() } } ?: res.getString(R.string.conto)
    }
    val title = "$payerName · $placeName"
    val kindLabel = if (isOffset) res.getString(R.string.split_offset) else res.getString(R.string.split_payment_income_row)
    val dateStr = Instant.ofEpochMilli(payment.date).atZone(zone).toLocalDate()
        .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
    val parsedFallback = runCatching { BigDecimal(payment.amount.trim()) }.getOrDefault(BigDecimal.ZERO)
    val displayAmount = outcome?.effectiveAmount
        ?: linkedTx?.let { Amounts.fromCents(it.amountCents) }
        ?: parsedFallback
    val isEffective = outcome?.isEffective ?: (displayAmount.signum() > 0)
    val excess = outcome?.excess ?: BigDecimal.ZERO

    Row(
        Modifier
            .fillMaxWidth()
            .then(if (onLongClick != null) Modifier.combinedClickable(onClick = {}, onLongClick = onLongClick) else Modifier)
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .semantics(mergeDescendants = true) {}
            .testTag("splitDetail_payment_${payment.id}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(if (isOffset || !isEffective) c.divider else c.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                SfIcons.forName(if (isOffset) "arrow.left.arrow.right" else "arrow.uturn.down"),
                null,
                tint = if (isOffset || !isEffective) c.smoke else c.accent,
                modifier = Modifier.size(16.dp),
            )
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = Typo.rowName, color = if (isEffective) c.ink else c.smoke, maxLines = if (largeFont) 2 else 1, overflow = TextOverflow.Ellipsis)
            Text("$dateStr · $kindLabel", style = Typo.caption, color = c.smoke, maxLines = if (largeFont) 2 else 1, overflow = TextOverflow.Ellipsis)
            if (!isEffective) {
                Text(stringResource(R.string.split_payment_ignored_note), style = Typo.caption, color = c.plannedText)
            }
            if (excess.signum() > 0) {
                Box(
                    Modifier.padding(top = 2.dp).clip(RoundedCornerShape(8.dp)).background(c.plannedSoft).padding(horizontal = 8.dp, vertical = 3.dp),
                ) {
                    Text(
                        stringResource(R.string.split_payment_excess_badge, money(excess)),
                        style = Typo.caption.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"),
                        color = c.plannedText,
                    )
                }
            }
        }
        Text(
            "+${money(displayAmount)}",
            style = Typo.rowAmount,
            color = if (isOffset || !isEffective) c.smoke else c.accent,
            maxLines = 1,
            softWrap = false,
        )
    }
}

@Composable
private fun BottomActionsRow(
    result: SplitResult,
    largeFont: Boolean,
    onFix: () -> Unit,
    onEdit: () -> Unit,
    onSettleAll: () -> Unit,
    onReopen: () -> Unit,
    onArchive: () -> Unit,
    onRestore: () -> Unit,
) {
    val c = Bt.colors
    if (!result.isValid) {
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 46.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(c.accent)
                .clickable(role = Role.Button, onClick = onFix)
                .testTag("btn_splitDetail_fixBottom"),
            contentAlignment = Alignment.Center,
        ) {
            Text(stringResource(R.string.split_fix), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.onAccent)
        }
        return
    }

    data class TileSpec(val label: String, val icon: String, val bg: Color, val fg: Color, val border: Color?, val tag: String, val onClick: () -> Unit)

    val hasManualSettled = result.participants.any { it.settledAt != null }
    val editSpec = TileSpec(stringResource(R.string.modifica), "pencil", c.surface, c.ink, c.fog, "btn_splitDetail_edit", onEdit)
    val tiles = when (result.status) {
        SplitStatus.OPEN -> listOf(
            TileSpec(stringResource(R.string.split_settled), "checkmark", c.accentSoft, c.accent, null, "btn_splitDetail_settleAll", onSettleAll),
            TileSpec(stringResource(R.string.archivia), "archivebox", c.surface, c.ink, c.fog, "btn_splitDetail_archive", onArchive),
            editSpec,
        )
        SplitStatus.SETTLED -> buildList {
            if (hasManualSettled) add(TileSpec(stringResource(R.string.split_reopen), "arrow.counterclockwise", c.surface, c.ink, c.fog, "btn_splitDetail_reopen", onReopen))
            add(TileSpec(stringResource(R.string.archivia), "archivebox", c.surface, c.ink, c.fog, "btn_splitDetail_archive", onArchive))
            add(editSpec)
        }
        SplitStatus.ARCHIVED -> listOf(
            TileSpec(stringResource(R.string.ripristina), "arrow.uturn.left", c.accentSoft, c.accent, null, "btn_splitDetail_restore", onRestore),
            editSpec,
        )
    }

    if (largeFont) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            tiles.forEach { t -> ActionTile(t.label, t.icon, t.bg, t.fg, t.border, Modifier.fillMaxWidth().testTag(t.tag), t.onClick) }
        }
    } else {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            tiles.forEach { t -> ActionTile(t.label, t.icon, t.bg, t.fg, t.border, Modifier.weight(1f).testTag(t.tag), t.onClick) }
        }
    }
}

@Composable
private fun ActionTile(
    title: String,
    symbol: String,
    background: Color,
    foreground: Color,
    border: Color?,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier
            .heightIn(min = 46.dp)
            .clip(shape)
            .background(background)
            .then(if (border != null) Modifier.border(1.dp, border, shape) else Modifier)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        Icon(SfIcons.forName(symbol), null, tint = foreground, modifier = Modifier.size(14.dp))
        Text(title, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = foreground, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun InfoBanner(icon: String, title: String, message: String, fg: Color, bg: Color, border: Color) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(bg).border(1.dp, border, shape).padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(SfIcons.forName(icon), null, tint = fg, modifier = Modifier.padding(top = 2.dp).size(15.dp))
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = fg)
            Text(message, style = Typo.caption, color = fg)
        }
    }
}

@Composable
private fun ActionBanner(title: String, message: String, buttonLabel: String, buttonTag: String, onAction: () -> Unit) {
    val c = Bt.colors
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(c.dangerSoft).border(1.dp, c.danger.copy(alpha = 0.4f), shape).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, tint = c.danger, modifier = Modifier.padding(top = 2.dp).size(15.dp))
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(title, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.danger)
                Text(message, style = Typo.caption, color = c.danger)
            }
        }
        val btnShape = RoundedCornerShape(10.dp)
        Box(
            Modifier
                .heightIn(min = 36.dp)
                .clip(btnShape)
                .background(c.surface)
                .border(1.dp, c.danger.copy(alpha = 0.4f), btnShape)
                .clickable(role = Role.Button, onClick = onAction)
                .padding(horizontal = 12.dp)
                .testTag(buttonTag),
            contentAlignment = Alignment.Center,
        ) {
            Text(buttonLabel, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.danger)
        }
    }
}
