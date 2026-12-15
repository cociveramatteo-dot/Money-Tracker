package com.bucktrail.android.ui.screens

import com.bucktrail.android.ui.components.cascadeIn
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toData
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Balance
import com.bucktrail.android.domain.HomeProjection
import com.bucktrail.android.domain.SplitDeletion
import com.bucktrail.android.domain.SplitResult
import com.bucktrail.android.domain.SplitStatus
import com.bucktrail.android.ui.AppData
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.OverduePlannedMovements
import com.bucktrail.android.ui.components.EmptyState
import com.bucktrail.android.ui.components.FitText
import com.bucktrail.android.ui.components.HeroCard
import com.bucktrail.android.ui.components.RoundIconButton
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.components.ThinDivider
import com.bucktrail.android.ui.components.TrailView
import com.bucktrail.android.ui.components.dashedBorder
import com.bucktrail.android.ui.sortedForDisplay
import com.bucktrail.android.ui.splits.HomeOpenCreditItem
import com.bucktrail.android.ui.splits.HomeOpenCreditsCard
import com.bucktrail.android.ui.guide.GuideAnchorId
import com.bucktrail.android.ui.guide.GuideEmptyStateView
import com.bucktrail.android.ui.guide.GuideGettingStartedCard
import com.bucktrail.android.ui.guide.GuideGettingStartedProgress
import com.bucktrail.android.ui.guide.GuideInlineTipSlot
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
import java.util.Locale
import java.util.UUID

private val EPS = BigDecimal("0.001")

internal data class HomeHeroFooterState(
    val expectedBalance: BigDecimal?,
    val openCreditsTotal: BigDecimal?,
) {
    val hasFooter: Boolean get() = expectedBalance != null || openCreditsTotal != null

    /** Il sentiero compare solo se c'è qualcosa da prevedere: spesa fissa nel mese (anche già pagata), pianificato o credito da recuperare. */
    fun showsTrail(hasFixedExpenses: Boolean): Boolean = hasFixedExpenses || hasFooter

    companion object {
        fun make(
            plannedDelta: BigDecimal,
            expectedWithCredits: BigDecimal,
            appliedCredits: BigDecimal,
            openCreditsTotal: BigDecimal,
        ): HomeHeroFooterState {
            val hasPlanned = plannedDelta.abs() > EPS
            val showExpected = hasPlanned || appliedCredits.compareTo(BigDecimal.ZERO) > 0
            return HomeHeroFooterState(
                expectedBalance = if (showExpected) expectedWithCredits else null,
                openCreditsTotal = if (openCreditsTotal.compareTo(BigDecimal.ZERO) > 0) openCreditsTotal else null,
            )
        }
    }
}

