package com.bucktrail.android.ui.screens

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.bucktrail.android.ui.components.popIn
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.toData
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Budgeting
import com.bucktrail.android.domain.SortSpec
import com.bucktrail.android.domain.ListSorting
import com.bucktrail.android.domain.GoalSortKey
import com.bucktrail.android.domain.BudgetSortKey
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.BudgetStatus
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.HeroCard
import com.bucktrail.android.ui.components.MonthBar
import com.bucktrail.android.ui.components.ProgressBar
import com.bucktrail.android.ui.components.SegmentedPill
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.PlainIconButton
import com.bucktrail.android.ui.components.SortMenuChip
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.budgetColor
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideEmptyStateView
import com.bucktrail.android.ui.guide.conditionalGuideAnchor
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale

class PlanActions(
    val onSettings: () -> Unit, val onAddBudget: () -> Unit, val onAddGoal: () -> Unit, val onEditGoal: (GoalEntity) -> Unit,
    val onDeleteBudget: (BudgetEntity) -> Unit, val onDeleteGoal: (GoalEntity) -> Unit,
)

private fun BudgetEntity.names(): List<String> = Budgeting.categorySet(category).sorted()

@Composable
private fun budgetName(b: BudgetEntity, accounts: List<AccountEntity>, separator: String = ", "): String {
    val names = b.names()
    return if (names.isEmpty()) (accounts.firstOrNull { it.id == b.accountId }?.name ?: stringResource(R.string.tutti))
    else { val res = LocalContext.current.resources; names.joinToString(separator) { categoryLabel(it, res) } }
}

