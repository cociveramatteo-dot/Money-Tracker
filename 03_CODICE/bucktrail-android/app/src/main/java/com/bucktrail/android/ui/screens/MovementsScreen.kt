package com.bucktrail.android.ui.screens

import androidx.compose.ui.focus.focusRequester
import com.bucktrail.android.ui.TransferPresentation
import com.bucktrail.android.ui.components.FitText
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.RecurringOps
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.ListSorting
import com.bucktrail.android.domain.MovementSortKey
import com.bucktrail.android.domain.Occurrence
import com.bucktrail.android.domain.SortSpec
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.RecurrenceCalculator
import com.bucktrail.android.domain.TransactionFiltering
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.MovementItem
import com.bucktrail.android.ui.MovementListLayout
import com.bucktrail.android.ui.MovementSection
import com.bucktrail.android.ui.MovementSectionFilter
import com.bucktrail.android.ui.MovementSectionTotals
import com.bucktrail.android.ui.statsSignedAmount
import com.bucktrail.android.ui.MovementTotalsBlock
import com.bucktrail.android.ui.MovementTotalsKind
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.MovementKind
import com.bucktrail.android.ui.components.MovementRow
import com.bucktrail.android.ui.components.RoundIconButton
import com.bucktrail.android.ui.components.SecondaryChip
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.PlainIconButton
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.TypeChip
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideEmptyStateView
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
import com.bucktrail.android.ui.guide.GuideTipId
import com.bucktrail.android.ui.guide.conditionalGuideAnchor
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale
import java.util.UUID
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.SplitCreditSegment
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.ui.splits.SplitCreditsFilterView

/** Azioni delle schermate lista movimenti. */
class MovementActions(
    val onEdit: (TransactionEntity) -> Unit, val onDelete: (TransactionEntity) -> Unit, val onToggleDone: (TransactionEntity) -> Unit,
    val onSetFilters: (String, String, Boolean) -> Unit, val onSettings: () -> Unit,
    /** Apre l'editor della serie da una copia generata (menu «Ricorrenza», elimina di una copia). */
    val onRecurrence: (TransactionEntity) -> Unit = {},
    /** Apre l'editor da una serie programmata o da un'occorrenza virtuale. */
    val onSelectRule: (RecurringOps.Selection) -> Unit = {},
    val onOpenSplit: (UUID) -> Unit = {},
    val onOpenSplitPeople: () -> Unit = {},
    val onMarkForReimbursement: (TransactionEntity) -> Unit = {},
    val onPostpone: (TransactionEntity) -> Unit = {},
)

