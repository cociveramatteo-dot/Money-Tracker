package com.bucktrail.android.ui.components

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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bucktrail.android.R
import com.bucktrail.android.ui.OverdueConfirmDelay
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

/** R-10: Alert «Rimanda» con scelta Riprogramma o Elimina (rosso) + Annulla. */
@Composable
fun PostponeOverdueDialog(
    transactionName: String,
    onReschedule: () -> Unit,
    onDelete: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = Bt.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surface,
        titleContentColor = c.ink,
        textContentColor = c.smoke,
        title = { Text(stringResource(R.string.rimanda), style = Typo.sectionTitle, color = c.ink) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.postpone_alert_message, transactionName), style = Typo.secondary, color = c.smoke)
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(c.accentSoft)
                            .clickable(role = Role.Button, onClick = onReschedule)
                            .testTag("btn_postponeReschedule")
                            .padding(horizontal = 16.dp),
                        contentAlignment = Alignment.CenterStart,
                    ) {
                        Text(
                            stringResource(R.string.riprogramma),
                            style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                        )
                    }
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(c.dangerSoft)
                            .clickable(role = Role.Button, onClick = onDelete)
                            .testTag("btn_postponeDelete")
                            .padding(horizontal = 16.dp),
                        contentAlignment = Alignment.CenterStart,
                    ) {
                        Text(
                            stringResource(R.string.elimina),
                            style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                            color = c.danger,
                        )
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.annulla), color = c.ink)
            }
        },
    )
}