/** Home (§4.1 + S-80 §6.3): hero con sentiero e crediti, carosello conti, fissi del mese, ultimi movimenti, «Da recuperare». */
@Composable
fun HomeScreen(
    data: AppData,
    today: LocalDate,
    zone: ZoneId,
    onToggleHide: () -> Unit,
    onEdit: (TransactionEntity) -> Unit,
    onDelete: (TransactionEntity) -> Unit,
    onSeeAllMovements: () -> Unit,
    onManageAccounts: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenAccountOrder: () -> Unit,
    onOpenTransfer: () -> Unit = {},
    onToggleDone: (TransactionEntity) -> Unit = {},
    onPostpone: (TransactionEntity) -> Unit = {},
    onToggleOpenCreditsExpanded: (Boolean) -> Unit = {},
    onOpenSplit: (UUID) -> Unit = {},
    onOpenReimbursements: () -> Unit = {},
    onOpenSplitPeople: () -> Unit = {},
    onMarkForReimbursement: (TransactionEntity) -> Unit = {},
    onAddFirstExpense: () -> Unit = {},
    onStartDemoTour: () -> Unit = {},
    onOpenQuickAddGuide: () -> Unit = {},
    onOpenWalletGuide: () -> Unit = {},
    onAddAccountFromGettingStarted: () -> Unit = {},
    onAddPlannedFromGettingStarted: () -> Unit = {},
    isPaywallOpen: Boolean = false,
    isModalSheetOpen: Boolean = false,
    topBanner: (@Composable () -> Unit)? = null,
) {
    val c = Bt.colors
    val ledger = data.ledger
    val hidden = data.prefs.hideBalance
    val currency = data.prefs.currencyCode
    val res = LocalContext.current.resources
    val locale = Locale.getDefault()
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val month = YearMonth.from(today)

    val splitIndex = data.splitIndex
    val rowLookup = remember(ledger.splits, ledger.splitPayments, ledger.transactions) {
        val txIds = ledger.transactions.mapNotNull { runCatching { UUID.fromString(it.id) }.getOrNull() }.toSet()
        SplitDeletion.RowLookup(
            splits = ledger.splits.mapNotNull { it.toSnapshot() },
            payments = ledger.splitPayments.mapNotNull { it.toSnapshot() },
            transactionIds = txIds,
        )
    }

    val projection = remember(
        ledger.accounts, ledger.transactions, ledger.splits, ledger.splitPayments, today, zone, splitIndex, data.prefs.splitsIncludeInForecast,
    ) {
        HomeProjection.make(
            ledger.accountData,
            ledger.transactionData,
            today,
            zone,
            splitIndex,
            data.prefs.splitsIncludeInForecast,
        )
    }
    val (total, trail, plannedByAccount) = projection.let { Triple(it.total, it.trail, it.plannedByAccount) }

    val balances = remember(ledger.accounts, ledger.transactions) {
        val txs = ledger.transactionData
        Balance.included(ledger.accountData).associate { it.id to Balance.current(it, txs) }
    }
    val topAccounts = remember(ledger.accounts, balances, data.prefs.homeAccountOrderedShown, data.prefs.homeAccountSortMode) {
        val included = ledger.accounts.filter { it.id in balances }
        val mode = com.bucktrail.android.domain.HomeAccountSortMode.fromRaw(data.prefs.homeAccountSortMode)
        com.bucktrail.android.domain.AccountOrdering.orderHome(
            accounts = included,
            savedIds = data.prefs.homeAccountIds,
            mode = mode,
            id = { it.id },
            name = { it.name },
            balance = { balances[it.id] ?: BigDecimal.ZERO },
        )
    }
    // Avvisi del sentiero: giorni in cui i pianificati portano un conto o il totale sotto zero (funzione pura, non cambia niente).
    val risks = remember(ledger.accounts, ledger.transactions, balances, today, zone) {
        val included = ledger.accounts.filter { it.id in balances }
        val ids = included.map { it.id }.toSet()
        com.bucktrail.android.domain.TrailRisk.find(
            accounts = included.map { com.bucktrail.android.domain.TrailRisk.Account(it.id, it.name, balances[it.id] ?: BigDecimal.ZERO) },
            planned = ledger.transactionData.filter { !it.isDone && it.accountId in ids }.map {
                com.bucktrail.android.domain.TrailRisk.Planned(
                    it.accountId!!, java.time.Instant.ofEpochMilli(it.date.toEpochMilli()).atZone(zone).toLocalDate(), it.signedAmount,
                )
            },
            today = today,
        )
    }
    val fixed = remember(ledger.transactions, ledger.splits, ledger.splitPayments, today, zone, splitIndex) {
        val totals = com.bucktrail.android.domain.Statistics.fixedTotals(ledger.transactionData, month, zone, splitIndex)
        totals.expenses to totals.income
    }
    // Ultimi movimenti: solo fino a oggi compreso; un movimento futuro compare dalla mezzanotte del suo giorno.
    val latest = remember(ledger.transactions, today, zone) {
        val endOfToday = today.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        ledger.transactions
            .filter { !it.isFixed && !it.isTransfer && it.recurringFrequency.isEmpty() && it.templateId.isEmpty() }
            .filter { it.date < endOfToday }
            .sortedForDisplay(zone)
            .take(4)
    }
    val overdueDelay = com.bucktrail.android.ui.OverdueConfirmDelay.fromRaw(data.prefs.overdueConfirmDelay)
    val overdue = remember(ledger.transactions, ledger.accounts, today, zone, overdueDelay) {
        val archivedIds = ledger.accounts.filter { it.isArchived }.map { it.id }.toSet()
        OverduePlannedMovements.list(ledger.transactions, today, zone, archivedIds, overdueDelay)
    }
    val openCreditPairs = remember(splitIndex, ledger.transactions) {
        if (splitIndex.resultsBySplitId.isEmpty()) emptyList()
        else {
            val txById = ledger.transactions.mapNotNull { tx ->
                runCatching { UUID.fromString(tx.id) }.getOrNull()?.let { it to tx }
            }.toMap()
            splitIndex.resultsBySplitId.values
                .filter { it.isValid && it.status == SplitStatus.OPEN && it.openCredit.signum() > 0 }
                .mapNotNull { result -> txById[result.expenseTransactionId]?.let { result to it } }
                .sortedWith(
                    Comparator { lhs, rhs ->
                        val cmpDate = rhs.second.date.compareTo(lhs.second.date)
                        if (cmpDate != 0) return@Comparator cmpDate
                        val cmpCreated = rhs.second.createdAt.compareTo(lhs.second.createdAt)
                        if (cmpCreated != 0) return@Comparator cmpCreated
                        lhs.first.splitId.toString().compareTo(rhs.first.splitId.toString())
                    },
                )
        }
    }
    val openCreditItems = remember(openCreditPairs, zone) {
        openCreditPairs.take(5).map { (result, tx) ->
            HomeOpenCreditItem(
                splitId = result.splitId,
                expenseName = tx.name,
                expenseDate = tx.localDate(zone),
                categoryName = tx.category,
                categorySymbol = OverduePlannedMovements.resolvedCategoryIcon(tx),
                remaining = result.openCredit,
                totalOwed = result.totalOwed,
                totalReceived = result.totalReceived,
                pendingPeopleSummary = pendingPeopleLabel(result, res),
            )
        }
    }
    val openCreditsTotal = remember(openCreditPairs) {
        openCreditPairs.fold(BigDecimal.ZERO) { acc, (resItem, _) -> acc.add(resItem.openCredit) }
    }

    val ruleIds = remember(ledger.rules) { ledger.rules.map { it.id.lowercase() }.toSet() }
    var collapsed by rememberSaveable { mutableStateOf(false) }
    val accountOrderDescription = stringResource(R.string.conti_in_home)
    val hiddenText = Fmt.HIDDEN_HOME
    val scrollState = rememberScrollState()
    val guideController = LocalGuideController.current

    com.bucktrail.android.ui.guide.GuideAutoScrollEffect(
        scrollState = scrollState,
        host = com.bucktrail.android.ui.guide.GuideTourHost.ROOT,
        topAnchors = setOf(
            GuideAnchorId.HOME_HERO_CARD,
            GuideAnchorId.HOME_EYE_BUTTON,
            GuideAnchorId.HOME_SETTINGS_BUTTON,
        ),
    )

    val gettingStartedProgress = remember(
        guideController?.completedChapters,
        guideController?.hasTriedWhatIf,
        guideController?.gettingStartedOverrides,
        ledger.accounts,
        ledger.transactions,
    ) {
        val auto = GuideGettingStartedProgress(
            didCompleteBasicsTour = guideController?.completedChapters?.contains(com.bucktrail.android.ui.guide.GuideChapterId.BASICS) == true,
            hasAccount = ledger.accounts.any { !it.isArchived },
            hasExpense = ledger.transactions.any { it.type == com.bucktrail.android.domain.Amounts.TYPE_EXPENSE && !it.isTransfer },
            hasPlannedOrFixed = ledger.transactions.any { !it.isDone || it.isFixed || it.recurringFrequency.isNotEmpty() || it.templateId.isNotEmpty() },
            hasTriedWhatIf = guideController?.hasTriedWhatIf == true,
        )
        guideController?.applyOverrides(auto) ?: auto
    }

    Column(
        Modifier
            .verticalScroll(scrollState, enabled = !(LocalGuideController.current?.locksUnderlyingScroll ?: false))
            .padding(bottom = (Dim.listBottomPadding + Dim.tabBarReserved).dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        // Intestazione: data + wordmark, aiuto, occhio, impostazioni
        Row(
            Modifier.cascadeIn(0).fillMaxWidth().statusBarsPadding().padding(horizontal = Dim.screenMargin.dp).padding(top = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(Modifier.weight(1f)) {
                Text(Fmt.headerDate(today, locale).replaceFirstChar { it.titlecase(locale) }, style = Typo.secondary, color = c.smoke, maxLines = 1)
                FitText(stringResource(R.string.app_name), Typo.wordmark, c.ink, minScale = 0.6f)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                com.bucktrail.android.ui.guide.GuideHelpButton(com.bucktrail.android.ui.guide.GuideMapId.HOME_TOP, "btn_homeMapHelp")
                RoundIconButton(
                    SfIcons.forName(if (hidden) "eye.slash" else "eye"),
                    stringResource(if (hidden) R.string.mostra_importi else R.string.oscura_importi), onToggleHide,
                    Modifier.guideAnchor(GuideAnchorId.HOME_EYE_BUTTON, cornerRadiusDp = 16f, paddingDp = 5f),
                )
                com.bucktrail.android.ui.components.PlainIconButton(
                    "gearshape", stringResource(R.string.impostazioni), onOpenSettings,
                    Modifier.guideAnchor(GuideAnchorId.HOME_SETTINGS_BUTTON, cornerRadiusDp = 16f, paddingDp = 5f).testTag("btn_openSettings"),
                )
            }
        }

        topBanner?.invoke()

        // Tip T02 (vicino a ±): 3ª apertura con ≥5 movimenti
        GuideInlineTipSlot(
            id = GuideTipId.T02_WHAT_IF,
            condition = (guideController?.tips?.homeOpenCount ?: 0) >= 3 && ledger.transactions.size >= 5,
            isDemoMode = ledger.demo,
            isPaywallOpen = isPaywallOpen,
            isModalSheetOpen = isModalSheetOpen,
            modifier = Modifier.padding(horizontal = Dim.cardMargin.dp),
        )

        // Hero
        HeroCard(
            Modifier
                .cascadeIn(1)
                .fillMaxWidth()
                .padding(horizontal = Dim.cardMargin.dp)
                .guideAnchor(GuideAnchorId.HOME_HERO_CARD, cornerRadiusDp = 26f, paddingDp = 6f),
            radius = 26.dp,
            padding = 20.dp,
        ) {
            Column {
                Text(stringResource(R.string.saldo_attuale), style = Typo.secondary, color = c.heroSecondary)
                Spacer(Modifier.height(2.dp))
                val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
                val hide = androidx.compose.runtime.rememberUpdatedState(onToggleHide)
                // Tieni premuto il saldo: nasconde o mostra gli importi.
                Box(Modifier.pointerInput(Unit) {
                    detectTapGestures(onLongPress = {
                        haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                        hide.value()
                    })
                }) {
                    FitText(com.bucktrail.android.ui.components.rollingMoney(total) { money(it, currency, hidden, hiddenText) }, Typo.heroAmount, c.heroText, Modifier.testTag("home_actualBalance"))
                }
                val footer = HomeHeroFooterState.make(
                    plannedDelta = trail.plannedDelta,
                    expectedWithCredits = projection.expectedWithCredits,
                    appliedCredits = projection.appliedCredits,
                    openCreditsTotal = openCreditsTotal,
                )
                // Senza nulla da prevedere la card resta compatta (solo saldo); con il primo elemento il sentiero compare e la card si allarga.
                AnimatedVisibility(visible = footer.showsTrail(projection.hasFixedExpenses), enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
                    Column {
                        Spacer(Modifier.height(10.dp))
                        Box(Modifier.guideAnchor(GuideAnchorId.HOME_TRAIL_CHART, cornerRadiusDp = 12f, paddingDp = 4f)) {
                            TrailView(
                                trail,
                                firstLabel = "1 ${Fmt.shortMonth(month, locale).lowercase(locale)}",
                                todayLabel = stringResource(R.string.oggi),
                                lastLabel = "${trail.daysInMonth} ${Fmt.shortMonth(month, locale).lowercase(locale)}",
                                dayLabel = { d -> "$d ${Fmt.shortMonth(month, locale).lowercase(locale)}" },
                                moneyText = { v -> money(v, currency, hidden, hiddenText) },
                                riskLinesByDay = risks.associate { it.day to riskLines(it, today, locale) { v -> money(v, currency, hidden, hiddenText) } },
                            )
                        }
                        risks.firstOrNull()?.let { risk ->
                            Spacer(Modifier.height(8.dp))
                            TrailRiskNote(risk, today, locale, currency, hidden, hiddenText, onOpenTransfer)
                        }
                    }
                }
                if (footer.hasFooter) {
                    Spacer(Modifier.height(10.dp))
                    Box(Modifier.fillMaxWidth().height(1.dp).background(c.heroDivider))
                    Spacer(Modifier.height(10.dp))
                    val expectedValue = footer.expectedBalance
                    val creditsValue = footer.openCreditsTotal
                    val leadingBlock: @Composable (Modifier) -> Unit = { m ->
                        if (expectedValue != null) {
                            Column(m) {
                                Text(stringResource(R.string.saldo_atteso_a_fine_mese), style = Typo.caption, color = c.heroSecondary)
                                FitText(
                                    money(expectedValue, currency, hidden, hiddenText),
                                    Typo.sectionTitle,
                                    c.heroPlanned,
                                    Modifier.testTag("home_expectedBalance"),
                                    minScale = 0.6f,
                                )
                            }
                        }
                    }
                    val creditsPill: @Composable (Modifier) -> Unit = { modifier ->
                        if (creditsValue != null) {
                            val amount = money(creditsValue, currency, hidden, hiddenText)
                            Row(
                                modifier
                                    .guideAnchor(GuideAnchorId.HOME_HERO_CREDITS_BADGE, cornerRadiusDp = 16f, paddingDp = 4f)
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(c.heroPlanned.copy(alpha = 0.12f))
                                    .dashedBorder(c.heroPlanned.copy(alpha = 0.65f), 16.dp, 4.dp, 3.dp)
                                    .clickable(role = Role.Button, onClick = onOpenReimbursements)
                                    .padding(horizontal = 14.dp, vertical = 8.dp)
                                    .testTag("home_openCredits"),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Icon(SfIcons.forName("person.2.fill"), null, tint = c.heroPlanned, modifier = Modifier.size(16.dp))
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    FitText(stringResource(R.string.split_to_recover), Typo.caption, c.heroPlanned, minScale = 0.75f)
                                    FitText(if (hidden) amount else "+$amount", Typo.sectionTitle, c.heroPlanned, minScale = 0.65f)
                                }
                            }
                        }
                    }

                    when {
                        expectedValue != null && creditsValue != null && largeFont -> {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                leadingBlock(Modifier.fillMaxWidth())
                                creditsPill(Modifier)
                            }
                        }
                        expectedValue != null && creditsValue != null -> {
                            Row(
                                Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                leadingBlock(Modifier.weight(1f))
                                creditsPill(Modifier.weight(1f, fill = false))
                            }
                        }
                        expectedValue != null -> {
                            leadingBlock(Modifier.fillMaxWidth())
                        }
                        else -> {
                            creditsPill(Modifier)
                        }
                    }
                }
            }
        }

        // Tip T01 (Sentiero): dopo il primo movimento
        GuideInlineTipSlot(
            id = GuideTipId.T01_SENTIERO,
            condition = ledger.transactions.isNotEmpty(),
            isDemoMode = ledger.demo,
            isPaywallOpen = isPaywallOpen,
            isModalSheetOpen = isModalSheetOpen,
            modifier = Modifier.padding(horizontal = Dim.cardMargin.dp),
        )

        // Conti
        if (topAccounts.isNotEmpty()) Column(Modifier.cascadeIn(2), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = Dim.screenMargin.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                Text(stringResource(R.string.conti), style = Typo.sectionTitle, color = c.ink)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.size(48.dp).guideAnchor(GuideAnchorId.HOME_ACCOUNT_ORDER_BUTTON, cornerRadiusDp = 12f, paddingDp = 4f).clickable(role = Role.Button, onClick = onOpenAccountOrder).testTag("btn_homeAccountOrder").semantics { contentDescription = accountOrderDescription }, contentAlignment = Alignment.Center) {
                        Icon(SfIcons.forName("slider.horizontal.3"), null, tint = c.smoke, modifier = Modifier.size(20.dp))
                    }
                    Box(Modifier.heightIn(min = 44.dp).clickable(role = Role.Button, onClick = onManageAccounts), contentAlignment = Alignment.Center) {
                        Text(stringResource(R.string.gestisci), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.accent)
                    }
                }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Dim.cardMargin.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                topAccounts.forEach { account ->
                    val type = AccountType.from(account.type)
                    val delta = plannedByAccount[account.id] ?: BigDecimal.ZERO
                    val balance = balances.getValue(account.id)
                    Column(
                        Modifier.width((148 * LocalDensity.current.fontScale.coerceIn(1f, 1.6f)).dp).clip(RoundedCornerShape(18.dp)).background(c.surface).padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Box(Modifier.size(10.dp).clip(RoundedCornerShape(3.dp)).background(accountDotColor(type)))
                            Text(account.name, style = Typo.secondary, color = c.smoke, maxLines = 1)
                        }
                        FitText(money(balance, currency, hidden, hiddenText), Typo.rowAmount, c.ink, minScale = 0.5f)
                        if (delta.abs() > EPS) FitText("→ " + money(balance + delta, currency, hidden, hiddenText), Typo.caption, c.plannedText, minScale = 0.5f)
                        else FitText(stringResource(R.string.nessun_movimento_0ef874), Typo.caption, c.smoke, minScale = 0.5f)
                    }
                }
            }
        }

        // Fissi del mese
        if (data.prefs.showFixedExpensesTotal || data.prefs.showFixedIncomeTotal) Column(
            Modifier.cascadeIn(3).padding(horizontal = Dim.screenMargin.dp).guideAnchor(GuideAnchorId.HOME_FIXED_SECTION, cornerRadiusDp = 16f, paddingDp = 6f),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(stringResource(R.string.fissi_del_mese), style = Typo.sectionTitle, color = c.ink)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (data.prefs.showFixedExpensesTotal) FixedTotalTile(stringResource(R.string.spese_fisse), money(fixed.first, currency, hidden), c.negative.takeUnless { hidden } ?: c.ink, Modifier.weight(1f))
                if (data.prefs.showFixedIncomeTotal) FixedTotalTile(stringResource(R.string.entrate_fisse), money(fixed.second, currency, hidden), c.positive.takeUnless { hidden } ?: c.ink, Modifier.weight(1f))
            }
        }

        // Tip T11 (Registrare veloce: widget/tile Android): dopo 10 movimenti a mano
        GuideInlineTipSlot(
            id = GuideTipId.T11_QUICK_ADD,
            condition = (guideController?.tips?.manualMovementsCount ?: 0) >= 10,
            isDemoMode = ledger.demo,
            isPaywallOpen = isPaywallOpen,
            isModalSheetOpen = isModalSheetOpen,
            modifier = Modifier.padding(horizontal = Dim.cardMargin.dp),
            onCta = onOpenQuickAddGuide,
        )

        // Da confermare (S-73f)
        if (overdue.isNotEmpty()) {
            GuideInlineTipSlot(
                id = GuideTipId.T03_OVERDUE,
                condition = true,
                isDemoMode = ledger.demo,
                isPaywallOpen = isPaywallOpen,
                isModalSheetOpen = isModalSheetOpen,
                modifier = Modifier.padding(horizontal = Dim.cardMargin.dp),
            )
            Box(
                Modifier
                    .padding(horizontal = Dim.cardMargin.dp)
                    .guideAnchor(GuideAnchorId.HOME_OVERDUE_SECTION, cornerRadiusDp = 20f, paddingDp = 6f, lockHorizontal = true),
            ) {
                com.bucktrail.android.ui.OverduePlannedSection(
                    items = overdue,
                    currency = currency,
                    hidden = hidden,
                    today = today,
                    zone = zone,
                    res = res,
                    ruleIds = ruleIds,
                    compactHeader = false,
                    onSeeAll = onSeeAllMovements,
                    onEdit = onEdit,
                    onConfirm = onToggleDone,
                    onDelete = onDelete,
                    onPostpone = onPostpone,
                )
            }
        }

        // Ultimi movimenti
        Column(Modifier.cascadeIn(5).padding(horizontal = Dim.cardMargin.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val title = stringResource(R.string.ultimi_movimenti)
            val actions: @Composable () -> Unit = {
                Box(
                    Modifier.size(48.dp)
                        .clickable(role = Role.Button) { collapsed = !collapsed }
                        .semantics { contentDescription = title },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(SfIcons.forName(if (collapsed) "chevron.down" else "chevron.up"), null, tint = c.smoke, modifier = Modifier.size(16.dp))
                }
                Box(Modifier.heightIn(min = 44.dp).clickable(role = Role.Button, onClick = onSeeAllMovements), contentAlignment = Alignment.Center) {
                    Text(stringResource(R.string.vedi_tutti), style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.accent)
                }
            }
            if (largeFont) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 4.dp).guideAnchor(GuideAnchorId.HOME_RECENT_HEADER, cornerRadiusDp = 12f, paddingDp = 4f)) {
                    Text(title, style = Typo.sectionTitle, color = c.ink)
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) { actions() }
                }
            } else {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp).guideAnchor(GuideAnchorId.HOME_RECENT_HEADER, cornerRadiusDp = 12f, paddingDp = 4f), verticalAlignment = Alignment.CenterVertically) {
                    Text(title, style = Typo.sectionTitle, color = c.ink)
                    Spacer(Modifier.weight(1f))
                    actions()
                }
            }
            if (!collapsed) {
                if (latest.isEmpty()) GuideEmptyStateView(
                    title = stringResource(R.string.guide_empty_home_title),
                    bodyText = stringResource(R.string.guide_empty_home_body),
                    primaryTitle = stringResource(R.string.guide_empty_add_cta),
                    onPrimaryClick = onAddFirstExpense,
                    secondaryTitle = stringResource(R.string.store_try_demo_cta),
                    onSecondaryClick = onStartDemoTour,
                    primaryTag = "guide_empty_home_add",
                    secondaryTag = "guide_empty_home_demo",
                )
                else Column(Modifier.clip(RoundedCornerShape(20.dp)).background(c.surface)) {
                    latest.forEachIndexed { i, t ->
                        androidx.compose.runtime.key(t.id) {
                            if (i > 0) ThinDivider(Modifier.padding(start = 64.dp), c.fog)
                            TransactionRow(
                                t = t,
                                accounts = ledger.accounts,
                                currency = currency,
                                hidden = hidden,
                                today = today,
                                zone = zone,
                                res = res,
                                homeMeta = true,
                                onEdit = onEdit,
                                onDelete = onDelete,
                                splitIndex = splitIndex,
                                rowLookup = rowLookup,
                                onOpenSplit = onOpenSplit,
                                onMarkForReimbursement = onMarkForReimbursement,
                            )
                        }
                    }
                }
            }
        }

        // Tip T12 (Wallet, S-93a): dopo 15 movimenti a mano
        GuideInlineTipSlot(
            id = GuideTipId.T12_WALLET,
            condition = (guideController?.tips?.manualMovementsCount ?: 0) >= 15,
            isDemoMode = ledger.demo,
            isPaywallOpen = isPaywallOpen,
            isModalSheetOpen = isModalSheetOpen,
            modifier = Modifier.padding(horizontal = Dim.cardMargin.dp),
            onCta = onOpenWalletGuide,
        )

        // Da recuperare (S-80 §6.3, mockup 05–06)
        if (openCreditItems.isNotEmpty()) {
            HomeOpenCreditsCard(
                items = openCreditItems,
                totalCount = openCreditPairs.size,
                totalRemaining = openCreditsTotal,
                currencyCode = currency,
                hideBalance = hidden,
                today = today,
                expanded = data.prefs.homeOpenCreditsExpanded,
                onToggleExpanded = { onToggleOpenCreditsExpanded(!data.prefs.homeOpenCreditsExpanded) },
                onSelectSplit = onOpenSplit,
                onSeeAll = onOpenReimbursements,
                onShowPeople = onOpenSplitPeople,
                anchorModifier = Modifier.guideAnchor(GuideAnchorId.HOME_OPEN_CREDITS_CARD, cornerRadiusDp = 20f, paddingDp = 2f),
            )
        }

        Spacer(Modifier.height(54.dp))
    }
}

