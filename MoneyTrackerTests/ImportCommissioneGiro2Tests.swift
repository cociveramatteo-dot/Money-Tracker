import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Commissione Suprema S-71s, secondo giro: diario non scritto e dettagli dei non validi tradotti.
@Suite("Import — Commissione S-71s giro 2")
@MainActor
struct ImportCommissioneGiro2Tests {
    private struct JournalFailure: Error {}

    private func fixtureFile(_ name: String) throws -> ImportFile {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "Fixtures/import/\(name)")
        return try ImportReader.read(data: Data(contentsOf: url))
    }

    /// Se il diario del nuovo import non si scrive, quello vecchio non deve restare annullabile:
    /// descriverebbe uno stato che non c'è più (prima: l'Annulla disfaceva l'import precedente).
    @Test func failedJournalWriteClearsPreviousJournalAndWarnsNoUndo() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "import-giro2-\(UUID())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = ImportBackupStorage(baseDirectory: directory, diskSpaceProvider: { _ in 500 * 1_048_576 })
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        let defaultsSuite = "import.giro2.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: defaultsSuite))
        defer { defaults.removePersistentDomain(forName: defaultsSuite) }
        let syncService = SyncService(
            remote: InMemoryRemote(), userId: UUID(), defaults: defaults, e2eLaunchArguments: []
        )
        let sync = LiveImportSyncCoordinator(
            syncService: syncService,
            lifecycleCoordinator: AppSyncLifecycleCoordinator()
        )
        let file = try fixtureFile("backup-v2-full.json")
        let now = Date()

        let first = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: sync)
        let firstPlan = try ImportPlanner.plan(
            file: file,
            app: try await first.snapshotApp(userEmail: nil, currencyCode: "EUR"),
            options: ImportOptions(mode: .add)
        )
        let firstResult = try await first.apply(plan: firstPlan, userEmail: nil, currencyCode: "EUR", now: now)
        try #require(firstResult.journal != nil)
        try #require(storage.loadJournal() != nil)

        let failing = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: sync,
            journalWriteHook: { throw JournalFailure() }
        )
        let secondPlan = try ImportPlanner.plan(
            file: try fixtureFile("backup-v2-demo-roundtrip.json"),
            app: try await failing.snapshotApp(userEmail: nil, currencyCode: "EUR"),
            options: ImportOptions(mode: .add, importPossibleDuplicates: true)
        )
        try #require(secondPlan.hasAnyChanges)
        let second = try await failing.apply(
            plan: secondPlan, userEmail: nil, currencyCode: "EUR", now: now.addingTimeInterval(60)
        )

        #expect(second.journal == nil)
        #expect(second.counts.hasAnyChanges)
        #expect(storage.loadJournal() == nil)
        #expect(storage.loadActiveJournalHeader(now: now.addingTimeInterval(61)) == nil)
        #expect(try await failing.inspectUndo(now: now.addingTimeInterval(61)) == nil)
        #expect(ImportFlowModel.noUndoWarning(for: second) != nil)
        #expect(ImportFlowModel.noUndoWarning(for: firstResult) == nil)
    }

    @Test func invalidRowDetailsAreHumanReadable() {
        let entities: [ImportInvalidRow.EntityKind] = [.account, .category, .transaction, .recurringRule, .budget, .goal]
        let reasons: [ImportInvalidRow.Reason] = [
            .invalidId, .duplicateIdInFile, .missingName, .invalidAmount, .invalidDate,
            .invalidType, .invalidAccountType, .invalidFrequency, .invalidMonthOrYear, .invalidFields,
        ]
        for entity in entities {
            for reason in reasons {
                let text = ImportFlowModel.invalidRowText(ImportInvalidRow(entity: entity, index: 2, reason: reason))
                #expect(!text.contains(reason.rawValue), "\(text)")
                #expect(text.contains("#3"), "\(text)")
            }
        }
    }

    /// Le 17 chiavi nuove esistono e sono tradotte in tutte e 7 le lingue.
    @Test func newKeysAreTranslatedInAllLanguages() throws {
        let keys = [
            "Conto", "Categoria", "Movimento", "Ricorrenza", "Budget", "Obiettivo",
            "id non valido", "id ripetuto nel file", "nome mancante", "importo non valido", "data non valida",
            "tipo non valido", "tipo di conto non valido", "frequenza non valida", "mese o anno non validi",
            "campi non validi",
            "Importazione fatta, ma non è stato possibile salvare i dati per annullarla: questa importazione non si può annullare.",
        ]
        let appBundle = Bundle(for: SyncService.self)
        let missing = "__missing__"
        for lang in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let path = try #require(appBundle.path(forResource: lang, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: missing, table: nil)
                #expect(value != missing && !value.isEmpty, "\(lang): \(key)")
                if lang != "it" && key.count > 8 {
                    #expect(value != key, "\(lang) non tradotto: \(key)")
                }
            }
        }
    }
}
