import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
struct BankTransferDraftTests {
    @Test("Due notifiche dello stesso giroconto lasciano una sola coppia di scritture")
    func reciprocalNotifications() async throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 100)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 0)
        let other = Account(name: "Altro conto", type: .conto, initialBalance: 0)
        context.insert(debit)
        context.insert(credit)
        context.insert(other)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-transfer-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-transfer.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_047_500

        func notification(_ bank: String, _ body: String, delay: Int64 = 0) async throws -> BankDraftItem {
            let item = await store.ingest(
                envelope: BankNotificationEnvelope(channel: .iosNotification, sourceId: bank, sourceLabel: bank,
                    title: "Bonifico", subtitle: "", body: body, postedAtEpochSeconds: now + delay),
                appCurrency: currency, nowEpochSeconds: now + delay
            )
            return try #require(item)
        }

        let out = try await notification("a", "Bonifico inviato 25,00 \(currency). Giroconto. TRN: AB12345678977")
        #expect(out.suggestsOwnTransfer == true)
        #expect(out.transferReferenceHash != nil)
        #expect(out.direction == .out)

        func confirm(_ draft: BankDraftItem, creditAccount: Account, dateOffset: TimeInterval = 0) async -> Bool {
            await BankDraftConfirmationService.confirmOwnTransfer(
                draft, amount: 25, date: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds) + dateOffset),
                debit: debit, credit: creditAccount, currency: currency,
                context: context, viewModel: model, entitlementStore: entitlement
            )
        }

        #expect(await !confirm(out, creditAccount: debit))
        #expect(await confirm(out, creditAccount: credit, dateOffset: -864_000))

        let incoming = try await notification("b", "Bonifico ricevuto 25,00 \(currency). TRN: AB12345678977", delay: 600)
        #expect(incoming.direction == .in)
        #expect(incoming.transferReferenceHash == out.transferReferenceHash)
        let drafts = await store.currentSnapshot().drafts
        let recorded = BankDraftConfirmationService.recordedTransfer(for: incoming, in: drafts, context: context)
        #expect(recorded?.route == "Origine → Destinazione")

        var linkedOut = out
        linkedOut.suggestedAccountId = debit.id.uuidString
        var linkedIn = incoming
        linkedIn.suggestedAccountId = credit.id.uuidString
        #expect(BankTransferDraft.counterpart(for: linkedIn, in: [linkedOut])?.id == out.id)
        linkedOut.direction = .unknown
        #expect(BankTransferDraft.counterpart(for: linkedIn, in: [linkedOut]) == nil)
        #expect(BankTransferDraft.relatedNotices(for: linkedIn, in: [linkedOut]).count == 1)
        linkedOut.direction = .in
        #expect(BankTransferDraft.relatedNotices(for: linkedIn, in: [linkedOut]).count == 1)
        linkedOut.transferReferenceHash = nil
        #expect(BankTransferDraft.counterpart(for: linkedIn, in: [linkedOut]) == nil)
        #expect(await !confirm(incoming, creditAccount: other))
        #expect(await confirm(incoming, creditAccount: credit))
        #expect(await !confirm(incoming, creditAccount: credit))
        let rows = try context.fetch(FetchDescriptor<Transaction>())
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.isTransfer && $0.isDone && $0.name == "Trasferimento" && $0.notes.isEmpty })
        #expect(TransferPresentation.Index(rows).oneRowPerTransfer(in: rows).count == 1)
        #expect(debit.currentBalance == 75)
        #expect(credit.currentBalance == 25)
        let snapshot = await store.currentSnapshot()
        #expect(snapshot.drafts.filter { $0.status == .confirmed }.count == 2)
        #expect(Set(snapshot.drafts.compactMap(\.linkedTransactionId)).count == 1)
        #expect(snapshot.merchantMemory.isEmpty)

        let savedCredit = try #require(rows.first { $0.transactionType == .entrata })
        savedCredit.account = other
        try context.save()
        let afterEdit = try await notification("c", "Bonifico ricevuto 25,00 \(currency). TRN: AB12345678977", delay: 900)
        #expect(await !confirm(afterEdit, creditAccount: credit))
        #expect(await confirm(afterEdit, creditAccount: other))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)


        let otherOut = try await notification("a", "Bonifico inviato 25,00 \(currency) verso MARIO ROSSI TRN CD12345678977", delay: 1200)
        #expect(otherOut.cleanedMerchant?.contains("12345678977") == false)
        _ = await BankDraftConfirmationService.confirmDraft(
            otherOut, name: "Mario Rossi", amount: 25, direction: .out, categoryName: "Altro",
            date: Date(timeIntervalSince1970: TimeInterval(otherOut.eventAtEpochSeconds)),
            account: debit, enteredCurrency: currency, rememberAccount: false, rememberMerchant: false,
            categories: [], context: context, viewModel: model, entitlementStore: entitlement
        )
        let otherIn = try await notification("b", "Bonifico ricevuto 25,00 \(currency). TRN: CD12345678977", delay: 1800)
        #expect(await !confirm(otherIn, creditAccount: credit))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 3)

        let first = try await notification("a", "Bonifico inviato 25,00 \(currency). TRN: EF12345678977", delay: 2400)
        let second = try await notification("b", "Bonifico ricevuto 25,00 \(currency). TRN: EF12345678977", delay: 3000)
        let taskA = Task { @MainActor in await confirm(first, creditAccount: credit) }
        let taskB = Task { @MainActor in await confirm(second, creditAccount: other) }
        let results = await [taskA.value, taskB.value]
        #expect(results.filter { $0 }.count == 1)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 5)

        #endif
    }

    @Test("Somiglianze di importo e riferimenti discordanti non identificano un giroconto")
    func referenceSignals() {
        #expect(BankTransferDraft.signals(in: "Bonifico € 25,00. ID operazione ABC12345678").referenceHash == nil)
        #expect(BankTransferDraft.signals(in: "TRN: AB12345678977; TRN: CD12345678977").referenceHash == nil)
        #expect(BankTransferDraft.signals(in: "TRN: 11111111111").referenceHash == nil)
        #expect(BankTransferDraft.signals(in: "Pagamento €25").explicit == false)
    }
}
