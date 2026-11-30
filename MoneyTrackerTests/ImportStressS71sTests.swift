import Darwin
import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-71s · Stress test dell'import iOS. Si accende solo con `TEST_RUNNER_S71S_STRESS=1` (minuti di esecuzione):
/// `TEST_RUNNER_S71S_STRESS=1 xcodebuild test -scheme MoneyTracker -only-testing:MoneyTrackerTests/ImportStressS71sTests …`.
/// Le misure finiscono nel log con il prefisso `S71S`.
@Suite("Import stress S-71s", .serialized, .enabled(if: ProcessInfo.processInfo.environment["S71S_STRESS"] == "1"))
@MainActor
struct ImportStressS71sTests {

    @MainActor
    private final class QuietSync: ImportSyncCoordinating {
        func checkEligibility() throws {}
        var isSyncInProgress: Bool { false }
        func pauseSync() throws {}
        func resumeSync() {}
        func notifyLocalImportApplied(
            dirtyTransactionIds: Set<UUID>, deletedAccountIds: Set<UUID>,
            createdAccountIds: Set<UUID>, hasChanges: Bool
        ) {}
    }

    /// Campiona `phys_footprint` ogni 20 ms e tiene il massimo.
    private final class PeakMemory: @unchecked Sendable {
        private let lock = NSLock()
        private var peak: UInt64 = 0
        private var running = true

        static func footprint() -> UInt64 {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            return kr == KERN_SUCCESS ? info.phys_footprint : 0
        }

        init() {
            Thread.detachNewThread { [self] in
                while true {
                    let value = Self.footprint()
                    lock.lock()
                    peak = max(peak, value)
                    let keepGoing = running
                    lock.unlock()
                    if !keepGoing { return }
                    Thread.sleep(forTimeInterval: 0.02)
                }
            }
        }

        func stopMB() -> Int {
            lock.lock(); running = false; let value = peak; lock.unlock()
            return Int(max(value, Self.footprint()) / 1_048_576)
        }
    }

    private func measure<T>(_ label: String, _ body: () async throws -> T) async rethrows -> T {
        let memory = PeakMemory()
        let start = Date()
        let value = try await body()
        let seconds = Date().timeIntervalSince(start)
        print(String(format: "S71S %@: %.2f s, picco memoria %d MB", label, seconds, memory.stopMB()))
        return value
    }

    private static func uuid(_ prefix: String, _ index: Int) -> String {
        "\(prefix)-0000-4000-8000-" + String(format: "%012X", index)
    }

