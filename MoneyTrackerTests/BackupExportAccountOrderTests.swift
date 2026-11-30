import Foundation
import Testing
@testable import MoneyTracker

@Suite("Backup v2 account order", .serialized) @MainActor
struct BackupExportAccountOrderTests {
    @Test func accountsAreOrderedByCreationDateBeforeSortOrder() throws {
        let tieFirst = Account(name: "Prima", type: .conto)
        tieFirst.id = try #require(UUID(uuidString: "A0000000-0000-4000-8000-000000000001"))
        tieFirst.createdAt = try date("2026-01-01T00:00:00Z")

        let tieSecond = Account(name: "Seconda", type: .conto)
        tieSecond.id = try #require(UUID(uuidString: "A0000000-0000-4000-8000-000000000002"))
        tieSecond.createdAt = tieFirst.createdAt

        let olderInputFirst = Account(name: "Più recente", type: .conto)
        olderInputFirst.id = try #require(UUID(uuidString: "A0000000-0000-4000-8000-000000000003"))
        olderInputFirst.createdAt = try date("2026-02-01T00:00:00Z")

        let backup = BackupExport(
            accounts: [olderInputFirst, tieSecond, tieFirst],
            categories: [],
            transactions: [],
            recurringRules: [],
            budgets: [],
            goals: [],
            exportedAt: try date("2026-03-01T00:00:00Z"),
            userEmail: nil,
            currencyCode: "EUR"
        )

        #expect(backup.accounts.map(\.id) == [tieFirst.id.uuidString, tieSecond.id.uuidString, olderInputFirst.id.uuidString])
        #expect(backup.accounts.map(\.sortOrder) == [0, 1, 2])
    }

    private func date(_ value: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: value))
    }
}
