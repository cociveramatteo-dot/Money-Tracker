import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-71s4: diario dell'import fuori dal main thread e intestazione leggera.
/// S-71s5: limite dei 50 MB anche senza dimensione del file, messaggio per la codifica non UTF-8.
@Suite("Import: diario leggero e limite file (S-71s4, S-71s5)", .serialized)
@MainActor
struct ImportJournalHeaderTests {

    @MainActor
    private final class StubSyncCoordinator: ImportSyncCoordinating {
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

    private struct Fixture {
        let model: ImportFlowModel
        let applier: ImportApplier
        let storage: ImportBackupStorage
        let directory: URL
        let container: ModelContainer
    }

    private func makeFixture() throws -> Fixture {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "import-journal-header-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: SchemaV3.self)
        let config = ModelConfiguration(schema: schema, url: dir.appending(path: "store.sqlite"))
        let container = try ModelContainer(for: schema, configurations: [config])
        let storage = ImportBackupStorage(
            baseDirectory: dir.appending(path: "import"),
            diskSpaceProvider: { _ in 500 * 1_048_576 }
        )
        let applier = ImportApplier(
            modelContainer: container,
            storage: storage,
            syncCoordinator: StubSyncCoordinator()
        )
        let model = ImportFlowModel(applier: applier, userEmail: { nil }, currencyCode: { "EUR" })
        return Fixture(model: model, applier: applier, storage: storage, directory: dir, container: container)
    }

    private func fixtureData(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/\(name)")
        return try Data(contentsOf: url)
    }

    /// Secondi interi: il diario salva le date in ISO 8601 senza millisecondi.
    private func applyFixture(
        _ fx: Fixture,
        now: Date = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    ) async throws -> ImportJournal {
        let parsed = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        let app = try await fx.applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: parsed, app: app, options: ImportOptions(mode: .add))
        let result = try await fx.applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR", now: now)
        return try #require(result.journal)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(30)
        while !condition() {
            if Date() > deadline { Issue.record("Timeout in attesa dello stato"); return }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: S-71s4

    @Test("Applica scrive accanto al diario un'intestazione con data e modalità")
    func applyWritesHeader() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let journal = try await applyFixture(fx)

        #expect(FileManager.default.fileExists(atPath: fx.storage.journalURL.path))
        #expect(FileManager.default.fileExists(atPath: fx.storage.journalHeaderURL.path))
        let header = try #require(await fx.applier.activeJournalHeader())
        #expect(header == ImportJournalHeader(journal))
        #expect(header.mode == .add)
        let headerSize = try #require(
            try FileManager.default.attributesOfItem(atPath: fx.storage.journalHeaderURL.path)[.size] as? Int
        )
        #expect(headerSize < 1_024)
    }

    @Test("La riga «Annulla» legge solo l'intestazione, non il diario completo")
    func headerDoesNotDecodeFullJournal() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let journal = try await applyFixture(fx)

