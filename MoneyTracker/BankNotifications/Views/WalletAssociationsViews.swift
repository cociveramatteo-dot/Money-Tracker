import SwiftData
import SwiftUI

/// S-93a · Controlli Wallet per singolo conto in «Modifica conto» / «Nuovo conto».
/// Il conto si riconosce dal nome della carta scritto nella notifica di Wallet.
struct WalletAccountOptionSection: View {
    let accountName: String
    @Binding var enabled: Bool
    @Binding var names: [String]
    /// Nomi già usati da altri conti → nome di quel conto.
    let otherOwners: [String: String]

    @State private var showManage = false
    @State private var showReceptionSheet = false
    private var vm: BankInboxViewModel { .shared }

    private var summaryText: String {
        if !enabled {
            return L("wallet_account_toggle_hint_off", "Riconosci i pagamenti Wallet fatti con questo conto")
        }
        if names.isEmpty {
            return L("wallet_account_needs_name", "Aggiungi il nome della carta: senza, al salvataggio si spegne.")
        }
        return names.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("wallet_account_toggle_title", "Pagamenti con il telefono (Wallet)"))
                        .scaledFont(size: 15)
                        .foregroundStyle(DS.ink)
                    Text(summaryText)
                        .scaledFont(size: 11)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Space.s)
                Toggle("", isOn: $enabled)
                    .tint(DS.accent)
                    .labelsHidden()
                    .accessibilityLabel(Text(L("wallet_account_toggle_title", "Pagamenti con il telefono (Wallet)")))
                    .accessibilityIdentifier("toggle_accountWallet")
            }

            if enabled {
                Button {
                    showManage = true
                } label: {
                    HStack(spacing: DS.Space.s) {
                        Image(systemName: "creditcard")
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .accessibilityHidden(true)
                        Text(L("wallet_manage_associations", "Gestisci associazioni"))
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.accent)
                        Spacer(minLength: DS.Space.xs)
                        Image(systemName: "chevron.right")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.smoke)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, DS.Space.xs)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_connection_manage")

                if !vm.snapshot.enabled {
                    Button {
                        showReceptionSheet = true
                    } label: {
                        Label(
                            L("wallet_reception_off_hint", "Attiva «Ricevi bozze dai pagamenti Wallet» nelle impostazioni"),
                            systemImage: "gearshape"
                        )
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wallet_open_reception_hint")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account_walletSection")
        .sheet(isPresented: $showManage) {
            WalletAssociationsSheet(accountName: accountName, names: names, otherOwners: otherOwners) { names = $0 }
        }
        .sheet(isPresented: $showReceptionSheet) {
            NavigationStack {
                AutomationPage("wallet_settings_title") {
                    BankReceptionToggle()
                }
                .themedNavBar()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(NSLocalizedString("Chiudi", comment: "")) { showReceptionSheet = false }
                    }
                }
            }
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// «Gestisci associazioni»: i nomi delle carte di un conto. Chi la apre decide se salvare subito
/// (Conti collegati) o insieme al conto (Modifica conto).
struct WalletAssociationsSheet: View {
    let accountName: String
    let otherOwners: [String: String]
    let onChange: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var names: [String]
    @State private var adding = false

