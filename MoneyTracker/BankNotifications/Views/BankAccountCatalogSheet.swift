import SwiftData
import SwiftUI

struct BankAccountCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]
    @State private var path: [UUID]
    private var vm: BankInboxViewModel { .shared }

    init(initialAccountID: UUID? = nil) {
        _path = State(initialValue: initialAccountID.map { [$0] } ?? [])
    }

    private var digitalAccounts: [Account] {
        accounts.filter { $0.accountType != .contanti }.sorted {
            if $0.name != $1.name { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            AutomationPage("bank_accounts_title") {
                if digitalAccounts.isEmpty {
                    Text("bank_accounts_empty").font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                } else {
                    ForEach(digitalAccounts.filter { !$0.isArchived }) { account in accountRow(account) }
                    let archived = digitalAccounts.filter(\.isArchived)
                    if !archived.isEmpty {
                        SectionLabel(text: "Archiviati")
                        ForEach(archived) { account in accountRow(account) }
                    }
                }
            }
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }.accessibilityIdentifier("btn_bankAccounts_close")
                }
            }
            .navigationDestination(for: UUID.self) { accountID in
                if let account = digitalAccounts.first(where: { $0.id == accountID }) {
                    BankAccountLinkDetail(
                        account: account,
                        activeAccounts: Set(digitalAccounts.filter { !$0.isArchived }.map(\.id)),
                        onClose: { dismiss() },
                        onOpenConnection: { id in
                            if id != account.id { path = [id] }
                        }
                    )
                } else {
                    Text("bank_accounts_empty")
                }
            }
        }
        .task { await vm.reload() }
    }

    private func accountRow(_ account: Account) -> some View {
        NavigationLink(value: account.id) {
            AutomationCard {
                HStack(spacing: DS.Space.m) {
                    Image(systemName: "building.columns")
                        .foregroundStyle(DS.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.name).font(DS.Typo.rowName.weight(.semibold)).foregroundStyle(DS.ink)
                        Text(account.accountType.localizedName).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                        if !account.isArchived {
                            BankConnectionStatusLabel(status: vm.snapshot.connectionStatus(
                                for: account.id, legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: account.id)
                            ))
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(DS.smoke).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bank_link_account_\(account.id.uuidString)")
    }
}

struct BankAccountLinkDetail: View {
    let account: Account
    let activeAccounts: Set<UUID>
    let onClose: () -> Void
    var draftConnection: Binding<BankNotificationConnection>?
    var draftLinks: Binding<[BankAccountLink]>?
    var onOpenConnection: ((UUID) -> Void)?
    @State private var editing: BankAccountLink?
    @State private var choosingBank = false
    @State private var savingConnection = false
    @State private var connectionSaveFailed = false
    private var vm: BankInboxViewModel { .shared }

    private var links: [BankAccountLink] {
        let pending = draftLinks?.wrappedValue ?? []
        return (vm.snapshot.accountLinks ?? []).filter { saved in !pending.contains { $0.id == saved.id } } + pending
    }
    private var accountLinks: [BankAccountLink] {
        links.filter { $0.accountId == account.id }.sorted {
            if $0.sourceId != $1.sourceId { return $0.sourceId.localizedStandardCompare($1.sourceId) == .orderedAscending }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private var savedConnection: BankNotificationConnection {
        draftConnection?.wrappedValue ?? vm.snapshot.connection(
            for: account.id, legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: account.id)
        )
    }

    private var connection: BankNotificationConnection {
        if choosingBank { return BankNotificationConnection(enabled: true) }
        return savedConnection
    }

    private func changeConnection(_ update: BankNotificationConnection) {
        guard vm.snapshot.enabled, !savingConnection, FullAccessGate.allowWrite() else { return }
        connectionSaveFailed = false
        if let draftConnection {
            draftConnection.wrappedValue = update
        } else if update.enabled && !update.hasBank {
            choosingBank = true
        } else if !update.enabled && choosingBank {
            choosingBank = false
        } else {
            savingConnection = true
            Task {
                connectionSaveFailed = !(await vm.saveConnection(update, for: account.id))
                choosingBank = false
                savingConnection = false
            }
        }
    }

    var body: some View {
        let lastSeen = lastObservations()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Space.m) {
                if !account.isArchived {
                    AutomationCard {
                        BankConnectionControls(connection: connection, onChange: changeConnection)
                            .disabled(savingConnection)
                    }
                    if vm.snapshot.enabled && draftLinks == nil {
                        BankWalletAccountToggleCard(accountId: account.id, accountName: account.name)
                    }
                    if connectionSaveFailed { Text("bank_accounts_save_failed").foregroundStyle(DS.danger) }
                }
                if accountLinks.isEmpty {
                    Text("bank_accounts_no_links").font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                }
                ForEach(accountLinks) { link in
                    let timestamp = lastSeen[link.sourceId]?[link.identifier]
                    let observed = timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                    if account.isArchived || !vm.snapshot.enabled {
                        linkRow(link, lastObserved: observed)
                    } else {
                        Button { editing = link } label: { linkRow(link, lastObserved: observed) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("bank_account_link_\(link.id.uuidString)")
                    }
                }
                if !account.isArchived && vm.snapshot.enabled {
                    Button {
                        editing = BankAccountLink(id: UUID(), sourceId: connection.source, kind: .card, suffix: "",
                                                  accountId: account.id, label: nil, verified: false, enabled: true,
                                                  updatedAtEpochSeconds: 0)
                    } label: {
                        Label("bank_accounts_add", systemImage: "plus")
                            .font(DS.Typo.rowName.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DS.accent)
                    .accessibilityIdentifier("bank_accounts_add")
                }
            }
            .padding(DS.Layout.margin)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .background(DS.paper)
        .navigationTitle(account.name)
        .navigationBarTitleDisplayMode(.inline)
        .themedNavBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Chiudi", action: onClose).accessibilityIdentifier("btn_bankAccounts_close")
            }
        }
        .sheet(item: $editing) { link in
            BankAccountLinkEditor(
                link: link,
                draftAccount: draftLinks == nil ? nil : account,
                accountEnabled: { id in
                    vm.snapshot.enabled && (id == account.id ? savedConnection.enabled :
                        vm.snapshot.connection(for: id, legacyEnabled: AccountNotificationLinkStore.isLinked(accountId: id)).enabled)
                },
                onOpenConnection: { onOpenConnection?($0) },
                onSave: { update in
                    if let draftLinks {
                        draftLinks.wrappedValue.removeAll { $0.id == update.id }
                        draftLinks.wrappedValue.append(update)
                        return true
                    }
                    return await vm.saveAccountLink(update)
                }
            )
        }
        .onChange(of: vm.snapshot.enabled) { _, enabled in
            if !enabled { choosingBank = false }
        }
    }

    private func linkRow(_ link: BankAccountLink, lastObserved: Date?) -> some View {
        let (statusKey, statusColor) = status(link)
        return AutomationCard {
            HStack(alignment: .top, spacing: DS.Space.m) {
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text(link.label ?? sourceLabel(link.sourceId))
                        .font(DS.Typo.rowName.weight(.semibold)).foregroundStyle(DS.ink)
                    if link.label != nil {
                        Text(sourceLabel(link.sourceId)).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                    }
                    Text(link.kind.titleKey)
                        .font(DS.Typo.caption).foregroundStyle(DS.smoke)
                    if !link.suffix.isEmpty {
                        Text("•••\(link.suffix)").font(DS.Typo.caption.monospacedDigit()).foregroundStyle(DS.smoke)
                    }
                    Text(statusKey).font(DS.Typo.caption.weight(.semibold)).foregroundStyle(statusColor)
                    if let seen = lastObserved {
                        Text("bank_accounts_last_seen \(seen.formatted(date: .abbreviated, time: .omitted))")
                            .font(DS.Typo.caption).foregroundStyle(DS.smoke)
                    }
                }
                Spacer()
                if !account.isArchived {
                    Image(systemName: "chevron.right").foregroundStyle(DS.smoke).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
        }
    }

    private func sourceLabel(_ key: String) -> String {
        vm.snapshot.sourceHealth.first { BankAccountDirectory.sourceKey($0.sourceId) == key }?.sourceLabel ?? key
    }

    private func lastObservations() -> [String: [BankOwnedIdentifier: Int64]] {
        var dates: [String: [BankOwnedIdentifier: Int64]] = [:]
        for draft in vm.snapshot.drafts {
            guard let evidence = draft.accountEvidence else { continue }
            let source = BankAccountDirectory.sourceKey(draft.sourceId)
            let time = draft.eventAtEpochSeconds
            var identifiers = evidence.local + evidence.debit + evidence.credit
            if evidence.cardPayment && !evidence.ambiguous {
                identifiers.append(BankOwnedIdentifier(kind: .sourceOnly, suffix: ""))
            }
            for identifier in identifiers {
                let previous = dates[source]?[identifier] ?? time
                dates[source, default: [:]][identifier] = max(previous, time)
            }
        }
        return dates
    }

    static func isInConflict(
        _ link: BankAccountLink, links: [BankAccountLink], activeAccounts: Set<UUID>,
        snapshot: BankInboxSnapshot, legacyEnabled: (UUID) -> Bool
    ) -> Bool {
        if snapshot.suspendedAccountRules?.contains(link.id) == true { return true }
        let connectedAccounts = activeAccounts.filter { id in
            snapshot.connection(for: id, legacyEnabled: legacyEnabled(id)).enabled
        }
        return BankAccountDirectory.conflicts(link, with: links, activeAccounts: connectedAccounts)
    }

    private func status(_ link: BankAccountLink) -> (LocalizedStringKey, Color) {
        if !vm.snapshot.enabled || (!BankAccountDirectory.isWalletSource(link.sourceId) && !savedConnection.enabled) || !link.enabled || account.isArchived {
            return ("bank_accounts_disabled", DS.smoke)
        }
        if Self.isInConflict(link, links: links, activeAccounts: activeAccounts, snapshot: vm.snapshot,
                             legacyEnabled: { AccountNotificationLinkStore.isLinked(accountId: $0) }) {
            return ("bank_accounts_conflict", DS.plannedText)
        }
        let edgeState = vm.snapshot.associationEdges?.first {
            $0.accountId == link.accountId && $0.sourceId == BankAccountDirectory.sourceKey(link.sourceId) && $0.identifier == link.identifier
        }?.state
        if edgeState == .assumed { return ("bank_accounts_assumed", DS.plannedText) }
        return link.verified ? ("bank_accounts_verified", DS.accent) : ("bank_accounts_observed", DS.plannedText)
    }
}

private struct BankAccountLinkEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]
    @State private var link: BankAccountLink
    @State private var confirmScope = false
    @State private var saveFailed = false
    private var vm: BankInboxViewModel { .shared }

    let draftAccount: Account?
    let accountEnabled: (UUID) -> Bool
    let onOpenConnection: (UUID) -> Void
    let onSave: (BankAccountLink) async -> Bool

    init(link: BankAccountLink, draftAccount: Account?, accountEnabled: @escaping (UUID) -> Bool,
         onOpenConnection: @escaping (UUID) -> Void, onSave: @escaping (BankAccountLink) async -> Bool) {
        _link = State(initialValue: link)
        self.draftAccount = draftAccount
        self.accountEnabled = accountEnabled
        self.onOpenConnection = onOpenConnection
        self.onSave = onSave
    }

    private var connectionEnabled: Bool { accountEnabled(link.accountId) }

    private var eligible: [Account] {
        if let draftAccount { return [draftAccount] }
        return accounts.filter { !$0.isArchived && $0.accountType != .contanti }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if draftAccount == nil {
                        Picker("Conto", selection: $link.accountId) {
                            ForEach(eligible) { account in Text(account.name).tag(account.id) }
                        }
                    }
                    TextField("bank_accounts_source", text: $link.sourceId)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("bank_accounts_source")
                    if !vm.snapshot.sourceHealth.isEmpty {
                        Menu("bank_accounts_observed_sources") {
                            ForEach(vm.snapshot.sourceHealth) { source in
                                Button(source.sourceLabel) { link.sourceId = BankAccountDirectory.sourceKey(source.sourceId) }
                            }
                        }
                    }
                    TextField("bank_accounts_alias", text: Binding(get: { link.label ?? "" }, set: { link.label = $0 }))
                    Picker("Tipo", selection: $link.kind) {
                        ForEach(BankAccountIdentifierKind.allCases) { kind in Text(kind.titleKey).tag(kind) }
                    }
                    .accessibilityIdentifier("bank_accounts_kind")
                    if link.kind == .sourceOnly {
                        Text("bank_accounts_scope_hint").font(DS.Typo.caption).foregroundStyle(DS.smoke)
                        if connectionEnabled && link.enabled {
                            Toggle("bank_accounts_scope_confirm", isOn: $confirmScope)
                        }
                    } else {
                        TextField("bank_accounts_suffix", text: $link.suffix)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("bank_accounts_suffix")
                    }
                    Toggle("bank_accounts_enabled", isOn: Binding(
                        get: { connectionEnabled && link.enabled },
                        set: { if connectionEnabled { link.enabled = $0 } }
                    ))
                    .disabled(!connectionEnabled)
                    .accessibilityIdentifier("bank_accounts_link_enabled")
                    if !connectionEnabled {
                        Button("bank_accounts_enable_connection_hint") {
                            dismiss()
                            onOpenConnection(link.accountId)
                        }
                            .foregroundStyle(DS.accent)
                            .accessibilityIdentifier("bank_accounts_back_to_connection")
                    }
                }
                if saveFailed {
                    Text("bank_accounts_save_failed").foregroundStyle(DS.danger)
                }
            }
            .tint(DS.accent)
            .navigationTitle("bank_notif_association_title")
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(LocalizedStringKey(connectionEnabled && link.enabled ? "bank_accounts_verify_save" : "Salva")) {
                        save()
                    }
                        .disabled(!canSave)
                        .accessibilityIdentifier("bank_accounts_save")
                }
            }
        }
    }

    private var canSave: Bool {
        connectionEnabled && BankAccountDirectory.isConcreteSource(link.sourceId) &&
            link.sourceId.count <= 120 && !BankAccountDirectory.containsSensitiveIdentifier(link.sourceId) &&
            (link.label?.count ?? 0) <= 80 && !BankAccountDirectory.containsSensitiveIdentifier(link.label ?? "") &&
            (link.kind == .sourceOnly ? (!link.enabled || confirmScope) : link.kind.normalizedSuffix(link.suffix) != nil) &&
            eligible.contains { $0.id == link.accountId }
    }

    private func save() {
        guard canSave, FullAccessGate.allowWrite() else { return }
        var update = link
        if update.kind == .sourceOnly { update.suffix = "" }
        update.verified = update.enabled || link.verified
        update.updatedAtEpochSeconds = Int64(Date().timeIntervalSince1970)
        Task {
            if await onSave(update) { dismiss() } else { saveFailed = true }
        }
    }
}

