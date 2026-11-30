import Foundation

/// Segmento del filtro «Da rimborsare» in Movimenti (progetto S-80 §6.2, mockup 10). Predefinito: `open`.
nonisolated enum SplitCreditSegment: String, CaseIterable, Hashable, Sendable {
    case open
    case settled
    case archived

    /// Segmento di appartenenza di un risultato: gli split non validi («Da sistemare») restano tra gli Aperti,
    /// così l'utente li trova e li sistema; non contano però nel totale (§4.2).
    static func of(_ result: SplitResult) -> SplitCreditSegment {
        switch result.status {
        case .archived: return .archived
        case .settled: return .settled
        case .open: return .open
        }
    }
}

/// Dati minimi della spesa per ordinare e cercare nel filtro, senza SwiftData.
nonisolated struct SplitCreditExpenseInfo: Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let date: Date
    let createdAt: Date
}

/// Lista pronta per il filtro «Da rimborsare»: righe ordinate, conteggi per segmento e totale da recuperare.
nonisolated struct SplitCreditList: Equatable, Sendable {
    let results: [SplitResult]
    let countsBySegment: [SplitCreditSegment: Int]
    /// Σ `C` dei crediti validi e aperti della lista (stesso valore della card Home senza ricerca).
    let openTotal: Decimal

    static let empty = SplitCreditList(results: [], countsBySegment: [:], openTotal: 0)

    func count(_ segment: SplitCreditSegment) -> Int {
        countsBySegment[segment] ?? 0
    }
}

extension SplitIndex {
    /// Spese divise per il filtro «Da rimborsare» (§6.2):
    /// - solo lo split principale di ogni spesa (caso 51) e solo se la spesa esiste ancora (orfani esclusi, A10);
    /// - ricerca su nome della spesa o nome di una persona (spazi/maiuscole/accenti ignorati);
    /// - ordine stabile: data spesa decrescente, poi `createdAt` decrescente, poi id.
    func creditList(
        segment: SplitCreditSegment,
        expenses: [UUID: SplitCreditExpenseInfo],
        query: String = ""
    ) -> SplitCreditList {
        guard !primarySplitIdByExpenseId.isEmpty, !expenses.isEmpty else { return .empty }

        let normalizedQuery = Self.normalizePersonName(query)
        var counts: [SplitCreditSegment: Int] = [:]
        var selected: [(SplitResult, SplitCreditExpenseInfo)] = []
        var openTotal: Decimal = 0

        for (expenseId, splitId) in primarySplitIdByExpenseId {
            guard let expense = expenses[expenseId], let result = resultsBySplitId[splitId] else { continue }
            if !normalizedQuery.isEmpty, !Self.matches(result: result, expenseName: expense.name, query: normalizedQuery) {
                continue
            }
            let resultSegment = SplitCreditSegment.of(result)
            counts[resultSegment, default: 0] += 1
            if result.isValid, result.status == .open {
                openTotal += result.openCredit
            }
            if resultSegment == segment {
                selected.append((result, expense))
            }
        }

        let ordered = selected.sorted { lhs, rhs in
            if lhs.1.date != rhs.1.date { return lhs.1.date > rhs.1.date }
            if lhs.1.createdAt != rhs.1.createdAt { return lhs.1.createdAt > rhs.1.createdAt }
            return lhs.0.splitId.uuidString < rhs.0.splitId.uuidString
        }
        .map(\.0)

        return SplitCreditList(results: ordered, countsBySegment: counts, openTotal: openTotal)
    }

    private static func matches(result: SplitResult, expenseName: String, query: String) -> Bool {
        if normalizePersonName(expenseName).contains(query) { return true }
        return result.participants.contains { normalizePersonName($0.name).contains(query) }
    }
}

extension SplitIndex {
    /// Riepilogo «Per persona» (§6.6) limitato alle spese che esistono ancora (orfani esclusi, A10).
    func personSummaries(existingExpenseIds: Set<UUID>) -> [SplitPersonSummary] {
        personSummaries().compactMap { summary in
            let items = summary.items.filter { existingExpenseIds.contains($0.expenseTransactionId) }
            guard !items.isEmpty else { return nil }
            return SplitPersonSummary(
                id: summary.id,
                displayName: summary.displayName,
                isNamed: summary.isNamed,
                totalRemaining: items.reduce(Decimal.zero) { $0 + $1.remaining },
                items: items
            )
        }
    }
}

extension Array where Element == SplitPersonSummary {
    /// Totale da recuperare e numero di spese distinte del riepilogo (hero di `SplitPeopleView`).
    var totalRemaining: Decimal { reduce(Decimal.zero) { $0 + $1.totalRemaining } }
    var distinctSplitCount: Int { Set(flatMap { $0.items.map(\.splitId) }).count }
}

extension SplitIndex {
    /// «Segna come da rimborsare» (§6.2, A11, casi 43–45): solo uscite singole non già divise.
    /// Escluse: entrate, trasferimenti, movimenti di una serie ricorrente, importi fuori limite,
    /// spese che hanno già uno split (anche duplicato o non valido).
    func canMarkForReimbursement(_ tx: SplitTxSnapshot) -> Bool {
        tx.type == "Uscita"
            && !tx.isTransfer
            && tx.templateId.isEmpty
            && tx.recurringFrequency.isEmpty
            && tx.amount > 0
            && tx.amount <= SplitLimits.maxAmount
            && allSplitIdsByExpenseId[tx.id] == nil
    }
}