    /// JSON v2 compatto (una riga) con `count` movimenti su 3 conti, date distribuite su 10 anni.
    static func largeBackup(count: Int) -> Data {
        var out = #"{"formatVersion":2,"app":"Bucktrail","platform":"ios","exportedAt":"2026-11-29T10:00:00Z","currencyCode":"EUR","categories":[],"budgets":[],"goals":[],"recurringRules":[],"accounts":["#
        for account in 0..<3 {
            if account > 0 { out += "," }
            out += #"{"id":"\#(uuid("A7100000", account))","name":"Conto \#(account)","type":"Conto Bancario","initialBalance":1000,"sortOrder":\#(account),"createdAt":"2016-01-01T00:00:00Z"}"#
        }
        out += #"],"transactions":["#
        out.reserveCapacity(count * 230)
        let base = 1_451_606_400 // 2016-01-01
        let formatter = ISO8601DateFormatter()
        for index in 0..<count {
            if index > 0 { out += "," }
            let date = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(base + index * 1_650)))
            let cents = 100 + (index * 37) % 99_900
            let amount = "\(cents / 100).\(String(format: "%02d", cents % 100))"
            let type = index % 5 == 0 ? "Entrata" : "Uscita"
            out += #"{"id":"\#(uuid("B7100000", index))","name":"Movimento \#(index)","amount":\#(amount),"type":"\#(type)","date":"\#(date)","category":"Casa","accountId":"\#(uuid("A7100000", index % 3))"}"#
        }
        out += "]}"
        return Data(out.utf8)
    }

    private func fileSize(_ url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    }

    private func smallFixture() throws -> Data {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/backup-v2-full.json")
        return try Data(contentsOf: url)
    }

    @Test func volumesAtRowLimitApplyReplaceUndoAndExpiredUndo() async throws {
        let count = Int(ProcessInfo.processInfo.environment["S71S_COUNT"] ?? "") ?? (ImportLimits.maxTotalRows - 3)
        let dir = FileManager.default.temporaryDirectory.appending(path: "s71s-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storeURL = dir.appending(path: "store.sqlite")
        let schema = Schema(versionedSchema: SchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: storeURL)])
        let storage = ImportBackupStorage(baseDirectory: dir.appending(path: "import"), diskSpaceProvider: { _ in 50_000_000_000 })
        let applier = ImportApplier(modelContainer: container, storage: storage, syncCoordinator: QuietSync())

        print("S71S memoria a riposo: \(PeakMemory.footprint() / 1_048_576) MB")
        let data = Self.largeBackup(count: count)
        print("S71S file compatto \(count) movimenti: \(data.count) byte")
        #expect(data.count <= ImportLimits.maxFileBytes)

        let file = try await measure("lettura") { try ImportReader.read(data: data) }
        #expect(file.transactions.count == count)
        let empty = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let plan = try await measure("piano Aggiungi") { try ImportPlanner.plan(file: file, app: empty, options: ImportOptions(mode: .add)) }
        let added = try await measure("applica Aggiungi") {
            try await applier.apply(plan: plan, userEmail: nil, currencyCode: "EUR")
        }
        #expect(added.counts.created.transactions == count)
        let wal = URL(fileURLWithPath: storeURL.path + "-wal")
        print("S71S store dopo Aggiungi: sqlite \(fileSize(storeURL)) byte, wal \(fileSize(wal)) byte")
        print("S71S diario: \(fileSize(storage.journalURL)) byte")

        // Andata e ritorno: export v2 di iOS di questi dati, rileggibile?
        let snapshot = try await measure("snapshot") { try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR") }
        let exported = try await measure("export v2") { try BackupExport.encode(BackupExport(snapshot: snapshot, exportedAt: Date())) }
        let exportedBytes = exported.utf8.count
        print("S71S export iOS (pretty) di \(count) movimenti: \(exportedBytes) byte; limite \(ImportLimits.maxFileBytes); rileggibile: \(exportedBytes <= ImportLimits.maxFileBytes)")

        // Aggiungi dello stesso file: tutto già presente, nessuna modifica.
        let again = try await measure("piano Aggiungi doppione") {
            try ImportPlanner.plan(file: file, app: snapshot, options: ImportOptions(mode: .add))
        }
        #expect(!again.hasAnyChanges)

        // Sostituisci con un file piccolo: il backup automatico contiene i 190k movimenti.
        let small = try ImportReader.read(data: try smallFixture())
        let replacePlan = try await measure("piano Sostituisci") {
            try ImportPlanner.plan(file: small, app: snapshot, options: ImportOptions(mode: .replace))
        }
        let replaced = try await measure("applica Sostituisci") {
            try await applier.apply(plan: replacePlan, userEmail: nil, currencyCode: "EUR")
        }
        let backupName = try #require(replaced.backupFileName)
        let backupBytes = try storage.readBackupData(named: backupName).count
        print("S71S backup automatico prima del Sostituisci: \(backupBytes) byte")

        do {
            let undone = try await measure("Annulla Sostituisci") { try await applier.undoLastImport() }
            print("S71S Annulla Sostituisci: ok, ricreati \(undone.counts.created.transactions) movimenti")
            #expect(undone.counts.created.transactions == count)
        } catch {
            print("S71S Annulla Sostituisci: FALLITO con \(error)")
            Issue.record("Annulla Sostituisci fallito con \(count) movimenti: \(error)")
        }

        // Annulla scaduto: nuova importazione, poi Annulla dopo 8 giorni.
        let current = try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR")
        let addSmall = try ImportPlanner.plan(file: small, app: current, options: ImportOptions(mode: .add, importPossibleDuplicates: true))
        if addSmall.hasAnyChanges {
            _ = try await applier.apply(plan: addSmall, userEmail: nil, currencyCode: "EUR")
            await #expect(throws: ImportApplyError.undoExpired) {
                _ = try await applier.undoLastImport(now: Date().addingTimeInterval(8 * 86_400))
            }
            print("S71S Annulla scaduto: rifiutato come atteso")
        }
    }

    /// Andata e ritorno incrociata: fixture iOS → import iOS → export iOS  ==  fixture iOS → Android → export Android → import iOS → export iOS.
    /// Gli export Android li scrive `ImportApplierTest.crossPlatformRoundTripWritesAndroidExportS71s` in `S71S_XOUT`.
    @Test func crossPlatformRoundTripWithAndroidExports() async throws {
        let dirPath = try #require(ProcessInfo.processInfo.environment["S71S_XIN"])
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/import")
        let exportTime = Date(timeIntervalSince1970: 1_764_410_400)
        func importThenExport(_ data: Data) async throws -> String {
            let dir = FileManager.default.temporaryDirectory.appending(path: "s71s-x-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let schema = Schema(versionedSchema: SchemaV3.self)
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: dir.appending(path: "s.sqlite"))])
            let applier = ImportApplier(modelContainer: container, storage: ImportBackupStorage(baseDirectory: dir.appending(path: "i")), syncCoordinator: QuietSync())
            let file = try ImportReader.read(data: data, timeZone: TimeZone(secondsFromGMT: 0)!)
            let plan = try ImportPlanner.plan(file: file, app: try await applier.snapshotApp(userEmail: nil, currencyCode: "EUR"), options: ImportOptions(mode: .add))
            _ = try await applier.apply(plan: plan, userEmail: file.userEmail, currencyCode: file.currencyCode ?? "EUR")
            let s = try await applier.snapshotApp(userEmail: file.userEmail, currencyCode: file.currencyCode ?? "EUR")
            let sorted = ImportAppSnapshot(
                accounts: s.accounts,
                categories: s.categories.sorted { $0.id.uuidString < $1.id.uuidString },
                transactions: s.transactions.sorted { $0.id.uuidString < $1.id.uuidString },
                recurringRules: s.recurringRules.sorted { $0.id.uuidString < $1.id.uuidString },
                budgets: s.budgets.sorted { $0.id.uuidString < $1.id.uuidString },
                goals: s.goals.sorted { $0.id.uuidString < $1.id.uuidString },
                userEmail: s.userEmail, currencyCode: s.currencyCode
            )
            return try BackupExport.encode(BackupExport(snapshot: sorted, exportedAt: exportTime))
        }
        for name in ["backup-v2-demo-roundtrip.json", "backup-v2-precision-amounts.json", "backup-v2-recurring-with-occurrences.json"] {
            let direct = try await importThenExport(try Data(contentsOf: fixtures.appendingPathComponent(name)))
            let viaAndroid = try await importThenExport(try Data(contentsOf: URL(fileURLWithPath: dirPath).appendingPathComponent("android-\(name)")))
            print("S71S incrociato \(name): \(direct == viaAndroid ? "identico" : "DIVERSO")")
            let a = direct.split(separator: "\n"), b = viaAndroid.split(separator: "\n")
            let differing = zip(a, b).filter { $0.0 != $0.1 }
            for pair in differing { print("S71S   iOS «\(pair.0)» / via Android «\(pair.1)»") }
            // Divergenza nota: Android salva in centesimi, quindi importi con più di 2 decimali vengono arrotondati.
            let onlyCentRounding = a.count == b.count && differing.allSatisfy {
                $0.0.contains("\"amount\"") || $0.0.contains("\"initialBalance\"")
            }
            #expect(direct == viaAndroid || (name == "backup-v2-precision-amounts.json" && onlyCentRounding), "\(name)")
        }
    }

    @Test func corruptedTruncatedHugeAndOddEncodings() throws {
        let full = try smallFixture()
        var outcomes: [String] = []
        func probe(_ label: String, _ data: Data) {
            do {
                let file = try ImportReader.read(data: data)
                outcomes.append("\(label): letto (\(file.format), \(file.transactions.count) mov., \(file.invalidRows.count) non validi)")
            } catch {
                outcomes.append("\(label): \(error)")
            }
        }
        probe("troncato a metà", full.prefix(full.count / 2))
        probe("troncato di 1 byte", full.dropLast(1))
        probe("binario casuale", Data((0..<4096).map { _ in UInt8.random(in: 0...255) }))
        probe("NUL in mezzo", Data("{\"formatVersion\":2,\u{0}\"transactions\":[]}".utf8))
        probe("oltre 50 MB", Data(count: ImportLimits.maxFileBytes + 1))
        let csv = "Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n02/01/2026,Caffè,1.20,Uscita,Altro,Conto,Sì,\n"
        probe("CSV UTF-16LE con BOM", Data([0xFF, 0xFE]) + csv.data(using: .utf16LittleEndian)!)
        probe("CSV Latin-1", csv.data(using: .isoLatin1)!)
        probe("CSV con BOM UTF-8 e CRLF", Data([0xEF, 0xBB, 0xBF]) + Data(csv.replacingOccurrences(of: "\n", with: "\r\n").utf8))
        probe("CSV virgolette aperte", Data((csv + "03/01/2026,\"non chiusa,5,Uscita,Altro,Conto,Sì,\n").utf8))
        probe("CSV solo intestazione", Data("Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n".utf8))
        probe("CSV nome di 5 MB", Data(("Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n02/01/2026," + String(repeating: "x", count: 5_000_000) + ",1,Uscita,Altro,Conto,Sì,\n").utf8))
        probe("JSON annidato profondo", Data((String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)).utf8))
        for line in outcomes { print("S71S file: \(line)") }
        #expect(outcomes.count == 12)
    }
}
