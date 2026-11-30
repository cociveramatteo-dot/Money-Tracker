import Foundation
import SwiftData

extension ModelConfiguration {
    /// Archivio di test solo in memoria con un nome univoco.
    /// Le configurazioni in memoria senza nome condividono lo stesso archivio di default: con le suite
    /// in parallelo un reset in una suite poteva far crashare SwiftData in un'altra. Il nome le isola.
    static func isolatedInMemory(schema: Schema? = nil) -> ModelConfiguration {
        ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true)
    }
}
