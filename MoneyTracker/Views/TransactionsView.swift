import SwiftUI
import SwiftData

enum TxFilter: String, CaseIterable {
    case tutti      = "Tutti"
    case fisse      = "Fisse"
    case ricorrenti = "Ricorrenti"
    case trasf      = "Trasf."
    case uscite     = "Uscite"
    case entrate    = "Entrate"
    /// Spese divise (progetto S-80 §6.2): segmento Aperti · Saldati · Archiviati, senza filtro per mese.
    case daRimborsare = "Da rimborsare"
}

struct TransactionsView: View {
    @Query private var rules: [RecurringRule]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @State private var recurrenceSelection: RecurrenceSelection?

    @State private var occurrenceCache = RecurrencePresentationCache()
    @State private var overdueCache = OverduePlannedMovements.FilteredCache()
    @State private var splitIndexCache = SplitIndexCache()
    @State private var projectionDay = Calendar.current.startOfDay(for: Date())
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"
    @AppStorage(OverdueConfirmDelay.appStorageKey) private var overdueDelayRaw = OverdueConfirmDelay.nextDay.rawValue

    private var isFutureMonth: Bool {
        let calendar = Calendar(identifier: .gregorian)
        guard let month = calendar.dateInterval(of: .month, for: selectedMonth),
              let current = calendar.dateInterval(of: .month, for: Date()) else { return false }
        return month.start > current.start
    }

