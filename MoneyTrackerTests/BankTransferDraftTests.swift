import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

// .serialized: i test condividono SyncService.shared.dirtyTransactionIds (stato globale); in parallelo si sovrascrivono (S-93f)
@Suite(.serialized)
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
                appCurrency: currency, nowEpochSeconds: now + delay, allowGenericSources: true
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
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let inDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 40,00 \(currency) sul tuo conto ••••2222. TRN: AB12345678988",
                postedAtEpochSeconds: now + 120
            ),
            appCurrency: currency, nowEpochSeconds: now + 120, allowGenericSources: true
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
            appCurrency: currency, nowEpochSeconds: now + 900, allowGenericSources: true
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

    @Test("markTransferPairConfirmed rifiuta coppie rejected, richiede entrambe le bozze e ripristina su errore I/O")
    func markTransferPairConfirmedGuards() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-pair-guards-\(UUID().uuidString)")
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
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_060_000
        let debitAccId = UUID().uuidString
        let creditAccId = UUID().uuidString

        let debitDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 50,00 \(currency) verso Conto B",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let creditDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 50,00 \(currency) da Conto A",
                postedAtEpochSeconds: now + 90
            ),
            appCurrency: currency, nowEpochSeconds: now + 90, allowGenericSources: true
        ))

        let pair = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            nowEpochSeconds: now + 100
        ))
        #expect(pair.state == .fused)

        // 1. Manca la bozza di addebito -> rifiuta e non modifica né coppia né bozza di accredito.
        let missingDebit = await store.markTransferPairConfirmed(
            pairId: pair.id,
            debitDraftId: UUID().uuidString,
            creditDraftId: creditDraft.id,
            debitTransactionId: UUID().uuidString,
            creditTransactionId: UUID().uuidString,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 120
        )
        #expect(missingDebit == false)
        var snap = await store.reloadFromDisk()
        #expect(snap.transferPairs?.first { $0.id == pair.id }?.state == .fused)
        #expect(snap.drafts.first { $0.id == debitDraft.id }?.status == .pending)
        #expect(snap.drafts.first { $0.id == creditDraft.id }?.status == .pending)

        // 2. Manca la bozza di accredito -> rifiuta e non modifica né coppia né bozza di addebito.
        let missingCredit = await store.markTransferPairConfirmed(
            pairId: pair.id,
            debitDraftId: debitDraft.id,
            creditDraftId: UUID().uuidString,
            debitTransactionId: UUID().uuidString,
            creditTransactionId: UUID().uuidString,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 125
        )
        #expect(missingCredit == false)
        snap = await store.reloadFromDisk()
        #expect(snap.transferPairs?.first { $0.id == pair.id }?.state == .fused)
        #expect(snap.drafts.first { $0.id == debitDraft.id }?.status == .pending)
        #expect(snap.drafts.first { $0.id == creditDraft.id }?.status == .pending)

        // 3. Stesso draftId per entrambi i lati -> rifiuta.
        let duplicateSide = await store.markTransferPairConfirmed(
            pairId: pair.id,
            debitDraftId: debitDraft.id,
            creditDraftId: debitDraft.id,
            debitTransactionId: UUID().uuidString,
            creditTransactionId: UUID().uuidString,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 128
        )
        #expect(duplicateSide == false)

        // 4. Errore persistenza su disco -> rifiuta e ripristina lo snapshot in memoria.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let ioFailed = await store.markTransferPairConfirmed(
            pairId: pair.id,
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            debitTransactionId: UUID().uuidString,
            creditTransactionId: UUID().uuidString,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 130
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(ioFailed == false)
        let inMemoryAfterIOFail = await store.currentSnapshot()
        #expect(inMemoryAfterIOFail.transferPairs?.first { $0.id == pair.id }?.state == .fused)
        #expect(inMemoryAfterIOFail.drafts.first { $0.id == debitDraft.id }?.status == .pending)
        #expect(inMemoryAfterIOFail.drafts.first { $0.id == creditDraft.id }?.status == .pending)

        // 5. Coppia rifiutata (.rejected) -> markTransferPairConfirmed la rifiuta sempre.
        await store.rejectTransferPair(pairId: pair.id, nowEpochSeconds: now + 140)
        let rejectedConfirm = await store.markTransferPairConfirmed(
            pairId: pair.id,
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            debitTransactionId: UUID().uuidString,
            creditTransactionId: UUID().uuidString,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 150
        )
        #expect(rejectedConfirm == false)
        snap = await store.reloadFromDisk()
        #expect(snap.transferPairs?.first { $0.id == pair.id }?.state == .rejected)
        #expect(snap.drafts.first { $0.id == debitDraft.id }?.status == .pending)
        #expect(snap.drafts.first { $0.id == creditDraft.id }?.status == .pending)

        // 6. Nuova promozione valida -> conferma entrambi i lati e la coppia.
        let promotedAgain = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            nowEpochSeconds: now + 160
        ))
        let txDebitId = UUID().uuidString
        let txCreditId = UUID().uuidString
        let confirmed = await store.markTransferPairConfirmed(
            pairId: promotedAgain.id,
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            debitTransactionId: txDebitId,
            creditTransactionId: txCreditId,
            debitAccountId: debitAccId,
            creditAccountId: creditAccId,
            counterpartyKey: nil,
            nowEpochSeconds: now + 170
        )
        #expect(confirmed == true)
        snap = await store.reloadFromDisk()
        #expect(snap.transferPairs?.first { $0.id == promotedAgain.id }?.state == .confirmed)
        #expect(snap.drafts.first { $0.id == debitDraft.id }?.status == .confirmed)
        #expect(snap.drafts.first { $0.id == debitDraft.id }?.linkedTransactionId == txDebitId)
        #expect(snap.drafts.first { $0.id == creditDraft.id }?.status == .confirmed)
        #expect(snap.drafts.first { $0.id == creditDraft.id }?.linkedTransactionId == txCreditId)
    }

    @Test("confirmTransferPair gestisce KO di SwiftData, cassetta, compenso con retry e doppio fallimento auto-riparante")
    func confirmTransferPairFailureAndRecoveryPaths() async throws {
        #if DEBUG
        let originalDirty = SyncService.shared.dirtyTransactionIds
        defer { SyncService.shared.dirtyTransactionIds = originalDirty }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 300)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 50)
        context.insert(debit)
        context.insert(credit)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-pair-ko-\(UUID().uuidString)")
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
            sharedDefaults: UserDefaults(suiteName: "test.bank-pair-ko.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_070_000

        let debitDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 52,00 \(currency) verso Conto B",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let creditDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 50,00 \(currency) da Conto A",
                postedAtEpochSeconds: now + 60
            ),
            appCurrency: currency, nowEpochSeconds: now + 60, allowGenericSources: true
        ))
        let pair = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            nowEpochSeconds: now + 80
        ))
        #expect(pair.feeCents == 200)

        // 1. Fase 1 KO (cartella sola lettura prima del salvataggio) -> SwiftData mai toccato.
        var saveCalls = 0
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let phase1Fail = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 50,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: true, currency: currency, nowEpochSeconds: now + 90,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { _ in saveCalls += 1; return true }
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(phase1Fail == false)
        #expect(saveCalls == 0)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 300)
        #expect(credit.currentBalance == 50)
        #expect(model.lastConfirmationError == .rolledBack)

        // 2. Fase 2 KO (SwiftData save fallisce) -> staging scartato, nessuna scrittura, nessuna bozza confermata.
        let phase2Fail = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 50,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: true, currency: currency, nowEpochSeconds: now + 95,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { _ in false }
        )
        #expect(phase2Fail == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 300)
        #expect(credit.currentBalance == 50)
        #expect(model.lastConfirmationError == .rolledBack)
        let stagingLeftovers = (try FileManager.default.contentsOfDirectory(atPath: dir.path)).filter { $0.contains(".staging-") }
        #expect(stagingLeftovers.isEmpty)

        // 3. Fase 3 KO dopo SwiftData save riuscito -> Fase 4 compensa (rimuove 2 leg + commissione).
        var phase3Calls = 0
        let phase3RolledBack = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 50,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: true, currency: currency, nowEpochSeconds: now + 100,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                phase3Calls += 1
                let ok = ctx.safeSave()
                if phase3Calls == 1 {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                }
                return ok
            }
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(phase3RolledBack == false)
        #expect(phase3Calls == 2)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 300)
        #expect(credit.currentBalance == 50)
        #expect(model.lastConfirmationError == .rolledBack)
        let snapAfterPhase3 = await store.reloadFromDisk()
        #expect(snapAfterPhase3.transferPairs?.first { $0.id == pair.id }?.state == .fused)
        #expect(snapAfterPhase3.drafts.filter { $0.status == .pending }.count == 2)

        // 4. Fase 3 KO + compenso transitorio fallito al primo tentativo ma riuscito al retry.
        var retryCalls = 0
        let recoveredOnRetry = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 50,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: true, currency: currency, nowEpochSeconds: now + 105,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                retryCalls += 1
                if retryCalls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                if retryCalls == 2 { return false }
                return ctx.safeSave()
            }
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(recoveredOnRetry == false)
        #expect(retryCalls == 3)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)
        #expect(debit.currentBalance == 300)
        #expect(credit.currentBalance == 50)
        #expect(model.lastConfirmationError == .rolledBack)

        // 5. Doppio fallimento: Fase 3 KO + entrambi i tentativi di compenso KO ->
        //    context pulito, saldi e dirty sync coerenti, errore esplicito e auto-riparazione al reload().
        var doubleFailCalls = 0
        let doubleFailed = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 50,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: true, currency: currency, nowEpochSeconds: now + 110,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                doubleFailCalls += 1
                if doubleFailCalls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(doubleFailed == false)
        #expect(doubleFailCalls == 3)
        #expect(context.hasChanges == false)
        let committedRows = try context.fetch(FetchDescriptor<Transaction>())
        #expect(committedRows.count == 3)
        #expect(debit.currentBalance == 248)
        #expect(credit.currentBalance == 100)
        for row in committedRows {
            #expect(SyncService.shared.dirtyTransactionIds.contains(row.id))
        }
        #expect(model.lastConfirmationError == .inboxUpdatePending)
        #expect(await store.hasPendingConfirmations == true)

        // Ripristina i permessi e ricarica: la cassetta si allinea automaticamente senza duplicati.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        await model.reload()
        #expect(model.lastConfirmationError == nil)
        #expect(await store.hasPendingConfirmations == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 3)
        let healedSnap = await store.reloadFromDisk()
        #expect(healedSnap.transferPairs?.first { $0.id == pair.id }?.state == .confirmed)
        #expect(healedSnap.drafts.first { $0.id == debitDraft.id }?.status == .confirmed)
        #expect(healedSnap.drafts.first { $0.id == creditDraft.id }?.status == .confirmed)

        // 6. Coppia rifiutata (.rejected) -> confirmTransferPair restituisce false senza scrivere nulla.
        let d2 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 30,00 \(currency) verso Conto B",
                postedAtEpochSeconds: now + 500
            ),
            appCurrency: currency, nowEpochSeconds: now + 500, allowGenericSources: true
        ))
        let c2 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 30,00 \(currency) da Conto A",
                postedAtEpochSeconds: now + 560
            ),
            appCurrency: currency, nowEpochSeconds: now + 560, allowGenericSources: true
        ))
        let pair2 = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: d2.id, creditDraftId: c2.id, nowEpochSeconds: now + 580
        ))
        await model.rejectTransferPair(pairId: pair2.id, nowEpochSeconds: now + 590)
        let rejectedOk = await BankDraftConfirmationService.confirmTransferPair(
            pair2, debit: debit, credit: credit, transferAmount: 30,
            date: Date(timeIntervalSince1970: TimeInterval(now + 500)),
            currency: currency, nowEpochSeconds: now + 600,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        #expect(rejectedOk == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 3)
        #endif
    }

    @Test("confirmOwnTransfer gestisce scrittura concorrente in cassetta e doppio fallimento con auto-riparazione")
    func confirmOwnTransferConcurrentIngestAndDoubleFailureRecovery() async throws {
        #if DEBUG
        let originalDirty = SyncService.shared.dirtyTransactionIds
        defer { SyncService.shared.dirtyTransactionIds = originalDirty }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 200)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 50)
        context.insert(debit)
        context.insert(credit)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-own-e3-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let inboxURL = dir.appendingPathComponent("inbox.json")
        let store = BankInboxStore(
            fileURL: inboxURL,
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem"))
        )
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-own-e3.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_080_000

        #expect(await store.saveAccountLink(BankAccountLink(
            id: UUID(), sourceId: "banka", kind: .account, suffix: "3333",
            accountId: debit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now
        )))
        #expect(await store.saveAccountLink(BankAccountLink(
            id: UUID(), sourceId: "bankb", kind: .account, suffix: "4444",
            accountId: credit.id, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now
        )))

        // 1. Scrittura concorrente di un App Intent tra Fase 1 e Fase 3 -> nessuna bozza persa.
        let out1 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 20,00 \(currency) dal tuo conto ••••3333. Giroconto. TRN: GH12345678901",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let in1 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 20,00 \(currency) sul tuo conto ••••4444. TRN: GH12345678901",
                postedAtEpochSeconds: now + 30
            ),
            appCurrency: currency, nowEpochSeconds: now + 30, allowGenericSources: true
        ))
        let concurrentDraftId = UUID().uuidString
        let okConcurrent = await BankDraftConfirmationService.confirmOwnTransfer(
            out1, amount: 20, date: Date(timeIntervalSince1970: TimeInterval(now)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                let saved = ctx.safeSave()
                // Simula un App Intent che scrive una nuova bozza su disco tra Fase 1 e Fase 3.
                if let data = try? Data(contentsOf: inboxURL),
                   var diskSnap = try? JSONDecoder().decode(BankInboxSnapshot.self, from: data) {
                    let extraItem = BankDraftItem(
                        id: concurrentDraftId, status: .pending, channel: .iosNotification,
                        sourceId: "banka", sourceLabel: "Bank A", direction: .out, kind: .cardPayment,
                        amountCents: 999, currency: currency, last4: nil,
                        rawMerchant: "Bar", cleanedMerchant: "Bar", merchantKey: "bar",
                        displayName: "Bar", suggestedCategory: nil, suggestedAccountId: nil,
                        eventAtEpochSeconds: now + 45, createdAtEpochSeconds: now + 45,
                        resolvedAtEpochSeconds: nil, preauthSuspect: false, isFromSms: false,
                        foreignCurrencyNotice: nil, fingerprint: nil, duplicateCount: 0,
                        possibleDuplicateOfId: nil, linkedTransactionId: nil, existingMatchDismissed: nil
                    )
                    diskSnap.drafts.append(extraItem)
                    if let updated = try? JSONEncoder().encode(diskSnap) {
                        try? updated.write(to: inboxURL, options: .atomic)
                    }
                }
                return saved
            }
        )
        #expect(okConcurrent == true)
        let afterConcurrent = await store.reloadFromDisk()
        #expect(afterConcurrent.drafts.first { $0.id == out1.id }?.status == .confirmed)
        #expect(afterConcurrent.drafts.first { $0.id == in1.id }?.status == .confirmed)
        #expect(afterConcurrent.drafts.first { $0.id == concurrentDraftId }?.status == .pending)

        // 2. Doppio fallimento (Fase 3 KO + compenso KO) -> rollback context, errore esplicito e auto-riparazione.
        let out2 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 35,00 \(currency) dal tuo conto ••••3333. Giroconto. TRN: IJ12345678902",
                postedAtEpochSeconds: now + 300
            ),
            appCurrency: currency, nowEpochSeconds: now + 300, allowGenericSources: true
        ))
        let in2 = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 35,00 \(currency) sul tuo conto ••••4444. TRN: IJ12345678902",
                postedAtEpochSeconds: now + 330
            ),
            appCurrency: currency, nowEpochSeconds: now + 330, allowGenericSources: true
        ))
        var calls = 0
        let doubleFail = await BankDraftConfirmationService.confirmOwnTransfer(
            out2, amount: 35, date: Date(timeIntervalSince1970: TimeInterval(now + 300)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                calls += 1
                if calls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(doubleFail == false)
        #expect(calls == 3)
        #expect(context.hasChanges == false)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 4)
        #expect(debit.currentBalance == 145)
        #expect(credit.currentBalance == 105)
        #expect(model.lastConfirmationError == .inboxUpdatePending)
        #expect(await store.hasPendingConfirmations == true)

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        await model.reload()
        #expect(model.lastConfirmationError == nil)
        #expect(await store.hasPendingConfirmations == false)
        let healed = await store.reloadFromDisk()
        #expect(healed.drafts.first { $0.id == out2.id }?.status == .confirmed)
        #expect(healed.drafts.first { $0.id == in2.id }?.status == .confirmed)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 4)
        #endif
    }

    @Test("T10 convertSingleSideToTransfer: ripristino sicuro con dirty sync, protezione SyncBaseline e doppio fallimento")
    func convertSingleSideRollbackSyncAndDoubleFailureRecovery() async throws {
        #if DEBUG
        let originalDirty = SyncService.shared.dirtyTransactionIds
        defer { SyncService.shared.dirtyTransactionIds = originalDirty }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 200)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 50)
        context.insert(debit)
        context.insert(credit)

        let originalDate = Date(timeIntervalSince1970: 1_796_090_000)
        let originalCreatedAt = Date(timeIntervalSince1970: 1_796_089_500)
        let original = Transaction(
            name: "Bonifico originale", amount: 25, type: .uscita,
            category: "Altro", categoryIcon: "tag",
            date: originalDate, isDone: true, isFixed: true,
            notes: "nota preservata", account: debit
        )
        original.createdAt = originalCreatedAt
        context.insert(original)
        try context.save()
        let originalId = original.id

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-t10-e3-\(UUID().uuidString)")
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
            sharedDefaults: UserDefaults(suiteName: "test.bank-t10-e3.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_090_300

        let convertDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 25,00 \(currency) sul conto ••••2222 da Matteo",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))

        // 1. Fase 1 KO (cassetta sola lettura) -> SwiftData non viene mai toccato, original mai cancellato.
        var phase1SaveCalls = 0
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let phase1Token = await BankDraftConfirmationService.convertSingleSideToTransfer(
            convertDraft, existingTransaction: original, debit: debit, credit: credit,
            nowEpochSeconds: now, context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { _ in phase1SaveCalls += 1; return true }
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(phase1Token == nil)
        #expect(phase1SaveCalls == 0)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 1)
        #expect(model.lastConfirmationError == .conversionRolledBack)

        // 2. Fase 2 KO (SwiftData save fallisce) -> original intatto, staging scartato.
        let phase2Token = await BankDraftConfirmationService.convertSingleSideToTransfer(
            convertDraft, existingTransaction: original, debit: debit, credit: credit,
            nowEpochSeconds: now, context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { _ in false }
        )
        #expect(phase2Token == nil)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 1)
        #expect(model.lastConfirmationError == .conversionRolledBack)

        // 3. Fase 3 KO dopo Fase 2 OK -> Fase 4 ripristina original con tutti i campi e lo marca dirty in SyncService.
        SyncService.shared.dirtyTransactionIds.remove(originalId)
        var phase3Calls = 0
        let phase3Token = await BankDraftConfirmationService.convertSingleSideToTransfer(
            convertDraft, existingTransaction: original, debit: debit, credit: credit,
            nowEpochSeconds: now, context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                phase3Calls += 1
                let ok = ctx.safeSave()
                if phase3Calls == 1 {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                }
                return ok
            }
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(phase3Token == nil)
        #expect(phase3Calls == 2)
        #expect(model.lastConfirmationError == .conversionRolledBack)

        let rowsAfterRestore = try context.fetch(FetchDescriptor<Transaction>())
        #expect(rowsAfterRestore.count == 1)
        let restored = try #require(rowsAfterRestore.first { $0.id == originalId })
        #expect(restored.isTransfer == false)
        #expect(restored.name == "Bonifico originale")
        #expect(restored.amount == 25)
        #expect(restored.isFixed == true)
        #expect(restored.notes == "nota preservata")
        #expect(restored.createdAt == originalCreatedAt)
        #expect(restored.account?.id == debit.id)
        #expect(debit.currentBalance == 175)
        #expect(credit.currentBalance == 50)
        // Verifica sync: nessun tombstone per Transaction in SyncService, ma restored.id è marcato dirty
        // così né un pull né un push (anche se un push intermedio avesse rimosso originalId dal server) possono perderlo.
        #expect(SyncService.shared.dirtyTransactionIds.contains(originalId))
        let planStillRemote = SyncBaseline.plan(
            local: [originalId], remote: [originalId], base: [originalId],
            dirty: SyncService.shared.dirtyTransactionIds, fullUpsert: false
        )
        #expect(planStillRemote.deleteRemote.isEmpty)
        #expect(planStillRemote.newBase.contains(originalId))
        let planAfterInterimRemoteDelete = SyncBaseline.plan(
            local: [originalId], remote: [], base: [],
            dirty: SyncService.shared.dirtyTransactionIds, fullUpsert: false
        )
        #expect(planAfterInterimRemoteDelete.deleteRemote.isEmpty)
        #expect(planAfterInterimRemoteDelete.deletedElsewhere.isEmpty)
        #expect(planAfterInterimRemoteDelete.upload.contains(originalId))
        #expect(planAfterInterimRemoteDelete.newBase.contains(originalId))

        // 4. Doppio fallimento su T10 (Fase 3 KO + compenso KO) -> context pulito, leg dirty, auto-riparazione su reload().
        var doubleFailCalls = 0
        let doubleFailToken = await BankDraftConfirmationService.convertSingleSideToTransfer(
            convertDraft, existingTransaction: restored, debit: debit, credit: credit,
            nowEpochSeconds: now, context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                doubleFailCalls += 1
                if doubleFailCalls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(doubleFailToken == nil)
        #expect(doubleFailCalls == 3)
        #expect(context.hasChanges == false)
        let rowsAfterDoubleFail = try context.fetch(FetchDescriptor<Transaction>())
        #expect(rowsAfterDoubleFail.count == 2)
        #expect(rowsAfterDoubleFail.allSatisfy { $0.isTransfer })
        #expect(debit.currentBalance == 175)
        #expect(credit.currentBalance == 75)
        for leg in rowsAfterDoubleFail {
            #expect(SyncService.shared.dirtyTransactionIds.contains(leg.id))
        }
        #expect(model.lastConfirmationError == .inboxUpdatePending)
        #expect(await store.hasPendingConfirmations == true)

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        await model.reload()
        #expect(model.lastConfirmationError == nil)
        #expect(await store.hasPendingConfirmations == false)
        let healedDraft = try #require((await store.reloadFromDisk()).drafts.first { $0.id == convertDraft.id })
        #expect(healedDraft.status == .confirmed)
        #expect(healedDraft.linkedTransactionId != nil)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)
        #endif
    }

    @Test("Pulizia file di staging orfani: rimuove vecchi >10 min su init/reload senza toccare conferme attive")
    func orphanStagingCleanupOnInitAndReload() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-staging-cleanup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxURL = dir.appendingPathComponent("bank-inbox-v1.json")
        let oldOrphanURL = dir.appendingPathComponent("bank-inbox-v1.staging-\(UUID().uuidString).tmp")
        let recentStagingURL = dir.appendingPathComponent("bank-inbox-v1.staging-\(UUID().uuidString).tmp")
        let unrelatedTmpURL = dir.appendingPathComponent("other-file.tmp")

        try Data("{}".utf8).write(to: oldOrphanURL)
        try Data("{}".utf8).write(to: recentStagingURL)
        try Data("keep".utf8).write(to: unrelatedTmpURL)
        let elevenMinutesAgo = Date().addingTimeInterval(-11 * 60)
        let oneMinuteAgo = Date().addingTimeInterval(-60)
        try FileManager.default.setAttributes([.modificationDate: elevenMinutesAgo], ofItemAtPath: oldOrphanURL.path)
        try FileManager.default.setAttributes([.modificationDate: oneMinuteAgo], ofItemAtPath: recentStagingURL.path)
        try FileManager.default.setAttributes([.modificationDate: elevenMinutesAgo], ofItemAtPath: unrelatedTmpURL.path)

        // 1. All'init lo store elimina l'orfano >10 min ma preserva il file recente e i file non-staging.
        let store = BankInboxStore(
            fileURL: inboxURL,
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem"))
        )
        #expect(!FileManager.default.fileExists(atPath: oldOrphanURL.path))
        #expect(FileManager.default.fileExists(atPath: recentStagingURL.path))
        #expect(FileManager.default.fileExists(atPath: unrelatedTmpURL.path))

        // 2. Su reloadFromDisk() un orfano vecchio viene rimosso, mentre lo staging di una conferma attiva
        //    nello stesso processo non viene mai toccato (neanche se retrodatato >10 min).
        let now: Int64 = 1_796_100_000
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let draft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 15,00 \(currency) da Matteo",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let prepared = await store.prepareStagedCommit(.singleDraft(
            draftId: draft.id,
            linkedTransactionId: UUID().uuidString,
            nowEpochSeconds: now
        ))
        guard case .staged(let staged) = prepared else {
            Issue.record("Expected staged commit")
            return
        }
        try FileManager.default.setAttributes([.modificationDate: elevenMinutesAgo], ofItemAtPath: staged.stagingURL.path)

        let secondOrphanURL = dir.appendingPathComponent("bank-inbox-v1.staging-\(UUID().uuidString).tmp")
        try Data("{}".utf8).write(to: secondOrphanURL)
        try FileManager.default.setAttributes([.modificationDate: elevenMinutesAgo], ofItemAtPath: secondOrphanURL.path)

        _ = await store.reloadFromDisk()
        #expect(!FileManager.default.fileExists(atPath: secondOrphanURL.path))
        #expect(FileManager.default.fileExists(atPath: staged.stagingURL.path))

        // Anche un secondo init sullo stesso percorso nello stesso processo non tocca lo staging attivo.
        _ = BankInboxStore(
            fileURL: inboxURL,
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem2"))
        )
        #expect(FileManager.default.fileExists(atPath: staged.stagingURL.path))

        // La conferma attiva completa regolarmente e rimuove il file di staging.
        let commitResult = await store.commitStagedCommit(staged)
        #expect(commitResult == .committed)
        #expect(!FileManager.default.fileExists(atPath: staged.stagingURL.path))
        #expect(!BankInboxStore.isActiveStaging(staged.stagingURL))
    }

    @Test("flushPendingConfirmations verifica i movimenti in SwiftData e scarta voci se l'utente li ha cancellati")
    func flushPendingConfirmationsDropsDeletedTransactionsAndLeavesDraftPending() async throws {
        #if DEBUG
        let originalDirty = SyncService.shared.dirtyTransactionIds
        defer { SyncService.shared.dirtyTransactionIds = originalDirty }

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 500)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 100)
        context.insert(debit)
        context.insert(credit)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-flush-deleted-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let store = BankInboxStore(
            fileURL: dir.appendingPathComponent("bank-inbox-v1.json"),
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem"))
        )
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-flush-deleted.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_110_000

        // Caso A: transferPair -> doppio fallimento -> utente cancella il giroconto -> reload() scarta e lascia pending -> riconferma ripara.
        let dPair = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 40,00 \(currency) verso Conto B",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let cPair = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 40,00 \(currency) da Conto A",
                postedAtEpochSeconds: now + 30
            ),
            appCurrency: currency, nowEpochSeconds: now + 30, allowGenericSources: true
        ))
        let pair = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: dPair.id, creditDraftId: cPair.id, nowEpochSeconds: now + 40
        ))
        var pairCalls = 0
        let pairDoubleFail = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 40,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: false, currency: currency, nowEpochSeconds: now + 50,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                pairCalls += 1
                if pairCalls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(pairDoubleFail == false)
        #expect(await store.hasPendingConfirmations == true)
        #expect(model.lastConfirmationError == .inboxUpdatePending)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)

        // Se la validazione è temporaneamente non disponibile, la voce resta in coda e la bozza resta pending.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        let unavailableResolved = await store.flushPendingConfirmations { _ in .unavailable }
        #expect(unavailableResolved == 0)
        #expect(await store.hasPendingConfirmations == true)

        // L'utente cancella nel frattempo i movimenti creati dal giroconto.
        for tx in try context.fetch(FetchDescriptor<Transaction>()) {
            context.delete(tx)
        }
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 0)

        await model.reload()
        #expect(await store.hasPendingConfirmations == false)
        #expect(model.lastConfirmationError == nil)
        let snapAfterDelete = await store.reloadFromDisk()
        #expect(snapAfterDelete.drafts.first { $0.id == dPair.id }?.status == .pending)
        #expect(snapAfterDelete.drafts.first { $0.id == dPair.id }?.linkedTransactionId == nil)
        #expect(snapAfterDelete.drafts.first { $0.id == cPair.id }?.status == .pending)
        #expect(snapAfterDelete.drafts.first { $0.id == cPair.id }?.linkedTransactionId == nil)
        #expect(snapAfterDelete.transferPairs?.first { $0.id == pair.id }?.state == .fused)

        // Riconfermando si ripara tutto normalmente.
        let reconfirmed = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 40,
            date: Date(timeIntervalSince1970: TimeInterval(now)),
            recordFeeAsExpense: false, currency: currency, nowEpochSeconds: now + 90,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        #expect(reconfirmed == true)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)
        let snapAfterReconfirm = await store.reloadFromDisk()
        #expect(snapAfterReconfirm.drafts.first { $0.id == dPair.id }?.status == .confirmed)
        #expect(snapAfterReconfirm.drafts.first { $0.id == cPair.id }?.status == .confirmed)

        // Caso B: ownTransfer -> doppio fallimento -> utente cancella anche un solo lato -> reload() scarta e lascia pending.
        let ownDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 60,00 \(currency). Giroconto. TRN: ZX99999999901",
                postedAtEpochSeconds: now + 200
            ),
            appCurrency: currency, nowEpochSeconds: now + 200, allowGenericSources: true
        ))
        var ownCalls = 0
        let ownDoubleFail = await BankDraftConfirmationService.confirmOwnTransfer(
            ownDraft, amount: 60, date: Date(timeIntervalSince1970: TimeInterval(now + 200)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                ownCalls += 1
                if ownCalls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(ownDoubleFail == false)
        #expect(await store.hasPendingConfirmations == true)
        // Elimina solo il lato credit del giroconto ownTransfer (amount == 60, entrata).
        let ownCreditLeg = try #require((try context.fetch(FetchDescriptor<Transaction>())).first {
            $0.amount == 60 && $0.transactionType == .entrata
        })
        context.delete(ownCreditLeg)
        try context.save()
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)

        await model.reload(context: context)
        #expect(await store.hasPendingConfirmations == false)
        #expect(model.lastConfirmationError == nil)
        let ownAfterDelete = try #require((await store.reloadFromDisk()).drafts.first { $0.id == ownDraft.id })
        #expect(ownAfterDelete.status == .pending)
        #expect(ownAfterDelete.linkedTransactionId == nil)

        // Caso C: T10 convertSingleSideToTransfer -> doppio fallimento -> utente cancella i leg -> reload() scarta e lascia pending.
        let origTx = Transaction(
            name: "Spesa convertibile", amount: 18, type: .uscita,
            category: "Altro", categoryIcon: "tag",
            date: Date(timeIntervalSince1970: TimeInterval(now + 400)), isDone: true,
            notes: "", account: debit
        )
        context.insert(origTx)
        try context.save()
        let t10Draft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 18,00 \(currency) da Matteo",
                postedAtEpochSeconds: now + 410
            ),
            appCurrency: currency, nowEpochSeconds: now + 410, allowGenericSources: true
        ))
        var t10Calls = 0
        let t10DoubleFail = await BankDraftConfirmationService.convertSingleSideToTransfer(
            t10Draft, existingTransaction: origTx, debit: debit, credit: credit,
            nowEpochSeconds: now + 420, context: context, viewModel: model, entitlementStore: entitlement,
            saveContext: { ctx in
                t10Calls += 1
                if t10Calls == 1 {
                    let ok = ctx.safeSave()
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
                    return ok
                }
                return false
            }
        )
        #expect(t10DoubleFail == nil)
        #expect(await store.hasPendingConfirmations == true)
        for tx in try context.fetch(FetchDescriptor<Transaction>()) where tx.amount == 18 {
            context.delete(tx)
        }
        try context.save()
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)

        await model.reload(context: context)
        #expect(await store.hasPendingConfirmations == false)
        #expect(model.lastConfirmationError == nil)
        let t10AfterDelete = try #require((await store.reloadFromDisk()).drafts.first { $0.id == t10Draft.id })
        #expect(t10AfterDelete.status == .pending)
        #expect(t10AfterDelete.linkedTransactionId == nil)
        #endif
    }

    @Test("Errore I/O con giroconto già esistente (createdNew=false) segnala existingTransferInboxUpdateFailed e non rolledBack")
    func existingTransferIoFailureDistinguishesErrorMessage() async throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let debit = Account(name: "Origine", type: .conto, initialBalance: 300)
        let credit = Account(name: "Destinazione", type: .conto, initialBalance: 50)
        context.insert(debit)
        context.insert(credit)
        try context.save()

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-existing-io-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let store = BankInboxStore(
            fileURL: dir.appendingPathComponent("bank-inbox-v1.json"),
            profilesProvider: { [] },
            memoryService: MemoryService(directoryURL: dir.appendingPathComponent("mem"))
        )
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-existing-io.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let now: Int64 = 1_796_120_000

        // 1. confirmOwnTransfer con giroconto già registrato (secondo avviso collegato) e cassetta in sola lettura.
        let outDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 45,00 \(currency). Giroconto. TRN: EX12345678901",
                postedAtEpochSeconds: now
            ),
            appCurrency: currency, nowEpochSeconds: now, allowGenericSources: true
        ))
        let firstOk = await BankDraftConfirmationService.confirmOwnTransfer(
            outDraft, amount: 45, date: Date(timeIntervalSince1970: TimeInterval(now)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        #expect(firstOk == true)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)

        let inDraft = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 45,00 \(currency). TRN: EX12345678901",
                postedAtEpochSeconds: now + 60
            ),
            appCurrency: currency, nowEpochSeconds: now + 60, allowGenericSources: true
        ))

        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let linkFail = await BankDraftConfirmationService.confirmOwnTransfer(
            inDraft, amount: 45, date: Date(timeIntervalSince1970: TimeInterval(now + 60)),
            debit: debit, credit: credit, currency: currency,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(linkFail == false)
        #expect(model.lastConfirmationError == .existingTransferInboxUpdateFailed)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 2)

        // 2. confirmTransferPair con movimenti già esistenti (idempotenza) e cassetta in sola lettura.
        let dPair = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "banka", sourceLabel: "Bank A",
                title: "Bonifico", subtitle: "",
                body: "Bonifico inviato 22,00 \(currency) verso Conto B",
                postedAtEpochSeconds: now + 300
            ),
            appCurrency: currency, nowEpochSeconds: now + 300, allowGenericSources: true
        ))
        let cPair = try #require(await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification, sourceId: "bankb", sourceLabel: "Bank B",
                title: "Bonifico", subtitle: "",
                body: "Bonifico ricevuto 22,00 \(currency) da Conto A",
                postedAtEpochSeconds: now + 330
            ),
            appCurrency: currency, nowEpochSeconds: now + 330, allowGenericSources: true
        ))
        let pair = try #require(await store.promoteDraftsAsTransferPair(
            debitDraftId: dPair.id, creditDraftId: cPair.id, nowEpochSeconds: now + 340
        ))
        let group = BankTransferPairing.pairGroupID(
            pair: pair, debitDraft: dPair, creditDraft: cPair, debitAccountId: debit.id, creditAccountId: credit.id
        )
        let preDebit = Transaction(
            name: TransferPresentation.defaultStoredTitle, amount: 22, type: .uscita,
            category: "Giroconto", categoryIcon: "arrow.left.arrow.right",
            date: Date(timeIntervalSince1970: TimeInterval(now + 300)),
            isTransfer: true, transferGroupId: group.uuidString, account: debit
        )
        preDebit.id = BankTransferDraft.legID(group, credit: false)
        let preCredit = Transaction(
            name: TransferPresentation.defaultStoredTitle, amount: 22, type: .entrata,
            category: "Giroconto", categoryIcon: "arrow.left.arrow.right",
            date: Date(timeIntervalSince1970: TimeInterval(now + 300)),
            isTransfer: true, transferGroupId: group.uuidString, account: credit
        )
        preCredit.id = BankTransferDraft.legID(group, credit: true)
        context.insert(preDebit)
        context.insert(preCredit)
        try context.save()

        model.clearConfirmationError()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        let pairExistingFail = await BankDraftConfirmationService.confirmTransferPair(
            pair, debit: debit, credit: credit, transferAmount: 22,
            date: Date(timeIntervalSince1970: TimeInterval(now + 300)),
            recordFeeAsExpense: false, currency: currency, nowEpochSeconds: now + 360,
            context: context, viewModel: model, entitlementStore: entitlement
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        #expect(pairExistingFail == false)
        #expect(model.lastConfirmationError == .existingTransferInboxUpdateFailed)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 4)
        #endif
    }

    @Test("Chiavi di errore conferma giroconto presenti e complete nelle 7 lingue")
    func transferErrorLocalizationKeys() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let requiredKeys = Array(Set(
            ["bank_notif_transfer_error_title", "bank_notif_transfer_review", "bank_notif_transfer_inbox_pending",
             "bank_notif_transfer_existing_inbox_error", "bank_notif_transfer_convert_rolled_back"]
            + BankTransferConfirmationError.allCases.map(\.localizationKey)
        )).sorted()
        for lang in languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let data = try Data(contentsOf: url)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
            let dict = try #require(plist, "Invalid strings file for \(lang)")
            for key in requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing key \(key) in \(lang)")
            }
        }
    }
}
