import SwiftUI
import SwiftData

struct ContentView: View {
    @State private var selectedTab          = 0
    @State private var showAdd              = false
    @State private var fabOpen              = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showTransfer         = false
    @Namespace private var fabZoom
    @State private var showAddBudget        = false
    @State private var showAddGoal          = false
    @State private var showAddAccount       = false
    @State private var showSettingsFromPaywall = false
    @State private var showSettingsFromGuide = false
    @State private var addTxPreselectSplitForTour = false
    @State private var isSearchingTransactions = false
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @State private var didApplyLaunchGuideAction = false
    /// Dettaglio credito / «Per persona» aperto nello stack di Home e di Movimenti (S-80j3).
    /// Un flag per scheda: lo scrive solo la vista che possiede lo stack, così cambiando scheda
    /// il dettaglio rimasto aperto e la tab bar restano coerenti.
    @State private var homeSplitDetailPresented      = false
    @State private var movementsSplitDetailPresented = false
    /// Filtro da aprire in Movimenti quando si arriva da Home (S-80 §6.3 «Vedi tutti» → «Da rimborsare»).
    @State private var transactionsFilterRequest: TxFilter? = nil
    /// Segmento attivo dentro PianificaView (0 = Budget, 1 = Obiettivi).
    @State private var planningSegment      = 0
    /// Scheda di cui è aperto il pannello scorciatoie (pressione lunga sull'icona).
    @State private var openPanel: Int?      = nil

    @ViewBuilder
    var body: some View {
        if E2EFeature.isEnabled {
            content.modifier(E2EUnlockPrompt(controller: .shared))
        } else {
            content
        }
    }

    /// La tab bar si nasconde solo se il dettaglio è aperto nella scheda visibile.
    private var isSplitDetailPresented: Bool {
        switch selectedTab {
        case 0:  return homeSplitDetailPresented
        case 1:  return movementsSplitDetailPresented
        default: return false
        }
    }

