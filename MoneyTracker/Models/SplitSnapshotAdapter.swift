import Foundation

/// Preferenze locali per i crediti da recuperare (progetto S-80 §6.8, non sincronizzate).
enum SplitPreferences {
    static let includeInForecastKey = "splits.includeInForecast"
    static let reminderDaysKey = "splits.reminderDays"

    /// Default `true` (A7 / §6.8): `UserDefaults.bool(forKey:)` restituirebbe `false` se la chiave non è mai stata scritta.
    static func includeInForecast(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: includeInForecastKey) as? Bool ?? true
    }

    /// Giorni del promemoria crediti aperti (§6.7, Q3): 0 = Spento (predefinito); valori non ammessi → 0.
    static func reminderDays(defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: reminderDaysKey)
        return SplitReminderPlanner.isValidReminderDays(value) ? value : 0
    }
}

/// Adattatore puro dai modelli SwiftData (`Transaction`, `Split`, `SplitPayment`) alle istantanee
/// immutabili consumate da `SplitMath` e `SplitIndex` (progetto S-80 §3.1, §4, §8).
enum SplitSnapshotAdapter {
    static func snapshot(of transaction: Transaction) -> SplitTxSnapshot {
        // `transaction.type` conserva `TransactionType.rawValue` ("Uscita" | "Entrata").
        SplitTxSnapshot(
            id: transaction.id,
            amount: transaction.amount,
            type: transaction.type,
            date: transaction.date,
            isDone: transaction.isDone,
            isTransfer: transaction.isTransfer,
            templateId: transaction.templateId,
            recurringFrequency: transaction.recurringFrequency,
            accountId: transaction.account?.id
        )
    }

    static func snapshot(of split: Split) -> SplitSnapshot {
        SplitSnapshot(
            id: split.id,
            expenseTransactionId: split.expenseTransactionId,
            direction: split.direction,
            schemaVersion: split.schemaVersion,
            mode: split.mode,
            includeMe: split.includeMe,
            participantsJSON: split.participantsJSON,
            archivedAt: split.archivedAt,
            ruleId: split.ruleId,
            createdAt: split.createdAt
        )
    }

    static func snapshot(of payment: SplitPayment) -> SplitPaymentSnapshot {
        SplitPaymentSnapshot(
            id: payment.id,
            splitId: payment.splitId,
            participantId: payment.participantId,
            kind: payment.kind,
            amount: payment.amount,
            transactionId: payment.transactionId,
            date: payment.date,
            createdAt: payment.createdAt
        )
    }

    static func buildIndex(
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String = "EUR"
    ) -> SplitIndex {
        guard !splits.isEmpty else { return .empty }
        let relevantTxIds = referencedTransactionIds(splits: splits, payments: payments)
        let relevantTransactions = transactions.filter { relevantTxIds.contains($0.id) }
        return SplitIndex.build(
            splits: splits.map(snapshot(of:)),
            payments: payments.map(snapshot(of:)),
            transactions: relevantTransactions.map(snapshot(of:)),
            currencyCode: currencyCode
        )
    }

    /// Insieme degli ID movimento effettivamente consultati da `SplitIndex.build` (spese divise e rimborsi).
    fileprivate static func referencedTransactionIds(
        splits: [Split],
        payments: [SplitPayment]
    ) -> Set<UUID> {
        var ids: Set<UUID> = []
        ids.reserveCapacity(splits.count + payments.count)
        for split in splits {
            ids.insert(split.expenseTransactionId)
        }
        for payment in payments {
            if let txId = payment.transactionId {
                ids.insert(txId)
            }
        }
        return ids
    }
}

/// Comodità sui consumatori SwiftData senza introdurre dipendenze da SwiftData in `MoneyTracker/Splits/`.
extension SplitIndex {
    func statsAmount(of transaction: Transaction) -> Decimal {
        statsAmount(transactionId: transaction.id, originalAmount: transaction.amount)
    }

    func isSplitExpense(_ transaction: Transaction) -> Bool {
        isSplitExpense(transaction.id)
    }

    func isReimbursement(_ transaction: Transaction) -> Bool {
        isReimbursement(transaction.id)
    }

    func canMarkForReimbursement(_ transaction: Transaction) -> Bool {
        canMarkForReimbursement(SplitSnapshotAdapter.snapshot(of: transaction))
    }
}

/// Cache a impronta per `SplitIndex` (progetto S-80 caso 52, come `ProjectionCache` / `MonthlyPlannedBalance.Cache`).
/// Non è `@Observable`: tiene una scatola interna per evitare di ricostruire l'indice a ogni render SwiftUI
/// non legato a cambi di dati (es. cambio mese, oscura importi, apertura fogli). Con zero split torna `.empty` in O(1).
final class SplitIndexCache {
    private var fingerprint: Int?
    private var cached: SplitIndex = .empty
    private(set) var buildCount: Int = 0

    func index(
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String = "EUR"
    ) -> SplitIndex {
        guard !splits.isEmpty else {
            if fingerprint != nil {
                fingerprint = nil
                cached = .empty
            }
            return .empty
        }

        let relevantIds = SplitSnapshotAdapter.referencedTransactionIds(splits: splits, payments: payments)
        let fp = Self.fingerprint(
            splits: splits,
            payments: payments,
            transactions: transactions,
            relevantTxIds: relevantIds,
            currencyCode: currencyCode
        )
        if fingerprint == fp { return cached }

        let relevantTransactions = transactions.filter { relevantIds.contains($0.id) }
        let rebuilt = SplitIndex.build(
            splits: splits.map(SplitSnapshotAdapter.snapshot(of:)),
            payments: payments.map(SplitSnapshotAdapter.snapshot(of:)),
            transactions: relevantTransactions.map(SplitSnapshotAdapter.snapshot(of:)),
            currencyCode: currencyCode
        )
        fingerprint = fp
        cached = rebuilt
        buildCount += 1
        return rebuilt
    }

    private static func fingerprint(
        splits: [Split],
        payments: [SplitPayment],
        transactions: [Transaction],
        relevantTxIds: Set<UUID>,
        currencyCode: String
    ) -> Int {
        var hasher = Hasher()
        hasher.combine(currencyCode)
        hasher.combine(splits.count)
        for s in splits {
            hasher.combine(s.id)
            hasher.combine(s.expenseTransactionId)
            hasher.combine(s.direction)
            hasher.combine(s.schemaVersion)
            hasher.combine(s.mode)
            hasher.combine(s.includeMe)
            hasher.combine(s.participantsJSON)
            hasher.combine(s.archivedAt)
            hasher.combine(s.ruleId)
            hasher.combine(s.createdAt)
        }
        hasher.combine(payments.count)
        for p in payments {
            hasher.combine(p.id)
            hasher.combine(p.splitId)
            hasher.combine(p.participantId)
            hasher.combine(p.kind)
            hasher.combine(p.amount)
            hasher.combine(p.transactionId)
            hasher.combine(p.date)
            hasher.combine(p.createdAt)
        }
        var relevantCount = 0
        for t in transactions where relevantTxIds.contains(t.id) {
            relevantCount += 1
            hasher.combine(t.id)
            hasher.combine(t.amount)
            hasher.combine(t.type)
            hasher.combine(t.date)
            hasher.combine(t.isDone)
            hasher.combine(t.isTransfer)
            hasher.combine(t.templateId)
            hasher.combine(t.recurringFrequency)
            hasher.combine(t.account?.id)
        }
        hasher.combine(relevantCount)
        return hasher.finalize()
    }
}
