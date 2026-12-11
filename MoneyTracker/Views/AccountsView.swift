import SwiftUI
import SwiftData

struct AccountsView: View {
    @Query(sort: [SortDescriptor(\Account.createdAt), SortDescriptor(\Account.name)]) private var accounts: [Account]
    @Query private var transactions: [Transaction]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var showAdd: Bool
    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"
    @AppStorage(SplitPreferences.includeInForecastKey) private var includeSplitsInForecast: Bool = true
    @AppStorage(AccountsTabOrderState.storageKey) private var accountsOrderJSON: String = ""
    @State private var editing: Account?           = nil
    @State private var showSettings               = false
    @State private var showOrderSheet             = false
    @State private var accountToDelete: Account?  = nil
    @State private var showArchived = false
    @State private var projectionDay = Calendar.current.startOfDay(for: Date())
    @State private var expectedBalanceCache = MonthlyPlannedBalance.Cache()
    @State private var splitIndexCache = SplitIndexCache()
    private var partitioned: (active: [Account], archived: [Account]) {
        var active:   [Account] = []
        var archived: [Account] = []
        for acc in accounts {
            if acc.isArchived { archived.append(acc) } else { active.append(acc) }
        }
        return (active, archived)
    }

    private var active:   [Account] { partitioned.active }
    private var archived: [Account] { partitioned.archived }

    private var included: [Account] { active.filter { !$0.isExcludedFromTotal } }
    private var excluded: [Account] { active.filter {  $0.isExcludedFromTotal } }

    private var totalCurrent: Decimal { included.reduce(0) { $0 + $1.currentBalance } }

    private func refreshProjectionDay() {
        projectionDay = Calendar.current.startOfDay(for: Date())
    }

    @ViewBuilder
    private func activeAccountListRow(
        _ acc: Account,
        index: Int,
        count: Int,
        expectedByID: [PersistentIdentifier: Decimal],
        isTourAnchor: Bool = false
    ) -> some View {
        let swipeSpec = SwipeRules.accountSpec(isArchived: acc.isArchived)
        AccountRow(
            account: acc,
            expectedBalance: expectedByID[acc.persistentModelID],
            hidden: hideBalance
        )
        .modifier(ConditionalGuideAnchor(enabled: isTourAnchor, id: .accountsFirstRow, cornerRadius: 18, padding: 4, lockHorizontal: true))
        .contentShape(Rectangle())
        .accessibilityIdentifier("accountRow_\(acc.name)")
        .onTapGesture {
            GuideStore.shared.tips.recordAction(.interactedAccountRow)
            FullAccessGate.run { editing = acc }
        }
        // S-91u: swipe centralizzato via SwipeRules, uniforme a Movimenti (sinistra = Elimina con conferma,
        // senza full swipe né role .destructive; nessuno swipe a destra; tap = Modifica; pressione lunga = menu).
        .swipeActions(
            edge: SwipeRules.deleteEdge.horizontalEdge,
            allowsFullSwipe: SwipeRules.deleteAllowsFullSwipe
        ) {
            ForEach(Array(swipeSpec.trailing.enumerated()), id: \.offset) { _, desc in
                switch desc.action {
                case .delete:
                    Button {
                        haptic(.medium)
                        GuideStore.shared.tips.recordAction(.interactedAccountRow)
                        if GuideStore.shared.currentStep?.expectedGesture == .swipeAccountLeft {
                            GuideStore.shared.handleInteractiveGesture(.swipeAccountLeft)
                        } else {
                            FullAccessGate.run { accountToDelete = acc }
                        }
                    } label: {
                        Label("Elimina", systemImage: desc.systemImage)
                    }
                    .tint(desc.tone.tintColor)
                    .accessibilityIdentifier("btn_deleteAccount")
                }
            }
        }
        .contextMenu {
            Button {
                haptic(.soft)
                FullAccessGate.run { editing = acc }
            } label: {
                Label("Modifica", systemImage: "pencil")
            }.accessibilityIdentifier("account_edit")
            Button {
                FullAccessGate.run {
                    acc.isExcludedFromTotal.toggle()
                    context.safeSave()
                }
            } label: {
                Label(
                    acc.isExcludedFromTotal ? "Includi nel totale" : "Escludi dal totale",
                    systemImage: acc.isExcludedFromTotal ? "eye" : "eye.slash"
                )
            }.accessibilityIdentifier("account_exclude")
            Button {
                FullAccessGate.run {
                    acc.isArchived = true
                    context.safeSave()
                }
            } label: {
                Label("Archivia", systemImage: "archivebox")
            }.accessibilityIdentifier("account_archive")
            Divider()
            Button(role: .destructive) {
                accountToDelete = acc
            } label: {
                Label("Elimina", systemImage: "trash")
            }
        }
        .listRowBackground(
            UnevenRoundedRectangle(
                topLeadingRadius: index == 0 ? 20 : 0,
                bottomLeadingRadius: index == count - 1 ? 20 : 0,
                bottomTrailingRadius: index == count - 1 ? 20 : 0,
                topTrailingRadius: index == 0 ? 20 : 0
            ).fill(DS.surface).padding(.horizontal, 16)
        )
        .listRowSeparator(index == count - 1 ? .hidden : .visible)
        .listRowSeparatorTint(DS.divider)
        .listRowInsets(EdgeInsets(top: 0, leading: 30, bottom: 0, trailing: 30))
    }

