import SwiftUI
import SwiftData

struct AddTransactionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var recurrenceStatus = RecurrenceOperationStatus()
    @Query private var accounts: [Account]
    @Query private var rules: [RecurringRule]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Query private var transactions: [Transaction]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    var editing: Transaction? = nil
    var preselectSplitForTour: Bool = false

    @State private var name:            String      = ""
    @State private var amount:          String      = ""
    @State private var type:            TransactionType = .uscita
    @State private var selectedCat:     Category?   = nil
    @State private var selectedAccount: Account?    = nil
    @State private var date:            Date        = Date()
    @State private var isDone:               Bool        = true
    @State private var wasPlannedOnOpen:     Bool        = false
    @State private var isFixed:              Bool        = false
    @State private var recurringFrequency:   String      = ""
    @State private var formKind: TransactionFormKind = .normal
    @State private var splitDraft = SplitEditorDraft()
    @State private var showSplitRemovalConfirmation = false
    @State private var pendingSplitRemoval: SplitDeletion.ExpenseDeletionChoice?
    @State private var newTransactionId = UUID()
    @State private var notes:                String      = ""
    @State private var showCatPicker:        Bool        = false
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @State private var suggestedCat:         String      = ""
    @State private var suggestionFromHistory = false
    @State private var memoryCategory: MemoryReuse.CategoryChoice?
    @State private var suggestedRecurringAmount: Decimal? = nil
    @State private var accountManuallyOverridden = false
    @State private var accountSuggestedFromMemory = false
    @State private var accountUsageCounts:   [UUID: Int] = [:]
    /// true = l'utente ha scelto la categoria manualmente dal picker in questa sessione.
    /// Quando è true, il cambio del nome NON sovrascrive la categoria.
    @State private var categoryManuallyOverridden: Bool = false
    /// Task corrente del debounce: annullato e ricreato ad ogni keystroke.
    @State private var classifyTask: Task<Void, Never>? = nil

    private enum AddTxFocus: Hashable { case importo, nome }
    @FocusState private var focus: AddTxFocus?

    private enum TransactionFormKind: String, CaseIterable {
        case normal
        case recurring
        case split

        var localizedTitle: LocalizedStringKey {
            switch self {
            case .normal: LocalizedStringKey("split_type_normal")
            case .recurring: LocalizedStringKey("split_type_recurring")
            case .split: LocalizedStringKey("split_type_split")
            }
        }
    }

    private let frequencies: [(label: String, value: String)] = [
        ("Nessuna",     ""),
        ("Settimanale", "settimanale"),
        ("Mensile",     "mensile"),
        ("Annuale",     "annuale"),
    ]

    private var activeAccounts: [Account] {
        Self.orderByUsage(accounts.filter { !$0.isArchived }, counts: accountUsageCounts)
    }

    static func orderByUsage(_ accounts: [Account], counts: [UUID: Int]) -> [Account] {
        accounts.enumerated()
            .sorted { lhs, rhs in
                let leftCount = counts[lhs.element.id, default: 0]
                let rightCount = counts[rhs.element.id, default: 0]
                if leftCount != rightCount { return leftCount > rightCount }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    static func isFutureDate(_ date: Date, relativeTo today: Date = Date(), calendar: Calendar = .current) -> Bool {
        calendar.startOfDay(for: date) > calendar.startOfDay(for: today)
    }

    static func defaultDone(isFixed: Bool, date: Date, relativeTo today: Date = Date(), calendar: Calendar = .current) -> Bool {
        !isFixed && !isFutureDate(date, relativeTo: today, calendar: calendar)
    }

    static func shouldShowDoneToggle(
        isFixed: Bool,
        date: Date,
        wasPlannedOnOpen: Bool,
        relativeTo today: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        isFixed || isFutureDate(date, relativeTo: today, calendar: calendar) || wasPlannedOnOpen
    }

    private var isSaveDisabled: Bool {
        let v = Decimal.parseAmount(amount) ?? 0
        return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || v <= 0
            || v > 1_000_000_000
            || (formKind == .split && splitEvaluation.validationKey != nil)
    }

    private var existingSplit: Split? {
        guard let editing else { return nil }
        return splits.first { $0.expenseTransactionId == editing.id }
    }

    private var paymentsForExistingSplit: [SplitPayment] {
        guard let existingSplit else { return [] }
        return splitPayments.filter { $0.splitId == existingSplit.id }
    }

    private var hasReceivedOnExistingSplit: Bool {
        guard let existingSplit else { return false }
        let index = SplitSnapshotAdapter.buildIndex(
            splits: [existingSplit],
            payments: paymentsForExistingSplit,
            transactions: transactions,
            currencyCode: Decimal.activeCurrencyCode
        )
        return (index.result(for: existingSplit.id)?.totalReceived ?? 0) > 0
    }

    private var splitIsLocked: Bool {
        existingSplit != nil && (
            hasReceivedOnExistingSplit
                || paymentsForExistingSplit.contains(where: { $0.kind == SplitLimits.paymentKindMoney })
        )
    }

    /// Casi 14 & 16: se stiamo modificando un'entrata collegata a un incasso di uno split attivo,
    /// restituisce il nome della spesa divisa di origine per la fascia «Rimborso collegato a «…»» + «Scollega».
    private var linkedReimbursementExpenseName: String? {
        guard let editing, editing.transactionType == .entrata else { return nil }
        let linkedPayments = splitPayments.filter {
            $0.kind == SplitLimits.paymentKindMoney && $0.transactionId == editing.id
        }
        guard !linkedPayments.isEmpty else { return nil }
        let splitsById = Dictionary(splits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let txById = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for payment in linkedPayments {
            if let split = splitsById[payment.splitId],
               let expense = txById[split.expenseTransactionId] {
                return expense.name
            }
        }
        return nil
    }

    private var isLinkedReimbursement: Bool {
        linkedReimbursementExpenseName != nil
    }

    private var isExistingRecurringTransaction: Bool {
        guard let editing else { return false }
        return !editing.templateId.isEmpty || !editing.recurringFrequency.isEmpty
    }

    private var splitEvaluation: SplitEditorEvaluation {
        splitDraft.evaluate(
            amount: Decimal.parseAmount(amount),
            expenseId: editing?.id ?? newTransactionId,
            expenseDate: date,
            isDone: isDone,
            templateId: editing?.templateId ?? "",
            recurringFrequency: recurringFrequency,
            existingSplit: existingSplit,
            payments: paymentsForExistingSplit,
            transactions: transactions,
            currencyCode: Decimal.activeCurrencyCode
        )
    }

    private var recentSplitNames: [String] {
        Self.recentParticipantNames(from: splits, limit: 8)
    }

    static func recentParticipantNames(from splits: [Split], limit: Int = 8) -> [String] {
        var seen = Set<String>()
        return splits
            .sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            .flatMap { split in
                (split.decodedParticipants ?? []).sorted { $0.order < $1.order }
            }
            .compactMap { participant -> String? in
                let name = participant.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, seen.insert(SplitIndex.normalizePersonName(name)).inserted else { return nil }
                return name
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Coi caratteri grandi il testo sovrapposto verrebbe troncato: resta il campo, che scorre.
    private var showsAnimatedAmount: Bool {
        !amount.isEmpty && amount.count <= 9 && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        transactionForm
    }

    private var transactionForm: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl) {

                    UnderlineSegment(options: TransactionType.allCases, selected: $type)
                        .disabled(splitIsLocked || isLinkedReimbursement)
                        .id(GuideAnchorID.addTxAmountField)

                    if let linkedExpenseName = linkedReimbursementExpenseName, let editing {
                        HStack(spacing: DS.Space.m) {
                            Image(systemName: "arrow.uturn.down")
                                .font(DS.Typo.rowName.weight(.semibold))
                                .foregroundStyle(DS.accent)
                                .frame(width: 32, height: 32)
                                .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 10))
                            Text(
                                String(
                                    format: NSLocalizedString("split_reimbursement_linked_to", comment: "Reimbursement linked to expense"),
                                    linkedExpenseName
                                )
                            )
                            .font(DS.Typo.secondary.weight(.medium))
                            .foregroundStyle(DS.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: DS.Space.s)
                            Button {
                                haptic(.soft)
                                SplitDeletion.unlinkReimbursement(
                                    editing,
                                    payments: splitPayments,
                                    context: context
                                )
                            } label: {
                                Text("split_unlink_reimbursement")
                                    .font(DS.Typo.secondary.weight(.semibold))
                                    .foregroundStyle(DS.accent)
                                    .padding(.horizontal, DS.Space.m)
                                    .frame(minHeight: 36)
                                    .background(DS.surface, in: Capsule())
                                    .overlay(Capsule().strokeBorder(DS.accent.opacity(0.4)))
                            }
                            .accessibilityIdentifier("btn_unlink_reimbursement")
                        }
                        .padding(DS.Space.m)
                        .background(DS.accentSoft.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.accent.opacity(0.3)))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("split_linked_reimbursement_banner")
                    }

                    nameAmountCategorySection

                    GuideInlineTipSlot(
                        id: .t05Category,
                        condition: (selectedCat != nil && selectedCat?.name == suggestedCat) || memoryCategory != nil
                    )

                    if !activeAccounts.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Space.m) {
                            HStack(spacing: DS.Space.xs) {
                                SectionLabel(text: "Conto")
                                if accountSuggestedFromMemory {
                                    Text(LocalizedStringKey("· Ultimo usato"))
                                        .scaledFont(size: 11)
                                        .foregroundStyle(DS.smoke)
                                        .accessibilityIdentifier("memory_account_suggested_label")
                                }
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: DS.Space.l) {
                                    ForEach(activeAccounts) { acc in
                                        Button {
                                            accountManuallyOverridden = true
                                            accountSuggestedFromMemory = false
                                            selectedAccount = selectedAccount?.id == acc.id ? nil : acc
                                        } label: {
                                            VStack(spacing: 5) {
                                                Text(acc.name)
                                                    .scaledFont(size: 13, weight: selectedAccount?.id == acc.id ? .semibold : .regular)
                                                    .foregroundStyle(selectedAccount?.id == acc.id ? DS.ink : DS.smoke)
                                                Rectangle()
                                                    .fill(selectedAccount?.id == acc.id ? DS.ink : Color.clear)
                                                    .frame(height: 1)
                                            }
                                        }
                                        .accessibilityIdentifier("accountChip_\(acc.name)")
                                    }
                                }
                            }
                        }
                    }

                    optionsSection

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "Note")
                        TextField("Aggiungi una nota...", text: $notes, axis: .vertical)
                            .scaledFont(size: 15, weight: .light)
                            .foregroundStyle(DS.ink)
                            .lineLimit(3, reservesSpace: false)
                            .accessibilityIdentifier("tf_notes")
                        ThinDivider()
                    }
                    .guideAnchor(.addTxNotesField, cornerRadius: 12, padding: 4)

                    PrimaryButton(title: editing == nil ? "split_save_transaction" : "split_update_transaction") { save() }
                        .disabled(isSaveDisabled)
                        .accessibilityIdentifier("btn_saveTransaction")
                        .guideAnchor(.addTxSaveButton, cornerRadius: 14, padding: 4)
                        .id(GuideAnchorID.addTxSaveButton)
                    if formKind == .split, isSaveDisabled, let validationKey = splitEvaluation.validationKey {
                        Text(String(format: NSLocalizedString("split_save_blocked", comment: ""), NSLocalizedString(validationKey, comment: "")))
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(DS.danger)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .accessibilityIdentifier("split_save_blocked")
                    }
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.xl)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("transaction_form_scroll")
            .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
                guard let target = GuideStore.shared.requestedScrollAnchor else { return }
                switch target {
                case .addTxAmountField, .addTxNameAndAmountArea:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.addTxAmountField, anchor: .top)
                    }
                case .addTxSplitEditorArea:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.addTxSplitEditorArea, anchor: .top)
                    }
                case .addTxSaveButton, .addTxFixedToggle, .addTxDateRow, .addTxNotesField:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.addTxSaveButton, anchor: .bottom)
                    }
                default:
                    break
                }
            }
            }
            .navigationTitle(LocalizedStringKey(editing == nil ? "Nuovo movimento" : "Modifica movimento"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                        .accessibilityIdentifier("btn_cancelAddTransaction")
                }
                // QA-007: il titolo sta sempre nell'elemento centrale e si adatta (prima, a testo normale, il pulsante «?»
                // gli toglieva spazio e si leggeva «Nuovo movime…»).
                ToolbarItem(placement: .principal) {
                    Text(LocalizedStringKey(editing == nil ? "Nuovo movimento" : "Modifica movimento"))
                        .font(.headline)
                        .foregroundStyle(DS.ink)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.6)
                        .allowsTightening(true)
                        .multilineTextAlignment(.center)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                ToolbarItem(placement: .primaryAction) {
                    GuideHelpButton(map: .addTxTop, identifier: "btn_addTxMapHelp")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("split_save") { save() }
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(isSaveDisabled ? DS.accent.opacity(0.4) : DS.accent)
                        .disabled(isSaveDisabled)
                        .accessibilityIdentifier("btn_saveTransactionTop")
                }
            }
            .sheet(isPresented: $showCatPicker) {
                CategoryPickerView(selected: $selectedCat)
            }
            .onChange(of: selectedCat) { _, newCat in
                if let cat = newCat, cat.name != suggestedCat {
                    categoryManuallyOverridden = true
                    memoryCategory = nil
                    suggestedCat = ""
                }
            }
            .recurrenceErrorAlert(recurrenceStatus)
            .alert(
                "split_remove_confirmation",
                isPresented: $showSplitRemovalConfirmation
            ) {
                Button("split_keep_reimbursements") {
                    pendingSplitRemoval = .keepReimbursements
                    formKind = .normal
                    save()
                }
                Button("split_delete_reimbursements", role: .destructive) {
                    pendingSplitRemoval = .deleteReimbursements
                    formKind = .normal
                    save()
                }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text("split_remove_confirmation_message")
            }
            .onAppear {
                load()
                configureSplitTourSampleIfNeeded()
            }
            .onChange(of: type) { _, newType in
                memoryCategory = nil
                classifyTask?.cancel()
                if editing == nil && !categoryManuallyOverridden {
                    classifyTask = Task { await refreshCategoryProposal(for: name, legacyFallback: false) }
                }
                if newType == .entrata && formKind == .split && !splitIsLocked {
                    formKind = .normal
                }
            }
        }
        .guideHost(.addTransactionSheet)
    }

    private var hasFiveOrMoreExpenses: Bool {
        transactions.filter { $0.transactionType == .uscita && !$0.isTransfer }.count >= 5
    }

    private func configureSplitTourSampleIfNeeded() {
        guard preselectSplitForTour, editing == nil else { return }
        focus = nil
        amount = "90"
        name = GuideL10n.string("demo.tx.ristorante", fallback: "Ristorante")
        formKind = .split
        splitDraft.includeMe = true
        splitDraft.participants = [
            SplitEditorParticipant(name: GuideL10n.string("demo.person.marco", fallback: "Marco")),
            SplitEditorParticipant(name: GuideL10n.string("demo.person.anna", fallback: "Anna")),
        ]
    }

    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            SectionLabel(text: "Opzioni")

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(type == .uscita ? "Spesa fissa" : "Entrata fissa"))
                        .scaledFont(size: 15)
                        .foregroundStyle(DS.ink)
                    Text("Appare in 'Fissi del mese' nella home")
                        .scaledFont(size: 11)
                        .foregroundStyle(DS.smoke)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { isFixed },
                    set: { newValue in
                        isFixed = newValue
                        isDone = Self.defaultDone(isFixed: newValue, date: date)
                    }
                ))
                .tint(DS.ink)
                .labelsHidden()
                .accessibilityIdentifier("toggle_isFixed")
            }
            .guideAnchor(.addTxFixedToggle, cornerRadius: 12, padding: 4)

            if Self.shouldShowDoneToggle(isFixed: isFixed, date: date, wasPlannedOnOpen: wasPlannedOnOpen) {
                ThinDivider()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Già effettuato")
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.ink)
                        Text("Togli la spunta se è pianificata ma non ancora fatta")
                            .scaledFont(size: 11)
                            .foregroundStyle(DS.smoke)
                    }
                    Spacer()
                    Toggle("", isOn: $isDone)
                        .tint(DS.ink)
                        .labelsHidden()
                        .accessibilityIdentifier("toggle_isDone")
                }
            }

            ThinDivider()

            formTypeSelector

            GuideInlineTipSlot(
                id: .t07Split,
                condition: type == .uscita && editing == nil && hasFiveOrMoreExpenses
            )

            if formKind == .recurring && editing == nil {
                HStack {
                    Text("Ricorrenza")
                        .scaledFont(size: 15)
                        .foregroundStyle(DS.smoke)
                    Spacer()
                    Picker("", selection: $recurringFrequency) {
                        ForEach(frequencies.filter { !$0.value.isEmpty }, id: \.value) { f in
                            Text(LocalizedStringKey(f.label)).tag(f.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("picker_recurrence")
                    .tint(DS.ink)
                }
            }
            ThinDivider()

            HStack {
                Text("Data")
                    .scaledFont(size: 15)
                    .foregroundStyle(DS.smoke)
                Spacer()
                DatePicker("", selection: Binding(
                    get: { date },
                    set: { newDate in
                        date = newDate
                        if !isFixed {
                            isDone = !Self.isFutureDate(newDate)
                        }
                    }
                ), displayedComponents: [.date])
                .labelsHidden()
                .tint(DS.ink)
                .accessibilityIdentifier("picker_date")
            }
            .guideAnchor(.addTxDateRow, cornerRadius: 12, padding: 4)
            GuideInlineTipSlot(id: .t06FutureDate, condition: Self.isFutureDate(date))
            ThinDivider()
        }
    }

    private var nameAmountCategorySection: some View {
        VStack(alignment: .leading, spacing: DS.Space.xxl) {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                SectionLabel(text: "Importo")
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(type == .uscita ? "−\(Double.currencySymbol)" : "+\(Double.currencySymbol)")
                        .scaledFont(size: 28, weight: .ultraLight)
                        .foregroundStyle(DS.smoke)
                    TextField("0", text: $amount)
                        .scaledFont(size: 56, weight: .black)
                        // Si vede il testo sopra, che anima la cifra entrante; il campo tiene cursore e tastiera.
                        .foregroundStyle(showsAnimatedAmount ? .clear : DS.ink)
                        .overlay(alignment: .leading) {
                            if showsAnimatedAmount {
                                Text(amount)
                                    .scaledFont(size: 56, weight: .black)
                                    .foregroundStyle(DS.ink)
                                    .lineLimit(1)
                                    .contentTransition(.numericText())
                                    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: amount)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .keyboardType(.decimalPad)
                        .focused($focus, equals: .importo)
                        .submitLabel(.next)
                        .onSubmit { focus = .nome }
                        .accessibilityIdentifier("tf_amount")
                }
                if editing == nil,
                   amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let recAmt = suggestedRecurringAmount {
                    Button {
                        amount = recAmt.fieldString
                        suggestedRecurringAmount = nil
                    } label: {
                        Label(
                            String.localizedStringWithFormat(
                                NSLocalizedString("memory_amount_proposal", value: "Solitamente %@", comment: ""),
                                recAmt.currencyFormatted
                            ),
                            systemImage: "sparkles"
                        )
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(DS.accentSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("memory_amount_proposal")
                }
                ThinDivider()
            }
            .guideAnchor(.addTxAmountField, cornerRadius: 14, padding: 4)

            VStack(alignment: .leading, spacing: DS.Space.m) {
                SectionLabel(text: "Descrizione")
                TextField("es. Affitto, Netflix, Pizza...", text: $name)
                    .scaledFont(size: 22, weight: .light)
                    .foregroundStyle(DS.ink)
                    .focused($focus, equals: .nome)
                    .submitLabel(.done)
                    .onSubmit {
                        focus = nil
                        let v = Decimal.parseAmount(amount) ?? 0
                        if !name.isEmpty && v > 0 && v <= 1_000_000_000 { save() }
                    }
                    .onChange(of: name) { _, v in
                        memoryCategory = nil
                        suggestedRecurringAmount = nil
                        classifyTask?.cancel()
                        classifyTask = Task {
                            try? await Task.sleep(nanoseconds: 280_000_000)
                            guard !Task.isCancelled else { return }
                            await refreshCategoryProposal(for: v, legacyFallback: true)
                        }
                    }
                    .accessibilityIdentifier("tf_name")
                ThinDivider()
            }

            VStack(alignment: .leading, spacing: DS.Space.m) {
                SectionLabel(text: "Categoria")
                Button { showCatPicker = true } label: {
                    HStack {
                        Image(systemName: selectedCat?.icon ?? "circle.dotted")
                            .contentTransition(.symbolEffect(.replace))
                            .scaledFont(size: 14)
                            .foregroundStyle(DS.smoke)
                            .frame(width: 20)
                            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? "" : selectedCat?.name ?? "") { icon, away in
                                icon.scaleEffect(1 + away * 1.1).offset(x: away * 40, y: -away * 34)
                            } keyframes: { _ in
                                MoveKeyframe(1.0)
                                CubicKeyframe(1.0, duration: 0.12)
                                SpringKeyframe(0.0, duration: 0.4, spring: .smooth)
                            }
                        (selectedCat.map { DS.categoryText($0.name) } ?? Text("Scegli..."))
                            .scaledFont(size: 17, weight: .medium)
                            .foregroundStyle(selectedCat != nil ? DS.ink : DS.smoke)
                        if let cat = selectedCat, cat.name == suggestedCat {
                            Text(suggestionFromHistory ? LocalizedStringKey("· Ultima usata") : LocalizedStringKey("· suggerita"))
                                .scaledFont(size: 12)
                                .foregroundStyle(DS.smoke)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 11)
                            .foregroundStyle(DS.smoke)
                    }
                }
                .accessibilityIdentifier("btn_categoryPicker")
                if let suggestion = memoryCategory {
                    Button {
                        guard let category = categories.first(where: { $0.memoryChoice == suggestion }) else { return }
                        categoryManuallyOverridden = true
                        memoryCategory = nil
                        selectedCat = category
                    } label: {
                        Label(
                            String.localizedStringWithFormat(
                                NSLocalizedString("memory_category_proposal", comment: ""),
                                suggestion.name
                            ),
                            systemImage: "sparkles"
                        )
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("memory_category_proposal")
                }
                ThinDivider()
            }
            .guideAnchor(.addTxCategoryRow, cornerRadius: 12, padding: 4)
        }
        .guideAnchor(.addTxNameAndAmountArea, cornerRadius: 20, padding: 10)
        .id(GuideAnchorID.addTxNameAndAmountArea)
    }

    private var formTypeSelector: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            SectionLabel(text: "split_form_type")
            HStack(spacing: 4) {
                ForEach(TransactionFormKind.allCases, id: \.self) { kind in
                    if kind != .split || type == .uscita || existingSplit != nil {
                        let disabled = (kind != .split && splitIsLocked)
                            || (kind == .split && isExistingRecurringTransaction && existingSplit == nil)
                            || (editing != nil && kind != .split && (kind == .recurring) != isExistingRecurringTransaction)
                        Button {
                            selectFormKind(kind)
                        } label: {
                            Text(kind.localizedTitle)
                                .scaledFont(size: 14, weight: formKind == kind ? .semibold : .regular)
                                .foregroundStyle(formKind == kind ? DS.ink : DS.smoke)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.horizontal, 4)
                                .background(
                                    formKind == kind ? DS.surface : Color.clear,
                                    in: Capsule()
                                )
                                .overlay {
                                    if formKind == kind {
                                        Capsule().strokeBorder(DS.fog)
                                    }
                                }
                        }
                        .disabled(disabled)
                        .accessibilityIdentifier("split_type_\(kind.rawValue)")
                        .guideAnchor(
                            kind == .normal ? .addTxTypeNormal : (kind == .recurring ? .addTxTypeRecurring : .addTxTypeSplit),
                            cornerRadius: 22,
                            padding: 2
                        )
                    }
                }
            }
            .padding(4)
            .background(DS.fog.opacity(0.7), in: Capsule())

            if splitIsLocked {
                Text("split_locked_type_explanation")
                    .scaledFont(size: 12)
                    .foregroundStyle(DS.smoke)
            } else if isExistingRecurringTransaction {
                Text("split_recurring_not_supported")
                    .scaledFont(size: 12)
                    .foregroundStyle(DS.smoke)
            }

            if formKind == .split {
                SplitEditor(
                    draft: $splitDraft,
                    amount: Decimal.parseAmount(amount),
                    expenseId: editing?.id ?? newTransactionId,
                    expenseDate: date,
                    isDone: isDone,
                    templateId: editing?.templateId ?? "",
                    recurringFrequency: recurringFrequency,
                    existingSplit: existingSplit,
                    payments: paymentsForExistingSplit,
                    transactions: transactions,
                    currencyCode: Decimal.activeCurrencyCode,
                    recentNames: recentSplitNames,
                    onRemoveDivision: requestSplitRemoval
                )
                .id(GuideAnchorID.addTxSplitEditorArea)
            }
        }
    }

    private func selectFormKind(_ kind: TransactionFormKind) {
        guard !splitIsLocked || kind == .split else { return }
        guard kind != .split || type == .uscita || existingSplit != nil else { return }
        guard kind != .split || !isExistingRecurringTransaction || existingSplit != nil else { return }
        guard editing == nil || kind == .split || (kind == .recurring) == isExistingRecurringTransaction else { return }
        focus = nil
        formKind = kind
        recurringFrequency = kind == .recurring ? (recurringFrequency.isEmpty ? "mensile" : recurringFrequency) : ""
        if kind == .split {
            splitDraft.couldNotLoadExistingParticipants = false
            if splitDraft.mode == SplitLimits.modeEqual, splitDraft.quotaText.isEmpty {
                splitDraft.quotaText = equalQuota(for: Decimal.parseAmount(amount))
            }
        }
    }

    private func equalQuota(for amount: Decimal?) -> String {
        guard let amount else { return "" }
        return SplitMath.computeEqualShares(
            expenseAmount: amount,
            participantCount: splitDraft.participants.count,
            includeMe: splitDraft.includeMe,
            currencyCode: Decimal.activeCurrencyCode
        ).participantShares.first?.editableString ?? ""
    }

    private func requestSplitRemoval() {
        guard let editing, existingSplit != nil else { return }
        if case .splitExpenseWithReimbursements = SplitDeletion.inspectTransactionDeletion(
            transaction: editing,
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: Decimal.activeCurrencyCode
        ) {
            showSplitRemovalConfirmation = true
        } else {
            formKind = .normal
        }
    }

    // MARK: - Load / Save

    static func fetchAccountUsageCounts(for accounts: [Account], context: ModelContext) -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        counts.reserveCapacity(accounts.count)
        for acc in accounts where !acc.isArchived {
            let accountID = acc.id
            let descriptor = FetchDescriptor<Transaction>(
                predicate: #Predicate { $0.account?.id == accountID }
            )
            counts[accountID] = (try? context.fetchCount(descriptor)) ?? 0
        }
        return counts
    }

    private func load() {
        accountUsageCounts = Self.fetchAccountUsageCounts(for: accounts, context: context)

        guard let t = editing else {
            name                     = ""
            amount                   = ""
            type                     = .uscita
            selectedCat              = nil
            date                     = Date()
            isDone                   = true
            wasPlannedOnOpen         = false
            isFixed                  = false
            recurringFrequency       = ""
            formKind                 = .normal
            splitDraft              = SplitEditorDraft()
            newTransactionId        = UUID()
            pendingSplitRemoval      = nil
            notes                    = ""
            suggestedCat             = ""
            suggestionFromHistory    = false
            categoryManuallyOverridden = false
            accountManuallyOverridden = false
            accountSuggestedFromMemory = false
            suggestedRecurringAmount = nil
            selectedAccount          = activeAccounts.first
            return
        }
        name            = t.name
        amount          = t.amount.fieldString
        type            = t.transactionType
        selectedCat     = categories.first { $0.name == t.category }
        selectedAccount = t.account
        date            = t.date
        isDone          = t.isDone
        wasPlannedOnOpen = !t.isDone
        isFixed             = t.isFixed
        recurringFrequency  = t.recurringFrequency
        notes               = t.notes
        categoryManuallyOverridden = false
        pendingSplitRemoval = nil
        if let split = existingSplit {
            formKind = .split
            if let loadedDraft = SplitEditorDraft.load(split) {
                splitDraft = loadedDraft
            } else {
                splitDraft = SplitEditorDraft(couldNotLoadExistingParticipants: true)
            }
        } else {
            formKind = (!t.templateId.isEmpty || !t.recurringFrequency.isEmpty) ? .recurring : .normal
            splitDraft = SplitEditorDraft()
        }
    }

    /// Suggerisce categoria, conto e importo tipico dalla memoria (S-93a), con ripiego su storico/parole chiave.
    private func refreshCategoryProposal(for description: String, legacyFallback: Bool) async {
        let direction: BankMovementDirection = type == .entrata ? .in : .out
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            suggestedRecurringAmount = nil
            accountSuggestedFromMemory = false
            if !categoryManuallyOverridden {
                suggestedCat = ""
                suggestionFromHistory = false
                selectedCat = nil
                memoryCategory = nil
            }
            return
        }

        if editing == nil && !demoModeEnabled {
            let activeIDs = Set(activeAccounts.map { $0.id.uuidString })
            let catalog = categories.map(\.memoryChoice)
            async let catProposal = MemoryReuse.category(
                for: description, direction: direction, catalog: catalog
            )
            async let accProposal = MemoryReuse.account(
                for: description, direction: direction, activeAccountIds: activeIDs
            )
            async let amtProposal = MemoryReuse.recurringAmountCents(
                for: description, direction: direction
            )
            let (proposal, accId, amtCents) = await (catProposal, accProposal, amtProposal)
            guard !Task.isCancelled, name == description else { return }

            if !categoryManuallyOverridden {
                if let proposal, let matchedCat = categories.first(where: { $0.memoryChoice == proposal }) {
                    memoryCategory = nil
                    suggestedCat = matchedCat.name
                    suggestionFromHistory = true
                    selectedCat = matchedCat
                } else if legacyFallback {
                    applySuggestion(for: description)
                }
            }
            if !accountManuallyOverridden,
               let accId,
               let matchedAcc = activeAccounts.first(where: { $0.id.uuidString.caseInsensitiveCompare(accId) == .orderedSame }) {
                selectedAccount = matchedAcc
                accountSuggestedFromMemory = true
            }
            if amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let amtCents, amtCents > 0 {
                suggestedRecurringAmount = Decimal(amtCents) / Decimal(100)
            } else {
                suggestedRecurringAmount = nil
            }
        } else if !categoryManuallyOverridden && legacyFallback {
            applySuggestion(for: description)
        }
    }

    @MainActor private func applySuggestion(for v: String) {
        let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            suggestedCat = ""
            suggestionFromHistory = false
            selectedCat = nil
            return
        }
        // Pre-filtro sulla prima parola (insensibile a maiuscole/accenti): il confronto esatto resta nel Domain.
        let firstWord = trimmed.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? trimmed
        let descriptor = FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.isDone && !$0.isTransfer && $0.name.localizedStandardContains(firstWord) },
            sortBy: [SortDescriptor(\Transaction.createdAt)]
        )
        let history = (try? context.fetch(descriptor)) ?? []
        let previous = LastUsedCategory.suggest(
            for: v,
            history: history.filter { $0.id != editing?.id }.map {
                .init(name: $0.name, category: $0.category, createdAt: $0.createdAt,
                      isDone: $0.isDone, isTransfer: $0.isTransfer)
            },
            availableCategories: Set(categories.map(\.name))
        )
        let suggestion = previous ?? (v.count > 2 ? KeywordCategoryClassifier.shared.classify(v) : "Altro")
        suggestionFromHistory = previous != nil
        if previous != nil || suggestion != "Altro",
           let category = categories.first(where: { $0.name == suggestion }) {
            suggestedCat = suggestion
            selectedCat = category
        } else {
            suggestedCat = ""
            selectedCat = nil
        }
    }

    @State private var didSave = false

    private func save() {
        // Un secondo tocco mentre il foglio si chiude non deve creare un doppione.
        guard !didSave else { return }
        guard FullAccessGate.allowWrite() else { return }
        let amt = Decimal.parseAmount(amount) ?? 0
        guard amt > 0, !isSaveDisabled else { return }

        let catName = selectedCat?.name ?? "Altro"
        let catIcon = selectedCat?.icon ?? "circle.dotted"

        if let t = editing, let rule = rules.first(where: { $0.id.uuidString == t.templateId }) {
            var values = RecurringSeriesEditor.snapshot(rule)
            values.name = name; values.amount = amt; values.type = type.rawValue
            values.category = catName; values.categoryIcon = catIcon; values.accountId = selectedAccount?.id
            values.isFixed = isFixed; values.notes = notes
            // Preserve the selected occurrence's position in the series. A prior single-date
            // override shown in this form becomes the date shift for the entire series too.
            let originalDate = RecurrenceSelection.resolve(t, rules: [rule])?.occurrence.originalDate ?? t.date
            values.startDate = RecurrenceCalculator().anchorForSeriesEdit(rule: values, originalDate: originalDate, date: date)
            // Completion remains local to this copy (Matteo, 2026-11-15).
            // Apply it before reconciliation, which may replace a planned copy after a date change.
            let previousDone = t.isDone
            t.isDone = isDone
            guard recurrenceStatus.perform({
                try RecurringSeriesEditor().apply(.edit(.all, values), to: rule,
                                                 originalDate: rule.startDate, context: context)
            }) else { t.isDone = previousDone; return }
        } else if let t = editing {
            t.name         = name
            t.amount       = amt
            t.type         = type.rawValue
            t.category     = catName
            t.categoryIcon = catIcon
            t.account      = selectedAccount
            t.date         = date
            t.isDone              = isDone
            t.isFixed             = isFixed
            t.notes               = notes
            if let split = existingSplit {
                if formKind == .split {
                    update(split: split)
                } else {
                    remove(split: split, choice: pendingSplitRemoval)
                }
            } else if formKind == .split {
                context.insert(makeSplit(for: t.id))
            }
        } else {
            let transaction = Transaction(
                name:               name,
                amount:             amt,
                type:               type,
                category:           catName,
                categoryIcon:       catIcon,
                date:               date,
                isDone:             isDone,
                isFixed:            isFixed,
                notes:              notes,
                recurringFrequency: "",
                account:            selectedAccount
            )
            transaction.id = newTransactionId
            if !recurringFrequency.isEmpty {
                let rule = RecurringRule(name: name, amount: amt, type: type.rawValue,
                                         category: catName, categoryIcon: catIcon, notes: notes,
                                         isFixed: isFixed, accountId: selectedAccount?.id,
                                         frequency: recurringFrequency, startDate: date)
                transaction.id = RecurrenceCalculator.occurrenceID(ruleId: rule.id, key: RecurrenceCalculator().key(for: date))
                transaction.templateId = rule.id.uuidString
                context.insert(rule)
                context.insert(transaction)
                // The materializer sees the pending first occurrence and saves it with the rule
                // and this month's other copies in a single persistence operation.
                guard recurrenceStatus.perform({ try RecurringMaterializer().materializeDue(context: context) }) else {
                    context.delete(transaction); context.delete(rule)
                    return
                }
            } else {
                context.insert(transaction)
                if formKind == .split {
                    context.insert(makeSplit(for: transaction.id))
                }
            }
        }
        guard context.safeSave() else {
            // Salvataggio fallito: si butta tutto, così un secondo tentativo non raddoppia.
            context.rollback()
            return
        }

        if !demoModeEnabled {
            if editing == nil {
                GuideStore.shared.tips.recordManualMovementSaved()
            }
            if formKind == .split {
                GuideStore.shared.tips.recordAction(.savedSplitExpense)
            }
        }

        if isDone && !demoModeEnabled {
            let memDirection: BankMovementDirection = type == .entrata ? .in : .out
            let memCatId = selectedCat?.id.uuidString ?? categories.first(where: { $0.name == catName })?.id.uuidString ?? ""
            let memAccId = selectedAccount?.id.uuidString
            let memName = name
            let memDate = date
            Task {
                await MemoryReuse.recordManualMovement(
                    name: memName,
                    direction: memDirection,
                    categoryId: memCatId,
                    accountId: memAccId,
                    amount: amt,
                    at: memDate
                )
            }
        }

        if type == .uscita && isDone {
            SystemNotificationManager.shared.checkBudgets(context: context, forMonth: date)
        }
        // Check balance threshold for the affected account
        if let acc = selectedAccount, isDone {
            SystemNotificationManager.shared.checkBalanceThreshold(
                accountId: acc.id.uuidString,
                accountName: acc.name,
                currentBalance: acc.currentBalance
            )
        }

        haptic(.success)
        NotificationCenter.default.post(name: .movementSaved, object: type == .uscita ? "expense" : "income")
        didSave = true
        dismiss()
    }

    private func splitParticipantsForSave() -> [SplitParticipant] {
        splitDraft.participants.enumerated().map { index, participant in
            SplitParticipant(
                id: participant.id,
                name: participant.name.trimmingCharacters(in: .whitespacesAndNewlines),
                owed: splitDraft.mode == SplitLimits.modeCustom ? Decimal.parseAmount(participant.owedText) : nil,
                settledAt: participant.settledAt,
                order: index
            )
        }
    }

    private func makeSplit(for expenseId: UUID) -> Split {
        Split(
            id: splitDraft.id,
            expenseTransactionId: expenseId,
            mode: splitDraft.mode,
            includeMe: splitDraft.includeMe,
            participants: splitParticipantsForSave()
        )
    }

    private func update(split: Split) {
        split.mode = splitDraft.mode
        split.includeMe = splitDraft.includeMe
        split.setParticipants(splitParticipantsForSave())
    }

    private func remove(split: Split, choice: SplitDeletion.ExpenseDeletionChoice?) {
        SplitDeletion.stageRemoveSplits(
            forExpenseId: split.expenseTransactionId,
            choice: choice ?? .keepReimbursements,
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            context: context
        )
        pendingSplitRemoval = nil
    }
}

