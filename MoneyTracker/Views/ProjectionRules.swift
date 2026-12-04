import Foundation

/// Regola condivisa di inclusione dei movimenti nella previsione mensile (S-41 / S-73c).
enum ProjectionRules {
    /// I fatti concorrono al saldo già registrato. I giroconti pianificati restano fuori dalla previsione.
    /// Gli altri movimenti singoli pianificati pesano solo nel mese della loro data (S-41 / S-73c).
    static func countsInProjection(
        _ transaction: Transaction,
        projectionDay: Date,
        calendar: Calendar = .current
    ) -> Bool {
        if transaction.isDone { return true }
        if transaction.isTransfer { return false }
        let isSingleOneOff = transaction.templateId.isEmpty && transaction.recurringFrequency.isEmpty
        guard isSingleOneOff else { return true }
        return calendar.isDate(transaction.date, equalTo: projectionDay, toGranularity: .month)
    }
}
