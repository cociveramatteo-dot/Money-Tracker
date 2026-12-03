import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
struct CheckBalanceIntentTests {
    @Test func reportIncludesExcludedAccountsAndOrdersTiesAlphabetically() throws {
        let container = try ModelContainer(
            for: Account.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let archived = Account(name: "Archivio", type: .conto, initialBalance: 1000)
        archived.isArchived = true
        [
            Account(name: "Zero B", type: .contanti),
            Account(name: "Riserva", type: .conto, initialBalance: 25, isExcludedFromTotal: true),
            Account(name: "Uscite", type: .conto, initialBalance: -5),
            Account(name: "Bravo", type: .carta, initialBalance: 10),
            Account(name: "Zero A", type: .conto),
            Account(name: "Alfa", type: .conto, initialBalance: 10),
            archived,
        ].forEach { context.insert($0) }
        try context.save()

        let report = try CheckBalanceIntent.balanceReport(in: context)
        #expect(report == [
            String(localized: "Ecco il saldo dei tuoi conti:", bundle: .main),
            "• Riserva: \(Decimal(25).currencyFormatted)",
            "• Alfa: \(Decimal(10).currencyFormatted)",
            "• Bravo: \(Decimal(10).currencyFormatted)",
            "• Zero A: \(Decimal.zero.currencyFormatted)",
            "• Zero B: \(Decimal.zero.currencyFormatted)",
            "• Uscite: \(Decimal(-5).currencyFormatted)",
        ].joined(separator: "\n"))
    }
}