    private var content: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
            TabView(selection: $selectedTab) {
                DashboardView(
                    showAdd: $showAdd,
                    goToTab: { selectedTab = $0 },
                    isSplitDetailPresented: $homeSplitDetailPresented,
                    openReimbursements: {
                        transactionsFilterRequest = .daRimborsare
                        selectedTab = 1
                    }
                )
                    .hidingNativeTabBar()
                    .tag(0)

                TransactionsView(
                    isSearchActive: $isSearchingTransactions,
                    isSplitDetailPresented: $movementsSplitDetailPresented,
                    requestedFilter: $transactionsFilterRequest,
                    onAdd: { FullAccessGate.run { showAdd = true } }
                )
                    .hidingNativeTabBar()
                    .tag(1)

                StatisticsView()
                    .hidingNativeTabBar()
                    .tag(2)

                PianificaView(
                    showAddBudget: $showAddBudget,
                    showAddGoal:   $showAddGoal,
                    segment:       $planningSegment
                )
                .hidingNativeTabBar()
                .tag(3)

                AccountsView(showAdd: $showAddAccount)
                    .hidingNativeTabBar()
                    .tag(4)
            }
            // S-91r: durante una tappa «prova» lo scorrimento verticale è bloccato ovunque (anche dentro il buco).
            .scrollDisabled(GuideStore.shared.locksUnderlyingScroll)
            // Spazio sotto la TabView: i contenuti (anche le schermate aperte in push)
            // finiscono sopra la barra flottante, quindi righe e swipe restano raggiungibili.
            // Nel dettaglio credito la tab bar è nascosta (mockup 07) → nessuno spazio riservato.
            Color.clear.frame(height: isSplitDetailPresented ? 0 : TabBarMetrics.reservedHeight)
            }
            .background(DS.paper)

            if openPanel != nil {
                // Fuori dal pannello: un tocco lo chiude.
                Color.black.opacity(FabMenuState.panelDim)
                    .ignoresSafeArea()
                    .onTapGesture { closePanel() }
                    .transition(.opacity)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Chiudi"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("shortcutPanelDismiss")
            }

            SavedCheckOverlay()
            // In Statistiche (scheda o pannello) il «+» non c'è e la barra si allunga.
            let fabHidden = (selectedTab == 1 && isSearchingTransactions) || isSplitDetailPresented
                || selectedTab == 2 || openPanel == 2
            if fabOpen {
                // Sfondo che sfuma: toccandolo il menu del «+» si richiude.
                Color.black.opacity(FabMenuState.fabDim)
                    .ignoresSafeArea()
                    .onTapGesture { closeFabMenu() }
                    .transition(.opacity)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Chiudi"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("fabMenuDismiss")
            }
            if selectedTab <= 1 {
                // Le due voci escono a cascata sopra il «+» (che ruota in «×»); sono un elemento a parte,
                // fuori dal bottone, così un tocco su una voce non arriva anche al «+».
                fabOptions
                    .padding(.trailing, TabBarMetrics.margin)
                    .padding(.bottom, TabBarMetrics.bottom + TabBarMetrics.height + 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .opacity(fabHidden ? 0 : 1)
            }
            if !isSplitDetailPresented {
                FloatingTabBar(items: Self.tabItems, selection: $selectedTab, openPanel: $openPanel, showsAdd: !fabHidden) {
                    fabButton
                        .guideAnchor(.fabButton, cornerRadius: TabBarMetrics.addRadius, padding: 5)
                        .opacity(fabHidden ? 0 : 1)
                        .scaleEffect(fabHidden ? 0.7 : 1)
                        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: fabHidden)
                        .allowsHitTesting(!fabHidden)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }

            if let tab = openPanel, let item = Self.tabItems.first(where: { $0.id == tab }) {
                TabShortcutPanel(tab: tab, title: item.title, onSelect: perform, onClose: closePanel)
                    // Largo quanto la barra.
                    .padding(.leading, TabBarMetrics.margin)
                    .padding(.trailing, TabBarMetrics.margin + (fabHidden ? 0 : TabBarMetrics.gap + TabBarMetrics.addSize))
                    .padding(.bottom, TabBarMetrics.bottom + TabBarMetrics.height + 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
            }

            if !GuideStore.shared.isGettingStartedDismissed,
               !demoModeEnabled || GuideFeatures.forcedPrimiPassiInUITesting,
               !GuideStore.shared.isTourActive,
               GuideStore.shared.activeMap == nil,
               openPanel == nil,
               !isSplitDetailPresented {
                GuidePrimiPassiPanel(
                    isDemoMode: demoModeEnabled,
                    onStartTour: {
                        GuideStore.shared.openTourChapterPicker(
                            demoModeEnabled: demoModeEnabled,
                            setDemoMode: { demoModeEnabled = $0 }
                        )
                    },
                    onAddAccount: { selectedTab = 4 },
                    onAddExpense: { FullAccessGate.run { showAdd = true } },
                    onOpenWhatIf: {
                        GuideStore.shared.markTriedWhatIf()
                        selectedTab = 0
                        GuideStore.shared.requestedOpenWhatIf = true
                    }
                )
                .frame(maxHeight: .infinity, alignment: .bottom)
            }

        }
        .environment(\.fabNamespace, fabZoom)
        // Il riquadro della barra arriva fino al bordo dello schermo: spazio uguale sopra e sotto la barra (TabBarMetrics).
        .ignoresSafeArea(.container, edges: .bottom)
        .sheet(isPresented: $showAdd, onDismiss: {
            addTxPreselectSplitForTour = false
            GuideStore.shared.openSheetCount = max(0, GuideStore.shared.openSheetCount - 1)
        }) {
            AddTransactionView(preselectSplitForTour: addTxPreselectSplitForTour)
                .onAppear { GuideStore.shared.openSheetCount += 1 }
                .growsFromPlus()
        }
        .sheet(isPresented: $showTransfer, onDismiss: {
            GuideStore.shared.openSheetCount = max(0, GuideStore.shared.openSheetCount - 1)
        }) {
            AddTransferView()
                .onAppear { GuideStore.shared.openSheetCount += 1 }
                .growsFromPlus()
        }
        .sheet(isPresented: $showSettingsFromPaywall, onDismiss: {
            GuideStore.shared.openSheetCount = max(0, GuideStore.shared.openSheetCount - 1)
        }) {
            SettingsView()
                .onAppear { GuideStore.shared.openSheetCount += 1 }
        }
        .sheet(isPresented: $showSettingsFromGuide, onDismiss: {
            GuideStore.shared.openSheetCount = max(0, GuideStore.shared.openSheetCount - 1)
            GuideStore.shared.requestedOpenSettings = false
            GuideStore.shared.requestedSettingsSubroute = nil
        }) {
            SettingsView(initialSubroute: GuideStore.shared.requestedSettingsSubroute)
                .onAppear { GuideStore.shared.openSheetCount += 1 }
        }
        .onChange(of: selectedTab) { _, newTab in
            // Cambio scheda con una mappa «?» aperta su un'altra scheda: si chiude come «Chiudi» (demo compresa).
            if let map = GuideStore.shared.activeMap, map.host == .root, let mapTab = map.tab, mapTab != newTab {
                GuideStore.shared.closeMap()
            }
        }
        .onChange(of: selectedTab) { _, _ in
            fabOpen = false
            openPanel = nil
        }
        .onChange(of: openPanel) { _, panel in
            if panel != nil { fabOpen = false }
        }
        .onChange(of: fabOpen ? FabMenuState.fabDim : openPanel != nil ? FabMenuState.panelDim : 0) { _, dim in
            FabMenuState.shared.dim = dim
        }
        .onChange(of: GuideStore.shared.requestedTab) { _, newTab in
            guard let newTab else { return }
            selectedTab = newTab
            GuideStore.shared.requestedTab = nil
        }
        .onChange(of: GuideStore.shared.requestedPanelNonce) { _, _ in
            withAnimation(fabSpring) { openPanel = GuideStore.shared.requestedPanel }
        }
        .onChange(of: GuideStore.shared.requestedPlanningSegment) { _, newSeg in
            guard let newSeg else { return }
            planningSegment = newSeg
            GuideStore.shared.requestedPlanningSegment = nil
        }
        .onChange(of: GuideStore.shared.requestedOpenAddTransaction) { _, shouldOpen in
            guard shouldOpen else { return }
            addTxPreselectSplitForTour = GuideStore.shared.requestedAddTxPreselectSplit
            showAdd = true
            GuideStore.shared.requestedOpenAddTransaction = false
        }
        .onChange(of: GuideStore.shared.requestedOpenSettings) { _, shouldOpen in
            guard shouldOpen else { return }
            if !showSettingsFromGuide {
                showSettingsFromGuide = true
            }
        }
        .onChange(of: GuideStore.shared.requestedDismissSheetsToken) { _, _ in
            showAdd = false
            showTransfer = false
            showAddBudget = false
            showAddGoal = false
            showAddAccount = false
            showSettingsFromPaywall = false
            showSettingsFromGuide = false
            openPanel = nil
        }
        .onChange(of: EntitlementStore.shared.presentedPaywallContext != nil) { _, isOpen in
            if isOpen { GuideStore.shared.paywallShownInSession = true }
        }
        .task {
            guard !didApplyLaunchGuideAction else { return }
            didApplyLaunchGuideAction = true
            if let chapter = GuideFeatures.forcedTourChapterInUITesting {
                try? await Task.sleep(for: .milliseconds(350))
                GuideStore.shared.startChapter(chapter, demoModeEnabled: demoModeEnabled, setDemoMode: { demoModeEnabled = $0 })
            } else if let mapID = GuideFeatures.forcedMapInUITesting {
                try? await Task.sleep(for: .milliseconds(350))
                GuideStore.shared.openMap(mapID)
            } else if GuideFeatures.forcedOpenGuidaInUITesting {
                try? await Task.sleep(for: .milliseconds(300))
                GuideStore.shared.requestedSettingsSubroute = .guideHub
                GuideStore.shared.requestedOpenSettings = true
            }
        }
        .sheet(item: Binding(
            get: { EntitlementStore.shared.presentedPaywallContext },
            set: { EntitlementStore.shared.presentedPaywallContext = $0 }
        )) { ctx in
            StorePaywallSheet(context: ctx, onOpenExport: { showSettingsFromPaywall = true })
        }
        .sheet(isPresented: Binding(
            get: { EntitlementStore.shared.justUnlockedReason != nil },
            set: { if !$0 { EntitlementStore.shared.consumeThankYou() } }
        )) {
            if let reason = EntitlementStore.shared.justUnlockedReason {
                StoreThankYouSheet(reason: reason)
                    .presentationDetents([.medium])
                    .presentationCornerRadius(24)
            }
        }
        .onChange(of: EntitlementStore.shared.access) { _, newAccess in
            if newAccess == .expired, !EntitlementStore.shared.hasShownExpiredModal,
               !MoneyTrackerApp.isUITesting {
                EntitlementStore.shared.markExpiredModalShown()
                EntitlementStore.shared.presentedPaywallContext = .expired
            }
        }
    }

    private static let tabItems: [TabBarItem] = [
        .init(id: 0, title: "Home",        symbol: "house", selectedSymbol: "house.fill", identifier: "tab_home"),
        .init(id: 1, title: "Movimenti",   symbol: "list.bullet.rectangle", selectedSymbol: "list.bullet.rectangle.fill", identifier: "tab_movimenti"),
        .init(id: 2, title: "Statistiche", symbol: "chart.bar", selectedSymbol: "chart.bar.fill", identifier: "tab_statistiche"),
        .init(id: 3, title: "Pianifica",   symbol: "flag", selectedSymbol: "flag.fill", identifier: "tab_pianifica"),
        .init(id: 4, title: "Conti",       symbol: "creditcard", selectedSymbol: "creditcard.fill", identifier: "tab_conti"),
    ]

    // MARK: - Scorciatoie

    private func closePanel() {
        withAnimation(fabSpring) { openPanel = nil }
    }

    private func perform(_ shortcut: TabShortcut) {
        closePanel()
        // Tappa «prova» del giro: il foglio lo apre il giro, con i suoi esempi.
        if shortcut == .whatIf, GuideStore.shared.currentStep?.expectedGesture == .tapWhatIf {
            GuideStore.shared.handleInteractiveGesture(.tapWhatIf)
            return
        }
        switch shortcut {
        case .whatIf:
            GuideStore.shared.markTriedWhatIf()
            selectedTab = 0
            ShortcutRouter.shared.pending = shortcut
        case .fixedExpenses, .fixedIncome, .search, .toConfirm, .reimburse:
            selectedTab = 1
            ShortcutRouter.shared.pending = shortcut
        case .budgetHistory:
            selectedTab = 3
            planningSegment = 0
            ShortcutRouter.shared.pending = shortcut
        case .newBudget, .newGoal:
            selectedTab = 3
            planningSegment = shortcut == .newBudget ? 0 : 1
            FullAccessGate.run {
                if shortcut == .newBudget { showAddBudget = true } else { showAddGoal = true }
            }
        case .newAccount:
            selectedTab = 4
            FullAccessGate.run { showAddAccount = true }
        case .transfer:
            selectedTab = 4
            FullAccessGate.run { showTransfer = true }
        }
    }

    private var fabLabel: LocalizedStringKey {
        switch selectedTab {
        case 3:  return planningSegment == 0 ? "Nuovo budget" : "Nuovo obiettivo"
        case 4:  return "Nuovo conto"
        default: return "Nuovo movimento"
        }
    }

    // MARK: - FAB

    @ViewBuilder
    private var fabButton: some View {
        if selectedTab <= 1 {
            Button {
                haptic(.medium)
                withAnimation(fabSpring) { fabOpen.toggle() }
            } label: {
                fabCircle
            }
            .buttonStyle(.plain)
            .fabShadow()
            // Gira tutto il quadrato (sfondo e ombra compresi) di 45°: il «+» diventa «×» e poi torna a posto.
            .rotationEffect(.degrees(fabOpen ? 45 : 0))
            .matchedTransitionSource(id: "fab", in: fabZoom)
            .accessibilityIdentifier("fabButton")
            .accessibilityLabel(fabLabel)
        } else {
            // Anche in Statistiche, dove è invisibile: così esce e rientra insieme alla barra.
            Button {
                haptic(.medium)
                FullAccessGate.run {
                    switch selectedTab {
                    case 3:
                        if planningSegment == 0 { showAddBudget = true }
                        else                    { showAddGoal   = true }
                    case 4: showAddAccount = true
                    default: break
                    }
                }
            } label: {
                fabCircle
            }
            .buttonStyle(.plain)
            .fabShadow()
            .matchedTransitionSource(id: "fab", in: fabZoom)
            .accessibilityIdentifier("fabButton")
            .accessibilityLabel(fabLabel)
        }
    }

    private var fabSpring: Animation? {
        reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.74)
    }

    private func closeFabMenu() {
        withAnimation(fabSpring) { fabOpen = false }
    }

    @ViewBuilder
    private var fabOptions: some View {
        if fabOpen {
            fabOptionsStack
        }
    }

    private var fabOptionsStack: some View {
        VStack(alignment: .trailing, spacing: 10) {
            fabOption(index: 1, title: "Spesa / Entrata", symbol: "plus.circle", identifier: "fabMenu_addTransaction") {
                FullAccessGate.run { showAdd = true }
            }
            fabOption(index: 0, title: "Trasferimento tra conti", symbol: "arrow.left.arrow.right", identifier: "fabMenu_addTransfer") {
                FullAccessGate.run { showTransfer = true }
            }
        }
        .fixedSize()
    }

    private func fabOption(index: Int, title: LocalizedStringKey, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic(.soft)
            closeFabMenu()
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.fog, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.18), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        // Entrata a cascata (la voce più vicina al «+» per prima); uscita rapida con dissolvenza.
        .transition(reduceMotion ? .opacity : .asymmetric(
            insertion: AnyTransition.opacity
                .combined(with: .offset(y: 24))
                .combined(with: .scale(scale: 0.85, anchor: .bottomTrailing))
                .animation(.spring(response: 0.38, dampingFraction: 0.74).delay(Double(index) * 0.05)),
            removal: .opacity.animation(.easeOut(duration: 0.15))
        ))
    }

    /// Forma unica del FAB: serve anche come anteprima del menu, così il tocco
    /// non mostra il rettangolo di selezione di sistema attorno allo squircle.
    private static let fabShape = RoundedRectangle(cornerRadius: TabBarMetrics.addRadius)

    private var fabCircle: some View {
        Image(systemName: "plus")
            .scaledFont(size: 24, weight: .semibold)
            .foregroundStyle(DS.onAccent)
            .frame(width: TabBarMetrics.addSize, height: TabBarMetrics.addSize)
            .background(DS.accent, in: Self.fabShape)
            .contentShape(.contextMenuPreview, Self.fabShape)
            .contentShape(Self.fabShape)
    }
}

private extension View {
    /// Ombra del FAB applicata fuori dall'etichetta del Menu/Button: durante la
    /// pressione il sistema ricalca solo l'etichetta e l'ombra interna spariva.
    func fabShadow() -> some View {
        background {
            RoundedRectangle(cornerRadius: TabBarMetrics.addRadius)
                .fill(DS.accent)
                .shadow(color: DS.accent.opacity(0.35), radius: 12, y: 6)
        }
    }
}

private extension View {
    /// Nasconde la barra nativa (va dichiarato su ogni tab, non sulla TabView).
    func hidingNativeTabBar() -> some View {
        toolbar(.hidden, for: .tabBar)
    }
}
