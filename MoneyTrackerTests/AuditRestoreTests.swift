import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("R-06 Audit Log Restore", .serialized)
@MainActor
struct AuditRestoreTests {
    private func makeContext() throws -> (ModelContainer, ModelContext) {
        let schema = Schema([Account.self, Transaction.self, Budget.self, Goal.self, Category.self, RecurringRule.self, Split.self, SplitPayment.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return (container, container.mainContext)
    }

    private func makeLogger() -> (AuditLogger, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("audit-restore-test-\(UUID().uuidString).jsonl")
        return (AuditLogger(fileURL: url), url)
    }

    @Test("Restoring an updated transaction reverts to previous values and logs restored")
    func restoreUpdatedTransaction() throws {
        let (container, ctx) = try makeContext()
        defer { _ = container }
        let (logger, url) = makeLogger()
        defer { try? FileManager.default.removeItem(at: url) }

        let acc = Account(name: "Conto Principale", type: .conto, initialBalance: 500)
        ctx.insert(acc)
        let tx = Transaction(name: "Spesa", amount: Decimal(string: "42.50")!, type: .uscita, category: "Cibo", account: acc)
        ctx.insert(tx)
        try ctx.save()
        logger.seed(context: ctx)

        let previousSnap = AuditLogger.snapshot(of: tx)
        tx.name = "Spesa modificata"
        tx.amount = Decimal(string: "99.00")!
        try ctx.save()

        let entry = AuditLogger.Entry(
            entityType: "Transaction",
            action: "updated",
            summary: "\(tx.name) — \(tx.amount.fixedFractionString) (\(tx.type))",
            restoreSnapshot: previousSnap
        )
        logger.append(entry)
        #expect(entry.isRestorable)

        try logger.restore(entry, in: ctx)

        let fetched = try ctx.fetch(FetchDescriptor<Transaction>())
        #expect(fetched.count == 1)
        #expect(fetched[0].name == "Spesa")
        #expect(fetched[0].amount == Decimal(string: "42.50")!)
        #expect(fetched[0].account?.id == acc.id)

        let all = logger.readAll()
        #expect(all.first?.action == "restored")
        #expect(all.first?.isRestorable == false)
    }

    @Test("Restoring a deleted transaction recreates it safely and rejects duplicate restore")
    func restoreDeletedTransaction() throws {
        let (container, ctx) = try makeContext()
        defer { _ = container }
        let (logger, url) = makeLogger()
        defer { try? FileManager.default.removeItem(at: url) }

        let acc = Account(name: "Carta", type: .carta, initialBalance: 100)
        ctx.insert(acc)
        let tx = Transaction(name: "Cena", amount: Decimal(string: "35.00")!, type: .uscita, category: "Ristoranti", account: acc)
        ctx.insert(tx)
        try ctx.save()

        let snap = AuditLogger.snapshot(of: tx)
        ctx.delete(tx)
        try ctx.save()
        #expect((try ctx.fetch(FetchDescriptor<Transaction>())).isEmpty)

        let deletedEntry = AuditLogger.Entry(
            entityType: "Transaction",
            action: "deleted",
            summary: snap.summary,
            restoreSnapshot: snap
        )
        logger.append(deletedEntry)

        try logger.restore(deletedEntry, in: ctx)
        let restored = try ctx.fetch(FetchDescriptor<Transaction>())
        #expect(restored.count == 1)
        #expect(restored[0].id == tx.id)
        #expect(restored[0].name == "Cena")
        #expect(restored[0].amount == Decimal(string: "35.00")!)
        #expect(restored[0].account?.id == acc.id)

        // Ripristinare una seconda volta non crea duplicati
        #expect(throws: AuditLogger.RestoreError.alreadyExists) {
            try logger.restore(deletedEntry, in: ctx)
        }
    }

    @Test("Restoring a deleted transaction whose account is gone fails cleanly without data corruption")
    func restoreDeletedTransactionMissingAccountFailsSafely() throws {
        let (container, ctx) = try makeContext()
        defer { _ = container }
        let (logger, url) = makeLogger()
        defer { try? FileManager.default.removeItem(at: url) }

        let acc = Account(name: "Temporaneo", type: .contanti, initialBalance: 50)
        ctx.insert(acc)
        let tx = Transaction(name: "Caffè", amount: Decimal(string: "2.50")!, type: .uscita, account: acc)
        ctx.insert(tx)
        try ctx.save()

        let snap = AuditLogger.snapshot(of: tx)
        ctx.delete(tx)
        ctx.delete(acc)
        try ctx.save()

        let deletedEntry = AuditLogger.Entry(
            entityType: "Transaction",
            action: "deleted",
            summary: snap.summary,
            restoreSnapshot: snap
        )
        #expect(throws: AuditLogger.RestoreError.missingAccount) {
            try logger.restore(deletedEntry, in: ctx)
        }
        #expect((try ctx.fetch(FetchDescriptor<Transaction>())).isEmpty)
    }

