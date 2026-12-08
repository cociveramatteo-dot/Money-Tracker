import SwiftData
import SwiftUI

/// Editor per una coppia trasferimento fusa (§28.4 T1, mockup 06).
/// Rispetta rigorosamente §27.2: nessuna preselezione conto se lo stato non è `verified` o `probable`.
struct BankTransferPairEditorSheet: View {
    let pair: BankTransferPair
    let debitDraft: BankDraftItem
    let creditDraft: BankDraftItem
    let accounts: [Account]
    let categories: [Category]
    let currencyCode: String
    let viewModel: BankInboxViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var debitID: UUID?
    @State private var creditID: UUID?
    @State private var date: Date
    @State private var recordFeeAsExpense: Bool
    @State private var saveFailed = false

    private var activeDigitalAccounts: [Account] {
        accounts.filter { !$0.isArchived && $0.accountType != .contanti }
    }
    private var rules: BankDraftAccounts {
        BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
    }
    private var debitAssoc: BankAccountAssociation { rules.resolveAssociation(debitDraft) }
    private var creditAssoc: BankAccountAssociation { rules.resolveAssociation(creditDraft) }
    private var effectiveDebitID: UUID? { debitAssoc.locked ? debitAssoc.accountId : debitID }
    private var effectiveCreditID: UUID? { creditAssoc.locked ? creditAssoc.accountId : creditID }

    private var hasFee: Bool { (pair.feeCents ?? 0) > 0 }
    private var feeDecimal: Decimal? { pair.feeCents.map { Decimal($0) / Decimal(100) } }
    private var transferDecimal: Decimal? {
        hasFee ? (creditDraft.decimalAmount ?? debitDraft.decimalAmount) : (debitDraft.decimalAmount ?? creditDraft.decimalAmount)
    }

    init(
        pair: BankTransferPair,
        debitDraft: BankDraftItem,
        creditDraft: BankDraftItem,
        accounts: [Account],
        categories: [Category],
        currencyCode: String,
        recordFeeAsExpense: Bool = true,
        viewModel: BankInboxViewModel = .shared
    ) {
        self.pair = pair
        self.debitDraft = debitDraft
        self.creditDraft = creditDraft
        self.accounts = accounts
        self.categories = categories
        self.currencyCode = currencyCode
        self.viewModel = viewModel
        let r = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
        let dA = r.resolveAssociation(debitDraft)
        let cA = r.resolveAssociation(creditDraft)
        _debitID = State(initialValue: (dA.state == .verified || dA.state == .probable) ? dA.accountId : nil)
        _creditID = State(initialValue: (cA.state == .verified || cA.state == .probable) ? cA.accountId : nil)
        _date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(debitDraft.eventAtEpochSeconds)))
        _recordFeeAsExpense = State(initialValue: recordFeeAsExpense)
    }

    var body: some View {
        let canSave: Bool = {
            guard let fromId = effectiveDebitID, let toId = effectiveCreditID, fromId != toId,
                  let amt = transferDecimal, amt > 0 else { return false }
            return debitDraft.foreignAmount(in: currencyCode) == nil && creditDraft.foreignAmount(in: currencyCode) == nil
        }()

        NavigationStack {
            Form {
                if saveFailed {
                    Section {
                        Text(
                            viewModel.lastConfirmationError == .inboxUpdatePending
                            ? L("bank_notif_transfer_inbox_pending", "Il giroconto è stato salvato, ma la cassetta non è stata aggiornata. Riapri o aggiorna la cassetta per completare l'allineamento.")
                            : L("bank_notif_transfer_review", "Giroconto non salvato. Controlla i conti e le notifiche collegate.")
                        )
                        .foregroundStyle(DS.negative)
                    }
                }
                Section(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti")) {
                    if let amt = transferDecimal {
                        LabeledContent(NSLocalizedString("Importo", comment: ""), value: amt.currencyFormatted)
                    }
                    DatePicker(NSLocalizedString("Data", comment: ""), selection: $date, displayedComponents: .date)
                }

                Section(L("bank_notif_transfer_accounts_section", "Conti")) {
                    if debitAssoc.locked, let id = debitAssoc.accountId, let acc = accounts.first(where: { $0.id == id }) {
                        LabeledContent(L("bank_notif_transfer_from_short", "Da")) {
                            Label(acc.name, systemImage: "lock")
                                .foregroundStyle(DS.smoke)
                        }
                    } else {
                        Picker(L("bank_notif_transfer_from_short", "Da"), selection: $debitID) {
                            Text(L("bank_notif_transfer_choose_account", "Scegli conto")).tag(UUID?.none)
                            ForEach(activeDigitalAccounts) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }

                    if creditAssoc.locked, let id = creditAssoc.accountId, let acc = accounts.first(where: { $0.id == id }) {
                        LabeledContent(L("bank_notif_transfer_to_short", "A")) {
                            Label(acc.name, systemImage: "lock")
                                .foregroundStyle(DS.smoke)
                        }
                    } else {
                        Picker(L("bank_notif_transfer_to_short", "A"), selection: $creditID) {
                            Text(L("bank_notif_transfer_choose_account", "Scegli conto")).tag(UUID?.none)
                            ForEach(activeDigitalAccounts) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }
                }

                if hasFee, let feeDecimal {
                    Section {
                        Toggle(isOn: $recordFeeAsExpense) {
                            Text(String.localizedStringWithFormat(
                                L("bank_notif_transfer_record_fee_toggle", "Registra %@ come commissione"),
                                feeDecimal.currencyFormatted
                            ))
                        }
                        .tint(DS.transfer)
                    }
                }
            }
            .navigationTitle(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("bank_notif_confirm_cta", "Conferma")) {
                        guard let fromId = effectiveDebitID,
                              let toId = effectiveCreditID,
                              let from = accounts.first(where: { $0.id == fromId }),
                              let to = accounts.first(where: { $0.id == toId }),
                              let amt = transferDecimal else { return }
                        Task {
                            let ok = await BankDraftConfirmationService.confirmTransferPair(
                                pair,
                                debit: from,
                                credit: to,
                                transferAmount: amt,
                                date: date,
                                recordFeeAsExpense: recordFeeAsExpense,
                                categories: categories,
                                currency: currencyCode,
                                context: context,
                                viewModel: viewModel
                            )
                            if ok {
                                await viewModel.reconcileTransferPairs(accounts: accounts)
                                dismiss()
                            } else {
                                saveFailed = true
                            }
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

private func L(_ key: String, _ fallback: String) -> String {
    Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
}
