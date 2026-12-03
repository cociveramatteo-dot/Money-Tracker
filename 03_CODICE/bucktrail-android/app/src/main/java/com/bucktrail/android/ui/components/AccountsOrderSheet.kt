package com.bucktrail.android.ui.components

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountCategoryGroup
import com.bucktrail.android.domain.AccountGroupSortMode
import com.bucktrail.android.domain.AccountOrdering
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.AccountsDisplayMode
import com.bucktrail.android.domain.AccountsTabOrderState
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.accountTypeRes
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal

@Composable
fun accountGroupLabel(group: AccountCategoryGroup): String = stringResource(
    when (group) {
        AccountCategoryGroup.LIQUIDITY -> R.string.liquidita
        AccountCategoryGroup.SAVINGS -> R.string.account_group_savings
        AccountCategoryGroup.INVESTMENTS -> R.string.account_group_investments
    },
)

@Composable
fun accountGroupDotColor(group: AccountCategoryGroup): Color {
    val c = Bt.colors
    return when (group) {
        AccountCategoryGroup.LIQUIDITY -> c.accent
        AccountCategoryGroup.SAVINGS -> c.positive
        AccountCategoryGroup.INVESTMENTS -> c.planned
    }
}

/** R-14: Tasto «Importo ↑/↓» con animazione freccia rotante a 360° (rispetta Reduce Motion). */
@Composable
fun RotatingAmountSortButton(
    isActive: Boolean,
    isAscending: Boolean,
    tag: String,
    label: String = stringResource(R.string.importo),
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val context = LocalContext.current
    val reduceMotion = remember(context) {
        runCatching {
            android.provider.Settings.Global.getFloat(
                context.contentResolver,
                android.provider.Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            ) == 0f
        }.getOrDefault(false)
    }
    var spinTarget by remember { mutableFloatStateOf(0f) }
    val rotation by animateFloatAsState(
        targetValue = if (reduceMotion) 0f else spinTarget,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow),
        label = "amountArrowSpin",
    )

    Row(
        modifier
            .heightIn(min = 34.dp)
            .clip(CircleShape)
            .background(if (isActive) c.accent else c.fog)
            .clickable(role = Role.Button) {
                if (!reduceMotion) spinTarget += 360f
                onClick()
            }
            .padding(horizontal = 11.dp, vertical = 6.dp)
            .testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Text(
            label,
            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
            color = if (isActive) c.onAccent else c.ink,
        )
        Icon(
            SfIcons.forName(if (isAscending) "arrow.up" else "arrow.down"),
            null,
            tint = if (isActive) c.onAccent else c.ink,
            modifier = Modifier
                .size(12.dp)
                .graphicsLayer { rotationZ = rotation },
        )
    }
}

