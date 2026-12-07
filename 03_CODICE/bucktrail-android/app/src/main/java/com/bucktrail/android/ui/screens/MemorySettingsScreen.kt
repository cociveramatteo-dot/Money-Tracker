package com.bucktrail.android.ui.screens

import android.text.format.DateFormat
import android.text.format.Formatter
import androidx.annotation.StringRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.memory.MemoryIdentity
import com.bucktrail.android.memory.MemoryPanelEntry
import com.bucktrail.android.memory.MemoryPanelEntry.Kind
import com.bucktrail.android.memory.MemoryPanelSnapshot
import com.bucktrail.android.ui.components.BarAction
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.Card
import com.bucktrail.android.ui.components.FilterChip
import com.bucktrail.android.ui.components.SheetPage
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private sealed interface MemoryConfirmation {
    data class Delete(val entry: MemoryPanelEntry) : MemoryConfirmation
    data object Forget : MemoryConfirmation
}

@Composable
internal fun MemorySettingsScreen(store: BankInboxStore, identity: MemoryIdentity, ledger: LedgerState, onClose: () -> Unit) {
    val c = Bt.colors
    val context = LocalContext.current
    val coroutine = rememberCoroutineScope()
    val scroll = rememberScrollState()
    var snapshot by remember(identity) { mutableStateOf<MemoryPanelSnapshot?>(null) }
    var loaded by remember(identity) { mutableStateOf(false) }
    var filter by remember(identity) { mutableStateOf<Kind?>(null) }
    var confirmation by remember(identity) { mutableStateOf<MemoryConfirmation?>(null) }
    var notice by remember(identity) { mutableStateOf<MemoryPanelEntry?>(null) }
    var busy by remember(identity) { mutableStateOf(false) }
    var failed by remember(identity) { mutableStateOf(false) }
    val entries = snapshot?.entries.orEmpty()
    val active = entries.filter { it.deletedAt == null }
    val deleted = entries.filter { it.deletedAt != null }.sortedByDescending { it.deletedAt }.take(20)
    val storage = Formatter.formatShortFileSize(context, snapshot?.bytes ?: 0)

    fun perform(showUndo: Boolean = false, action: suspend () -> Boolean) {
        if (busy) return
        busy = true
        val before = deleted.map { it.id }.toSet()
        coroutine.launch {
            try {
                val succeeded = action()
                val next = store.panelSnapshot(identity)
                snapshot = next
                notice = next?.entries?.firstOrNull { showUndo && succeeded && it.deletedAt != null && it.id !in before }
                failed = !succeeded && store.memoryIdentity() == identity
            } finally {
                busy = false
            }
        }
    }

    LaunchedEffect(identity) {
        if (!identity.demo) {
            for (attempt in 0..3) {
                snapshot = store.panelSnapshot(identity)
                if (snapshot != null) break
                delay(100)
            }
        }
        loaded = true
    }
    LaunchedEffect(notice) {
        if (notice != null) {
            delay(10_000)
            notice = null
        }
    }

    SheetPage(
        title = "", onDismiss = onClose, scroll = false,
        leading = {
            BarAction(stringResource(R.string.memory_panel_back), onClose, Modifier.testTag("memory_back"), pill = false)
        },
    ) {
        Column(Modifier.fillMaxSize().padding(horizontal = 20.dp)) {
            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(scroll).testTag("memory_scroll").padding(bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    stringResource(R.string.memory_panel_title), style = Typo.screenTitle, color = c.ink,
                    modifier = Modifier.testTag("memory_title").semantics { heading() },
                )
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(SfIcons.forName("checkmark.shield"), null, Modifier.size(14.dp), tint = c.smoke)
                    Text(stringResource(R.string.memory_panel_storage, storage), style = Typo.caption, color = c.smoke)
                }
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        "${stringResource(R.string.memory_panel_all)} (${number(active.size)})",
                        filter == null, { filter = null }, Modifier.testTag("memory_filter_all"),
                    )
                    Kind.entries.forEach { kind ->
                        FilterChip(
                            stringResource(kind.filterTitle), filter == kind, { filter = kind },
                            Modifier.testTag("memory_filter_${kind.name.lowercase(Locale.ROOT)}"),
                        )
                    }
                }
                if (!loaded) {
                    Card(Modifier.fillMaxWidth()) { CircularProgressIndicator(Modifier.size(24.dp), color = c.accent) }
                } else if (snapshot == null) {
                    MemoryEmpty(if (identity.demo) R.string.memory_panel_demo else R.string.memory_panel_unavailable, "memory_unavailable")
                } else {
                    val shown = active.filter { filter == null || it.kind == filter }
                    if (shown.isEmpty()) MemoryEmpty(R.string.memory_panel_empty, "memory_empty")
                    Kind.entries.forEach { kind ->
                        val rows = shown.filter { it.kind == kind }
                        if (rows.isNotEmpty()) MemorySection(kind.title, rows, ledger, busy, onDelete = {
                            confirmation = MemoryConfirmation.Delete(it)
                        }) { entry ->
                            perform { store.updateMemoryPanel(identity, entry, restore = true) }
                        }
                    }
                    if (filter == null) {
                        if (deleted.isNotEmpty()) {
                            MemorySection(R.string.memory_panel_deleted, deleted, ledger, busy, onDelete = {}) { entry ->
                                perform { store.updateMemoryPanel(identity, entry, restore = true) }
                            }
                        }
                        MemoryAction(
                            R.string.memory_panel_forget, "trash", MemoryActionKind.OUTLINE, "memory_forget",
                            enabled = !busy, modifier = Modifier.padding(top = 12.dp),
                        ) { confirmation = MemoryConfirmation.Forget }
                        Text(
                            stringResource(R.string.memory_panel_safe), style = Typo.caption, color = c.smoke,
                            textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }

            notice?.takeIf { removed -> deleted.any { it.id == removed.id } }?.let { entry ->
                Row(
                    Modifier.fillMaxWidth().padding(bottom = 8.dp).clip(RoundedCornerShape(16.dp))
                        .background(c.hero).padding(start = 12.dp, end = 4.dp).testTag("memory_undo_banner"),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        stringResource(R.string.memory_panel_removed, entry.title(ledger)), style = Typo.caption,
                        color = c.heroText, modifier = Modifier.weight(1f),
                    )
                    MemoryCompactButton(R.string.memory_panel_restore, "arrow.uturn.left", "memory_undo", !busy, true) {
                        perform { store.updateMemoryPanel(identity, entry, restore = true) }
                    }
                }
            }
        }
    }

    confirmation?.let { request ->
        MemoryConfirmationSheet(request, storage, ledger, onCancel = { confirmation = null }) {
            confirmation = null
            when (request) {
                is MemoryConfirmation.Delete -> perform(showUndo = true) { store.updateMemoryPanel(identity, request.entry, restore = false) }
                MemoryConfirmation.Forget -> perform { store.forgetMemoryFor(identity) }
            }
        }
    }
    if (failed) {
        BtAlert(
            stringResource(R.string.memory_panel_error), null, stringResource(android.R.string.ok),
            onConfirm = { failed = false }, onDismiss = { failed = false }, dismissLabel = "", destructive = false,
        )
    }
}

