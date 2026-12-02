import Foundation

/// Anti-doppioni tra bozze bancarie e movimenti già registrati dall'utente (S-83).
/// Collega le `Transaction` SwiftData al motore puro `BankNotificationEngine.findExistingTransactionMatches`.
@MainActor
enum BankExistingTransactionMatcher {

    /// Giorni di storico dei movimenti da considerare (coincide con la finestra massima del motore + margine).
    static let lookbackDays = 60

    /// Importo in centesimi senza passare da `Double` (arrotondamento bancario non necessario: gli importi hanno 2 decimali).
    static func cents(_ amount: Decimal) -> Int64 {
        var value = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    static func existing(from transaction: Transaction) -> ExistingTxForDedup {
        ExistingTxForDedup(
            id: transaction.id.uuidString,
            name: transaction.name,
            direction: transaction.transactionType == .entrata ? .in : .out,
            amountCents: cents(transaction.amount),
            accountId: transaction.account?.id.uuidString,
            dateEpochSeconds: Int64(transaction.date.timeIntervalSince1970),
            isDone: transaction.isDone,
            isTransfer: transaction.isTransfer
        )
    }

    /// Movimenti che potrebbero essere già la stessa operazione della bozza (max 3, i più vicini).
    /// Nessun risultato se la bozza non è completa, non è in attesa o l'utente ha già risposto «È un altro».
    static func matches(for draft: BankDraftItem, in transactions: [Transaction]) -> [Transaction] {
        guard draft.status == .pending,
              draft.existingMatchDismissed != true,
              draft.direction != .unknown,
              let cents = draft.amountCents, cents > 0 else { return [] }
        let found = BankNotificationEngine.findExistingTransactionMatches(
            direction: draft.direction,
            amountCents: cents,
            eventAtEpochSeconds: draft.eventAtEpochSeconds,
            accountId: draft.suggestedAccountId?.uppercased(),
            cleanedMerchant: draft.cleanedMerchant,
            transactions: transactions.map(existing(from:))
        )
        let ids = found.map(\.id)
        let byId = Dictionary(transactions.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0] }
    }
}
