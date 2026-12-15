import SwiftUI
import SwiftData

/// Foglio «Registra incasso» (§6.5, mockup 08, A5, A12, A13, casi 5, 9, 18, 21, 26–29).
struct AddSplitPaymentSheet: View {
    let split: Split
    let expense: Transaction
    var initialParticipantId: UUID? = nil

    struct BankProposal {
        let draft: BankDraftItem
        let accountId: UUID
        let participantId: UUID
        let scope: String
        let viewModel: BankInboxViewModel
    }

    var bankProposal: BankProposal? = nil

    @Query private var accounts: [Account]
    @Query private var transactions: [Transaction]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage("currencyCode") private var currencyCode: String = "EUR"
    @AppStorage("homeAccountOrderedShown") private var homeAccountOrderedShown: String = ""

    @State private var splitIndexCache = SplitIndexCache()
    @State private var selectedParticipantId: UUID? = nil
    @State private var amountText: String = ""
    @State private var selectedAccountId: UUID? = nil
    @State private var paymentDate: Date = Date()
    @State private var isOffset: Bool = false
    @State private var didInitialize = false
    /// S-80s: un secondo tocco su «Salva» durante la chiusura del foglio non registra un secondo incasso.
    @State private var didSave = false
    @State private var savingBankPayment = false
    @State private var bankPaymentUnavailable = false
    @FocusState private var amountFocused: Bool