@Composable
private fun MemoryEmpty(@StringRes message: Int, tag: String) {
    Card(Modifier.fillMaxWidth()) {
        Text(stringResource(message), style = Typo.secondary, color = Bt.colors.smoke, modifier = Modifier.testTag(tag))
    }
}

@Composable
private fun MemorySection(
    @StringRes title: Int, entries: List<MemoryPanelEntry>, ledger: LedgerState, busy: Boolean,
    onDelete: (MemoryPanelEntry) -> Unit, onRestore: (MemoryPanelEntry) -> Unit,
) {
    val c = Bt.colors
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                stringResource(title), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.smoke,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            Text(number(entries.size), style = Typo.caption, color = c.smoke)
        }
        Card(Modifier.fillMaxWidth(), border = true) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                entries.forEachIndexed { index, entry ->
                    if (index != 0) ThinDivider(color = c.divider)
                    MemoryRow(entry, ledger, busy, { onDelete(entry) }, { onRestore(entry) })
                }
            }
        }
    }
}

@Composable
private fun MemoryRow(entry: MemoryPanelEntry, ledger: LedgerState, busy: Boolean, onDelete: () -> Unit, onRestore: () -> Unit) {
    val c = Bt.colors
    val deleted = entry.deletedAt != null
    val look = entry.appearance(ledger)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (!deleted) {
                val shape = RoundedCornerShape(12.dp)
                Box(Modifier.size(38.dp).background(look.fill, shape), contentAlignment = Alignment.Center) {
                    if (look.dashed) {
                        Canvas(Modifier.fillMaxSize()) {
                            val stroke = 1.dp.toPx()
                            drawRoundRect(
                                look.ink, Offset(stroke, stroke), Size(size.width - 2 * stroke, size.height - 2 * stroke),
                                CornerRadius(12.dp.toPx()), style = Stroke(
                                    stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())),
                                ),
                            )
                        }
                    }
                    Icon(SfIcons.forName(look.icon), null, Modifier.size(18.dp), tint = look.ink)
                }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    entry.title(ledger), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = if (deleted) c.smoke else c.ink,
                    textDecoration = if (deleted) TextDecoration.LineThrough else null,
                )
                val category = if (!deleted && entry.relation == "categorized") entry.categoryName(ledger) else null
                val badge = category ?: look.badge?.let { stringResource(it) }
                if (badge != null) {
                    Text(
                        badge, style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                        color = if (category != null) c.ink else look.ink,
                        modifier = Modifier.background(if (category != null) c.fog else look.fill, CircleShape)
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                }
                Text(entry.subtitle(ledger), style = Typo.caption, color = c.smoke)
            }
            if (deleted) {
                MemoryCompactButton(R.string.memory_panel_restore, "arrow.uturn.left", "memory_restore", !busy, false, onRestore)
            } else if (entry.kind != Kind.IGNORED) {
                Box(
                    Modifier.size(44.dp).clickable(enabled = !busy, role = Role.Button, onClick = onDelete).testTag("memory_delete"),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName("trash"), stringResource(R.string.memory_panel_delete), Modifier.size(18.dp), tint = c.smoke)
                }
            }
        }
        if (!deleted && entry.kind == Kind.IGNORED) {
            MemoryCompactButton(R.string.memory_panel_stop_ignoring, null, "memory_stop_ignoring", !busy, false, onDelete)
        }
    }
}

