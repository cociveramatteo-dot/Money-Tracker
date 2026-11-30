import Foundation
import SwiftData

/// Singolo incasso ("money") o compensazione senza denaro ("offset") collegato a uno `Split` per `splitId` (§3.1 / A2).
/// Nessuna `@Relationship`: collegamento per UUID per compatibilità sync/E2E.
@Model
final class SplitPayment {
    var id: UUID
    var splitId: UUID
    var participantId: UUID?            // nil = «altri incassi» (§4.3, caso 33)
    var kind: String                    // "money" | "offset"
    var amount: Decimal                 // verità per "offset"; copia informativa per "money" (A3)
    var transactionId: UUID?            // obbligatorio per "money", nil per "offset"
    var date: Date
    var createdAt: Date                 // usato per lo spareggio deterministico (date, createdAt, id)

    init(
        id: UUID = UUID(),
        splitId: UUID,
        participantId: UUID? = nil,
        kind: String = SplitLimits.paymentKindMoney,
        amount: Decimal,
        transactionId: UUID? = nil,
        date: Date = Date(),
        createdAt: Date = Date()
    ) {
        self.id = id
        self.splitId = splitId
        self.participantId = participantId
        self.kind = kind
        self.amount = amount
        self.transactionId = transactionId
        self.date = date
        self.createdAt = createdAt
    }
}
