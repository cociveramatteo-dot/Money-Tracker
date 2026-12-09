import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("BankInboxStore iOS Storage, Dedup, S-83n Memory & Recovery (S-83d)")
struct BankInboxStoreTests {
    private func loadProfiles() throws -> [BankProfile] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json")
        return try JSONDecoder().decode(BankProfilesFile.self, from: Data(contentsOf: url)).profiles
    }

    @Test("Ingest, delivery dedup, S-83n merchant memory, card link and corrupt JSON recovery")
    func fullStoreLifecycle() async throws {
        let profiles = try loadProfiles()
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-inbox-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let fileURL = tmpDir.appendingPathComponent("bank-inbox-v1.json")

        let store = BankInboxStore(fileURL: fileURL, profilesProvider: { profiles })
        await store.setEnabled(true)

        let env = BankNotificationEnvelope(
            channel: .iosNotification,
            sourceId: "unicredit",
            sourceLabel: "UniCredit",
            title: "Pagamento carta",
            subtitle: "",
            body: "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
            postedAtEpochSeconds: 1_796_047_500,
            deliveryIdentity: "delivery-1"
        )
        let d1 = await store.ingest(envelope: env, nowEpochSeconds: 1_796_047_500, allowGenericSources: true)
        #expect(d1 != nil)
        #expect(d1?.amountCents == 450)
        #expect(d1?.last4 == "2813")

        // A replay of this delivery increments duplicateCount without creating a second draft.
        let d2 = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification,
                sourceId: "unicredit",
                sourceLabel: "UniCredit",
                title: "Pagamento carta",
                subtitle: "",
                body: "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
                postedAtEpochSeconds: 1_796_047_620,
                deliveryIdentity: "delivery-1"
            ),
            nowEpochSeconds: 1_796_047_620, allowGenericSources: true
        )
        #expect(d2 == nil)
        let snapAfterDup = await store.currentSnapshot()
        #expect(snapAfterDup.activeDrafts.count == 1)
        #expect(snapAfterDup.activeDrafts.first?.duplicateCount == 1)

        // Confirm + learn S-83n merchant memory + CardLink
        await store.markConfirmed(
            draftId: d1!.id,
            linkedTransactionId: "tx-1",
            rememberAccountSource: ("unicredit", "2813"),
            accountId: "acc-main",
            learnMerchant: ("Bar Nnao Mm", "Bar", "Caffè & Bar"),
            nowEpochSeconds: 1_796_047_700
        )

        // Subsequent notification from same merchant applies custom name, category and account link
        let d3 = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification,
                sourceId: "unicredit",
                sourceLabel: "UniCredit",
                title: "Pagamento carta",
                subtitle: "",
                body: "Pagamento di 2,80 € carta ***2813 presso BAR NNAO MM",
                postedAtEpochSeconds: 1_796_060_000
            ),
            nowEpochSeconds: 1_796_060_000, allowGenericSources: true
        )
        #expect(d3?.displayName == "Bar")
        #expect(d3?.suggestedCategory == "Caffè & Bar")
        #expect(d3?.suggestedAccountId == "acc-main")

        let linked = try #require(d3)
        await store.markConfirmed(
            draftId: linked.id,
            linkedTransactionId: "tx-2",
            rememberAccountSource: ("unicredit", nil),
            accountId: "acc-main",
            learnMerchant: nil,
            nowEpochSeconds: 1_796_060_100
        )
        let missingCard = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification,
                sourceId: "unicredit",
                sourceLabel: "UniCredit",
                title: "Pagamento carta",
                subtitle: "",
                body: "Pagamento di 3,60 € presso BAR NNAO MM",
                postedAtEpochSeconds: 1_796_060_700
            ),
            nowEpochSeconds: 1_796_060_700, allowGenericSources: true
        )
        let noCardDraft = try #require(missingCard)
        #expect(noCardDraft.last4 == nil)
        #expect(noCardDraft.suggestedAccountId == nil)

        let otherCard = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification,
                sourceId: "unicredit",
                sourceLabel: "UniCredit",
                title: "Pagamento carta",
                subtitle: "",
                body: "Pagamento di 3,80 € carta ***6344 presso BAR NNAO MM",
                postedAtEpochSeconds: 1_796_060_800
            ),
            nowEpochSeconds: 1_796_060_800, allowGenericSources: true
        )
        let cardDraft = try #require(otherCard)
        #expect(cardDraft.last4 == "6344")
        #expect(cardDraft.suggestedAccountId == nil)

        // Corrupt file recovery moves broken file to .corrupt
        try Data("{corrupt".utf8).write(to: fileURL)
        let recovered = BankInboxStore(fileURL: fileURL, profilesProvider: { profiles })
        let recSnap = await recovered.currentSnapshot()
        #expect(recSnap.drafts.isEmpty)
        #expect(FileManager.default.fileExists(atPath: fileURL.appendingPathExtension("corrupt").path))
    }

    @Test("Equal purchases remain separate and authorizations reconcile only by reference")
    func deliveryAndAuthorizationLifecycle() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-lifecycle-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("bank-inbox-v1.json")
        let store = BankInboxStore(fileURL: url, profilesProvider: { [] })
        await store.setEnabled(true)
        let now: Int64 = 1_796_047_500
        func notification(_ body: String, _ offset: Int64, source: String = "bank", delivery: String? = nil) -> BankNotificationEnvelope {
            BankNotificationEnvelope(channel: .iosNotification, sourceId: source, sourceLabel: "Banca",
                                     title: "Carta", subtitle: "", body: body,
                                     postedAtEpochSeconds: now + offset, deliveryIdentity: delivery)
        }

        let purchase = "Pagamento 5,00 EUR carta ***2813 presso BAR ROSSI"
        let one = await store.ingest(envelope: notification(purchase, 301), nowEpochSeconds: now, allowGenericSources: true)
        let two = await store.ingest(envelope: notification(purchase, 299), nowEpochSeconds: now + 20, allowGenericSources: true)
        let first = try #require(one)
        let second = try #require(two)
        #expect(first.id != second.id)
        #expect(second.possibleDuplicateOfId == first.id)

        let holdText = "Preautorizzazione pagamento 100,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345"
        let hold = await store.ingest(envelope: notification(holdText, 30, delivery: "key"), nowEpochSeconds: now + 30, allowGenericSources: true)
        let waiting = try #require(hold)
        #expect(waiting.awaitsSettlement == true)
        let holdReplay = await store.ingest(envelope: notification(holdText, 31), nowEpochSeconds: now + 31, allowGenericSources: true)
        #expect(holdReplay == nil)
        let sameReferenceRefund = await store.ingest(
            envelope: notification("Rimborso 17,00 EUR; importo contabilizzato; ID operazione ABC-12345", 32),
            nowEpochSeconds: now + 32, allowGenericSources: true
        )
        #expect(sameReferenceRefund?.direction == .in)
        #expect(sameReferenceRefund?.id != waiting.id)
        #expect(await store.currentSnapshot().activeDrafts.contains { $0.id == waiting.id && $0.awaitsSettlement == true })
        await store.markConfirmed(draftId: waiting.id, linkedTransactionId: "should-not-save", nowEpochSeconds: now + 30)
        #expect(await store.currentSnapshot().activeDrafts.contains { $0.id == waiting.id })

        let authentication = "Preautorizzazione rilasciata; ID operazione ABC-12345; OTP 654321"
        _ = await store.ingest(envelope: notification(authentication, 35), nowEpochSeconds: now + 35, allowGenericSources: true)
        #expect(await store.currentSnapshot().activeDrafts.contains { $0.id == waiting.id && $0.awaitsSettlement == true })

        let postedText = "Pagamento contabilizzato 83,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345"
        let foreign = await store.ingest(envelope: notification(postedText, 40, source: "other-bank"), nowEpochSeconds: now + 40, allowGenericSources: true)
        #expect(foreign?.id != waiting.id)
        #expect(await store.currentSnapshot().activeDrafts.contains { $0.id == waiting.id })
        let posted = await store.ingest(envelope: notification(postedText, 60, delivery: "key"), nowEpochSeconds: now + 60, allowGenericSources: true)
        #expect(posted?.id == waiting.id)
        #expect(posted?.amountCents == 8300)
        #expect(posted?.awaitsSettlement != true)
        let late = await store.ingest(envelope: notification(holdText, 50), nowEpochSeconds: now + 65, allowGenericSources: true)
        #expect(late == nil)

        let otherHold = await store.ingest(
            envelope: notification(holdText.replacingOccurrences(of: "ABC-12345", with: "DEF-34567"), 70),
            nowEpochSeconds: now + 70, allowGenericSources: true
        )
        let otherID = try #require(otherHold).id
        let release = await store.ingest(
            envelope: notification("Preautorizzazione rilasciata 100,00 EUR; ID operazione DEF-34567", 80),
            nowEpochSeconds: now + 80, allowGenericSources: true
        )
        #expect(release == nil)
        #expect(await store.currentSnapshot().drafts.first { $0.id == otherID }?.status == .dismissed)
        let refund = await store.ingest(
            envelope: notification("Rimborso 17,00 EUR presso HOTEL ROSSI", 90), nowEpochSeconds: now + 90, allowGenericSources: true
        )
        #expect(refund?.direction == .in)
        #expect(refund?.amountCents == 1700)

        let refundFirst = await store.ingest(
            envelope: notification("Rimborso 17,00 EUR; importo contabilizzato; ID operazione XYZ-12345", 91),
            nowEpochSeconds: now + 91, allowGenericSources: true
        )
        let holdAfterRefund = await store.ingest(
            envelope: notification(holdText.replacingOccurrences(of: "ABC-12345", with: "XYZ-12345"), 92),
            nowEpochSeconds: now + 92, allowGenericSources: true
        )
        #expect(refundFirst?.direction == .in)
        #expect(holdAfterRefund?.awaitsSettlement == true)

        _ = await store.ingest(
            envelope: notification("Preautorizzazione rilasciata 100,00 EUR; ID operazione MNO-34567", 93),
            nowEpochSeconds: now + 93, allowGenericSources: true
        )
        let restarted = BankInboxStore(fileURL: url, profilesProvider: { [] })
        let holdAfterRelease = await restarted.ingest(
            envelope: notification(holdText.replacingOccurrences(of: "ABC-12345", with: "MNO-34567"), 92),
            nowEpochSeconds: now + 94, allowGenericSources: true
        )
        #expect(holdAfterRelease == nil)

        let releaseDifferentCard = "Preautorizzazione rilasciata 100,00 EUR carta ***1111; ID operazione OPP-34567"
        _ = await restarted.ingest(envelope: notification(releaseDifferentCard, 100), nowEpochSeconds: now + 100, allowGenericSources: true)
        let otherCardHold = await restarted.ingest(
            envelope: notification("Preautorizzazione pagamento 100,00 EUR carta ***2222; ID operazione OPP-34567", 101),
            nowEpochSeconds: now + 101, allowGenericSources: true
        )
        let otherCardDraft = try #require(otherCardHold)
        _ = await restarted.ingest(envelope: notification(releaseDifferentCard, 102), nowEpochSeconds: now + 102, allowGenericSources: true)
        #expect(await restarted.currentSnapshot().activeDrafts.contains { $0.id == otherCardDraft.id })
    }

    @MainActor
    @Test("Confirmation recovers a committed row without inserting it a second time")
    func interruptedConfirmationRecovery() async throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let account = Account(name: "Conto prova", type: .conto, initialBalance: 0)
        context.insert(account)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-confirmation-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-confirmation.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let envelope = BankNotificationEnvelope(channel: .iosNotification, sourceId: "bank", sourceLabel: "Banca",
                                               title: "Carta", subtitle: "", body: "Pagamento 5,00 EUR presso BAR ROSSI",
                                               postedAtEpochSeconds: 1_796_047_500)
        let ingested = await store.ingest(envelope: envelope, allowGenericSources: true)
        let draft = try #require(ingested)

        let recovered = Transaction(name: "Nome già salvato", amount: 5, type: .uscita, account: account)
        recovered.id = try #require(UUID(uuidString: draft.id))
        context.insert(recovered)
        try context.save()

        func confirm() async -> Transaction? {
            await BankDraftConfirmationService.confirmDraft(
                draft, name: "Secondo nome", amount: 8, direction: .out, categoryName: "Altro",
                date: Date(), account: account, rememberAccount: true, rememberMerchant: true,
                categories: [], context: context, viewModel: model, entitlementStore: entitlement
            )
        }

        #expect(await confirm()?.id == recovered.id)
        #expect(await confirm() == nil)
        let saved = try context.fetch(FetchDescriptor<Transaction>())
        #expect(saved.count == 1)
        #expect(saved.first?.name == "Nome già salvato")
        #expect(saved.first?.amount == 5)
        let snapshot = await store.currentSnapshot()
        #expect(snapshot.drafts.first?.status == .confirmed)
        #expect(snapshot.merchantMemory.isEmpty)
        #endif
    }


    @MainActor
    @Test("An amount captured in the previous currency requires a new amount to confirm")
    func currencyChangeRequiresExplicitAmount() async throws {
        #if DEBUG
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let account = Account(name: "Conto valuta", type: .conto, initialBalance: 0)
        context.insert(account)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bank-currency-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = BankInboxStore(fileURL: dir.appendingPathComponent("inbox.json"), profilesProvider: { [] })
        let model = BankInboxViewModel(store: store)
        let entitlement = EntitlementStore(
            cacheStore: InMemoryStoreCache(),
            sharedDefaults: UserDefaults(suiteName: "test.bank-currency.\(UUID().uuidString)")
        )
        entitlement.setDebugForceAccess("full")
        let current = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let previous = current.caseInsensitiveCompare("CAD") == .orderedSame ? "USD" : "CAD"
        let envelope = BankNotificationEnvelope(channel: .iosNotification, sourceId: "bank", sourceLabel: "Banca",
                                               title: "Carta", subtitle: "", body: "Pagamento 10 \(previous) presso BAR ROSSI",
                                               postedAtEpochSeconds: 1_796_047_500)
        let ingested = await store.ingest(envelope: envelope, appCurrency: previous, allowGenericSources: true)
        let draft = try #require(ingested)
        #expect(draft.status == .pending)
        #expect(draft.foreignAmount(in: previous) == nil)
        #expect(draft.foreignAmount(in: current) == "10 \(previous)")

        func confirm(amount: Decimal, currency: String?) async -> Transaction? {
            await BankDraftConfirmationService.confirmDraft(
                draft, name: "Bar", amount: amount, direction: .out, categoryName: "Altro",
                date: Date(), account: account, enteredCurrency: currency,
                rememberAccount: false, rememberMerchant: false, categories: [],
                context: context, viewModel: model, entitlementStore: entitlement
            )
        }

        #expect(await confirm(amount: 10, currency: nil) == nil)
        #expect(await confirm(amount: 7, currency: current)?.amount == 7)
        #expect(try context.fetchCount(FetchDescriptor<Transaction>()) == 1)
        #endif
    }

}