private data class MemoryAppearance(val icon: String, val ink: Color, val fill: Color, @StringRes val badge: Int? = null, val dashed: Boolean = false)

@Composable
private fun MemoryPanelEntry.appearance(ledger: LedgerState): MemoryAppearance {
    val c = Bt.colors
    if (deletedAt != null) return MemoryAppearance("", c.smoke, c.fog)
    return when (kind) {
        Kind.ACCOUNTS -> when {
            state == "suspended" || ledger.accounts.any { it.id.equals(target, ignoreCase = true) && it.isArchived } ->
                MemoryAppearance("creditcard", c.danger, c.dangerSoft, R.string.memory_panel_suspended)
            state == "verified" -> MemoryAppearance("lock.fill", c.accent, c.accentSoft, R.string.memory_panel_verified)
            else -> MemoryAppearance("creditcard", c.plannedText, c.plannedSoft, R.string.memory_panel_assumed, dashed = true)
        }
        Kind.NAMES -> MemoryAppearance(if (relation == "titled") "bookmark" else "bag.fill", c.accent, c.accentSoft)
        Kind.FORMATS -> when {
            corrections >= 2 -> MemoryAppearance("doc.fill", c.danger, c.dangerSoft, R.string.memory_panel_suspended)
            state == "consolidated" -> MemoryAppearance("doc.fill", c.accent, c.accentSoft, R.string.memory_panel_consolidated)
            else -> MemoryAppearance("doc.fill", c.plannedText, c.plannedSoft, R.string.memory_panel_provisional, dashed = true)
        }
        Kind.IGNORED -> MemoryAppearance("eye.slash", c.smoke, c.fog)
        Kind.TRANSFERS -> MemoryAppearance("arrow.left.arrow.right", c.transfer, c.transfer.copy(alpha = 0.13f))
        Kind.PEOPLE -> MemoryAppearance(
            "person.circle", c.accent, c.accentSoft, if (relation == "self") R.string.memory_panel_self else R.string.memory_panel_person,
        )
    }
}