private fun pendingPeopleLabel(result: SplitResult, res: android.content.res.Resources): String {
    val pending = result.participants.filter { it.remaining.signum() > 0 }
    if (pending.isEmpty()) return ""
    val names = pending.map { p ->
        SplitDeletion.participantDisplayName(p.name, p.order) { res.getString(R.string.split_person_placeholder, it) }
    }
    return when (names.size) {
        1 -> if (result.participants.size > 1) res.getString(R.string.split_person_to_settle, names[0]) else names[0]
        2 -> "${names[0]}, ${names[1]}"
        else -> "${names[0]}, ${names[1]} +${names.size - 2}"
    }
}

@Composable
private fun accountDotColor(type: AccountType): Color {
    val c = Bt.colors
    return when (type) {
        AccountType.Checking -> c.accent
        AccountType.Savings -> c.transfer
        AccountType.Card -> c.planned
        AccountType.Cash -> c.smoke
        AccountType.Investment -> c.ink
    }
}

@Composable
fun FixedTotalTile(label: String, amount: String, color: Color, modifier: Modifier = Modifier) {
    val c = Bt.colors
    Column(modifier.clip(RoundedCornerShape(12.dp)).background(c.fog.copy(alpha = 0.5f)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, style = Typo.caption, color = c.smoke, maxLines = 1)
        FitText(amount, Typo.rowAmount.copy(fontSize = androidx.compose.ui.unit.TextUnit(20f, androidx.compose.ui.unit.TextUnitType.Sp)), color, minScale = 0.7f)
    }
}


