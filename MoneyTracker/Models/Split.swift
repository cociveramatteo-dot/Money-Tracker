import Foundation
import SwiftData

/// Partecipante di una spesa divisa (gli altri, mai l'utente; progetto S-80 §3.1).
/// Codificato in `Split.participantsJSON` esclusivamente tramite `SplitParticipantCodec.encode`.
nonisolated struct SplitParticipant: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String                    // "" = senza nome → «Persona N» calcolato a video
    var owed: Decimal?                  // solo in mode "custom"; nil in "equal"
    var settledAt: Date?                // «saldato a mano»: il residuo è perdonato
    var order: Int                      // posizione nella lista (resto centesimi, Persona N)

    init(
        id: UUID = UUID(),
        name: String = "",
        owed: Decimal? = nil,
        settledAt: Date? = nil,
        order: Int
    ) {
        self.id = id
        self.name = name
        self.owed = owed
        self.settledAt = settledAt
        self.order = order
    }

    var snapshot: SplitParticipantSnapshot {
        SplitParticipantSnapshot(
            id: id,
            name: name,
            owed: owed,
            settledAt: settledAt,
            order: order
        )
    }

    init(snapshot: SplitParticipantSnapshot) {
        self.id = snapshot.id
        self.name = snapshot.name
        self.owed = snapshot.owed
        self.settledAt = snapshot.settledAt
        self.order = snapshot.order
    }
}

/// Divisione collegata a una spesa tramite `expenseTransactionId` (nessuna `@Relationship`, §3.1 / A1).
@Model
final class Split {
    var id: UUID
    var expenseTransactionId: UUID      // la spesa pagata dall'utente (Transaction.id)
    var direction: String               // "credit" (v1). Riservato: "debt"
    var schemaVersion: Int              // 1
    var mode: String                    // "equal" | "custom"
    var includeMe: Bool                 // l'utente è una delle parti (default true)
    var participantsJSON: String        // [SplitParticipant] scritto SOLO con SplitParticipantCodec.encode
    var archivedAt: Date?               // non nil = archiviato ("mi arrendo")
    var ruleId: UUID?                   // riservato v2 (ricorrente+diviso), sempre nil in v1
    var createdAt: Date                 // usato per lo spareggio deterministico (caso 51)

    init(
        id: UUID = UUID(),
        expenseTransactionId: UUID,
        direction: String = SplitLimits.creditDirection,
        schemaVersion: Int = SplitLimits.supportedSchemaVersion,
        mode: String = SplitLimits.modeEqual,
        includeMe: Bool = true,
        participants: [SplitParticipant],
        archivedAt: Date? = nil,
        ruleId: UUID? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.expenseTransactionId = expenseTransactionId
        self.direction = direction
        self.schemaVersion = schemaVersion
        self.mode = mode
        self.includeMe = includeMe
        self.participantsJSON = SplitParticipantCodec.encode(participants.map(\.snapshot))
        self.archivedAt = archivedAt
        self.ruleId = ruleId
        self.createdAt = createdAt
    }

    /// Inizializzatore con JSON già serializzato (solo idratazione sync/import o test di tolleranza).
    /// Il codice applicativo deve usare `init(..., participants:)` e `setParticipants(_:)`.
    init(
        id: UUID = UUID(),
        expenseTransactionId: UUID,
        direction: String = SplitLimits.creditDirection,
        schemaVersion: Int = SplitLimits.supportedSchemaVersion,
        mode: String = SplitLimits.modeEqual,
        includeMe: Bool = true,
        rawParticipantsJSON: String,
        archivedAt: Date? = nil,
        ruleId: UUID? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.expenseTransactionId = expenseTransactionId
        self.direction = direction
        self.schemaVersion = schemaVersion
        self.mode = mode
        self.includeMe = includeMe
        self.participantsJSON = rawParticipantsJSON
        self.archivedAt = archivedAt
        self.ruleId = ruleId
        self.createdAt = createdAt
    }

    var decodedParticipants: [SplitParticipant]? {
        SplitParticipantCodec.decode(participantsJSON)?.map(SplitParticipant.init(snapshot:))
    }

    func setParticipants(_ participants: [SplitParticipant]) {
        participantsJSON = SplitParticipantCodec.encode(participants.map(\.snapshot))
    }
}