private extension BankAccountIdentifierKind {
    var titleKey: LocalizedStringKey {
        switch self {
        case .card: "bank_accounts_card"
        case .account: "bank_accounts_account_suffix"
        case .walletCard: "bank_accounts_wallet_card"
        case .alias: "bank_accounts_wallet_alias"
        case .sourceOnly: "bank_accounts_source_only"
        }
    }
}

/// §27.4 / W01 · Interruttore «Pagamenti col telefono (Wallet)» + campo «Ultime 4 cifre nel Wallet».
/// Usato sia in Conti (`AddAccountSheet`) sia nel dettaglio di Conti collegati (`BankAccountLinkDetail`).
struct BankWalletAccountToggleCard: View {
    let accountId: UUID
    let accountName: String
    var pendingEnabled: Binding<Bool>? = nil
    var pendingCustomLast4: Binding<String>? = nil

    @State private var localCustomLast4 = ""
    @State private var saving = false
    private var vm: BankInboxViewModel { .shared }

    private var walletEdges: [BankAssociationEdge] {
        (vm.snapshot.associationEdges ?? []).filter {
            $0.accountId == accountId && $0.kind == .walletCard && $0.enabled &&
                ($0.state == .assumed || $0.state == .verified)
        }
    }

    private var savedEnabled: Bool { !walletEdges.isEmpty }