    var body: some View {
        let expectedByID = expectedBalanceCache.expectedByAccountID(for: accounts, day: projectionDay)
        let baseTotalFuture = included.reduce(Decimal(0)) { $0 + (expectedByID[$1.persistentModelID] ?? $1.currentBalance) }
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let forecast = SplitConsumers.forecastWithCredits(
            baseExpected: baseTotalFuture,
            splitIndex: splitIndex,
            includedAccountIds: Set(included.map(\.id)),
            projectionDay: projectionDay,
            includeInForecast: includeSplitsInForecast
        )
        let totalFuture = forecast.totalExpected
        let appliedCredits = forecast.appliedCredits
        NavigationStack {
            List {
                let headerStack = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s))
                    : AnyLayout(HStackLayout())
                headerStack {
                    Text("Conti").font(DS.Typo.screenTitle).tracking(DS.Typo.screenTitleTracking)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    HStack(spacing: 0) {
                    GuideHelpButton(map: .accounts, identifier: "btn_accountsMapHelp")
                    if !active.isEmpty || !archived.isEmpty {
                        Button { showOrderSheet = true } label: {
                            Image(systemName: "arrow.up.arrow.down").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(NSLocalizedString("account_order_title", value: "Ordina conti", comment: "Order accounts")))
                        .accessibilityIdentifier("btn_accountsOrder")
                        .guideAnchor(.accountsOrderButton, cornerRadius: 12, padding: 4)
                    }
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Impostazioni")
                    }
                }
                .foregroundStyle(DS.ink)
                .listRowBackground(DS.paper).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 18, trailing: 20))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Patrimonio totale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                    Text(hideBalance ? "• • •" : totalCurrent.currencyFormatted)
                        .font(DS.Typo.heroAmountSm).tracking(DS.Typo.heroAmountSmTracking)
                        .foregroundStyle(DS.heroText).lineLimit(1).minimumScaleFactor(0.6)
                        .rollingNumber(totalCurrent)
                        .accessibilityIdentifier("accounts_total")
                        .accessibilityLabel(hideBalance ? String(localized: "Saldo nascosto") : totalCurrent.currencyFormatted)
                    Rectangle().fill(DS.heroDivider).frame(height: 1).padding(.top, 10)
                    HStack {
                        Text("A conti fatti").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                        Spacer(minLength: 8)
                        Text(hideBalance ? "• • •" : totalFuture.currencyFormatted)
                            .font(DS.Typo.rowAmount).foregroundStyle(DS.heroPlanned)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .rollingNumber(totalFuture)
                            .accessibilityIdentifier("accounts_expectedTotal")
                    }.padding(.top, 8)
                    if appliedCredits > 0 {
                        let creditText = hideBalance ? "• • •" : appliedCredits.currencyFormatted
                        HStack(spacing: 5) {
                            Image(systemName: "person.2.fill")
                                .scaledFont(size: 11)
                                .accessibilityHidden(true)
                            Text(String(format: NSLocalizedString("di cui %@ da recuperare", comment: "Accounts open credits subtitle"), creditText))
                                .font(DS.Typo.caption)
                                .monospacedDigit()
                        }
                        .foregroundStyle(DS.heroPlanned)
                        .padding(.top, 2)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("accounts_openCredits")
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 18)
                .background(DS.hero, in: RoundedRectangle(cornerRadius: 24))
                .guideAnchor(.accountsHeroCard, cornerRadius: 24, padding: 4)
                .listRowBackground(DS.paper).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 22, trailing: 16))

                if active.count >= 2 {
                    GuideInlineTipSlot(id: .t09Accounts, condition: active.count >= 2)
                        .listRowBackground(DS.paper)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 0, trailing: 16))
                }

                if active.isEmpty {
                    GuideEmptyStateView(
                        title: GuideL10n.string("guide_empty_accounts_title", fallback: "Parti dai tuoi conti"),
                        bodyText: GuideL10n.string("guide_empty_accounts_body", fallback: "Aggiungi ogni conto con il saldo vero: da lì il sentiero sa dove sei."),
                        primaryTitle: GuideL10n.string("guide_empty_accounts_cta", fallback: "Aggiungi conto"),
                        primaryAction: { FullAccessGate.run { showAdd = true } },
                        primaryIdentifier: "accounts_empty_cta"
                    )
                    .listRowBackground(DS.paper)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: DS.Space.xl, leading: DS.Layout.margin, bottom: 0, trailing: DS.Layout.margin))
                } else {
                    let orderState = AccountsTabOrderState.decode(from: accountsOrderJSON)
                    if orderState.mode == .flat {
                        let flatOrdered = AccountOrdering.orderList(
                            accounts: active,
                            sortMode: orderState.flatSortMode,
                            customIds: orderState.flatCustomIds,
                            id: { $0.id.uuidString },
                            name: { $0.name },
                            balance: { $0.currentBalance },
                            isExcluded: { $0.isExcludedFromTotal }
                        )
                        ForEach(Array(flatOrdered.enumerated()), id: \.element.id) { index, acc in
                            activeAccountListRow(acc, index: index, count: flatOrdered.count, expectedByID: expectedByID, isTourAnchor: index == 0)
                        }
                    } else {
                        let groups = AccountOrdering.orderedGroups(
                            activeAccounts: active,
                            state: orderState,
                            id: { $0.id.uuidString },
                            name: { $0.name },
                            group: { AccountCategoryGroup.group(for: $0.accountType) },
                            balance: { $0.currentBalance },
                            isExcluded: { $0.isExcludedFromTotal }
                        )
                        let firstGroupID = groups.first?.group.id
                        ForEach(groups, id: \.group.id) { item in
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.group.localizedTitle)
                                Spacer(minLength: 8)
                                Text(hideBalance ? "• • •" : item.accounts.filter { !$0.isExcludedFromTotal }
                                    .reduce(Decimal(0)) { $0 + $1.currentBalance }.currencyFormatted)
                                    .monospacedDigit().fixedSize(horizontal: true, vertical: false)
                            }
                            .font(DS.Typo.secondary).fontWeight(.semibold).foregroundStyle(DS.smoke)
                            .listRowBackground(DS.paper).listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: item.group.id == firstGroupID ? 0 : 18, leading: 20, bottom: 8, trailing: 20))
                            .accessibilityIdentifier("accountGroupHeader_\(item.group.rawValue)")
                            ForEach(Array(item.accounts.enumerated()), id: \.element.id) { index, acc in
                                activeAccountListRow(acc, index: index, count: item.accounts.count, expectedByID: expectedByID, isTourAnchor: item.group.id == firstGroupID && index == 0)
                            }
                        }
                    }
                }

                if !archived.isEmpty {
                    let orderState = AccountsTabOrderState.decode(from: accountsOrderJSON)
                    let orderedArchived = AccountOrdering.orderList(
                        accounts: archived,
                        sortMode: orderState.archivedSortMode,
                        customIds: orderState.archivedCustomIds,
                        id: { $0.id.uuidString },
                        name: { $0.name },
                        balance: { $0.currentBalance },
                        isExcluded: { $0.isExcludedFromTotal }
                    )
                    Button { showArchived.toggle() } label: {
                        HStack {
                            Text("Archiviati")
                            Spacer()
                            Text(orderedArchived.count, format: .number).monospacedDigit()
                            Image(systemName: showArchived ? "chevron.down" : "chevron.right")
                        }
                        .font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        .contentShape(Rectangle())
                        .overlay(RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(DS.filterBorder, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("accounts_archived")
                    .accessibilityValue(showArchived ? Text("Archiviati") : Text(orderedArchived.count, format: .number))
                    .listRowSeparator(.hidden).listRowBackground(DS.paper)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: showArchived ? 8 : 0, trailing: 16))
                    if showArchived {
                        ForEach(Array(orderedArchived.enumerated()), id: \.element.id) { index, acc in
                            AccountRow(
                                account: acc,
                                expectedBalance: expectedByID[acc.persistentModelID],
                                hidden: hideBalance
                            )
                                .contentShape(Rectangle())
                                .accessibilityIdentifier("accountRow_\(acc.name)")
                                .contextMenu {
                                    Button {
                                        FullAccessGate.run {
                                            acc.isArchived = false
                                            context.safeSave()
                                        }
                                    } label: {
                                        Label("Ripristina", systemImage: "arrow.uturn.left")
                                    }.accessibilityIdentifier("account_restore")
                                    Divider()
                                    Button(role: .destructive) {
                                        accountToDelete = acc
                                    } label: {
                                        Label("Elimina definitivamente", systemImage: "trash")
                                    }
                                }
                                .listRowBackground(
                                    UnevenRoundedRectangle(
                                        topLeadingRadius: index == 0 ? 20 : 0,
                                        bottomLeadingRadius: index == orderedArchived.count - 1 ? 20 : 0,
                                        bottomTrailingRadius: index == orderedArchived.count - 1 ? 20 : 0,
                                        topTrailingRadius: index == 0 ? 20 : 0
                                    ).fill(DS.surface).padding(.horizontal, 16)
                                )
                                .listRowSeparator(index == orderedArchived.count - 1 ? .hidden : .visible)
                                .listRowSeparatorTint(DS.divider)
                                .listRowInsets(EdgeInsets(top: 0, leading: 30, bottom: 0, trailing: 30))
                        }
                    }
                }
                Color.clear.frame(height: 100)
                    .listRowBackground(DS.paper).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 1)
            .scrollContentBackground(.hidden)
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .refreshable { await SyncService.shared.manualRefresh(context: context) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAdd) { AddAccountView() }
            .sheet(item: $editing)        { AddAccountView(editing: $0) }
            .themedNavBar()
            .task { await BankInboxViewModel.shared.reload() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    refreshProjectionDay()
                    Task { await BankInboxViewModel.shared.reload() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                refreshProjectionDay()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                refreshProjectionDay()
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onChange(of: GuideStore.shared.requestedEditFirstAccount) { _, shouldOpen in
                guard shouldOpen else { return }
                GuideStore.shared.requestedEditFirstAccount = false
                if let first = active.first {
                    editing = first
                } else {
                    GuideStore.shared.skipMissingAnchorIfNeeded(stepID: "4.1")
                }
            }
            .onChange(of: GuideStore.shared.requestedDismissSheetsToken) { _, _ in
                editing = nil
                showSettings = false
                showOrderSheet = false
            }
            .sheet(isPresented: $showOrderSheet) {
                AccountsOrderSheet(
                    activeAccounts: active,
                    archivedAccounts: archived,
                    hideBalance: hideBalance,
                    storedJSON: $accountsOrderJSON
                )
            }
            .deleteConfirmationAlert(Binding(
                get: {
                    guard let acc = accountToDelete else { return nil }
                    let impact = SplitDeletion.accountDeletionImpact(account: acc, splits: splits, payments: splitPayments)
                    return DeleteConfirmationItem.account(acc, splitImpact: impact) {
                        SplitDeletion.deleteAccount(acc, splits: splits, payments: splitPayments, context: context)
                        accountToDelete = nil
                    }
                },
                set: { if $0 == nil { accountToDelete = nil } }
            ))
        }
    }
}

