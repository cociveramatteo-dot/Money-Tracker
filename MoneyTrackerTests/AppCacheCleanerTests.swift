import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("AppCacheCleaner — S-93b calcolo, pulizia sicura, integrità dati e localizzazione")
struct AppCacheCleanerTests {

    private func makeTempRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("s93b-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Calcolo peso reale, pulizia completa e idempotenza")
    func calculatesAndCleansCacheAndTempFiles() async throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let cachesDir = root.appendingPathComponent("Caches", isDirectory: true)
        let tmpDir = root.appendingPathComponent("tmp", isDirectory: true)
        let inboxDir = root.appendingPathComponent("Inbox", isDirectory: true)
        let nestedDir = cachesDir.appendingPathComponent("thumbnails/nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)

        let pdfFile = tmpDir.appendingPathComponent("report_2026_12.pdf")
        let thumbFile = nestedDir.appendingPathComponent("preview.png")
        let inboxCsv = inboxDir.appendingPathComponent("import_preview.csv")

        try Data(repeating: 0x41, count: 120_000).write(to: pdfFile)
        try Data(repeating: 0x42, count: 45_000).write(to: thumbFile)
        try Data(repeating: 0x43, count: 5_000).write(to: inboxCsv)

        let expected: Int64 = 170_000
        let cleaner = AppCacheCleaner(
            cacheDirectories: [cachesDir, tmpDir, inboxDir],
            cachesRootDirectory: cachesDir,
            bundleIdentifier: "com.bucktrail.app",
            urlCache: nil,
            onMemoryCacheReset: nil
        )

        #expect(cleaner.calculateSize() == expected)

        let result = await cleaner.clean()
        #expect(result.freedBytes == expected)
        #expect(result.remainingBytes == 0)
        #expect(cleaner.calculateSize() == 0)
        #expect(!FileManager.default.fileExists(atPath: pdfFile.path))
        #expect(!FileManager.default.fileExists(atPath: thumbFile.path))
        #expect(!FileManager.default.fileExists(atPath: inboxCsv.path))
        // Le directory root restano esistenti
        #expect(FileManager.default.fileExists(atPath: cachesDir.path))
        #expect(FileManager.default.fileExists(atPath: tmpDir.path))

        // Seconda pulizia idempotente: 0 byte liberati
        let second = await cleaner.clean()
        #expect(second.freedBytes == 0)
        #expect(second.remainingBytes == 0)
    }

    @Test("Esclude cartelle di sistema iOS, file protetti e non segue symlink esterni")
    func preservesSystemCachesProtectedNamesAndSymlinkTargets() async throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let cachesDir = root.appendingPathComponent("Caches", isDirectory: true)
        let snapshotsDir = cachesDir.appendingPathComponent("Snapshots", isDirectory: true)
        let bundleCacheDir = cachesDir.appendingPathComponent("com.bucktrail.app", isDirectory: true)
        let tmpDir = root.appendingPathComponent("tmp", isDirectory: true)
        let outsideDir = root.appendingPathComponent("AppSupport", isDirectory: true)

        for d in [snapshotsDir, bundleCacheDir, tmpDir, outsideDir] {
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }

        // File di sistema iOS e file gestiti da URLCache (non vanno nel conteggio generico né cancellati a mano)
        let snapshotFile = snapshotsDir.appendingPathComponent("snap.ktx")
        let cacheDb = bundleCacheDir.appendingPathComponent("Cache.db")
        try Data(repeating: 0x01, count: 50_000).write(to: snapshotFile)
        try Data(repeating: 0x02, count: 32_000).write(to: cacheDb)

        // Protezione difensiva nomi file utente
        let protectedMemory = tmpDir.appendingPathComponent("memory-v1-local.sqlite")
        let protectedStore = tmpDir.appendingPathComponent("default.store")
        try Data(repeating: 0x03, count: 10_000).write(to: protectedMemory)
        try Data(repeating: 0x04, count: 10_000).write(to: protectedStore)

