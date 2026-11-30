import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// Collaudo S-71s4 (prova ai limiti): casi sfuggiti alle commissioni precedenti.
@Suite("Import collaudo S-71s4")
@MainActor
struct ImportCollaudoS71s4Tests {
    private struct SaveFailure: Error {}

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Bool?
        func set(_ newValue: Bool) { lock.withLock { value = newValue } }
        func get() -> Bool? { lock.withLock { value } }
    }

    @MainActor
    private struct Scenario {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "import-collaudo-s71s4-\(UUID())", directoryHint: .isDirectory)
        let defaultsSuite = "import.collaudo.s71s4.\(UUID())"
        let defaults: UserDefaults
        let container: ModelContainer
        let coordinator: LiveImportSyncCoordinator
        let storage: ImportBackupStorage

        init() throws {
            defaults = try #require(UserDefaults(suiteName: defaultsSuite))
            let schema = Schema(versionedSchema: SchemaV3.self)
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            container = try ModelContainer(for: schema, configurations: [configuration])
            let syncService = SyncService(
                remote: InMemoryRemote(), userId: UUID(), defaults: defaults, e2eLaunchArguments: []
            )
            coordinator = LiveImportSyncCoordinator(
                syncService: syncService,
                lifecycleCoordinator: AppSyncLifecycleCoordinator()
            )
            storage = ImportBackupStorage(baseDirectory: directory, diskSpaceProvider: { _ in 500 * 1_048_576 })
        }

        func applier(beforeSaveHook: (@Sendable () throws -> Void)? = nil) -> ImportApplier {
            ImportApplier(
                modelContainer: container,
                storage: storage,
                syncCoordinator: coordinator,
                beforeSaveHook: beforeSaveHook
            )
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: defaultsSuite)
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private static let header = "Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n"

    private static func csv(_ rows: String) throws -> ImportFile {
        try ImportReader.read(data: Data((header + rows).utf8), timeZone: TimeZone(identifier: "Europe/Rome")!)
    }

    private static func dec(_ raw: String) throws -> Decimal {
        try #require(Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")))
    }

    // MARK: Date CSV nei giorni senza mezzanotte (cambio d'ora)

    @Test func csvDateOnDaylightSavingGapIsAccepted() throws {
        var calendar = Calendar(identifier: .gregorian)
        for (zone, raw) in [
            ("America/Sao_Paulo", "04/11/2018"),
            ("America/Santiago", "03/09/2023"),
            ("America/Havana", "12/03/2023"),
            ("Asia/Beirut", "26/03/2023")
        ] {
            let tz = try #require(TimeZone(identifier: zone))
            calendar.timeZone = tz
            let date = try #require(ImportReader.parseCSVDate(raw, calendar: calendar), "\(zone) \(raw)")
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            let expected = raw.split(separator: "/").map { Int($0)! }
            #expect(parts.day == expected[0] && parts.month == expected[1] && parts.year == expected[2], "\(zone)")

            let file = try ImportReader.read(
                data: Data((Self.header + "\(raw),Caffè,1.20,Uscita,Altro,Conto,Sì,\n").utf8),
                timeZone: tz
            )
            #expect(file.invalidRows.isEmpty, "\(zone)")
            #expect(file.transactions.count == 1, "\(zone)")
        }
    }

    @Test func csvDateKeepsMidnightAndRejectsImpossibleOrNonASCIIDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Rome"))
        let date = try #require(ImportReader.parseCSVDate("02/01/2026", calendar: calendar))
        #expect(date == calendar.date(from: DateComponents(year: 2026, month: 1, day: 2)))
        #expect(ImportReader.parseCSVDate("2/1/2026", calendar: calendar) == date)
        for bad in ["31/02/2026", "29/02/2025", "00/01/2026", "01/13/2026", "01/01/20260", "01-01-2026",
                    "٠٢/٠١/٢٠٢٦", "02/01/2026 ", "", "02//2026", "+2/01/2026"] {
            #expect(ImportReader.parseCSVDate(bad, calendar: calendar) == nil, "\(bad)")
        }
        #expect(ImportReader.parseCSVDate("29/02/2024", calendar: calendar) != nil)
    }

    // MARK: Export CSV leggibile con qualunque calendario e cifre

    @Test func csvExportFormattersAreLocaleIndependent() throws {
        let formatter = FormatterCache.csvDate
        #expect(formatter.calendar.identifier == .gregorian)
        #expect(formatter.locale.identifier == "en_US_POSIX")
        #expect((try Self.dec("1234.5")).fixedFractionString == "1234.50")
        #expect((try Self.dec("2.345")).fixedFractionString == "2.35")
        #expect((try Self.dec("2.355")).fixedFractionString == "2.36")
        #expect((try Self.dec("0.005")).fixedFractionString == "0.01")
    }

    // MARK: Importi oltre i centesimi

    @Test func amountsAreRoundedToCentsAndReimportIsIdempotent() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let json = """
        {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
         "accounts":[{"id":"11111111-1111-4111-8111-111111111111","name":"Conto","type":"Conto Bancario","initialBalance":100.005}],
         "transactions":[{"id":"22222222-2222-4222-8222-222222222222","name":"Caffè","amount":10.999,"type":"Uscita",
           "date":"2026-01-02T10:00:00Z","accountId":"11111111-1111-4111-8111-111111111111"},
           {"id":"33333333-3333-4333-8333-333333333333","name":"Troppo piccolo","amount":0.004,"type":"Uscita",
           "date":"2026-01-02T10:00:00Z"}],
         "goals":[{"id":"44444444-4444-4444-8444-444444444444","name":"Bici","targetAmount":"300.125","currentAmount":0.555}]}
        """
        let file = try ImportReader.read(data: Data(json.utf8))
        // Il lettore conserva la precisione; solo l'importo che arrotonda a 0,00 è scartato.
        #expect(file.transactions.map(\.amount) == [try Self.dec("10.999")])
        #expect(file.invalidRows.map(\.reason) == [.invalidAmount])

        let applier = scenario.applier()
        let empty = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: file, app: empty, options: ImportOptions(mode: .add))
        #expect(plan.transactionsToCreate.map(\.amount) == [try Self.dec("11.00")])
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")

        let after = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(after.transactions.map(\.amount) == [try Self.dec("11")])
        #expect(after.accounts.first?.initialBalance == (try Self.dec("100.01")))
        #expect(after.goals.first?.targetAmount == (try Self.dec("300.13")))
        #expect(after.goals.first?.currentAmount == (try Self.dec("0.56")))

        // Reimportare lo stesso file non deve vedere conflitti né aggiornamenti (prima: 10.999 ≠ 11.00 ogni volta).
        for mode in [ImportMode.add, .replace] {
            let again = try ImportPlanner.plan(file: file, app: after, options: ImportOptions(mode: mode))
            #expect(!again.hasAnyChanges, "\(mode)")
            #expect(again.conflictsKeptApp.transactions == 0, "\(mode)")
        }
    }

    @Test func csvAmountThatRoundsToZeroIsInvalid() throws {
        let file = try Self.csv("02/01/2026,Briciola,\"0,004\",Uscita,Altro,Conto,Sì,\n02/01/2026,Centesimo,\"0,005\",Uscita,Altro,Conto,Sì,\n")
        #expect(file.transactions.map(\.name) == ["Centesimo"])
        #expect(file.invalidRows.map(\.reason) == [.invalidAmount])
    }

    // MARK: Diario precedente durante il salvataggio (interruzione a metà)

    private static let jsonA = """
    {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
     "transactions":[{"id":"AAAAAAAA-1111-4111-8111-111111111111","name":"Primo","amount":5,"type":"Uscita","date":"2026-01-02T10:00:00Z"}]}
    """
    private static let jsonB = """
    {"formatVersion":2,"exportedAt":"2026-01-01T00:00:00Z",
     "transactions":[{"id":"BBBBBBBB-1111-4111-8111-111111111111","name":"Secondo","amount":7,"type":"Uscita","date":"2026-01-03T10:00:00Z"}]}
    """

    private func importReplace(_ json: String, with applier: ImportApplier) async throws -> ImportApplyResult {
        let file = try ImportReader.read(data: Data(json.utf8))
        let app = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: file, app: app, options: ImportOptions(mode: .replace))
        return try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
    }

    @Test func replaceTwiceWithFileWithoutAccountsKeepsTheFallbackAccount() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let applier = scenario.applier()
        _ = try await importReplace(Self.jsonA, with: applier)
        let afterFirst = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(afterFirst.accounts.map(\.id) == [ImportPlanner.fallbackAccountId])

        let file = try ImportReader.read(data: Data(Self.jsonB.utf8))
        let plan = try ImportPlanner.plan(file: file, app: afterFirst, options: ImportOptions(mode: .replace))
        // Prima: il conto di ripiego era sia «da creare» sia «da eliminare» nello stesso piano.
        #expect(plan.accountsToDelete.isEmpty)
        #expect(plan.accountsToCreate.isEmpty)
        #expect(plan.transactionsToCreate.first?.accountId == ImportPlanner.fallbackAccountId)
        _ = try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")

        let after = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(after.accounts.map(\.id) == [ImportPlanner.fallbackAccountId])
        #expect(after.transactions.map(\.name) == ["Secondo"])
        #expect(after.transactions.first?.accountId == ImportPlanner.fallbackAccountId)
    }

    @Test func failedReplaceWithDeletesAndLinksLeavesDataUntouched() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let context = scenario.container.mainContext
        let account = Account(name: "Vecchio", type: .conto, initialBalance: 50, colorHex: "123456")
        context.insert(account)
        context.insert(Transaction(name: "Da eliminare", amount: 3, type: .uscita, account: account))
        try context.save()
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "Fixtures/import/backup-v2-full.json")
        let file = try ImportReader.read(data: Data(contentsOf: fixture))
        let failing = scenario.applier(beforeSaveHook: { throw SaveFailure() })
        let before = try await failing.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try ImportPlanner.plan(file: file, app: before, options: ImportOptions(mode: .replace))
        try #require(!plan.accountsToDelete.isEmpty && !plan.transactionsToDelete.isEmpty && !plan.transactionsToCreate.isEmpty)

        await #expect(throws: ImportApplyError.persistenceFailed) {
            _ = try await failing.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        let after = try await failing.snapshotApp(userEmail: nil, currencyCode: "EUR")
        #expect(after.accounts.map(\.name) == ["Vecchio"])
        #expect(after.transactions.map(\.name) == ["Da eliminare"])
        #expect(after.transactions.first?.accountId == account.id)
        #expect(scenario.storage.listBackupFileNames().isEmpty)
    }

    @Test func previousJournalIsNotOnDiskWhileTheNewImportIsSaved() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let first = try await importReplace(Self.jsonA, with: scenario.applier())
        let firstJournalId = try #require(first.journal?.id)

        let storage = scenario.storage
        let journalVisibleDuringSave = Flag()
        let applier = scenario.applier(beforeSaveHook: {
            // Un crash qui (o tra il salvataggio e il nuovo diario) non deve lasciare il diario del primo import:
            // annullarlo ripristinerebbe la copia di prima del primo import, cancellando il secondo.
            journalVisibleDuringSave.set(FileManager.default.fileExists(atPath: storage.journalURL.path))
        })
        let second = try await importReplace(Self.jsonB, with: applier)

        #expect(journalVisibleDuringSave.get() == false)
        #expect(!FileManager.default.fileExists(atPath: storage.parkedJournalURL.path))
        let saved = try #require(storage.loadJournal())
        #expect(saved.id == second.journal?.id)
        #expect(saved.id != firstJournalId)
    }

    @Test func failedSaveRestoresThePreviousJournal() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        let first = try await importReplace(Self.jsonA, with: scenario.applier())
        let firstJournalId = try #require(first.journal?.id)

        let failing = scenario.applier(beforeSaveHook: { throw SaveFailure() })
        await #expect(throws: ImportApplyError.persistenceFailed) {
            _ = try await importReplace(Self.jsonB, with: failing)
        }

        #expect(scenario.storage.loadJournal()?.id == firstJournalId)
        #expect(!FileManager.default.fileExists(atPath: scenario.storage.parkedJournalURL.path))
        let header = await scenario.applier().activeJournalHeader()
        #expect(header?.mode == .replace)
    }

    @Test func parkedJournalLeftByACrashIsNeverOfferedForUndo() async throws {
        let scenario = try Scenario()
        defer { scenario.cleanUp() }
        _ = try await importReplace(Self.jsonA, with: scenario.applier())
        // Simula la chiusura dell'app dopo `parkJournal()` e il salvataggio, prima del nuovo diario.
        scenario.storage.parkJournal()

        let applier = scenario.applier()
        #expect(await applier.activeJournalHeader() == nil)
        #expect(try await applier.inspectUndo() == nil)
        await #expect(throws: ImportApplyError.noUndoAvailable) {
            _ = try await applier.undoLastImport()
        }
        // L'import successivo riparte pulito.
        let next = try await importReplace(Self.jsonB, with: applier)
        #expect(next.journal != nil)
        #expect(!FileManager.default.fileExists(atPath: scenario.storage.parkedJournalURL.path))
    }
}