// MARK: - Category Picker Sheet

struct CategoryPickerView: View {
    @Binding var selected: Category?
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(categories) { cat in
                        Button {
                            selected = cat
                            dismiss()
                        } label: {
                            HStack(spacing: DS.Space.m) {
                                Image(systemName: cat.icon)
                                    .scaledFont(size: 16)
                                    .foregroundStyle(DS.smoke)
                                    .frame(width: 20)
                                DS.categoryText(cat.name)
                                    .scaledFont(size: 15, weight: selected?.id == cat.id ? .semibold : .regular)
                                    .foregroundStyle(DS.ink)
                                Spacer()
                                if selected?.id == cat.id {
                                    Image(systemName: "checkmark")
                                        .scaledFont(size: 13, weight: .medium)
                                        .foregroundStyle(DS.ink)
                                }
                            }
                            .padding(.horizontal, DS.Layout.margin)
                            .padding(.vertical, DS.Layout.rowVPad)
                        }
                        .accessibilityIdentifier("categoryRow_\(cat.name)")
                        ThinDivider()
                            .padding(.leading, DS.Layout.margin + 20 + DS.Space.m)
                    }
                }
                .padding(.top, DS.Space.m)
                .padding(.bottom, DS.Space.xl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .navigationTitle("Categoria")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Chiudi") { dismiss() }
                        .accessibilityIdentifier("btn_closeCategoryPicker")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        CategoryManagementView()
                    } label: {
                        Text("Gestisci")
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.smoke)
                    }
                    .accessibilityIdentifier("btn_manageCategories")
                }
            }
        }
    }
}