/** Movimenti (§4.2 + S-80 §6.2): ricerca, chip tipo (inclusi «Da rimborsare» e «Ricorrenti»), mese/categoria, filtri avanzati, «In arrivo» in cima, gruppi per giorno con swipe. */
@Composable
fun MovementsScreen(
    data: AppData,
    today: LocalDate,
    zone: ZoneId,
    actions: MovementActions,
    onSearchActiveChange: (Boolean) -> Unit = {},
    requestedSection: MovementSection? = null,
    onConsumeRequestedSection: () -> Unit = {},
    onAddMovement: () -> Unit = {},
    requestedShortcut: com.bucktrail.android.ui.shortcuts.TabShortcut? = null,
    onConsumeShortcut: () -> Unit = {},
    isPaywallOpen: Boolean = false,
    isModalSheetOpen: Boolean = false,
) {
    val c = Bt.colors
    val res = LocalContext.current.resources
    val ledger = data.ledger
    val hidden = data.prefs.hideBalance
    val currency = data.prefs.currencyCode
    var query by rememberSaveable { mutableStateOf("") }
    var section by rememberSaveable { mutableStateOf(MovementSection.All) }
    var creditSegment by rememberSaveable { mutableStateOf(SplitCreditSegment.OPEN) }
    var monthOffset by rememberSaveable { mutableIntStateOf(0) }
    var category by rememberSaveable { mutableStateOf<String?>(null) }
    var fromDay by rememberSaveable { mutableLongStateOf(today.minusMonths(1).toEpochDay()) }
    var toDay by rememberSaveable { mutableLongStateOf(today.toEpochDay()) }
    var showFilters by rememberSaveable { mutableStateOf(false) }
    // Scorciatoie «Spese/Entrate fisse del mese»: fra le fisse, solo quel verso.
    var fixedDirection by rememberSaveable { mutableStateOf<String?>(null) }
    val searchFocus = remember { androidx.compose.ui.focus.FocusRequester() }
    var monthMenu by remember { mutableStateOf(false) }
    var categoryMenu by remember { mutableStateOf(false) }
    val locale = Locale.getDefault()
    val month = YearMonth.from(today).plusMonths(monthOffset.toLong())
    val prefs = data.prefs
    val advancedCount = TransactionFiltering.activeCount(prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates)
    val ruleIds = remember(ledger.rules) { ledger.rules.map { it.id.lowercase() }.toSet() }

    androidx.compose.runtime.LaunchedEffect(requestedSection) {
        if (requestedSection != null) {
            query = ""
            onSearchActiveChange(false)
            creditSegment = SplitCreditSegment.OPEN
            section = requestedSection
            onConsumeRequestedSection()
        }
    }

    androidx.compose.runtime.LaunchedEffect(requestedShortcut) {
        val shortcut = requestedShortcut ?: return@LaunchedEffect
        query = ""
        onSearchActiveChange(false)
        category = null
        monthOffset = 0
        fixedDirection = null
        when (shortcut) {
            com.bucktrail.android.ui.shortcuts.TabShortcut.FixedExpenses, com.bucktrail.android.ui.shortcuts.TabShortcut.FixedIncome -> {
                section = MovementSection.Fixed
                fixedDirection = if (shortcut == com.bucktrail.android.ui.shortcuts.TabShortcut.FixedExpenses) com.bucktrail.android.domain.Amounts.TYPE_EXPENSE else com.bucktrail.android.domain.Amounts.TYPE_INCOME
                actions.onSetFilters("", "", false)
            }
            com.bucktrail.android.ui.shortcuts.TabShortcut.Search -> {
                section = MovementSection.All
                // La tastiera sale dopo che il pannello è sceso.
                kotlinx.coroutines.delay(250)
                searchFocus.requestFocus()
            }
            else -> section = MovementSection.All
        }
        onConsumeShortcut()
    }
    val directionFilter = fixedDirection.takeIf { section == MovementSection.Fixed }

    val rowLookup = remember(ledger.splits, ledger.splitPayments, ledger.transactions) {
        val txIds = ledger.transactions.mapNotNull { runCatching { UUID.fromString(it.id) }.getOrNull() }.toSet()
        SplitDeletion.RowLookup(
            splits = ledger.splits.mapNotNull { it.toSnapshot() },
            payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
            transactionIds = txIds,
        )
    }

    val transferIndex = remember(ledger.transactions, zone) { TransferPresentation.Index(ledger.transactions, zone) }
    val transferAccounts = remember(ledger.accounts) { ledger.accounts.associateBy { it.id } }
    val transferLabel = stringResource(R.string.trasferimento)
    val filtered = remember(ledger.transactions, ruleIds, query, section, month, category, prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates, fromDay, toDay, zone, transferIndex, transferAccounts, transferLabel, directionFilter) {
        val matching = MovementSectionFilter.filterTransactions(
            transactions = ledger.transactions,
            section = section,
            ruleIds = ruleIds,
            query = query,
            month = month,
            category = category,
            minText = prefs.txFilterMin,
            maxText = prefs.txFilterMax,
            useDates = prefs.txFilterUseDates,
            from = LocalDate.ofEpochDay(fromDay),
            to = LocalDate.ofEpochDay(toDay),
            zone = zone,
            searchableName = { transaction ->
                transferIndex.presentationFor(transaction)?.let {
                    "${it.customTitle ?: transferLabel} ${it.route(transferAccounts)}"
                } ?: transaction.name
            },
        )
        transferIndex.oneRowPerTransfer(matching.filter { directionFilter == null || it.type == directionFilter })
    }
    val isFutureMonth = month.isAfter(YearMonth.from(today))
    val virtual = remember(ledger.rules, ledger.transactions, month, today, zone, category, query, section, prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates, fromDay, toDay, directionFilter) {
        if (!isFutureMonth || ledger.rules.isEmpty()) emptyList() else {
            val calc = RecurrenceCalculator(zone)
            val start = month.atDay(1).atTime(0, 0).atZone(zone).toInstant()
            val end = month.plusMonths(1).atDay(1).atTime(0, 0).atZone(zone).toInstant()
            val realIds = ledger.transactions.map { it.id }.toSet()
            val allMonthVirtuals = ledger.rules.flatMap { r -> calc.occurrences(r.toSnapshot(), start, end).map { r to it } }
            MovementSectionFilter.filterVirtual(
                occurrences = allMonthVirtuals,
                realIds = realIds,
                section = section,
                query = query,
                category = category,
                minText = prefs.txFilterMin,
                maxText = prefs.txFilterMax,
                useDates = prefs.txFilterUseDates,
                from = LocalDate.ofEpochDay(fromDay),
                to = LocalDate.ofEpochDay(toDay),
                zone = zone,
            ).filter { directionFilter == null || it.second.type == directionFilter }
        }
    }
    val layout = remember(filtered, virtual, isFutureMonth, zone) {
        MovementListLayout.make(filtered, virtual, isFutureMonth, zone)
    }
    val overdueDelay = com.bucktrail.android.ui.OverdueConfirmDelay.fromRaw(prefs.overdueConfirmDelay)
    val overdue = remember(ledger.transactions, ledger.accounts, ruleIds, query, section, monthOffset, category, prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates, today, zone, overdueDelay, directionFilter) {
        if (monthOffset != 0 || query.isNotBlank() || prefs.txFilterUseDates) emptyList()
        else {
            val archivedIds = ledger.accounts.filter { it.isArchived }.map { it.id }.toSet()
            val base = com.bucktrail.android.ui.OverduePlannedMovements.matchingSection(
                com.bucktrail.android.ui.OverduePlannedMovements.list(ledger.transactions, today, zone, archivedIds, overdueDelay),
                section,
                ruleIds,
            )
            val minCents = com.bucktrail.android.domain.Amounts.parse(prefs.txFilterMin)?.let { com.bucktrail.android.domain.Amounts.toCents(it) }
            val maxCents = com.bucktrail.android.domain.Amounts.parse(prefs.txFilterMax)?.let { com.bucktrail.android.domain.Amounts.toCents(it) }
            base.filter { t ->
                (directionFilter == null || t.type == directionFilter) &&
                (category == null || t.category == category) &&
                    (minCents == null || t.amountCents >= minCents) &&
                    (maxCents == null || t.amountCents <= maxCents)
            }
        }
    }
    var sortSpec by remember { mutableStateOf(SortSpec.defaultMovements()) }
    val splitIndex = data.splitIndex
    val totals = remember(filtered, virtual, splitIndex) {
        MovementSectionTotals.compute(filtered, virtual.map { it.second }, splitIndex)
    }
    val totalsKind = when (section) {
        MovementSection.All, MovementSection.ToReimburse -> MovementTotalsKind.All
        MovementSection.Fixed -> MovementTotalsKind.Fixed
        MovementSection.Transfer -> MovementTotalsKind.Transfer
        MovementSection.Expense -> MovementTotalsKind.Expense
        MovementSection.Income -> MovementTotalsKind.Income
        MovementSection.Recurring -> MovementTotalsKind.Recurring
    }

    val isRecurringSection = section == MovementSection.Recurring
    val rowTap: (TransactionEntity) -> Unit = { t -> if (isRecurringSection) actions.onRecurrence(t) else actions.onEdit(t) }
    val seriesDelete: (TransactionEntity) -> Unit = { t -> if (t.templateId.lowercase() in ruleIds) actions.onRecurrence(t) else actions.onDelete(t) }

    Column(Modifier.fillMaxSize()) {
        PageHeader(stringResource(R.string.movimenti)) {
            RoundIconButton(SfIcons.forName("line.3.horizontal.decrease"), stringResource(R.string.filtri), { showFilters = true }, Modifier.guideAnchor(GuideAnchorId.MOVEMENTS_ADVANCED_FILTER, cornerRadiusDp = 16f, paddingDp = 5f).testTag("btn_advancedFilter"), badge = advancedCount)
            PlainIconButton("gearshape", stringResource(R.string.impostazioni), actions.onSettings, Modifier.testTag("btn_openSettings"))
        }
        // Ricerca
        Row(
            Modifier.padding(horizontal = Dim.cardMargin.dp).fillMaxWidth().heightIn(min = 46.dp).guideAnchor(GuideAnchorId.MOVEMENTS_SEARCH_FIELD, cornerRadiusDp = 16f, paddingDp = 4f).clip(RoundedCornerShape(16.dp)).background(c.surface)
                .border(1.dp, c.fog, RoundedCornerShape(16.dp)).padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(SfIcons.forName("magnifyingglass"), null, tint = c.smoke, modifier = Modifier.size(18.dp))
            Box(Modifier.weight(1f)) {
                if (query.isEmpty()) Text(stringResource(R.string.cerca_per_nome), style = Typo.secondary.copy(fontSize = androidx.compose.ui.unit.TextUnit(15f, androidx.compose.ui.unit.TextUnitType.Sp)), color = c.smoke)
                BasicTextField(
                    query, { query = it; onSearchActiveChange(it.isNotEmpty()) }, singleLine = true,
                    textStyle = Typo.rowName.copy(color = c.ink, fontWeight = FontWeight.Normal), cursorBrush = SolidColor(c.accent),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), keyboardActions = KeyboardActions(),
                    modifier = Modifier.fillMaxWidth().focusRequester(searchFocus).testTag("tf_searchTransactions"),
                )
            }
            if (query.isNotEmpty()) Box(Modifier.size(48.dp).androidxClick { query = ""; onSearchActiveChange(false) }, contentAlignment = Alignment.Center) {
                Icon(SfIcons.forName("xmark"), stringResource(R.string.annulla), tint = c.smoke, modifier = Modifier.size(14.dp))
            }
        }
        // Chip tipo
        val visibleSections = remember(ledger.splits.isNotEmpty(), section) {
            if (ledger.splits.isNotEmpty() || section == MovementSection.ToReimburse) {
                listOf(
                    MovementSection.All,
                    MovementSection.Fixed,
                    MovementSection.ToReimburse,
                    MovementSection.Transfer,
                    MovementSection.Expense,
                    MovementSection.Income,
                    MovementSection.Recurring,
                )
            } else {
                listOf(
                    MovementSection.All,
                    MovementSection.Fixed,
                    MovementSection.Transfer,
                    MovementSection.Expense,
                    MovementSection.Income,
                    MovementSection.Recurring,
                )
            }
        }
        Row(Modifier.padding(top = 12.dp).guideAnchor(GuideAnchorId.MOVEMENTS_TYPE_CHIPS, cornerRadiusDp = 14f, paddingDp = 4f).horizontalScroll(rememberScrollState()).padding(horizontal = Dim.cardMargin.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            visibleSections.forEach { s ->
                val label = when (s) {
                    MovementSection.All -> stringResource(R.string.tutti)
                    MovementSection.Fixed -> stringResource(R.string.fisse)
                    MovementSection.ToReimburse -> stringResource(R.string.split_to_reimburse)
                    MovementSection.Transfer -> stringResource(R.string.trasf)
                    MovementSection.Expense -> stringResource(R.string.uscite)
                    MovementSection.Income -> stringResource(R.string.entrate)
                    MovementSection.Recurring -> stringResource(R.string.ricorrenti)
                }
                TypeChip(
                    label = label,
                    selected = section == s,
                    onClick = { section = s; fixedDirection = null },
                    modifier = Modifier.testTag("txFilterBlock_${s.tag}"),
                    leadingIcon = if (s == MovementSection.ToReimburse) SfIcons.forName("person.2.fill") else null,
                )
            }
        }
        directionFilter?.let { direction ->
            TypeChip(
                label = stringResource(if (direction == com.bucktrail.android.domain.Amounts.TYPE_EXPENSE) R.string.chip_fixed_expenses else R.string.chip_fixed_income) + "  ✕",
                selected = true,
                onClick = { fixedDirection = null },
                modifier = Modifier.padding(horizontal = Dim.cardMargin.dp).testTag("chip_fixedDirection"),
            )
        }
        if (section == MovementSection.ToReimburse) {
            val expensesById = remember(splitIndex, ledger.transactions) {
                val ids = splitIndex.primarySplitIdByExpenseId.keys
                ledger.transactions.mapNotNull { tx ->
                    val id = runCatching { UUID.fromString(tx.id) }.getOrNull() ?: return@mapNotNull null
                    if (id in ids) id to tx else null
                }.toMap()
            }
            SplitCreditsFilterView(
                splitIndex = splitIndex,
                expensesById = expensesById,
                query = query.trim(),
                currencyCode = currency,
                hideBalance = hidden,
                today = today,
                zone = zone,
                segment = creditSegment,
                onSegmentChange = { creditSegment = it },
                onSelectSplit = actions.onOpenSplit,
                onShowPeople = actions.onOpenSplitPeople,
                onEdit = actions.onEdit,
                onDelete = seriesDelete,
                onToggleDone = actions.onToggleDone,
                modifier = Modifier.weight(1f),
            )
        } else {
        // Chip secondari
        Row(Modifier.padding(vertical = 10.dp).guideAnchor(GuideAnchorId.MOVEMENTS_SECONDARY_CHIPS, cornerRadiusDp = 14f, paddingDp = 4f).horizontalScroll(rememberScrollState()).padding(horizontal = Dim.cardMargin.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box {
                SecondaryChip(Fmt.monthYear(month, locale), { monthMenu = true }, Modifier.testTag("btn_monthPicker"), trailing = SfIcons.forName("arrowtriangle.down.fill"))
                DropdownMenu(monthMenu, { monthMenu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.questo_mese)) }, onClick = { monthOffset = 0; monthMenu = false })
                    DropdownMenuItem(text = { Text(stringResource(R.string.mese_precedente)) }, onClick = { monthOffset -= 1; monthMenu = false })
                    DropdownMenuItem(text = { Text(stringResource(R.string.mese_successivo)) }, onClick = { monthOffset += 1; monthMenu = false })
                    ThinDivider()
                    for (o in -6..6) DropdownMenuItem(
                        text = { Text(Fmt.monthYear(YearMonth.from(today).plusMonths(o.toLong()), locale) + if (o == monthOffset) "  ✓" else "") },
                        onClick = { monthOffset = o; monthMenu = false },
                    )
                }
            }
            Box {
                SecondaryChip(category?.let { categoryLabel(it) } ?: stringResource(R.string.categoria), { categoryMenu = true }, Modifier.testTag("btn_categoryFilter"),
                    active = category != null, trailing = SfIcons.forName("arrowtriangle.down.fill"))
                DropdownMenu(categoryMenu, { categoryMenu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.tutte_le_categorie)) }, onClick = { category = null; categoryMenu = false })
                    ledger.categories.forEach { cat ->
                        DropdownMenuItem(
                            text = { Text(categoryLabel(cat.name) + if (cat.name == category) "  ✓" else "") },
                            onClick = { category = if (category == cat.name) null else cat.name; categoryMenu = false },
                        )
                    }
                }
            }
            com.bucktrail.android.ui.components.SortMenuChip(
                spec = sortSpec,
                options = MovementSortKey.entries,
                labelFor = { k ->
                    stringResource(when (k) {
                        MovementSortKey.DATE -> R.string.data
                        MovementSortKey.AMOUNT -> R.string.importo
                        MovementSortKey.NAME -> R.string.nome
                    })
                },
                defaultAscFor = { it.defaultAscending },
                onChange = { sortSpec = it },
                tag = "btn_txSort",
            )
            if (advancedCount > 0) {
                val label = when (TransactionFiltering.summaryKind(prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates)) {
                    TransactionFiltering.SummaryKind.AtLeast -> "≥ ${prefs.txFilterMin} ${Fmt.currencySymbol(currency)}"
                    TransactionFiltering.SummaryKind.AtMost -> "≤ ${prefs.txFilterMax} ${Fmt.currencySymbol(currency)}"
                    TransactionFiltering.SummaryKind.Range -> "${prefs.txFilterMin}–${prefs.txFilterMax} ${Fmt.currencySymbol(currency)}"
                    TransactionFiltering.SummaryKind.Count -> stringResource(R.string.filtri_lld, advancedCount)
                }
                SecondaryChip(label, { actions.onSetFilters("", "", false) }, Modifier.testTag("btn_activeFilterBadge"), active = true, trailing = SfIcons.forName("xmark"))
            }
        }
        val firstMovAnchorId = remember(layout.planned, layout.days) {
            (layout.planned.firstOrNull() ?: layout.days.firstOrNull()?.items?.firstOrNull())?.let { item ->
                when (item) {
                    is MovementItem.Real -> item.tx.id
                    is MovementItem.Virtual -> item.occurrence.id.toString()
                }
            }
        }
        val rowContent: @Composable (MovementItem) -> Unit = { item ->
            val itemKey = when (item) {
                is MovementItem.Real -> item.tx.id
                is MovementItem.Virtual -> item.occurrence.id.toString()
            }
            Box(Modifier.conditionalGuideAnchor(itemKey == firstMovAnchorId, GuideAnchorId.MOVEMENTS_FIRST_ROW, cornerRadiusDp = 18f, paddingDp = 4f, lockHorizontal = true)) {
                when (item) {
                    is MovementItem.Real -> TransactionRow(
                        item.tx, ledger.accounts, currency, hidden, today, zone, res, compact = true,
                        recurring = item.tx.templateId.lowercase() in ruleIds, onEdit = rowTap, onDelete = seriesDelete,
                        onToggleDone = actions.onToggleDone, onRecurrence = actions.onRecurrence,
                        deleteOpensEditor = item.tx.templateId.lowercase() in ruleIds,
                        tagOverride = if (isRecurringSection) "editRecurrence_${item.tx.name}" else null,
                        splitIndex = splitIndex,
                        transfer = transferIndex.presentationFor(item.tx),
                        transferAccounts = transferAccounts,
                        rowLookup = rowLookup,
                        onOpenSplit = if (isRecurringSection) null else actions.onOpenSplit,
                        onMarkForReimbursement = actions.onMarkForReimbursement,
                    )
                    is MovementItem.Virtual -> VirtualMovementRow(
                        item.occurrence, currency, hidden, today, zone, res,
                        tagOverride = if (isRecurringSection) "editRecurrence_${item.occurrence.name}" else null,
                    ) { actions.onSelectRule(RecurringOps.Selection(item.rule, item.occurrence)) }
                }
            }
        }
        LazyColumn(
            Modifier.weight(1f),
            userScrollEnabled = !(com.bucktrail.android.ui.guide.LocalGuideController.current?.locksUnderlyingScroll ?: false),
            contentPadding = PaddingValues(start = Dim.cardMargin.dp, end = Dim.cardMargin.dp, bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp),
        ) {
            item("tip_t04") {
                GuideInlineTipSlot(
                    id = GuideTipId.T04_MOVEMENTS,
                    condition = filtered.size >= 3,
                    isDemoMode = ledger.demo,
                    isPaywallOpen = isPaywallOpen,
                    isModalSheetOpen = isModalSheetOpen,
                    modifier = Modifier.padding(bottom = 12.dp),
                )
            }
            if (overdue.isNotEmpty()) item("overdue") {
                com.bucktrail.android.ui.OverduePlannedSection(
                    items = overdue,
                    currency = currency,
                    hidden = hidden,
                    today = today,
                    zone = zone,
                    res = res,
                    ruleIds = ruleIds,
                    compactHeader = true,
                    onEdit = rowTap,
                    onConfirm = actions.onToggleDone,
                    onDelete = seriesDelete,
                    onPostpone = actions.onPostpone,
                )
            }
            if (layout.planned.isNotEmpty()) {
                movementGroup("planned", layout.planned, splitIndex, currency, hidden, planned = true, gap = overdue.isNotEmpty(),
                    title = { stringResource(R.string.in_arrivo_pianificati) }, rowContent = rowContent)
            }
            val hasEarlierSection = overdue.isNotEmpty() || layout.planned.isNotEmpty()
            if (sortSpec.key == MovementSortKey.DATE) {
                val orderedDays = if (sortSpec.isDefault) layout.days else ListSorting.sortDayGroups(layout.days, sortSpec.ascending)
                orderedDays.forEachIndexed { index, (day, rows) ->
                    movementGroup("day_$day", rows, splitIndex, currency, hidden, planned = false, gap = hasEarlierSection || index > 0,
                        title = { Fmt.dayMonth(day, today, res, locale) }, rowContent = rowContent)
                }
            } else if (layout.days.isNotEmpty()) {
                val flatRows = ListSorting.sortMovementItems(layout.days.flatMap { it.items }, sortSpec)
                movementGroup("sorted_${sortSpec.key}_${sortSpec.ascending}", flatRows, splitIndex, currency, hidden,
                    planned = false, gap = hasEarlierSection, title = {
                        stringResource(when (sortSpec.key) {
                            MovementSortKey.DATE -> R.string.data
                            MovementSortKey.AMOUNT -> R.string.importo
                            MovementSortKey.NAME -> R.string.nome
                        }) + if (sortSpec.ascending) " ↑" else " ↓"
                    }, rowContent = rowContent)
            }
            if (overdue.isEmpty() && layout.planned.isEmpty() && layout.days.isEmpty()) item("empty") {
                if (query.isNotBlank()) EmptyState(SfIcons.forName("magnifyingglass"), stringResource(R.string.nessun_risultato), stringResource(R.string.nessun_movimento_corrisponde_alla_ricerc))
                else if (isRecurringSection) EmptyState(SfIcons.forName("tray"), stringResource(R.string.nessun_movimento), stringResource(R.string.nessuna_serie_programmata_mese))
                else GuideEmptyStateView(
                    title = stringResource(R.string.guide_empty_mov_title),
                    bodyText = stringResource(R.string.guide_empty_mov_body),
                    primaryTitle = stringResource(R.string.guide_empty_add_cta),
                    onPrimaryClick = onAddMovement,
                    primaryTag = "guide_empty_mov_add",
                )
            }
            if (layout.planned.isNotEmpty() || layout.days.isNotEmpty()) item("sectionTotals") {
                Box(Modifier.padding(top = 12.dp)) {
                    MovementTotalsBlock(totalsKind, totals, currency, hidden)
                }
            }
        }
        }
    }

    if (showFilters) AdvancedFilterSheet(
        prefs.txFilterMin, prefs.txFilterMax, prefs.txFilterUseDates, LocalDate.ofEpochDay(fromDay), LocalDate.ofEpochDay(toDay), currency, advancedCount,
        onChange = actions.onSetFilters, onFromChange = { fromDay = it.toEpochDay(); if (toDay < fromDay) toDay = fromDay },
        onToChange = { toDay = it.toEpochDay(); if (toDay < fromDay) fromDay = toDay }, onClose = { showFilters = false },
    )
}

