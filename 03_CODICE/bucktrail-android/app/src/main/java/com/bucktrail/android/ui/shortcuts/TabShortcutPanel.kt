package com.bucktrail.android.ui.shortcuts

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.bucktrail.android.ui.components.popIn
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.Tab
import com.bucktrail.android.ui.components.tintedShadow
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.guideAnchor
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.temporal.WeekFields
import java.util.Locale

/** Le scorciatoie che si aprono tenendo premuta un'icona della barra. */
enum class TabShortcut(val id: String, val sfIcon: String, val titleRes: Int) {
    WhatIf("whatIf", "plus.forwardslash.minus", R.string.shortcut_what_if),
    FixedExpenses("fixedExpenses", "arrow.up.right", R.string.shortcut_fixed_expenses),
    FixedIncome("fixedIncome", "arrow.down.left", R.string.shortcut_fixed_income),
    Search("search", "magnifyingglass", R.string.shortcut_search),
    ToConfirm("toConfirm", "clock", R.string.da_confermare),
    Reimburse("reimburse", "person.2", R.string.split_to_reimburse),
    NewBudget("newBudget", "gauge", R.string.shortcut_new_budget),
    NewGoal("newGoal", "flag", R.string.shortcut_new_goal),
    BudgetHistory("budgetHistory", "clock.arrow.circlepath", R.string.storico_budget),
    NewAccount("newAccount", "creditcard", R.string.nuovo_conto),
    Transfer("transfer", "arrow.left.arrow.right", R.string.trasferimento_tra_conti);

    companion object {
        fun listFor(tab: Tab): List<TabShortcut> = when (tab) {
            Tab.Home -> listOf(WhatIf, FixedExpenses, FixedIncome)
            Tab.Movements -> listOf(Search, ToConfirm, Reimburse)
            Tab.Statistics -> emptyList()
            Tab.Plan -> listOf(NewBudget, NewGoal, BudgetHistory)
            Tab.Accounts -> listOf(NewAccount, Transfer)
        }
    }
}

/** Pannello nero (come la card del Sentiero) che si apre sopra la barra tenendo premuta un'icona. */
@Composable
fun TabShortcutPanel(
    tab: Tab,
    title: String,
    overdueCount: Int,
    hasSplits: Boolean,
    demo: Boolean,
    onSelect: (TabShortcut) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(24.dp)
    val density = LocalDensity.current
    // Testo grande: il pannello cresce fino a 1.4x, oltre non starebbe sopra la barra.
    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, 1.4f))) {
        Column(
            modifier
                .guideAnchor(GuideAnchorId.TAB_SHORTCUT_PANEL, cornerRadiusDp = 24f, paddingDp = 5f)
                .tintedShadow(18.dp, shape, androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.28f))
                .clip(shape).background(c.hero)
                // Bordo sottile: in tema scuro il pannello non si confonde con lo sfondo.
                .border(1.dp, c.heroSecondary.copy(alpha = 0.22f), shape)
                // I tocchi sul pannello non passano al velo che lo chiude.
                .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) {}
                .testTag("shortcutPanel"),
        ) {
            Row(Modifier.fillMaxWidth().padding(start = 18.dp, end = 2.dp, top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = Typo.sectionTitle, color = c.heroText, modifier = Modifier.weight(1f).semantics { heading() })
                val close = stringResource(R.string.chiudi)
                Box(
                    Modifier.size(48.dp).clickable(role = Role.Button, onClick = onClose).semantics { contentDescription = close }.testTag("shortcutPanel_close"),
                    contentAlignment = Alignment.Center,
                ) { Icon(SfIcons.forName("xmark"), null, tint = c.heroSecondary, modifier = Modifier.size(16.dp)) }
            }
            if (tab == Tab.Statistics) {
                AppOpenCalendar(demo, Modifier.padding(start = 14.dp, end = 14.dp, bottom = 14.dp))
            } else {
                Column(Modifier.padding(start = 6.dp, end = 6.dp, bottom = 8.dp)) {
                    TabShortcut.listFor(tab).forEachIndexed { position, shortcut ->
                        val enabled = when (shortcut) {
                            TabShortcut.ToConfirm -> overdueCount > 0
                            TabShortcut.Reimburse -> hasSplits
                            else -> true
                        }
                        Row(
                            Modifier.popIn(position * 2 + 2, rise = 10, from = 1f).fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp))
                                .clickable(enabled = enabled, role = Role.Button) { onSelect(shortcut) }
                                .alpha(if (enabled) 1f else 0.4f).padding(horizontal = 12.dp)
                                .testTag("shortcut_${shortcut.id}"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Box(Modifier.width(24.dp), contentAlignment = Alignment.Center) {
                                Icon(SfIcons.forName(shortcut.sfIcon), null, tint = c.heroAccent, modifier = Modifier.size(19.dp))
                            }
                            Text(stringResource(shortcut.titleRes), style = Typo.rowName, color = c.heroText, modifier = Modifier.weight(1f))
                            if (shortcut == TabShortcut.ToConfirm) Text("$overdueCount", style = Typo.secondary, color = c.heroSecondary)
                        }
                    }
                }
            }
        }
    }
}