/** R-10: Calendario personalizzato «Riprogramma» con x annulla, Salva abilitato solo su data valida > oggi/spesa, frecce mese, picker mese/anno e riga testo sotto il calendario. */
@Composable
fun RescheduleDateSheet(
    transactionName: String,
    originalDate: LocalDate,
    today: LocalDate,
    onSave: (LocalDate) -> Unit,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val locale = Locale.getDefault()
    val minDay = remember(originalDate, today) { OverdueConfirmDelay.minRescheduleDay(originalDate, today) }
    var displayedMonth by remember(minDay) { mutableStateOf(YearMonth.from(minDay)) }
    var selectedDay by remember { mutableStateOf<LocalDate?>(null) }
    var monthMenuOpen by remember { mutableStateOf(false) }

    val isValidSelection = selectedDay != null && !selectedDay!!.isBefore(minDay)
    val canGoPrev = displayedMonth.minusMonths(1).atEndOfMonth().let { !it.isBefore(minDay) }
    val monthFormatter = remember(locale) { DateTimeFormatter.ofPattern("MMMM yyyy", locale) }
    val longDateFormatter = remember(locale) { DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(locale) }

    val weekdayLabels = remember(locale) {
        listOf(
            DayOfWeek.MONDAY, DayOfWeek.TUESDAY, DayOfWeek.WEDNESDAY,
            DayOfWeek.THURSDAY, DayOfWeek.FRIDAY, DayOfWeek.SATURDAY, DayOfWeek.SUNDAY,
        ).map { it.getDisplayName(TextStyle.NARROW, locale) }
    }

    val selectableMonths = remember(minDay) {
        val start = YearMonth.from(minDay)
        (0 until 36).map { start.plusMonths(it.toLong()) }
    }

    SheetPage(
        title = stringResource(R.string.riprogramma),
        onDismiss = onClose,
        leading = {
            Box(
                Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button, onClick = onClose)
                    .testTag("btn_rescheduleCancel"),
                contentAlignment = Alignment.Center,
            ) {
                Icon(SfIcons.forName("xmark"), stringResource(R.string.annulla), tint = c.ink, modifier = Modifier.size(18.dp))
            }
        },
        trailing = {
            BarAction(
                text = stringResource(R.string.salva),
                onClick = {
                    val chosen = selectedDay
                    if (chosen != null && !chosen.isBefore(minDay)) {
                        onSave(chosen)
                        onClose()
                    }
                },
                bold = true,
                enabled = isValidSelection,
                modifier = Modifier.testTag("btn_rescheduleSave"),
            )
        },
    ) {
        Column(
            Modifier.padding(horizontal = Dim.screenMargin.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(transactionName, style = Typo.rowName, color = c.smoke)

            // Card calendario
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(c.surface)
                    .border(1.dp, c.divider, RoundedCornerShape(20.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                // Intestazione mese + frecce + selettore mese/anno
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Box(
                        Modifier
                            .size(40.dp)
                            .clip(CircleShape)
                            .clickable(enabled = canGoPrev, role = Role.Button) {
                                displayedMonth = displayedMonth.minusMonths(1)
                            }
                            .testTag("btn_reschedulePrevMonth"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            SfIcons.forName("chevron.left"),
                            null,
                            tint = if (canGoPrev) c.ink else c.smoke.copy(alpha = 0.35f),
                            modifier = Modifier.size(16.dp),
                        )
                    }

                    Box {
                        Row(
                            Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(c.fog)
                                .clickable(role = Role.Button) { monthMenuOpen = true }
                                .padding(horizontal = 12.dp, vertical = 6.dp)
                                .testTag("btn_rescheduleMonthYear"),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                displayedMonth.atDay(1).format(monthFormatter).replaceFirstChar { it.titlecase(locale) },
                                style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                                color = c.ink,
                            )
                            Icon(SfIcons.forName("chevron.down"), null, tint = c.smoke, modifier = Modifier.size(12.dp))
                        }
                        DropdownMenu(monthMenuOpen, { monthMenuOpen = false }) {
                            selectableMonths.forEach { ym ->
                                DropdownMenuItem(
                                    text = {
                                        val label = ym.atDay(1).format(monthFormatter).replaceFirstChar { it.titlecase(locale) }
                                        Text(label + if (ym == displayedMonth) "  ✓" else "")
                                    },
                                    onClick = {
                                        displayedMonth = ym
                                        monthMenuOpen = false
                                    },
                                )
                            }
                        }
                    }

                    Box(
                        Modifier
                            .size(40.dp)
                            .clip(CircleShape)
                            .clickable(role = Role.Button) {
                                displayedMonth = displayedMonth.plusMonths(1)
                            }
                            .testTag("btn_rescheduleNextMonth"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(SfIcons.forName("chevron.right"), null, tint = c.ink, modifier = Modifier.size(16.dp))
                    }
                }

                // Intestazione giorni della settimana (Lun..Dom)
                Row(Modifier.fillMaxWidth()) {
                    weekdayLabels.forEach { sym ->
                        Text(
                            sym,
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.smoke,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }

                // Griglia giorni
                val firstDay = displayedMonth.atDay(1)
                val leadingBlanks = firstDay.dayOfWeek.value - 1 // 0 for Monday
                val totalDays = displayedMonth.lengthOfMonth()
                val cells = List<LocalDate?>(leadingBlanks) { null } + (1..totalDays).map { displayedMonth.atDay(it) }
                val rows = cells.chunked(7)

                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    rows.forEach { week ->
                        Row(Modifier.fillMaxWidth()) {
                            for (i in 0 until 7) {
                                val day = week.getOrNull(i)
                                Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                                    if (day != null) {
                                        val enabled = !day.isBefore(minDay)
                                        val isSelected = selectedDay == day
                                        Box(
                                            Modifier
                                                .size(38.dp)
                                                .clip(CircleShape)
                                                .background(if (isSelected) c.accent else androidx.compose.ui.graphics.Color.Transparent)
                                                .clickable(enabled = enabled, role = Role.Button) {
                                                    selectedDay = day
                                                }
                                                .testTag(if (enabled) "reschedule_day_${day.dayOfMonth}" else "reschedule_day_disabled_${day.dayOfMonth}"),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Text(
                                                day.dayOfMonth.toString(),
                                                style = Typo.secondary.copy(
                                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                    fontFeatureSettings = "tnum",
                                                ),
                                                color = when {
                                                    isSelected -> c.onAccent
                                                    enabled -> c.ink
                                                    else -> c.smoke.copy(alpha = 0.3f)
                                                },
                                            )
                                        }
                                    } else {
                                        Spacer(Modifier.height(38.dp))
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Riga di testo sotto il calendario compilata al tocco sul calendario
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .border(1.dp, if (isValidSelection) c.accent else c.divider, RoundedCornerShape(14.dp))
                    .padding(horizontal = 16.dp, vertical = 14.dp)
                    .testTag("reschedule_selectedDateText"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(
                    SfIcons.forName("calendar"),
                    null,
                    tint = if (isValidSelection) c.accent else c.smoke,
                    modifier = Modifier.size(18.dp),
                )
                val chosen = selectedDay
                if (chosen != null && isValidSelection) {
                    Text(
                        chosen.format(longDateFormatter),
                        style = Typo.rowName.copy(fontWeight = FontWeight.Medium, fontSize = 15.sp),
                        color = c.ink,
                    )
                } else {
                    Text(
                        stringResource(R.string.reschedule_pick_date_hint),
                        style = Typo.secondary,
                        color = c.smoke,
                    )
                }
            }
        }
    }
}