/** Pianifica (§4.6): segmented Budget/Obiettivi, hero scura e card. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PlanScreen(
    data: AppData, today: LocalDate, zone: ZoneId, segment: Int, onSegment: (Int) -> Unit, monthOffset: Int, onMonthOffset: (Int) -> Unit,
    actions: PlanActions,
) {
    var budgetSort by remember { mutableStateOf(SortSpec.defaultBudgets()) }
    var goalSort by remember { mutableStateOf(SortSpec.defaultGoals()) }
    val ledger = data.ledger
    val currency = data.prefs.currencyCode
    val locale = Locale.getDefault()
    val month = YearMonth.from(today).plusMonths(monthOffset.toLong())

    Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp)) {
        PageHeader(stringResource(R.string.pianifica)) {
            com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.PLANNING, "btn_planningMapHelp")
            if (segment == 0) {
                Box(Modifier.guideAnchor(GuideAnchorId.PLANNING_SORT_BUTTON, cornerRadiusDp = 14f, paddingDp = 4f)) {
                    SortMenuChip(
                        spec = budgetSort,
                        options = BudgetSortKey.entries,
                        labelFor = { k ->
                            stringResource(when (k) {
                                BudgetSortKey.USAGE -> R.string.utilizzo
                                BudgetSortKey.LIMIT -> R.string.limite
                                BudgetSortKey.NAME -> R.string.nome
                            })
                        },
                        defaultAscFor = { it.defaultAscending },
                        onChange = { budgetSort = it },
                        tag = "btn_budgetSort",
                        iconOnly = true,
                    )
                }
            } else {
                SortMenuChip(
                    spec = goalSort,
                    options = GoalSortKey.entries,
                    labelFor = { k ->
                        stringResource(when (k) {
                            GoalSortKey.DEADLINE -> R.string.scadenza
                            GoalSortKey.PROGRESS -> R.string.progresso
                            GoalSortKey.TARGET -> R.string.importo
                            GoalSortKey.NAME -> R.string.nome
                        })
                    },
                    defaultAscFor = { it.defaultAscending },
                    onChange = { goalSort = it },
                    tag = "btn_goalSort",
                    iconOnly = true,
                )
            }
            PlainIconButton("gearshape", stringResource(R.string.impostazioni), actions.onSettings, Modifier.testTag("btn_openSettings"))
        }
        SegmentedPill(
            listOf(stringResource(R.string.budget), stringResource(R.string.obiettivi)), segment, onSegment,
            Modifier.padding(horizontal = 16.dp).padding(top = 8.dp).guideAnchor(GuideAnchorId.PLANNING_SEGMENT_PICKER, cornerRadiusDp = 16f, paddingDp = 4f),
            tags = listOf("planning_budget", "planning_goals"),
        )
        if (segment == 0) BudgetContent(data, month, today, zone, currency, locale, onMonthOffset, monthOffset, actions, budgetSort)
        else GoalsContent(ledger.goals, currency, today, actions, goalSort)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BudgetContent(
    data: AppData, month: YearMonth, today: LocalDate, zone: ZoneId, currency: String, locale: Locale,
    onMonthOffset: (Int) -> Unit, monthOffset: Int, actions: PlanActions, budgetSort: SortSpec<BudgetSortKey>,
) {
    val c = Bt.colors
    val ledger = data.ledger
    val budgets = remember(ledger.budgets, month) { ledger.budgets.filter { it.month == month.monthValue && it.year == month.year } }
    val splitIndex = data.splitIndex
    val spentMap = remember(budgets, ledger.transactions, ledger.splits, ledger.splitPayments, month, zone, splitIndex) {
        val txs = ledger.transactionData
        budgets.associate { it.id to Budgeting.spent(it.toData(), month, txs, zone, splitIndex) }
    }
    val heroSummary = remember(budgets, spentMap) {
        Budgeting.heroSummary(budgets.map { it.toData() }, spentMap)
    }
    var showAccountSide by remember { mutableStateOf(false) }
    val end = month.plusMonths(1).atDay(1).atStartOfDay(zone).toInstant()
    val days = Duration.between(Instant.now(), end).toDays().coerceAtLeast(0).toInt()

    MonthBar(
        Fmt.monthYear(month, locale), { onMonthOffset(monthOffset - 1) }, { onMonthOffset(monthOffset + 1) },
        stringResource(R.string.mese_precedente), stringResource(R.string.mese_successivo), Modifier.padding(horizontal = 20.dp).padding(top = 8.dp),
        onReset = { onMonthOffset(0) },
    )
    BudgetFlipHeroCard(
        summary = heroSummary,
        currency = currency,
        daysRemaining = pluralStringResource(R.plurals.plurale_mancano_lld_giorni, days, days),
        showAccountSide = showAccountSide,
        onToggle = { showAccountSide = !showAccountSide },
        modifier = Modifier.padding(horizontal = 16.dp).padding(top = 4.dp).guideAnchor(GuideAnchorId.PLANNING_HERO_CARD, cornerRadiusDp = 24f, paddingDp = 6f),
    )
    val visibleBudgets = remember(budgets, showAccountSide) {
        budgets.filter { Budgeting.isAccountBudget(it.category) == showAccountSide }
    }
    if (visibleBudgets.isEmpty()) GuideEmptyStateView(
        title = stringResource(R.string.guide_empty_budget_title),
        bodyText = stringResource(R.string.guide_empty_budget_body),
        primaryTitle = stringResource(R.string.guide_empty_budget_cta),
        onPrimaryClick = actions.onAddBudget,
        modifier = Modifier.padding(top = 20.dp).testTag("budget_list_empty"),
        primaryTag = "guide_empty_budget_add",
    ) else {
        val res = LocalContext.current.resources
        val sortedBudgets = remember(visibleBudgets, spentMap, ledger.accounts, budgetSort, res) {
            ListSorting.sortBudgets(visibleBudgets, spentMap, ledger.accounts, budgetSort) { categoryLabel(it, res) }
        }
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            sortedBudgets.forEachIndexed { idx, b ->
                androidx.compose.runtime.key(b.id) {
                    Box(Modifier.popIn(idx, rise = 12).conditionalGuideAnchor(idx == 0, GuideAnchorId.PLANNING_FIRST_BUDGET_CARD, cornerRadiusDp = 18f, paddingDp = 6f)) {
                        BudgetCard(b, spentMap[b.id] ?: BigDecimal.ZERO, ledger.accounts, currency, actions.onDeleteBudget)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun BudgetCard(b: BudgetEntity, spent: BigDecimal, accounts: List<AccountEntity>, currency: String, onDelete: (BudgetEntity) -> Unit) {
    val c = Bt.colors
    val limit = Amounts.fromCents(b.monthlyLimitCents)
    val progress = Budgeting.progress(spent, limit)
    val remaining = limit - spent
    val over = spent > limit
    val names = b.names()
    val name = budgetName(b, accounts)
    val kind = stringResource(if (names.isEmpty()) R.string.conto else if (names.size > 1) R.string.multi_categoria else R.string.categoria)
    val accountName = accounts.firstOrNull { it.id == b.accountId }?.name
    var menu by remember { mutableStateOf(false) }
    Box {
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.surface)
                .combinedClickable(onClick = {}, onLongClick = { menu = true }, onLongClickLabel = stringResource(R.string.elimina))
                .padding(horizontal = 16.dp, vertical = 14.dp).testTag("budgetRow_${b.id}"),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(name, style = Typo.rowAmount, color = c.ink)
                    Text("$kind · ${stringResource(R.string.mensile)}", style = Typo.caption, color = c.smoke)
                    if (names.isNotEmpty() && accountName != null) Text(accountName, style = Typo.caption, color = c.smoke)
                }
                BudgetStatus(progress, stringResource(R.string.sforato), stringResource(R.string.soglia_80))
            }
            ProgressBar(progress.toFloat(), budgetColor(progress))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(
                    androidx.compose.ui.text.buildAnnotatedString {
                        withStyle(androidx.compose.ui.text.SpanStyle(color = c.ink)) { append(Fmt.currency(spent, currency)) }
                        withStyle(androidx.compose.ui.text.SpanStyle(color = c.smoke)) { append(" / " + Fmt.currency(limit, currency)) }
                    },
                    style = Typo.secondary.copy(fontFeatureSettings = "tnum"), maxLines = 1, softWrap = false,
                )
                Spacer(Modifier.size(8.dp))
                Text(
                    if (over) stringResource(R.string.sforato_di) + " " + Fmt.currency(remaining.abs(), currency) else Fmt.currency(remaining, currency) + " " + stringResource(R.string.rimasti),
                    style = Typo.caption, color = if (over) c.danger else c.smoke, maxLines = 2,
                )
            }
        }
        DropdownMenu(menu, { menu = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.elimina), color = c.danger) }, modifier = Modifier.testTag("btn_deleteBudget"),
                leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) }, onClick = { menu = false; onDelete(b) },
            )
        }
    }
}

@Composable
private fun GoalsContent(goals: List<GoalEntity>, currency: String, today: LocalDate, actions: PlanActions, goalSort: SortSpec<GoalSortKey>) {
    val c = Bt.colors
    val data = goals.map { it.toData() }
    val overall = Budgeting.overallGoalProgress(data)
    val current = goals.fold(BigDecimal.ZERO) { a, g -> a + Amounts.fromCents(g.currentCents) }
    val target = goals.fold(BigDecimal.ZERO) { a, g -> a + Amounts.fromCents(g.targetCents) }
    HeroCard(Modifier.padding(horizontal = 16.dp).padding(top = 12.dp), radius = 24.dp, padding = 18.dp) {
        Row(horizontalArrangement = Arrangement.spacedBy(18.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            ProgressRing(overall)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                Text(stringResource(R.string.progresso_complessivo), style = Typo.secondary, color = c.heroSecondary)
                Text(Fmt.wholePercent(overall), style = Typo.screenTitle, color = c.heroAccent)
                FitText(Fmt.currency(current, currency) + " / " + Fmt.currency(target, currency), Typo.secondary.copy(fontFeatureSettings = "tnum"), c.heroText)
            }
        }
    }
    if (goals.isEmpty()) GuideEmptyStateView(
        title = stringResource(R.string.guide_empty_goals_title),
        bodyText = stringResource(R.string.guide_empty_goals_body),
        primaryTitle = stringResource(R.string.guide_empty_goals_cta),
        onPrimaryClick = actions.onAddGoal,
        modifier = Modifier.padding(top = 20.dp),
        primaryTag = "guide_empty_goals_add",
    ) else {
        val sortedGoals = remember(goals, goalSort) {
            ListSorting.sortGoals(goals, goalSort)
        }
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            sortedGoals.forEachIndexed { i, g -> androidx.compose.runtime.key(g.id) { Box(Modifier.popIn(i, rise = 12)) { GoalCard(g, currency, today, actions) } } }
        }
    }
}

@Composable
private fun ProgressRing(progress: Double) {
    val c = Bt.colors
    val shown = com.bucktrail.android.ui.components.filling(progress.toFloat())
    Canvas(Modifier.padding(5.dp).size(74.dp)) {
        val w = 10.dp.toPx()
        val inset = w / 2
        val s = Size(size.width - w, size.height - w)
        drawArc(c.heroDivider, 0f, 360f, false, Offset(inset, inset), s, style = Stroke(w))
        drawArc(c.heroAccent, -90f, 360f * shown, false, Offset(inset, inset), s, style = Stroke(w, cap = StrokeCap.Round))
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun GoalCard(g: GoalEntity, currency: String, today: LocalDate, actions: PlanActions) {
    val c = Bt.colors
    val res = LocalContext.current.resources
    val zone = ZoneId.systemDefault()
    val progress = Budgeting.goalProgress(g.toData())
    var menu by remember { mutableStateOf(false) }
    val deadline = g.deadline?.let { Instant.ofEpochMilli(it).atZone(zone).toLocalDate() }
    val plusDescription = stringResource(R.string.aggiungi_progresso)
    Box {
        Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.surface)
                .combinedClickable(onClick = { actions.onEditGoal(g) }, onLongClick = { menu = true })
                .padding(horizontal = 16.dp, vertical = 14.dp).testTag("goalRow_${g.id}"),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(42.dp).clip(RoundedCornerShape(14.dp)).background(c.accentSoft), contentAlignment = Alignment.Center) {
                    if (g.emoji.isNotEmpty() && g.emoji.any { it.code >= 128 }) Text(g.emoji, style = Typo.rowName)
                    else Icon(SfIcons.forName(g.emoji.ifEmpty { "target" }), null, tint = c.accent, modifier = Modifier.size(20.dp))
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(g.name, style = Typo.rowAmount, color = c.ink)
                    Text(
                        if (deadline != null) stringResource(R.string.entro) + " " + Fmt.dayMonth(deadline, LocalDate.MAX, res) else stringResource(R.string.nessuna_scadenza),
                        style = Typo.caption, color = c.smoke,
                    )
                }
                Box(
                    Modifier.size(44.dp).clip(RoundedCornerShape(14.dp)).background(c.surface).border(1.dp, c.fog, RoundedCornerShape(14.dp))
                        .clickable(role = Role.Button) { actions.onEditGoal(g) }.semantics { contentDescription = plusDescription }.testTag("goal_add_${g.id}"),
                    contentAlignment = Alignment.Center,
                ) { Icon(SfIcons.forName("plus"), null, tint = c.ink, modifier = Modifier.size(20.dp)) }
            }
            Box(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(c.divider)) {
                Box(Modifier.fillMaxWidth(com.bucktrail.android.ui.components.filling(progress.toFloat().coerceIn(0f, 1f))).height(8.dp).clip(CircleShape).background(c.accent))
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text(
                    androidx.compose.ui.text.buildAnnotatedString {
                        withStyle(androidx.compose.ui.text.SpanStyle(color = c.ink)) { append(Fmt.currency(Amounts.fromCents(g.currentCents), currency)) }
                        withStyle(androidx.compose.ui.text.SpanStyle(color = c.smoke)) { append(" / " + Fmt.currency(Amounts.fromCents(g.targetCents), currency)) }
                    },
                    style = Typo.secondary.copy(fontFeatureSettings = "tnum"), maxLines = 1, softWrap = false,
                )
                Text(Fmt.wholePercent(progress), style = Typo.rowAmount, color = c.accent)
            }
            if (g.isCompleted) Text(stringResource(R.string.obiettivo_raggiunto), style = Typo.caption, color = c.accent)
        }
        DropdownMenu(menu, { menu = false }) {
            DropdownMenuItem(text = { Text(stringResource(R.string.modifica)) }, modifier = Modifier.testTag("btn_editGoal"),
                leadingIcon = { Icon(SfIcons.forName("pencil"), null, modifier = Modifier.size(18.dp)) }, onClick = { menu = false; actions.onEditGoal(g) })
            DropdownMenuItem(text = { Text(stringResource(R.string.elimina), color = c.danger) }, modifier = Modifier.testTag("btn_deleteGoal"),
                leadingIcon = { Icon(SfIcons.forName("trash"), null, tint = c.danger, modifier = Modifier.size(18.dp)) }, onClick = { menu = false; actions.onDeleteGoal(g) })
        }
    }
}

/** Storico budget (ultimi 6 mesi, dal più vecchio): spesa/limite e percentuale per ogni budget. */
@Composable
fun BudgetHistorySheet(data: AppData, today: LocalDate, zone: ZoneId, onClose: () -> Unit) {
    val c = Bt.colors
    val ledger = data.ledger
    val currency = data.prefs.currencyCode
    val locale = Locale.getDefault()
    val months = remember(today) { (5 downTo 0).map { YearMonth.from(today).minusMonths(it.toLong()) } }
    val txs = remember(ledger.transactions) { ledger.transactionData }
    SheetPage(stringResource(R.string.storico_budget), onClose, trailing = { BarAction(stringResource(R.string.chiudi), onClose, Modifier.testTag("btn_closeHistory")) }, largeTitle = true) {
        months.forEach { m ->
            val list = ledger.budgets.filter { it.month == m.monthValue && it.year == m.year }
            Text(Fmt.monthYear(m, locale), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.ink, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = 12.dp))
            if (list.isEmpty()) Text(stringResource(R.string.nessun_budget), style = Typo.secondary, color = c.smoke, modifier = Modifier.padding(horizontal = 20.dp).padding(bottom = 12.dp))
            list.forEach { b ->
                val spent = Budgeting.spent(b.toData(), m, txs, zone, data.splitIndex)
                val limit = Amounts.fromCents(b.monthlyLimitCents)
                val p = Budgeting.progress(spent, limit)
                val over = spent > limit
                Column(Modifier.padding(horizontal = 20.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(SfIcons.forName(b.categoryIcon.ifEmpty { "circle.dotted" }), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                        Text(budgetName(b, ledger.accounts, " + "), style = Typo.rowName.copy(fontWeight = FontWeight.Normal), color = c.ink, modifier = Modifier.weight(1f))
                        Text(Fmt.currency(spent, currency) + " / " + Fmt.currency(limit, currency), style = Typo.caption, color = c.smoke)
                        Text(Fmt.wholePercent(p), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = if (over) c.danger else c.smoke, modifier = Modifier.widthIn(min = 36.dp), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                    }
                    Box(Modifier.fillMaxWidth().height(2.dp).background(c.fog)) { Box(Modifier.fillMaxWidth(p.toFloat().coerceIn(0f, 1f)).height(2.dp).background(if (over) c.danger else c.smoke)) }
                }
                ThinDivider(Modifier.padding(start = 44.dp), c.fog)
            }
            ThinDivider(color = c.fog)
        }
        Spacer(Modifier.height(60.dp))
    }
}

/** R-11: Hero card scura ribaltabile di 180° su asse orizzontale (Budget categorie ↔ Budget conti), con Reduce Motion. */
@Composable
private fun BudgetFlipHeroCard(
    summary: Budgeting.HeroSummary,
    currency: String,
    daysRemaining: String,
    showAccountSide: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val density = androidx.compose.ui.platform.LocalDensity.current.density
    val reduceMotion = remember(context) {
        val scale = runCatching {
            android.provider.Settings.Global.getFloat(
                context.contentResolver,
                android.provider.Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            )
        }.getOrDefault(1f)
        scale == 0f
    }

    if (reduceMotion) {
        androidx.compose.animation.Crossfade(
            targetState = showAccountSide,
            modifier = modifier.testTag("budget_heroCard"),
            label = "budgetHeroCrossfade",
        ) { isAccounts ->
            BudgetHeroFace(
                isAccounts = isAccounts,
                totals = if (isAccounts) summary.accounts else summary.categories,
                currency = currency,
                daysRemaining = daysRemaining,
                onToggle = onToggle,
            )
        }
    } else {
        val rotation by androidx.compose.animation.core.animateFloatAsState(
            targetValue = if (showAccountSide) 180f else 0f,
            animationSpec = androidx.compose.animation.core.spring(
                dampingRatio = 0.78f,
                stiffness = androidx.compose.animation.core.Spring.StiffnessMediumLow,
            ),
            label = "budgetHeroFlip",
        )
        val showingBack = rotation >= 90f
        Box(
            modifier = modifier
                .testTag("budget_heroCard")
                .graphicsLayer {
                    rotationX = rotation
                    cameraDistance = 12f * density
                },
        ) {
            Box(
                Modifier.graphicsLayer {
                    if (showingBack) rotationX = 180f
                },
            ) {
                BudgetHeroFace(
                    isAccounts = showingBack,
                    totals = if (showingBack) summary.accounts else summary.categories,
                    currency = currency,
                    daysRemaining = daysRemaining,
                    onToggle = onToggle,
                )
            }
        }
    }
}

@Composable
private fun BudgetHeroFace(
    isAccounts: Boolean,
    totals: Budgeting.HeroSideTotals,
    currency: String,
    daysRemaining: String,
    onToggle: () -> Unit,
) {
    val c = Bt.colors
    val title = stringResource(if (isAccounts) R.string.budget_hero_accounts else R.string.budget_hero_categories)
    val hint = stringResource(if (isAccounts) R.string.budget_hero_flip_hint_categories else R.string.budget_hero_flip_hint_accounts)
    val flipDesc = stringResource(if (isAccounts) R.string.budget_hero_flip_to_categories else R.string.budget_hero_flip_to_accounts)
    val emptyText = stringResource(if (isAccounts) R.string.budget_hero_no_account_budgets else R.string.budget_hero_no_category_budgets)
    val pct = totals.progress

    HeroCard(
        modifier = Modifier
            .clip(RoundedCornerShape(24.dp))
            .clickable(onClick = onToggle),
        radius = 24.dp,
        padding = 18.dp,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        title,
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.heroSecondary,
                        modifier = Modifier.testTag("budget_heroTitle"),
                    )
                    Row(
                        Modifier
                            .clip(CircleShape)
                            .background(c.heroText.copy(alpha = 0.14f))
                            .clickable(role = Role.Button, onClick = onToggle)
                            .semantics { contentDescription = "$title. $flipDesc" }
                            .padding(horizontal = 10.dp, vertical = 5.dp)
                            .testTag("btn_budgetHeroFlip"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                    ) {
                        Icon(SfIcons.forName("arrow.triangle.2.circlepath"), null, tint = c.heroText, modifier = Modifier.size(12.dp))
                        Text(hint, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.heroText, maxLines = 1)
                    }
                }
                Text(
                    Fmt.wholePercent(pct),
                    style = Typo.screenTitle.copy(fontFeatureSettings = "tnum"),
                    color = c.heroPlanned,
                    modifier = Modifier.testTag("budget_heroPct"),
                )
            }
            if (totals.count == 0) {
                Text(
                    emptyText,
                    style = Typo.rowAmount,
                    color = c.heroSecondary,
                    modifier = Modifier.testTag("budget_heroAmount"),
                )
            } else {
                FitText(
                    Fmt.currency(totals.used, currency) + " / " + Fmt.currency(totals.total, currency),
                    Typo.rowAmount.copy(fontFeatureSettings = "tnum"),
                    c.heroText,
                    Modifier.testTag("budget_heroAmount"),
                )
            }
            ProgressBar(pct.toFloat(), budgetColor(pct), onHero = true)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(daysRemaining, style = Typo.caption, color = c.heroSecondary, modifier = Modifier.weight(1f))
                Text(stringResource(R.string.avviso_all80), style = Typo.caption, color = c.heroSecondary)
            }
        }
    }
}
