package com.bucktrail.android.ui.splits

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitPersonCreditItem
import com.bucktrail.android.domain.SplitPersonSummary
import com.bucktrail.android.domain.SplitShareText
import com.bucktrail.android.domain.distinctSplitCount
import com.bucktrail.android.domain.personSummaries
import com.bucktrail.android.domain.totalRemaining
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.CategoryIconBox
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.HeroCard
import com.bucktrail.android.ui.components.SectionLabel
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.dashedBorder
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

/**
 * Riepilogo «Per persona» dei crediti aperti (progetto S-80 §6.6, mockup 09, parità con `SplitPeopleView.swift`).
 * Raggruppa per nome normalizzato; le persone senza nome restano per spesa.
 */
@Composable
fun SplitPeopleScreen(
    data: AppData,
    today: LocalDate,
    zone: ZoneId,
    onSelectSplit: (UUID) -> Unit,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val context = LocalContext.current
    val res = context.resources
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val currency = data.prefs.currencyCode
    val hidden = data.prefs.hideBalance
    val splitIndex = data.splitIndex

    fun moneyText(value: BigDecimal): String =
        if (hidden) "•••• ${Fmt.currencySymbol(currency)}" else Fmt.currency(value, currency)

    val expensesById = remember(splitIndex, data.ledger.transactions) {
        val expenseIds = splitIndex.primarySplitIdByExpenseId.keys
        data.ledger.transactions.mapNotNull { tx ->
            val id = runCatching { UUID.fromString(tx.id) }.getOrNull() ?: return@mapNotNull null
            if (id in expenseIds) id to tx else null
        }.toMap()
    }
    val summaries = remember(splitIndex, expensesById) {
        splitIndex.personSummaries(existingExpenseIds = expensesById.keys)
    }
    val named = remember(summaries) { summaries.filter { it.isNamed } }
    val unnamed = remember(summaries) { summaries.filter { !it.isNamed } }

    var expandedId by remember { mutableStateOf<String?>(null) }
    var initialized by remember { mutableStateOf(false) }
    LaunchedEffect(named) {
        if (!initialized) {
            initialized = true
            expandedId = named.firstOrNull()?.id
        }
    }

    fun shareLines(summary: SplitPersonSummary): List<SplitShareText.Line> =
        summary.items.mapNotNull { item ->
            val expense = expensesById[item.expenseTransactionId] ?: return@mapNotNull null
            SplitShareText.Line(
                expenseName = expense.name,
                expenseDate = Instant.ofEpochMilli(expense.date),
                remaining = item.remaining,
            )
        }

    fun shareFor(personName: String, summary: SplitPersonSummary) {
        // Il testo condiviso include sempre l'importo reale (§6.7), anche con «oscura importi» acceso.
        val msg = SplitShareText.message(
            personName = personName,
            lines = shareLines(summary),
            templates = SplitShareIntent.templates(res),
            zone = zone,
        ) { Fmt.currency(it, currency) }
        SplitShareIntent.shareText(context, msg)
    }

    SheetPage(
        title = stringResource(R.string.split_per_person_summary),
        onDismiss = onClose,
        leading = {
            BarAction(stringResource(R.string.chiudi), onClose, pill = false, color = c.smoke, modifier = Modifier.testTag("btn_splitPeople_close"))
        },
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(top = Dim.s.dp, bottom = Dim.xxl.dp)
                .testTag("splitPeople_scroll"),
            verticalArrangement = Arrangement.spacedBy(Dim.m.dp),
        ) {
            if (summaries.isEmpty()) {
                Spacer(Modifier.height(24.dp))
                EmptyState(
                    icon = SfIcons.forName("person.2"),
                    title = stringResource(R.string.split_people_empty_title),
                    subtitle = stringResource(R.string.split_people_empty_subtitle),
                )
            } else {
                // Hero scuro
                val total = summaries.totalRemaining()
                val splitCount = summaries.distinctSplitCount()
                val peopleText = pluralStringResource(R.plurals.split_people_count, summaries.size, summaries.size)
                val creditsText = pluralStringResource(R.plurals.split_open_expenses_count, splitCount, splitCount)
                HeroCard(
                    modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.testTag("splitPeople_hero"),
                    radius = 22.dp,
                    padding = 20.dp,
                ) {
                    val amountCol: @Composable (Modifier) -> Unit = { m ->
                        Column(m, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(stringResource(R.string.split_people_total_title), style = Typo.secondary, color = c.heroSecondary)
                            FitText(moneyText(total), Typo.heroAmount, c.heroPlanned, Modifier.testTag("splitPeople_total"), minScale = 0.5f)
                        }
                    }
                    val countsCol: @Composable (Alignment.Horizontal) -> Unit = { align ->
                        Column(horizontalAlignment = align, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(peopleText, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.heroText)
                            Text(creditsText, style = Typo.secondary, color = c.heroSecondary)
                        }
                    }
                    if (largeFont) {
                        Column(verticalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                            amountCol(Modifier.fillMaxWidth())
                            countsCol(Alignment.Start)
                        }
                    } else {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                            amountCol(Modifier.weight(1f))
                            countsCol(Alignment.End)
                        }
                    }
                }

                // Raggruppati per nome
                if (named.isNotEmpty()) {
                    SectionLabel(stringResource(R.string.split_people_grouped_header), Modifier.padding(top = Dim.s.dp, start = 4.dp, end = 4.dp))
                    named.forEach { summary ->
                        val isExpanded = expandedId == summary.id
                        NamedPersonCard(
                            summary = summary,
                            isExpanded = isExpanded,
                            expensesById = expensesById,
                            today = today,
                            zone = zone,
                            res = res,
                            money = ::moneyText,
                            largeFont = largeFont,
                            onToggle = { expandedId = if (isExpanded) null else summary.id },
                            onSelectSplit = onSelectSplit,
                            onShare = { shareFor(summary.displayName, summary) },
                        )
                    }
                }

                // Senza nome (per spesa)
                if (unnamed.isNotEmpty()) {
                    SectionLabel(stringResource(R.string.split_people_unnamed_header), Modifier.padding(top = Dim.s.dp, start = 4.dp, end = 4.dp))
                    unnamed.forEach { summary ->
                        val item = summary.items.first()
                        val displayName = SplitDeletion.participantDisplayName("", item.participantOrder) {
                            res.getString(R.string.split_person_placeholder, it)
                        }
                        UnnamedPersonCard(
                            summary = summary,
                            displayName = displayName,
                            expense = expensesById[item.expenseTransactionId],
                            today = today,
                            zone = zone,
                            res = res,
                            money = ::moneyText,
                            largeFont = largeFont,
                            onSelectSplit = { onSelectSplit(item.splitId) },
                            onShare = { shareFor(displayName, summary) },
                        )
                    }
                }

                // Anteprima promemoria (rispetta hideBalance)
                val target = summaries.firstOrNull { it.id == expandedId } ?: summaries.firstOrNull()
                if (target != null) {
                    val targetName = if (target.isNamed) {
                        target.displayName
                    } else {
                        SplitDeletion.participantDisplayName("", target.items.firstOrNull()?.participantOrder ?: 0) {
                            res.getString(R.string.split_person_placeholder, it)
                        }
                    }
                    val previewMsg = SplitShareText.message(
                        personName = targetName,
                        lines = shareLines(target),
                        templates = SplitShareIntent.templates(res),
                        zone = zone,
                        money = ::moneyText,
                    )
                    val previewLabel = stringResource(R.string.split_people_preview_label)
                    Box(
                        Modifier
                            .padding(top = Dim.s.dp)
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(c.surface.copy(alpha = 0.6f))
                            .dashedBorder(c.fog, 16.dp, 4.dp, 3.dp, 1.2.dp)
                            .padding(14.dp)
                            .semantics(mergeDescendants = true) {}
                            .testTag("splitPeople_preview"),
                    ) {
                        Text(
                            buildAnnotatedString {
                                pushStyle(SpanStyle(fontWeight = FontWeight.Bold, color = c.ink))
                                append(previewLabel)
                                pop()
                                append(" «")
                                append(previewMsg)
                                append("»")
                            },
                            style = Typo.secondary,
                            color = c.ink,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NamedPersonCard(
    summary: SplitPersonSummary,
    isExpanded: Boolean,
    expensesById: Map<UUID, TransactionEntity>,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    onToggle: () -> Unit,
    onSelectSplit: (UUID) -> Unit,
    onShare: () -> Unit,
) {
    val c = Bt.colors
    val cardShape = RoundedCornerShape(20.dp)
    val stateLabel = stringResource(if (isExpanded) R.string.split_state_open else R.string.split_state_closed)
    val singleDetail = if (!isExpanded && summary.items.size == 1) {
        expensesById[summary.items.first().expenseTransactionId]?.let { exp ->
            "${exp.name} · ${Fmt.dayMonth(exp.localDate(zone), today, res)}"
        }
    } else null

    val amountStr = money(summary.totalRemaining)
    val owesFull = pluralStringResource(
        R.plurals.split_person_owes_count,
        summary.items.size,
        summary.displayName,
        amountStr,
        summary.items.size,
    )
    val owesAnnotated = remember(owesFull, amountStr, c.plannedText, c.smoke) {
        buildAnnotatedString {
            append(owesFull)
            addStyle(SpanStyle(color = c.smoke), 0, owesFull.length)
            val idx = owesFull.indexOf(amountStr)
            if (idx >= 0) {
                addStyle(SpanStyle(color = c.plannedText, fontWeight = FontWeight.SemiBold), idx, idx + amountStr.length)
            }
        }
    }

    Column(
        Modifier
            .fillMaxWidth()
            .clip(cardShape)
            .background(c.surface)
            .then(if (isExpanded) Modifier.border(1.dp, c.planned.copy(alpha = 0.35f), cardShape) else Modifier)
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
            Row(
                Modifier
                    .weight(1f)
                    .clickable(role = Role.Button, onClick = onToggle)
                    .semantics(mergeDescendants = true) { stateDescription = stateLabel }
                    .testTag("splitPeople_person_${summary.displayName}"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
            ) {
                PersonAvatar(summary.displayName.take(1).uppercase(), named = true)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        summary.displayName,
                        style = Typo.sectionTitle,
                        color = c.ink,
                        maxLines = if (largeFont) 3 else 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(owesAnnotated, style = Typo.secondary.copy(fontFeatureSettings = "tnum"))
                    if (singleDetail != null) {
                        Text(singleDetail, style = Typo.caption, color = c.smoke, maxLines = if (largeFont) 3 else 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            ShareIconButton(
                description = stringResource(R.string.split_reminder),
                modifier = Modifier.testTag("btn_splitPeople_share_${summary.displayName}"),
                onClick = onShare,
            )
        }

        AnimatedVisibility(visible = isExpanded, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(c.divider))
                summary.items.forEach { item ->
                    val expense = expensesById[item.expenseTransactionId] ?: return@forEach
                    PersonExpenseSubRow(
                        item = item,
                        expense = expense,
                        today = today,
                        zone = zone,
                        res = res,
                        money = money,
                        largeFont = largeFont,
                        onClick = { onSelectSplit(item.splitId) },
                    )
                }
            }
        }
    }
}

@Composable
private fun PersonExpenseSubRow(
    item: SplitPersonCreditItem,
    expense: TransactionEntity,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val subtitle = res.getString(
        R.string.split_people_item_subtitle,
        Fmt.dayMonth(expense.localDate(zone), today, res),
        money(expense.amountValue()),
    )
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(c.paper)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .padding(12.dp)
            .testTag("splitPeople_item_${expense.name}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        if (!largeFont) {
            CategoryIconBox(OverduePlannedMovements.resolvedCategoryIcon(expense), expense.category, size = 38.dp, radius = 12.dp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(expense.name, style = Typo.rowName, color = c.ink, maxLines = if (largeFont) 3 else 1, overflow = TextOverflow.Ellipsis)
            Text(subtitle, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke, maxLines = if (largeFont) 3 else 1, overflow = TextOverflow.Ellipsis)
            if (largeFont) {
                Text(money(item.remaining), style = Typo.rowAmount, color = c.plannedText)
            }
        }
        if (!largeFont) {
            Text(money(item.remaining), style = Typo.rowAmount, color = c.plannedText, maxLines = 1, softWrap = false)
        }
        Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(14.dp))
    }
}

@Composable
private fun UnnamedPersonCard(
    summary: SplitPersonSummary,
    displayName: String,
    expense: TransactionEntity?,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    onSelectSplit: () -> Unit,
    onShare: () -> Unit,
) {
    val c = Bt.colors
    val item = summary.items.first()
    val avatarText = res.getString(R.string.split_person_avatar, item.participantOrder + 1)
    val subtitle = expense?.let { "${it.name} · ${Fmt.dayMonth(it.localDate(zone), today, res)}" } ?: ""

    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(c.surface)
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
    ) {
        Row(
            Modifier
                .weight(1f)
                .clickable(role = Role.Button, onClick = onSelectSplit)
                .semantics(mergeDescendants = true) {}
                .testTag("splitPeople_unnamed_${item.participantOrder}_${expense?.name.orEmpty()}"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
        ) {
            PersonAvatar(avatarText, named = false)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(displayName, style = Typo.sectionTitle, color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(subtitle, style = Typo.secondary, color = c.smoke, maxLines = if (largeFont) 3 else 2, overflow = TextOverflow.Ellipsis)
                if (largeFont) {
                    Text(money(item.remaining), style = Typo.rowAmount, color = c.plannedText)
                }
            }
            if (!largeFont) {
                Text(money(item.remaining), style = Typo.sectionTitle.copy(fontFeatureSettings = "tnum"), color = c.plannedText, maxLines = 1, softWrap = false)
            }
        }
        ShareIconButton(
            description = stringResource(R.string.split_reminder),
            modifier = Modifier.testTag("btn_splitPeople_share_unnamed_${item.participantOrder}"),
            onClick = onShare,
        )
    }
}

@Composable
private fun PersonAvatar(text: String, named: Boolean) {
    val c = Bt.colors
    Box(
        Modifier
            .size(48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (named) c.plannedSoft else c.paper),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = Typo.sectionTitle, color = if (named) c.plannedText else c.smoke, maxLines = 1)
    }
}

@Composable
private fun ShareIconButton(description: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        modifier
            .size(48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(c.accentSoft)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Icon(SfIcons.forName("square.and.arrow.up"), null, tint = c.accent, modifier = Modifier.size(18.dp))
    }
}