@Composable
private fun MemoryPanelEntry.title(ledger: LedgerState): String {
    val bank = when (source) {
        "wallet" -> "Apple Wallet"
        "com.google.android.apps.walletnfcrel" -> "Google Wallet"
        "unicredit", "com.unicredit" -> "UniCredit"
        else -> source.replaceFirstChar { it.titlecase(Locale.getDefault()) }
    }
    return when (kind) {
        Kind.ACCOUNTS -> {
            val suffix = from.substringAfter(':', "")
            if (suffix.isBlank()) bank else "$bank · ••$suffix"
        }
        Kind.NAMES -> {
            val party = from.replaceFirstChar { it.titlecase(Locale.getDefault()) }
            when {
                relation == "titled" -> label ?: target
                deletedAt == null -> party
                else -> "$party → ${categoryName(ledger) ?: stringResource(R.string.memory_panel_missing_category)}"
            }
        }
        Kind.FORMATS -> {
            val res = if (confirmations == 1) R.string.memory_panel_format_one else R.string.memory_panel_format_many
            "$bank · ${stringResource(res, number(confirmations))}"
        }
        Kind.IGNORED -> label?.let { "$bank · «$it…»" } ?: bank
        Kind.TRANSFERS -> "${accountName(ledger, from)} → ${accountName(ledger, target)}"
        Kind.PEOPLE -> if (relation == "self") label ?: target else
            "${from.uppercase(Locale.getDefault())} → ${label ?: stringResource(R.string.memory_panel_person)}"
    }
}

@Composable
private fun MemoryPanelEntry.subtitle(ledger: LedgerState): String {
    if (deletedAt != null) return stringResource(R.string.memory_panel_deleted_note)
    val locale = Locale.getDefault()
    val date = SimpleDateFormat(DateFormat.getBestDateTimePattern(locale, "dMMM"), locale).format(Date(at * 1_000))
    if (kind == Kind.IGNORED) return stringResource(R.string.memory_panel_hits, number(confirmations), date)

    val parts = mutableListOf<String>()
    if (kind == Kind.ACCOUNTS) parts += accountName(ledger, target)
    if (relation == "titled") parts += stringResource(R.string.memory_panel_from, from.uppercase(Locale.getDefault()))
    if (detail != null) parts += stringResource(R.string.memory_panel_currency_alias, detail)
    if (relation == "self") parts += stringResource(R.string.memory_panel_self_note)
    parts += stringResource(if (corrections > 0 && kind != Kind.FORMATS) R.string.memory_panel_corrected else R.string.memory_panel_learned, date)
    if (confirmations > 0 && kind != Kind.FORMATS) {
        parts += stringResource(
            if (confirmations == 1) R.string.memory_panel_confirmation_one else R.string.memory_panel_confirmations,
            number(confirmations),
        )
    }
    return parts.joinToString(" · ")
}

private fun MemoryPanelEntry.categoryName(ledger: LedgerState): String? =
    ledger.categories.firstOrNull { it.id.equals(target, ignoreCase = true) }?.name ?: label

@Composable
private fun accountName(ledger: LedgerState, id: String): String =
    ledger.accounts.firstOrNull { it.id.equals(id, ignoreCase = true) }?.name ?: stringResource(R.string.memory_panel_missing_account)

private fun number(value: Int): String = NumberFormat.getIntegerInstance().format(value)

private val Kind.title: Int get() = when (this) {
    Kind.ACCOUNTS -> R.string.memory_panel_accounts
    Kind.NAMES -> R.string.memory_panel_names
    Kind.FORMATS -> R.string.memory_panel_formats
    Kind.IGNORED -> R.string.memory_panel_ignored
    Kind.TRANSFERS -> R.string.memory_panel_transfers
    Kind.PEOPLE -> R.string.memory_panel_people
}

