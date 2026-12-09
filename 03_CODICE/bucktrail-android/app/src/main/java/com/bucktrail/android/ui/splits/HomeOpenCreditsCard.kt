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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.components.CategoryIconBox
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Dim
import com.bucktrail.android.ui.theme.Typo
import java.math.BigDecimal
import java.math.MathContext
import java.time.LocalDate
import java.util.UUID

/** Elemento pronto per la card Home «Da recuperare» (§6.3, mockup 05–06). */
data class HomeOpenCreditItem(
    val splitId: UUID,
    val expenseName: String,
    val expenseDate: LocalDate,
    val categoryName: String,
    val categorySymbol: String,
    val remaining: BigDecimal,
    val totalOwed: BigDecimal,
    val totalReceived: BigDecimal,
    val pendingPeopleSummary: String,
) {
    val receivedFraction: Double
        get() = if (totalOwed.signum() > 0) {
            totalReceived.divide(totalOwed, MathContext.DECIMAL64).toDouble().coerceIn(0.0, 1.0)
        } else 0.0
}

/**
 * Sezione a tendina «Da recuperare» in Home (§6.3, mockup 05 chiusa / 06 aperta).
 * Visibile solo quando esiste almeno un credito aperto e valido; stato aperto/chiuso persistito in AppPrefs.
 */
