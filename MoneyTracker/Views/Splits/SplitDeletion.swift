import SwiftUI
import SwiftData

// MARK: - Split Deletion Helper (§8, A9, casi 12, 13, 16, 19, 20, 51)

/// Helper unico per tutti i percorsi di eliminazione che possono coinvolgere spese divise o rimborsi.
/// Applica A9 (chiede sempre prima di eliminare denaro reale) e gestisce orfani/duplicati in modo atomico.
@MainActor
enum SplitDeletion {

    enum ExpenseDeletionChoice: Equatable {
        case keepReimbursements
        case deleteReimbursements
    }

    enum TransactionDeletionPlan {
        /// Movimento normale (o trasferimento / ricorrenza): nessuna conferma split necessaria.
        case standard
        /// Spesa divisa con almeno un rimborso in denaro collegato (A9, caso 12): richiede scelta utente.
        case splitExpenseWithReimbursements(
            expense: Transaction,
            splits: [Split],
            payments: [SplitPayment],
            linkedReimbursements: [Transaction]
        )
        /// Spesa divisa senza rimborsi in denaro (0 incassi o solo compensazioni): eliminazione atomica diretta.
        case splitExpenseWithoutMoneyReimbursements(
            expense: Transaction,
            splits: [Split],
            payments: [SplitPayment]
        )
        /// Movimento di entrata collegato a uno split attivo (caso 13): richiede conferma con nuovo residuo.
        case reimbursement(
            transaction: Transaction,
            payments: [SplitPayment],
            payerName: String,
            expenseName: String,
            creditAfterDeletion: Decimal
        )
        /// Movimento di entrata collegato solo a incassi orfani (split o spesa già spariti): eliminazione diretta.
        case orphanReimbursement(
            transaction: Transaction,
            payments: [SplitPayment]
        )
    }

    struct AccountDeletionImpact: Equatable {
        let splitExpenseCount: Int
        let reimbursementCount: Int

        var hasSplitImpact: Bool {
            splitExpenseCount > 0 || reimbursementCount > 0
        }
    }

    /// Stato osservabile per guidare i dialoghi di conferma in qualunque vista che elimina movimenti.
    enum PendingConfirmation: Identifiable {
        case splitExpenseWithReimbursements(
            expense: Transaction,
            splits: [Split],
            payments: [SplitPayment],
            linkedReimbursements: [Transaction]
        )
        case reimbursement(
            transaction: Transaction,
            payments: [SplitPayment],
            payerName: String,
            expenseName: String,
            creditAfterDeletion: Decimal
        )

        var id: UUID {
            switch self {
            case .splitExpenseWithReimbursements(let expense, _, _, _): return expense.id
            case .reimbursement(let transaction, _, _, _, _): return transaction.id
            }
        }
    }

    // MARK: - Participant Display Helper (caso 31)