/** R-14: Foglio «Ordina conti» (Per categoria / Senza categorie / Conti archiviati). */
@Composable
fun AccountsOrderSheet(
    activeAccounts: List<AccountEntity>,
    archivedAccounts: List<AccountEntity>,
    balances: Map<String, BigDecimal>,
    currency: String,
    hidden: Boolean,
    initialJson: String,
    onSave: (String) -> Unit,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    var draft by remember(initialJson) { mutableStateOf(AccountsTabOrderState.decode(initialJson)) }

    fun orderedInCategory(cat: AccountCategoryGroup): List<AccountEntity> {
        val subset = activeAccounts.filter { AccountCategoryGroup.groupForRawType(it.type) == cat }
        return AccountOrdering.orderList(
            accounts = subset,
            sortMode = draft.sortModeFor(cat),
            customIds = draft.customIdsFor(cat),
            id = { it.id },
            name = { it.name },
            balance = { balances[it.id] ?: BigDecimal.ZERO },
            isExcluded = { it.isExcludedFromTotal },
        )
    }

    SheetPage(
        title = stringResource(R.string.account_order_title),
        onDismiss = onClose,
        leading = { BarAction(stringResource(R.string.annulla), onClose, Modifier.testTag("btn_cancelAccountsOrder")) },
        trailing = {
            BarAction(
                stringResource(R.string.fine),
                { onSave(draft.encodeJson()); onClose() },
                Modifier.testTag("btn_saveAccountsOrder"),
                bold = true,
            )
        },
    ) {
        Column(
            Modifier.padding(horizontal = Dim.screenMargin.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // Segmented mode: Per categoria / Senza categorie
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.fog)
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                listOf(
                    AccountsDisplayMode.BY_CATEGORY to (R.string.account_order_by_category to "orderMode_byCategory"),
                    AccountsDisplayMode.FLAT to (R.string.account_order_without_categories to "orderMode_flat"),
                ).forEach { (mode, meta) ->
                    val selected = draft.mode == mode
                    Box(
                        Modifier
                            .weight(1f)
                            .heightIn(min = 40.dp)
                            .clip(RoundedCornerShape(11.dp))
                            .background(if (selected) c.surface else Color.Transparent)
                            .clickable(role = Role.Tab) { draft = draft.copy(mode = mode) }
                            .semantics { this.selected = selected }
                            .testTag(meta.second),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            stringResource(meta.first),
                            style = Typo.secondary.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium),
                            color = if (selected) c.ink else c.smoke,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            if (draft.mode == AccountsDisplayMode.BY_CATEGORY) {
                Text(stringResource(R.string.account_order_category_hint), style = Typo.caption, color = c.smoke)
                val groups = draft.normalizedCategoryOrder
                groups.forEachIndexed { catIdx, cat ->
                    val catAccounts = orderedInCategory(cat)
                    val catSort = draft.sortModeFor(cat)
                    val dot = accountGroupDotColor(cat)

                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.size(9.dp).clip(CircleShape).background(dot))
                            Text(accountGroupLabel(cat), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
                            MoveArrowButton("chevron.up", enabled = catIdx > 0, tag = "btn_moveCatUp_${cat.raw}") {
                                val next = groups.toMutableList()
                                val item = next.removeAt(catIdx)
                                next.add(catIdx - 1, item)
                                draft = draft.copy(categoryOrder = next)
                            }
                            MoveArrowButton("chevron.down", enabled = catIdx < groups.lastIndex, tag = "btn_moveCatDown_${cat.raw}") {
                                val next = groups.toMutableList()
                                val item = next.removeAt(catIdx)
                                next.add(catIdx + 1, item)
                                draft = draft.copy(categoryOrder = next)
                            }
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            CustomSortChip(catSort == AccountGroupSortMode.CUSTOM, "btn_catSortCustom_${cat.raw}") {
                                draft = draft.withSortMode(cat, AccountGroupSortMode.CUSTOM)
                            }
                            RotatingAmountSortButton(
                                isActive = catSort != AccountGroupSortMode.CUSTOM,
                                isAscending = catSort == AccountGroupSortMode.AMOUNT_ASC,
                                tag = "btn_catSortAmount_${cat.raw}",
                            ) {
                                draft = draft.withSortMode(cat, catSort.toggledAmountDirection())
                            }
                        }

                        if (catAccounts.isEmpty()) {
                            Text(stringResource(R.string.account_order_empty_category), style = Typo.caption, color = c.smoke)
                        } else {
                            Column(
                                Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(c.surface)
                                    .border(1.dp, c.divider, RoundedCornerShape(16.dp)),
                            ) {
                                catAccounts.forEachIndexed { idx, acc ->
                                    if (idx > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                                    AccountOrderPreviewRow(
                                        account = acc,
                                        balance = balances[acc.id] ?: BigDecimal.ZERO,
                                        currency = currency,
                                        hidden = hidden,
                                        dotColor = dot,
                                        canMove = catSort == AccountGroupSortMode.CUSTOM && catAccounts.size > 1,
                                        canMoveUp = idx > 0,
                                        canMoveDown = idx < catAccounts.lastIndex,
                                        onMoveUp = {
                                            val ids = catAccounts.map { it.id }
                                            val moved = AccountOrdering.moveWithinCategory(ids, ids.toSet(), idx, idx - 1)
                                            draft = draft.withSortMode(cat, AccountGroupSortMode.CUSTOM).withCustomIds(cat, moved)
                                        },
                                        onMoveDown = {
                                            val ids = catAccounts.map { it.id }
                                            val moved = AccountOrdering.moveWithinCategory(ids, ids.toSet(), idx, idx + 1)
                                            draft = draft.withSortMode(cat, AccountGroupSortMode.CUSTOM).withCustomIds(cat, moved)
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            } else {
                // (b) Senza categorie
                val ordered = AccountOrdering.orderList(
                    accounts = activeAccounts,
                    sortMode = draft.flatSortMode,
                    customIds = draft.flatCustomIds,
                    id = { it.id },
                    name = { it.name },
                    balance = { balances[it.id] ?: BigDecimal.ZERO },
                    isExcluded = { it.isExcludedFromTotal },
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    CustomSortChip(draft.flatSortMode == AccountGroupSortMode.CUSTOM, "btn_flatSortCustom") {
                        draft = draft.copy(flatSortMode = AccountGroupSortMode.CUSTOM)
                    }
                    RotatingAmountSortButton(
                        isActive = draft.flatSortMode != AccountGroupSortMode.CUSTOM,
                        isAscending = draft.flatSortMode == AccountGroupSortMode.AMOUNT_ASC,
                        tag = "btn_flatSortAmount",
                    ) {
                        draft = draft.copy(flatSortMode = draft.flatSortMode.toggledAmountDirection())
                    }
                }
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(c.surface)
                        .border(1.dp, c.divider, RoundedCornerShape(16.dp)),
                ) {
                    ordered.forEachIndexed { idx, acc ->
                        if (idx > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                        val dot = accountGroupDotColor(AccountCategoryGroup.groupForRawType(acc.type))
                        AccountOrderPreviewRow(
                            account = acc,
                            balance = balances[acc.id] ?: BigDecimal.ZERO,
                            currency = currency,
                            hidden = hidden,
                            dotColor = dot,
                            canMove = draft.flatSortMode == AccountGroupSortMode.CUSTOM && ordered.size > 1,
                            canMoveUp = idx > 0,
                            canMoveDown = idx < ordered.lastIndex,
                            onMoveUp = {
                                val ids = ordered.map { it.id }.toMutableList()
                                val item = ids.removeAt(idx); ids.add(idx - 1, item)
                                draft = draft.copy(flatSortMode = AccountGroupSortMode.CUSTOM, flatCustomIds = ids)
                            },
                            onMoveDown = {
                                val ids = ordered.map { it.id }.toMutableList()
                                val item = ids.removeAt(idx); ids.add(idx + 1, item)
                                draft = draft.copy(flatSortMode = AccountGroupSortMode.CUSTOM, flatCustomIds = ids)
                            },
                        )
                    }
                }
            }

            // Conti archiviati
            if (archivedAccounts.isNotEmpty()) {
                ThinDivider(color = c.divider)
                Text(stringResource(R.string.archiviati), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.smoke)
                val orderedArch = AccountOrdering.orderList(
                    accounts = archivedAccounts,
                    sortMode = draft.archivedSortMode,
                    customIds = draft.archivedCustomIds,
                    id = { it.id },
                    name = { it.name },
                    balance = { balances[it.id] ?: BigDecimal.ZERO },
                    isExcluded = { it.isExcludedFromTotal },
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    CustomSortChip(draft.archivedSortMode == AccountGroupSortMode.CUSTOM, "btn_archivedSortCustom") {
                        draft = draft.copy(archivedSortMode = AccountGroupSortMode.CUSTOM)
                    }
                    RotatingAmountSortButton(
                        isActive = draft.archivedSortMode != AccountGroupSortMode.CUSTOM,
                        isAscending = draft.archivedSortMode == AccountGroupSortMode.AMOUNT_ASC,
                        tag = "btn_archivedSortAmount",
                    ) {
                        draft = draft.copy(archivedSortMode = draft.archivedSortMode.toggledAmountDirection())
                    }
                }
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(c.surface)
                        .border(1.dp, c.divider, RoundedCornerShape(16.dp)),
                ) {
                    orderedArch.forEachIndexed { idx, acc ->
                        if (idx > 0) ThinDivider(Modifier.padding(start = 14.dp), c.divider)
                        AccountOrderPreviewRow(
                            account = acc,
                            balance = balances[acc.id] ?: BigDecimal.ZERO,
                            currency = currency,
                            hidden = hidden,
                            dotColor = c.smoke,
                            canMove = draft.archivedSortMode == AccountGroupSortMode.CUSTOM && orderedArch.size > 1,
                            canMoveUp = idx > 0,
                            canMoveDown = idx < orderedArch.lastIndex,
                            onMoveUp = {
                                val ids = orderedArch.map { it.id }.toMutableList()
                                val item = ids.removeAt(idx); ids.add(idx - 1, item)
                                draft = draft.copy(archivedSortMode = AccountGroupSortMode.CUSTOM, archivedCustomIds = ids)
                            },
                            onMoveDown = {
                                val ids = orderedArch.map { it.id }.toMutableList()
                                val item = ids.removeAt(idx); ids.add(idx + 1, item)
                                draft = draft.copy(archivedSortMode = AccountGroupSortMode.CUSTOM, archivedCustomIds = ids)
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CustomSortChip(active: Boolean, tag: String, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        Modifier
            .heightIn(min = 34.dp)
            .clip(CircleShape)
            .background(if (active) c.accent else c.fog)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 11.dp, vertical = 6.dp)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            stringResource(R.string.account_sort_custom),
            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
            color = if (active) c.onAccent else c.ink,
        )
    }
}

@Composable
private fun MoveArrowButton(icon: String, enabled: Boolean, tag: String, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        Modifier
            .size(30.dp)
            .clip(CircleShape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            SfIcons.forName(icon),
            null,
            tint = if (enabled) c.ink else c.smoke.copy(alpha = 0.3f),
            modifier = Modifier.size(14.dp),
        )
    }
}

@Composable
private fun AccountOrderPreviewRow(
    account: AccountEntity,
    balance: BigDecimal,
    currency: String,
    hidden: Boolean,
    dotColor: Color,
    canMove: Boolean,
    canMoveUp: Boolean,
    canMoveDown: Boolean,
    onMoveUp: () -> Unit,
    onMoveDown: () -> Unit,
) {
    val c = Bt.colors
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(dotColor))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(account.name, style = Typo.rowName, color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val typeLabel = stringResource(accountTypeRes(AccountType.from(account.type)))
            val sub = if (account.isExcludedFromTotal) "$typeLabel · ${stringResource(R.string.escluso_dal_totale)}" else typeLabel
            Text(sub, style = Typo.caption, color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(
            if (hidden) Fmt.HIDDEN else Fmt.currency(balance, currency),
            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
            color = c.smoke,
            maxLines = 1,
        )
        if (canMove) {
            MoveArrowButton("arrow.up", canMoveUp, "btn_moveAccUp_${account.name}", onMoveUp)
            MoveArrowButton("arrow.down", canMoveDown, "btn_moveAccDown_${account.name}", onMoveDown)
        }
    }
}
