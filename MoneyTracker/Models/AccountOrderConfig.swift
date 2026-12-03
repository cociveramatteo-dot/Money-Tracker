import Foundation
import SwiftData

/// R-14 (SchemaV5): Configurazione persistente dell'ordinamento dei conti (Home, Conti, Archiviati).
/// Modello additivo e opzionale per il sync (i vecchi client non vengono influenzati).
@Model
final class AccountOrderConfig {
    var id: UUID
    var key: String
    var payloadJson: String
    var updatedAt: Date

    init(key: String, payloadJson: String, updatedAt: Date = Date()) {
        self.id = UUID()
        self.key = key
        self.payloadJson = payloadJson
        self.updatedAt = updatedAt
    }
}