    @Test("Transfer entries are prudently non-restorable to avoid half-transfers")
    func transferIsNotRestorable() throws {
        let tx = Transaction(name: "Trasferimento", amount: 200, type: .uscita, isTransfer: true, transferGroupId: UUID().uuidString)
        let snap = AuditLogger.snapshot(of: tx)
        let entry = AuditLogger.Entry(entityType: "Transaction", action: "deleted", summary: snap.summary, restoreSnapshot: snap)
        #expect(entry.isRestorable == false)
    }

    @Test("Account, Budget and Goal deletions restore cleanly")
    func restoreAccountBudgetGoal() throws {
        let (container, ctx) = try makeContext()
        defer { _ = container }
        let (logger, url) = makeLogger()
        defer { try? FileManager.default.removeItem(at: url) }

        let acc = Account(name: "Risparmi", type: .risparmio, initialBalance: 1200)
        let budget = Budget(category: "Spesa", monthlyLimit: 400, month: 12, year: 2026)
        let goal = Goal(name: "Viaggio", targetAmount: 2500, currentAmount: 600, emoji: "airplane")
        ctx.insert(acc); ctx.insert(budget); ctx.insert(goal)
        try ctx.save()

        let accSnap = AuditLogger.snapshot(of: acc)
        let budSnap = AuditLogger.snapshot(of: budget)
        let goalSnap = AuditLogger.snapshot(of: goal)

        ctx.delete(acc); ctx.delete(budget); ctx.delete(goal)
        try ctx.save()

        try logger.restore(AuditLogger.Entry(entityType: "Account", action: "deleted", summary: accSnap.summary, restoreSnapshot: accSnap), in: ctx)
        try logger.restore(AuditLogger.Entry(entityType: "Budget", action: "deleted", summary: budSnap.summary, restoreSnapshot: budSnap), in: ctx)
        try logger.restore(AuditLogger.Entry(entityType: "Goal", action: "deleted", summary: goalSnap.summary, restoreSnapshot: goalSnap), in: ctx)

        #expect((try ctx.fetch(FetchDescriptor<Account>())).first?.name == "Risparmi")
        #expect((try ctx.fetch(FetchDescriptor<Budget>())).first?.monthlyLimit == 400)
        #expect((try ctx.fetch(FetchDescriptor<Goal>())).first?.currentAmount == 600)
        #expect(logger.readAll().filter { $0.action == "restored" }.count == 3)
    }

    @Test("Legacy JSONL entries without restoreSnapshot still decode as non-restorable")
    func legacyEntryDecodesSafely() throws {
        let (logger, url) = makeLogger()
        defer { try? FileManager.default.removeItem(at: url) }
        let legacyJSON = #"{"id":"11111111-1111-1111-1111-111111111111","timestamp":0,"entityType":"Transaction","action":"deleted","summary":"—"}"# + "\n"
        try legacyJSON.write(to: url, atomically: true, encoding: .utf8)

        let entries = logger.readAll()
        #expect(entries.count == 1)
        #expect(entries[0].isRestorable == false)
        #expect(entries[0].restoreSnapshot == nil)
    }

    @Test("R-06 restore localization keys exist in all 7 languages")
    func restoreKeysExistInAll7Locales() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let keys = [
            "Ripristina",
            "Ripristinato",
            "Ripristino completato",
            "Vuoi ripristinare i valori precedenti di «%@»?",
            "Vuoi ricreare «%@»?",
            "Impossibile ripristinare",
            "Questa voce non può essere ripristinata.",
            "Questo elemento è già presente.",
            "L'elemento non esiste più. Ripristina prima la sua eliminazione.",
            "Il conto associato non esiste più.",
            "Disattiva la modalità demo per ripristinare una modifica.",
        ]
        for lang in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let val = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!val.isEmpty, "Missing R-06 key '\(key)' in \(lang).lproj")
            }
        }
    }
}
