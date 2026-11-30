import Foundation

/// Spese divise negli export JSON/CSV (progetto S-80 §8 «Export», caso 46).
/// Solo aggiunte: senza spese divise l'output JSON e CSV resta identico byte per byte a prima.
/// Formato condiviso con Android (`data/JsonExport.kt`, `domain/Exports.kt`): ID maiuscoli, date ISO 8601
/// al secondo, importi come numeri JSON esatti (`Decimal`), campi nil omessi.
enum SplitExport {

    // MARK: - JSON (chiavi `splits` e `splitPayments`, presenti solo se non vuote)

    struct ParticipantRecord: Codable, Equatable, Sendable {
        let id: String
        let name: String
        let owed: Decimal?
        let settledAt: Date?
        let order: Int
    }

    struct SplitRecord: Codable, Equatable, Sendable {
        let id: String
        let expenseTransactionId: String
        let direction: String
        let schemaVersion: Int
        let mode: String
        let includeMe: Bool
        /// Partecipanti leggibili; nil solo se il JSON salvato è rotto (split «Da sistemare»).
        let participants: [ParticipantRecord]?
        /// Copia esatta del JSON salvato, presente SOLO quando non è leggibile: nessun dato perso nell'export.
        let participantsJSON: String?
        let archivedAt: Date?
        let ruleId: String?
        let createdAt: Date
    }

    struct PaymentRecord: Codable, Equatable, Sendable {
        let id: String
        let splitId: String
        let participantId: String?
        let kind: String
        let amount: Decimal
        let transactionId: String?
        let date: Date
        let createdAt: Date
    }

    /// Ordine stabile `(createdAt, id)` come `SplitIndex`; `nil` se non ci sono split (chiave omessa).
    nonisolated static func splitRecords(_ splits: [SplitSnapshot]) -> [SplitRecord]? {
        guard !splits.isEmpty else { return nil }
        return splits
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            .map { split in
                let decoded = SplitParticipantCodec.decode(split.participantsJSON)
                return SplitRecord(
                    id: split.id.uuidString,
                    expenseTransactionId: split.expenseTransactionId.uuidString,
                    direction: split.direction,
                    schemaVersion: split.schemaVersion,
                    mode: split.mode,
                    includeMe: split.includeMe,
                    participants: decoded?
                        .sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
                        .map {
                            ParticipantRecord(id: $0.id.uuidString, name: $0.name, owed: $0.owed,
                                              settledAt: $0.settledAt, order: $0.order)
                        },
                    participantsJSON: decoded == nil ? split.participantsJSON : nil,
                    archivedAt: split.archivedAt,
                    ruleId: split.ruleId?.uuidString,
                    createdAt: split.createdAt
                )
            }
    }

    /// Ordine stabile `(date, createdAt, id)` come `SplitMath`; `nil` se non ci sono incassi (chiave omessa).
    nonisolated static func paymentRecords(_ payments: [SplitPaymentSnapshot]) -> [PaymentRecord]? {
        guard !payments.isEmpty else { return nil }
        return payments
            .sorted { ($0.date, $0.createdAt, $0.id.uuidString) < ($1.date, $1.createdAt, $1.id.uuidString) }
            .map {
                PaymentRecord(
                    id: $0.id.uuidString,
                    splitId: $0.splitId.uuidString,
                    participantId: $0.participantId?.uuidString,
                    kind: $0.kind,
                    amount: $0.amount,
                    transactionId: $0.transactionId?.uuidString,
                    date: $0.date,
                    createdAt: $0.createdAt
                )
            }
    }

    // MARK: - CSV (colonne in coda, presenti solo se esiste almeno uno split)

    struct CSVLabels: Sendable {
        let roleHeader: String
        let shareHeader: String
        let splitExpense: String
        let reimbursement: String

        static var localized: CSVLabels {
            CSVLabels(
                roleHeader: NSLocalizedString("csv.split_role", comment: "CSV column: split role"),
                shareHeader: NSLocalizedString("csv.personal_share", comment: "CSV column: personal share"),
                splitExpense: NSLocalizedString("csv.split_role.expense", comment: "CSV value: split expense"),
                reimbursement: NSLocalizedString("csv.split_role.reimbursement", comment: "CSV value: reimbursement")
            )
        }
    }

    /// Le colonne in più si aggiungono solo se l'utente ha almeno uno split (output invariato per gli altri).
    static func hasCSVColumns(_ index: SplitIndex) -> Bool {
        !index.resultsBySplitId.isEmpty
    }

    static func csvHeaders(_ labels: CSVLabels) -> [String] {
        [labels.roleHeader, labels.shareHeader]
    }

    /// `[ruolo, quota personale]` di un movimento, non ancora con escape CSV:
    /// spesa divisa valida → `S`; rimborso valido → eccedenza (quanto conta come entrata); altro → vuoto.
    static func csvValues(transactionId: UUID, index: SplitIndex, labels: CSVLabels) -> [String] {
        if let result = index.splitResult(forExpenseId: transactionId), result.isValid {
            return [labels.splitExpense, result.countedExpense.fixedFractionString]
        }
        if let outcome = index.reimbursementOutcome(for: transactionId) {
            return [labels.reimbursement, outcome.excess.fixedFractionString]
        }
        return ["", ""]
    }

    // MARK: - PDF («Crediti da recuperare» del mese)

    /// Somma dei crediti aperti (`C`) degli split validi le cui spese fatte sono tra `expenseIds` (mese del report).
    static func openCredit(expenseIds: [UUID], index: SplitIndex) -> Decimal {
        var total = Decimal.zero
        for id in Set(expenseIds) {
            guard let result = index.splitResult(forExpenseId: id),
                  result.isValid, result.status == .open, result.openCredit > 0 else { continue }
            total += result.openCredit
        }
        return total
    }
}
