import SwiftUI
import SwiftData

struct AccountsView: View {
    @Query private var accounts: [Account]
    @Query private var transactions: [Transaction]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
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
        expectedByID: [PersistentIdentifier: Decimal]
    ) -> some View {
        AccountRow(
            account: acc,
            expectedBalance: expectedByID[acc.persistentModelID],
            hidden: hideBalance
        )
        .contentShape(Rectangle())
        .accessibilityIdentifier("accountRow_\(acc.name)")
        .onTapGesture { FullAccessGate.run { editing = acc } }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                haptic(.medium)
                FullAccessGate.run { accountToDelete = acc }
            } label: {
                Label("Elimina", systemImage: "trash")
            }
            .tint(.red)
            .accessibilityIdentifier("btn_deleteAccount")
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
                HStack {
                    Text("Conti").font(DS.Typo.screenTitle).tracking(DS.Typo.screenTitleTracking)
                    Spacer()
                    if !active.isEmpty || !archived.isEmpty {
                        Button { showOrderSheet = true } label: {
                            Image(systemName: "arrow.up.arrow.down").frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(NSLocalizedString("account_order_title", value: "Ordina conti", comment: "Order accounts")))
                        .accessibilityIdentifier("btn_accountsOrder")
                    }
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Impostazioni")
                }
                .foregroundStyle(DS.ink)
                .listRowBackground(DS.paper).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 12, trailing: 20))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Patrimonio totale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                    Text(hideBalance ? "• • •" : totalCurrent.currencyFormatted)
                        .font(DS.Typo.heroAmountSm).tracking(DS.Typo.heroAmountSmTracking)
                        .foregroundStyle(DS.heroText).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityIdentifier("accounts_total")
                        .accessibilityLabel(hideBalance ? String(localized: "Saldo nascosto") : totalCurrent.currencyFormatted)
                    Rectangle().fill(DS.heroDivider).frame(height: 1).padding(.top, 10)
                    HStack {
                        Text("A conti fatti").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                        Spacer(minLength: 8)
                        Text(hideBalance ? "• • •" : totalFuture.currencyFormatted)
                            .font(DS.Typo.rowAmount).foregroundStyle(DS.heroPlanned)
                            .lineLimit(1).minimumScaleFactor(0.7)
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
                .listRowBackground(DS.paper).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))

                if active.isEmpty {
                    EmptyStateView(
                        icon: "creditcard",
                        title: "Nessun conto",
                        subtitle: "Aggiungi un conto per iniziare a tracciare le tue finanze.",
                        cta: "Aggiungi conto",
                        ctaAction: { FullAccessGate.run { showAdd = true } }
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
                        Color.clear.frame(height: 14)
                            .listRowBackground(DS.paper).listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                        ForEach(Array(flatOrdered.enumerated()), id: \.element.id) { index, acc in
                            activeAccountListRow(acc, index: index, count: flatOrdered.count, expectedByID: expectedByID)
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
                            .listRowInsets(EdgeInsets(top: 18, leading: 20, bottom: 8, trailing: 20))
                            .accessibilityIdentifier("accountGroupHeader_\(item.group.rawValue)")
                            ForEach(Array(item.accounts.enumerated()), id: \.element.id) { index, acc in
                                activeAccountListRow(acc, index: index, count: item.accounts.count, expectedByID: expectedByID)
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
            .scrollContentBackground(.hidden)
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .refreshable { await SyncService.shared.manualRefresh(context: context) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAdd) { AddAccountView() }
            .sheet(item: $editing)        { AddAccountView(editing: $0) }
            .themedNavBar()
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshProjectionDay() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                refreshProjectionDay()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                refreshProjectionDay()
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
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
        HStack(spacing: 12) {
            Image(systemName: icon).font(DS.Typo.rowName).foregroundStyle(account.isArchived ? DS.smoke : tint.foreground)
                .frame(width: 40, height: 40)
                .background(tint.background, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(account.name).font(DS.Typo.rowName).foregroundStyle(account.isArchived ? DS.smoke : DS.ink)
                    if AccountNotificationLinkStore.isLinked(accountId: account.id) {
                        Image(systemName: "bell.badge.fill")
                            .scaledFont(size: 11)
                            .foregroundStyle(account.isArchived ? DS.smoke : DS.accent)
                            .accessibilityLabel(Text(NSLocalizedString("account_bank_notif_linked_badge", value: "Collegato tramite notifiche", comment: "Linked bank notifications badge")))
                    }
                }
                if account.isExcludedFromTotal {
                    Text("Escluso dal totale").font(DS.Typo.caption).foregroundStyle(DS.smoke)
                } else if belowThreshold {
                    Text(String(format: String(localized: "Sotto la soglia di %@"), threshold.currencyFormatted))
                        .font(DS.Typo.caption).fontWeight(.semibold).foregroundStyle(account.isArchived ? DS.smoke : DS.plannedText)
                } else {
                    Text(account.accountType.localizedName).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(hidden ? "• • •" : account.currentBalance.currencyFormatted)
                    .font(DS.Typo.rowAmount)
                    .accessibilityLabel(hidden ? String(localized: "Saldo nascosto") : account.currentBalance.currencyFormatted)
                    .foregroundStyle(account.isExcludedFromTotal || account.isArchived ? DS.smoke : DS.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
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

    var editing: Account? = nil

    @AppStorage("homeAccountOrderedShown") private var homeAccountOrderedShown: String = ""

    @State private var name:               String     = ""
    @State private var type:               AccountType = .conto
    @State private var balance:            String     = ""
    @State private var excludeFromTotal:   Bool       = false
    @State private var alertThresholdStr:  String     = ""   // soglia saldo basso (vuota = disabilitata)
    @State private var bankNotifLinked:    Bool       = false
    @State private var showBankSetupGuide: Bool       = false

    var body: some View {
        NavigationStack {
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

                        // R-13: Collega il conto tramite notifiche bancarie (espandibile per ogni conto)
                        VStack(alignment: .leading, spacing: DS.Space.m) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(NSLocalizedString("account_bank_notif_toggle", value: "Collega il conto tramite notifiche", comment: "Link account via bank notifications toggle"))
                                        .scaledFont(size: 15)
                                        .foregroundStyle(DS.ink)
                                    Text(NSLocalizedString("account_bank_notif_subtitle", value: "Crea bozze automatiche dalle notifiche dell'app della tua banca", comment: "Link account via bank notifications subtitle"))
                                        .scaledFont(size: 11)
                                        .foregroundStyle(DS.smoke)
                                }
                                Spacer()
                                Toggle("", isOn: $bankNotifLinked.animation(.easeInOut(duration: 0.2)))
                                    .tint(DS.accent)
                                    .labelsHidden()
                                    .accessibilityIdentifier("toggle_accountBankNotif")
                            }

                            if bankNotifLinked {
                                VStack(alignment: .leading, spacing: DS.Space.s) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("1")
                                            .font(DS.Typo.caption.weight(.bold))
                                            .foregroundStyle(DS.onAccent)
                                            .frame(width: 20, height: 20)
                                            .background(DS.accent, in: Circle())
                                        Text(NSLocalizedString("account_bank_notif_step1", value: "Attiva le notifiche di spesa nell'app della tua banca (pagamenti con carta, bonifici e addebiti).", comment: "Bank notif step 1"))
                                            .font(DS.Typo.caption)
                                            .foregroundStyle(DS.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("2")
                                            .font(DS.Typo.caption.weight(.bold))
                                            .foregroundStyle(DS.onAccent)
                                            .frame(width: 20, height: 20)
                                            .background(DS.accent, in: Circle())
                                        Text(NSLocalizedString("account_bank_notif_step2_ios", value: "Attiva l'automazione in Comandi rapidi verso Bucktrail: le bozze compariranno in Home pronte da confermare.", comment: "Bank notif step 2 iOS"))
                                            .font(DS.Typo.caption)
                                            .foregroundStyle(DS.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Button {
                                        Task { await BankInboxViewModel.shared.setEnabled(true) }
                                        showBankSetupGuide = true
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "bolt.fill")
                                                .scaledFont(size: 12, weight: .semibold)
                                            Text(NSLocalizedString("Attiva", comment: "Activate CTA"))
                                                .font(DS.Typo.secondary.weight(.semibold))
                                        }
                                        .foregroundStyle(DS.onAccent)
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .background(DS.accent, in: RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 4)
                                    .accessibilityIdentifier("btn_accountBankNotifActivate")
                                }
                                .padding(DS.Space.m)
                                .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.divider, lineWidth: 1))
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("account_bankNotifCard")
                            }
                        }
                        ThinDivider()
                    }

                    PrimaryButton(title: editing == nil ? "Aggiungi" : "Salva") { save() }
                        .disabled(name.isEmpty)
                        .accessibilityIdentifier("btn_saveAccount")
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.xl)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                        .accessibilityIdentifier("btn_cancelAddAccount")
                }
            }
            .onAppear { load() }
            .sheet(isPresented: $showBankSetupGuide) {
                BankSetupGuideSheet()
            }
        }
    }

    private func load() {
        guard let a = editing else {
            name             = ""
            type             = .conto
            balance          = ""
            excludeFromTotal = false
            alertThresholdStr = ""
            bankNotifLinked  = false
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
        bankNotifLinked  = AccountNotificationLinkStore.isLinked(accountId: a.id)
    }

    private func save() {
        guard FullAccessGate.allowWrite() else { return }
        let b = Decimal.parseAmount(balance) ?? 0
        let threshold = Decimal.parseAmount(alertThresholdStr) ?? 0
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
            AccountNotificationLinkStore.setLinked(bankNotifLinked, for: a.id)
        } else {
            let newAcc = Account(
                name: name, type: type, initialBalance: b,
                isExcludedFromTotal: excludeFromTotal
            )
            context.insert(newAcc)
            UserDefaults.standard.set(threshold.fixedFractionString, forKey: "balanceThreshold_\(newAcc.id.uuidString)")
            AccountNotificationLinkStore.setLinked(bankNotifLinked, for: newAcc.id)
            if !excludeFromTotal {
                let existing = homeAccountOrderedShown.isEmpty ? [] : homeAccountOrderedShown.split(separator: ",").map { String($0) }
                homeAccountOrderedShown = ([newAcc.id.uuidString] + existing).joined(separator: ",")
            }
        }
        if bankNotifLinked {
            Task { await BankInboxViewModel.shared.setEnabled(true) }
        }
        context.safeSave()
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