/** Avviso sotto il sentiero: primo giorno a rischio, con la proposta di trasferimento se c'è chi può prestare. */
@Composable
private fun TrailRiskNote(
    risk: com.bucktrail.android.domain.TrailRisk, today: LocalDate, locale: java.util.Locale,
    currency: String, hidden: Boolean, hiddenText: String, onOpenTransfer: () -> Unit,
) {
    val c = Bt.colors
    fun fmt(v: BigDecimal) = money(v, currency, hidden, hiddenText)
    val date = remember(risk.day, today, locale) {
        today.withDayOfMonth(risk.day.coerceAtMost(today.lengthOfMonth())).format(java.time.format.DateTimeFormatter.ofPattern("d MMMM", locale))
    }
    val lines = riskLines(risk, today, locale, ::fmt)
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(c.danger.copy(alpha = 0.14f))
            .then(if (risk.move != null) Modifier.clickable(role = Role.Button, onClick = onOpenTransfer) else Modifier)
            .padding(horizontal = 12.dp, vertical = 8.dp).testTag("home_trailRisk"),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(date, style = Typo.caption.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.danger)
        lines.forEach { Text(it, style = Typo.caption, color = c.heroText) }
    }
}

/** Righe di testo di un avviso del sentiero (stesse della nuvoletta iOS). */
@Composable
internal fun riskLines(
    risk: com.bucktrail.android.domain.TrailRisk, today: LocalDate, locale: java.util.Locale, fmt: (BigDecimal) -> String,
): List<String> = buildList {
    risk.total?.let { total ->
        add(stringResource(R.string.trail_risk_short, fmt(total.negate())))
        risk.recoveryDay?.let { rd ->
            val back = today.withDayOfMonth(rd.coerceAtMost(today.lengthOfMonth())).format(java.time.format.DateTimeFormatter.ofPattern("d MMMM", locale))
            add(stringResource(R.string.trail_risk_back, back))
        }
    } ?: risk.account?.let { account ->
        add(stringResource(R.string.trail_risk_drops, account.name, fmt(account.balance)))
        risk.move?.let { move ->
            add(
                if (move.amount > account.balance.negate()) stringResource(R.string.trail_risk_move_month, fmt(move.amount), move.fromName)
                else stringResource(R.string.trail_risk_move, fmt(move.amount), move.fromName),
            )
        }
    }
}
