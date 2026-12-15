import SwiftUI
import SwiftData

struct DashboardView: View {
    @Query(sort: [SortDescriptor(\Account.createdAt), SortDescriptor(\Account.name)]) private var accounts: [Account]
    // fetchLimit non è un parametro init di FetchDescriptor (è una var post-init).
    // recentNormal applica .prefix(4) client-side; il dataset dashboard è comunque piccolo.
    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var transactions: [Transaction]
    @Query private var rules: [RecurringRule]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Binding var showAdd: Bool
    /// Cambia tab dalla Home («Gestisci» → Conti, «Vedi tutti» → Movimenti).
    var goToTab: (Int) -> Void = { _ in }
    var isSplitDetailPresented: Binding<Bool>? = nil
    /// «Vedi tutti» della card «Da recuperare»: apre Movimenti col filtro «Da rimborsare» attivo (S-80 §6.3).
    var openReimbursements: () -> Void = {}

    @AppStorage("hideBalance")              private var hideBalance: Bool   = false
    @AppStorage("currencyCode")             private var currencyCode: String = "EUR"
    @AppStorage(SplitPreferences.includeInForecastKey) private var includeSplitsInForecast: Bool = true
    @AppStorage(SplitPreferences.reminderDaysKey) private var splitReminderDays: Int = 0
    @AppStorage("notificationsEnabled") private var notificationsEnabled: Bool = true
    @AppStorage("demoModeEnabled") private var demoModeEnabled: Bool = false
    @AppStorage("homeAccountOrderedShown") private var homeAccountOrderedShown: String = ""
    @AppStorage("showFixedExpensesTotal")  private var showFixedExpensesTotal: Bool = true
    @AppStorage("showFixedIncomeTotal")    private var showFixedIncomeTotal:   Bool = true

    @State private var showSettings          = false
    @State private var showWhatIf            = false
    @State private var whatIfTourSample      = false
    @State private var recordedHomeOpen      = false
    @State private var showRecentMovements   = true
    @State private var showAccountOrder      = false
    @State private var editingTransaction: Transaction? = nil
    @Namespace private var rowZoom
    @State private var recurrenceSelection: RecurrenceSelection? = nil
    @State private var selectedSplitId: UUID? = nil
    @State private var showSplitPeople = false
    @State private var markingTransaction: Transaction? = nil
    @State private var pendingSplitDeletion: SplitDeletion.PendingConfirmation? = nil
    @State private var projectionDay = Calendar.current.startOfDay(for: Date())
    @State private var trail: BalanceTrail? = nil
    @State private var recentListHeight: CGFloat?
    @ScaledMetric(relativeTo: .body) private var estimatedRowHeight: CGFloat = 66
    @ScaledMetric(relativeTo: .body) private var headerIconSize: CGFloat = 18

    @State private var showsPinnedBalance = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private struct TrailInput: Equatable {
        let currentBalance: Decimal
        let day: Date
        let entries: [BalanceTrail.Entry]
        /// C'è almeno una spesa fissa ancora da confermare: serve a decidere se mostrare il sentiero.
        let hasPendingFixedExpense: Bool
        /// Giorni in cui i pianificati mandano in rosso un conto o il totale.
        let risks: [TrailRisk]
    }

    // MARK: - Conti

    private var includedAccounts: [Account] {
        accounts.filter { !$0.isArchived && !$0.isExcludedFromTotal }
    }

    private var topAccounts: [Account] {
        let ids = homeAccountOrderedShown.split(separator: ",").map { String($0) }
        let matched = ids.compactMap { id in includedAccounts.first { $0.id.uuidString == id } }
        let effectiveIds = matched.isEmpty ? [] : ids
        let mode = HomeAccountSortMode.from(raw: homeAccountSortRaw)
        return AccountOrdering.orderHome(
            accounts: includedAccounts,
            savedIds: effectiveIds,
            mode: mode,
            id: { $0.id.uuidString },
            name: { $0.name },
            balance: { $0.currentBalance }
        )
    }

    // MARK: - Totals

    private var totalCurrent: Decimal { includedAccounts.reduce(0) { $0 + $1.currentBalance } }

    @State private var pendingDelete: DeleteConfirmationItem? = nil
    @State private var postponingTransaction: Transaction? = nil
    @State private var reschedulingTransaction: Transaction? = nil
    @State private var transferDraft: TrailRisk.Move? = nil
    @AppStorage(OverdueConfirmDelay.appStorageKey) private var overdueDelayRaw = OverdueConfirmDelay.nextDay.rawValue
    @AppStorage(HomeAccountSortMode.appStorageKey) private var homeAccountSortRaw = HomeAccountSortMode.custom.rawValue