    init(accountName: String, names: [String], otherOwners: [String: String], onChange: @escaping ([String]) -> Void) {
        self.accountName = accountName
        self.otherOwners = otherOwners
        self.onChange = onChange
        _names = State(initialValue: names)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.m) {
                    Text(L("wallet_names_explanation", "Scrivi il nome della carta come compare in cima alla notifica di Wallet. Si aggiunge anche da solo quando confermi una bozza."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)

                    if names.isEmpty {
                        AutomationCard {
                            Text(L("wallet_names_empty", "Nessun nome associato"))
                                .font(DS.Typo.rowName.weight(.semibold))
                                .foregroundStyle(DS.ink)
                        }
                        .accessibilityIdentifier("wallet_names_empty")
                    } else {
                        VStack(spacing: DS.Space.s) {
                            ForEach(names, id: \.self) { name in
                                AutomationCard {
                                    HStack(spacing: DS.Space.m) {
                                        Image(systemName: "creditcard.fill")
                                            .font(DS.Typo.rowName)
                                            .foregroundStyle(DS.accent)
                                            .accessibilityHidden(true)
                                        Text(name)
                                            .font(DS.Typo.rowName.weight(.semibold))
                                            .foregroundStyle(DS.ink)
                                        Spacer()
                                        Button(role: .destructive) {
                                            update(names.filter { $0 != name })
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(DS.Typo.rowName)
                                                .foregroundStyle(DS.danger)
                                                .frame(width: 44, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(Text(NSLocalizedString("Elimina", comment: "")))
                                        .accessibilityIdentifier("btn_walletDeleteName_\(name)")
                                    }
                                    .frame(minHeight: 44)
                                }
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("wallet_name_row_\(name)")
                            }
                        }
                    }

                    Button {
                        adding = true
                    } label: {
                        HStack(spacing: DS.Space.s) {
                            Image(systemName: "plus")
                                .font(DS.Typo.rowName.weight(.semibold))
                            Text(L("wallet_add_name", "Aggiungi nome"))
                                .font(DS.Typo.rowName.weight(.semibold))
                        }
                        .foregroundStyle(DS.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DS.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, DS.Space.xs)
                    .accessibilityIdentifier("btn_walletAddName")
                }
                .padding(DS.Layout.margin)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .background(DS.paper)
            .navigationTitle(accountName.isEmpty ? L("wallet_manage_associations", "Gestisci associazioni") : accountName)
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                        .accessibilityIdentifier("btn_walletAssocClose")
                }
            }
            .sheet(isPresented: $adding) {
                WalletNameInputSheet(otherOwners: otherOwners) { name in
                    update((names.filter { $0 != name } + [name]).sorted())
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private func update(_ next: [String]) {
        guard FullAccessGate.allowWrite() else { return }
        names = next
        onChange(next)
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

private struct WalletNameInputSheet: View {
    let otherOwners: [String: String]
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @FocusState private var focused: Bool

    private var name: String? { BankInboxSnapshot.walletCardName(from: input) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                Text(L("wallet_name_input_hint", "Nome della carta in Wallet"))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)

                TextField("buddy", text: $input)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(DS.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .padding(DS.Space.m)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
                    .accessibilityIdentifier("tf_walletNameInput")

                if let owner = name.flatMap({ otherOwners[$0] }) {
                    Text(String.localizedStringWithFormat(
                        L("wallet_name_moves", "Ora è su %@: salvando passa a questo conto."), owner))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                PrimaryButton(title: LocalizedStringKey(NSLocalizedString("Salva", comment: ""))) {
                    guard let name else { return }
                    onSubmit(name)
                    dismiss()
                }
                .disabled(name == nil)
                .accessibilityIdentifier("btn_walletNameSave")

                Spacer()
            }
            .padding(DS.Layout.margin)
            .background(DS.paper)
            .navigationTitle(L("wallet_add_name", "Aggiungi nome"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
            }
            .onAppear { focused = true }
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// S-93a · Schermata «Conti collegati» da Impostazioni → Automazioni → Pagamenti con il telefono.
/// Mostra tutti i conti attivi (non Contanti) con interruttore acceso/spento e «Gestisci associazioni» (4 cifre).
struct WalletLinkedAccountsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]
    @State private var managingAccount: Account?
    @State private var savingAccountId: UUID?
    let initialAccountID: UUID?
    private var vm: BankInboxViewModel { .shared }

    init(initialAccountID: UUID? = nil) {
        self.initialAccountID = initialAccountID
    }

    private var activeDigitalAccounts: [Account] {
        accounts
            .filter { !$0.isArchived && $0.accountType != .contanti }
            .sorted {
                if $0.name != $1.name { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                return $0.id.uuidString < $1.id.uuidString
            }
    }

    var body: some View {
        NavigationStack {
            AutomationPage("bank_accounts_title") {
                if activeDigitalAccounts.isEmpty {
                    Text("bank_accounts_empty")
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                } else {
                    Text(L("wallet_linked_accounts_caption", "Attiva Wallet per i conti che usi col telefono e scrivi il nome della carta."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(activeDigitalAccounts) { account in
                        accountCard(account)
                    }
                }
            }
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                        .accessibilityIdentifier("btn_bankAccounts_close")
                }
            }
            .sheet(item: $managingAccount) { account in
                WalletAssociationsSheet(
                    accountName: account.name,
                    names: vm.snapshot.walletNames(for: account.id),
                    otherOwners: otherOwners(than: account.id)
                ) { names in
                    Task { await vm.saveWalletNames(names, for: account.id) }
                }
            }
        }
        .task {
            await vm.reload()
            let activeIDs = Set(activeDigitalAccounts.map(\.id))
            await vm.migrateWalletAssociationsIfNeeded(activeAccountIds: activeIDs)
            if let initialAccountID,
               let match = activeDigitalAccounts.first(where: { $0.id == initialAccountID }) {
                managingAccount = match
            }
        }
    }

    private func accountIconName(for type: AccountType) -> String {
        switch type {
        case .contanti: return "banknote"
        case .carta: return "creditcard"
        case .conto: return "building.columns"
        case .risparmio: return "tray.full"
        case .investimento: return "chart.line.uptrend.xyaxis"
        }
    }

    private func otherOwners(than id: UUID) -> [String: String] {
        var owners: [String: String] = [:]
        for account in activeDigitalAccounts where account.id != id {
            for name in vm.snapshot.walletNames(for: account.id) { owners[name] = account.name }
        }
        return owners
    }

    private func accountCard(_ account: Account) -> some View {
        let names = vm.snapshot.walletNames(for: account.id)
        let isEnabled = vm.snapshot.isWalletEnabled(for: account.id) && !names.isEmpty
        return AutomationCard {
            HStack(spacing: DS.Space.m) {
                Image(systemName: accountIconName(for: account.accountType))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.name)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    if isEnabled {
                        Text(names.joined(separator: ", "))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.accent)
                    } else {
                        Text(account.accountType.localizedName)
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                    }
                }
                Spacer(minLength: DS.Space.xs)
                Toggle("", isOn: Binding(
                    get: { isEnabled },
                    set: { next in
                        guard savingAccountId == nil, FullAccessGate.allowWrite() else { return }
                        // Si accende solo con un nome: si apre la scelta, e resta spento se non si aggiunge niente.
                        guard !next else { managingAccount = account; return }
                        savingAccountId = account.id
                        Task {
                            await vm.saveWalletNames([], for: account.id)
                            savingAccountId = nil
                        }
                    }
                ))
                .labelsHidden()
                .tint(DS.accent)
                .disabled(savingAccountId == account.id)
                .accessibilityLabel(Text(account.name))
                .accessibilityIdentifier("toggle_walletLinked_\(account.id.uuidString)")
            }
            .frame(minHeight: 44)

            if isEnabled {
                ThinDivider()
                Button {
                    managingAccount = account
                } label: {
                    HStack(spacing: DS.Space.s) {
                        Image(systemName: "creditcard")
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .accessibilityHidden(true)
                        Text(L("wallet_manage_associations", "Gestisci associazioni"))
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.smoke)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wallet_manage_\(account.id.uuidString)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank_link_account_\(account.id.uuidString)")
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}
