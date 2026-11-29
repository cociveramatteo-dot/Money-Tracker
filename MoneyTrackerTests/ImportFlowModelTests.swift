import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("ImportFlowModel (S-71d)", .serialized)
@MainActor
struct ImportFlowModelTests {

    @MainActor
    private final class StubSyncCoordinator: ImportSyncCoordinating {
        var eligibilityError: Error?
        var isSyncInProgress: Bool { false }
        func checkEligibility() throws { if let eligibilityError { throw eligibilityError } }
        func pauseSync() throws { try checkEligibility() }
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>,
            deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>,
            hasChanges: Bool
        ) {}
    }

    private struct Fixture {
        let model: ImportFlowModel
        let coordinator: StubSyncCoordinator
        let directory: URL
        let container: ModelContainer
    }

    private func makeFixture() throws -> Fixture {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "import-flow-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: SchemaV3.self)
        let config = ModelConfiguration(schema: schema, url: dir.appending(path: "store.sqlite"))
        let container = try ModelContainer(for: schema, configurations: [config])
        let coordinator = StubSyncCoordinator()
        let applier = ImportApplier(
            modelContainer: container,
            storage: ImportBackupStorage(
                baseDirectory: dir.appending(path: "import"),
                diskSpaceProvider: { _ in 500 * 1_048_576 }
            ),
            syncCoordinator: coordinator
        )
        let model = ImportFlowModel(applier: applier, userEmail: { nil }, currencyCode: { "EUR" })
        return Fixture(model: model, coordinator: coordinator, directory: dir, container: container)
    }

    private func fixtureData(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)")
        return try Data(contentsOf: url)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            if Date() > deadline { Issue.record("Timeout in attesa dello stato"); return }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func loadAndWait(_ model: ImportFlowModel, _ data: Data, name: String = "file.json") async throws {
        model.load(data: data, fileName: name)
        #expect(model.isPreviewPresented)
        try await waitUntil { model.phase != .reading }
    }

    @Test("Backup in app vuota: anteprima, applicazione, banner e diario per Annulla")
    func applyIntoEmptyApp() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let model = fx.model

        try await loadAndWait(model, try fixtureData("backup-v2-full.json"), name: "backup.json")
        #expect(model.phase == .preview)
        #expect(model.isAppEmpty)
        #expect(model.fileName == "backup.json")
        #expect(model.canApply)
        let expected = model.transactionsToImportCount
        #expect(expected > 0)

        await model.apply()
        #expect(model.phase == .idle)
        #expect(!model.isPreviewPresented)
        let banner = try #require(model.bannerResult)
        #expect(banner.counts.created.transactions == expected)
        #expect(banner.journal != nil)
        #expect(model.activeJournal != nil)
        #expect(ImportFlowModel.bannerText(for: banner)
            == String.localizedStringWithFormat(NSLocalizedString("Importati %lld movimenti", comment: ""), expected))
    }

    @Test("Stesso file due volte: tutto già presente, niente da applicare")
    func secondImportIsNoOp() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let data = try fixtureData("backup-v2-full.json")
        try await loadAndWait(fx.model, data)
        await fx.model.apply()

        try await loadAndWait(fx.model, data)
        #expect(fx.model.phase == .preview)
        #expect(!fx.model.isAppEmpty)
        let plan = try #require(fx.model.plan)
        #expect(plan.alreadyPresent.total > 0)
        #expect(!plan.hasAnyChanges)
        #expect(!fx.model.canApply)
    }

    @Test("Cambio modalità ripianifica; CSV non permette Sostituisci")
    func modeChangesAndCSV() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        try await loadAndWait(fx.model, try fixtureData("backup-v2-full.json"))
        await fx.model.apply()

        try await loadAndWait(fx.model, try fixtureData("backup-v2-conflicts-and-duplicates.json"))
        #expect(fx.model.canChooseReplace)
        fx.model.setMode(.replace)
        try await waitUntil { !fx.model.isPlanning }
        #expect(fx.model.plan?.mode == .replace)
        #expect(fx.model.options.mode == .replace)

        try await loadAndWait(fx.model, try fixtureData("csv-it.csv"), name: "movimenti.csv")
        #expect(fx.model.phase == .preview)
        #expect(!fx.model.canChooseReplace)
        fx.model.setMode(.replace)
        #expect(fx.model.options.mode == .add)
        #expect(fx.model.plan?.mode == .add)
    }

    @Test("File rotto: errore umano e codice senza dati personali")
    func malformedFile() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        try await loadAndWait(fx.model, try fixtureData("broken-malformed.json"))
        guard case .failed(let failure) = fx.model.phase else {
            Issue.record("Atteso errore, trovato \(fx.model.phase)")
            return
        }
        #expect(failure.code.hasPrefix("IMP-READ-"))
        #expect(!failure.message.isEmpty)
        fx.model.cancel()
        #expect(fx.model.phase == .idle)
        #expect(!fx.model.isPreviewPresented)
    }

    @Test("Casi 21 e 22: import non disponibile con spiegazione")
    func unavailableReasons() throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        fx.coordinator.eligibilityError = ImportApplyError.demoModeNotAllowed
        fx.model.refresh()
        #expect(fx.model.unavailableReason
            == NSLocalizedString("Importazione non disponibile in modalità demo.", comment: ""))
        fx.coordinator.eligibilityError = ImportApplyError.advancedProtectionLocked
        fx.model.refresh()
        #expect(fx.model.unavailableReason
            == NSLocalizedString("Importazione non disponibile: prima sblocca la Protezione avanzata.", comment: ""))
        fx.coordinator.eligibilityError = nil
        fx.model.refresh()
        #expect(fx.model.unavailableReason == nil)
    }

    @Test("Casi 24 e 27: messaggi dedicati")
    func applyErrorMessages() {
        let timeout = ImportFailure.from(ImportApplyError.syncInProgressTimeout)
        #expect(timeout.message == NSLocalizedString("Sincronizzazione in corso. Riprova tra poco.", comment: ""))
        #expect(timeout.code == "IMP-APPLY-syncInProgressTimeout")
        let disk = ImportFailure.from(ImportApplyError.insufficientDiskSpace)
        #expect(disk.message == NSLocalizedString(
            "Serve spazio per la copia di sicurezza: libera spazio sul telefono e riprova.", comment: ""))
        let transition = ImportFailure.from(ImportApplyError.advancedProtectionTransitionInProgress)
        #expect(transition.code == "IMP-APPLY-advancedProtectionTransitionInProgress")
    }

    @Test("Annulla di un Aggiungi: avviso sui movimenti senza conto, poi diario chiuso")
    func undoAdd() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        try await loadAndWait(fx.model, try fixtureData("backup-v2-full.json"))
        await fx.model.apply()

        await fx.model.prepareUndo()
        let preview = try #require(fx.model.undoPreview)
        #expect(preview.journal.mode == .add)
        let message = ImportFlowModel.undoConfirmationMessage(for: preview)
        #expect(message.contains(NSLocalizedString(
            "I movimenti creati dopo su un conto importato resteranno senza conto.", comment: "")))

        await fx.model.confirmUndo()
        #expect(fx.model.phase == .idle)
        #expect(fx.model.sectionFailure == nil)
        #expect(fx.model.sectionMessage == NSLocalizedString("Importazione annullata.", comment: ""))
        #expect(fx.model.activeJournal == nil)
        #expect(fx.model.bannerResult == nil)
        let remaining = try fx.container.mainContext.fetchCount(FetchDescriptor<Transaction>())
        #expect(remaining == 0)
    }

    @Test("Annulla di un Sostituisci: avviso su ciò che si perde e copia di sicurezza")
    func undoReplaceMessage() throws {
        let journal = ImportJournal(
            version: 1, id: UUID(), mode: .replace, appliedAt: Date(),
            expiresAt: Date().addingTimeInterval(3600), backupFileName: "b.json",
            counts: .zero, createdAccountIds: [], createdCategoryIds: [], createdTransactionIds: [],
            createdRecurringRuleIds: [], createdBudgetIds: [], createdGoalIds: [],
            previousAccounts: [], previousCategories: [], previousTransactions: [],
            previousRecurringRules: [], previousBudgets: [], previousGoals: [], importedTransactions: []
        )
        let message = ImportFlowModel.undoConfirmationMessage(
            for: ImportUndoPreview(journal: journal, modifiedImportedTransactionsCount: 0)
        )
        #expect(message.contains(NSLocalizedString(
            "Tutto ciò che hai creato o modificato dopo l'importazione andrà perso. Prima facciamo una copia di sicurezza automatica.",
            comment: "")))
    }

    @Test("Email dell'altro account mascherata")
    func maskedEmail() {
        #expect(ImportFlowModel.maskedEmail("mario.rossi@example.com") == "m…@…")
        #expect(ImportFlowModel.maskedEmail("") == "…")
    }
}
