import SwiftData
import SwiftUI

/// S-93a · Controlli Wallet per singolo conto in «Modifica conto» / «Nuovo conto».
/// Sostituisce il vecchio blocco generico «Collega il conto tramite notifiche».
struct WalletAccountOptionSection: View {
    let accountId: UUID
    let accountName: String
    @Binding var enabled: Bool
    @Binding var digits: [String]
    let otherAccountOwners: [String: (id: UUID, name: String)]
    var onMoveConflict: ((String, UUID) -> Void)? = nil

    @State private var showManage = false
    @State private var showReceptionSheet = false
    private var vm: BankInboxViewModel { .shared }

    private var summaryText: String {
        if !enabled {
            return L("wallet_account_toggle_hint_off", "Riconosci i pagamenti Wallet fatti con questo conto")
        }
        if digits.isEmpty {
            return L("wallet_account_no_digits", "Nessuna cifra impostata")
        }
        return digits.map { "••\($0)" }.joined(separator: ", ")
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
                Toggle("", isOn: Binding(
                    get: { enabled },
                    set: { next in
                        if next && !enabled {
                            // Regola (d): riaccensione da spento -> azzera tutte le 4 cifre registrate
                            digits = []
                        }
                        enabled = next
                    }
                ))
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
                        if !digits.isEmpty {
                            Text(digits.count.formatted())
                                .font(DS.Typo.caption.monospacedDigit())
                                .foregroundStyle(DS.smoke)
                        }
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
            WalletAssociationsSheet(
                accountId: accountId,
                accountName: accountName,
                mode: .draft(
                    enabled: $enabled,
                    digits: $digits,
                    otherOwners: otherAccountOwners,
                    onMoveConflict: onMoveConflict
                )
            )
        }
        .sheet(isPresented: $showReceptionSheet) {
            NavigationStack {
                AutomationPage("wallet_settings_title") {
                    BankReceptionToggle()
                }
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

/// S-93a · Schermata «Gestisci associazioni» per le ultime 4 cifre di un singolo conto.
/// Riusata sia da «Modifica conto» (modalità draft) sia da «Conti collegati» (modalità live).
struct WalletAssociationsSheet: View {
    enum Mode {
        case live(activeAccounts: [Account])
        case draft(
            enabled: Binding<Bool>,
            digits: Binding<[String]>,
            otherOwners: [String: (id: UUID, name: String)],
            onMoveConflict: ((String, UUID) -> Void)?
        )
    }

    let accountId: UUID
    let accountName: String
    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @State private var editorTarget: EditorTarget?
    @State private var pendingConflict: ConflictPrompt?
    @State private var inlineError: String?
    @State private var pendingDeleteDigits: String?
    @State private var saving = false
    private var vm: BankInboxViewModel { .shared }

    private struct EditorTarget: Identifiable {
        let id = UUID()
        let oldDigits: String? // nil = aggiungi, non-nil = modifica
    }

    private struct ConflictPrompt: Identifiable {
        let id = UUID()
        let oldDigits: String?
        let newDigits: String
        let otherAccountId: UUID
        let otherAccountName: String
    }

    private var currentDigits: [String] {
        switch mode {
        case .live:
            return vm.snapshot.walletActiveDigits(for: accountId)
        case .draft(_, let digits, _, _):
            return digits.wrappedValue
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.m) {
                    Text(L("wallet_digits_explanation", "Inserisci le ultime 4 cifre delle carte collegate a questo conto nel Wallet del telefono."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)

                    if let inlineError {
                        Text(inlineError)
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.danger)
                            .accessibilityIdentifier("wallet_digits_inline_error")
                    }

                    if currentDigits.isEmpty {
                        AutomationCard {
                            VStack(alignment: .leading, spacing: DS.Space.xs) {
                                Text(L("wallet_digits_empty_title", "Nessuna carta associata"))
                                    .font(DS.Typo.rowName.weight(.semibold))
                                    .foregroundStyle(DS.ink)
                                Text(L("wallet_digits_empty_body", "Tocca «Aggiungi cifre» per abbinare le ultime 4 cifre della tua carta Wallet."))
                                    .font(DS.Typo.secondary)
                                    .foregroundStyle(DS.smoke)
                            }
                        }
                        .accessibilityIdentifier("wallet_digits_empty")
                    } else {
                        VStack(spacing: DS.Space.s) {
                            ForEach(currentDigits, id: \.self) { digits in
                                AutomationCard {
                                    HStack(spacing: DS.Space.m) {
                                        Image(systemName: "creditcard.fill")
                                            .font(DS.Typo.rowName)
                                            .foregroundStyle(DS.accent)
                                            .accessibilityHidden(true)
                                        Text("•••• \(digits)")
                                            .font(DS.Typo.rowName.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(DS.ink)
                                        Spacer()
                                        Button {
                                            inlineError = nil
                                            editorTarget = EditorTarget(oldDigits: digits)
                                        } label: {
                                            Image(systemName: "pencil")
                                                .font(DS.Typo.rowName)
                                                .foregroundStyle(DS.accent)
                                                .frame(width: 44, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(Text(NSLocalizedString("Modifica", comment: "")))
                                        .accessibilityIdentifier("btn_walletEditDigits_\(digits)")

                                        Button(role: .destructive) {
                                            inlineError = nil
                                            pendingDeleteDigits = digits
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(DS.Typo.rowName)
                                                .foregroundStyle(DS.danger)
                                                .frame(width: 44, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(Text(NSLocalizedString("Elimina", comment: "")))
                                        .accessibilityIdentifier("btn_walletDeleteDigits_\(digits)")
                                    }
                                    .frame(minHeight: 44)
                                }
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("wallet_digits_row_\(digits)")
                            }
                        }
                    }

                    Button {
                        inlineError = nil
                        editorTarget = EditorTarget(oldDigits: nil)
                    } label: {
                        HStack(spacing: DS.Space.s) {
                            Image(systemName: "plus")
                                .font(DS.Typo.rowName.weight(.semibold))
                            Text(L("wallet_add_digits", "Aggiungi cifre"))
                                .font(DS.Typo.rowName.weight(.semibold))
                        }
                        .foregroundStyle(DS.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DS.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                    .padding(.top, DS.Space.xs)
                    .accessibilityIdentifier("btn_walletAddDigits")
                }
                .padding(DS.Layout.margin)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .background(DS.paper)
            .navigationTitle(accountName.isEmpty ? L("wallet_manage_associations", "Gestisci associazioni") : accountName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                        .accessibilityIdentifier("btn_walletAssocClose")
                }
            }
            .sheet(item: $editorTarget) { target in
                WalletDigitsInputSheet(
                    initialDigits: target.oldDigits ?? "",
                    isEditing: target.oldDigits != nil,
                    onSubmit: { newDigits in
                        await handleSaveDigits(oldDigits: target.oldDigits, newRaw: newDigits, moveFromConflict: false)
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .alert(
                L("wallet_digits_conflict_title", "Cifre già collegate"),
                isPresented: Binding(
                    get: { pendingConflict != nil },
                    set: { if !$0 { pendingConflict = nil } }
                ),
                presenting: pendingConflict
            ) { conflict in
                Button(
                    String.localizedStringWithFormat(
                        L("wallet_digits_conflict_keep_other", "Tieni su %@"),
                        conflict.otherAccountName
                    ),
                    role: .cancel
                ) {
                    pendingConflict = nil
                }
                Button(
                    String.localizedStringWithFormat(
                        L("wallet_digits_conflict_move_here", "Sposta su %@"),
                        accountName
                    )
                ) {
                    let chosen = conflict
                    pendingConflict = nil
                    Task {
                        _ = await handleSaveDigits(
                            oldDigits: chosen.oldDigits,
                            newRaw: chosen.newDigits,
                            moveFromConflict: true
                        )
                    }
                }
            } message: { conflict in
                Text(String.localizedStringWithFormat(
                    L("wallet_digits_conflict_message", "Le cifre ••%@ sono già collegate a %@. Vuoi spostarle su %@ o lasciarle dove sono?"),
                    conflict.newDigits,
                    conflict.otherAccountName,
                    accountName
                ))
            }
            .alert(
                NSLocalizedString("Elimina", comment: ""),
                isPresented: Binding(
                    get: { pendingDeleteDigits != nil },
                    set: { if !$0 { pendingDeleteDigits = nil } }
                ),
                presenting: pendingDeleteDigits
            ) { digits in
                Button(NSLocalizedString("Annulla", comment: ""), role: .cancel) {
                    pendingDeleteDigits = nil
                }
                Button(NSLocalizedString("Elimina", comment: ""), role: .destructive) {
                    let target = digits
                    pendingDeleteDigits = nil
                    Task { await handleDeleteDigits(target) }
                }
            } message: { digits in
                Text(String.localizedStringWithFormat(
                    L("wallet_digits_delete_confirm", "Rimuovere le cifre •••• %@ da questo conto?"),
                    digits
                ))
            }
        }
    }

    private func handleSaveDigits(oldDigits: String?, newRaw: String, moveFromConflict: Bool) async -> String? {
        guard let clean = BankInboxStore.normalizeWalletLast4(newRaw) else {
            return L("wallet_digits_invalid", "Inserisci esattamente 4 cifre numeriche.")
        }
        if let old = oldDigits, old == clean { return nil }

        switch mode {
        case .draft(let enabledBinding, let digitsBinding, let otherOwners, let onMoveConflict):
            if digitsBinding.wrappedValue.contains(clean) {
                return L("wallet_digits_duplicate_same", "Queste cifre sono già collegate a questo conto.")
            }
            if let owner = otherOwners[clean] {
                if !moveFromConflict {
                    editorTarget = nil
                    pendingConflict = ConflictPrompt(
                        oldDigits: oldDigits,
                        newDigits: clean,
                        otherAccountId: owner.id,
                        otherAccountName: owner.name
                    )
                    return nil
                }
                onMoveConflict?(clean, owner.id)
            }
            var updated = digitsBinding.wrappedValue
            if let old = oldDigits {
                updated.removeAll { $0 == old }
            }
            updated.append(clean)
            updated.sort()
            digitsBinding.wrappedValue = updated
            enabledBinding.wrappedValue = true
            return nil

        case .live(let activeAccounts):
            guard FullAccessGate.allowWrite() else { return nil }
            saving = true
            defer { saving = false }
            let activeIDs = Set(activeAccounts.map(\.id))
            let result: WalletDigitMutationResult
            if let old = oldDigits {
                result = await vm.editWalletDigits(
                    oldDigits: old,
                    newRawDigits: clean,
                    for: accountId,
                    activeAccountIds: activeIDs,
                    moveFromConflict: moveFromConflict
                )
            } else {
                result = await vm.addWalletDigits(
                    clean,
                    for: accountId,
                    activeAccountIds: activeIDs,
                    moveFromConflict: moveFromConflict
                )
            }
            switch result {
            case .saved:
                return nil
            case .invalidDigits:
                return L("wallet_digits_invalid", "Inserisci esattamente 4 cifre numeriche.")
            case .duplicateInSameAccount:
                return L("wallet_digits_duplicate_same", "Queste cifre sono già collegate a questo conto.")
            case .conflictWithAccount(let otherId):
                let otherName = activeAccounts.first(where: { $0.id == otherId })?.name ?? L("Conto", "Conto")
                editorTarget = nil
                pendingConflict = ConflictPrompt(
                    oldDigits: oldDigits,
                    newDigits: clean,
                    otherAccountId: otherId,
                    otherAccountName: otherName
                )
                return nil
            case .failed:
                return L("bank_accounts_save_failed", "Salvataggio non riuscito.")
            }
        }
    }

    private func handleDeleteDigits(_ digits: String) async {
        switch mode {
        case .draft(_, let digitsBinding, _, _):
            digitsBinding.wrappedValue.removeAll { $0 == digits }
        case .live:
            guard FullAccessGate.allowWrite() else { return }
            saving = true
            _ = await vm.removeWalletDigits(digits, for: accountId)
            saving = false
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

private struct WalletDigitsInputSheet: View {
    let initialDigits: String
    let isEditing: Bool
    let onSubmit: (String) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var input: String
    @State private var errorMessage: String?
    @State private var saving = false

    init(initialDigits: String, isEditing: Bool, onSubmit: @escaping (String) async -> String?) {
        self.initialDigits = initialDigits
        self.isEditing = isEditing
        self.onSubmit = onSubmit
        _input = State(initialValue: initialDigits)
    }

    private var normalized: String? {
        BankInboxStore.normalizeWalletLast4(input)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                Text(L("wallet_digits_input_hint", "Inserisci le ultime 4 cifre della carta nel Wallet."))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: DS.Space.s) {
                    Text("••••")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(DS.smoke)
                    TextField("1234", text: $input)
                        .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(DS.ink)
                        .keyboardType(.numberPad)
                        .onChange(of: input) { _, next in
                            let filtered = String(next.filter { $0.isASCII && $0.isNumber }.prefix(4))
                            if filtered != next { input = filtered }
                            errorMessage = nil
                        }
                        .accessibilityIdentifier("tf_walletDigitsInput")
                }
                .padding(DS.Space.m)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))

                if let errorMessage {
                    Text(errorMessage)
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.danger)
                        .accessibilityIdentifier("wallet_digits_input_error")
                }

                PrimaryButton(title: LocalizedStringKey(NSLocalizedString("Salva", comment: ""))) {
                    guard !saving else { return }
                    saving = true
                    Task {
                        let err = await onSubmit(input)
                        saving = false
                        if let err {
                            errorMessage = err
                        } else {
                            dismiss()
                        }
                    }
                }
                .disabled(normalized == nil || saving)
                .accessibilityIdentifier("btn_walletDigitsSave")

                Spacer()
            }
            .padding(DS.Layout.margin)
            .background(DS.paper)
            .navigationTitle(isEditing
                             ? L("wallet_edit_digits_title", "Modifica cifre")
                             : L("wallet_add_digits", "Aggiungi cifre"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
            }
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
                    Text(L("wallet_linked_accounts_caption", "Attiva Wallet per i conti che usi col telefono e imposta le ultime 4 cifre delle carte."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(activeDigitalAccounts) { account in
                        accountCard(account)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                        .accessibilityIdentifier("btn_bankAccounts_close")
                }
            }
            .sheet(item: $managingAccount) { account in
                WalletAssociationsSheet(
                    accountId: account.id,
                    accountName: account.name,
                    mode: .live(activeAccounts: activeDigitalAccounts)
                )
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

    private func accountCard(_ account: Account) -> some View {
        let isEnabled = vm.snapshot.isWalletEnabled(for: account.id)
        let digits = vm.snapshot.walletActiveDigits(for: account.id)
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
                        Text(digits.isEmpty
                             ? L("wallet_account_no_digits", "Nessuna cifra impostata")
                             : digits.map { "••\($0)" }.joined(separator: ", "))
                            .font(DS.Typo.caption.monospacedDigit())
                            .foregroundStyle(digits.isEmpty ? DS.smoke : DS.accent)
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
                        savingAccountId = account.id
                        Task {
                            _ = await vm.setWalletAccountEnabled(accountId: account.id, enabled: next)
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
