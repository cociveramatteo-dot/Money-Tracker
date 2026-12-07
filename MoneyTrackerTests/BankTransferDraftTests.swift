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
        let index = BankTransferDraft.ReferenceIndex([linkedOut, linkedIn])
        #expect(BankTransferDraft.counterpart(for: linkedIn, in: index.candidates(for: linkedIn))?.id == out.id)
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

        let creditRuleID = UUID()
        #expect(await store.saveAccountLink(BankAccountLink(id: UUID(), sourceId: "a", kind: .account,
            suffix: "6344", accountId: debit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now)))
        #expect(await store.saveAccountLink(BankAccountLink(id: creditRuleID, sourceId: "a", kind: .account,
            suffix: "7788", accountId: debit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now)))
        let contradictory = try await notification("a", "Giroconto 25,00 \(currency) dal tuo conto ••••6344 al tuo conto ••••7788", delay: 3600)
        #expect(await !confirm(contradictory, creditAccount: credit))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 5)
        #expect(await store.saveAccountLink(BankAccountLink(id: creditRuleID, sourceId: "a", kind: .account,
            suffix: "7788", accountId: credit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now)))
        #expect(await confirm(contradictory, creditAccount: credit))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 7)

        // Conflitto su due regole verificate sullo stesso identificativo -> blocca il giroconto finché non viene risolto.
        let duplicateRuleID = UUID()
        #expect(await store.saveAccountLink(BankAccountLink(id: duplicateRuleID, sourceId: "a", kind: .account,
            suffix: "6344", accountId: other.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now)))
        let conflictingSameSuffix = try await notification("a", "Giroconto 15,00 \(currency) dal tuo conto ••••6344 al tuo conto ••••7788", delay: 4200)
        #expect(await !confirm(conflictingSameSuffix, creditAccount: credit))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 7)
        #expect(await store.saveAccountLink(BankAccountLink(id: duplicateRuleID, sourceId: "a", kind: .account,
            suffix: "6344", accountId: other.id, label: nil, verified: true, enabled: false, updatedAtEpochSeconds: now)))
        #expect(await confirm(conflictingSameSuffix, creditAccount: credit))
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 9)

        #endif
    }

    @Test("Somiglianze di importo e riferimenti discordanti non identificano un giroconto")
    func referenceSignals() {
        #expect(BankTransferDraft.signals(in: "Bonifico € 25,00. ID operazione ABC12345678").referenceHash == nil)
        #expect(BankTransferDraft.signals(in: "TRN: AB12345678977; TRN: CD12345678977").referenceHash == nil)
        #expect(BankTransferDraft.signals(in: "TRN: 11111111111").referenceHash == nil)
        for marker in ["Causale: ", "Causale ", "Memo: ", "Motif: ", "Payment purpose: "] {
            #expect(BankTransferDraft.signals(in: "Bonifico €25; \(marker)TRN: AB12345678977").referenceHash == nil)
            let evidence = BankAccountEvidence.parse(
                "Bonifico inviato 20,00 EUR. \(marker)dal tuo conto ••••6344",
                kind: .transferOut, direction: .out, ownTransfer: false
            )
            #expect(evidence.local.isEmpty)
        }
        #expect(BankTransferDraft.signals(in: "Pagamento €25").explicit == false)
    }

    @Test("Conferma giroconto è atomica: nessun stato intermedio se fallisce salvataggio o persistenza cassetta")
    func atomicTransferConfirmationAndRollback() async throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 200)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 50)
        context.insert(debit)
        context.insert(credit)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-transfer-atomic-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let store = BankInboxStore(
            fileURL: dir.appendingPathComponent("inbox.json"),
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem"))
        )
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-transfer-atomic.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_050_000

        // Collega gli identificativi in modo che entrambe le bozze (current + counterpart) vengano confermate insieme.
        #expect(await store.saveAccountLink(BankAccountLink(
            id: UUID(), sourceId: "banka", kind: .account, suffix: "1111",
            accountId: debit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now
        )))
        #expect(await store.saveAccountLink(BankAccountLink(
            id: UUID(), sourceId: "bankb", kind: .account, suffix: "2222",
            accountId: credit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now
        )))

        let outDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 40,00 \(currency) dal tuo conto ••••1111. Giroconto. TRN: AB12345678988",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now
        ))
        let inDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 40,00 \(currency) sul tuo conto ••••2222. TRN: AB12345678988",
                postedAtEpochSeconds: now + 120
            ),
            appCurrency: currency, nowEpochSeconds: now + 120
        ))
        #expect(outDraft.transferReferenceHash != nil)
        #expect(inDraft.transferReferenceHash == outDraft.transferReferenceHash)

        // 1. Fallimento salvataggio SwiftData -> nessuna bozza confermata, nessuna scrittura creata.
        let failedSave = await BankDraftConfirmationService.confirmOwnTransfer(
            outDraft, amount: 40, date: Date(timeIntervalSince1970: TimeInterval(now)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { _ in false }
        )
        #expect(failedSave == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 200)
        #expect(credit.currentBalance == 50)
        let afterSaveFail = await store.reloadFromDisk()
        #expect(afterSaveFail.drafts.filter { $0.status == .pending }.count == 2)
        #expect(model.snapshot.drafts.filter { $0.status == .confirmed }.isEmpty)

        // 2. Fallimento persistenza cassetta (directory sola lettura) -> rollback completo di SwiftData e inbox intatta.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let failedInbox = await BankDraftConfirmationService.confirmOwnTransfer(
            outDraft, amount: 40, date: Date(timeIntervalSince1970: TimeInterval(now)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(failedInbox == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 200)
        #expect(credit.currentBalance == 50)
        let afterInboxFail = await store.reloadFromDisk()
        #expect(afterInboxFail.drafts.first { $0.id == outDraft.id }?.status == .pending)
        #expect(afterInboxFail.drafts.first { $0.id == inDraft.id }?.status == .pending)
        #expect(model.snapshot.drafts.filter { $0.status == .confirmed }.isEmpty)

        // 3. Con persistenza ripristinata -> giroconto + entrambe le bozze confermate insieme.
        let ok = await BankDraftConfirmationService.confirmOwnTransfer(
            outDraft, amount: 40, date: Date(timeIntervalSince1970: TimeInterval(now)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        #expect(ok == true)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)
        #expect(debit.currentBalance == 160)
        #expect(credit.currentBalance == 90)
        let afterSuccess = await store.reloadFromDisk()
        #expect(afterSuccess.drafts.first { $0.id == outDraft.id }?.status == .confirmed)
        #expect(afterSuccess.drafts.first { $0.id == inDraft.id }?.status == .confirmed)

        // 4. Conversione singolo movimento (T10) con fallimento persistenza cassetta -> movimento originale ripristinato.
        let original = Transaction(
            name: "Bonifico test", amount: 15, type: .uscita,
            category: "Altro", categoryIcon: "tag",
            date: Date(timeIntervalSince1970: TimeInterval(now + 600)),
            isDone: true, notes: "nota originale", account: debit
        )
        context.insert(original)
        try context.save()
        let originalId = original.id
        let convertDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 15,00 \(currency) sul conto ••••2222 da Matteo",
                postedAtEpochSeconds: now + 900
            ),
            appCurrency: currency, nowEpochSeconds: now + 900
        ))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let failedConvert = await BankDraftConfirmationService.convertSingleSideToTransfer(
            convertDraft, existingTransaction: original, debit: debit, credit: credit,
            nowEpochSeconds: now + 900, context: context, viewModel: model, entitlementStore: entitlement
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(failedConvert == nil)
        let rowsAfterConvertFail = try context.fetch(FetchDescriptor<Transaction>())
        #expect(rowsAfterConvertFail.count == 3)
        let restored = try #require(rowsAfterConvertFail.first { $0.id == originalId })
        #expect(restored.isTransfer == false)
        #expect(restored.name == "Bonifico test")
        #expect(restored.notes == "nota originale")
        #expect((await store.reloadFromDisk()).drafts.first { $0.id == convertDraft.id }?.status == .pending)
        #endif
    }
}