    private var currentResult: SplitResult? {
        splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        ).result(for: split.id)
    }

    private func formattedEditableAmount(_ value: Decimal) -> String {
        let digits = SplitMath.fractionDigits(forCurrencyCode: currencyCode)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return formatter.string(from: value as NSDecimalNumber) ?? value.editableString
    }

    private var participants: [SplitParticipantResult] {
        currentResult?.participants ?? []
    }

    private var selectedParticipant: SplitParticipantResult? {
        guard let pid = selectedParticipantId else { return participants.first }
        return participants.first { $0.id == pid } ?? participants.first
    }

    /// Solo conti non archiviati (caso 21).
    private var availableAccounts: [Account] {
        accounts.filter { !$0.isArchived }
    }

    private var hasCashAccount: Bool {
        availableAccounts.contains { $0.accountType == .contanti }
    }

    private var selectedAccount: Account? {
        guard let id = selectedAccountId else { return nil }
        return availableAccounts.first { $0.id == id }
    }

    private var parsedAmount: Decimal? {
        guard let val = Decimal.parseAmount(amountText),
              val > 0,
              val <= SplitLimits.maxAmount else {
            return nil
        }
        return val
    }

    private var excessAmount: Decimal {
        guard !isOffset,
              let amt = parsedAmount,
              let participant = selectedParticipant else { return .zero }
        return max(.zero, amt - participant.remaining)
    }

    private var offsetExceedsRemaining: Bool {
        guard isOffset,
              let amt = parsedAmount,
              let participant = selectedParticipant else { return false }
        return amt > participant.remaining
    }

    private var isSaveDisabled: Bool {
        guard !didSave, !savingBankPayment, parsedAmount != nil, selectedParticipant != nil else { return true }
        if offsetExceedsRemaining { return true }
        if !isOffset && selectedAccount == nil { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    expenseContextCard
                    Group {
                        payerSection
                        amountSection
                        if !isOffset {
                            accountSection
                        }
                        dateSection
                    }
                    .disabled(bankProposal != nil)
                    if bankProposal == nil {
                        offsetToggleSection
                    }
                    primaryCTAButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .navigationTitle("Registra incasso")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.smoke)
                        .accessibilityIdentifier("btn_cancelSplitPayment")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(isSaveDisabled ? DS.smoke : DS.accent)
                        .disabled(isSaveDisabled)
                        .accessibilityIdentifier("btn_saveSplitPaymentTop")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { amountFocused = false }
                        .foregroundStyle(DS.ink)
                }
            }
            .onAppear {
                if !didInitialize {
                    didInitialize = true
                    initializeDefaults()
                }
            }
            .onChange(of: amountFocused) { wasFocused, isFocused in
                if wasFocused, !isFocused, let parsed = parsedAmount {
                    amountText = formattedEditableAmount(parsed)
                }
            }
        }
        .alert("memory_refund_unavailable", isPresented: $bankPaymentUnavailable) {
            Button("OK", role: .cancel) {}
        }
        .interactiveDismissDisabled(savingBankPayment)
        .presentationBackground(DS.paper)
        .presentationDragIndicator(.visible)
    }

    // MARK: - Context Card (Mockup 08)

    private var expenseContextCard: some View {
        let tint = CategoryTint.tint(for: expense.category)
        let symbol = OverduePlannedMovements.resolvedCategorySymbol(for: expense)
        let totalParts = participants.count + (split.includeMe ? 1 : 0)
        let openCredit = currentResult?.openCredit ?? .zero
        let subtitle = String(
            format: NSLocalizedString("split_payment_context_subtitle", comment: "Date · Total in N"),
            expense.date.dayMonthFormatted,
            expense.amount.currencyFormatted,
            totalParts
        )

        let remainingBadge = Text(String(format: NSLocalizedString("split_payment_remaining_badge", comment: "Remaining X"), openCredit.currencyFormatted))
            .font(DS.Typo.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(DS.plannedText)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    Text(expense.name)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .monospacedDigit()
                        .foregroundStyle(DS.smoke)
                    remainingBadge
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(tint.foreground)
                        .frame(width: 38, height: 38)
                        .background(tint.background, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(expense.name)
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    remainingBadge
                }
            }
        }
        .padding(14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.fog.opacity(0.6)))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Da chi

    private var payerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Da chi")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(participants) { p in
                        let isSelected = p.id == selectedParticipant?.id
                        let name = SplitDeletion.participantDisplayName(name: p.name, order: p.order)
                        let chipText = p.remaining > 0 ? "\(name) · \(p.remaining.currencyFormatted)" : name
                        Button {
                            haptic(.soft)
                            selectedParticipantId = p.id
                            amountText = p.remaining > 0 ? formattedEditableAmount(p.remaining) : ""
                        } label: {
                            Text(chipText)
                                .font(DS.Typo.secondary.weight(isSelected ? .semibold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? DS.surface : DS.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 40)
                                .background(isSelected ? DS.ink : DS.surface, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isSelected ? Color.clear : DS.fog)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("chip_splitPayment_payer_\(p.order)")
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
            }
        }
    }

    // MARK: - Importo ricevuto + Avviso eccedenza

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "split_payment_amount_label")

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text("+\(Decimal.currencySymbol)")
                            .font(DS.Typo.sectionTitle)
                            .foregroundStyle(DS.accent)
                        TextField("0", text: $amountText)
                            .font(DS.Typo.heroAmountSm)
                            .foregroundStyle(DS.ink)
                            .keyboardType(.decimalPad)
                            .focused($amountFocused)
                            .accessibilityIdentifier("tf_splitPayment_amount")
                    }
                    if let p = selectedParticipant {
                        Text(String(format: NSLocalizedString("split_payment_owed_hint", comment: "owed X"), p.remaining.currencyFormatted))
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                    }
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("+\(Decimal.currencySymbol)")
                        .font(DS.Typo.sectionTitle)
                        .foregroundStyle(DS.accent)
                    TextField("0", text: $amountText)
                        .font(DS.Typo.heroAmountSm)
                        .foregroundStyle(DS.ink)
                        .keyboardType(.decimalPad)
                        .focused($amountFocused)
                        .accessibilityIdentifier("tf_splitPayment_amount")
                    Spacer(minLength: 8)
                    if let p = selectedParticipant {
                        Text(String(format: NSLocalizedString("split_payment_owed_hint", comment: "owed X"), p.remaining.currencyFormatted))
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
            ThinDivider()

            if offsetExceedsRemaining, let p = selectedParticipant {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(DS.danger)
                        .padding(.top, 2)
                    Text(
                        String(
                            format: NSLocalizedString("split_offset_exceeds_remaining", comment: "Offset cannot exceed remaining"),
                            p.remaining.currencyFormatted
                        )
                    )
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.danger)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.danger.opacity(0.45)))
                .accessibilityIdentifier("splitPayment_offsetError")
            } else if excessAmount > 0, let p = selectedParticipant {
                let name = SplitDeletion.participantDisplayName(name: p.name, order: p.order)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(DS.plannedText)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    Text(
                        String(
                            format: NSLocalizedString("split_payment_excess_warning", comment: "Excess warning in payment sheet"),
                            name,
                            p.remaining.currencyFormatted,
                            excessAmount.currencyFormatted
                        )
                    )
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.plannedText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.planned.opacity(0.45)))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("splitPayment_excessWarning")
            }
        }
    }

    // MARK: - Conto di accredito (A13, caso 21)

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "split_payment_account_label")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableAccounts) { acc in
                        let isSelected = acc.id == selectedAccountId
                        Button {
                            haptic(.soft)
                            selectedAccountId = acc.id
                        } label: {
                            Text(acc.name)
                                .font(DS.Typo.secondary.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? DS.surface : DS.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 40)
                                .background(isSelected ? DS.ink : DS.surface, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(isSelected ? Color.clear : DS.fog)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("chip_splitPayment_account_\(acc.name)")
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
            }

            if !hasCashAccount {
                Button {
                    haptic(.soft)
                    createAndSelectCashAccount()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .scaledFont(size: 13, weight: .semibold)
                        Text("Crea conto Contanti")
                            .font(DS.Typo.secondary.weight(.semibold))
                    }
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 42)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(DS.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_createCashAccount")
            }
        }
    }

    // MARK: - Data incasso (A12: solo fino a oggi)

    private var dateSection: some View {
        let content = Group {
            VStack(alignment: .leading, spacing: 2) {
                Text("split_payment_date_title")
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.ink)
                Text("split_payment_date_subtitle")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            DatePicker(
                "",
                selection: $paymentDate,
                in: ...Date(),
                displayedComponents: .date
            )
            .labelsHidden()
            .tint(DS.accent)
            .accessibilityIdentifier("dp_splitPayment_date")
        }

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { content }
            } else {
                HStack(alignment: .center) { content }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.fog.opacity(0.6)))
    }

    // MARK: - Compensato (caso 9)

    private var offsetToggleSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Senza movimento di denaro (compensato)")
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.ink)
                Text("split_payment_offset_subtitle")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOffset)
                .labelsHidden()
                .tint(DS.accent)
                .accessibilityLabel(Text("Senza movimento di denaro (compensato)"))
                .accessibilityIdentifier("toggle_splitPayment_offset")
        }
        .padding(14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.fog.opacity(0.6)))
    }

    // MARK: - Primary CTA (Mockup 08)

    private var primaryCTAButton: some View {
        let label: String = {
            if let amt = parsedAmount {
                return String(
                    format: NSLocalizedString("split_payment_cta_with_amount", comment: "Record payment · +X"),
                    amt.currencyFormatted
                )
            }
            return NSLocalizedString("Registra incasso", comment: "Record payment CTA")
        }()

        return Button {
            haptic(.success)
            save()
        } label: {
            Text(label)
                .font(DS.Typo.rowName.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(DS.onAccent)
                .frame(maxWidth: .infinity, minHeight: DS.Layout.buttonHeight)
                .background(DS.accent.opacity(isSaveDisabled ? 0.35 : 1), in: RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
        }
        .buttonStyle(.plain)
        .disabled(isSaveDisabled)
        .accessibilityIdentifier("btn_saveSplitPayment")
    }

    // MARK: - Initialization & Mutations

    private func initializeDefaults() {
        if let proposal = bankProposal {
            selectedParticipantId = proposal.participantId
            selectedAccountId = proposal.accountId
            amountText = proposal.draft.decimalAmount.map(formattedEditableAmount) ?? ""
            paymentDate = Date(timeIntervalSince1970: TimeInterval(proposal.draft.eventAtEpochSeconds))
            return
        }
        let initialP: SplitParticipantResult? = {
            if let pid = initialParticipantId, let found = participants.first(where: { $0.id == pid }) {
                return found
            }
            return participants.first(where: { $0.remaining > 0 }) ?? participants.first
        }()
        selectedParticipantId = initialP?.id
        if let rem = initialP?.remaining, rem > 0 {
            amountText = formattedEditableAmount(rem)
        }

        if let expenseAcc = expense.account, !expenseAcc.isArchived {
            selectedAccountId = expenseAcc.id
        } else {
            selectedAccountId = availableAccounts.first?.id
        }
    }

    private func createAndSelectCashAccount() {
        guard FullAccessGate.allowWrite() else { return }
        let cashAccount = Account(
            name: NSLocalizedString("Contanti", comment: "Cash account default name"),
            type: .contanti,
            initialBalance: 0,
            isExcludedFromTotal: false
        )
        context.insert(cashAccount)
        let existing = homeAccountOrderedShown.isEmpty ? [] : homeAccountOrderedShown.split(separator: ",").map(String.init)
        homeAccountOrderedShown = ([cashAccount.id.uuidString] + existing).joined(separator: ",")
        if context.safeSave() {
            selectedAccountId = cashAccount.id
        }
    }

    private func save() {
        guard FullAccessGate.allowWrite() else { return }
        guard !didSave, let amount = parsedAmount, let participant = selectedParticipant, !isSaveDisabled else { return }
        if let proposal = bankProposal {
            saveBankPayment(proposal)
            return
        }
        // A12: mai data futura.
        let safeDate = min(paymentDate, Date())

        if isOffset {
            let payment = SplitPayment(
                splitId: split.id,
                participantId: participant.id,
                kind: SplitLimits.paymentKindOffset,
                amount: amount,
                transactionId: nil,
                date: safeDate
            )
            context.insert(payment)
            guard context.safeSave() else { return }
            didSave = true
            dismiss()
        } else {
            guard let account = selectedAccount else { return }
            guard insertMoneyPayment(amount: amount, participant: participant, account: account, date: safeDate) else { return }
            didSave = true
            dismiss()
        }
    }

    private func saveBankPayment(_ proposal: BankProposal) {
        savingBankPayment = true
        Task {
            let saved = await BankDraftConfirmationService.confirmRefund(
                proposal.draft, accountId: proposal.accountId, scope: proposal.scope,
                context: context, viewModel: proposal.viewModel
            ) { id in
                guard let amount = proposal.draft.decimalAmount, let account = selectedAccount,
                      account.id == proposal.accountId,
                      let currentSplits = try? context.fetch(FetchDescriptor<Split>()),
                      let currentPayments = try? context.fetch(FetchDescriptor<SplitPayment>()),
                      let currentTransactions = try? context.fetch(FetchDescriptor<Transaction>()) else { return false }
                if let existing = currentTransactions.first(where: { $0.id == id }) {
                    return existing.amount == amount && existing.account?.id == account.id
                        && currentPayments.contains { $0.transactionId == id && $0.splitId == split.id
                            && $0.participantId == proposal.participantId && $0.kind == SplitLimits.paymentKindMoney }
                }
                let index = SplitSnapshotAdapter.buildIndex(
                    splits: currentSplits, payments: currentPayments, transactions: currentTransactions,
                    currencyCode: currencyCode
                )
                guard !index.hasDuplicateSplits(forExpenseId: expense.id),
                      let result = index.result(for: split.id), result.isValid, result.status == .open,
                      let participant = result.participants.first(where: { $0.id == proposal.participantId }),
                      participant.remaining >= amount else { return false }
                return insertMoneyPayment(
                    amount: amount, participant: participant, account: account, date: min(paymentDate, Date()), id: id
                )
            }
            savingBankPayment = false
            if saved {
                didSave = true
                dismiss()
            } else {
                bankPaymentUnavailable = true
            }
        }
    }

    private func insertMoneyPayment(
        amount: Decimal, participant: SplitParticipantResult, account: Account, date: Date, id: UUID? = nil
    ) -> Bool {
        let participantName = SplitDeletion.participantDisplayName(name: participant.name, order: participant.order)
        let txTitle = String(
            format: NSLocalizedString("split_reimbursement_title_format", comment: "Reimbursement · Expense · Person"),
            expense.name,
            participantName
        )
        let reimbursementTx = Transaction(
            name: txTitle,
            amount: amount,
            type: .entrata,
            category: expense.category,
            categoryIcon: expense.categoryIcon,
            date: date,
            isDone: true,
            isFixed: false,
            notes: "",
            account: account
        )
        if let id { reimbursementTx.id = id }
        let payment = SplitPayment(
            splitId: split.id,
            participantId: participant.id,
            kind: SplitLimits.paymentKindMoney,
            amount: amount,
            transactionId: reimbursementTx.id,
            date: date
        )
        context.insert(reimbursementTx)
        context.insert(payment)
        // Salvataggio atomico (§6.5): movimento + incasso nella stessa transazione SwiftData.
        guard context.safeSave() else {
            if id != nil {
                context.delete(payment)
                context.delete(reimbursementTx)
            }
            return false
        }
        return true
    }

}
