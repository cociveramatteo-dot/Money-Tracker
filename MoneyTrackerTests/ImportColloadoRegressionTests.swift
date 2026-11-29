import Foundation
import Testing
@testable import MoneyTracker

@Suite("Import collaudo regressions")
struct ImportColloadoRegressionTests {
    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func v1Data(name: String = "Importato") -> Data {
        Data(
            """
            {"formatVersion":1,"exportedAt":"2026-01-01T00:00:00Z","transactions":[{"id":"D6000000-0000-4000-8000-000000000001","name":"\(name)","amount":1,"type":"Uscita","date":"2026-01-01T00:00:00Z"}]}
            """.utf8
        )
    }

    @Test func acceptsMaximumJSONDepthAndRejectsOneLevelMore() throws {
        let maxDepth = ImportLimits.maxJSONDepth
        let atLimit = String(repeating: "[", count: maxDepth) + "0" + String(repeating: "]", count: maxDepth)
        _ = try ExactJSONParser.parse(Data(atLimit.utf8))

        let overLimit = String(repeating: "[", count: maxDepth + 1) + "0" + String(repeating: "]", count: maxDepth + 1)
        #expect(throws: ImportReadError.malformedJSON) {
            _ = try ExactJSONParser.parse(Data(overLimit.utf8))
        }
    }

    @Test func rejectsHugeExponentsAndNonJSONNaN() throws {
        let hugeExponent = Data(
            """
            {"formatVersion":2,"transactions":[{"id":"D6000000-0000-4000-8000-000000000001","name":"Importato","amount":1e999999999999999999999999999999,"type":"Uscita","date":"2026-01-01T00:00:00Z"}]}
            """.utf8
        )
        let file = try ImportReader.read(data: hugeExponent)
        #expect(file.transactions.isEmpty)
        #expect(file.invalidRows.first?.reason == .invalidAmount)

        let nan = Data(#"{"formatVersion":2,"transactions":[{"amount":NaN}]}"#.utf8)
        #expect(throws: ImportReadError.malformedJSON) {
            _ = try ImportReader.read(data: nan)
        }
    }

    @Test func duplicateAppTransactionIdsDoNotCrashPlanning() throws {
        let file = try ImportReader.read(data: v1Data())
        let transaction = try #require(file.transactions.first)
        let app = ImportAppSnapshot(transactions: [transaction, transaction])

        let plan = try ImportPlanner.plan(
            file: file,
            app: app,
            options: ImportOptions(mode: .add),
            calendar: Self.utcCalendar
        )

        #expect(plan.alreadyPresent.transactions + plan.conflictsKeptApp.transactions == 1)
    }

    @Test func replaceV1RetainsExistingTransferGroupId() throws {
        let file = try ImportReader.read(data: v1Data())
        let imported = try #require(file.transactions.first)
        let existing = ImportTransactionSnapshot(
            id: imported.id,
            name: "Nome locale",
            amount: imported.amount,
            type: imported.type,
            category: imported.category,
            date: imported.date,
            isTransfer: true,
            transferGroupId: "E6000000-0000-4000-8000-000000000001",
            createdAt: imported.createdAt
        )
        let plan = try ImportPlanner.plan(
            file: file,
            app: ImportAppSnapshot(transactions: [existing]),
            options: ImportOptions(mode: .replace),
            calendar: Self.utcCalendar
        )

        #expect(plan.transactionsToUpdate.first?.transferGroupId == existing.transferGroupId)
    }
}
