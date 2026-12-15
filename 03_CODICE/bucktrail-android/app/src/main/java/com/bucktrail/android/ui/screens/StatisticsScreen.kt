package com.bucktrail.android.ui.screens

import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Statistics
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.categoryLabel
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.MonthBar
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.domain.CategoryTint
import com.bucktrail.android.ui.theme.colors
import com.bucktrail.android.domain.SplitConsumers
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
import com.bucktrail.android.ui.guide.GuideTipAction
import com.bucktrail.android.ui.guide.GuideTipId
import com.bucktrail.android.ui.guide.LocalGuideController
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId

class StatisticsActions(
    val onSettings: () -> Unit,
    val onPdf: () -> Unit,
    val onEditTransaction: (TransactionEntity) -> Unit = {},
    val onDeleteTransaction: (TransactionEntity) -> Unit = {},
)

/** Statistiche (§4.5): tile del mese, Andamento 6M/12M, Per categoria, Abitudini. Grafici in Canvas. */
@Composable
fun StatisticsScreen(
    data: AppData, today: LocalDate, zone: ZoneId, monthOffset: Int, onMonthOffset: (Int) -> Unit, generatingPdf: Boolean, actions: StatisticsActions,
    onWatchDemoFromHabits: () -> Unit = {},
    isPaywallOpen: Boolean = false,
    isModalSheetOpen: Boolean = false,
) {
    val c = Bt.colors
    val currency = data.prefs.currencyCode
    val locale = java.util.Locale.getDefault()
    val month = YearMonth.from(today).plusMonths(monthOffset.toLong())
    var range by rememberSaveable { mutableIntStateOf(6) }
    var showHabits by rememberSaveable { mutableStateOf(false) }
    val guideController = LocalGuideController.current
    androidx.compose.runtime.LaunchedEffect(guideController?.requestedOpenHabits) {
        if (guideController?.requestedOpenHabits == true) {
            showHabits = true
            guideController.requestedOpenHabits = false
        }
    }
    if (showHabits) {
        HabitsPage(data, today, zone, actions.onEditTransaction, actions.onDeleteTransaction, onWatchDemo = onWatchDemoFromHabits) { showHabits = false }
        return
    }
    val transactions = data.ledger.transactionData
    val splitIndex = data.splitIndex
    val hasHabits = remember(transactions, zone, splitIndex) {
        SplitConsumers.habits(transactions, zone, splitIndex).isNotEmpty()
    }
    val byMonth = remember(transactions, zone, splitIndex) { Statistics.byMonth(transactions, zone, splitIndex) }
    val totals = Statistics.totalsOf(month, byMonth)
    val categories = remember(transactions, month, zone, splitIndex) { Statistics.visibleCategories(Statistics.categories(transactions, month, zone, splitIndex)) }
    val categoriesTotal = categories.fold(BigDecimal.ZERO) { acc, cat -> acc + cat.amount }
    val trend = remember(byMonth, month, range) { Statistics.trend(byMonth, month, range) }
    // «Oscura importi» vale anche per le statistiche, come Home e Movimenti (S-86).
    val hidden = data.prefs.hideBalance
    fun money(v: BigDecimal) = money(v, currency, hidden)

    Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp)) {
        PageHeader(stringResource(R.string.statistiche)) {
            com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.STATISTICS, "btn_statisticsMapHelp")
            Row(
                Modifier.heightIn(min = 44.dp).guideAnchor(GuideAnchorId.STATISTICS_PDF_BUTTON, cornerRadiusDp = 14f, paddingDp = 5f).clip(RoundedCornerShape(14.dp)).background(c.surface).border(1.dp, c.fog, RoundedCornerShape(12.dp))
                    .clickable(enabled = !generatingPdf, role = Role.Button, onClick = actions.onPdf).padding(horizontal = 14.dp).testTag("statistics_pdf"),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                if (generatingPdf) CircularProgressIndicator(Modifier.size(16.dp), color = c.ink, strokeWidth = 2.dp)
                else Icon(SfIcons.forName("square.and.arrow.down"), null, tint = c.ink, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.pdf), style = Typo.secondary, color = c.ink)
            }
            Box(
                Modifier.size(48.dp).clickable(role = Role.Button, onClick = actions.onSettings).semantics { contentDescription = "" }.testTag("btn_openSettings"),
                contentAlignment = Alignment.Center,
            ) { Icon(SfIcons.forName("gearshape"), stringResource(R.string.impostazioni), tint = c.ink, modifier = Modifier.size(22.dp)) }
        }
        MonthBar(
            Fmt.monthYear(month, locale), { onMonthOffset(monthOffset - 1) }, { onMonthOffset(monthOffset + 1) },
            stringResource(R.string.mese_precedente), stringResource(R.string.mese_successivo),
            Modifier.padding(horizontal = 20.dp).guideAnchor(GuideAnchorId.STATISTICS_MONTH_BAR, cornerRadiusDp = 14f, paddingDp = 4f),
            onReset = { onMonthOffset(0) },
        )
        // Tre tile: Uscite, Entrate, Netto (hero)
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SummaryTile(stringResource(R.string.uscite), com.bucktrail.android.ui.components.rollingMoney(totals.expenses) { money(it) }, c.ink, Modifier.weight(1f).testTag("statistics_expenses"))
            SummaryTile(stringResource(R.string.entrate), com.bucktrail.android.ui.components.rollingMoney(totals.income) { money(it) }, c.accent, Modifier.weight(1f))
            SummaryTile(stringResource(R.string.netto), com.bucktrail.android.ui.components.rollingMoney(totals.income - totals.expenses) { money(it) }, c.heroAccent, Modifier.weight(1f), hero = true)
        }
        // Andamento
        Column(
            Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(c.surface).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.andamento), style = Typo.rowName, color = c.ink, modifier = Modifier.weight(1f))
                Row(Modifier.guideAnchor(GuideAnchorId.STATISTICS_RANGE_TOGGLE, cornerRadiusDp = 10f, paddingDp = 4f).clip(RoundedCornerShape(10.dp)).background(c.divider).padding(3.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    listOf(6, 12).forEach { n ->
                        val on = range == n
                        Box(
                            Modifier.widthIn(min = 44.dp).heightIn(min = 44.dp).clip(RoundedCornerShape(8.dp)).background(if (on) c.surface else c.divider)
                                .clickable(role = Role.Button) { range = n }.semantics { selected = on }.testTag("statistics_range_$n"),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                stringResource(R.string.statistics_range_months, n),
                                modifier = Modifier.padding(horizontal = 4.dp),
                                style = Typo.caption,
                                color = if (on) c.ink else c.smoke,
                            )
                        }
                    }
                }
            }
            // Tieni premuto e scorri sul grafico: la legenda diventa il mese sotto il dito.
            var scrubbed by remember(range) { mutableStateOf<Int?>(null) }
            val touched = scrubbed?.let(trend::getOrNull)
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
                if (touched != null) {
                    Text(Fmt.monthYear(touched.month, java.util.Locale.getDefault()), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.ink, maxLines = 1, modifier = Modifier.weight(1f))
                    Text("−" + money(touched.expenses), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.ink, maxLines = 1)
                    Text("+" + money(touched.income), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accent, maxLines = 1)
                } else {
                    Legend(c.ink, stringResource(R.string.uscite)); Legend(c.heroAccent, stringResource(R.string.entrate))
                }
            }
            if (trend.all { it.expenses.signum() == 0 && it.income.signum() == 0 }) {
                Text(stringResource(R.string.nessun_dato_disponibile), style = Typo.secondary, color = c.smoke)
            } else {
                val resources = LocalResources.current
                val summary = trend.joinToString(". ") {
                    resources.getString(R.string.statistiche_riepilogo_mese, Fmt.shortMonth(it.month, locale), money(it.income), money(it.expenses))
                }
                TrendChart(trend, range == 12, summary, scrubbed, month, { m -> onMonthOffset(java.time.temporal.ChronoUnit.MONTHS.between(YearMonth.from(today), m).toInt()) }) { scrubbed = it }
            }
        }
        // Per categoria
        Column(
            Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(c.surface).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(stringResource(R.string.per_categoria), style = Typo.rowName, color = c.ink, modifier = Modifier.padding(bottom = 4.dp).testTag("statistics_categories_title"))
            if (categories.isEmpty()) Text(stringResource(R.string.nessuna_uscita_questo_mese), style = Typo.secondary, color = c.smoke)
            val top = categories.firstOrNull()?.amount ?: BigDecimal.ZERO
            categories.forEach { cat ->
                androidx.compose.runtime.key(cat.name) {
                    Column(Modifier.padding(vertical = 5.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        CategoryStatHeader(
                            name = categoryLabel(cat.name),
                            percentText = "${Statistics.percentOfTotal(cat.amount, categoriesTotal)}%",
                            amountText = money(cat.amount),
                        )
                        val tint = CategoryTint.tint(cat.name).colors(c.isDark).foreground
                        val share = if (top.signum() > 0) (cat.amount.toDouble() / top.toDouble()).toFloat().coerceIn(0f, 1f) else 0f
                        Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(c.divider)) {
                            Box(Modifier.fillMaxWidth(com.bucktrail.android.ui.components.filling(share)).height(6.dp).clip(CircleShape).background(tint))
                        }
                    }
                }
            }
        }
        // Tip T10 (Abitudini trovate): freccia in giù sulla riga Abitudini
        GuideInlineTipSlot(
            id = GuideTipId.T10_HABITS,
            condition = hasHabits,
            isDemoMode = data.ledger.demo,
            isPaywallOpen = isPaywallOpen,
            isModalSheetOpen = isModalSheetOpen,
            modifier = Modifier.padding(horizontal = 16.dp).padding(top = 12.dp),
        )
        Row(
            Modifier.padding(horizontal = 16.dp).padding(top = 10.dp).fillMaxWidth().heightIn(min = 44.dp)
                .clip(RoundedCornerShape(18.dp)).background(c.surface).border(1.dp, c.fog, RoundedCornerShape(18.dp))
                .clickable(role = Role.Button) {
                    guideController?.tips?.recordAction(GuideTipAction.OPENED_HABITS)
                    showHabits = true
                }.padding(horizontal = 16.dp, vertical = 14.dp).testTag("btn_openHabits"),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(SfIcons.forName("arrow.triangle.2.circlepath"), null, tint = c.ink, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.abitudini), style = Typo.rowName, color = c.ink, modifier = Modifier.weight(1f))
            Icon(SfIcons.forName("chevron.right"), null, tint = c.smoke, modifier = Modifier.size(14.dp))
        }
        Spacer(Modifier.height(24.dp).testTag("statistics_bottom_spacer"))
    }
}

