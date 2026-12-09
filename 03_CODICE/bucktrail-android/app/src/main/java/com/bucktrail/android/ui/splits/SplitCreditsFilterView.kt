package com.bucktrail.android.ui.splits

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
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.SplitCreditExpenseInfo
import com.bucktrail.android.domain.SplitCreditList
import com.bucktrail.android.domain.SplitCreditSegment
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitResult
import com.bucktrail.android.domain.creditList
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.MovementKind
import com.bucktrail.android.ui.components.MovementRow
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SwipeAction
import com.bucktrail.android.ui.components.SwipeableRow
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.screens.amountValue
import com.bucktrail.android.ui.screens.localDate
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** R-12: Regole azioni rapide nelle righe «Da Rimborsare». */
object SplitCreditsActions {
    /** «Pianificato / Conferma» disponibile solo per spese NON fisse. */
    fun canTogglePlanned(isFixed: Boolean): Boolean = !isFixed
}

/**
 * Contenuto del filtro «Da rimborsare» in Movimenti (progetto S-80 §6.2, mockup 10, parità con `SplitCreditsFilterView.swift`):
 * segmento Aperti · Saldati · Archiviati, barra «Da recuperare» con «Per persona» e lista delle spese divise.
 */
@Composable
fun SplitCreditsFilterView(
    splitIndex: SplitIndex,
    expensesById: Map<UUID, TransactionEntity>,
    query: String,
    currencyCode: String,
    hideBalance: Boolean,
    today: LocalDate,
    zone: ZoneId,
    segment: SplitCreditSegment,
    onSegmentChange: (SplitCreditSegment) -> Unit,
    onSelectSplit: (UUID) -> Unit,
    onShowPeople: () -> Unit,
    onEdit: ((TransactionEntity) -> Unit)? = null,
    onDelete: ((TransactionEntity) -> Unit)? = null,
    onToggleDone: ((TransactionEntity) -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    val res = LocalContext.current.resources
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    fun moneyText(value: BigDecimal): String =
        if (hideBalance) "•••• ${Fmt.currencySymbol(currencyCode)}" else Fmt.currency(value, currencyCode)

    val list: SplitCreditList = remember(splitIndex, expensesById, segment, query) {
        val info = expensesById.mapValues { (id, tx) ->
            SplitCreditExpenseInfo(
                id = id,
                name = tx.name,
                date = Instant.ofEpochMilli(tx.date),
                createdAt = Instant.ofEpochMilli(tx.createdAt),
            )
        }
        splitIndex.creditList(segment = segment, expenses = info, query = query)
    }

    Column(
        modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp)
            .padding(top = Dim.s.dp, bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp)
            .testTag("splitFilter_scroll"),
        verticalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        // Segmento Aperti · Saldati · Archiviati
        val segContainerShape = RoundedCornerShape(16.dp)
        val segmentButton: @Composable (SplitCreditSegment, Modifier) -> Unit = { seg, m ->
            val isSelected = seg == segment
            val count = list.count(seg)
            val baseLabel = stringResource(
                when (seg) {
                    SplitCreditSegment.OPEN -> R.string.split_segment_open
                    SplitCreditSegment.SETTLED -> R.string.split_segment_settled
                    SplitCreditSegment.ARCHIVED -> R.string.split_segment_archived
                },
            )
            val title = if (isSelected && count > 0) "$baseLabel · $count" else baseLabel
            Box(
                m
                    .heightIn(min = 40.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (isSelected) c.surface else Color.Transparent)
                    .clickable(role = Role.Tab) { onSegmentChange(seg) }
                    .semantics { selected = isSelected }
                    .padding(horizontal = 6.dp)
                    .testTag("splitFilter_segment_${seg.raw}"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    title,
                    style = Typo.secondary.copy(fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium, fontFeatureSettings = "tnum"),
                    color = if (isSelected) c.ink else c.smoke,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        if (largeFont) {
            Column(
                Modifier.fillMaxWidth().clip(segContainerShape).background(c.fog.copy(alpha = 0.7f)).padding(4.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                SplitCreditSegment.entries.forEach { seg -> segmentButton(seg, Modifier.fillMaxWidth()) }
            }
        } else {
            Row(
                Modifier.fillMaxWidth().clip(segContainerShape).background(c.fog.copy(alpha = 0.7f)).padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                SplitCreditSegment.entries.forEach { seg -> segmentButton(seg, Modifier.weight(1f)) }
            }
        }

        // Barra totale «Da recuperare» + «Per persona»
        if (segment == SplitCreditSegment.OPEN && list.openTotal.signum() > 0) {
            val bannerShape = RoundedCornerShape(18.dp)
            val amountBlock: @Composable (Modifier) -> Unit = { m ->
                Column(m, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        stringResource(R.string.split_to_recover).uppercase(),
                        style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                        color = c.plannedText,
                        maxLines = 1,
                    )
                    FitText(
                        moneyText(list.openTotal),
                        Typo.heroAmountXs,
                        c.plannedText,
                        Modifier.testTag("splitFilter_total"),
                        minScale = 0.5f,
                    )
                }
            }
            val peopleBtn: @Composable () -> Unit = {
                Row(
                    Modifier
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(c.accentSoft)
                        .clickable(role = Role.Button, onClick = onShowPeople)
                        .padding(horizontal = 14.dp)
                        .testTag("splitFilter_perPerson"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(SfIcons.forName("person.2.fill"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.split_per_person_summary), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.accent, maxLines = 1)
                    Icon(SfIcons.forName("chevron.right"), null, tint = c.accent, modifier = Modifier.size(13.dp))
                }
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(bannerShape)
                    .background(c.plannedSoft)
                    .border(1.dp, c.planned.copy(alpha = 0.35f), bannerShape)
                    .padding(horizontal = 18.dp, vertical = 14.dp)
                    .testTag("splitFilter_banner"),
            ) {
                if (largeFont) {
                    Column(verticalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                        amountBlock(Modifier.fillMaxWidth())
                        peopleBtn()
                    }
                } else {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                        amountBlock(Modifier.weight(1f))
                        peopleBtn()
                    }
                }
            }
        }

        // Lista o stato vuoto
        if (list.results.isEmpty()) {
            val emptyTitleRes = when (segment) {
                SplitCreditSegment.OPEN -> R.string.guide_empty_splits_open_title
                SplitCreditSegment.SETTLED -> R.string.split_filter_empty_settled
                SplitCreditSegment.ARCHIVED -> R.string.split_filter_empty_archived
            }
            val emptyBodyRes = when (segment) {
                SplitCreditSegment.OPEN -> R.string.guide_empty_splits_open_body
                else -> R.string.split_filter_empty_subtitle
            }
            Spacer(Modifier.height(16.dp))
            EmptyState(
                icon = SfIcons.forName("person.2"),
                title = stringResource(emptyTitleRes),
                subtitle = stringResource(emptyBodyRes),
            )
        } else {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(c.surface)
                    .testTag("splitFilter_list"),
            ) {
                list.results.forEachIndexed { offset, result: SplitResult ->
                    val expense = expensesById[result.expenseTransactionId] ?: return@forEachIndexed
                    if (offset > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                    val presentation = remember(expense.id, splitIndex, hideBalance, currencyCode) {
                        SplitRowPresentation.make(expense.id, splitIndex, res, ::moneyText)
                    }
                    val allowPlanToggle = SplitCreditsActions.canTogglePlanned(expense.isFixed) && onToggleDone != null
                    val planned = !expense.isDone
                    var menuOpen by remember(expense.id) { mutableStateOf(false) }

                    val leadingSwipe = when {
                        allowPlanToggle -> if (planned) {
                            SwipeAction(stringResource(R.string.conferma), SfIcons.forName("checkmark.circle.fill"), c.accent, c.onAccent)
                        } else {
                            SwipeAction(stringResource(R.string.pianificato), SfIcons.forName("clock"), c.smoke, c.surface)
                        }
                        onEdit != null -> SwipeAction(stringResource(R.string.modifica), SfIcons.forName("pencil"), c.ink, c.paper)
                        else -> null
                    }
                    val onLeadingSwipe: () -> Unit = {
                        when {
                            allowPlanToggle -> onToggleDone?.invoke(expense)
                            onEdit != null -> onEdit(expense)
                        }
                    }

                    SwipeableRow(
                        deleteAction = if (onDelete != null) {
                            SwipeAction(stringResource(R.string.elimina), SfIcons.forName("trash"), c.danger, c.onAccent)
                        } else null,
                        onDelete = { onDelete?.invoke(expense); false },
                        toggleAction = leadingSwipe,
                        onToggle = onLeadingSwipe,
                        extraTrailingAction = if (!expense.isFixed && onEdit != null) {
                            SwipeAction(stringResource(R.string.modifica), SfIcons.forName("pencil"), c.ink, c.paper)
                        } else null,
                        onExtraTrailingAction = { onEdit?.invoke(expense) },
                    ) {
                        Box {
                            MovementRow(
                                title = expense.name,
                                meta = Fmt.dayMonth(expense.localDate(zone), today, res),
                                amount = moneyText(expense.amountValue()),
                                kind = MovementKind.Expense,
                                categoryName = expense.category,
                                categoryIcon = OverduePlannedMovements.resolvedCategoryIcon(expense),
                                planned = planned,
                                compact = true,
                                splitPresentation = presentation,
                                onClick = { onSelectSplit(result.splitId) },
                                onLongClick = { if (onEdit != null || onDelete != null || allowPlanToggle) menuOpen = true },
                                modifier = Modifier
                                    .testTag("splitFilter_row_${expense.name}")
                                    .semantics {
                                        customActions = buildList {
                                            if (onEdit != null) add(CustomAccessibilityAction(res.getString(R.string.modifica)) { onEdit(expense); true })
                                            if (allowPlanToggle) add(CustomAccessibilityAction(res.getString(if (planned) R.string.conferma else R.string.pianificato)) { onToggleDone?.invoke(expense); true })
                                            if (onDelete != null) add(CustomAccessibilityAction(res.getString(R.string.elimina)) { onDelete(expense); true })
                                        }
                                    },
                            )
                            DropdownMenu(menuOpen, { menuOpen = false }) {
                                if (onEdit != null) {
                                    DropdownMenuItem(
                                        text = { Text(stringResource(R.string.modifica)) },
                                        leadingIcon = { Icon(SfIcons.forName("pencil"), null, modifier = Modifier.size(18.dp)) },
                                        onClick = { menuOpen = false; onEdit(expense) },
                                        modifier = Modifier.testTag("btn_splitFilterEdit"),
                                    )
                                }
                                if (allowPlanToggle) {
                                    DropdownMenuItem(
                                        text = { Text(stringResource(if (planned) R.string.conferma else R.string.pianificato)) },
                                        leadingIcon = { Icon(SfIcons.forName(if (planned) "checkmark.circle.fill" else "clock"), null, modifier = Modifier.size(18.dp)) },
                                        onClick = { menuOpen = false; onToggleDone?.invoke(expense) },
                                        modifier = Modifier.testTag("btn_splitFilterToggleDone"),
                                    )
                                }
                                if (onDelete != null) {
                                    DropdownMenuItem(
                                        text = { Text(stringResource(R.string.elimina), color = c.danger) },
                                        leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) },
                                        onClick = { menuOpen = false; onDelete(expense) },
                                        modifier = Modifier.testTag("btn_splitFilterDelete"),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
