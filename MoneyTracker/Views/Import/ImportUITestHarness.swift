#if DEBUG
import Foundation
import SwiftData

/// Solo DEBUG, per gli UI test di S-71d (§11.2). Con `-ImportUITestHarness` l'import usa un
/// archivio in memoria separato e una sync finta sempre disponibile, così il flusso si prova
/// anche con l'app in modalità demo (dove l'import vero è vietato, caso 22). Il selettore di
/// sistema è sostituito da una scelta tra «Backup demo» (export v2 dei dati demo) e un file rotto.
@MainActor
enum ImportUITestHarness {
    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains("-ImportUITestHarness")
    }

    static let invalidFileData = Data("{ \"formatVersion\": 2, ".utf8)

    private static var container: ModelContainer?
    private static let baseDirectory = FileManager.default.temporaryDirectory
        .appending(path: "import-ui-harness-\(UUID().uuidString)", directoryHint: .isDirectory)

    static func makeApplier() -> ImportApplier? {
        do {
            let target: ModelContainer
            if let container {
                target = container
            } else {
                let schema = Schema(versionedSchema: SchemaV3.self)
                let config = ModelConfiguration("import-ui-harness", schema: schema, isStoredInMemoryOnly: true)
                target = try ModelContainer(for: schema, configurations: config)
                container = target
            }
            return ImportApplier(
                modelContainer: target,
                storage: ImportBackupStorage(baseDirectory: baseDirectory.appending(path: "target")),
                syncCoordinator: HarnessSyncCoordinator()
            )
        } catch {
            return nil
        }
    }

    /// Backup v2 dei dati demo, come se l'utente avesse scelto il file esportato.
    /// `droppingTransactions` toglie i primi N movimenti (per provare «Sostituisci» con eliminazioni).
    static func demoBackupData(from source: ModelContainer, droppingTransactions: Int = 0) async throws -> Data {
        let reader = ImportApplier(
            modelContainer: source,
            storage: ImportBackupStorage(baseDirectory: baseDirectory.appending(path: "source")),
            syncCoordinator: HarnessSyncCoordinator()
        )
        let full = try await reader.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let snapshot = ImportAppSnapshot(
            accounts: full.accounts,
            categories: full.categories,
            transactions: Array(full.transactions.dropFirst(droppingTransactions)),
            recurringRules: full.recurringRules,
            budgets: full.budgets,
            goals: full.goals,
            userEmail: full.userEmail,
            currencyCode: full.currencyCode
        )
        return try BackupExport.encodeData(BackupExport(snapshot: snapshot, exportedAt: Date()))
    }
}

@MainActor
private final class HarnessSyncCoordinator: ImportSyncCoordinating {
    var isSyncInProgress: Bool { false }
    func checkEligibility() throws {}
    func pauseSync() throws {}
    func resumeSync() {}
    func notifyLocalImportApplied(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    ) {}
}
#endif