        // Il diario completo diventa illeggibile: se la riga lo decodificasse, sparirebbe.
        try Data("{rotto".utf8).write(to: fx.storage.journalURL)
        let header = try #require(await fx.applier.activeJournalHeader())
        #expect(header.appliedAt == ImportJournalHeader(journal).appliedAt)
        // L'Annulla vero legge invece il diario completo e lo trova rotto.
        await #expect(throws: ImportApplyError.noUndoAvailable) {
            try await fx.applier.undoLastImport()
        }
    }

    @Test("Diario scritto prima di S-71s4 (senza intestazione): riga visibile e intestazione ricreata")
    func legacyJournalWithoutHeader() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let journal = try await applyFixture(fx)
        try FileManager.default.removeItem(at: fx.storage.journalHeaderURL)

        let header = try #require(await fx.applier.activeJournalHeader())
        #expect(header == ImportJournalHeader(journal))
        #expect(FileManager.default.fileExists(atPath: fx.storage.journalHeaderURL.path))
    }

    @Test("Intestazione rimasta senza diario: nessuna riga e intestazione rimossa")
    func orphanHeaderIsIgnored() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        _ = try await applyFixture(fx)
        try FileManager.default.removeItem(at: fx.storage.journalURL)

        #expect(await fx.applier.activeJournalHeader() == nil)
        #expect(!FileManager.default.fileExists(atPath: fx.storage.journalHeaderURL.path))
    }

    @Test("Scadenza dei 7 giorni uguale: dopo 7 giorni diario e intestazione spariscono")
    func headerExpiresAfterSevenDays() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let t0 = Date(timeIntervalSince1970: 1_793_000_000)
        _ = try await applyFixture(fx, now: t0)

        #expect(await fx.applier.activeJournalHeader(now: t0.addingTimeInterval(6 * 86_400)) != nil)
        #expect(await fx.applier.activeJournalHeader(now: t0.addingTimeInterval(7 * 86_400 + 1)) == nil)
        #expect(!FileManager.default.fileExists(atPath: fx.storage.journalURL.path))
        #expect(!FileManager.default.fileExists(atPath: fx.storage.journalHeaderURL.path))
    }

    @Test("refresh() non legge il diario sul main thread: la riga arriva dopo, in background")
    func refreshLoadsJournalAsynchronously() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        let journal = try await applyFixture(fx)

        fx.model.refresh()
        // Subito dopo refresh() la disponibilità è aggiornata ma il diario non è ancora stato letto.
        #expect(fx.model.unavailableReason == nil)
        #expect(fx.model.activeJournal == nil)
        try await waitUntil { fx.model.activeJournal != nil }
        #expect(fx.model.activeJournal == ImportJournalHeader(journal))
    }

    @Test("Annulla dal modello: dopo l'annullamento la riga sparisce e l'intestazione è cancellata")
    func undoClearsHeader() async throws {
        let fx = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fx.directory) }
        _ = try await applyFixture(fx)
        await fx.model.reloadJournal()
        #expect(fx.model.activeJournal != nil)

        await fx.model.prepareUndo()
        #expect(fx.model.undoPreview != nil)
        await fx.model.confirmUndo()
        #expect(fx.model.sectionFailure == nil)
        #expect(fx.model.activeJournal == nil)
        #expect(!FileManager.default.fileExists(atPath: fx.storage.journalHeaderURL.path))
    }

    // MARK: S-71s5

    private func tempFile(bytes: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "import-limit-\(UUID().uuidString).json", directoryHint: .notDirectory)
        try Data(repeating: 0x41, count: bytes).write(to: url)
        return url
    }

    @Test("Dimensione sconosciuta: lettura a blocchi interrotta oltre il limite")
    func unknownSizeOverLimitIsRejected() async throws {
        let url = try tempFile(bytes: 10_000)
        defer { try? FileManager.default.removeItem(at: url) }

        do {
            _ = try await ImportFlowModel.readFileData(at: url, maxBytes: 4_096, fileSize: { _ in nil })
            Issue.record("Atteso fileTooLarge")
        } catch let ImportReadError.fileTooLarge(bytes, limit) {
            #expect(limit == 4_096)
            #expect(bytes > 4_096)
        }
    }

    @Test("Dimensione sconosciuta: file entro il limite (anche uguale) letto per intero")
    func unknownSizeWithinLimitIsRead() async throws {
        let url = try tempFile(bytes: 4_096)
        defer { try? FileManager.default.removeItem(at: url) }

        let data = try await ImportFlowModel.readFileData(at: url, maxBytes: 4_096, fileSize: { _ in nil })
        #expect(data.count == 4_096)
        let small = try ImportFlowModel.readLimited(at: url, maxBytes: 4_096, chunkSize: 1_000)
        #expect(small == data)
    }

    @Test("Lettura a blocchi: si ferma al primo blocco che supera il limite")
    func readLimitedStopsEarly() throws {
        let url = try tempFile(bytes: 5_000)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(throws: ImportReadError.fileTooLarge(bytes: 3_000, limit: 2_500)) {
            _ = try ImportFlowModel.readLimited(at: url, maxBytes: 2_500, chunkSize: 1_000)
        }
    }

    @Test("Collaudo S-71s4: file vuoto letto come vuoto, BOM UTF-8 conservato byte per byte")
    func emptyFileAndBOMArePreserved() async throws {
        let empty = try tempFile(bytes: 0)
        defer { try? FileManager.default.removeItem(at: empty) }
        let emptyData = try await ImportFlowModel.readFileData(at: empty, fileSize: { _ in nil })
        #expect(emptyData.isEmpty)

        let bom = Data([0xEF, 0xBB, 0xBF]) + Data("a;b\n".utf8)
        let url = try tempFile(bytes: 0)
        defer { try? FileManager.default.removeItem(at: url) }
        try bom.write(to: url)
        #expect(try ImportFlowModel.readLimited(at: url, maxBytes: 4_096, chunkSize: 2) == bom)
    }

    @Test("Dimensione nota oltre il limite: rifiuto senza leggere")
    func knownSizeOverLimitIsRejected() async throws {
        let url = try tempFile(bytes: 10)
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: ImportReadError.fileTooLarge(bytes: 999_999, limit: 4_096)) {
            _ = try await ImportFlowModel.readFileData(at: url, maxBytes: 4_096, fileSize: { _ in 999_999 })
        }
    }

    @Test("File mancante: errore di accesso, non un crash")
    func missingFileIsUnreadable() async throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "import-missing-\(UUID().uuidString).json", directoryHint: .notDirectory)
        await #expect(throws: ImportFileAccessError.unreadable) {
            _ = try await ImportFlowModel.readFileData(at: url, fileSize: { _ in nil })
        }
    }

    @Test("Codifica non leggibile: il messaggio suggerisce UTF-8")
    func unreadableEncodingSuggestsUTF8() {
        let failure = ImportFailure.from(ImportReadError.unreadableEncoding)
        #expect(failure.code == "IMP-READ-unreadableEncoding")
        #expect(failure.message.contains("UTF-8"))
        #expect(failure.message == NSLocalizedString(
            "File non leggibile: la codifica del testo non è supportata. Salvalo in UTF-8 e riprova. Nulla è cambiato.",
            comment: ""
        ))
    }
}