    static func participantDisplayName(name: String, order: Int) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return String(format: NSLocalizedString("split_person_placeholder", comment: "Unnamed participant"), order + 1)
    }

    // MARK: - Inspection

    /// Ispeziona l'impatto dell'eliminazione di `transaction` rispetto a `splits` e `payments`.
    static func inspectTransactionDeletion(
        transaction: Transaction,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String = "EUR"
    ) -> TransactionDeletionPlan {
        let matchingSplits = splits.filter { $0.expenseTransactionId == transaction.id }
        if !matchingSplits.isEmpty {
            let splitIds = Set(matchingSplits.map(\.id))
            let matchingPayments = payments.filter { splitIds.contains($0.splitId) }
            let linkedReimbursements = linkedMoneyReimbursements(
                for: matchingPayments,
                excludingSplitIds: splitIds,
                allPayments: payments,
                transactions: transactions
            )
            if !linkedReimbursements.isEmpty {
                return .splitExpenseWithReimbursements(
                    expense: transaction,
                    splits: matchingSplits,
                    payments: matchingPayments,
                    linkedReimbursements: linkedReimbursements
                )
            }
            return .splitExpenseWithoutMoneyReimbursements(
                expense: transaction,
                splits: matchingSplits,
                payments: matchingPayments
            )
        }

        let reimbursementPayments = payments.filter {
            $0.kind == SplitLimits.paymentKindMoney && $0.transactionId == transaction.id
        }
        if !reimbursementPayments.isEmpty {
            let txById = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let splitsById = Dictionary(splits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            // Trova lo split collegato con spesa esistente (se più d'uno, preferisce quello attivo nell'indice).
            let currentIndex = SplitSnapshotAdapter.buildIndex(
                splits: splits,
                payments: payments,
                transactions: transactions,
                currencyCode: currencyCode
            )
            let preferredSplit: Split? = {
                if let outcome = currentIndex.reimbursementOutcome(for: transaction.id),
                   let s = splitsById[outcome.splitId],
                   txById[s.expenseTransactionId] != nil {
                    return s
                }
                return reimbursementPayments
                    .compactMap { splitsById[$0.splitId] }
                    .first { txById[$0.expenseTransactionId] != nil }
            }()

            if let split = preferredSplit, let expense = txById[split.expenseTransactionId] {
                let matchingPayment = reimbursementPayments.first { $0.splitId == split.id } ?? reimbursementPayments[0]
                let payerName: String = {
                    if let pid = matchingPayment.participantId,
                       let participant = split.decodedParticipants?.first(where: { $0.id == pid }) {
                        return participantDisplayName(name: participant.name, order: participant.order)
                    }
                    return NSLocalizedString("Altri incassi", comment: "Unassigned reimbursement payer")
                }()

                // Simula il credito risultante con SplitMath senza questo rimborso (caso 13, 100% esatto).
                let remainingPayments = payments.filter { $0.transactionId != transaction.id }
                let remainingTransactions = transactions.filter { $0.id != transaction.id }
                let simulatedIndex = SplitSnapshotAdapter.buildIndex(
                    splits: splits,
                    payments: remainingPayments,
                    transactions: remainingTransactions,
                    currencyCode: currencyCode
                )
                let newCredit = simulatedIndex.result(for: split.id)?.openCredit ?? .zero
                return .reimbursement(
                    transaction: transaction,
                    payments: reimbursementPayments,
                    payerName: payerName,
                    expenseName: expense.name,
                    creditAfterDeletion: newCredit
                )
            }

            return .orphanReimbursement(transaction: transaction, payments: reimbursementPayments)
        }

        return .standard
    }

    /// Indice leggero calcolato una volta per render in O(S + P + T) per verificare conferme eliminazione
    /// e destinazione dettaglio senza ricostruire `SplitIndex` su ogni riga (caso 52).
    struct RowLookup {
        private let txIds: Set<UUID>
        private let splitsById: [UUID: Split]
        private let confirmationRequiredTxIds: Set<UUID>

        init(splits: [Split], payments: [SplitPayment], transactions: [Transaction]) {
            let txIds = Set(transactions.map(\.id))
            let splitsById = Dictionary(splits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            self.txIds = txIds
            self.splitsById = splitsById

            guard !splits.isEmpty || !payments.isEmpty else {
                self.confirmationRequiredTxIds = []
                return
            }

            var splitIdsByExpenseId: [UUID: Set<UUID>] = [:]
            for split in splits {
                splitIdsByExpenseId[split.expenseTransactionId, default: []].insert(split.id)
            }

            // Mappa transactionId -> insieme di splitId che lo referenziano tramite pagamenti in denaro.
            var moneySplitIdsByTxId: [UUID: Set<UUID>] = [:]
            var moneyTxIdsBySplitId: [UUID: [UUID]] = [:]
            for payment in payments where payment.kind == SplitLimits.paymentKindMoney {
                guard let txId = payment.transactionId else { continue }
                moneySplitIdsByTxId[txId, default: []].insert(payment.splitId)
                moneyTxIdsBySplitId[payment.splitId, default: []].append(txId)
            }

            var required: Set<UUID> = []

            // 1. Spese divise con almeno un rimborso in denaro reale non condiviso con altri split (A9, caso 12).
            for (expenseId, ownSplitIds) in splitIdsByExpenseId {
                var hasExclusiveMoneyReimbursement = false
                for splitId in ownSplitIds {
                    for txId in moneyTxIdsBySplitId[splitId] ?? [] {
                        guard txIds.contains(txId) else { continue }
                        let referencingSplits = moneySplitIdsByTxId[txId] ?? []
                        if referencingSplits.isSubset(of: ownSplitIds) {
                            hasExclusiveMoneyReimbursement = true
                            break
                        }
                    }
                    if hasExclusiveMoneyReimbursement { break }
                }
                if hasExclusiveMoneyReimbursement {
                    required.insert(expenseId)
                }
            }

            // 2. Rimborsi collegati ad almeno uno split la cui spesa esiste ancora (caso 13, nessuna simulazione).
            for (reimbTxId, referencingSplitIds) in moneySplitIdsByTxId {
                guard !splitIdsByExpenseId.keys.contains(reimbTxId) else { continue }
                let hasLiveSplit = referencingSplitIds.contains { splitId in
                    guard let split = splitsById[splitId] else { return false }
                    return txIds.contains(split.expenseTransactionId)
                }
                if hasLiveSplit {
                    required.insert(reimbTxId)
                }
            }

            self.confirmationRequiredTxIds = required
        }

        func requiresConfirmation(for transactionId: UUID) -> Bool {
            confirmationRequiredTxIds.contains(transactionId)
        }

        func detailTarget(for transaction: Transaction, splitIndex: SplitIndex) -> UUID? {
            if let primaryId = splitIndex.primarySplitIdByExpenseId[transaction.id] {
                return primaryId
            }
            if let outcome = splitIndex.reimbursementOutcome(for: transaction.id),
               let split = splitsById[outcome.splitId],
               txIds.contains(split.expenseTransactionId) {
                return outcome.splitId
            }
            return nil
        }
    }

    static func makeRowLookup(
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction]
    ) -> RowLookup {
        RowLookup(splits: splits, payments: payments, transactions: transactions)
    }

    /// Indica se l'eliminazione richiede un dialogo di conferma (senza simulare `SplitIndex`, caso 52).
    static func requiresConfirmation(
        for transaction: Transaction,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String = "EUR"
    ) -> Bool {
        let txIds = Set(transactions.map(\.id))
        let matchingSplits = splits.filter { $0.expenseTransactionId == transaction.id }
        if !matchingSplits.isEmpty {
            let splitIds = Set(matchingSplits.map(\.id))
            for payment in payments where payment.kind == SplitLimits.paymentKindMoney && splitIds.contains(payment.splitId) {
                guard let txId = payment.transactionId, txIds.contains(txId) else { continue }
                let referencedElsewhere = payments.contains {
                    !splitIds.contains($0.splitId) && $0.transactionId == txId
                }
                if !referencedElsewhere {
                    return true
                }
            }
            return false
        }

        let splitsById = Dictionary(splits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return payments.contains { payment in
            guard payment.kind == SplitLimits.paymentKindMoney,
                  payment.transactionId == transaction.id,
                  let split = splitsById[payment.splitId] else {
                return false
            }
            return txIds.contains(split.expenseTransactionId)
        }
    }

    // MARK: - Execution (Single Atomic Save)

    /// Esegue l'eliminazione di un movimento: se serve conferma popola `pendingConfirmation` e non cancella nulla;
    /// altrimenti elimina subito in modo atomico (inclusa l'eventuale coppia di trasferimento).
    @discardableResult
    static func requestOrDeleteTransaction(
        _ transaction: Transaction,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String = "EUR",
        context: ModelContext,
        pendingConfirmation: Binding<PendingConfirmation?>
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        let plan = inspectTransactionDeletion(
            transaction: transaction,
            splits: splits,
            payments: payments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        switch plan {
        case .splitExpenseWithReimbursements(let expense, let matchingSplits, let matchingPayments, let linkedReimbursements):
            pendingConfirmation.wrappedValue = .splitExpenseWithReimbursements(
                expense: expense,
                splits: matchingSplits,
                payments: matchingPayments,
                linkedReimbursements: linkedReimbursements
            )
            return false

        case .reimbursement(let tx, let matchingPayments, let payerName, let expenseName, let creditAfterDeletion):
            pendingConfirmation.wrappedValue = .reimbursement(
                transaction: tx,
                payments: matchingPayments,
                payerName: payerName,
                expenseName: expenseName,
                creditAfterDeletion: creditAfterDeletion
            )
            return false

        case .splitExpenseWithoutMoneyReimbursements(let expense, let matchingSplits, let matchingPayments):
            matchingPayments.forEach(context.delete)
            matchingSplits.forEach(context.delete)
            context.delete(expense)
            return context.safeSave()

        case .orphanReimbursement(let tx, let matchingPayments):
            matchingPayments.forEach(context.delete)
            context.delete(tx)
            return context.safeSave()

        case .standard:
            return deleteStandardTransaction(transaction, allTransactions: transactions, context: context)
        }
    }

    /// Prepara nel `ModelContext` la rimozione della divisione per una spesa (senza eliminare la spesa e senza chiamare `safeSave()`),
    /// così chiamanti come `AddTransactionView.save()` o `deleteSplitExpense` eseguono un unico salvataggio atomico.
    static func stageRemoveSplits(
        forExpenseId expenseId: UUID,
        choice: ExpenseDeletionChoice,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        context: ModelContext
    ) {
        let matchingSplits = splits.filter { $0.expenseTransactionId == expenseId }
        let splitIds = Set(matchingSplits.map(\.id))
        let matchingPayments = payments.filter { splitIds.contains($0.splitId) }

        if choice == .deleteReimbursements {
            let linked = linkedMoneyReimbursements(
                for: matchingPayments,
                excludingSplitIds: splitIds,
                allPayments: payments,
                transactions: transactions
            )
            linked.forEach(context.delete)
        }
        matchingPayments.forEach(context.delete)
        matchingSplits.forEach(context.delete)
    }

    /// Elimina una spesa divisa applicando la scelta A9 (caso 12).
    @discardableResult
    static func deleteSplitExpense(
        _ expense: Transaction,
        choice: ExpenseDeletionChoice,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        stageRemoveSplits(
            forExpenseId: expense.id,
            choice: choice,
            splits: splits,
            payments: payments,
            transactions: transactions,
            context: context
        )
        context.delete(expense)
        return context.safeSave()
    }

    /// Elimina un movimento di rimborso e tutti i `SplitPayment` collegati (caso 13).
    @discardableResult
    static func deleteReimbursementTransaction(
        _ transaction: Transaction,
        payments: [SplitPayment],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        let matchingPayments = payments.filter { $0.transactionId == transaction.id }
        matchingPayments.forEach(context.delete)
        context.delete(transaction)
        return context.safeSave()
    }

    /// Elimina un singolo `SplitPayment` dal dettaglio credito (§6.4):
    /// per `"money"` elimina anche il movimento collegato (se non referenziato da altri incassi);
    /// per `"offset"` elimina solo l'incasso.
    @discardableResult
    static func deleteSplitPayment(
        _ payment: SplitPayment,
        allPayments: [SplitPayment],
        transactions: [Transaction],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        if payment.kind == SplitLimits.paymentKindMoney, let txId = payment.transactionId {
            let referencedElsewhere = allPayments.contains { $0.id != payment.id && $0.transactionId == txId }
            if !referencedElsewhere, let tx = transactions.first(where: { $0.id == txId }) {
                context.delete(tx)
            }
        }
        context.delete(payment)
        return context.safeSave()
    }

    /// Scollega un movimento di entrata dal suo split (caso 16): elimina i `SplitPayment` collegati,
    /// il movimento resta un'entrata normale.
    @discardableResult
    static func unlinkReimbursement(
        _ transaction: Transaction,
        payments: [SplitPayment],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        let matchingPayments = payments.filter { $0.transactionId == transaction.id }
        guard !matchingPayments.isEmpty else { return true }
        matchingPayments.forEach(context.delete)
        return context.safeSave()
    }

    /// Elimina gli split duplicati su una stessa spesa (caso 51), conservando lo split vincente `keepingSplitId`.
    @discardableResult
    static func deleteDuplicateSplits(
        forExpenseId expenseId: UUID,
        keepingSplitId: UUID,
        splits: [Split],
        payments: [SplitPayment],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        let duplicates = splits.filter { $0.expenseTransactionId == expenseId && $0.id != keepingSplitId }
        guard !duplicates.isEmpty else { return true }
        let duplicateIds = Set(duplicates.map(\.id))
        let duplicatePayments = payments.filter { duplicateIds.contains($0.splitId) }
        duplicatePayments.forEach(context.delete)
        duplicates.forEach(context.delete)
        return context.safeSave()
    }

    /// Elimina un movimento normale (o entrambe le gambe di un trasferimento).
    @discardableResult
    static func deleteStandardTransaction(
        _ transaction: Transaction,
        allTransactions: [Transaction],
        context: ModelContext
    ) -> Bool {
        guard FullAccessGate.allowWrite() else { return false }
        if transaction.isTransfer, !transaction.transferGroupId.isEmpty {
            if let pair = allTransactions.first(where: {
                $0.isTransfer && $0.id != transaction.id && $0.transferGroupId == transaction.transferGroupId
            }) {
                context.delete(pair)
            }
        }
        context.delete(transaction)
        return context.safeSave()
    }

    // MARK: - Account Deletion (casi 19 & 20)

    /// Conta spese divise e rimborsi contenuti nel conto per l'avviso di conferma eliminazione conto.
    static func accountDeletionImpact(
        account: Account,
        splits: [Split],
        payments: [SplitPayment]
    ) -> AccountDeletionImpact {
        let accountTxIds = Set(account.transactions.map(\.id))
        guard !accountTxIds.isEmpty else {
            return AccountDeletionImpact(splitExpenseCount: 0, reimbursementCount: 0)
        }
        let splitExpenseIds = Set(splits.map(\.expenseTransactionId).filter { accountTxIds.contains($0) })
        let reimbursementTxIds = Set(
            payments
                .filter { $0.kind == SplitLimits.paymentKindMoney }
                .compactMap(\.transactionId)
                .filter { accountTxIds.contains($0) }
        )
        return AccountDeletionImpact(
            splitExpenseCount: splitExpenseIds.count,
            reimbursementCount: reimbursementTxIds.count
        )
    }

    /// Pulisce nel `ModelContext` gli split e gli incassi legati al conto in eliminazione (casi 19 & 20),
    /// senza cancellare i movimenti di rimborso presenti su ALTRI conti (che restano entrate normali).
    /// Non chiama `safeSave()` da sola così il chiamante può salvarla insieme a `context.delete(account)`.
    static func stageSplitCleanupForAccountDeletion(
        account: Account,
        splits: [Split],
        payments: [SplitPayment],
        context: ModelContext
    ) {
        let accountTxIds = Set(account.transactions.map(\.id))
        guard !accountTxIds.isEmpty else { return }

        let affectedSplits = splits.filter { accountTxIds.contains($0.expenseTransactionId) }
        let affectedSplitIds = Set(affectedSplits.map(\.id))
        let affectedPayments = payments.filter { payment in
            affectedSplitIds.contains(payment.splitId)
                || (payment.transactionId.map { accountTxIds.contains($0) } ?? false)
        }

        affectedPayments.forEach(context.delete)
        affectedSplits.forEach(context.delete)
    }

    /// Percorso esplicito completo di eliminazione conto da `AccountsView` (casi 19 & 20).
    static func deleteAccount(
        _ account: Account,
        splits: [Split],
        payments: [SplitPayment],
        context: ModelContext
    ) {
        guard FullAccessGate.allowWrite() else { return }
        stageSplitCleanupForAccountDeletion(account: account, splits: splits, payments: payments, context: context)
        SyncService.shared.deleteLedgerAccount(account, context: context)
    }

    // MARK: - Private Helpers

    private static func linkedMoneyReimbursements(
        for matchingPayments: [SplitPayment],
        excludingSplitIds: Set<UUID>,
        allPayments: [SplitPayment],
        transactions: [Transaction]
    ) -> [Transaction] {
        let txById = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<UUID> = []
        var result: [Transaction] = []
        for payment in matchingPayments where payment.kind == SplitLimits.paymentKindMoney {
            guard let txId = payment.transactionId, seen.insert(txId).inserted else { continue }
            let referencedElsewhere = allPayments.contains {
                !excludingSplitIds.contains($0.splitId) && $0.transactionId == txId
            }
            if !referencedElsewhere, let tx = txById[txId] {
                result.append(tx)
            }
        }
        return result
    }
}

// MARK: - Shared Confirmation Dialog Modifier (A9 & Caso 13)

private struct SplitDeletionDialogsModifier: ViewModifier {
    @Binding var pending: SplitDeletion.PendingConfirmation?
    let splits: [Split]
    let payments: [SplitPayment]
    let transactions: [Transaction]
    let hideBalance: Bool
    @Environment(\.modelContext) private var context

    private func money(_ value: Decimal) -> String {
        hideBalance ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                dialogTitle,
                isPresented: Binding(
                    get: { pending != nil },
                    set: { if !$0 { pending = nil } }
                ),
                titleVisibility: .visible
            ) {
                switch pending {
                case .splitExpenseWithReimbursements(let expense, _, _, _):
                    Button(String(localized: "split_keep_reimbursements")) {
                        SplitDeletion.deleteSplitExpense(
                            expense,
                            choice: .keepReimbursements,
                            splits: splits,
                            payments: payments,
                            transactions: transactions,
                            context: context
                        )
                        pending = nil
                    }
                    .accessibilityIdentifier("btn_splitDelete_keepReimbursements")

                    Button(String(localized: "split_delete_reimbursements"), role: .destructive) {
                        SplitDeletion.deleteSplitExpense(
                            expense,
                            choice: .deleteReimbursements,
                            splits: splits,
                            payments: payments,
                            transactions: transactions,
                            context: context
                        )
                        pending = nil
                    }
                    .accessibilityIdentifier("btn_splitDelete_deleteReimbursements")

                    Button("Annulla", role: .cancel) { pending = nil }

                case .reimbursement(let transaction, _, _, _, _):
                    Button("Elimina", role: .destructive) {
                        SplitDeletion.deleteReimbursementTransaction(
                            transaction,
                            payments: payments,
                            context: context
                        )
                        pending = nil
                    }
                    .accessibilityIdentifier("btn_splitDelete_confirmReimbursement")

                    Button("Annulla", role: .cancel) { pending = nil }

                case nil:
                    EmptyView()
                }
            } message: {
                switch pending {
                case .splitExpenseWithReimbursements:
                    Text("split_delete_expense_message")
                case .reimbursement(_, _, let payerName, let expenseName, let creditAfterDeletion):
                    Text(
                        String(
                            format: NSLocalizedString(
                                "split_delete_reimbursement_message",
                                comment: "Confirm deleting reimbursement transaction"
                            ),
                            payerName,
                            expenseName,
                            money(creditAfterDeletion)
                        )
                    )
                case nil:
                    EmptyView()
                }
            }
    }

    private var dialogTitle: String {
        switch pending {
        case .splitExpenseWithReimbursements:
            return NSLocalizedString("split_delete_expense_title", comment: "Delete split expense dialog title")
        case .reimbursement:
            return NSLocalizedString("split_delete_reimbursement_title", comment: "Delete reimbursement dialog title")
        case nil:
            return ""
        }
    }
}

extension View {
    func splitDeletionDialogs(
        pending: Binding<SplitDeletion.PendingConfirmation?>,
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        hideBalance: Bool = false
    ) -> some View {
        modifier(
            SplitDeletionDialogsModifier(
                pending: pending,
                splits: splits,
                payments: payments,
                transactions: transactions,
                hideBalance: hideBalance
            )
        )
    }
}
