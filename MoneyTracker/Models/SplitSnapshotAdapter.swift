import Foundation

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
        SplitIndex.build(
            splits: splits.map(snapshot(of:)),
            payments: payments.map(snapshot(of:)),
            transactions: transactions.map(snapshot(of:)),
            currencyCode: currencyCode
        )
    }
}
