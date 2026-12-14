import SwiftUI
import SwiftData

// MARK: - PianificaView
//
// Tab unificato "Pianifica" che combina Budget e Obiettivi in un unico
// NavigationStack con switcher orizzontale. Liberando uno slot nel TabView
// si ottengono esattamente 5 tab visibili: Home · Movimenti · Statistiche
// · Pianifica · Conti — nessun tab finisce nel menu "Altro".

struct PianificaView: View {

    @Query private var budgets:      [Budget]
    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var transactions: [Transaction]
    @Query private var goals:        [Goal]
    @Query private var splits:       [Split]
    @Query private var splitPayments: [SplitPayment]

    @Environment(\.modelContext) private var context
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"

    @Binding var showAddBudget: Bool
    @Binding var showAddGoal:   Bool
    /// 0 = Budget  |  1 = Obiettivi — condiviso con ContentView per il FAB
    @Binding var segment:       Int

    @State private var selectedMonth = Date()
    @State private var showSettings  = false
    @State private var showHistory   = false
    @State private var editingGoal: Goal? = nil
    @Namespace private var rowZoom
    @State private var splitIndexCache = SplitIndexCache()
    @State private var budgetSortSpec: SortSpec<BudgetSortKey> = .default
    @State private var goalSortSpec: SortSpec<GoalSortKey> = .default
    @State private var pendingDelete: DeleteConfirmationItem? = nil
    @State private var showAccountBudgetsHero: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hideBalance") private var hideBalance: Bool = false

    // MARK: - Budget computed

    private var currentBudgets: [Budget] {
        let cal = Calendar.current
        let m = cal.component(.month, from: selectedMonth)
        let y = cal.component(.year, from: selectedMonth)
        return budgets.filter { $0.month == m && $0.year == y }
    }

    // !isTransfer: coerente con NotificationManager.checkBudgets — uno spostamento tra i
    // propri conti non deve consumare il budget di spesa di una categoria.
    private var monthOutflows: [Transaction] {
        transactions.filter {
            $0.transactionType == .uscita
            && $0.isDone
            && !$0.isTransfer
            && $0.date.isSameMonth(as: selectedMonth)
        }
    }

    /// Calcola la mappa speso-per-budget in un'unica passata O(B×T) usando `SplitIndex.statsAmount`.
    /// Non chiamare direttamente in body: usare `let map = spentMap(splitIndex:)` per evitare
    /// computazioni ripetute all'interno dello stesso render cycle.
    private func spentMap(splitIndex: SplitIndex) -> [PersistentIdentifier: Decimal] {
        let outflows = monthOutflows
        return Dictionary(uniqueKeysWithValues: currentBudgets.map { budget in
            (budget.id, SplitConsumers.budgetSpent(for: budget, outflows: outflows, splitIndex: splitIndex))
        })
    }

    // MARK: - Goals computed

    private var overallGoalProgress: Double {
        guard !goals.isEmpty else { return 0 }
        let total   = goals.reduce(Decimal(0)) { $0 + $1.targetAmount }
        let current = goals.reduce(Decimal(0)) { $0 + $1.currentAmount }
        guard total > 0 else { return 0 }
        return min((current / total).asDouble, 1.0)
    }

    // MARK: - Body

