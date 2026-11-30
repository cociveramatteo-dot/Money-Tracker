import Foundation
import Testing
@testable import MoneyTracker

@Suite("ImportReader — v2, v1, CSV 7 lingue, precisione e validazione")
struct ImportReaderTests {
    private static let fixturesDir: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/import")

    private func fixtureData(_ name: String) throws -> Data {
        try Data(contentsOf: Self.fixturesDir.appendingPathComponent(name))
    }

    private func dec(_ s: String) throws -> Decimal {
        try #require(Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")))
    }

    @Test func readsCanonicalBackupV2Fixture() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-full.json"))
        #expect(file.format == .backupV2)
        #expect(file.formatVersion == 2)
        #expect(file.platform == "ios")
        #expect(file.currencyCode == "EUR")
        #expect(file.userEmail == "backup@example.test")
        #expect(file.accounts.count == 1)
        #expect(file.categories.count == 1)
        #expect(file.transactions.count == 1)
        #expect(file.recurringRules.count == 1)
        #expect(file.budgets.count == 1)
        #expect(file.goals.count == 1)
        #expect(file.invalidRows.isEmpty)
        #expect(file.warnings.isEmpty)
        #expect(file.accounts[0].initialBalance == (try dec("1234.56")))
        #expect(file.transactions[0].amount == (try dec("12.34")))
        #expect(file.recurringRules[0].amount == (try dec("15.75")))
        #expect(file.budgets[0].monthlyLimit == (try dec("250.5")))
        #expect(file.goals[0].currentAmount == (try dec("123.45")))
    }

    @Test func readsAsyncOffMainThread() async throws {
        let data = try fixtureData("backup-v2-demo-roundtrip.json")
        let file = try await ImportReader.readAsync(data: data)
        #expect(file.format == .backupV2)
        #expect(file.accounts.count == 2)
        #expect(file.transactions.count == 4)
        #expect(file.invalidRows.isEmpty)
    }

    @Test func preservesExactDecimalPrecisionWithoutDouble() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-precision-amounts.json"))
        #expect(file.format == .backupV2)
        #expect(file.currencyCode == "JPY")
        #expect(file.invalidRows.isEmpty)
        #expect(file.accounts.count == 1)
        // 18 significant digits: Double would corrupt this!
        #expect(file.accounts[0].initialBalance == (try dec("123456789.123456789")))

        let byName = Dictionary(uniqueKeysWithValues: file.transactions.map { ($0.name, $0.amount) })
        #expect(byName["Importo grande esatto"] == (try dec("123456789.12")))
        #expect(byName["Decimale binario 0.1"] == (try dec("0.1")))
        #expect(byName["Ramen JPY"] == (try dec("1500")))
        #expect(byName["18 cifre oltre Double"] == (try dec("999999999.123456789")))
        #expect(byName["Importo stringa"] == (try dec("98765432.10")))
    }

    @Test func toleratesAndroidDropNullMissingFieldsOnRecurringRule() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-android-dropnull-rule.json"))
        #expect(file.format == .backupV2)
        #expect(file.platform == "android")
        #expect(file.invalidRows.isEmpty)
        #expect(file.recurringRules.count == 1)
        let rule = file.recurringRules[0]
        #expect(rule.name == "Abbonamento Android")
        #expect(rule.notes == "")
        #expect(rule.categoryIcon == "repeat.circle.fill")
        #expect(rule.accountId == nil)
        #expect(rule.endDate == nil)
        #expect(rule.materializedThrough == nil)
        #expect(rule.amount == (try dec("9.99")))
        #expect(file.transactions.count == 1)
        #expect(file.transactions[0].notes == "")
        #expect(file.transactions[0].categoryIcon == "fork.knife")
    }

    @Test func rejectsFutureFormatVersion() throws {
        let data = try fixtureData("backup-v2-future-version.json")
        #expect(throws: ImportReadError.unsupportedFutureVersion(version: 3)) {
            _ = try ImportReader.read(data: data)
        }
    }

    @Test func warnsOnUnknownFutureFeaturesAndAttachments() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-future-features.json"))
        #expect(file.format == .backupV2)
        #expect(file.warnings.contains(.unknownFutureFeaturesPresent(keys: ["attachments", "splits", "transactionFx"])))
        #expect(file.warnings.contains(.attachmentsNotIncluded))
    }

    @Test func keepsFirstAndRejectsDuplicateIdsInsideFile() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-duplicate-ids-in-file.json"))
        #expect(file.accounts.count == 1)
        #expect(file.accounts[0].name == "Primo")
        #expect(file.transactions.count == 1)
        #expect(file.transactions[0].name == "Prima copia")
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .account, index: 1, reason: .duplicateIdInFile)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 1, reason: .duplicateIdInFile)))
    }

    @Test func validatesRowByRowAndKeepsValidRows() throws {
        let file = try ImportReader.read(data: try fixtureData("backup-v2-invalid-rows.json"))
        #expect(file.accounts.count == 1)
        #expect(file.accounts[0].name == "Valido")
        #expect(file.transactions.count == 1)
        #expect(file.transactions[0].name == "Spesa valida")
        #expect(file.recurringRules.isEmpty)
        #expect(file.budgets.isEmpty)
        #expect(file.goals.isEmpty)

        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .account, index: 1, reason: .invalidAccountType)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .account, index: 2, reason: .invalidId)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 1, reason: .invalidAmount)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 2, reason: .invalidAmount)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 3, reason: .invalidDate)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 4, reason: .invalidDate)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 5, reason: .invalidType)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 6, reason: .missingName)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .recurringRule, index: 0, reason: .invalidFrequency)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .budget, index: 0, reason: .invalidMonthOrYear)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .goal, index: 0, reason: .invalidAmount)))
    }

    @Test func readsLegacyV1FromIOSAndAndroid() throws {
        let ios = try ImportReader.read(data: try fixtureData("legacy-v1-ios.json"))
        #expect(ios.format == .legacyV1)
        #expect(ios.formatVersion == nil)
        #expect(ios.warnings.contains(.legacyFormatIncomplete))
        #expect(ios.accounts.count == 1)
        #expect(ios.accounts[0].colorHex == "000000")
        #expect(ios.transactions.count == 1)
        #expect(ios.transactions[0].accountName == "Fineco")
        #expect(ios.budgets.count == 1)
        #expect(ios.goals.count == 1)
        #expect(ios.invalidRows.isEmpty)

        let android = try ImportReader.read(data: try fixtureData("legacy-v1-android.json"))
        #expect(android.format == .legacyV1)
        #expect(android.warnings.contains(.legacyFormatIncomplete))
        #expect(android.accounts.count == 1)
        #expect(android.accounts[0].initialBalance == (try dec("450.25")))
        #expect(android.transactions.count == 1)
        #expect(android.transactions[0].amount == (try dec("2.2")))
        #expect(android.budgets.count == 1)
        #expect(android.budgets[0].accountName == nil)
        #expect(android.goals.count == 1)
        #expect(android.goals[0].emoji == "target")
        #expect(android.invalidRows.isEmpty)
    }

    @Test func readsCSVInAllSevenLanguagesAndUnescapesFormulas() throws {
        let utc = TimeZone(secondsFromGMT: 0)!

        let it = try ImportReader.read(data: try fixtureData("csv-it.csv"), timeZone: utc)
        #expect(it.format == .csv)
        #expect(it.warnings.contains(.legacyFormatIncomplete))
        #expect(it.invalidRows.isEmpty)
        #expect(it.transactions.count == 4)
        // F4: formula prefix apostrophe stripped
        #expect(it.transactions[0].name == "=Bonus, trimestrale")
        #expect(it.transactions[0].type == "Entrata")
        #expect(it.transactions[0].isDone == true)
        #expect(it.transactions[1].name == "+Rimborso")
        #expect(it.transactions[2].name == "-Storno")
        #expect(it.transactions[2].isDone == false)
        #expect(it.transactions[2].recurringFrequency == "mensile")
        #expect(it.transactions[3].name == "@Bar \"Centrale\"")
        #expect(it.accounts.count == 2)

        let otherCSVs: [(String, Int, String)] = [
            ("csv-en.csv", 2, "Cibo"),
            ("csv-de.csv", 2, "Cibo"),
            ("csv-es.csv", 2, "Cibo"),
            ("csv-fr.csv", 2, "Cibo"),
            ("csv-ja.csv", 2, "Cibo"),
            ("csv-zh-Hans.csv", 2, "Cibo")
        ]
        for (filename, expectedCount, expectedFirstCategory) in otherCSVs {
            let parsed = try ImportReader.read(data: try fixtureData(filename), timeZone: utc)
            #expect(parsed.format == .csv, "Format mismatch for \(filename)")
            #expect(parsed.invalidRows.isEmpty, "Unexpected invalid rows in \(filename)")
            #expect(parsed.transactions.count == expectedCount, "Count mismatch for \(filename)")
            #expect(parsed.transactions[0].category == expectedFirstCategory, "Category mapping mismatch for \(filename)")
        }
    }

    @Test func readsExcelSemicolonCSVWithCommaDecimalsAndInvalidRows() throws {
        let utc = TimeZone(secondsFromGMT: 0)!
        let file = try ImportReader.read(data: try fixtureData("csv-excel-semicolon-comma.csv"), timeZone: utc)
        #expect(file.format == .csv)
        #expect(file.transactions.count == 2)
        #expect(file.transactions[0].amount == (try dec("80.50")))
        #expect(file.transactions[1].amount == (try dec("1234.56")))
        #expect(file.invalidRows.count == 2)
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 3, reason: .invalidDate)))
        #expect(file.invalidRows.contains(ImportInvalidRow(entity: .transaction, index: 4, reason: .invalidAmount)))
    }

    @Test func rejectsBrokenEmptyUnrecognizedNonUTF8AndOversizedFiles() throws {
        #expect(throws: ImportReadError.malformedJSON) {
            _ = try ImportReader.read(data: try fixtureData("broken-malformed.json"))
        }
        #expect(throws: ImportReadError.unrecognizedFormat) {
            _ = try ImportReader.read(data: try fixtureData("broken-unrecognized.txt"))
        }
        #expect(throws: ImportReadError.emptyFile) {
            _ = try ImportReader.read(data: try fixtureData("broken-empty.json"))
        }
        // Invalid UTF-8 bytes
        let invalidUTF8 = Data([0xFF, 0xFE, 0x00, 0xC0])
        #expect(throws: ImportReadError.unreadableEncoding) {
            _ = try ImportReader.read(data: invalidUTF8)
        }
        // Oversized (> 50 MB)
        let oversized = Data(count: ImportLimits.maxFileBytes + 1)
        #expect(throws: ImportReadError.fileTooLarge(bytes: ImportLimits.maxFileBytes + 1, limit: ImportLimits.maxFileBytes)) {
            _ = try ImportReader.read(data: oversized)
        }
    }

    @Test func acceptsExactlyMaxTotalRowsAndRejectsOneMore() throws {
        #expect(ImportLimits.maxTotalRows == 50_000)
        let rows = (1...ImportLimits.maxTotalRows).map { i in
            #"{"id":"99999999-0000-4000-8000-\#(String(format: "%012d", i))","name":"R\#(i)","amount":1,"type":"Uscita","category":"Cibo","date":"2026-11-29T10:00:00Z"}"#
        }
        let atLimit = #"{"formatVersion":2,"transactions":["# + rows.joined(separator: ",") + "]}"
        let file = try ImportReader.read(data: Data(atLimit.utf8))
        #expect(file.transactions.count == ImportLimits.maxTotalRows)

        let overLimit = #"{"formatVersion":2,"transactions":["#
            + Array(repeating: "1", count: ImportLimits.maxTotalRows + 1).joined(separator: ",") + "]}"
        #expect(throws: ImportReadError.tooManyRows(rows: ImportLimits.maxTotalRows + 1, limit: ImportLimits.maxTotalRows)) {
            _ = try ImportReader.read(data: Data(overLimit.utf8))
        }
    }

    @Test func truncatesOverlongNameAndNotes() throws {
        let longName = String(repeating: "A", count: 250)
        let longNotes = String(repeating: "B", count: 2500)
        let json = """
        {
          "formatVersion": 2,
          "exportedAt": "2026-11-29T10:00:00Z",
          "transactions": [{
            "id": "99999999-0000-4000-8000-000000000099",
            "name": "\(longName)",
            "amount": 10,
            "type": "Uscita",
            "category": "Cibo",
            "date": "2026-11-29T10:00:00Z",
            "notes": "\(longNotes)"
          }]
        }
        """
        let file = try ImportReader.read(data: Data(json.utf8))
        #expect(file.transactions.count == 1)
        #expect(file.transactions[0].name.count == ImportLimits.maxNameLength)
        #expect(file.transactions[0].notes.count == ImportLimits.maxNotesLength)
    }

    @Test func fixtureDirectoryContainsAtLeastTwentyFiles() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.fixturesDir.path)
            .filter { !$0.hasPrefix(".") }
        #expect(files.count >= 20)
    }
}
