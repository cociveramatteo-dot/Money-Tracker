import SwiftData
import SwiftUI

/// Editor bozza bancaria con supporto S-83n (ricorda nome + categoria per esercente).
struct BankDraftEditorSheet: View {
    let draft: BankDraftItem
    let accounts: [Account]
    let categories: [Category]
    let currencyCode: String
    let recordedTransfer: TransferPresentation?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name: String
    @State private var amountText: String
    @State private var direction: BankMovementDirection
    @State private var selectedAccountID: UUID?
    @State private var selectedCategory: String
    @State private var date: Date
    @State private var ownTransfer: Bool
    @State private var transferNeedsReview = false
    @State private var showAccountDirectory = false
    @State private var debitID: UUID?
    @State private var creditID: UUID?
    @State private var rememberAccount = true
    @State private var linkAccountToSource = true
    @State private var showAllOtherAccounts = false
    @State private var rememberMerchant = true

    private var accountRules: BankDraftAccounts { BankDraftAccounts(accounts: accounts, snapshot: BankInboxViewModel.shared.snapshot) }
    private var local: BankAccountDirectory.Resolution { accountRules.resolve(draft) }
    private var localAssociation: BankAccountAssociation { accountRules.resolveAssociation(draft) }
    private var endpoints: BankDraftAccounts.TransferEndpoints {
        accountRules.transferEndpoints(draft)
    }
    private var recordedDebit: Transaction? { recordedTransfer?.debit }
    private var canLinkToRecorded: Bool {
        guard let debit = recordedTransfer?.debit?.account?.id, let credit = recordedTransfer?.credit?.account?.id else { return false }
        return accountRules.permitsLinking(draft, debit: debit, credit: credit, requiresVerifiedEvidence: false)
    }
    private var needsAmountReview: Bool {
        guard let recordedDebit else { return false }
        return draft.foreignAmount(in: currencyCode) != nil || draft.decimalAmount != recordedDebit.amount
    }
    private var activeAccounts: [Account] { accounts.filter { !$0.isArchived } }
    private var activeDigitalAccounts: [Account] { activeAccounts.filter { $0.accountType != .contanti } }
    private var scopeAccountIDs: Set<UUID> { accountRules.scopeAccountIDs(for: draft.sourceId) }
    private var scopedOrderedAccounts: [Account] {
        let byId = Dictionary(activeDigitalAccounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = localAssociation.candidates.compactMap { byId[$0] }
        let rest = activeDigitalAccounts.filter { acc in !ordered.contains(where: { $0.id == acc.id }) }
        return showAllOtherAccounts || localAssociation.scopeEmpty ? ordered + rest : ordered
    }
    private var hasOtherUnlinkedAccounts: Bool {
        !localAssociation.scopeEmpty && activeDigitalAccounts.contains { !scopeAccountIDs.contains($0.id) }
    }
    private var selectedAccountOutsideScope: Bool {
        guard let id = accountID else { return false }
        return activeDigitalAccounts.contains(where: { $0.id == id }) && !scopeAccountIDs.contains(id)
    }
    private var accountID: UUID? {
        if localAssociation.locked, let id = localAssociation.accountId { return id }
        return selectedAccountID
    }
    private var fromID: UUID? { recordedTransfer?.debit?.account?.id ?? endpoints.debit.accountID ?? debitID }
    private var toID: UUID? { recordedTransfer?.credit?.account?.id ?? endpoints.credit.accountID ?? creditID }

    init(draft: BankDraftItem, accounts: [Account], categories: [Category], currencyCode: String,
         suggestsTransfer: Bool = false, recordedTransfer: TransferPresentation? = nil,
         prefilledCreditAccountId: UUID? = nil) {
        self.draft = draft
        self.accounts = accounts
        self.categories = categories
        self.currencyCode = currencyCode
        self.recordedTransfer = recordedTransfer
        _name = State(initialValue: draft.displayName)
        if let recordedDebit = recordedTransfer?.debit {
            let needsReview = draft.foreignAmount(in: currencyCode) != nil || draft.decimalAmount != recordedDebit.amount
            _amountText = State(initialValue: needsReview ? "" : "\(recordedDebit.amount)")
        } else if let cents = draft.amountCents, draft.foreignAmount(in: currencyCode) == nil {
            let dec = Decimal(cents) / Decimal(100)
            _amountText = State(initialValue: "\(dec)")
        } else {
            _amountText = State(initialValue: "")
        }
        _direction = State(initialValue: draft.direction)
        // Regola d'oro §27.2: precompila SOLO se verified o probable; nel dubbio (choose/conflict) resta nil.
        let initialAssoc = BankDraftAccounts(accounts: accounts, snapshot: BankInboxViewModel.shared.snapshot)
            .resolveAssociation(draft)
        _selectedAccountID = State(initialValue: initialAssoc.state == .probable ? initialAssoc.accountId : nil)
        _ownTransfer = State(initialValue: recordedTransfer != nil || suggestsTransfer || prefilledCreditAccountId != nil)
        _debitID = State(initialValue: prefilledCreditAccountId != nil && draft.direction == .out ? initialAssoc.accountId : nil)
        _creditID = State(initialValue: prefilledCreditAccountId)
        _selectedCategory = State(initialValue: draft.suggestedCategory ?? "Altro")
        _date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds)))
    }

    private var parsedDecimal: Decimal? {
        let normalized = amountText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard normalized.range(of: #"^[0-9]+(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let d = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), d > 0 else {
            return nil
        }
        return d
    }

    var body: some View {
        NavigationStack {
            Form {
                if !ownTransfer, let orig = draft.cleanedMerchant, !orig.isEmpty {
                    Section {
                        LabeledContent(L("bank_notif_original_merchant", "Esercente originale"), value: orig)
                    }
                }
                Section {
                    if draft.awaitsSettlement == true {
                        Text(L("bank_notif_awaits_settlement", "In attesa di contabilizzazione"))
                    }
                    if transferNeedsReview {
                        Text(ownTransfer
                             ? (BankInboxViewModel.shared.lastConfirmationError?.localizedMessage()
                                ?? L("bank_notif_transfer_review", "Giroconto non salvato. Controlla i conti e le notifiche collegate."))
                             : L("bank_accounts_confirm_review", "Ricontrolla i dati della bozza e il conto."))
                            .foregroundStyle(DS.negative)
                    }
                    if draft.accountEvidence?.settlement == true {
                        Text("bank_accounts_settlement_check").foregroundStyle(DS.plannedText)
                    }
                    if let fx = draft.foreignAmount(in: currencyCode) {
                        Text(String(format: L("bank_notif_fx_notice", "%@: inserisci l'importo addebitato nella tua valuta"), fx))
                    }
                    if recordedTransfer != nil {
                        Text(L("bank_notif_transfer_already_recorded", "Giroconto già registrato"))
                    } else if BankFeatureFlags.genericNotificationsEnabled {
                        Toggle(NSLocalizedString("Trasferimento tra conti", comment: ""), isOn: $ownTransfer)
                            .accessibilityIdentifier("bank_draft_own_transfer")
                    }
                    if !ownTransfer {
                        TextField(NSLocalizedString("Nome", comment: ""), text: $name)
                    }
                    if let recordedDebit {
                        LabeledContent(
                            L("bank_notif_transfer_recorded_amount", "Importo registrato"), value: recordedDebit.amount.currencyFormatted
                        )
                        if needsAmountReview {
                            Text("bank_notif_transfer_amount_review").foregroundStyle(DS.plannedText)
                            TextField("bank_notif_transfer_amount_to_confirm", text: $amountText)
                                .keyboardType(.decimalPad)
                        }
                    } else {
                        TextField(NSLocalizedString("Importo", comment: ""), text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                    if !ownTransfer {
                        Picker(NSLocalizedString("Tipo", comment: ""), selection: $direction) {
                            Text("—").tag(BankMovementDirection.unknown)
                            Text(NSLocalizedString("Uscita", comment: "")).tag(BankMovementDirection.out)
                            Text(NSLocalizedString("Entrata", comment: "")).tag(BankMovementDirection.in)
                        }
                        .pickerStyle(.segmented)
                    }
                    if let recordedDebit {
                        LabeledContent(NSLocalizedString("Data", comment: "")) {
                            Text(recordedDebit.date, format: .dateTime.day().month().year().hour().minute())
                        }
                    } else {
                        DatePicker(NSLocalizedString("Data", comment: ""), selection: $date, displayedComponents: [.date, .hourAndMinute])
                    }
                }
                if ownTransfer {
                    Section {
                        if let recordedTransfer {
                            LabeledContent(NSLocalizedString("Trasferimento", comment: ""), value: recordedTransfer.route)
                            if !canLinkToRecorded {
                                if draft.accountEvidence?.ambiguous == true {
                                    Text("bank_accounts_confirm_review").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
                                } else {
                                    associationHelp([], requiresRuleChange: true)
                                }
                            }
                        } else {
                            accountField("Da", resolution: endpoints.debit, selection: $debitID,
                                         identifier: "bank_draft_transfer_from")
                            accountField("A", resolution: endpoints.credit, selection: $creditID,
                                         identifier: "bank_draft_transfer_to")
                            associationHelp([endpoints.debit, endpoints.credit], requiresRuleChange: endpoints.contradictsVerifiedRoute)
                            if let evidence = draft.accountEvidence, !evidence.ambiguous, !evidence.settlement,
                               [evidence.debit, evidence.credit, evidence.local].contains(where: { $0.count == 1 }) {
                                Toggle("bank_accounts_remember_candidate", isOn: $rememberAccount)
                            }
                        }
                    }
                } else {
                    Section {
                        singleAccountField()
                        if hasOtherUnlinkedAccounts && !showAllOtherAccounts && !localAssociation.locked {
                            Button(L("bank_notif_other_account", "Un altro conto…")) {
                                showAllOtherAccounts = true
                            }
                            .tint(DS.accent)
                            .accessibilityIdentifier("bank_draft_other_account")
                        }
                        associationHelp([local])
                        if !localAssociation.locked,
                           let firstId = localAssociation.unknownIdentifiers.first ?? draft.accountEvidence?.local.first,
                           draft.accountEvidence?.ambiguous != true, draft.accountEvidence?.settlement != true {
                            let label: String = firstId.kind == .alias
                                ? String.localizedStringWithFormat(L("bank_notif_remember_alias", "Ricorda %@ per questo conto"), firstId.suffix)
                                : String.localizedStringWithFormat(L("bank_notif_remember_card_suffix", "Ricorda ••%@ per questo conto"), firstId.suffix)
                            Toggle(label, isOn: $rememberAccount)
                                .accessibilityIdentifier("bank_draft_remember_identifier")
                        }
                        if BankFeatureFlags.genericNotificationsEnabled &&
                            !localAssociation.locked && BankAccountDirectory.isConcreteSource(draft.sourceId) &&
                            (localAssociation.scopeEmpty || selectedAccountOutsideScope) {
                            Toggle(
                                String.localizedStringWithFormat(
                                    L("bank_notif_link_account_to_source", "Collega questo conto a %@"),
                                    draft.sourceLabel
                                ),
                                isOn: $linkAccountToSource
                            )
                            .accessibilityIdentifier("bank_draft_link_to_source")
                        }
                        Picker(NSLocalizedString("Categoria", comment: ""), selection: $selectedCategory) {
                            ForEach(categories.map(\.name), id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                        if draft.cleanedMerchant != nil {
                            Toggle(L("bank_notif_remember_merchant", "Ricorda nome e categoria per questo esercente"), isOn: $rememberMerchant)
                        }
                    }
                }
            }
            .sheet(isPresented: $showAccountDirectory) {
                if BankFeatureFlags.genericNotificationsEnabled {
                    BankAccountCatalogSheet(initialAccountID: ownTransfer ? (fromID ?? toID) : accountID)
                } else {
                    WalletLinkedAccountsSheet(initialAccountID: accountID)
                }
            }
            .navigationTitle(L("bank_notif_edit_title", "Modifica bozza"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(recordedTransfer == nil
                           ? L("bank_notif_confirm_cta", "Conferma")
                           : L("bank_notif_transfer_link", "Collega avviso")) {
                        guard let dec = confirmationAmount else { return }
                        if ownTransfer {
                            guard let debit = activeAccounts.first(where: { $0.id == fromID }),
                                  let credit = activeAccounts.first(where: { $0.id == toID }) else { return }
                            Task {
                                let ok = await BankDraftConfirmationService.confirmOwnTransfer(
                                    draft, amount: dec, date: date, debit: debit, credit: credit,
                                    currency: currencyCode, rememberAccounts: rememberAccount, context: context
                                )
                                if ok { dismiss() } else { transferNeedsReview = true }
                            }
                            return
                        }
                        guard let acc = activeAccounts.first(where: { $0.id == accountID }) else { return }
                        let hasUnknownIdentifier = !localAssociation.locked &&
                            !(localAssociation.unknownIdentifiers.isEmpty && (draft.accountEvidence?.local.isEmpty ?? true))
                        let shouldLinkScope = BankFeatureFlags.genericNotificationsEnabled &&
                            !localAssociation.locked && BankAccountDirectory.isConcreteSource(draft.sourceId) &&
                            (localAssociation.scopeEmpty || selectedAccountOutsideScope) && linkAccountToSource
                        Task {
                            let tx = await BankDraftConfirmationService.confirmDraft(
                                draft,
                                name: name,
                                amount: dec,
                                direction: direction,
                                categoryName: selectedCategory,
                                date: date,
                                account: acc,
                                enteredCurrency: currencyCode,
                                verifyIdentifierOnConfirm: hasUnknownIdentifier && rememberAccount,
                                linkAccountToSource: shouldLinkScope,
                                rememberAccount: rememberAccount,
                                rememberMerchant: rememberMerchant,
                                categories: categories,
                                context: context
                            )
                            if tx != nil { dismiss() } else { transferNeedsReview = true }
                        }
                    }
                    .disabled(draft.awaitsSettlement == true || draft.possibleDuplicateOfId != nil || confirmationAmount == nil ||
                              (ownTransfer ? fromID == nil || toID == nil || fromID == toID ||
                                           (recordedTransfer == nil ? endpoints.contradictsVerifiedRoute : !canLinkToRecorded)
                                           : accountID == nil || direction == .unknown))
                    .accessibilityIdentifier("bank_draft_confirm")
                }
            }
        }
    }

    @ViewBuilder
    private func singleAccountField() -> some View {
        let title = NSLocalizedString("Conto", comment: "")
        if localAssociation.locked, let id = localAssociation.accountId, let account = activeAccounts.first(where: { $0.id == id }) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                Text(title)
                Spacer(minLength: DS.Space.s)
                Image(systemName: "lock")
                    .accessibilityHidden(true)
                Text(account.name)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(DS.ink)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text("bank_accounts_verified"))
            .accessibilityIdentifier("bank_draft_account_locked")
        } else {
            Picker(title, selection: $selectedAccountID) {
                Text("—").tag(nil as UUID?)
                ForEach(scopedOrderedAccounts) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
            .accessibilityIdentifier("bank_draft_account")
            if localAssociation.state == .probable, selectedAccountID == localAssociation.accountId {
                Label(
                    localAssociation.reason == .assumedWalletCard
                        ? L("bank_notif_probable_wallet_assumed", "Carta Wallet presunta")
                        : String.localizedStringWithFormat(L("bank_notif_probable_unique_source", "Unico conto collegato a %@"), draft.sourceLabel),
                    systemImage: "lock.open"
                )
                .font(DS.Typo.caption)
                .foregroundStyle(DS.plannedText)
            }
        }
    }

    @ViewBuilder
    private func accountField(_ label: String, resolution: BankAccountDirectory.Resolution,
                              selection: Binding<UUID?>, identifier: String) -> some View {
        let title = NSLocalizedString(label, comment: "")
        if let id = resolution.accountID, let account = activeAccounts.first(where: { $0.id == id }) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                Text(title)
                Spacer(minLength: DS.Space.s)
                Image(systemName: "lock")
                    .accessibilityHidden(true)
                Text(account.name)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(DS.ink)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text("bank_accounts_verified"))
            .accessibilityIdentifier(identifier + "_locked")
        } else {
            Picker(title, selection: selection) {
                Text("—").tag(nil as UUID?)
                ForEach(activeAccounts) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
            .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder
    private func associationHelp(_ resolutions: [BankAccountDirectory.Resolution], requiresRuleChange: Bool = false) -> some View {
        if requiresRuleChange {
            Text("bank_accounts_transfer_conflict").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
        } else if resolutions.contains(.conflict) {
            Text("bank_accounts_conflict_hint").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
        } else if resolutions.contains(where: { $0.accountID != nil }) {
            Text("bank_accounts_verified_hint").font(DS.Typo.caption).foregroundStyle(DS.smoke)
        }
        if requiresRuleChange || resolutions.contains(.conflict) || resolutions.contains(where: { $0.accountID != nil }) {
            Button("bank_accounts_manage") { showAccountDirectory = true }
                .tint(DS.accent)
                .accessibilityIdentifier("bank_draft_manage_accounts")
        }
    }

    private var confirmationAmount: Decimal? {
        guard let recordedDebit else { return parsedDecimal }
        return !needsAmountReview || parsedDecimal == recordedDebit.amount ? recordedDebit.amount : nil
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}