@Composable
private fun CategoryStatHeader(name: String, percentText: String, amountText: String) {
    val c = Bt.colors
    val density = LocalDensity.current
    if (density.fontScale >= 1.5f) {
        CategoryStatHeaderStacked(name, percentText, amountText)
        return
    }
    val measurer = rememberTextMeasurer()
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val gapPx = with(density) { (8.dp * 2).roundToPx() }
        val nameWidth = measurer.measure(name, style = Typo.secondary, softWrap = false, maxLines = 1).size.width
        val pctWidth = measurer.measure(percentText, style = Typo.caption, softWrap = false, maxLines = 1).size.width
        val amountWidth = measurer.measure(amountText, style = Typo.rowAmount, softWrap = false, maxLines = 1).size.width
        if (nameWidth + pctWidth + amountWidth + gapPx <= constraints.maxWidth) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(name, style = Typo.secondary, color = c.ink, maxLines = 1, modifier = Modifier.weight(1f))
                Text(percentText, style = Typo.caption, color = c.smoke, maxLines = 1, softWrap = false)
                Text(amountText, style = Typo.rowAmount, color = c.ink, maxLines = 1, softWrap = false)
            }
        } else {
            CategoryStatHeaderStacked(name, percentText, amountText)
        }
    }
}

@Composable
private fun CategoryStatHeaderStacked(name: String, percentText: String, amountText: String) {
    val c = Bt.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(name, style = Typo.secondary, color = c.ink)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(percentText, style = Typo.caption, color = c.smoke, maxLines = 1, softWrap = false)
            Spacer(Modifier.weight(1f))
            FitText(amountText, Typo.rowAmount, c.ink, minScale = 0.6f)
        }
    }
}

