import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Backup v2 export", .serialized) @MainActor
struct BackupExportTests {
    @Test func fullExportMatchesFixtureAndSurvivesJsonRoundTrip() throws {
        let accountID = try #require(UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
        let account = Account(name: "Conto", type: .conto, initialBalance: try decimal("1234.56"), colorHex: "1A2B3C")
        account.id = accountID
        account.createdAt = try date("2026-01-02T03:04:05Z")

        let category = Category(name: "Casa", icon: "house.fill", sortOrder: 2)
        category.id = try #require(UUID(uuidString: "22222222-2222-4222-8222-222222222222"))
        category.createdAt = account.createdAt

        let transaction = Transaction(
            name: "Giroconto", amount: try decimal("12.34"), type: .uscita,
            category: "Casa", categoryIcon: "house.fill", date: try date("2026-11-23T09:30:00Z"),
            isDone: true, isTransfer: true,
            transferGroupId: "44444444-4444-4444-8444-444444444444",
            notes: "Fixture", recurringFrequency: "mensile",
            templateId: "88888888-8888-4888-8888-888888888888", account: account
        )
        transaction.id = try #require(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))
        transaction.createdAt = try date("2026-11-23T10:00:00Z")

        let rule = RecurringRule(
            id: try #require(UUID(uuidString: "77777777-7777-4777-8777-777777777777")),
            name: "Affitto", amount: try decimal("15.75"), type: "Uscita",
            category: "Casa", categoryIcon: "house.fill", notes: "Ricorrenza", isFixed: true,
            accountId: accountID, frequency: "mensile", startDate: try date("2026-11-01T12:00:00Z"),
            endDate: try date("2027-11-01T12:00:00Z"), exceptionsJSON: "{}",
            materializedThrough: try date("2026-11-22T12:00:00Z"),
            createdAt: try date("2026-01-02T03:04:05Z")
        )
        rule.startDate = try date("2026-11-01T12:00:00Z")
        rule.endDate = try date("2027-11-01T12:00:00Z")
        rule.materializedThrough = try date("2026-11-22T12:00:00Z")

        let budget = Budget(
            category: "Casa", categoryIcon: "house.fill", monthlyLimit: try decimal("250.5"),
            month: 11, year: 2026, account: account
        )
        budget.id = try #require(UUID(uuidString: "55555555-5555-4555-8555-555555555555"))
        budget.createdAt = account.createdAt

        let goal = Goal(
            name: "Vacanza", targetAmount: try decimal("900"), currentAmount: try decimal("123.45"),
            emoji: "target", deadline: try date("2027-12-31T00:00:00Z")
        )
        goal.id = try #require(UUID(uuidString: "66666666-6666-4666-8666-666666666666"))
        goal.createdAt = account.createdAt

        let backup = BackupExport(
            accounts: [account], categories: [category], transactions: [transaction],
            recurringRules: [rule], budgets: [budget], goals: [goal],
            exportedAt: try date("2026-11-29T10:00:00Z"),
            userEmail: "backup@example.test", currencyCode: "EUR"
        )
        let json = try BackupExport.encode(backup)
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/import/backup-v2-full.json")
        let fixture = try String(contentsOf: fixtureURL, encoding: .utf8)
        #expect(json == fixture.trimmingCharacters(in: .newlines))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(BackupExport.self, from: Data(json.utf8))
        #expect(decoded == backup)
        #expect(try BackupExport.encode(decoded) == json)
    }

    private func decimal(_ value: String) throws -> Decimal {
        try #require(Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")))
    }

    private func date(_ value: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: value))
    }
}
