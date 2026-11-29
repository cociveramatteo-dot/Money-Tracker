import Foundation

/// Riepilogo puro per persona dei crediti aperti (§6.6, casi 30–31).
nonisolated struct SplitPersonCreditItem: Equatable, Hashable, Sendable {
    let splitId: UUID
    let expenseTransactionId: UUID
    let participantId: UUID
    let participantOrder: Int
    let remaining: Decimal
}

nonisolated struct SplitPersonSummary: Equatable, Hashable, Identifiable, Sendable {
    /// Chiave univoca stabile: `"named:<norm>"` per nomi raggruppati, `"unnamed:<splitId>:<participantId>"` per senza nome.
    let id: String
    /// Nome mostrato (`""` se senza nome → la UI calcola «Persona N»).
    let displayName: String
    let isNamed: Bool
    let totalRemaining: Decimal
    let items: [SplitPersonCreditItem]
}

/// Punto unico per tutti i consumatori di spese divise (§4.5–§4.6, §8, caso 51, caso 52).
/// Costruito in O(n) da istantanee pure, senza SwiftData. Con zero split restituisce sempre `tx.amount` (I5/I9).
nonisolated struct SplitIndex: Equatable, Sendable {
    let resultsBySplitId: [UUID: SplitResult]
    let primarySplitIdByExpenseId: [UUID: UUID]
    let allSplitIdsByExpenseId: [UUID: [UUID]]
    let reimbursementOutcomeByTxId: [UUID: SplitPaymentOutcome]
    private let expensesById: [UUID: SplitTxSnapshot]

    static let empty = SplitIndex(
        resultsBySplitId: [:],
        primarySplitIdByExpenseId: [:],
        allSplitIdsByExpenseId: [:],
        reimbursementOutcomeByTxId: [:],
        expensesById: [:]
    )

    static func build(
        splits: [SplitSnapshot],
        payments: [SplitPaymentSnapshot],
        transactions: [SplitTxSnapshot],
        currencyCode: String = "EUR"
    ) -> SplitIndex {
        guard !splits.isEmpty else { return .empty }
        let scale = SplitMath.fractionDigits(forCurrencyCode: currencyCode)
        return build(splits: splits, payments: payments, transactions: transactions, scale: scale)
    }

    static func build(
        splits: [SplitSnapshot],
        payments: [SplitPaymentSnapshot],
        transactions: [SplitTxSnapshot],
        scale: Int
    ) -> SplitIndex {
        guard !splits.isEmpty else { return .empty }

        // Deduplica movimenti per id in modo deterministico
        var txById: [UUID: SplitTxSnapshot] = [:]
        txById.reserveCapacity(transactions.count)
        for tx in transactions {
            txById[tx.id] = tx
        }

        // Ordine stabile degli split: (createdAt, id) — caso 51: vince lo split più vecchio
        let sortedSplits = deduplicateAndSortSplits(splits)

        // Raggruppa gli incassi per splitId in O(n)
        var paymentsBySplitId: [UUID: [SplitPaymentSnapshot]] = [:]
        for payment in payments {
            paymentsBySplitId[payment.splitId, default: []].append(payment)
        }

        var resultsBySplitId: [UUID: SplitResult] = [:]
        resultsBySplitId.reserveCapacity(sortedSplits.count)
        var primarySplitIdByExpenseId: [UUID: UUID] = [:]
        var allSplitIdsByExpenseId: [UUID: [UUID]] = [:]
        var reimbursementOutcomeByTxId: [UUID: SplitPaymentOutcome] = [:]
        var claimedExpenseIds: Set<UUID> = []
        var usedMoneyTransactionIds: Set<UUID> = []

        for split in sortedSplits {
            allSplitIdsByExpenseId[split.expenseTransactionId, default: []].append(split.id)
            let isDuplicate = !claimedExpenseIds.insert(split.expenseTransactionId).inserted
            let splitPayments = paymentsBySplitId[split.id] ?? []

            let result = SplitMath.evaluate(
                split: split,
                payments: splitPayments,
                transactionsById: txById,
                scale: scale,
                isDuplicateForExpense: isDuplicate,
                usedMoneyTransactionIds: &usedMoneyTransactionIds
            )
            resultsBySplitId[split.id] = result

            if !isDuplicate {
                primarySplitIdByExpenseId[split.expenseTransactionId] = split.id
            }

            // Registra i movimenti di rimborso effettivi solo per split validi (§4.5)
            if result.isValid {
                for outcome in result.paymentOutcomes
                    where outcome.kind == SplitLimits.paymentKindMoney && outcome.isEffective {
                    if let txId = outcome.transactionId, reimbursementOutcomeByTxId[txId] == nil {
                        reimbursementOutcomeByTxId[txId] = outcome
                    }
                }
            }
        }

        return SplitIndex(
            resultsBySplitId: resultsBySplitId,
            primarySplitIdByExpenseId: primarySplitIdByExpenseId,
            allSplitIdsByExpenseId: allSplitIdsByExpenseId,
            reimbursementOutcomeByTxId: reimbursementOutcomeByTxId,
            expensesById: txById
        )
    }

    // MARK: - Consumer API (§8)

    /// Importo che conta in statistiche, budget e totali Movimenti/Fisse (§4.5, §8, Q1):
    /// - uscita divisa valida → `S` (`countedExpense`);
    /// - rimborso valido di uno split valido → `excess` (0 se nessuna eccedenza);
    /// - tutto il resto (movimenti normali, split non validi/orfani) → `tx.amount`.
    func statsAmount(of tx: SplitTxSnapshot) -> Decimal {
        if let splitId = primarySplitIdByExpenseId[tx.id],
           let result = resultsBySplitId[splitId],
           result.isValid {
            return result.countedExpense
        }
        if let outcome = reimbursementOutcomeByTxId[tx.id] {
            return outcome.excess
        }
        return tx.amount
    }

    /// Overload comodo quando il chiamante ha già `(id, amount)` del movimento.
    func statsAmount(transactionId: UUID, originalAmount: Decimal) -> Decimal {
        if let splitId = primarySplitIdByExpenseId[transactionId],
           let result = resultsBySplitId[splitId],
           result.isValid {
            return result.countedExpense
        }
        if let outcome = reimbursementOutcomeByTxId[transactionId] {
            return outcome.excess
        }
        return originalAmount
    }

    func isSplitExpense(_ transactionId: UUID) -> Bool {
        primarySplitIdByExpenseId[transactionId] != nil
    }

    func splitResult(forExpenseId transactionId: UUID) -> SplitResult? {
        guard let splitId = primarySplitIdByExpenseId[transactionId] else { return nil }
        return resultsBySplitId[splitId]
    }

    func hasDuplicateSplits(forExpenseId transactionId: UUID) -> Bool {
        (allSplitIdsByExpenseId[transactionId]?.count ?? 0) > 1
    }

    func isReimbursement(_ transactionId: UUID) -> Bool {
        reimbursementOutcomeByTxId[transactionId] != nil
    }

    func reimbursementOutcome(for transactionId: UUID) -> SplitPaymentOutcome? {
        reimbursementOutcomeByTxId[transactionId]
    }

    func result(for splitId: UUID) -> SplitResult? {
        resultsBySplitId[splitId]
    }

    /// Crediti aperti inclusi nella previsione («a conti fatti», §4.6, A8, caso 22, caso 25):
    /// somma `C` degli split validi, Aperti, il cui conto spesa è in `includedAccountIds`
    /// e la cui spesa conta nella previsione del mese (`isDone` oppure pianificata nel mese di `projectionDay`).
    func openCredits(
        includedAccountIds: Set<UUID>,
        projectionDay: Date,
        calendar: Calendar = .current
    ) -> Decimal {
        var total: Decimal = 0
        for result in resultsBySplitId.values where result.isValid && result.status == .open && result.openCredit > 0 {
            guard let expense = expensesById[result.expenseTransactionId],
                  let accountId = expense.accountId,
                  includedAccountIds.contains(accountId) else {
                continue
            }
            // Regola §4.6 (identica a ProjectionRules.countsInProjection per uscite singole)
            let countsInMonth = expense.isDone
                || calendar.isDate(expense.date, equalTo: projectionDay, toGranularity: .month)
            if countsInMonth {
                total += result.openCredit
            }
        }
        return total
    }

    /// Riepilogo per persona dei crediti aperti (§6.6, casi 30–31):
    /// raggruppa per nome normalizzato (spazi/maiuscole/accenti ignorati); senza nome resta per spesa.
    func personSummaries() -> [SplitPersonSummary] {
        var namedDisplayByKey: [String: String] = [:]
        var namedItemsByKey: [String: [SplitPersonCreditItem]] = [:]
        var unnamedSummaries: [SplitPersonSummary] = []

        let openResults = resultsBySplitId.values
            .filter { $0.isValid && $0.status == .open }
            .sorted { lhs, rhs in
                let d1 = expensesById[lhs.expenseTransactionId]?.date ?? Date(timeIntervalSince1970: 0)
                let d2 = expensesById[rhs.expenseTransactionId]?.date ?? Date(timeIntervalSince1970: 0)
                if d1 != d2 { return d1 > d2 }
                return lhs.splitId.uuidString < rhs.splitId.uuidString
            }

        for result in openResults {
            for p in result.participants where p.remaining > 0 {
                let item = SplitPersonCreditItem(
                    splitId: result.splitId,
                    expenseTransactionId: result.expenseTransactionId,
                    participantId: p.id,
                    participantOrder: p.order,
                    remaining: p.remaining
                )
                let trimmed = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    unnamedSummaries.append(SplitPersonSummary(
                        id: "unnamed:\(result.splitId.uuidString):\(p.id.uuidString)",
                        displayName: "",
                        isNamed: false,
                        totalRemaining: p.remaining,
                        items: [item]
                    ))
                } else {
                    let norm = Self.normalizePersonName(trimmed)
                    if namedDisplayByKey[norm] == nil {
                        namedDisplayByKey[norm] = trimmed
                    }
                    namedItemsByKey[norm, default: []].append(item)
                }
            }
        }

        let namedSummaries: [SplitPersonSummary] = namedItemsByKey.map { key, items in
            let total = items.reduce(Decimal(0)) { $0 + $1.remaining }
            return SplitPersonSummary(
                id: "named:\(key)",
                displayName: namedDisplayByKey[key] ?? key,
                isNamed: true,
                totalRemaining: total,
                items: items
            )
        }
        .sorted { lhs, rhs in
            if lhs.totalRemaining != rhs.totalRemaining { return lhs.totalRemaining > rhs.totalRemaining }
            return lhs.id < rhs.id
        }

        return namedSummaries + unnamedSummaries
    }

    static func normalizePersonName(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - Internal Helpers

    private static func deduplicateAndSortSplits(_ splits: [SplitSnapshot]) -> [SplitSnapshot] {
        let sorted = splits.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        var seen: Set<UUID> = []
        var unique: [SplitSnapshot] = []
        unique.reserveCapacity(sorted.count)
        for s in sorted where seen.insert(s.id).inserted {
            unique.append(s)
        }
        return unique
    }
}