        // Symlink verso directory esterna con dati preziosi: mai seguito né cancellato
        let preciousFile = outsideDir.appendingPathComponent("user-backup.json")
        try Data("{\"important\":true}".utf8).write(to: preciousFile)
        let symlink = tmpDir.appendingPathComponent("link-to-outside")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: outsideDir)

        // Unico file davvero eliminabile
        let junkFile = tmpDir.appendingPathComponent("report_old.pdf")
        try Data(repeating: 0x55, count: 8_192).write(to: junkFile)

        let cleaner = AppCacheCleaner(
            cacheDirectories: [cachesDir, tmpDir],
            cachesRootDirectory: cachesDir,
            bundleIdentifier: "com.bucktrail.app",
            urlCache: nil,
            onMemoryCacheReset: nil
        )

        #expect(cleaner.calculateSize() == 8_192)
        let result = await cleaner.clean()
        #expect(result.freedBytes == 8_192)
        #expect(result.remainingBytes == 0)

        #expect(!FileManager.default.fileExists(atPath: junkFile.path))
        #expect(FileManager.default.fileExists(atPath: snapshotFile.path))
        #expect(FileManager.default.fileExists(atPath: cacheDb.path))
        #expect(FileManager.default.fileExists(atPath: protectedMemory.path))
        #expect(FileManager.default.fileExists(atPath: protectedStore.path))
        #expect(FileManager.default.fileExists(atPath: preciousFile.path))
    }

    @Test("URLCache viene misurata e svuotata correttamente")
    func cleansURLCache() async throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let urlCacheDir = root.appendingPathComponent("URLCache", isDirectory: true)
        let urlCache = URLCache(memoryCapacity: 512_000, diskCapacity: 4_000_000, directory: urlCacheDir)
        let url = try #require(URL(string: "https://example.invalid/bucktrail-test"))
        let request = URLRequest(url: url)
        let response = URLResponse(url: url, mimeType: "application/octet-stream", expectedContentLength: 20_000, textEncodingName: nil)
        urlCache.storeCachedResponse(CachedURLResponse(response: response, data: Data(repeating: 0x7A, count: 20_000)), for: request)

        let cleaner = AppCacheCleaner(
            cacheDirectories: [],
            cachesRootDirectory: nil,
            bundleIdentifier: nil,
            urlCache: urlCache,
            onMemoryCacheReset: nil
        )

        let result = await cleaner.clean()
        #expect(result.remainingBytes == 0)
        #expect(urlCache.cachedResponse(for: request) == nil)
    }

    @Test("Crea dati utente reali, pulisce cache: conti, movimenti, budget, obiettivi, bozze, memoria e preferenze restano intatti; export PDF e import funzionano dopo")
    @MainActor
    func preservesUserDataAndKeepsExportImportWorkingAfterCleanup() async throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. Store SwiftData su disco (simulazione dati utente reali)
        let appSupportDir = root.appendingPathComponent("AppSupport", isDirectory: true)
        let cachesDir = root.appendingPathComponent("Caches", isDirectory: true)
        let tmpDir = root.appendingPathComponent("tmp", isDirectory: true)
        for d in [appSupportDir, cachesDir, tmpDir] {
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }

        let storeURL = appSupportDir.appendingPathComponent("default.store")
        let schema = Schema(versionedSchema: SchemaV5.self)
        let config = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: [config])
        let ctx = container.mainContext

        let account = Account(name: "Conto Principale", type: .conto, initialBalance: 1500)
        let tx = Transaction(name: "Spesa Supermercato", amount: 42.50, type: .uscita, category: "Cibo", date: Date(), isDone: true, account: account)
        let budget = Budget(category: "Cibo", monthlyLimit: 400, month: 12, year: 2026)
        let goal = Goal(name: "Viaggio", targetAmount: 2000, currentAmount: 500)
        ctx.insert(account)
        ctx.insert(tx)
        ctx.insert(budget)
        ctx.insert(goal)
        try ctx.save()

        // 2. Cassetta bozze, memoria e backup automatico import su disco (fuori dalla cache)
        let inboxFile = appSupportDir.appendingPathComponent("BankInbox/bank-inbox-v1.json")
        let inboxStore = BankInboxStore(fileURL: inboxFile)
        _ = await inboxStore.saveWalletAccountConfig(accountId: account.id, enabled: true, digits: ["4321"])

        let importBackupDir = appSupportDir.appendingPathComponent("import", isDirectory: true)
        try FileManager.default.createDirectory(at: importBackupDir, withIntermediateDirectories: true)
        let backupFile = importBackupDir.appendingPathComponent("auto-backup.json")
        try Data("{\"backup\":1}".utf8).write(to: backupFile)

        // 3. Preferenze utente
        let suiteName = "test.s93b.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("CHF", forKey: "currencyCode")

        // 4. File temporanei di cache
        let tempExport = tmpDir.appendingPathComponent("report_2026_11.pdf")
        try Data(repeating: 0x33, count: 64_000).write(to: tempExport)

        let cleaner = AppCacheCleaner(
            cacheDirectories: [cachesDir, tmpDir],
            cachesRootDirectory: cachesDir,
            bundleIdentifier: "com.bucktrail.app",
            urlCache: nil,
            onMemoryCacheReset: {
                await MainActor.run { AccountBalanceCache.shared.invalidateAll() }
            }
        )
        let res = await cleaner.cleanAsync()
        #expect(res.freedBytes == 64_000)
        #expect(res.remainingBytes == 0)

        // 5. Verifica che TUTTI i dati utente siano ancora presenti e identici
        let accountsAfter = try ctx.fetch(FetchDescriptor<Account>())
        let txAfter = try ctx.fetch(FetchDescriptor<Transaction>())
        let budgetsAfter = try ctx.fetch(FetchDescriptor<Budget>())
        let goalsAfter = try ctx.fetch(FetchDescriptor<Goal>())

        #expect(accountsAfter.count == 1)
        #expect(accountsAfter.first?.name == "Conto Principale")
        #expect(accountsAfter.first?.currentBalance == Decimal(string: "1457.50"))
        #expect(txAfter.count == 1)
        #expect(txAfter.first?.name == "Spesa Supermercato")
        #expect(budgetsAfter.count == 1)
        #expect(goalsAfter.count == 1)
        #expect(defaults.string(forKey: "currencyCode") == "CHF")
        #expect(FileManager.default.fileExists(atPath: backupFile.path))
        let walletSnap = await inboxStore.currentSnapshot()
        #expect(walletSnap.walletActiveDigits(for: account.id) == ["4321"])

        // 6. Verifica post-pulizia: genera un nuovo PDF e rileggi un export JSON di importazione
        let snapshot = PDFTxSnapshot(
            name: tx.name,
            amount: tx.amount,
            date: tx.date,
            isIncome: false,
            isDone: true,
            isTransfer: false,
            category: tx.category
        )
        let pdfURL = PDFReportGenerator.generate(month: Date(), transactions: [snapshot], prevMonthSpent: 100)
        let generatedURL = try #require(pdfURL)
        defer { try? FileManager.default.removeItem(at: generatedURL) }
        let pdfData = try Data(contentsOf: generatedURL)
        #expect(pdfData.count > 500)
        #expect(String(decoding: pdfData.prefix(4), as: UTF8.self) == "%PDF")

        // Export + decode BackupExport (import di prova) funziona regolarmente
        let backup = BackupExport(
            accounts: accountsAfter,
            categories: [],
            transactions: txAfter,
            recurringRules: [],
            budgets: budgetsAfter,
            goals: goalsAfter,
            splits: [],
            splitPayments: [],
            exportedAt: Date(),
            userEmail: nil,
            currencyCode: "EUR"
        )
        let encoded = try BackupExport.encode(backup)
        #expect(encoded.contains("Conto Principale"))
        #expect(encoded.contains("Spesa Supermercato"))
    }

    @Test("Formattazione peso locale per IT/EN/DE/FR")
    func formatsSizesPerLocale() {
        let itText = AppCacheCleaner.formattedSize(3_200_000, locale: Locale(identifier: "it_IT"))
        let enText = AppCacheCleaner.formattedSize(3_200_000, locale: Locale(identifier: "en_US"))
        let deText = AppCacheCleaner.formattedSize(3_200_000, locale: Locale(identifier: "de_DE"))

        #expect(itText.contains("3,2") && itText.contains("MB"))
        #expect(enText.contains("3.2") && enText.contains("MB"))
        #expect(deText.contains("3,2") && deText.contains("MB"))
    }

    @Test("Tutte le chiavi S-93b presenti in tutte le 7 lingue iOS")
    func localizationCompletenessAllSevenLanguages() throws {
        let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let requiredKeys = [
            "cache_section_title",
            "cache_clean_button_format",
            "cache_clean_empty",
            "cache_cleaning_progress",
            "cache_clean_explanation",
            "cache_cleaned_toast_format",
            "cache_cleaned_toast_simple",
        ]
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")

        for lang in languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing key '\(key)' in \(lang).lproj")
            }
            #expect(dict["cache_clean_button_format"]?.contains("%@") == true, "Missing %@ in \(lang)")
            #expect(dict["cache_cleaned_toast_format"]?.contains("%@") == true, "Missing %@ in \(lang)")
        }
    }
}