    /// Ultimi movimenti: solo movimenti normali con data fino a oggi compreso.
    /// Un movimento datato nel futuro compare dalla mezzanotte del suo giorno.
    private var recentNormal: [Transaction] {
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: projectionDay) ?? projectionDay
        return Array(transactions
            .filter { !$0.isFixed && !$0.isTransfer && $0.recurringFrequency.isEmpty && $0.templateId.isEmpty }
            .filter { $0.date < endOfToday }
            .sortedForDisplay()
            .prefix(4))
    }

    // Voci fisse del mese corrente, a prescindere da isDone (l'utente vuole
    // sapere quanto spende/incassa di fisso ogni mese anche se non ancora
    // pagato/ricevuto). Usa `SplitIndex.statsAmount` (Q1 / §8).
    private func monthlyFixedTotals(splitIndex: SplitIndex) -> SplitConsumers.FixedTotals {
        SplitConsumers.monthlyFixedTotals(
            transactions: transactions,
            referenceDate: projectionDay,
            splitIndex: splitIndex
        )
    }

    private func money(_ value: Decimal) -> String { value.currencyFormatted(hidden: hideBalance) }

    // MARK: - Serie TrailView

    /// Cache della proiezione: evita di ricostruire entry e dizionario a ogni render non legato ai dati
    /// (es. oscura importi, altezza lista). Non è @State osservato: si scrive solo la scatola, mai durante l'osservazione.
    private final class ProjectionCache {
        var fingerprint: Int?
        var value: (trailInput: TrailInput, plannedByAccount: [PersistentIdentifier: Decimal])?
    }
    @State private var projectionCache = ProjectionCache()
    @State private var overdueCache = OverduePlannedMovements.ListCache()
    @State private var splitIndexCache = SplitIndexCache()

    /// Impronta di TUTTO ciò che `buildMonthlyProjection` legge: se non cambia, il risultato è identico.
    private func projectionFingerprint() -> Int {
        var hasher = Hasher()
        hasher.combine(projectionDay)
        hasher.combine(totalCurrent)
        for account in includedAccounts {
            hasher.combine(account.persistentModelID)
            hasher.combine(account.name)
            hasher.combine(account.currentBalance)
        }
        for t in transactions {
            hasher.combine(t.persistentModelID)
            hasher.combine(t.account?.persistentModelID)
            hasher.combine(t.date)
            hasher.combine(t.amount)
            hasher.combine(t.type)
            hasher.combine(t.isDone)
            hasher.combine(t.isFixed)
            hasher.combine(t.isTransfer)
            hasher.combine(t.templateId)
            hasher.combine(t.recurringFrequency)
        }
        return hasher.finalize()
    }

    private func monthlyProjection() -> (trailInput: TrailInput, plannedByAccount: [PersistentIdentifier: Decimal]) {
        let fingerprint = projectionFingerprint()
        if let cached = projectionCache.value, projectionCache.fingerprint == fingerprint { return cached }
        let value = buildMonthlyProjection()
        projectionCache.fingerprint = fingerprint
        projectionCache.value = value
        return value
    }

    private func buildMonthlyProjection() -> (trailInput: TrailInput, plannedByAccount: [PersistentIdentifier: Decimal]) {
        let calendar = Calendar.current
        let ids = Set(includedAccounts.map(\.persistentModelID))
        var entries: [BalanceTrail.Entry] = []
        var plannedByAccount: [PersistentIdentifier: Decimal] = [:]
        var hasPendingFixedExpense = false
        var planned: [TrailRisk.Planned] = []

        for transaction in transactions {
            guard let accountID = transaction.account?.persistentModelID, ids.contains(accountID) else { continue }
            guard ProjectionRules.countsInProjection(transaction, projectionDay: projectionDay, calendar: calendar) else { continue }

            if transaction.isFixed, !transaction.isDone, !transaction.isTransfer, transaction.signedAmount < 0 { hasPendingFixedExpense = true }
            let amount = transaction.signedAmount
            entries.append(.init(date: transaction.date, signedAmount: amount, isDone: transaction.isDone))
            if !transaction.isDone {
                plannedByAccount[accountID, default: 0] += amount
                if let id = transaction.account?.id {
                    planned.append(.init(accountID: id, date: transaction.date, amount: amount))
                }
            }
        }

        let risks = TrailRisk.find(
            accounts: includedAccounts.map { .init(id: $0.id, name: $0.name, balance: $0.currentBalance) },
            planned: planned, now: projectionDay, calendar: calendar)
        return (TrailInput(currentBalance: totalCurrent, day: projectionDay, entries: entries,
                           hasPendingFixedExpense: hasPendingFixedExpense, risks: risks), plannedByAccount)
    }

    /// Regola definita in `ProjectionRules.countsInProjection` (mantenuta qui solo per compatibilità dei test esistenti).
    static func countsInProjection(_ transaction: Transaction, projectionDay: Date, calendar: Calendar = .current) -> Bool {
        ProjectionRules.countsInProjection(transaction, projectionDay: projectionDay, calendar: calendar)
    }

    private func refreshProjectionDay() {
        projectionDay = Calendar.current.startOfDay(for: Date())
    }

    // MARK: - Body
    var body: some View {
        let projection = monthlyProjection()
        let overdueDelay = OverdueConfirmDelay.from(raw: overdueDelayRaw)
        let overduePlanned = overdueCache.list(from: transactions, relativeTo: projectionDay, delay: overdueDelay)
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let includedAccountIDs = Set(includedAccounts.map(\.id))
        let forecast = SplitConsumers.forecastWithCredits(
            baseExpected: trail?.expectedBalance ?? totalCurrent,
            splitIndex: splitIndex,
            includedAccountIds: includedAccountIDs,
            projectionDay: projectionDay,
            includeInForecast: includeSplitsInForecast
        )
        let openCredits = Self.openCreditPairs(splitIndex: splitIndex, transactions: transactions)
        let openCreditsTotal = openCredits.reduce(Decimal.zero) { $0 + $1.0.openCredit }
        let reminderPlan = splitReminderPlan(splitIndex: splitIndex, openCredits: openCredits)
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .id(GuideAnchorID.homeHeroCard)
                        .cascadeIn(0)
                    StoreHomeBannerView()
                    BankHomeBannerView()
                    GuideInlineTipSlot(
                        id: .t02WhatIf,
                        condition: GuideStore.shared.tips.homeOpenCount >= 3 && transactions.count >= 5
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, DS.Space.m)

                    saldoHeroSection(appliedCredits: forecast.appliedCredits, openCreditsTotal: openCreditsTotal,
                                     hasPendingFixedExpense: projection.trailInput.hasPendingFixedExpense,
                                     risks: projection.trailInput.risks)
                        .cascadeIn(1)

                    GuideInlineTipSlot(
                        id: .t01Sentiero,
                        condition: !transactions.isEmpty
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, DS.Space.m)

                    contiSection(plannedByAccount: projection.plannedByAccount)
                        .cascadeIn(2)

                    GuideInlineTipSlot(
                        id: .t11QuickAdd,
                        condition: GuideStore.shared.tips.manualMovementsCount >= 10,
                        onCTA: {
                            GuideStore.shared.requestedSettingsSubroute = .quickAdd
                            GuideStore.shared.requestedOpenSettings = true
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, DS.Space.m)

                    fisseDelMeseSection(splitIndex: splitIndex)
                        .id(GuideAnchorID.homeFixedSection)
                        .cascadeIn(3)
                    daConfermareSection(overduePlanned)
                        .id(GuideAnchorID.homeOverdueSection)
                        .cascadeIn(4)
                    ultimiMovimentiSection(splitIndex: splitIndex)
                        .cascadeIn(5)

                    GuideInlineTipSlot(
                        id: .t12Wallet,
                        condition: GuideStore.shared.tips.manualMovementsCount >= 15,
                        onCTA: {
                            GuideStore.shared.requestedSettingsSubroute = .wallet
                            GuideStore.shared.requestedOpenSettings = true
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, DS.Space.m)

                    daRecuperareSection(openCredits)
                        .id(GuideAnchorID.homeOpenCreditsCard)
                    // Lascia scorrere anche l’ultimo importo sopra il pulsante + flottante.
                    Color.clear.frame(height: 72)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
                guard let target = GuideStore.shared.requestedScrollAnchor else { return }
                switch target {
                case .homeHeroCard, .homeEyeButton, .homeSettingsButton, .homeTrailChart:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.homeHeroCard, anchor: .top)
                    }
                case .homeOverdueSection:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.homeOverdueSection, anchor: .top)
                    }
                case .homeFixedSection:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.homeFixedSection, anchor: UnitPoint(x: 0.5, y: 0.16))
                    }
                case .homeOpenCreditsCard:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        // Senza crediti la card non c'è: si scorre comunque alla parte bassa della Home.
                        if openCredits.isEmpty {
                            scrollProxy.scrollTo(GuideAnchorID.homeFixedSection, anchor: .top)
                        } else {
                            scrollProxy.scrollTo(GuideAnchorID.homeOpenCreditsCard, anchor: .center)
                        }
                    }
                default:
                    break
                }
            }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 250
            } action: { _, past in
                withAnimation(reduceMotion ? nil : Motion.move) { showsPinnedBalance = past }
            }
            .overlay(alignment: .top) {
                if showsPinnedBalance { pinnedBalance }
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .trailRefresh { await SyncService.shared.manualRefresh(context: context) }
            // «Oscura importi»: le cifre scorrono fino ai puntini (e tornano).
            .contentTransition(.numericText())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedSplitId) { splitId in
                SplitDetailView(splitId: splitId)
            }
            .navigationDestination(isPresented: $showSplitPeople) {
                SplitPeopleView(onSelectSplit: { selectedSplitId = $0 })
            }
            .onChange(of: selectedSplitId != nil || showSplitPeople) { _, active in
                isSplitDetailPresented?.wrappedValue = active
            }
            // Promemoria crediti (§6.7): riprogrammati all'avvio e a ogni cambio di crediti/impostazioni;
            // i crediti chiusi, archiviati o eliminati escono dal piano e il loro promemoria viene annullato.
            .task(id: reminderPlan) {
                guard let reminderPlan else { return }
                await SplitReminderScheduler.shared.apply(reminderPlan)
            }
            .sheet(item: $markingTransaction) { MarkForReimbursementSheet(transaction: $0) }
            .splitDeletionDialogs(
                pending: $pendingSplitDeletion,
                splits: splits,
                payments: splitPayments,
                transactions: transactions,
                hideBalance: hideBalance
            )
            .deleteConfirmationAlert($pendingDelete)
            .alert(
                NSLocalizedString("Rimanda", comment: "Postpone alert title"),
                isPresented: Binding(
                    get: { postponingTransaction != nil },
                    set: { if !$0 { postponingTransaction = nil } }
                ),
                presenting: postponingTransaction
            ) { tx in
                Button(NSLocalizedString("Riprogramma", comment: "Reschedule button")) {
                    postponingTransaction = nil
                    reschedulingTransaction = tx
                }
                .accessibilityIdentifier("btn_postponeReschedule")
                Button(NSLocalizedString("Elimina", comment: "Delete button"), role: .destructive) {
                    let rowLookup = SplitDeletion.makeRowLookup(splits: splits, payments: splitPayments, transactions: transactions)
                    postponingTransaction = nil
                    requestDeleteTransaction(tx, rowLookup: rowLookup)
                }
                .accessibilityIdentifier("btn_postponeDelete")
                Button("Annulla", role: .cancel) { postponingTransaction = nil }
            } message: { tx in
                Text(String(format: NSLocalizedString("postpone_alert_message", value: "Cosa vuoi fare con «%@»?", comment: ""), tx.name))
            }
            .sheet(item: $transferDraft) { AddTransferView(draft: $0) }
            .sheet(item: $reschedulingTransaction) { tx in
                RescheduleDateSheet(transactionName: tx.name, originalDate: tx.date, today: projectionDay) { newDate in
                    guard FullAccessGate.allowWrite() else { return }
                    tx.date = newDate
                    tx.isDone = false
                    context.safeSave()
                    AccountBalanceCache.shared.invalidateAll()
                }
            }
            .onChange(of: projection.trailInput, initial: true) { _, input in
                trail = BalanceTrail.make(currentBalance: input.currentBalance, entries: input.entries, now: input.day)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshProjectionDay() }
                if phase == .background { rescheduleSplitRemindersOnBackground() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                refreshProjectionDay()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                refreshProjectionDay()
            }
            .sheet(isPresented: $showSettings)     { SettingsView() }
            .sheet(isPresented: $showWhatIf, onDismiss: {
                whatIfTourSample = false
            }) {
                WhatIfView(
                    baselines: whatIfBaselines(
                        plannedByAccount: projection.plannedByAccount,
                        appliedCredits: forecast.appliedCredits
                    ),
                    tourSampleHypotheses: whatIfTourSample,
                    projection: (trail?.projected ?? []).map { NSDecimalNumber(decimal: $0.balance).doubleValue }
                )
            }
            .onAppear {
                if !recordedHomeOpen && !demoModeEnabled {
                    recordedHomeOpen = true
                    GuideStore.shared.tips.recordHomeOpen()
                }
            }
            .onChange(of: GuideStore.shared.tourPreparationNonce) { _, _ in
                if GuideStore.shared.activeChapter == .basics {
                    GuideStore.shared.ensureDemoOverdueExpenseIfNeeded(in: context, isDemoMode: demoModeEnabled)
                }
                // Spese divise: il demo deve avere sempre un credito aperto (se l'utente l'ha già incassato/eliminato
                // nelle prove precedenti, le tappe 3.2 e 3.3 non avrebbero ancora e il capitolo si chiuderebbe da solo).
                if GuideStore.shared.activeChapter == .splits, demoModeEnabled, openCredits.isEmpty {
                    GuideStore.shared.demoResetHandler?()
                }
            }
            .onChange(of: ShortcutRouter.shared.pending, initial: true) { _, _ in
                guard ShortcutRouter.shared.take([.whatIf]) != nil else { return }
                GuideStore.shared.markTriedWhatIf()
                whatIfTourSample = false
                showWhatIf = true
            }
            .onChange(of: GuideStore.shared.requestedOpenWhatIf) { _, shouldOpen in
                guard shouldOpen else { return }
                whatIfTourSample = true
                showWhatIf = true
                GuideStore.shared.requestedOpenWhatIf = false
            }
            .onChange(of: GuideStore.shared.requestedPushFirstSplitDetail) { _, shouldPush in
                guard shouldPush else { return }
                GuideStore.shared.requestedPushFirstSplitDetail = false
                if let firstId = openCredits.first?.0.splitId {
                    selectedSplitId = firstId
                } else {
                    GuideStore.shared.skipMissingAnchorIfNeeded(stepID: "3.3")
                }
            }
            .onChange(of: GuideStore.shared.requestedDismissSheetsToken) { _, _ in
                showSettings = false
                showWhatIf = false
                editingTransaction = nil
                showAccountOrder = false
                if GuideStore.shared.currentStep?.pushesFirstSplitDetail != true {
                    selectedSplitId = nil
                    showSplitPeople = false
                }
            }
            .sheet(item: $editingTransaction) { tx in
                AddTransactionView(editing: tx)
                    .navigationTransition(.zoom(sourceID: tx.id, in: rowZoom))
            }
            .sheet(item: $recurrenceSelection)      { RecurrenceEditorView(selection: $0) }
            .sheet(isPresented: $showAccountOrder)  {
                HomeAccountOrderSheet(
                    orderedShown: $homeAccountOrderedShown,
                    allAccounts:  includedAccounts.sorted { $0.currentBalance > $1.currentBalance }
                )
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(DS.Typo.secondary).foregroundStyle(DS.smoke).lineLimit(1)
                Text("Bucktrail").font(DS.Typo.wordmark).tracking(-0.5).foregroundStyle(DS.ink)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            Spacer(minLength: DS.Space.s)
            HStack(spacing: DS.Space.s) {
                GuideHelpButton(map: .homeTop, identifier: "btn_homeMapHelp")
                headerButton(symbol: hideBalance ? "eye.slash" : "eye",
                             label: hideBalance ? "Mostra importi" : "Oscura importi") {
                    AmountScramble.shared.start()
                    withAnimation(.easeInOut(duration: 0.2)) { hideBalance.toggle() }
                    GuideStore.shared.handleInteractiveGesture(.tapEye)
                }
                    .guideAnchor(.homeEyeButton, cornerRadius: 14, padding: 5)
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: min(headerIconSize, 22)))
                        .foregroundStyle(DS.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Impostazioni"))
                .guideAnchor(.homeSettingsButton, cornerRadius: 14, padding: 5)
            }
            .fixedSize()
        }
        .padding(.horizontal, DS.Layout.margin)
        .padding(.top, DS.Space.s)
        .padding(.bottom, DS.Space.m)
    }

    private func whatIfBaselines(
        plannedByAccount: [PersistentIdentifier: Decimal],
        appliedCredits: Decimal
    ) -> [WhatIfBaseline] {
        let allBaseline = WhatIfBaseline(
            id: "all", name: nil,
            today: totalCurrent,
            endOfMonth: (trail?.expectedBalance ?? totalCurrent) + appliedCredits,
            openCredits: appliedCredits
        )
        let included = includedAccounts
            .sorted { $0.currentBalance > $1.currentBalance }
            .map { acc in
                let today = acc.currentBalance
                return WhatIfBaseline(
                    id: acc.id.uuidString, name: acc.name,
                    today: today, endOfMonth: today + plannedByAccount[acc.persistentModelID, default: 0]
                )
            }
        let excluded = accounts
            .filter { !$0.isArchived && $0.isExcludedFromTotal }
            .sorted { $0.currentBalance > $1.currentBalance }
            .map { acc in
                WhatIfBaseline(
                    id: acc.id.uuidString, name: acc.name,
                    today: acc.currentBalance,
                    endOfMonth: MonthlyPlannedBalance.expected(for: acc, day: projectionDay),
                    isExcludedFromTotal: true
                )
            }
        return [allBaseline] + included + excluded
    }

    private func headerButton(symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: min(headerIconSize, 22)))
                .foregroundStyle(DS.ink)
                .headerSquare()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var pinnedBalance: some View {
        HStack {
            Text("Saldo attuale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
            Spacer(minLength: DS.Space.s)
            Text(money(totalCurrent)).font(DS.Typo.rowAmount).monospacedDigit()
                .foregroundStyle(DS.heroText).rollingNumber(totalCurrent)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 18).frame(minHeight: 46)
        .background(DS.hero, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .padding(.horizontal, 16).padding(.top, 4)
        // Sotto la riga, il colore della pagina: le card non sbirciano fra la riga e il bordo alto.
        .padding(.bottom, 6)
        .background(alignment: .top) {
            LinearGradient(stops: [.init(color: DS.paper, location: 0.75), .init(color: DS.paper.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityHidden(true)
    }

    // MARK: - Hero (saldo attuale + TrailView + saldo atteso)

    @ViewBuilder
    private func saldoHeroSection(appliedCredits: Decimal, openCreditsTotal: Decimal,
                                  hasPendingFixedExpense: Bool, risks: [TrailRisk]) -> some View {
        if let trail {
            let cal = Calendar.current
            let start = cal.dateInterval(of: .month, for: projectionDay)?.start ?? projectionDay
            let end = cal.date(byAdding: .day, value: trail.daysInMonth - 1, to: start) ?? start
            let footer = HomeHeroFooterState.make(
                plannedDelta: trail.plannedDelta,
                expectedBalance: trail.expectedBalance,
                appliedCredits: appliedCredits,
                openCreditsTotal: openCreditsTotal
            )
            HomeHeroCard(
                total: totalCurrent,
                money: money,
                trail: trail,
                showsTrail: footer.showsTrail(hasPendingFixedExpense: hasPendingFixedExpense, hasRisk: !risks.isEmpty),
                appliedCredits: appliedCredits,
                risks: risks,
                onFix: { move in
                    guard FullAccessGate.allowWrite() else { return }
                    transferDraft = move
                },
                monthStart: start,
                monthEnd: end,
                expectedAmount: footer.expectedBalance.map { Text(money($0)) },
                creditsAmount: footer.openCreditsTotal.map { Text(hideBalance ? money($0) : "+" + money($0)) },
                onOpenCredits: openReimbursements,
                onHoldAmount: {
                    haptic(.medium)
                    AmountScramble.shared.start()
                    withAnimation(.easeInOut(duration: 0.2)) { hideBalance.toggle() }
                }
            )
            .rollingNumber("\(totalCurrent)|\(footer.expectedBalance.map { "\($0)" } ?? "")")
            .guideAnchor(.homeHeroCard, cornerRadius: 26, padding: 5)
            .padding(.horizontal, 16)
            // Scorrendo, la card del saldo si raccoglie un poco prima di uscire.
            .scrollTransition(.interactive, axis: .vertical) { card, phase in
                card.scaleEffect(phase.value < 0 ? 1 + phase.value * 0.07 : 1, anchor: .bottom)
                    .opacity(phase.value < 0 ? 1 + phase.value * 0.35 : 1)
            }
        }
    }

    // MARK: - Conti (scroll orizzontale)

    @ViewBuilder
    private func contiSection(plannedByAccount: [PersistentIdentifier: Decimal]) -> some View {
        if !topAccounts.isEmpty {
            sectionHeader("Conti", link: "Gestisci") { goToTab(4) } trailing: {
                Button { showAccountOrder = true } label: {
                    Image(systemName: "slider.horizontal.3")
                        .scaledFont(size: 14).foregroundStyle(DS.smoke)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Conti in home")
                .accessibilityIdentifier("btn_homeAccountOrder")
                .guideAnchor(.homeAccountOrderButton, cornerRadius: 10, padding: 2)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Space.s) {
                    ForEach(topAccounts) { account in
                        accountCard(account, plannedDelta: plannedByAccount[account.persistentModelID, default: 0])
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func accountCard(_ acc: Account, plannedDelta: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: DS.Space.s) {
                RoundedRectangle(cornerRadius: 3).fill(accountTint(acc)).frame(width: 10, height: 10)
                Text(acc.name).font(DS.Typo.secondary).foregroundStyle(DS.smoke).lineLimit(1)
            }
            Text(money(acc.currentBalance)).font(DS.Typo.rowAmount).foregroundStyle(DS.ink).rollingNumber(acc.currentBalance)
                .lineLimit(1).minimumScaleFactor(0.7)
            if abs(plannedDelta) > 0.001 {
                Text("→ \(money(acc.currentBalance + plannedDelta))").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
                    .lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Text("nessun movimento").font(DS.Typo.caption).foregroundStyle(DS.smoke).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, DS.Space.m)
        .frame(width: 148, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    /// Tinta adattiva per tipo di conto (colorHex dei conti è spesso grigio e non adattivo).
    private func accountTint(_ acc: Account) -> Color {
        switch acc.accountType {
        case .conto:        return DS.accent
        case .risparmio:    return DS.transfer
        case .carta:        return DS.planned
        case .contanti:     return DS.smoke
        case .investimento: return DS.ink
        }
    }

    // MARK: - Intestazione di sezione

    private func sectionHeader<Trailing: View>(
        _ title: LocalizedStringKey, link: LocalizedStringKey,
        action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        let heading = Text(title).font(DS.Typo.sectionTitle).foregroundStyle(DS.ink)
        let linkButton = Button(action: action) {
            Text(link).font(DS.Typo.secondary).fontWeight(.semibold).foregroundStyle(DS.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.xs) {
                heading.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: DS.Space.xs)
                trailing()
                linkButton.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 0) {
                heading
                HStack(spacing: DS.Space.xs) {
                    Spacer()
                    trailing()
                    linkButton
                }
            }
        }
        .padding(.horizontal, DS.Layout.margin)
        .padding(.top, DS.Space.l)
    }

    // MARK: - Fisse del mese

    @ViewBuilder
    private func fisseDelMeseSection(splitIndex: SplitIndex) -> some View {
        if showFixedExpensesTotal || showFixedIncomeTotal {
            let fixedTotals = monthlyFixedTotals(splitIndex: splitIndex)
            VStack(alignment: .leading, spacing: DS.Space.m) {
                Text("Fissi del mese").font(DS.Typo.sectionTitle).foregroundStyle(DS.ink)
                    .padding(.top, DS.Space.l)

                HStack(spacing: DS.Space.m) {
                    if showFixedExpensesTotal {
                        FixedTotalTile(
                            title: "Spese fisse",
                            amount: fixedTotals.expenses,
                            color: DS.negative,
                            hidden: hideBalance
                        )
                    }
                    if showFixedIncomeTotal {
                        FixedTotalTile(
                            title: "Entrate fisse",
                            amount: fixedTotals.income,
                            color: DS.positive,
                            hidden: hideBalance
                        )
                    }
                }
            }
            .padding(.horizontal, DS.Layout.margin)
            .guideAnchor(.homeFixedSection, cornerRadius: 16, padding: 4)
        }
    }

    // MARK: - Da confermare (S-73f/S-73g)

    private func openTransactionEditor(_ t: Transaction) {
        if let selection = RecurrenceSelection.resolve(t, rules: rules) {
            recurrenceSelection = selection
        } else {
            editingTransaction = t
        }
    }

    private func requestDeleteTransaction(_ t: Transaction, rowLookup: SplitDeletion.RowLookup) {
        if let selection = RecurrenceSelection.resolve(t, rules: rules) {
            recurrenceSelection = selection
            return
        }
        if rowLookup.requiresConfirmation(for: t.id) {
            SplitDeletion.requestOrDeleteTransaction(
                t,
                splits: splits,
                payments: splitPayments,
                transactions: transactions,
                currencyCode: currencyCode,
                context: context,
                pendingConfirmation: $pendingSplitDeletion
            )
            return
        }
        let execute: () -> Void = {
            SplitDeletion.requestOrDeleteTransaction(
                t,
                splits: splits,
                payments: splitPayments,
                transactions: transactions,
                currencyCode: currencyCode,
                context: context,
                pendingConfirmation: $pendingSplitDeletion
            )
        }
        pendingDelete = t.isTransfer
            ? .transfer(t, allTransactions: transactions, hideBalance: hideBalance, onConfirm: execute)
            : .transaction(t, hideBalance: hideBalance, onConfirm: execute)
    }

    @ViewBuilder
    private func daConfermareSection(_ items: [Transaction]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !items.isEmpty {
                GuideInlineTipSlot(id: .t03Overdue, condition: !items.isEmpty)
                    .padding(.horizontal, 16)
                    .padding(.top, DS.Space.m)
            }
            OverduePlannedSection(
                items: items,
                formattedAmount: { money($0.amount) },
                onSeeAll: { goToTab(1) },
                onEdit: { openTransactionEditor($0) },
                onConfirm: { t in
                    guard FullAccessGate.allowWrite() else { return }
                    haptic(.soft)
                    let saved = withAnimation(Motion.draw) {
                        t.isDone = true
                        return context.safeSave()
                    }
                    if saved { NotificationCenter.default.post(name: .movementSaved, object: "paid") }
                    GuideStore.shared.tips.recordAction(.confirmedOverdue)
                    GuideStore.shared.handleInteractiveGesture(.confirmOverdue)
                },
                onPostpone: { t in
                    guard FullAccessGate.allowWrite() else { return }
                    haptic(.soft)
                    postponingTransaction = t
                }
            )
            .guideAnchor(.homeOverdueSection, cornerRadius: 20, padding: 4, lockHorizontal: true, trimTop: DS.Space.l)
        }
    }

    // MARK: - Ultimi Movimenti

    private func ultimiMovimentiSection(splitIndex: SplitIndex) -> some View {
        let recent = showRecentMovements ? recentNormal : []
        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Ultimi movimenti", link: "Vedi tutti") { goToTab(1) } trailing: {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        showRecentMovements.toggle()
                    }
                } label: {
                    Image(systemName: showRecentMovements ? "chevron.up" : "chevron.down")
                        .scaledFont(size: 12).foregroundStyle(DS.smoke)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ultimi movimenti")
            }
            .guideAnchor(.homeRecentHeader, cornerRadius: 12, padding: 2)

            if showRecentMovements {
                if recent.isEmpty {
                    GuideEmptyStateView(
                        title: GuideL10n.string("guide_empty_home_title", fallback: "Il sentiero parte dalla prima spesa"),
                        bodyText: GuideL10n.string("guide_empty_home_body", fallback: "Registrane una e vedrai il saldo di oggi e quello atteso a fine mese."),
                        primaryTitle: GuideL10n.string("guide_empty_add_cta", fallback: "Aggiungi"),
                        primaryAction: { FullAccessGate.run { showAdd = true } },
                        secondaryTitle: GuideL10n.string("store_try_demo_cta", fallback: "Guarda la demo"),
                        secondaryAction: {
                            GuideStore.shared.openTourChapterPicker(
                                demoModeEnabled: demoModeEnabled,
                                setDemoMode: { demoModeEnabled = $0 }
                            )
                        },
                        primaryIdentifier: "home_empty_add",
                        secondaryIdentifier: "home_empty_demo"
                    )
                    .transition(.opacity)
                } else {
                    let rowLookup = SplitDeletion.makeRowLookup(
                        splits: splits,
                        payments: splitPayments,
                        transactions: transactions
                    )
                    // Keep native row swipe actions. Size the non-scrolling list to its content,
                    // which varies with wrapped metadata and Dynamic Type.
                    List {
                        ForEach(recent) { t in
                            movementRow(t, splitIndex: splitIndex)
                                .padding(.horizontal, DS.Space.l)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(DS.surface)
                                .listRowSeparatorTint(DS.divider)
                                .listRowSeparator(t.persistentModelID == recent.last?.persistentModelID ? .hidden : .visible, edges: .bottom)
                                .contentShape(Rectangle())
                                .matchedTransitionSource(id: t.id, in: rowZoom)
                                .onTapGesture {
                                    if let splitId = rowLookup.detailTarget(for: t, splitIndex: splitIndex) {
                                        selectedSplitId = splitId
                                    } else {
                                        FullAccessGate.run { openTransactionEditor(t) }
                                    }
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button {
                                        haptic(.medium)
                                        FullAccessGate.run { requestDeleteTransaction(t, rowLookup: rowLookup) }
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                                .contextMenu {
                                    if RecurrenceSelection.resolve(t, rules: rules) == nil {
                                        Button {
                                            haptic(.soft)
                                            FullAccessGate.run { editingTransaction = t }
                                        } label: {
                                            Label("Modifica", systemImage: "pencil")
                                        }
                                    }
                                    if splitIndex.canMarkForReimbursement(t) {
                                        Button {
                                            haptic(.soft)
                                            markingTransaction = t
                                        } label: {
                                            Label("Segna come da rimborsare", systemImage: "person.2.fill")
                                        }
                                    }
                                    RecurrenceContextMenu(transaction: t, rules: rules, onSelect: { selection in
                                        FullAccessGate.run { recurrenceSelection = selection }
                                    }) {
                                        haptic(.medium)
                                        FullAccessGate.run { requestDeleteTransaction(t, rowLookup: rowLookup) }
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        ceil(geometry.contentSize.height)
                    } action: { _, height in
                        if height > 0 { recentListHeight = height }
                    }
                    .frame(height: recentListHeight ?? CGFloat(recent.count) * estimatedRowHeight)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                }
            }
        }
    }

    // MARK: - Da recuperare (§6.3, mockup 05–06)

    static func openCreditPairs(splitIndex: SplitIndex, transactions: [Transaction]) -> [(SplitResult, Transaction)] {
        guard !splitIndex.resultsBySplitId.isEmpty else { return [] }
        let txById = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return splitIndex.resultsBySplitId.values
            .filter { $0.isValid && $0.status == .open && $0.openCredit > 0 }
            .compactMap { res in
                guard let tx = txById[res.expenseTransactionId] else { return nil }
                return (res, tx)
            }
            .sorted { lhs, rhs in
                if lhs.1.date != rhs.1.date { return lhs.1.date > rhs.1.date }
                if lhs.1.createdAt != rhs.1.createdAt { return lhs.1.createdAt > rhs.1.createdAt }
                return lhs.0.splitId.uuidString < rhs.0.splitId.uuidString
            }
    }

    @ViewBuilder
    private func daRecuperareSection(_ openCredits: [(SplitResult, Transaction)]) -> some View {
        if !openCredits.isEmpty {
            let totalRemaining = openCredits.reduce(Decimal.zero) { $0 + $1.0.openCredit }
            let items = openCredits.prefix(5).map { result, expense in
                HomeOpenCreditItem(
                    splitId: result.splitId,
                    expenseName: expense.name,
                    expenseDate: expense.date,
                    categoryName: expense.category,
                    categorySymbol: OverduePlannedMovements.resolvedCategorySymbol(for: expense),
                    remaining: result.openCredit,
                    totalOwed: result.totalOwed,
                    totalReceived: result.totalReceived,
                    pendingPeopleSummary: pendingPeopleLabel(for: result)
                )
            }
            HomeOpenCreditsCard(
                items: items,
                totalCount: openCredits.count,
                totalRemaining: totalRemaining,
                hideBalance: hideBalance,
                onSelectSplit: { selectedSplitId = $0 },
                onSeeAll: openReimbursements,
                onShowPeople: { showSplitPeople = true }
            )
        }
    }

    /// Piano dei promemoria crediti (§6.7). `nil` in modalità demo: i dati demo non devono toccare
    /// i promemoria reali. Vuoto (annulla tutto) se le notifiche o i promemoria sono spenti.
    private func splitReminderPlan(
        splitIndex: SplitIndex,
        openCredits: [(SplitResult, Transaction)]
    ) -> [SplitReminderRequest]? {
        guard !demoModeEnabled else { return nil }
        guard notificationsEnabled,
              SplitReminderPlanner.isValidReminderDays(splitReminderDays),
              !splitIndex.primarySplitIdByExpenseId.isEmpty else { return [] }
        let expenses = Self.splitReminderExpenses(openCredits: openCredits)
        let createdAt = Dictionary(splits.map { ($0.id, $0.createdAt) }, uniquingKeysWith: { first, _ in first })
        return SplitReminderPlanner.plan(
            index: splitIndex,
            splitCreatedAt: createdAt,
            expenses: expenses,
            reminderDays: splitReminderDays,
            hideAmounts: hideBalance,
            now: Date(),
            money: { $0.currencyFormatted }
        )
    }

    /// Spese dei crediti aperti per il piano promemoria: scorre solo le coppie già risolte da
    /// `openCreditPairs` (spese con uno split), non tutti i movimenti. Il planner considera soltanto
    /// crediti validi, aperti e con residuo > 0, cioè esattamente quelli presenti in `openCredits`.
    static func splitReminderExpenses(openCredits: [(SplitResult, Transaction)]) -> [UUID: SplitReminderExpenseInfo] {
        var expenses: [UUID: SplitReminderExpenseInfo] = [:]
        expenses.reserveCapacity(openCredits.count)
        for (_, t) in openCredits where expenses[t.id] == nil {
            expenses[t.id] = SplitReminderExpenseInfo(id: t.id, name: t.name, date: t.date)
        }
        return expenses
    }

    /// Ripianifica i promemoria crediti quando l'app va in background (§6.7): le date già passate escono
    /// dal piano. Lo scheduler è idempotente, quindi a piano invariato non chiama il sistema.
    private func rescheduleSplitRemindersOnBackground() {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let openCredits = Self.openCreditPairs(splitIndex: splitIndex, transactions: transactions)
        guard let plan = splitReminderPlan(splitIndex: splitIndex, openCredits: openCredits) else { return }
        Task { await SplitReminderScheduler.shared.apply(plan) }
    }

    private func pendingPeopleLabel(for result: SplitResult) -> String {
        let pending = result.participants.filter { $0.remaining > 0 }
        guard !pending.isEmpty else { return "" }
        let names = pending.map { SplitDeletion.participantDisplayName(name: $0.name, order: $0.order) }
        if names.count == 1 {
            if result.participants.count > 1 {
                return String(format: NSLocalizedString("split_person_to_settle", comment: "Name to settle"), names[0])
            }
            return names[0]
        }
        if names.count == 2 {
            return "\(names[0]), \(names[1])"
        }
        return "\(names[0]), \(names[1]) +\(names.count - 2)"
    }

    private func movementRow(_ t: Transaction, splitIndex: SplitIndex) -> some View {
        let splitPresentation = MovementRow.SplitPresentation.make(
            for: t,
            splitIndex: splitIndex,
            money: money
        )
        let category = NSLocalizedString(t.category, comment: "")
        let accountName = t.account?.name ?? ""
        let metadata: String = {
            if let splitResult = splitIndex.splitResult(forExpenseId: t.id), splitResult.isValid {
                if splitResult.status == .archived {
                    return NSLocalizedString("Archiviato", comment: "Archived")
                }
                return category
            }
            if let outcome = splitIndex.reimbursementOutcome(for: t.id) {
                let excessPart = outcome.excess > 0
                    ? String(format: NSLocalizedString("split_row_excess", comment: "excess X"), money(outcome.excess))
                    : ""
                return [accountName, excessPart].filter { !$0.isEmpty }.joined(separator: " · ")
            }
            return [category, accountName, t.date.dayMonthFormatted]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }()
        let isRecurring = !t.templateId.isEmpty && rules.contains {
            $0.id.uuidString.caseInsensitiveCompare(t.templateId) == .orderedSame
        }
        return MovementRow(
            name: t.name,
            metadata: metadata,
            amount: money(t.amount),
            categoryName: t.category,
            categorySymbol: OverduePlannedMovements.resolvedCategorySymbol(for: t),
            kind: t.transactionType == .entrata ? .income : .expense,
            isPlanned: !t.isDone,
            compactSplitFooter: true,
            isRecurring: isRecurring,
            splitPresentation: splitPresentation,
            createdAt: t.createdAt
        )
    }
}

// MARK: - HomeAccountOrderSheet

struct HomeAccountOrderSheet: View {
    @Binding var orderedShown: String
    let allAccounts: [Account]
    @Environment(\.dismiss) private var dismiss
    @AppStorage(HomeAccountSortMode.appStorageKey) private var sortModeRaw = HomeAccountSortMode.custom.rawValue

    @State private var items: [Account] = []
    @State private var shown: Set<String> = []
    @State private var selectedSort: HomeAccountSortMode = .custom

    private var displayedItems: [Account] {
        switch selectedSort {
        case .custom:
            return items
        case .balanceDesc:
            return items.sorted {
                if $0.currentBalance != $1.currentBalance { return $0.currentBalance > $1.currentBalance }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .balanceAsc:
            return items.sorted {
                if $0.currentBalance != $1.currentBalance { return $0.currentBalance < $1.currentBalance }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .nameAsc:
            return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .nameDesc:
            return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedDescending }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s) { sortControls }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: DS.Space.s) { sortControls }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DS.Layout.margin)
                .padding(.vertical, 10)
                ThinDivider()

                List {
                    ForEach(displayedItems) { acc in
                        let group = AccountCategoryGroup.group(for: acc.accountType)
                        let dotColor: Color = switch group {
                        case .liquidity:   DS.accent
                        case .savings:     DS.positive
                        case .investments: DS.planned
                        }
                        HStack(spacing: DS.Space.m) {
                            Button {
                                let id = acc.id.uuidString
                                if shown.contains(id) {
                                    if shown.count > 1 { shown.remove(id) }
                                } else {
                                    shown.insert(id)
                                    if let fromIdx = items.firstIndex(where: { $0.id.uuidString == id }) {
                                        let item = items.remove(at: fromIdx)
                                        let insertAt = (items.lastIndex(where: { shown.contains($0.id.uuidString) }).map { $0 + 1 }) ?? 0
                                        items.insert(item, at: insertAt)
                                    }
                                }
                            } label: {
                                Image(systemName: shown.contains(acc.id.uuidString)
                                      ? "checkmark.circle.fill" : "circle")
                                    .scaledFont(size: 20)
                                    .foregroundStyle(shown.contains(acc.id.uuidString) ? DS.ink : DS.smoke)
                            }
                            .buttonStyle(.plain)

                            Circle()
                                .fill(dotColor)
                                .frame(width: 9, height: 9)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(acc.name)
                                    .scaledFont(size: 15, weight: .medium)
                                    .foregroundStyle(DS.ink)
                                Text(acc.accountType.localizedName)
                                    .scaledFont(size: 12)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Text(acc.currentBalance.currencyFormatted)
                                .font(DS.Typo.secondary)
                                .monospacedDigit()
                                .foregroundStyle(DS.smoke)
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(DS.paper)
                        .listRowSeparatorTint(DS.fog)
                    }
                    .onMove { from, to in
                        if selectedSort != .custom {
                            items = displayedItems
                            selectedSort = .custom
                        }
                        items.move(fromOffsets: from, toOffset: to)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(DS.paper)
                .environment(\.editMode, .constant(selectedSort == .custom ? .active : .inactive))
            }
            .background(DS.paper)
            .navigationTitle("Conti in home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") { save(); dismiss() }
                        .scaledFont(size: 15, weight: .medium)
                        .foregroundStyle(DS.ink)
                        .accessibilityIdentifier("btn_doneHomeAccounts")
                }
            }
            .onAppear { loadOrder() }
        }
        .presentationBackground(DS.paper)
    }

    @ViewBuilder
    private var sortControls: some View {
        sortPill(HomeAccountSortMode.custom.localizedTitle, id: "homeSort_custom", active: selectedSort == .custom) {
            selectedSort = .custom
        }

        let balanceActive = selectedSort == .balanceDesc || selectedSort == .balanceAsc
        RotatingAmountSortButton(
            isActive: balanceActive,
            isAscending: selectedSort == .balanceAsc,
            accessibilityId: "homeSort_balance",
            title: "Saldo"
        ) {
            selectedSort = selectedSort == .balanceDesc ? .balanceAsc : .balanceDesc
        }
        .accessibilityValue(balanceActive ? (selectedSort == .balanceAsc
            ? Text("Ordine crescente") : Text("Ordine decrescente")) : Text(""))
        .accessibilityAddTraits(balanceActive ? [.isSelected] : [])

        let nameActive = selectedSort == .nameAsc || selectedSort == .nameDesc
        sortPill(
            nameActive ? selectedSort.localizedTitle : String(localized: "Nome"),
            id: "homeSort_name",
            active: nameActive
        ) {
            selectedSort = selectedSort == .nameAsc ? .nameDesc : .nameAsc
        }
    }

    private func sortPill(_ title: String, id: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18), action)
        } label: {
            Text(title)
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(active ? DS.onAccent : DS.ink)
                .padding(.horizontal, DS.Space.m)
                .padding(.vertical, DS.Space.s)
                .background(active ? DS.accent : DS.fog, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    private func loadOrder() {
        selectedSort = HomeAccountSortMode.from(raw: sortModeRaw)
        let ids = orderedShown.split(separator: ",").map { String($0) }
        if ids.isEmpty {
            items = allAccounts
            shown = Set(allAccounts.map { $0.id.uuidString })
        } else {
            var ordered = ids.compactMap { id in allAccounts.first { $0.id.uuidString == id } }
            let newAccs = allAccounts.filter { !ids.contains($0.id.uuidString) }
            ordered.append(contentsOf: newAccs)
            items = ordered
            shown = Set(ids)
        }
    }

    private func save() {
        sortModeRaw = selectedSort.rawValue
        let visibleIds = items
            .filter { shown.contains($0.id.uuidString) }
            .map { $0.id.uuidString }
        orderedShown = visibleIds.joined(separator: ",")
    }
}