private val Kind.filterTitle: Int get() = when (this) {
    Kind.NAMES -> R.string.memory_panel_filter_names
    Kind.FORMATS -> R.string.memory_panel_filter_formats
    Kind.IGNORED -> R.string.memory_panel_filter_ignored
    else -> title
}

@Composable
private fun MemoryCompactButton(
    @StringRes text: Int, icon: String?, tag: String, enabled: Boolean, banner: Boolean, onClick: () -> Unit,
) {
    val c = Bt.colors
    val ink = if (banner) c.heroAccent else c.ink
    Box(
        Modifier.heightIn(min = 44.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier.background(if (banner) c.heroDivider else c.fog.copy(alpha = 0.65f), CircleShape)
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            icon?.let { Icon(SfIcons.forName(it), null, Modifier.size(14.dp), tint = ink) }
            Text(stringResource(text), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = ink)
        }
    }
}

private enum class MemoryActionKind { OUTLINE, DESTRUCTIVE, CANCEL }

@Composable
private fun MemoryAction(
    @StringRes text: Int, icon: String?, kind: MemoryActionKind, tag: String,
    enabled: Boolean = true, modifier: Modifier = Modifier, onClick: () -> Unit,
) {
    val c = Bt.colors
    val shape = RoundedCornerShape(14.dp)
    val (fill, ink, border) = when (kind) {
        MemoryActionKind.OUTLINE -> Triple(c.dangerSoft, c.danger, c.danger)
        MemoryActionKind.DESTRUCTIVE -> Triple(c.danger, c.surface, c.danger)
        MemoryActionKind.CANCEL -> Triple(c.surface, c.ink, c.divider)
    }
    Row(
        modifier.fillMaxWidth().clip(shape).background(fill).border(1.dp, border, shape).heightIn(min = 48.dp)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag).padding(8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
    ) {
        icon?.let { Icon(SfIcons.forName(it), null, Modifier.size(16.dp), tint = ink) }
        Text(stringResource(text), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = ink, textAlign = TextAlign.Center)
    }
}

@Composable
private fun MemoryConfirmationSheet(request: MemoryConfirmation, storage: String, ledger: LedgerState, onCancel: () -> Unit, onConfirm: () -> Unit) {
    val c = Bt.colors
    val entry = (request as? MemoryConfirmation.Delete)?.entry
    val all = entry == null
    SheetPage(
        "", onCancel, modifier = Modifier.testTag("memory_confirmation"),
        bottomFraction = if (all) 0.61f else 0.49f,
    ) {
        Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                Box(Modifier.size(44.dp).background(c.dangerSoft, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
                    Icon(SfIcons.forName("exclamationmark.triangle.fill"), null, Modifier.size(22.dp), tint = c.danger)
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        stringResource(if (all) R.string.memory_panel_confirm_forget else R.string.memory_panel_confirm_delete),
                        style = Typo.sectionTitle, color = c.ink, modifier = Modifier.semantics { heading() },
                    )
                    Text(entry?.title(ledger) ?: stringResource(R.string.memory_panel_current, storage), style = Typo.caption, color = c.smoke)
                }
            }
            Text(
                stringResource(if (all) R.string.memory_panel_forget_body else R.string.memory_panel_delete_body),
                style = Typo.secondary, color = c.ink,
            )
            if (all) {
                Card(Modifier.fillMaxWidth(), padding = 12.dp) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (res in listOf(R.string.memory_panel_safe, R.string.memory_panel_rebuild)) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Icon(SfIcons.forName("checkmark.circle.fill"), null, Modifier.size(16.dp), tint = c.accent)
                                Text(stringResource(res), style = Typo.caption, color = if (res == R.string.memory_panel_safe) c.ink else c.smoke)
                            }
                        }
                    }
                }
            }
            val label = when {
                all -> R.string.memory_panel_forget
                entry?.kind == Kind.IGNORED -> R.string.memory_panel_stop_ignoring
                else -> R.string.memory_panel_delete
            }
            MemoryAction(label, "trash", MemoryActionKind.DESTRUCTIVE, "memory_confirm", onClick = onConfirm)
            MemoryAction(R.string.memory_panel_cancel, null, MemoryActionKind.CANCEL, "memory_cancel", onClick = onCancel)
        }
    }
}
