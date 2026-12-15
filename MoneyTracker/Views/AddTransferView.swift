import SwiftUI
import SwiftData

struct AddTransferView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]
    @Query private var allTransactions: [Transaction]

    /// Una delle due gambe del trasferimento da modificare (indifferentemente
    /// quella .uscita o quella .entrata: la gamba gemella viene ritrovata via
    /// `transferGroupId`). Nil = crea un nuovo trasferimento.
    var editing: Transaction? = nil
    /// Proposta del sentiero: conti e importo già scelti per un trasferimento nuovo.
    var draft: TrailRisk.Move? = nil

    @State private var title = ""
    @State private var amount:      String   = ""
    @State private var fromAccount: Account? = nil
    @State private var toAccount:   Account? = nil
    @State private var date:        Date     = Date()
    @State private var notes:       String   = ""
    @State private var isDone:      Bool     = true

    @FocusState private var amountFocused: Bool

    private var active: [Account] { accounts.filter { !$0.isArchived } }

    private var canSave: Bool {
        if let editing, TransferPresentation.pairedLeg(of: editing, in: allTransactions) == nil { return false }
        let v = Decimal.parseAmount(amount) ?? 0
        return v > 0 && v <= 1_000_000_000 && fromAccount != nil && toAccount != nil
            && fromAccount?.id != toAccount?.id
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl) {

                    Text(editing == nil ? "Trasferimento" : "Modifica trasferimento")
                        .scaledFont(size: 28, weight: .semibold)
                        .foregroundStyle(DS.ink)

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "Importo")
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(Double.currencySymbol)
                                .scaledFont(size: 28, weight: .ultraLight)
                                .foregroundStyle(DS.smoke)
                            TextField("0", text: $amount)
                                .scaledFont(size: 56, weight: .black)
                                .foregroundStyle(DS.ink)
                                .keyboardType(.decimalPad)
                                .focused($amountFocused)
                                .accessibilityIdentifier("tf_transferAmount")
                                .submitLabel(.done)
                                .onSubmit { amountFocused = false }
                        }
                        ThinDivider()
                    }

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        TextField("transfer_optional_title", text: $title)
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.ink)
                            .accessibilityIdentifier("tf_transferTitle")
                        ThinDivider()
                    }

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "Da")
                        accountPicker(selected: $fromAccount, exclude: toAccount)
                    }

                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionLabel(text: "A")
                        accountPicker(selected: $toAccount, exclude: fromAccount)
                    }

                    if let from = fromAccount, let to = toAccount {
                        HStack(spacing: DS.Space.m) {
                            Spacer()
                            Text(from.name)
                                .scaledFont(size: 13, weight: .semibold)
                                .foregroundStyle(DS.ink)
                            Image(systemName: "arrow.right")
                                .scaledFont(size: 13)
                                .foregroundStyle(DS.smoke)
                            Text(to.name)
                                .scaledFont(size: 13, weight: .semibold)
                                .foregroundStyle(DS.ink)
                            Spacer()
                        }
                        .padding(.vertical, DS.Space.m)
                        .background(DS.fog)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Opzioni")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Già effettuato")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Togli la spunta se il trasferimento è pianificato")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $isDone)
                                .tint(DS.ink)
                                .labelsHidden()
                        }
                        ThinDivider()

                        HStack {
                            Text("Data")
                                .scaledFont(size: 15)
                                .foregroundStyle(DS.smoke)
                            Spacer()
                            DatePicker("", selection: $date, displayedComponents: [.date])
                                .labelsHidden()
                                .tint(DS.ink)
                        }
                        ThinDivider()
                        TextField("Note (opzionale)", text: $notes, axis: .vertical)
                            .scaledFont(size: 15, weight: .light)
                            .foregroundStyle(DS.ink)
                            .lineLimit(3, reservesSpace: false)
                        ThinDivider()
                    }

                    PrimaryButton(title: editing == nil ? (isDone ? "Trasferisci" : "Pianifica") : "Aggiorna") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("btn_saveTransfer")
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.xl)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                }
            }
            .onAppear { load() }
        }
    }

    private func accountPicker(selected: Binding<Account?>, exclude: Account?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.l) {
                let available = active.filter { $0.id != exclude?.id }
                if available.isEmpty {
                    Text("Nessun altro conto").scaledFont(size: 13).foregroundStyle(DS.smoke)
                } else {
                    ForEach(available) { acc in
                        Button {
                            selected.wrappedValue = acc
                        } label: {
                            VStack(spacing: 5) {
                                Text(acc.name)
                                    .scaledFont(size: 13, weight: selected.wrappedValue?.id == acc.id ? .semibold : .regular)
                                    .foregroundStyle(selected.wrappedValue?.id == acc.id ? DS.ink : DS.smoke)
                                Rectangle()
                                    .fill(selected.wrappedValue?.id == acc.id ? DS.ink : Color.clear)
                                    .frame(height: 1)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, DS.Space.xs)
        }
    }

    private func load() {
        guard let t = editing else {
            title     = ""
            amount    = ""
            notes     = ""
            date      = Date()
            isDone    = true
            if active.count >= 2 { fromAccount = active[0]; toAccount = active[1] }
            else if active.count == 1 { fromAccount = active[0]; toAccount = nil }
            else { fromAccount = nil; toAccount = nil }
            if let draft {
                amount = draft.amount.fieldString
                fromAccount = active.first { $0.id == draft.fromID } ?? fromAccount
                toAccount = active.first { $0.id == draft.toID } ?? toAccount
            }
            return
        }
        let pair = TransferPresentation.pairedLeg(of: t, in: allTransactions)
        let legs = TransferPresentation(
            debit: t.transactionType == .uscita ? t : pair,
            credit: t.transactionType == .entrata ? t : pair
        )
        title       = legs.customTitle ?? ""
        amount      = t.amount.fieldString
        date        = t.date
        notes       = t.notes
        isDone      = t.isDone
        // `t` può essere indifferentemente la gamba .uscita o .entrata: si
        // ricostruisce "Da"/"A" in base al ruolo di ciascuna gamba, non in base
        // a quale delle due è stata toccata.
        fromAccount = (t.transactionType == .uscita  ? t : pair)?.account
        toAccount   = (t.transactionType == .entrata ? t : pair)?.account
    }

    @State private var didSave = false

    private func save() {
        // Un secondo tocco mentre il foglio si chiude non deve creare un doppione.
        guard !didSave else { return }
        guard FullAccessGate.allowWrite() else { return }
        guard canSave, let from = fromAccount, let to = toAccount,
              let amt = Decimal.parseAmount(amount) else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedTitle = trimmedTitle.isEmpty ? TransferPresentation.defaultStoredTitle : trimmedTitle

        // Saldi di partenza, per mostrare il passaggio (solo trasferimento nuovo e già fatto).
        let flight = editing == nil && isDone
            ? TransferFlight(fromName: from.name, toName: to.name, amount: amt,
                             fromBefore: from.currentBalance, toBefore: to.currentBalance)
            : nil

        if let t = editing {
            guard let pair = TransferPresentation.pairedLeg(of: t, in: allTransactions) else { return }
            let debit = t.transactionType == .uscita ? t : pair
            let credit = t.transactionType == .entrata ? t : pair

            for leg in [debit, credit] {
                leg.name = storedTitle
                leg.amount = amt
                leg.date = date
                leg.notes = notes
                leg.isDone = isDone
            }
            debit.account = from
            credit.account = to
        } else {
            let groupId = UUID().uuidString

            context.insert(Transaction(
                name:            storedTitle,
                amount:          amt,
                type:            .uscita,
                category:        "Giroconto",
                categoryIcon:    "arrow.left.arrow.right",
                date:            date,
                isDone:          isDone,
                isFixed:         false,
                isTransfer:      true,
                transferGroupId: groupId,
                notes:           notes,
                account:         from
            ))

            context.insert(Transaction(
                name:            storedTitle,
                amount:          amt,
                type:            .entrata,
                category:        "Giroconto",
                categoryIcon:    "arrow.left.arrow.right",
                date:            date,
                isDone:          isDone,
                isFixed:         false,
                isTransfer:      true,
                transferGroupId: groupId,
                notes:           notes,
                account:         to
            ))
        }

        if context.safeSave() {
            haptic(.success)
            NotificationCenter.default.post(name: .movementSaved, object: "transfer",
                                            userInfo: flight.map { ["flight": $0] })
            didSave = true
            dismiss()
        } else {
            // Salvataggio fallito: si butta tutto, così un secondo tentativo non raddoppia.
            context.rollback()
        }
    }
}