@Composable
private fun SummaryTile(label: String, value: String, color: androidx.compose.ui.graphics.Color, modifier: Modifier, hero: Boolean = false) {
    val c = Bt.colors
    Column(
        modifier.clip(RoundedCornerShape(16.dp)).background(if (hero) c.hero else c.surface).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        FitText(label, Typo.caption, if (hero) c.heroSecondary else c.smoke, minScale = 0.75f)
        FitText(value, Typo.rowAmount, color, minScale = 0.65f)
    }
}

@Composable
private fun Legend(color: androidx.compose.ui.graphics.Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.xs.dp)) {
        Box(Modifier.size(12.dp, 8.dp).clip(RoundedCornerShape(2.dp)).background(color))
        Text(label, style = Typo.caption, color = Bt.colors.smoke)
    }
}

/** Barre affiancate per mese (uscite `ink`, entrate `heroAccent`), altezza 130, asse Y nascosto, mese selezionato in grassetto. */
@Composable
private fun TrendChart(trend: List<Statistics.MonthStat>, short: Boolean, summary: String, scrubbed: Int?, selected: YearMonth, onPick: (YearMonth) -> Unit, onScrub: (Int?) -> Unit) {
    val c = Bt.colors
    val locale = java.util.Locale.getDefault()
    val max = trend.maxOf { maxOf(it.expenses, it.income) }.toDouble().coerceAtLeast(1.0) * 1.08
    // Le barre si disegnano dal basso quando entri nella scheda o cambi 6/12 mesi (scala fissa: non cambia mentre crescono).
    val progress = androidx.compose.runtime.remember { androidx.compose.animation.core.Animatable(0f) }
    androidx.compose.runtime.LaunchedEffect(trend.size) {
        progress.snapTo(0f)
        progress.animateTo(1f, androidx.compose.animation.core.tween(700, 50, androidx.compose.animation.core.LinearEasing))
    }
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = false) { }.clearAndSetSemantics { contentDescription = summary }) {
        val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
        val scrub = androidx.compose.runtime.rememberUpdatedState(onScrub)
        val pick = androidx.compose.runtime.rememberUpdatedState(onPick)
        Canvas(Modifier.fillMaxWidth().height(108.dp).testTag("statistics_trend_chart").pointerInput(trend.size) {
            // Un tocco su una barra sceglie quel mese: tile e «Per categoria» seguono.
            detectTapGestures { p ->
                val i = (p.x / (size.width.toFloat() / trend.size)).toInt().coerceIn(0, trend.lastIndex)
                haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
                pick.value(trend[i].month)
            }
        }.pointerInput(trend.size) {
            var month = -1
            fun pick(x: Float) {
                val next = (x / (size.width.toFloat() / trend.size)).toInt().coerceIn(0, trend.lastIndex)
                if (next != month) {
                    month = next
                    haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
                    scrub.value(next)
                }
            }
            fun end() { month = -1; scrub.value(null) }
            detectDragGesturesAfterLongPress(
                onDragStart = { pick(it.x) },
                onDrag = { change, _ -> change.consume(); pick(change.position.x) },
                onDragEnd = ::end, onDragCancel = ::end,
            )
        }) {
            val slot = size.width / trend.size
            val barW = slot * 0.65f / 2
            val radius = CornerRadius(4.dp.toPx())
            trend.forEachIndexed { i, s ->
                val left = i * slot + (slot - barW * 2) / 2
                val dim = if (scrubbed != null) { if (scrubbed == i) 1f else 0.3f } else if (s.month == selected) 1f else 0.45f
                listOf(s.expenses to c.ink, s.income to c.heroAccent).forEachIndexed { k, (v, color) ->
                    // Un mese dopo l'altro: ognuno sale nella sua finestra di tempo.
                    val start = 0.45f * i / maxOf(trend.size - 1, 1)
                    val up = androidx.compose.animation.core.FastOutSlowInEasing.transform(((progress.value - start) / 0.55f).coerceIn(0f, 1f))
                    val h = (v.toDouble() / max * size.height).toFloat() * up
                    if (h > 0f) drawRoundRect(color.copy(alpha = dim), Offset(left + k * barW, size.height - h), Size(barW, h), radius)
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp)) {
            trend.forEachIndexed { i, s ->
                val label = Fmt.shortMonth(s.month, locale).let { if (short) it.take(1) else it }
                Text(
                    label, style = if (i == trend.lastIndex) Typo.tabLabel.copy(fontWeight = FontWeight.Bold) else Typo.tabLabel, color = c.smoke,
                    maxLines = 1, softWrap = false, textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.weight(1f),
                )
            }
        }
    }
}