/** Calendario delle aperture: quadratino verde se quel giorno l'app è stata aperta, vuoto se no. */
@Composable
private fun AppOpenCalendar(demo: Boolean, modifier: Modifier = Modifier) {
    val c = Bt.colors
    val context = LocalContext.current
    val locale = Locale.getDefault()
    val today = remember { LocalDate.now() }
    val opened = remember(demo) { if (demo) AppOpenLog.sampleDays(today) else AppOpenLog.days(context) }
    var offset by remember { mutableIntStateOf(0) }
    var showPercent by remember { mutableStateOf(false) }
    val month = YearMonth.from(today).plusMonths(offset.toLong())
    val firstMonth = remember(opened) { YearMonth.from(opened.minOrNull()?.let(LocalDate::parse) ?: today) }
    val model = remember(month, opened) { AppOpenMonth.of(month, today, opened, WeekFields.of(locale).firstDayOfWeek) }
    val counter = if (showPercent) "${model.percent}%" else "${model.openedCount}/${model.days.size}"

    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            CalendarArrow("chevron.left", stringResource(R.string.mese_precedente), month > firstMonth, "calendar_previous") { offset-- }
            Text(
                month.atDay(1).format(DateTimeFormatter.ofPattern("MMM yyyy", locale)).replaceFirstChar { it.titlecase(locale) },
                style = Typo.rowName, color = c.heroText, maxLines = 1, modifier = Modifier.testTag("calendar_month"),
            )
            CalendarArrow("chevron.right", stringResource(R.string.mese_successivo), offset < 0, "calendar_next") { offset++ }
            Spacer(Modifier.weight(1f))
            // Tocco: alterna «giorni verdi / giorni del mese» e percentuale.
            Box(
                Modifier.widthIn(min = 56.dp).heightIn(min = 48.dp).clickable(role = Role.Button) { showPercent = !showPercent }.testTag("calendar_counter"),
                contentAlignment = Alignment.CenterEnd,
            ) { Text(counter, style = Typo.rowName, color = c.heroAccent, textAlign = TextAlign.End) }
        }
        val cells: List<AppOpenMonth.Day?> = List(model.leadingBlanks) { null } + model.days
        Column(
            Modifier.semantics(mergeDescendants = true) { contentDescription = "${model.openedCount}/${model.days.size}" }.testTag("calendar_grid"),
            verticalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            cells.chunked(7).forEachIndexed { row, week ->
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    repeat(7) { index ->
                        val day = week.getOrNull(index)
                        val position = row * 7 + index
                        val cell = RoundedCornerShape(6.dp)
                        Box(
                            Modifier.weight(1f).aspectRatio(1f).popIn(position / 4, rise = 0, from = 0.5f).then(
                                if (day == null) Modifier else Modifier.clip(cell)
                                    .background(if (day.opened) c.heroAccent else c.heroText.copy(alpha = if (day.isFuture) 0.05f else 0.13f))
                                    .then(if (day.isToday) Modifier.border(1.5.dp, c.heroText, cell) else Modifier),
                            ),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarArrow(icon: String, description: String, enabled: Boolean, tag: String, onClick: () -> Unit) {
    Box(
        Modifier.width(32.dp).heightIn(min = 48.dp).alpha(if (enabled) 1f else 0.3f)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).semantics { contentDescription = description }.testTag(tag),
        contentAlignment = Alignment.Center,
    ) { Icon(SfIcons.forName(icon), null, tint = Bt.colors.heroSecondary, modifier = Modifier.size(16.dp)) }
}