@Composable
fun HomeOpenCreditsCard(
    items: List<HomeOpenCreditItem>,
    totalCount: Int,
    totalRemaining: BigDecimal,
    currencyCode: String,
    hideBalance: Boolean,
    today: LocalDate,
    expanded: Boolean,
    onToggleExpanded: () -> Unit,
    onSelectSplit: (UUID) -> Unit,
    onSeeAll: () -> Unit,
    onShowPeople: () -> Unit,
    modifier: Modifier = Modifier,
    /** Ancora del giro: va applicata DOPO il margine esterno, così il buco prende solo il blocco (S-91r). */
    anchorModifier: Modifier = Modifier,
) {
    if (items.isEmpty()) return
    val c = Bt.colors
    val res = LocalContext.current.resources
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    fun moneyText(value: BigDecimal) = if (hideBalance) "•••• ${Fmt.currencySymbol(currencyCode)}" else Fmt.currency(value, currencyCode)

    val countSubtitle = pluralStringResource(R.plurals.split_open_credits_count, totalCount, totalCount)
    val stateText = stringResource(if (expanded) R.string.split_state_open else R.string.split_state_closed)
    val cardShape = RoundedCornerShape(20.dp)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = Dim.cardMargin.dp)
            .then(anchorModifier)
            .clip(cardShape)
            .background(c.surface)
            .border(1.dp, c.planned.copy(alpha = 0.35f), cardShape)
            .testTag("home_openCreditsCard"),
    ) {
        // Header cliccabile
        val headerMod = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onToggleExpanded)
            .semantics(mergeDescendants = true) { stateDescription = stateText }
            .padding(horizontal = 14.dp, vertical = 14.dp)
            .testTag("home_openCreditsCard_toggle")

        val iconBox: @Composable () -> Unit = {
            Box(
                Modifier.size(40.dp).clip(RoundedCornerShape(13.dp)).background(c.plannedSoft),
                contentAlignment = Alignment.Center,
            ) {
                Icon(SfIcons.forName("person.2.fill"), null, tint = c.plannedText, modifier = Modifier.size(18.dp))
            }
        }
        val titleBlock: @Composable (Modifier) -> Unit = { m ->
            Column(m, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    stringResource(R.string.split_to_recover),
                    style = Typo.sectionTitle,
                    color = c.ink,
                    maxLines = if (largeFont) 2 else 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(countSubtitle, style = Typo.caption, color = c.smoke, maxLines = 1)
            }
        }
        val amountAndChevron: @Composable () -> Unit = {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    moneyText(totalRemaining),
                    style = Typo.sectionTitle.copy(fontFeatureSettings = "tnum"),
                    color = c.plannedText,
                    maxLines = 1,
                    modifier = Modifier.testTag("home_openCreditsCard_total"),
                )
                Icon(
                    SfIcons.forName(if (expanded) "chevron.up" else "chevron.down"),
                    null,
                    tint = c.smoke,
                    modifier = Modifier.size(15.dp),
                )
            }
        }

        if (largeFont) {
            Column(headerMod, verticalArrangement = Arrangement.spacedBy(Dim.s.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                    iconBox()
                    titleBlock(Modifier.weight(1f))
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { amountAndChevron() }
            }
        } else {
            Row(headerMod, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Dim.m.dp)) {
                iconBox()
                titleBlock(Modifier.weight(1f))
                amountAndChevron()
            }
        }

        AnimatedVisibility(
            visible = expanded,
            enter = fadeIn() + expandVertically(),
            exit = fadeOut() + shrinkVertically(),
        ) {
            Column {
                Column(
                    Modifier.padding(horizontal = 14.dp).padding(bottom = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    items.forEach { item ->
                        HomeCreditRowCard(
                            item = item,
                            today = today,
                            res = res,
                            money = ::moneyText,
                            largeFont = largeFont,
                            onClick = { onSelectSplit(item.splitId) },
                        )
                    }
                }
                Box(Modifier.fillMaxWidth().padding(horizontal = 14.dp).height(1.dp).background(c.divider))
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Row(
                        Modifier
                            .heightIn(min = 40.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(c.accentSoft)
                            .clickable(role = Role.Button, onClick = onShowPeople)
                            .padding(horizontal = 14.dp)
                            .testTag("home_openCredits_perPerson"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Icon(SfIcons.forName("person.2.fill"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                        Text(
                            stringResource(R.string.split_per_person_summary),
                            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            maxLines = 1,
                        )
                    }
                    Row(
                        Modifier
                            .heightIn(min = 44.dp)
                            .clickable(role = Role.Button, onClick = onSeeAll)
                            .padding(horizontal = 4.dp)
                            .testTag("home_openCredits_seeAll"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            stringResource(R.string.vedi_tutti),
                            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            maxLines = 1,
                        )
                        Icon(SfIcons.forName("chevron.right"), null, tint = c.accent, modifier = Modifier.size(14.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun HomeCreditRowCard(
    item: HomeOpenCreditItem,
    today: LocalDate,
    res: android.content.res.Resources,
    money: (BigDecimal) -> String,
    largeFont: Boolean,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val barA11y = res.getString(R.string.split_received_of, money(item.totalReceived), money(item.totalOwed))
    val ofTotalText = res.getString(R.string.split_of_total, money(item.totalOwed))
    val subtitle = listOf(Fmt.dayMonth(item.expenseDate, today, res), item.pendingPeopleSummary)
        .filter { it.isNotEmpty() }
        .joinToString(" · ")

    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(c.paper)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .padding(12.dp)
            .testTag("home_openCreditRow_${item.expenseName}"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (largeFont) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(item.expenseName, style = Typo.rowName, color = c.ink)
                Text(subtitle, style = Typo.caption, color = c.smoke)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Bottom) {
                    Text(money(item.remaining), style = Typo.rowAmount, color = c.plannedText)
                    Text(ofTotalText, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke)
                }
            }
        } else {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Dim.m.dp),
            ) {
                CategoryIconBox(item.categorySymbol, item.categoryName, size = 38.dp, radius = 12.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(item.expenseName, style = Typo.rowName, color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(subtitle, style = Typo.caption, color = c.smoke, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    FitText(money(item.remaining), Typo.rowAmount, c.plannedText, minScale = 0.7f)
                    Text(ofTotalText, style = Typo.caption.copy(fontFeatureSettings = "tnum"), color = c.smoke, maxLines = 1, softWrap = false)
                }
            }
        }
        SplitProgressBar(
            style = SplitProgressBarStyle.Open(item.receivedFraction),
            height = 5.dp,
            accessibilityText = barA11y,
        )
    }
}
