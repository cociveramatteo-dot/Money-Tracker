import SwiftUI

// MARK: - R-09: Componente unico riusabile per TUTTI gli alert di eliminazione
//
// Sostituisce popover (`.confirmationDialog`) e cancellazioni immediate con alert
// nativi centrati: titolo «Elimina», descrizione contestuale specifica per l'oggetto
// e tasto «Elimina» in rosso (`role: .destructive`) + «Annulla».

struct DeleteConfirmationItem: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let confirmLabel: String
    let confirmIdentifier: String
    let secondaryLabel: String?
    let secondaryIdentifier: String?
    let onSecondary: (() -> Void)?
    let onConfirm: () -> Void

    init(
        title: String = NSLocalizedString("Elimina", comment: "Delete alert title"),
        message: String,
        confirmLabel: String = NSLocalizedString("Elimina", comment: "Delete confirm button"),
        confirmIdentifier: String = "btn_confirmDelete",
        secondaryLabel: String? = nil,
        secondaryIdentifier: String? = nil,
        onSecondary: (() -> Void)? = nil,
        onConfirm: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.confirmIdentifier = confirmIdentifier
        self.secondaryLabel = secondaryLabel
        self.secondaryIdentifier = secondaryIdentifier
        self.onSecondary = onSecondary
        self.onConfirm = onConfirm
    }

    // MARK: - Factory contestuali (iOS + parità Android)

    private static func money(_ value: Decimal, hidden: Bool) -> String {
        hidden ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    private static func formattedDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    private static func statusLabel(isDone: Bool) -> String {
        NSLocalizedString(
            isDone ? "delete_status_done" : "delete_status_pending",
            value: isDone ? "già avvenuto" : "non ancora avvenuto",
            comment: "Movement done/pending status for delete confirmation"
        )
    }

    static func transaction(
        _ t: Transaction,
        hideBalance: Bool,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let msg = String(
            format: NSLocalizedString(
                "delete_confirm_transaction",
                value: "Stai per eliminare «%@» di %@, in data %@, %@.",
                comment: "Delete transaction description"
            ),
            t.name,
            money(t.amount, hidden: hideBalance),
            formattedDate(t.date),
            statusLabel(isDone: t.isDone)
        )
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteTransaction", onConfirm: onConfirm)
    }

    static func transfer(
        _ t: Transaction,
        allTransactions: [Transaction],
        hideBalance: Bool,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let twin = TransferPresentation.pairedLeg(of: t, in: allTransactions)
        let fallbackAccount = NSLocalizedString("Conto", comment: "Fallback account name")
        let fromAccount: String
        let toAccount: String
        if t.transactionType == .uscita {
            fromAccount = t.account?.name ?? fallbackAccount
            toAccount = twin?.account?.name ?? fallbackAccount
        } else {
            fromAccount = twin?.account?.name ?? fallbackAccount
            toAccount = t.account?.name ?? fallbackAccount
        }
        let msg = String(
            format: NSLocalizedString(
                "delete_confirm_transfer",
                value: "Stai per eliminare questo trasferimento di %@ da %@ a %@, in data %@, %@.",
                comment: "Delete transfer description"
            ),
            money(t.amount, hidden: hideBalance),
            fromAccount,
            toAccount,
            formattedDate(t.date),
            statusLabel(isDone: t.isDone)
        )
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteTransfer", onConfirm: onConfirm)
    }

    static func budget(
        _ b: Budget,
        hideBalance: Bool,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let name: String = {
            if b.category == "Tutti" {
                return b.account?.name ?? NSLocalizedString("Tutti", comment: "")
            }
            return b.category.split(separator: ",")
                .map { NSLocalizedString(String($0), comment: "") }
                .joined(separator: " + ")
        }()
        let cal = Calendar.current
        let comps = DateComponents(year: b.year, month: b.month, day: 1)
        let period = cal.date(from: comps)?.monthYearFormatted ?? "\(b.month)/\(b.year)"
        let msg = String(
            format: NSLocalizedString(
                "delete_confirm_budget",
                value: "Stai per eliminare il budget «%@» di %@ per %@.",
                comment: "Delete budget description"
            ),
            name,
            money(b.monthlyLimit, hidden: hideBalance),
            period
        )
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteBudget", onConfirm: onConfirm)
    }

    static func goal(
        _ g: Goal,
        hideBalance: Bool,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let msg = String(
            format: NSLocalizedString(
                "delete_confirm_goal",
                value: "Stai per eliminare l'obiettivo «%@» (%@ su %@).",
                comment: "Delete goal description"
            ),
            g.name,
            money(g.currentAmount, hidden: hideBalance),
            money(g.targetAmount, hidden: hideBalance)
        )
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteGoal", onConfirm: onConfirm)
    }

    static func account(
        _ a: Account,
        splitImpact: SplitDeletion.AccountDeletionImpact,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let txCount = a.transactions.count
        var parts: [String] = []
        if txCount == 0 {
            parts.append(String(
                format: NSLocalizedString(
                    "delete_confirm_account_empty",
                    value: "Stai per eliminare il conto «%@».",
                    comment: "Delete account with 0 transactions"
                ),
                a.name
            ))
        } else {
            parts.append(String.localizedStringWithFormat(
                NSLocalizedString(
                    "delete_confirm_account_with_txs",
                    value: "Stai per eliminare il conto «%2$@» insieme a %1$lld movimenti collegati.",
                    comment: "Delete account with N transactions"
                ),
                Int64(txCount),
                a.name
            ))
        }
        if splitImpact.hasSplitImpact {
            parts.append(String.localizedStringWithFormat(
                NSLocalizedString("split_account_delete_impact", comment: "Account contains N split expenses and M reimbursements"),
                splitImpact.splitExpenseCount,
                splitImpact.reimbursementCount
            ))
        }
        return DeleteConfirmationItem(
            message: parts.joined(separator: " "),
            confirmIdentifier: "btn_confirmDeleteAccount",
            onConfirm: onConfirm
        )
    }

    static func category(
        _ c: Category,
        usageCount: Int,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let msg: String
        if usageCount == 0 {
            msg = String(
                format: NSLocalizedString(
                    "delete_confirm_category_empty",
                    value: "Stai per eliminare la categoria «%@».",
                    comment: "Delete unused category"
                ),
                c.name
            )
        } else {
            msg = String.localizedStringWithFormat(
                NSLocalizedString(
                    "delete_confirm_category_used",
                    value: "Stai per eliminare la categoria «%2$@». %1$lld movimenti torneranno all'icona predefinita.",
                    comment: "Delete used category"
                ),
                Int64(usageCount),
                c.name
            )
        }
        return DeleteConfirmationItem(
            message: msg,
            confirmIdentifier: "btn_confirmDeleteCategory",
            onConfirm: onConfirm
        )
    }

    static func recurrence(
        _ selection: RecurrenceSelection,
        action: RecurringSeriesEditor.Action,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem? {
        let originalDate = selection.occurrence.originalDate
        let key: String
        let dateText: String
        switch action {
        case .edit:
            return nil
        case .delete(.onlyThis):
            key = "delete_recurrence_occurrence"
            dateText = formattedDate(selection.occurrence.date)
        case .delete(.following), .terminate(afterThis: false):
            key = "delete_recurrence_from"
            dateText = formattedDate(originalDate)
        case .terminate(afterThis: true):
            key = "delete_recurrence_after"
            dateText = formattedDate(originalDate)
        case .delete(.all):
            key = "delete_recurrence_all"
            dateText = formattedDate(selection.rule.startDate)
        case .skipMonth:
            key = "delete_recurrence_month"
            dateText = originalDate.formatted(.dateTime.month(.wide).year())
        }
        let message = String.localizedStringWithFormat(NSLocalizedString(key, comment: "Recurrence deletion scope"), selection.rule.name, dateText)
        let history = NSLocalizedString("delete_recurrence_keep_history", comment: "Completed occurrences stay in history")
        return DeleteConfirmationItem(
            message: "\(message) \(history)",
            confirmIdentifier: "btn_confirmDeleteRecurrence",
            onConfirm: onConfirm
        )
    }

    static func bankDraft(
        merchant: String,
        amountText: String?,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let msg: String
        if let amountText, !amountText.isEmpty {
            msg = String(
                format: NSLocalizedString(
                    "delete_confirm_bank_draft_amount",
                    value: "Stai per eliminare la bozza bancaria «%@» di %@.",
                    comment: "Delete bank draft with amount"
                ),
                merchant,
                amountText
            )
        } else {
            msg = String(
                format: NSLocalizedString(
                    "delete_confirm_bank_draft",
                    value: "Stai per eliminare la bozza bancaria «%@».",
                    comment: "Delete bank draft without amount"
                ),
                merchant
            )
        }
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteBankDraft", onConfirm: onConfirm)
    }

    static func merchantRule(
        name: String,
        onConfirm: @escaping () -> Void
    ) -> DeleteConfirmationItem {
        let msg = String(
            format: NSLocalizedString(
                "delete_confirm_merchant_rule",
                value: "Stai per eliminare la regola esercente «%@».",
                comment: "Delete merchant memory rule"
            ),
            name
        )
        return DeleteConfirmationItem(message: msg, confirmIdentifier: "btn_confirmDeleteMerchantRule", onConfirm: onConfirm)
    }
}

private struct DeleteConfirmationAlertModifier: ViewModifier {
    @Binding var item: DeleteConfirmationItem?

    func body(content: Content) -> some View {
        content.alert(
            item?.title ?? NSLocalizedString("Elimina", comment: ""),
            isPresented: Binding(
                get: { item != nil },
                set: { if !$0 { item = nil } }
            ),
            presenting: item
        ) { current in
            if let secondary = current.secondaryLabel, let onSecondary = current.onSecondary {
                Button(secondary) {
                    onSecondary()
                    item = nil
                }
                .accessibilityIdentifier(current.secondaryIdentifier ?? "btn_deleteSecondary")
            }
            Button(current.confirmLabel, role: .destructive) {
                haptic(.medium)
                // La riga si richiude e i totali scorrono, invece di saltare.
                withAnimation(Motion.isOff ? nil : Motion.move) { current.onConfirm() }
                item = nil
            }
            .accessibilityIdentifier(current.confirmIdentifier)
            Button("Annulla", role: .cancel) {
                item = nil
            }
        } message: { current in
            Text(current.message)
        }
    }
}

extension View {
    func deleteConfirmationAlert(_ item: Binding<DeleteConfirmationItem?>) -> some View {
        modifier(DeleteConfirmationAlertModifier(item: item))
    }
}
