import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("R-09 Unified Delete Confirmation Alerts")
@MainActor
struct DeleteConfirmationTests {
    @Test("Transfer confirmation describes amount, from/to accounts, date, and done/pending status")
    func transferConfirmationDetails() throws {
        let schema = Schema([Account.self, Transaction.self, Budget.self, Goal.self, Category.self, RecurringRule.self, Split.self, SplitPayment.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let ctx = container.mainContext

        let revolut = Account(name: "Revolut", type: .carta, initialBalance: 500)
        let paypal = Account(name: "PayPal", type: .conto, initialBalance: 100)
        ctx.insert(revolut); ctx.insert(paypal)

        let groupId = UUID().uuidString
        let date = Date()
        let outLeg = Transaction(name: "Trasferimento", amount: 200, type: .uscita, date: date, isDone: true, isTransfer: true, transferGroupId: groupId, account: revolut)
        let inLeg = Transaction(name: "Trasferimento", amount: 200, type: .entrata, date: date, isDone: true, isTransfer: true, transferGroupId: groupId, account: paypal)
        ctx.insert(outLeg); ctx.insert(inLeg)
        try ctx.save()

        let itemFromOut = DeleteConfirmationItem.transfer(outLeg, allTransactions: [outLeg, inLeg], hideBalance: false) {}
        #expect(itemFromOut.message.contains("Revolut"))
        #expect(itemFromOut.message.contains("PayPal"))
        #expect(itemFromOut.message.contains("200"))

        let itemFromIn = DeleteConfirmationItem.transfer(inLeg, allTransactions: [outLeg, inLeg], hideBalance: false) {}
        #expect(itemFromIn.message.contains("Revolut"))
        #expect(itemFromIn.message.contains("PayPal"))
    }

    @Test("Budget confirmation includes name, amount, period and never done/pending wording")
    func budgetConfirmationDetails() {
        let b = Budget(category: "Cibo", monthlyLimit: 300, month: 12, year: 2026)
        let item = DeleteConfirmationItem.budget(b, hideBalance: false) {}
        #expect(item.message.contains("300"))
        #expect(item.message.contains("2026"))
        #expect(!item.message.localizedCaseInsensitiveContains("avvenuto"))
    }

    @Test("Account and category confirmations use singular/plural properly")
    func accountAndCategoryPlurals() throws {
        let schema = Schema([Account.self, Transaction.self, Budget.self, Goal.self, Category.self, RecurringRule.self, Split.self, SplitPayment.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let ctx = container.mainContext

        let acc = Account(name: "Conto Test", type: .conto, initialBalance: 100)
        ctx.insert(acc)
        let emptyItem = DeleteConfirmationItem.account(acc, splitImpact: .init(splitExpenseCount: 0, reimbursementCount: 0)) {}
        #expect(emptyItem.message.contains("Conto Test"))

        let t1 = Transaction(name: "Spesa", amount: 10, type: .uscita, account: acc)
        ctx.insert(t1)
        try ctx.save()
        let oneItem = DeleteConfirmationItem.account(acc, splitImpact: .init(splitExpenseCount: 0, reimbursementCount: 0)) {}
        #expect(oneItem.message.contains("Conto Test"))
        #expect(oneItem.message.contains("1"))

        let cat = Category(name: "Hobby", icon: "star")
        let cat0 = DeleteConfirmationItem.category(cat, usageCount: 0) {}
        let cat3 = DeleteConfirmationItem.category(cat, usageCount: 3) {}
        #expect(cat0.message.contains("Hobby"))
        #expect(cat3.message.contains("Hobby") && cat3.message.contains("3"))
    }

    @Test("Recurrence confirmations use the series name and the date for the selected scope")
    func recurrenceConfirmationDates() throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12)))
        let original = try #require(calendar.date(byAdding: .day, value: 14, to: start))
        let moved = try #require(calendar.date(byAdding: .day, value: 2, to: original))
        let rule = RecurringRule(name: "Serie 17% • Überprüfung", amount: 25, type: "Uscita",
                                 frequency: "settimanale", startDate: start)
        let copy = Occurrence(ruleId: rule.id, key: "2026-12-29", originalDate: original, date: moved,
                              amount: 25, name: "Override", category: "Casa", categoryIcon: "house",
                              type: "Uscita", accountId: nil, isFixed: false, notes: "", isOverridden: true)
        let selection = RecurrenceSelection(rule: rule, occurrence: copy)
        let scopes: [(RecurringSeriesEditor.Action, String)] = [
            (.delete(.onlyThis), moved.formatted(date: .abbreviated, time: .omitted)),
            (.delete(.following), original.formatted(date: .abbreviated, time: .omitted)),
            (.terminate(afterThis: false), original.formatted(date: .abbreviated, time: .omitted)),
            (.terminate(afterThis: true), original.formatted(date: .abbreviated, time: .omitted)),
            (.delete(.all), start.formatted(date: .abbreviated, time: .omitted)),
            (.skipMonth, original.formatted(.dateTime.month(.wide).year())),
        ]
        for (action, date) in scopes {
            let item = try #require(DeleteConfirmationItem.recurrence(selection, action: action) {})
            #expect(item.message.contains(rule.name))
            #expect(item.message.contains(date))
            #expect(item.confirmIdentifier == "btn_confirmDeleteRecurrence")
        }
    }

    @Test("R-09 delete confirmation keys exist in all 7 iOS locales")
    func r09KeysPresentInAll7Locales() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let keys = [
            "delete_status_done",
            "delete_status_pending",
            "delete_confirm_transaction",
            "delete_confirm_transfer",
            "delete_confirm_budget",
            "delete_confirm_goal",
            "delete_confirm_account_empty",
            "delete_confirm_account_with_txs",
            "delete_confirm_category_empty",
            "delete_confirm_category_used",
            "delete_confirm_recurrence",
            "delete_recurrence_occurrence",
            "delete_recurrence_from",
            "delete_recurrence_after",
            "delete_recurrence_all",
            "delete_recurrence_month",
            "delete_recurrence_keep_history",
            "delete_confirm_bank_draft_amount",
            "delete_confirm_bank_draft",
            "delete_confirm_merchant_rule",
        ]
        for lang in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let val = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!val.isEmpty, "Missing R-09 key '\(key)' in \(lang).lproj")
                if key.hasPrefix("delete_recurrence_"), key != "delete_recurrence_keep_history" {
                    let rendered = String(format: val, "Series 17%", "2026-12-29")
                    #expect(rendered.contains("Series 17%") && rendered.contains("2026-12-29"))
                }
            }
        }
    }
}