    private var isEnabled: Bool {
        pendingEnabled?.wrappedValue ?? savedEnabled
    }

    private var linkedDigitsText: String? {
        let digits = walletEdges.map { "••\($0.suffix)" }
        let unique = Array(NSOrderedSet(array: digits).compactMap { $0 as? String })
        return unique.isEmpty ? nil : unique.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.m) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(DS.accentSoft)
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: "wallet.bifold")
                            .scaledFont(size: 16, weight: .semibold)
                            .foregroundStyle(DS.accent)
                            .accessibilityHidden(true)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("bank_wallet_toggle_title", "Pagamenti col telefono (Wallet)"))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    if let digits = linkedDigitsText {
                        Text(String.localizedStringWithFormat(
                            L("bank_wallet_linked_digits", "Cifre %@ collegate"),
                            digits
                        ))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                    } else {
                        Text(L("bank_wallet_toggle_hint", "Collega le carte verificate di questo conto ai pagamenti Wallet"))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                    }
                }
                Spacer(minLength: DS.Space.xs)
                Toggle("", isOn: Binding(
                    get: { isEnabled },
                    set: { next in
                        if let pendingEnabled {
                            pendingEnabled.wrappedValue = next
                        } else {
                            guard !saving, FullAccessGate.allowWrite() else { return }
                            saving = true
                            Task {
                                _ = await vm.setWalletEnabled(
                                    accountId: accountId,
                                    enabled: next,
                                    customLast4: next ? cleanedLast4(localCustomLast4) : nil
                                )
                                saving = false
                            }
                        }
                    }
                ))
                .labelsHidden()
                .tint(DS.accent)
                .disabled(saving)
                .accessibilityIdentifier("toggle_accountWallet")
            }

            if isEnabled {
                HStack(spacing: DS.Space.s) {
                    TextField(
                        L("bank_wallet_custom_last4", "Ultime 4 cifre nel Wallet"),
                        text: pendingCustomLast4 ?? $localCustomLast4
                    )
                    .keyboardType(.numberPad)
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.ink)
                    .accessibilityIdentifier("tf_accountWalletLast4")
                    if pendingEnabled == nil, let valid4 = cleanedLast4(localCustomLast4) {
                        Button(NSLocalizedString("Salva", comment: "")) {
                            guard !saving, FullAccessGate.allowWrite() else { return }
                            saving = true
                            Task {
                                _ = await vm.setWalletEnabled(accountId: accountId, enabled: true, customLast4: valid4)
                                localCustomLast4 = ""
                                saving = false
                            }
                        }
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.accent)
                        .buttonStyle(.plain)
                        .disabled(saving)
                        .accessibilityIdentifier("btn_saveWalletLast4")
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
        .accessibilityIdentifier("card_accountWalletToggle")
    }

    private func cleanedLast4(_ raw: String) -> String? {
        BankAccountIdentifierKind.walletCard.normalizedSuffix(raw)
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}