// MARK: - Account Row

struct AccountRow: View {
    let account: Account
    var expectedBalance: Decimal? = nil
    var hidden: Bool = false
    @AppStorage private var thresholdString: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(account: Account, expectedBalance: Decimal? = nil, hidden: Bool = false) {
        self.account = account
        self.expectedBalance = expectedBalance
        self.hidden = hidden
        _thresholdString = AppStorage(wrappedValue: "0", "balanceThreshold_\(account.id.uuidString)")
    }

    private var threshold: Decimal { Decimal.parseAmount(thresholdString) ?? 0 }
    private var belowThreshold: Bool { !hidden && threshold > 0 && account.currentBalance < threshold }
    private var tint: CategoryTint {
        switch account.accountType {
        case .contanti, .investimento: return .violet
        case .carta: return .amber
        case .conto: return .green
        case .risparmio: return .blue
        }
    }
    private var icon: String {
        switch account.accountType {
        case .contanti: return "banknote"
        case .carta: return "creditcard"
        case .conto: return "building.columns"
        case .risparmio: return "tray.full"
        case .investimento: return "chart.line.uptrend.xyaxis"
        }
    }

    var body: some View {
        // Testi accessibili: icona, nome e importi si impilano (altrimenti «Girokonto» si spezza a metà parola).
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Image(systemName: icon).font(DS.Typo.rowName).foregroundStyle(account.isArchived ? DS.smoke : tint.foreground)
                .frame(width: 40, height: 40)
                .background(tint.background, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(account.name).font(DS.Typo.rowName).foregroundStyle(account.isArchived ? DS.smoke : DS.ink)
                }
                if account.isExcludedFromTotal {
                    Text("Escluso dal totale").font(DS.Typo.caption).foregroundStyle(DS.smoke)
                } else if belowThreshold {
                    Text(String(format: String(localized: "Sotto la soglia di %@"), threshold.currencyFormatted))
                        .font(DS.Typo.caption).fontWeight(.semibold).foregroundStyle(account.isArchived ? DS.smoke : DS.plannedText)
                } else {
                    Text(account.accountType.localizedName).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                }
                if BankFeatureFlags.genericNotificationsEnabled, !account.isArchived, account.accountType != .contanti {
                    let status = BankInboxViewModel.shared.snapshot.connectionStatus(
                        for: account.id, legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: account.id)
                    )
                    if status != .off { BankConnectionStatusLabel(status: status) }
                }
            }
            if !stacked { Spacer(minLength: 4) }
            VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                Text(hidden ? "• • •" : account.currentBalance.currencyFormatted)
                    .font(DS.Typo.rowAmount)
                    .accessibilityLabel(hidden ? String(localized: "Saldo nascosto") : account.currentBalance.currencyFormatted)
                    .foregroundStyle(account.isExcludedFromTotal || account.isArchived ? DS.smoke : DS.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .rollingNumber(account.currentBalance)
                let expected = expectedBalance ?? account.currentBalance
                if !hidden, abs(expected - account.currentBalance) > 0.001 {
                    Text("→ " + expected.currencyFormatted)
                        .font(DS.Typo.caption).foregroundStyle(account.isArchived ? DS.smoke : DS.plannedText)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }.layoutPriority(1)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Add / Edit Account

struct AddAccountView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allAccounts: [Account]

    var editing: Account? = nil

    @AppStorage("homeAccountOrderedShown") private var homeAccountOrderedShown: String = ""

    @State private var name:               String     = ""
    @State private var type:               AccountType = .conto
    @State private var balance:            String     = ""
    @State private var excludeFromTotal:   Bool       = false
    @State private var alertThresholdStr:  String     = ""   // soglia saldo basso (vuota = disabilitata)
    @State private var bankEdit: BankNotificationConnection?
    @State private var saving = false
    @State private var bankSaveFailed = false
    private enum BankCatalogRoute: String, Identifiable {
        case saved, draft
        var id: Self { self }
    }

    @State private var bankCatalog: BankCatalogRoute?
    @State private var draftAccountID = UUID()
    @State private var draftBankLinks: [BankAccountLink] = []
    @State private var walletEditEnabled: Bool? = nil
    @State private var walletCustomLast4: String = ""
    @State private var walletEnabled = false
    @State private var walletDigits: [String] = []
    @State private var walletMovedConflictDigits: Set<String> = []
    @State private var walletLoadedFromStore = false
    private var bankVM: BankInboxViewModel { .shared }

    private var otherWalletOwners: [String: (id: UUID, name: String)] {
        let currentId = editing?.id ?? draftAccountID
        var map: [String: (id: UUID, name: String)] = [:]
        for acc in allAccounts where !acc.isArchived && acc.accountType != .contanti && acc.id != currentId {
            for d in bankVM.snapshot.walletActiveDigits(for: acc.id) where !walletMovedConflictDigits.contains(d) {
                map[d] = (acc.id, acc.name)
            }
        }
        return map
    }

    private var savedWalletEnabled: Bool {
        guard let editing else { return false }
        return (bankVM.snapshot.associationEdges ?? []).contains {
            $0.accountId == editing.id && $0.kind == .walletCard && $0.enabled && ($0.state == .assumed || $0.state == .verified)
        }
    }

    private var walletEnabledBinding: Binding<Bool> {
        Binding(
            get: { walletEditEnabled ?? savedWalletEnabled },
            set: { walletEditEnabled = $0 }
        )
    }

    private var bankConnection: BankNotificationConnection {
        if let bankEdit { return bankEdit }
        guard let editing else { return BankNotificationConnection() }
        return bankVM.snapshot.connection(for: editing.id,
                                          legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: editing.id))
    }

    static func bankDraftsBlockSave(
        hasBankControls: Bool, hasDraftLinks: Bool, receptionEnabled: Bool, connectionEnabled: Bool
    ) -> Bool {
        hasBankControls && hasDraftLinks && (!receptionEnabled || !connectionEnabled)
    }

    private var bankDraftsBlockSave: Bool {
        Self.bankDraftsBlockSave(
            hasBankControls: type != .contanti && editing?.isArchived != true, // come la sezione banca e Android
            hasDraftLinks: !draftBankLinks.isEmpty,
            receptionEnabled: bankVM.snapshot.enabled,
            connectionEnabled: bankConnection.enabled
        )
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl) {

                    Text(editing == nil ? "Nuovo conto" : "Modifica conto")
                        .scaledFont(size: 28, weight: .semibold)
                        .foregroundStyle(DS.ink)

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "Tipo")
                        VStack(spacing: 0) {
                            ForEach(AccountType.allCases, id: \.self) { t in
                                Button { type = t } label: {
                                    HStack {
                                        Text(t.localizedName)
                                            .scaledFont(size: 15, weight: type == t ? .semibold : .regular)
                                            .foregroundStyle(DS.ink)
                                        Spacer()
                                        if type == t {
                                            Image(systemName: "checkmark")
                                                .scaledFont(size: 12)
                                                .foregroundStyle(DS.ink)
                                        }
                                    }
                                    .padding(.vertical, DS.Layout.rowVPad)
                                }
                                ThinDivider()
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "Nome")
                        TextField("es. Carta Unicredit, Portafoglio...", text: $name)
                            .scaledFont(size: 22, weight: .light)
                            .foregroundStyle(DS.ink)
                            .accessibilityIdentifier("tf_accountName")
                        ThinDivider()
                    }

                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        SectionLabel(text: "Saldo attuale")
                        Text("Inserisci il saldo che hai adesso su questo conto.")
                            .scaledFont(size: 12)
                            .foregroundStyle(DS.smoke)
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(Double.currencySymbol)
                                .scaledFont(size: 28, weight: .ultraLight)
                                .foregroundStyle(DS.smoke)
                            TextField("0", text: $balance)
                                .scaledFont(size: 56, weight: .black)
                                .foregroundStyle(DS.ink)
                                .keyboardType(.decimalPad)
                                .accessibilityIdentifier("tf_accountBalance")
                        }
                        ThinDivider()
                    }
                    .guideAnchor(.editAccountBalanceArea, cornerRadius: 16, padding: 6)
                    .id(GuideAnchorID.editAccountBalanceArea)

                    GuideInlineTipSlot(id: .t08Reconcile, condition: editing != nil)

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Opzioni")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Escludi dal totale")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Non viene contato nel saldo totale dei conti")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $excludeFromTotal)
                                .tint(DS.ink)
                                .labelsHidden()
                        }
                        ThinDivider()

                        VStack(alignment: .leading, spacing: DS.Space.s) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Avviso saldo basso")
                                        .scaledFont(size: 15)
                                        .foregroundStyle(DS.ink)
                                    Text("Ricevi una notifica quando il saldo scende sotto questa soglia")
                                        .scaledFont(size: 11)
                                        .foregroundStyle(DS.smoke)
                                }
                                Spacer()
                                HStack(spacing: 2) {
                                    Text(Double.currencySymbol)
                                        .scaledFont(size: 15)
                                        .foregroundStyle(DS.smoke)
                                    TextField("0", text: $alertThresholdStr)
                                        .scaledFont(size: 15, weight: .medium)
                                        .foregroundStyle(DS.ink)
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 80)
                                }
                            }
                        }
                        ThinDivider()

                        if type != .contanti && editing?.isArchived != true {
                            if BankFeatureFlags.genericNotificationsEnabled {
                                BankConnectionControls(connection: bankConnection) { bankEdit = $0 }
                                if bankVM.snapshot.enabled {
                                    BankWalletAccountToggleCard(
                                        accountId: editing?.id ?? draftAccountID,
                                        accountName: name.isEmpty ? String(localized: "Nuovo conto") : name,
                                        pendingEnabled: walletEnabledBinding,
                                        pendingCustomLast4: $walletCustomLast4
                                    )
                                    Button("bank_accounts_manage") {
                                        bankCatalog = editing == nil || bankEdit != nil || !draftBankLinks.isEmpty ? .draft : .saved
                                    }
                                        .foregroundStyle(DS.accent)
                                        .accessibilityIdentifier("bank_connection_manage")
                                }
                            } else {
                                WalletAccountOptionSection(
                                    accountId: editing?.id ?? draftAccountID,
                                    accountName: name.isEmpty ? String(localized: "Nuovo conto") : name,
                                    enabled: $walletEnabled,
                                    digits: $walletDigits,
                                    otherAccountOwners: otherWalletOwners,
                                    onMoveConflict: { digits, _ in
                                        walletMovedConflictDigits.insert(digits)
                                    }
                                )
                            }
                            ThinDivider()
                        }
                    }

                    if bankSaveFailed { Text("bank_accounts_save_failed").foregroundStyle(DS.danger) }
                    if bankDraftsBlockSave {
                        Text("bank_notif_draft_links_save_hint")
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                    }
                    PrimaryButton(title: editing == nil ? "Aggiungi" : "Salva") {
                        saving = true
                        Task {
                            await save()
                            saving = false
                        }
                    }
                    .disabled(name.isEmpty || saving ||
                              (BankFeatureFlags.genericNotificationsEnabled &&
                               ((type != .contanti && bankVM.snapshot.enabled && bankEdit?.enabled == true && !bankConnection.hasBank) ||
                                bankDraftsBlockSave)))
                        .accessibilityIdentifier("btn_saveAccount")
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.xl)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .disabled(saving)
            .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
                if GuideStore.shared.requestedScrollAnchor == .editAccountBalanceArea {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.editAccountBalanceArea, anchor: .bottom)
                    }
                }
            }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                        .accessibilityIdentifier("btn_cancelAddAccount")
                        .disabled(saving)
                }
            }
            .onAppear { load() }
            .task {
                await bankVM.reload()
                if !BankFeatureFlags.genericNotificationsEnabled {
                    let activeIDs = Set(allAccounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))
                    await bankVM.migrateWalletAssociationsIfNeeded(activeAccountIds: activeIDs)
                    if !walletLoadedFromStore {
                        if let editing {
                            let cfg = bankVM.snapshot.walletConfig(for: editing.id)
                            walletEnabled = cfg.enabled
                            walletDigits = cfg.enabled ? cfg.digits : []
                        }
                        walletLoadedFromStore = true
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .sheet(item: $bankCatalog) { route in
                if let editing, route == .saved {
                    BankAccountCatalogSheet(initialAccountID: editing.id)
                } else {
                    NavigationStack {
                        BankAccountLinkDetail(
                            account: draftAccount,
                            activeAccounts: [draftAccount.id],
                            onClose: { bankCatalog = nil },
                            draftConnection: Binding(get: { bankConnection }, set: { bankEdit = $0 }),
                            draftLinks: $draftBankLinks
                        )
                    }
                }
            }
        }
        .guideHost(.editAccountSheet)
    }

    private var draftAccount: Account {
        let account = Account(name: name.isEmpty ? String(localized: "Nuovo conto") : name, type: type)
        account.id = editing?.id ?? draftAccountID
        return account
    }

    private func load() {
        guard let a = editing else {
            name             = ""
            type             = .conto
            balance          = ""
            excludeFromTotal = false
            alertThresholdStr = ""
            return
        }
        name             = a.name
        type             = a.accountType
        balance = a.currentBalance == 0 ? "" : a.currentBalance.editableString
        excludeFromTotal = a.isExcludedFromTotal
        // Soglia esistente da UserDefaults — salvata come stringa (vedi save()), non Double,
        // per evitare qualunque conversione binaria su un valore finanziario.
        let raw = UserDefaults.standard.string(forKey: "balanceThreshold_\(a.id.uuidString)")
        let t = raw.flatMap { Decimal.parseAmount($0) } ?? 0
        alertThresholdStr = t > 0 ? t.editableString : ""
    }

    private func save() async {
        guard FullAccessGate.allowWrite() else { return }
        bankSaveFailed = false
        let b = Decimal.parseAmount(balance) ?? 0
        let threshold = Decimal.parseAmount(alertThresholdStr) ?? 0
        let newAccount = editing == nil ? Account(
            name: name, type: type, initialBalance: b, isExcludedFromTotal: excludeFromTotal
        ) : nil
        newAccount?.id = draftAccountID
        if type != .contanti, let id = (editing ?? newAccount)?.id {
            if BankFeatureFlags.genericNotificationsEnabled {
                if bankVM.snapshot.enabled {
                    if bankEdit != nil || !draftBankLinks.isEmpty,
                       !(await bankVM.saveConnection(bankConnection, for: id, links: draftBankLinks)) {
                        bankSaveFailed = true
                        return
                    }
                    let walletChanged = walletEditEnabled != nil ||
                        BankAccountIdentifierKind.walletCard.normalizedSuffix(walletCustomLast4) != nil
                    if walletChanged {
                        let targetEnabled = walletEditEnabled ?? savedWalletEnabled
                        _ = await bankVM.setWalletEnabled(
                            accountId: id,
                            enabled: targetEnabled,
                            customLast4: targetEnabled ? BankAccountIdentifierKind.walletCard.normalizedSuffix(walletCustomLast4) : nil
                        )
                    }
                }
            } else if editing?.isArchived != true {
                let activeIDs = Set(allAccounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))
                let res = await bankVM.saveWalletAccountConfig(
                    accountId: id,
                    enabled: walletEnabled,
                    digits: walletDigits,
                    activeAccountIds: activeIDs,
                    moveConflictingDigits: !walletMovedConflictDigits.isEmpty
                )
                if res != .saved {
                    bankSaveFailed = true
                    return
                }
            }
        }
        if let a = editing {
            a.name                  = name
            a.type                  = type.rawValue
            a.isExcludedFromTotal   = excludeFromTotal
            if a.transactions.isEmpty {
                // Nessuno storico da preservare: il numero digitato diventa
                // direttamente l'ancora del conto, come alla creazione.
                a.initialBalance = b
            } else {
                applyBalanceAdjustment(to: a, newBalance: b)
            }
            UserDefaults.standard.set(threshold.fixedFractionString, forKey: "balanceThreshold_\(a.id.uuidString)")
        } else if let newAcc = newAccount {
            context.insert(newAcc)
            UserDefaults.standard.set(threshold.fixedFractionString, forKey: "balanceThreshold_\(newAcc.id.uuidString)")
            if !excludeFromTotal {
                let existing = homeAccountOrderedShown.isEmpty ? [] : homeAccountOrderedShown.split(separator: ",").map { String($0) }
                homeAccountOrderedShown = ([newAcc.id.uuidString] + existing).joined(separator: ",")
            }
        }
        context.safeSave()
        bankEdit = nil
        dismiss()
    }

    /// Il saldo di un conto è `initialBalance + somma di tutte le transazioni storiche`
    /// (vedi AccountBalanceCache): toccare `initialBalance` su un conto che ha già
    /// transazioni sposterebbe il risultato senza mai farlo coincidere col valore
    /// digitato. Per "aggiornare" il saldo attuale senza intaccare lo storico si
    /// registra invece una transazione di rettifica per la sola differenza, datata
    /// oggi — così il conto riparte esattamente dal numero inserito.
    private func applyBalanceAdjustment(to account: Account, newBalance: Decimal) {
        guard FullAccessGate.allowWrite() else { return }
        let delta = newBalance - account.currentBalance
        guard delta != 0 else { return }
        GuideStore.shared.tips.recordAction(.adjustedAccountBalance)

        let catName = "Rettifica saldo"
        let catIcon = (try? context.fetch(
            FetchDescriptor<Category>(predicate: #Predicate { $0.name == catName })
        ))?.first?.icon ?? "arrow.triangle.2.circlepath"

        context.insert(Transaction(
            name:      catName,
            amount:    abs(delta),
            type:      delta > 0 ? .entrata : .uscita,
            category:  catName,
            categoryIcon: catIcon,
            date:      Date(),
            isDone:    true,
            account:   account
        ))
    }
}