    var body: some View {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {

                    ViewThatFits(in: .horizontal) {
                        HStack {
                            screenTitle.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: DS.Space.s)
                            headerActions
                        }
                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            screenTitle
                            HStack {
                                Spacer()
                                headerActions
                            }
                        }
                    }
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, DS.Layout.margin)
                    .id(GuideAnchorID.planningSegmentPicker)
                    HStack(spacing: 4) {
                        segButton("Budget", tag: 0)
                        segButton("Obiettivi", tag: 1)
                    }
                    .padding(4).background(DS.fog, in: RoundedRectangle(cornerRadius: 14))
                    .guideAnchor(.planningSegmentPicker, cornerRadius: 14, padding: 4)
                    .padding(.horizontal, 16).padding(.top, 8)

                    if segment == 0 {
                        budgetContent(splitIndex: splitIndex)
                    } else {
                        goalsContent
                    }

                    Spacer(minLength: 100)
                }
            }
            // Riserva la fascia del FAB dentro il contenuto: la lista scorre sotto la barra
            // senza essere tagliata (un padding sullo ScrollView lascia una striscia vuota).
            .contentMargins(.bottom, DS.Space.xxl + DS.Space.xl + DS.Space.l, for: .scrollContent)
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
                guard let target = GuideStore.shared.requestedScrollAnchor else { return }
                switch target {
                case .planningSegmentPicker:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.planningSegmentPicker, anchor: .top)
                    }
                case .planningFirstBudgetCard:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.planningFirstBudgetCard, anchor: .center)
                    }
                default:
                    break
                }
            }
            }
            .trailRefresh { await SyncService.shared.manualRefresh(context: context) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddBudget) { AddBudgetView(month: selectedMonth).growsFromPlus() }
            .sheet(isPresented: $showAddGoal)   { AddGoalView().growsFromPlus() }
            .sheet(item: $editingGoal) { goal in
                AddGoalView(editing: goal)
                    .navigationTransition(.zoom(sourceID: goal.id, in: rowZoom))
            }
            .onChange(of: ShortcutRouter.shared.pending, initial: true) { _, _ in
                if ShortcutRouter.shared.take([.budgetHistory]) != nil { showHistory = true }
            }
            .sheet(isPresented: $showHistory)   {
                BudgetHistorySheet(budgets: budgets, transactions: transactions, splitIndex: splitIndex)
            }
            .themedNavBar()
            .sheet(isPresented: $showSettings) { SettingsView() }
            .deleteConfirmationAlert($pendingDelete)
        }
    }

    private var screenTitle: some View {
        Text("Pianifica").font(DS.Typo.screenTitle).tracking(DS.Typo.screenTitleTracking)
    }

    private var headerActions: some View {
        HStack(spacing: DS.Space.s) {
            GuideHelpButton(map: .planning, identifier: "btn_planningMapHelp")
            if segment == 0 {
                SortMenuButton(spec: $budgetSortSpec, accessibilityId: "btn_budgetSort", iconOnly: true)
                    .guideAnchor(.planningSortButton, cornerRadius: 12, padding: 4)
            } else {
                SortMenuButton(spec: $goalSortSpec, accessibilityId: "btn_goalSort", iconOnly: true)
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Impostazioni")
            .accessibilityIdentifier("btn_openSettings")
        }
    }

    // MARK: - Segment button

    @ViewBuilder
    private func segButton(_ title: LocalizedStringKey, tag: Int) -> some View {
        Button {
            // Il contenuto cambia di colpo (animato, le due liste si sovrapponevano): sfuma solo il pulsante.
            segment = tag
        } label: {
            Text(title).font(DS.Typo.rowName)
                .foregroundStyle(segment == tag ? DS.ink : DS.smoke)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(segment == tag ? DS.surface : DS.fog, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: segment)
        .accessibilityIdentifier(tag == 0 ? "planning_budget" : "planning_goals")
        .accessibilityAddTraits(segment == tag ? [.isSelected] : [])
    }

    // MARK: - Budget content

    @ViewBuilder
    private func budgetContent(splitIndex: SplitIndex) -> some View {
        // spentMap viene calcolato UNA SOLA VOLTA per render cycle.
        // Senza questo let, ogni accesso a overallBudgetPct e ogni riga del ForEach
        // ricalcolerebbe indipendentemente la mappa O(B×T), per un totale di N+2 passate.
        let map = spentMap(splitIndex: splitIndex)
        let summary = BudgetHeroSummary.compute(budgets: currentBudgets, spentByBudgetId: map)
        MonthBar(month: $selectedMonth).frame(minHeight: 44)
            .padding(.horizontal, 20).padding(.top, 8)
        BudgetFlipHeroCard(
            summary: summary,
            daysRemaining: daysRemaining,
            showAccountSide: $showAccountBudgetsHero,
            reduceMotion: reduceMotion
        )
        .guideAnchor(.planningHeroCard, cornerRadius: 24, padding: 4)
        .padding(.horizontal, 16).padding(.top, 4)

        let visibleBudgets = currentBudgets.filter {
            BudgetHeroSummary.isAccountBudget(category: $0.category) == showAccountBudgetsHero
        }
        if visibleBudgets.isEmpty {
            GuideEmptyStateView(
                title: GuideL10n.string("guide_empty_budget_title", fallback: "Metti un tetto a una categoria"),
                bodyText: GuideL10n.string("guide_empty_budget_body", fallback: "Ti avvisiamo prima di sforarlo."),
                primaryTitle: GuideL10n.string("guide_empty_budget_cta", fallback: "Crea budget"),
                primaryAction: { FullAccessGate.run { showAddBudget = true } },
                primaryIdentifier: "budget_empty_cta"
            )
            .padding(.top, DS.Space.xl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("budget_list_empty")
        } else {
            let sortedBudgets = ListSorting.sortBudgets(visibleBudgets, spentMap: map, by: budgetSortSpec)
            VStack(spacing: 8) {
                ForEach(Array(sortedBudgets.enumerated()), id: \.element.id) { idx, budget in
                    PlanningBudgetCard(budget: budget, spentAmount: map[budget.id] ?? 0)
                        .modifier(ConditionalGuideAnchor(enabled: idx == 0, id: .planningFirstBudgetCard, cornerRadius: 18, padding: 5))
                        .id(idx == 0 ? GuideAnchorID.planningFirstBudgetCard : nil)
                        .accessibilityIdentifier("budgetRow_\(budget.id.uuidString)")
                        .popIn(idx, rise: 12, scale: 0.97)
                        .contextMenu {
                            Button(role: .destructive) {
                                FullAccessGate.run {
                                    pendingDelete = .budget(budget, hideBalance: hideBalance) {
                                        context.delete(budget)
                                        context.safeSave()
                                    }
                                }
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                            .accessibilityIdentifier("btn_deleteBudget")
                        }
                }
            }
            .padding(.horizontal, 16).padding(.top, 10)
        }
    }

    // Countdown solo di presentazione: non partecipa ai calcoli del budget.
    private var daysRemaining: String {
        let calendar = Calendar.current
        let end = calendar.dateInterval(of: .month, for: selectedMonth)?.end ?? selectedMonth
        let days = max(0, calendar.dateComponents([.day], from: Date(), to: end).day ?? 0)
        return String.localizedStringWithFormat(NSLocalizedString("Mancano %lld giorni", comment: "Budget days remaining"), Int64(days))
    }

    // MARK: - Goals content

    @ViewBuilder
    private var goalsContent: some View {
        HStack(spacing: 18) {
            PlanningProgressRing(progress: overallGoalProgress)
            VStack(alignment: .leading, spacing: 4) {
                Text("Progresso complessivo").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                Text(overallGoalProgress, format: .percent.precision(.fractionLength(0)))
                    .font(DS.Typo.screenTitle).foregroundStyle(DS.heroAccent).monospacedDigit()
                Text(goals.reduce(Decimal(0)) { $0 + $1.currentAmount }.currencyFormatted
                     + " / " + goals.reduce(Decimal(0)) { $0 + $1.targetAmount }.currencyFormatted)
                    .font(DS.Typo.secondary).foregroundStyle(DS.heroText).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 16).padding(.top, 12)

        // Lista obiettivi
        if goals.isEmpty {
            GuideEmptyStateView(
                title: GuideL10n.string("guide_empty_goals_title", fallback: "Dai un nome a un obiettivo"),
                bodyText: GuideL10n.string("guide_empty_goals_body", fallback: "Una vacanza, un fondo di sicurezza: segui quanto manca."),
                primaryTitle: GuideL10n.string("guide_empty_goals_cta", fallback: "Crea obiettivo"),
                primaryAction: { FullAccessGate.run { showAddGoal = true } },
                primaryIdentifier: "goals_empty_cta"
            )
            .padding(.top, DS.Space.xl)
        } else {
            let sortedGoals = ListSorting.sortGoals(goals, by: goalSortSpec)
            VStack(spacing: 8) {
                ForEach(Array(sortedGoals.enumerated()), id: \.element.id) { idx, goal in
                    PlanningGoalCard(goal: goal, addProgress: { FullAccessGate.run { editingGoal = goal } })
                        .contentShape(Rectangle())
                        .onTapGesture { FullAccessGate.run { editingGoal = goal } }
                        .matchedTransitionSource(id: goal.id, in: rowZoom)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("goalRow_\(goal.id.uuidString)")
                        .popIn(idx, rise: 12, scale: 0.97)
                        .contextMenu {
                            Button { FullAccessGate.run { editingGoal = goal } } label: {
                                Label("Modifica", systemImage: "pencil")
                            }
                            .accessibilityIdentifier("btn_editGoal")
                            Button(role: .destructive) {
                                FullAccessGate.run {
                                    pendingDelete = .goal(goal, hideBalance: hideBalance) {
                                        context.delete(goal)
                                        context.safeSave()
                                    }
                                }
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                            .accessibilityIdentifier("btn_deleteGoal")
                        }
                }
            }
            .padding(.horizontal, 16).padding(.top, 10)
        }
    }
}

// MARK: - R-11: Hero card flip 180° su asse orizzontale (Budget categorie ↔ Budget conti)

private struct FlipVisibility: ViewModifier, Animatable {
    var angle: Double
    let isBack: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let visible = isBack ? angle >= 90 : angle < 90
        content.opacity(visible ? 1 : 0)
    }
}

private struct BudgetFlipHeroCard: View {
    let summary: BudgetHeroSummary
    let daysRemaining: String
    @Binding var showAccountSide: Bool
    let reduceMotion: Bool

    private var flipAngle: Double { showAccountSide ? 180 : 0 }

    private func toggleSide() {
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.2)) { showAccountSide.toggle() }
        } else {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { showAccountSide.toggle() }
        }
    }

    var body: some View {
        ZStack {
            if reduceMotion {
                if showAccountSide {
                    heroFace(side: .accounts, totals: summary.accounts)
                        .transition(.opacity)
                } else {
                    heroFace(side: .categories, totals: summary.categories)
                        .transition(.opacity)
                }
            } else {
                heroFace(side: .categories, totals: summary.categories)
                    .modifier(FlipVisibility(angle: flipAngle, isBack: false))
                    .rotation3DEffect(.degrees(flipAngle), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                    .accessibilityHidden(showAccountSide)
                    .allowsHitTesting(!showAccountSide)

                heroFace(side: .accounts, totals: summary.accounts)
                    .modifier(FlipVisibility(angle: flipAngle, isBack: true))
                    .rotation3DEffect(.degrees(flipAngle - 180), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                    .accessibilityHidden(!showAccountSide)
                    .allowsHitTesting(showAccountSide)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("budget_heroCard")
    }

    @ViewBuilder
    private func heroFace(side: BudgetHeroSide, totals: BudgetHeroSideTotals) -> some View {
        let isAccounts = side == .accounts
        let titleKey = isAccounts ? "budget_hero_accounts" : "budget_hero_categories"
        let titleFallback = isAccounts ? "Budget conti" : "Budget categorie"
        let titleText = NSLocalizedString(titleKey, value: titleFallback, comment: "Budget hero card side title")
        let hintKey = isAccounts ? "budget_hero_flip_hint_categories" : "budget_hero_flip_hint_accounts"
        let hintFallback = isAccounts ? "Categorie" : "Conti"
        let hintText = NSLocalizedString(hintKey, value: hintFallback, comment: "Budget hero card flip pill label")
        let flipA11yKey = isAccounts ? "budget_hero_flip_to_categories" : "budget_hero_flip_to_accounts"
        let flipA11yFallback = isAccounts ? "Mostra budget categorie" : "Mostra budget conti"
        let flipA11y = NSLocalizedString(flipA11yKey, value: flipA11yFallback, comment: "VoiceOver action to flip budget hero card")
        let emptyKey = isAccounts ? "budget_hero_no_account_budgets" : "budget_hero_no_category_budgets"
        let emptyFallback = isAccounts ? "Nessun budget per conto" : "Nessun budget per categoria"

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(titleText)
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.heroSecondary)
                        .accessibilityIdentifier("budget_heroTitle")
                    Button(action: toggleSide) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.2.circlepath")
                                .scaledFont(size: 11, weight: .semibold)
                            Text(hintText)
                                .font(DS.Typo.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(DS.heroText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(DS.heroText.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 32, alignment: .leading)
                    .accessibilityLabel("\(titleText). \(flipA11y)")
                    .accessibilityIdentifier("btn_budgetHeroFlip")
                }
                Spacer(minLength: 8)
                Text(totals.progress, format: .percent.precision(.fractionLength(0)))
                    .font(DS.Typo.screenTitle)
                    .foregroundStyle(DS.heroPlanned)
                    .monospacedDigit()
                    .accessibilityIdentifier("budget_heroPct")
            }

            if totals.count == 0 {
                Text(NSLocalizedString(emptyKey, value: emptyFallback, comment: "Empty side subtitle"))
                    .font(DS.Typo.rowAmount)
                    .foregroundStyle(DS.heroSecondary)
                    .accessibilityIdentifier("budget_heroAmount")
            } else {
                Text(totals.used.currencyFormatted + " / " + totals.total.currencyFormatted)
                    .font(DS.Typo.rowAmount)
                    .foregroundStyle(DS.heroText)
                    .monospacedDigit()
                    .accessibilityIdentifier("budget_heroAmount")
            }

            ProgressBar(progress: totals.progress, onHero: true)

            ViewThatFits(in: .horizontal) {
                HStack { Text(daysRemaining); Spacer(minLength: 8); Text("Avviso all’80%") }
                VStack(alignment: .leading, spacing: 4) { Text(daysRemaining); Text("Avviso all’80%") }
            }
            .font(DS.Typo.caption)
            .foregroundStyle(DS.heroSecondary)
        }
        .padding(18)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 24))
        .contentShape(RoundedRectangle(cornerRadius: 24))
        .onTapGesture { toggleSide() }
    }
}