@Composable
private fun VirtualMovementRow(
    o: Occurrence,
    currency: String,
    hidden: Boolean,
    today: LocalDate,
    zone: ZoneId,
    res: android.content.res.Resources,
    tagOverride: String? = null,
    onSelect: () -> Unit,
) {
    val category = categoryLabel(o.category, res)
    val date = o.date.atZone(zone).toLocalDate()
    val meta = "${if (o.isFixed) res.getString(R.string.fissa) else category} · ${Fmt.dayMonth(date, today, res)}"
    MovementRow(
        title = o.name,
        meta = meta,
        amount = money(o.amount, currency, hidden),
        kind = if (o.type == Amounts.TYPE_INCOME) MovementKind.Income else MovementKind.Expense,
        categoryName = o.category,
        categoryIcon = o.categoryIcon,
        planned = true,
        recurring = true,
        compact = true,
        onClick = onSelect,
        modifier = Modifier.testTag(tagOverride ?: "virtualRow_${o.id}").semantics {
            contentDescription = "${o.name}, " + res.getString(R.string.pianificato)
        },
    )
}

private fun LazyListScope.movementGroup(
    groupKey: String,
    rows: List<MovementItem>,
    splitIndex: SplitIndex,
    currency: String,
    hidden: Boolean,
    planned: Boolean,
    gap: Boolean,
    title: @Composable () -> String,
    rowContent: @Composable (MovementItem) -> Unit,
) {
    item(groupKey, contentType = "movementHeader") {
        val c = Bt.colors
        val total = remember(rows, splitIndex) {
            rows.fold(BigDecimal.ZERO) { sum, row -> sum + row.statsSignedAmount(splitIndex) }
        }
        val textColor = if (planned) c.plannedText else c.smoke
        Row(
            Modifier.fillMaxWidth().padding(top = if (gap) 12.dp else 0.dp).padding(horizontal = 4.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(title(), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = textColor,
                modifier = Modifier.weight(1f).padding(end = 8.dp))
            FitText(money(total, currency, hidden), Typo.rowAmount, textColor, Modifier.weight(1f),
                minScale = 0.6f, textAlign = androidx.compose.ui.text.style.TextAlign.End)
        }
    }
    itemsIndexed(rows, key = { _, row -> "$groupKey:${row.id}" }, contentType = { _, _ -> "movementRow" }) { index, row ->
        val c = Bt.colors
        val top = if (index == 0) 18.dp else 0.dp
        val bottom = if (index == rows.lastIndex) 18.dp else 0.dp
        val shape = RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom)
        Column(Modifier.fillMaxWidth().clip(shape).background(c.surface)) {
            if (index > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
            rowContent(row)
        }
    }
}

private fun Modifier.androidxClick(onClick: () -> Unit): Modifier =
    this.then(Modifier.clickable(role = Role.Button, onClick = onClick))