    private var virtualOccurrences: [Occurrence] {
        let calendar = Calendar(identifier: .gregorian)
        guard isFutureMonth,
              let month = calendar.dateInterval(of: .month, for: selectedMonth) else { return [] }
        let realIDs = Set(all.map(\.id))
        let query = hubSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        // Stessi filtri avanzati delle righe reali: importo minimo/massimo e periodo personalizzato.
        let minAmt = Decimal.parseAmount(filterMinAmount)
        let maxAmt = Decimal.parseAmount(filterMaxAmount)
        let from = Calendar.current.startOfDay(for: filterFromDate)
        let to = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: filterToDate)) ?? filterToDate
        return occurrenceCache.occurrences(rules: rules, in: month)
            .filter { occ in
                !realIDs.contains(occ.id) && (selectedCat.isEmpty || occ.category == selectedCat)
                    && (query.isEmpty || occ.name.localizedCaseInsensitiveContains(query))
                    && (selectedType == .tutti
                        || selectedType == .ricorrenti
                        || selectedType == .fisse && occ.isFixed && (fixedDirection == nil || occ.type == fixedDirection?.rawValue)
                        || selectedType == .uscite && occ.type == TransactionType.uscita.rawValue
                        || selectedType == .entrate && occ.type == TransactionType.entrata.rawValue)
                    && (minAmt.map { occ.amount >= $0 } ?? true)
                    && (maxAmt.map { occ.amount <= $0 } ?? true)
                    && (!filterUseCustomDates || (occ.date >= from && occ.date < to))
            }
            .sorted { $0.date < $1.date }
    }

    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var all: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var secondaryChipHeight = 32
    @ScaledMetric(relativeTo: .footnote) private var typeChipHeight = 34

    var isSearchActive: Binding<Bool>? = nil
    var isSplitDetailPresented: Binding<Bool>? = nil
    /// Filtro richiesto da un'altra schermata (Home «Vedi tutti» → «Da rimborsare», S-80 §6.3); consumato e azzerato.
    var requestedFilter: Binding<TxFilter?>? = nil
    var onAdd: (() -> Void)? = nil

    @State private var selectedType:   TxFilter = .tutti
    @State private var selectedMonth            = Date()
    @State private var selectedCat              = ""
    @State private var sortSpec: SortSpec<MovementSortKey> = .default
    @State private var hubSearchQuery           = ""
    @State private var editing: Transaction?    = nil
    @Namespace private var rowZoom
    @State private var showSettings             = false
    @State private var showAdvancedFilter       = false
    @FocusState private var searchFocused: Bool
    /// Scorciatoie «Spese / Entrate fisse del mese»: restringe il filtro «Fisse» a un solo verso.
    @State private var fixedDirection: TransactionType? = nil
    @State private var pendingDelete: DeleteConfirmationItem? = nil
    @State private var postponingTransaction: Transaction? = nil
    @State private var reschedulingTransaction: Transaction? = nil
    @State private var transferEditing: Transaction? = nil
    @State private var selectedSplitId: UUID? = nil
    @State private var pendingSplitDeletion: SplitDeletion.PendingConfirmation? = nil
    @State private var creditSegment: SplitCreditSegment = .open
    @State private var showSplitPeople = false
    @State private var markingTransaction: Transaction? = nil

    // Filtri avanzati — le stringhe importo e il flag date sono persistiti via AppStorage
    @AppStorage("txFilterMin")      private var filterMinAmount:      String = ""
    @AppStorage("txFilterMax")      private var filterMaxAmount:      String = ""
    @AppStorage("txFilterUseDates") private var filterUseCustomDates: Bool   = false
    // Date del periodo personalizzato: persistite come timestamp (0 = non ancora scelte → ultimo mese).
    @AppStorage("txFilterFrom") private var filterFromStamp: Double = 0
    @AppStorage("txFilterTo")   private var filterToStamp:   Double = 0

    private var filterFromDate: Date {
        filterFromStamp > 0 ? Date(timeIntervalSince1970: filterFromStamp)
            : Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    }
    private var filterToDate: Date {
        filterToStamp > 0 ? Date(timeIntervalSince1970: filterToStamp) : Date()
    }
    private var filterFromBinding: Binding<Date> {
        Binding(get: { filterFromDate }, set: { filterFromStamp = $0.timeIntervalSince1970 })
    }
    private var filterToBinding: Binding<Date> {
        Binding(get: { filterToDate }, set: { filterToStamp = $0.timeIntervalSince1970 })
    }

    private var activeAdvancedFilterCount: Int {
        var n = 0
        if !filterMinAmount.isEmpty  { n += 1 }
        if !filterMaxAmount.isEmpty  { n += 1 }
        if filterUseCustomDates      { n += 1 }
        return n
    }

    // MARK: - Filtering

    private func filtered(for f: TxFilter, transfers: TransferPresentation.Index) -> [Transaction] {
        let minAmt = Decimal.parseAmount(filterMinAmount)
        let maxAmt = Decimal.parseAmount(filterMaxAmount)
        let query  = hubSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if f == .ricorrenti {
            let ruleIDs = Set(rules.map { $0.id.uuidString })
            return RecurringSectionFilter.filterTransactions(
                all,
                ruleIDs: ruleIDs,
                selectedMonth: selectedMonth,
                query: query,
                selectedCategory: selectedCat,
                minAmount: minAmt,
                maxAmount: maxAmt,
                useCustomDates: filterUseCustomDates,
                fromDate: filterFromDate,
                toDate: filterToDate
            ).sortedForDisplay()
        }
        let matching = all.filter { t in
            if filterUseCustomDates {
                let from = Calendar.current.startOfDay(for: filterFromDate)
                let to   = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: filterToDate)) ?? filterToDate
                guard t.date >= from && t.date < to else { return false }
            } else if query.isEmpty {
                guard t.date.isSameMonth(as: selectedMonth) else { return false }
            }
            guard query.isEmpty || (transfers.presentation(for: t)?.matches(query) ?? t.name.localizedCaseInsensitiveContains(query)) else { return false }
            switch f {
            case .tutti:      break
            case .fisse:
                if !t.isFixed || t.isTransfer { return false }
                if let fixedDirection, t.transactionType != fixedDirection { return false }
            case .ricorrenti: break
            case .trasf:      if !t.isTransfer { return false }
            // Una gamba di trasferimento ha comunque type .uscita/.entrata (serve a far
            // quadrare i due conti), ma non è una spesa/entrata reale — va in Trasf., non qui.
            case .uscite:     if t.transactionType != .uscita  || t.isTransfer { return false }
            case .entrate:    if t.transactionType != .entrata || t.isTransfer { return false }
            // Mostrato da SplitCreditsFilterView (lista dedicata, senza filtro per mese).
            case .daRimborsare: return false
            }
            if !selectedCat.isEmpty && (t.isTransfer || t.category != selectedCat) { return false }
            if let min = minAmt, t.amount < min { return false }
            if let max = maxAmt, t.amount > max { return false }
            return true
        }
        return transfers.oneRowPerTransfer(in: matching).sortedForDisplay()
    }

    private var recentMonths: [Date] {
        let cal = Calendar.current
        let now = Date()
        return (-6...6).compactMap { offset in
            cal.date(byAdding: .month, value: offset, to: now)
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: DS.Space.m) {
                    Text("Movimenti")
                        .font(DS.Typo.screenTitle)
                        .tracking(DS.Typo.screenTitleTracking)
                        .foregroundStyle(DS.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: DS.Space.s)
                    Button { showAdvancedFilter = true } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .scaledFont(size: 16)
                            .foregroundStyle(DS.ink)
                            .frame(width: 44, height: 44)
                    }
                    .frame(width: 44, height: 44)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                    .overlay(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius).strokeBorder(DS.fog))
                    // Il badge sta DOPO il bordo: così il contorno del pulsante non lo taglia.
                    .overlay(alignment: .topTrailing) {
                        if activeAdvancedFilterCount > 0 {
                            Text("\(activeAdvancedFilterCount)")
                                .font(DS.Typo.tabLabelActive)
                                .foregroundStyle(DS.onAccent)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .fixedSize()
                                .background(DS.accent, in: Capsule())
                                .offset(x: 6, y: -6)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel(Text("Filtri"))
                    .accessibilityValue(Text("\(activeAdvancedFilterCount)"))
                    .accessibilityIdentifier("btn_advancedFilter")
                    .guideAnchor(.movementsAdvancedFilter, cornerRadius: 14, padding: 4)
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .scaledFont(size: 16)
                            .foregroundStyle(DS.ink)
                    }
                    .accessibilityLabel(Text("Impostazioni"))
                    .accessibilityIdentifier("btn_openSettings")
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.vertical, DS.Space.s)
                searchField($hubSearchQuery, identifier: "tf_searchTransactions")
                    .padding(.horizontal, 16)
                    .padding(.top, DS.Space.s)
                    .padding(.bottom, DS.Space.xs)
                    .focused($searchFocused)
                    .guideAnchor(.movementsSearchField, cornerRadius: 12, padding: 2)

                typeChips
                    .guideAnchor(.movementsTypeChips, cornerRadius: 12, padding: 2)

                if selectedType == .daRimborsare {
                    reimbursementsFilter
                } else {
                    secondaryChips
                        .guideAnchor(.movementsSecondaryChips, cornerRadius: 12, padding: 2)

                    if selectedType == .fisse, let fixedDirection {
                        fixedDirectionChip(fixedDirection)
                    }

                    let transfers = TransferPresentation.Index(all)
                    let currentList = filtered(for: selectedType, transfers: transfers)
                    let virtual = virtualOccurrences
                    let overdue = overduePlanned
                    if currentList.isEmpty && virtual.isEmpty && overdue.isEmpty {
                        let queryEmpty = hubSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if queryEmpty && selectedType != .ricorrenti, let onAdd {
                            GuideEmptyStateView(
                                title: GuideL10n.string("guide_empty_mov_title", fallback: "Nessun movimento"),
                                bodyText: GuideL10n.string("guide_empty_mov_body", fallback: "Spese, entrate e trasferimenti appariranno qui, giorno per giorno."),
                                primaryTitle: GuideL10n.string("guide_empty_add_cta", fallback: "Aggiungi"),
                                primaryAction: onAdd,
                                primaryIdentifier: "movements_empty_add"
                            )
                            .padding(.top, DS.Space.xl)
                            Spacer()
                        } else {
                            EmptyStateView(
                                icon: queryEmpty ? "tray" : "magnifyingglass",
                                title: queryEmpty ? "Nessun movimento" : "Nessun risultato",
                                subtitle: !queryEmpty
                                    ? "Nessun movimento corrisponde alla ricerca."
                                    : selectedType == .ricorrenti
                                        ? "Nessuna serie programmata in questo mese."
                                        : "I movimenti di questo periodo appariranno qui."
                            )
                            Spacer()
                        }
                    } else {
                        GuideInlineTipSlot(id: .t04Movements, condition: all.count >= 3)
                            .padding(.horizontal, 16)
                            .padding(.top, DS.Space.xs)
                            .padding(.bottom, DS.Space.xs)
                        movementList(currentList, virtual: virtual, overdue: overdue, transfers: transfers)
                    }
                }
            }
            .background(DS.paper)
            .navigationTitle("Movimenti")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: hubSearchQuery) { _, v in
                isSearchActive?.wrappedValue = !v.isEmpty || searchFocused
            }
            .onChange(of: searchFocused)  { _, f in isSearchActive?.wrappedValue = f || !hubSearchQuery.isEmpty }
            .onChange(of: selectedType) { _, type in
                if type != .fisse { fixedDirection = nil }
            }
            .onChange(of: ShortcutRouter.shared.pending, initial: true) { _, _ in
                applyShortcut()
            }
            .sheet(item: $editing) { tx in
                AddTransactionView(editing: tx)
                    .navigationTransition(.zoom(sourceID: tx.id, in: rowZoom))
            }
            .sheet(item: $recurrenceSelection) { RecurrenceEditorView(selection: $0) }
            .sheet(item: $transferEditing) { AddTransferView(editing: $0) }
            .sheet(isPresented: $showAdvancedFilter) { advancedFilterSheet }
            .tint(DS.ink)
            .themedNavBar()
            .sheet(isPresented: $showSettings) { SettingsView() }
            .navigationDestination(item: $selectedSplitId) { splitId in
                SplitDetailView(splitId: splitId)
            }
            .navigationDestination(isPresented: $showSplitPeople) {
                SplitPeopleView(onSelectSplit: { selectedSplitId = $0 })
            }
            .onChange(of: selectedSplitId != nil || showSplitPeople) { _, active in
                isSplitDetailPresented?.wrappedValue = active
            }
            .onChange(of: requestedFilter?.wrappedValue, initial: true) { _, requested in
                guard let requested else { return }
                hubSearchQuery = ""
                creditSegment = .open
                selectedType = requested
                requestedFilter?.wrappedValue = nil
            }
            .sheet(item: $markingTransaction) { MarkForReimbursementSheet(transaction: $0) }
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
                    let rowLookup = SplitDeletion.makeRowLookup(splits: splits, payments: splitPayments, transactions: all)
                    postponingTransaction = nil
                    requestDelete(tx, rowLookup: rowLookup)
                }
                .accessibilityIdentifier("btn_postponeDelete")
                Button("Annulla", role: .cancel) { postponingTransaction = nil }
            } message: { tx in
                Text(String(format: NSLocalizedString("postpone_alert_message", value: "Cosa vuoi fare con «%@»?", comment: ""), tx.name))
            }
            .sheet(item: $reschedulingTransaction) { tx in
                RescheduleDateSheet(transactionName: tx.name, originalDate: tx.date, today: projectionDay) { newDate in
                    guard FullAccessGate.allowWrite() else { return }
                    tx.date = newDate
                    tx.isDone = false
                    context.safeSave()
                    AccountBalanceCache.shared.invalidateAll()
                }
            }
            .splitDeletionDialogs(
                pending: $pendingSplitDeletion,
                splits: splits,
                payments: splitPayments,
                transactions: all,
                hideBalance: hideBalance
            )
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { projectionDay = Calendar.current.startOfDay(for: Date()) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                projectionDay = Calendar.current.startOfDay(for: Date())
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                projectionDay = Calendar.current.startOfDay(for: Date())
            }
        }
    }

    // MARK: - Search bar

    // MARK: - Scorciatoie dalla barra

    private func applyShortcut() {
        guard let shortcut = ShortcutRouter.shared.take([.search, .toConfirm, .reimburse, .fixedExpenses, .fixedIncome]) else { return }
        selectedSplitId = nil
        showSplitPeople = false
        hubSearchQuery = ""
        selectedCat = ""
        switch shortcut {
        case .search:
            selectedType = .tutti
            Task { @MainActor in
                // La scheda deve essere a schermo perché la tastiera si apra.
                try? await Task.sleep(for: .milliseconds(350))
                searchFocused = true
            }
        case .toConfirm:
            selectedType = .tutti
            selectedMonth = Date()
        case .reimburse:
            creditSegment = .open
            selectedType = .daRimborsare
        case .fixedExpenses, .fixedIncome:
            // Stesso perimetro della Home: tutto il mese corrente, senza altri filtri.
            selectedMonth = Date()
            filterMinAmount = ""
            filterMaxAmount = ""
            filterUseCustomDates = false
            selectedType = .fisse
            fixedDirection = shortcut == .fixedExpenses ? .uscita : .entrata
        default:
            break
        }
    }

    private func fixedDirectionChip(_ direction: TransactionType) -> some View {
        Button {
            haptic(.soft)
            fixedDirection = nil
        } label: {
            HStack(spacing: DS.Space.xs) {
                Text(direction == .uscita ? "Spese fisse" : "Entrate fisse")
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(DS.accentSoft, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .accessibilityIdentifier("chip_fixedDirection")
    }

    private func searchField(_ text: Binding<String>, identifier: String) -> some View {
        TransactionsSearchField(text: text, identifier: identifier)
    }

    // MARK: - Presentation

    private var typeChips: some View {
        TransactionsTypeChips(
            typeChipHeight: typeChipHeight,
            selectedType: $selectedType,
            showsReimbursements: !splits.isEmpty
        )
    }

    private var secondaryChips: some View {
        TransactionsSecondaryChips(
            selectedMonth: $selectedMonth, selectedCat: $selectedCat,
            sortSpec: $sortSpec,
            showAdvancedFilter: $showAdvancedFilter,
            filterMinAmount: $filterMinAmount, filterMaxAmount: $filterMaxAmount,
            filterUseCustomDates: $filterUseCustomDates, categories: categories,
            recentMonths: recentMonths, secondaryChipHeight: secondaryChipHeight,
            activeAdvancedFilterCount: activeAdvancedFilterCount,
            activeFilterSummaryLabel: activeFilterSummaryLabel
        )
    }

    /// Filtro «Da rimborsare» (S-80 §6.2, mockup 10): stessi dati dell'indice usato dalle righe.
    private var reimbursementsFilter: some View {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: all,
            currencyCode: currencyCode
        )
        let expenseIds = Set(splitIndex.primarySplitIdByExpenseId.keys)
        let expensesById = Dictionary(
            all.lazy.filter { expenseIds.contains($0.id) }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let rowLookup = SplitDeletion.makeRowLookup(splits: splits, payments: splitPayments, transactions: all)
        return SplitCreditsFilterView(
            splitIndex: splitIndex,
            expensesById: expensesById,
            query: hubSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines),
            hideBalance: hideBalance,
            segment: $creditSegment,
            onSelectSplit: { selectedSplitId = $0 },
            onShowPeople: { showSplitPeople = true },
            onEdit: { editing = $0 },
            onDelete: { requestDelete($0, rowLookup: rowLookup) },
            onToggleDone: { tx in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    toggleTransferOrFixed(tx)
                }
            }
        )
    }

    private var activeFilterSummaryLabel: String {
        let hasMin = !filterMinAmount.isEmpty
        let hasMax = !filterMaxAmount.isEmpty
        if hasMin && !hasMax && !filterUseCustomDates {
            return "≥ \(filterMinAmount) \(Double.currencySymbol)"
        } else if !hasMin && hasMax && !filterUseCustomDates {
            return "≤ \(filterMaxAmount) \(Double.currencySymbol)"
        } else if hasMin && hasMax && !filterUseCustomDates {
            return "\(filterMinAmount)–\(filterMaxAmount) \(Double.currencySymbol)"
        } else {
            return String(format: String(localized: "Filtri (%lld)"), activeAdvancedFilterCount)
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return NSLocalizedString("Oggi", comment: "") }
        if Calendar.current.isDateInYesterday(day) { return NSLocalizedString("Ieri", comment: "") }
        return day.dayMonthFormatted
    }

    private func groupHeader(
        _ title: String,
        items: [MovementListItem],
        splitIndex: SplitIndex,
        planned: Bool = false
    ) -> some View {
        HStack {
            Text(title)
                .font(DS.Typo.secondary)
                .fontWeight(.semibold)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            Spacer(minLength: DS.Space.s)
            Text(money(items.reduce(Decimal.zero) { $0 + $1.signedStatsAmount(using: splitIndex) }))
                .font(DS.Typo.rowAmount)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(planned ? DS.plannedText : DS.smoke)
        .textCase(nil)
        .padding(.top, DS.Space.s)
        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 6, trailing: 4))
    }

    /// «Oscura importi» vale per tutta la lista, come per gli ultimi movimenti in Home (S-86).
    private func money(_ value: Decimal) -> String { value.currencyFormatted(hidden: hideBalance) }

    private var overduePlanned: [Transaction] {
        overdueCache.list(
            from: all,
            relativeTo: projectionDay,
            selectedMonth: selectedMonth,
            searchQuery: hubSearchQuery,
            useCustomDates: filterUseCustomDates,
            filter: selectedType,
            selectedCategory: selectedCat,
            minAmountText: filterMinAmount,
            maxAmountText: filterMaxAmount,
            rules: rules,
            delay: OverdueConfirmDelay.from(raw: overdueDelayRaw)
        )
    }

    private func movementList(_ snapshot: [Transaction], virtual: [Occurrence], overdue: [Transaction], transfers: TransferPresentation.Index) -> some View {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: all,
            currencyCode: currencyCode
        )
        let rowLookup = SplitDeletion.makeRowLookup(
            splits: splits,
            payments: splitPayments,
            transactions: all
        )
        let layout = MovementListLayout.make(real: snapshot, virtual: virtual, isFutureMonth: isFutureMonth)
        let totals = MovementSectionTotals.compute(real: snapshot, virtual: virtual, splitIndex: splitIndex)
        let ruleIDs = Set(rules.map { $0.id.uuidString })
        let firstMovementAnchorID: MovementListItem.ID? = layout.planned.first?.id ?? layout.days.first?.items.first?.id
        return List {
            if !overdue.isEmpty {
                Section {
                    ForEach(overdue) { t in
                        overdueRow(t, rowLookup: rowLookup, isFirst: t.id == overdue.first?.id, isLast: t.id == overdue.last?.id)
                    }
                } header: {
                    OverduePlannedHeader(count: overdue.count, isCompactHeader: true)
                        .textCase(nil)
                        .padding(.top, DS.Space.s)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 6, trailing: 4))
                }
                .listSectionSeparator(.hidden)
            }
            if !layout.planned.isEmpty {
                Section {
                    ForEach(layout.planned) { item in
                        listItemRow(item, ruleIDs: ruleIDs, splitIndex: splitIndex, rowLookup: rowLookup, transfers: transfers, isFirst: item.id == layout.planned.first?.id, isLast: item.id == layout.planned.last?.id, isTourAnchor: item.id == firstMovementAnchorID)
                    }
                } header: {
                    groupHeader(NSLocalizedString("In arrivo · pianificati", comment: ""), items: layout.planned, splitIndex: splitIndex, planned: true)
                }
                .listSectionSeparator(.hidden)
            }
            if sortSpec.key == .date {
                let orderedDays = sortSpec.isDefault
                    ? layout.days
                    : ListSorting.sortDayGroups(layout.days, ascending: sortSpec.ascending)
                ForEach(orderedDays, id: \.day) { group in
                    Section {
                        ForEach(group.items) { item in
                            listItemRow(item, ruleIDs: ruleIDs, splitIndex: splitIndex, rowLookup: rowLookup, transfers: transfers, isFirst: item.id == group.items.first?.id, isLast: item.id == group.items.last?.id, isTourAnchor: item.id == firstMovementAnchorID)
                        }
                    } header: {
                        groupHeader(dayTitle(group.day), items: group.items, splitIndex: splitIndex)
                    }
                    .listSectionSeparator(.hidden)
                }
            } else {
                let flatItems = ListSorting.sortMovementItems(layout.days.flatMap(\.items), by: sortSpec)
                if !flatItems.isEmpty {
                    Section {
                        ForEach(flatItems) { item in
                            listItemRow(item, ruleIDs: ruleIDs, splitIndex: splitIndex, rowLookup: rowLookup, transfers: transfers, isFirst: item.id == flatItems.first?.id, isLast: item.id == flatItems.last?.id, isTourAnchor: item.id == flatItems.first?.id)
                        }
                    } header: {
                        groupHeader("\(sortSpec.key.localizedTitle) \(sortSpec.ascending ? "↑" : "↓")", items: flatItems, splitIndex: splitIndex)
                    }
                    .listSectionSeparator(.hidden)
                }
            }
            if !snapshot.isEmpty || !virtual.isEmpty {
                Section {
                    MovementTotalsBlock(filter: selectedType, totals: totals, hidden: hideBalance)
                        .listRowInsets(EdgeInsets(top: DS.Space.s, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .listSectionSeparator(.hidden)
            }
            Section {
                Color.clear.frame(height: 100)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.grouped)
        .listSectionSpacing(DS.Space.m)
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .trailRefresh { await SyncService.shared.manualRefresh(context: context) }
    }

    @ViewBuilder
    private func overdueRow(_ t: Transaction, rowLookup: SplitDeletion.RowLookup, isFirst: Bool, isLast: Bool) -> some View {
        OverduePlannedRow(
            transaction: t,
            formattedAmount: money(t.amount),
            compact: true,
            onEdit: {
                FullAccessGate.run {
                    if let selection = RecurrenceSelection.resolve(t, rules: rules) {
                        recurrenceSelection = selection
                    } else {
                        editing = t
                    }
                }
            },
            onConfirm: {
                haptic(.soft)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    toggleTransferOrFixed(t)
                }
            },
            onPostpone: {
                haptic(.soft)
                FullAccessGate.run { postponingTransaction = t }
            }
        )
        .padding(.horizontal, 14)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 14 }
        .listRowInsets(EdgeInsets())
        .listRowBackground(OverduePlannedCardBackground(isFirst: isFirst, isLast: isLast))
        .listRowSeparatorTint(DS.divider)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                haptic(.soft)
                FullAccessGate.run {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        toggleTransferOrFixed(t)
                    }
                }
            } label: {
                Label("Conferma", systemImage: "checkmark")
            }
            .tint(DS.planned)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                haptic(.soft)
                FullAccessGate.run {
                    postponingTransaction = t
                }
            } label: {
                Label("Rimanda", systemImage: "clock")
            }
            .tint(DS.smoke)
        }
    }

    @ViewBuilder
    private func listItemRow(_ item: MovementListItem, ruleIDs: Set<String>, splitIndex: SplitIndex, rowLookup: SplitDeletion.RowLookup, transfers: TransferPresentation.Index, isFirst: Bool, isLast: Bool, isTourAnchor: Bool = false) -> some View {
        switch item {
        case .real(let t):
            swipeableRow(t, ruleIDs: ruleIDs, splitIndex: splitIndex, rowLookup: rowLookup, transfer: transfers.presentation(for: t), isFirst: isFirst, isLast: isLast, isTourAnchor: isTourAnchor)
        case .virtual(let occ):
            virtualCell(occ)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 14 }
                .listRowInsets(EdgeInsets())
                .listRowBackground(
                    UnevenRoundedRectangle(
                        topLeadingRadius: isFirst ? 18 : 0,
                        bottomLeadingRadius: isLast ? 18 : 0,
                        bottomTrailingRadius: isLast ? 18 : 0,
                        topTrailingRadius: isFirst ? 18 : 0
                    ).fill(DS.surface)
                )
                .listRowSeparatorTint(DS.divider)
        }
    }

    @ViewBuilder
    private func virtualCell(_ occ: Occurrence) -> some View {
        let row = MovementRow(
            name: occ.name,
            metadata: [NSLocalizedString(occ.isFixed ? "Fissa" : occ.category, comment: ""), occ.date.dayMonthFormatted]
                .filter { !$0.isEmpty }.joined(separator: " · "),
            amount: money(occ.amount),
            categoryName: occ.category,
            categorySymbol: occ.categoryIcon.isEmpty ? DS.categoryIcon(for: occ.category) : occ.categoryIcon,
            kind: TransactionType(rawValue: occ.type) == .entrata ? .income : .expense,
            isPlanned: true,
            compact: true,
            isRecurring: true
        )
        .padding(.horizontal, 14)
        .contentShape(Rectangle())

        if selectedType == .ricorrenti {
            Button {
                if let rule = rules.first(where: { $0.id == occ.ruleId }) {
                    recurrenceSelection = RecurrenceSelection(rule: rule, occurrence: occ)
                }
            } label: {
                row
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("editRecurrence_\(occ.name)")
            .accessibilityValue(Text("Pianificato"))
        } else {
            row
                .accessibilityIdentifier("virtualRow_\(occ.id.uuidString)")
                .accessibilityValue(Text("Pianificato"))
                .onTapGesture {
                    if let rule = rules.first(where: { $0.id == occ.ruleId }) {
                        recurrenceSelection = RecurrenceSelection(rule: rule, occurrence: occ)
                    }
                }
        }
    }

    // MARK: - Advanced filter sheet

    private var advancedFilterSheet: some View {
        TransactionsAdvancedFilterSheet(
            filterMinAmount: $filterMinAmount, filterMaxAmount: $filterMaxAmount,
            filterUseCustomDates: $filterUseCustomDates,
            filterFromDate: filterFromBinding, filterToDate: filterToBinding,
            showAdvancedFilter: $showAdvancedFilter,
            activeAdvancedFilterCount: activeAdvancedFilterCount
        )
    }

    // MARK: - Transaction cell

    private func formattedMoney(_ value: Decimal) -> String {
        hideBalance ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    @ViewBuilder
    private func transactionCell(_ t: Transaction, ruleIDs: Set<String>, splitIndex: SplitIndex, rowLookup: SplitDeletion.RowLookup, transfer: TransferPresentation?) -> some View {
        let splitPresentation = MovementRow.SplitPresentation.make(
            for: t,
            splitIndex: splitIndex,
            money: formattedMoney
        )
        let metadata: String = {
            if let transfer { return transfer.route }
            if let splitResult = splitIndex.splitResult(forExpenseId: t.id), splitResult.isValid {
                if splitResult.status == .archived {
                    return NSLocalizedString("Archiviato", comment: "Archived")
                }
                if t.isDone {
                    return NSLocalizedString(t.category, comment: "")
                }
                return [NSLocalizedString(t.isFixed ? "Fissa" : t.category, comment: ""), t.date.dayMonthFormatted]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
            if let outcome = splitIndex.reimbursementOutcome(for: t.id) {
                let excessPart = outcome.excess > 0
                    ? String(format: NSLocalizedString("split_row_excess", comment: "excess X"), formattedMoney(outcome.excess))
                    : ""
                return [t.account?.name ?? "", excessPart]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
            return (t.isDone
                ? [NSLocalizedString(t.category, comment: ""), t.account?.name ?? ""]
                : [NSLocalizedString(t.isFixed ? "Fissa" : t.category, comment: ""), t.date.dayMonthFormatted])
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }()
        let row = MovementRow(
            name: transfer?.title ?? t.name,
            metadata: metadata,
            amount: money(t.amount),
            categoryName: transfer == nil ? t.category : "",
            categorySymbol: transfer == nil ? OverduePlannedMovements.resolvedCategorySymbol(for: t) : "arrow.left.arrow.right",
            kind: t.isTransfer ? .transfer : t.transactionType == .entrata ? .income : .expense,
            isPlanned: !t.isDone,
            compact: true,
            isRecurring: ruleIDs.contains(t.templateId),
            splitPresentation: splitPresentation,
            createdAt: t.createdAt
        )
        .padding(.horizontal, 14)
        .contentShape(Rectangle())

        Group {
            if selectedType == .ricorrenti {
                Button {
                    if let selection = RecurrenceSelection.resolve(t, rules: rules) {
                        recurrenceSelection = selection
                    }
                } label: {
                    row
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("editRecurrence_\(t.name)")
                .accessibilityValue(Text(t.isDone ? "Fatto" : "Pianificato"))
            } else {
                row
                    .accessibilityIdentifier("txRow_\(t.id.uuidString)")
                    .accessibilityValue(Text(t.isDone ? "Fatto" : "Pianificato"))
                    .onTapGesture {
                        GuideStore.shared.tips.recordAction(.interactedMovementRow)
                        // I trasferimenti sono 2 transazioni collegate (transferGroupId): l'editor
                        // generico modificherebbe solo una delle due gambe, disallineando i saldi
                        // dei due conti coinvolti — per questo usano AddTransferView (che aggiorna
                        // entrambe le gambe) invece dell'editor generico.
                        if t.isTransfer {
                            if transfer?.debit != nil && transfer?.credit != nil { transferEditing = t }
                        } else if let splitId = rowLookup.detailTarget(for: t, splitIndex: splitIndex) {
                            selectedSplitId = splitId
                        } else if let selection = RecurrenceSelection.resolve(t, rules: rules) {
                            FullAccessGate.run { recurrenceSelection = selection }
                        } else {
                            FullAccessGate.run { editing = t }
                        }
                    }
            }
        }
        // long press → modifica/elimina, + interrompi ricorrenza da qualunque occorrenza della serie
        .matchedTransitionSource(id: t.id, in: rowZoom)
        .contextMenu {
            if !t.isTransfer && RecurrenceSelection.resolve(t, rules: rules) == nil {
                Button {
                    haptic(.soft)
                    FullAccessGate.run { editing = t }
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
                .accessibilityIdentifier("btn_markForReimbursement")
            }
            RecurrenceContextMenu(transaction: t, rules: rules, onSelect: { recurrenceSelection = $0 }) {
                haptic(.medium)
                FullAccessGate.run {
                    requestDelete(t, rowLookup: rowLookup)
                }
            }
        }
    }

    // MARK: - Riga con swipe actions (riusata da tutte le sezioni)

    @ViewBuilder
    private func swipeableRow(_ t: Transaction, ruleIDs: Set<String>, splitIndex: SplitIndex, rowLookup: SplitDeletion.RowLookup, transfer: TransferPresentation?, isFirst: Bool, isLast: Bool, isTourAnchor: Bool = false) -> some View {
        let canToggle = (!t.isTransfer || (transfer?.debit != nil && transfer?.credit != nil)) &&
            SwipeRules.canToggleDone(
                isFixed: t.isFixed,
                isDone: t.isDone,
                isFutureDate: AddTransactionView.isFutureDate(t.date)
            )
        let swipeSpec = SwipeRules.movementSpec(
            canToggleDone: canToggle,
            isDone: t.isDone,
            canMarkForReimbursement: splitIndex.canMarkForReimbursement(t)
        )
        transactionCell(t, ruleIDs: ruleIDs, splitIndex: splitIndex, rowLookup: rowLookup, transfer: transfer)
            .modifier(ConditionalGuideAnchor(enabled: isTourAnchor, id: .movementsFirstRow, cornerRadius: 18, padding: 4, lockHorizontal: true))
            .alignmentGuide(.listRowSeparatorLeading) { _ in 14 }
            .listRowInsets(EdgeInsets())
            .listRowBackground(
                UnevenRoundedRectangle(
                    topLeadingRadius: isFirst ? 18 : 0,
                    bottomLeadingRadius: isLast ? 18 : 0,
                    bottomTrailingRadius: isLast ? 18 : 0,
                    topTrailingRadius: isFirst ? 18 : 0
                ).fill(DS.surface)
            )
            .listRowSeparatorTint(DS.divider)
            .swipeActions(
                edge: SwipeRules.primaryEdge.horizontalEdge,
                allowsFullSwipe: swipeSpec.leading.first?.allowsFullSwipe ?? true
            ) {
                ForEach(Array(swipeSpec.leading.enumerated()), id: \.offset) { _, desc in
                    switch desc.action {
                    case .confirm, .markPlanned:
                        Button {
                            haptic(.soft)
                            FullAccessGate.run {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    toggleTransferOrFixed(t)
                                }
                            }
                        } label: {
                            Label(
                                desc.action == .markPlanned ? "Pianificato" : "Conferma",
                                systemImage: desc.systemImage
                            )
                        }
                        .tint(desc.tone.tintColor)
                    case .markForReimbursement:
                        Button {
                            haptic(.soft)
                            FullAccessGate.run { markingTransaction = t }
                        } label: {
                            Label("Segna come da rimborsare", systemImage: desc.systemImage)
                        }
                        .tint(desc.tone.tintColor)
                        .accessibilityIdentifier("btn_swipeMarkForReimbursement")
                    case .delete:
                        EmptyView()
                    }
                }
            }
            .swipeActions(
                edge: SwipeRules.deleteEdge.horizontalEdge,
                allowsFullSwipe: SwipeRules.deleteAllowsFullSwipe
            ) {
                ForEach(Array(swipeSpec.trailing.enumerated()), id: \.offset) { _, desc in
                    switch desc.action {
                    case .delete:
                        // R-09: ogni eliminazione passa per l'alert di conferma (niente role: .destructive sullo swipe).
                        Button {
                            haptic(.medium)
                            GuideStore.shared.tips.recordAction(.interactedMovementRow)
                            if GuideStore.shared.currentStep?.expectedGesture == .swipeMovementLeft {
                                GuideStore.shared.handleInteractiveGesture(.swipeMovementLeft)
                            } else {
                                FullAccessGate.run {
                                    requestDelete(t, rowLookup: rowLookup)
                                }
                            }
                        } label: {
                            Label("Elimina", systemImage: desc.systemImage)
                        }
                        // Senza tint esplicito eredita l'ambient .tint(DS.ink) impostato più
                        // sotto sul NavigationStack (fix del tint verde di sistema iOS 26) —
                        // DS.ink è quasi bianco in tema scuro, quindi lo sfondo dello swipe
                        // "Elimina" diventava bianco con l'icona scura invece che rosso.
                        .tint(desc.tone.tintColor)
                        .accessibilityIdentifier("btn_deleteTransaction")
                    case .confirm, .markPlanned, .markForReimbursement:
                        EmptyView()
                    }
                }
            }
    }

    // MARK: - Helpers

    private func toggleTransferOrFixed(_ t: Transaction) {
        guard FullAccessGate.allowWrite() else { return }
        let pair = TransferPresentation.pairedLeg(of: t, in: all)
        guard !t.isTransfer || pair != nil else { return }
        let newValue = !t.isDone
        let saved = withAnimation(Motion.draw) {
            t.isDone = newValue
            pair?.isDone = newValue
            return context.safeSave()
        }
        if saved, newValue { NotificationCenter.default.post(name: .movementSaved, object: "paid") }
    }

    private func requestDelete(_ t: Transaction, rowLookup: SplitDeletion.RowLookup) {
        if let selection = RecurrenceSelection.resolve(t, rules: rules) {
            recurrenceSelection = selection
            return
        }
        if let pairedID = TransferPresentation.pairedLeg(of: t, in: all)?.id {
            pendingDelete = .transfer(t, allTransactions: all, hideBalance: hideBalance) {
                guard TransferPresentation.pairedLeg(of: t, in: all)?.id == pairedID else { return }
                deleteTransactionOrPair(t)
            }
            return
        }
        if rowLookup.requiresConfirmation(for: t.id) {
            deleteTransactionOrPair(t)
            return
        }
        pendingDelete = .transaction(t, hideBalance: hideBalance) {
            guard TransferPresentation.pairedLeg(of: t, in: all) == nil else { return }
            deleteTransactionOrPair(t)
        }
    }

    private func deleteTransactionOrPair(_ t: Transaction) {
        if let selection = RecurrenceSelection.resolve(t, rules: rules) {
            recurrenceSelection = selection
            return
        }
        SplitDeletion.requestOrDeleteTransaction(
            t,
            splits: splits,
            payments: splitPayments,
            transactions: all,
            currencyCode: currencyCode,
            context: context,
            pendingConfirmation: $pendingSplitDeletion
        )
    }
}
