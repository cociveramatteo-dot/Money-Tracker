import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
struct BankAccountDirectoryTests {
    private struct Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("bank-directory-\(UUID().uuidString)")
        var file: URL { directory.appendingPathComponent("inbox.json") }
        var now: Int64 { Int64(Date().timeIntervalSince1970) }
        func store() -> BankInboxStore { BankInboxStore(fileURL: file, profilesProvider: { [] }) }
        func remove() { try? FileManager.default.removeItem(at: directory) }

        func notice(_ store: BankInboxStore, _ body: String, source: String = "test-a", offset: Int64 = 0,
                    currency: String = "EUR") async throws -> BankDraftItem {
            let time = now + offset
            let draft = await store.ingest(
                envelope: BankNotificationEnvelope(channel: .iosNotification, sourceId: source, sourceLabel: source,
                    title: "", subtitle: "", body: body, postedAtEpochSeconds: time),
                appCurrency: currency, nowEpochSeconds: time, allowGenericSources: true
            )
            return try #require(draft)
        }

        func rule(_ kind: BankAccountIdentifierKind, _ suffix: String, to account: UUID,
                  source: String = "test-a", id: UUID = UUID()) -> BankAccountLink {
            BankAccountLink(id: id, sourceId: source, kind: kind, suffix: suffix, accountId: account,
                            label: nil, verified: true, enabled: true, updatedAtEpochSeconds: now)
        }

        func resolve(_ draft: BankDraftItem, store: BankInboxStore, active: Set<UUID>) async -> BankAccountDirectory.Resolution {
            let snapshot = await store.currentSnapshot()
            return BankAccountDirectory.resolve(draft, links: snapshot.accountLinks ?? [], activeAccounts: active,
                                                 suspendedRules: snapshot.suspendedAccountRules ?? [])
        }
    }

    @Test("An observed card is unlocked until verified, then a later change affects only open drafts")
    func observationAndReassignment() async throws {
        #if DEBUG
        let fixture = Fixture()
        defer { fixture.remove() }
        let store = fixture.store()
        let model = BankInboxViewModel(store: store)
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let first = Account(name: "Origine", type: .conto, initialBalance: 0)
        let other = Account(name: "Secondo", type: .conto, initialBalance: 0)
        let cash = Account(name: "Contanti", type: .contanti, initialBalance: 0)
        context.insert(first)
        context.insert(other)
        context.insert(cash)
        try context.save()
        let enabled = EntitlementStore(cacheStore: InMemoryStoreCache(), sharedDefaults: nil)
        enabled.setDebugForceAccess("full")
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let active = Set([first.id, other.id])
        let firstNotice = try await fixture.notice(store, "Pagamento carta ***7554 12,40 \(currency) presso CAFFE ROMA", currency: currency)

        func confirm(_ draft: BankDraftItem, account: Account, verified: Bool = false) async -> Transaction? {
            guard let amount = draft.decimalAmount else { return nil }
            return await BankDraftConfirmationService.confirmDraft(
                draft, name: draft.displayName, amount: amount, direction: .out, categoryName: "Altro",
                date: Date(), account: account, enteredCurrency: currency, requiresVerifiedAccount: verified,
                rememberAccount: true, rememberMerchant: false, categories: [], context: context,
                viewModel: model, entitlementStore: enabled
            )
        }

        #expect(await confirm(firstNotice, account: first, verified: true) == nil)
        let posted = await confirm(firstNotice, account: first)
        let saved = try #require(posted)
        let observed = await store.currentSnapshot().accountLinks?.first
        var link = try #require(observed)
        #expect(!link.verified)
        #expect(link.suffix == "7554")
        #expect(await fixture.resolve(firstNotice, store: store, active: active) == .unknown)
        link.verified = true
        #expect(await store.saveAccountLink(link))

        let later = try await fixture.notice(store, "Pagamento carta ***7554 8,30 \(currency) presso CAFFE ROMA", offset: 60, currency: currency)
        #expect(await fixture.resolve(later, store: store, active: active) == .verified(first.id, .card))
        #expect(await confirm(later, account: other) == nil)

        link.accountId = other.id
        #expect(await store.saveAccountLink(link))
        #expect(await fixture.resolve(later, store: store, active: active) == .verified(other.id, .card))
        #expect(await confirm(later, account: other, verified: true)?.account?.id == other.id)
        #expect(saved.account?.id == first.id)
        let reopened = fixture.store()
        #expect(await fixture.resolve(later, store: reopened, active: active) == .verified(other.id, .card))
        #expect(await fixture.resolve(later, store: reopened, active: [first.id]) == .conflict)
        #endif
    }

    @Test("Card, account and origin are distinct; conflicting verified rules fail closed")
    func typedConflictsAndCounterparty() async throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let store = fixture.store()
        let home = UUID(), other = UUID()
        let active: Set<UUID> = [home, other]
        #expect(await store.saveAccountLink(fixture.rule(.card, "6344", to: home)))
        #expect(await store.saveAccountLink(fixture.rule(.account, "6344", to: other)))
        let payment = try await fixture.notice(store, "Pagamento carta ***6344 12,40 EUR presso CAFFE ROMA")
        #expect(await fixture.resolve(payment, store: store, active: active) == .verified(home, .card))
        let external = try await fixture.notice(store, "Bonifico inviato 20,00 EUR verso LUCA ROSSI IBAN ••••6344", offset: 30)
        #expect(await fixture.resolve(external, store: store, active: active) == .unknown)
        let purpose = try await fixture.notice(store, "Bonifico inviato 20,10 EUR verso LUCA ROSSI dal tuo conto ••••6344 al conto ••••9876 causale giroconto", offset: 40)
        #expect(purpose.suggestsOwnTransfer != true)
        #expect(purpose.accountEvidence?.credit.isEmpty == true)
        let memoOnly = try await fixture.notice(store, "Bonifico inviato 20,20 EUR a LUCA ROSSI; causale dal tuo conto ••••6344", offset: 45)
        #expect(await fixture.resolve(memoOnly, store: store, active: active) == .unknown)
        let outgoing = try await fixture.notice(store, "Bonifico inviato 21,00 EUR dal tuo conto ••••6344 verso IBAN ••••9876", offset: 60)
        #expect(await fixture.resolve(outgoing, store: store, active: active) == .verified(other, .account))
        let incoming = try await fixture.notice(store, "Bonifico ricevuto 22,00 EUR sul tuo conto ••••6344 dal conto ••••5555", offset: 90)
        #expect(await fixture.resolve(incoming, store: store, active: active) == .verified(other, .account))
        let secondBank = try await fixture.notice(store, "Pagamento carta ***6344 13,40 EUR presso CAFFE ROMA", source: "test-b", offset: 120)
        #expect(await fixture.resolve(secondBank, store: store, active: active) == .unknown)

        var duplicate = fixture.rule(.card, "6344", to: other)
        #expect(await store.saveAccountLink(duplicate))
        #expect(await fixture.resolve(payment, store: store, active: active) == .conflict)
        duplicate.enabled = false
        #expect(await store.saveAccountLink(duplicate))
        #expect(await fixture.resolve(payment, store: store, active: active) == .verified(home, .card))
        let conflictingText = try await fixture.notice(store, "Pagamento 10,00 EUR carta ***6344 oppure carta ***7554 presso BAR", offset: 150)
        #expect(await fixture.resolve(conflictingText, store: store, active: active) == .conflict)
    }

    @Test("A card-only source rule fails closed after an incompatible identifier, including after reload")
    func sourceOnlySuspends() async throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let store = fixture.store()
        let home = UUID()
        let active: Set<UUID> = [home]
        let rule = fixture.rule(.sourceOnly, "", to: home)
        #expect(await store.saveAccountLink(rule))
        let card = try await fixture.notice(store, "Pagamento carta 5,00 EUR presso CAFFE ROMA")
        #expect(await fixture.resolve(card, store: store, active: active) == .verified(home, .sourceOnly))
        let bankTransfer = try await fixture.notice(store, "Bonifico ricevuto 15,00 EUR", offset: 20)
        #expect(await fixture.resolve(bankTransfer, store: store, active: active) == .unknown)
        #expect(await fixture.resolve(card, store: store, active: active) == .conflict)
        #expect(await store.saveAccountLink(rule))
        let wallet = try await fixture.notice(store, "Pagamento PayPal con carta 7,00 EUR presso CAFFE ROMA", offset: 40)
        #expect(await fixture.resolve(wallet, store: store, active: active) == .unknown)
        let settlement = try await fixture.notice(store, "Addebito mensile carta 150,00 EUR", offset: 60)
        #expect(settlement.accountEvidence?.settlement == true)
        #expect(await fixture.resolve(settlement, store: store, active: active) == .unknown)
        #expect(await store.saveAccountLink(rule))
        let masked = try await fixture.notice(store, "Pagamento carta di credito **** 12 EUR presso CAFFE ROMA", offset: 70)
        #expect(await fixture.resolve(masked, store: store, active: active) == .conflict)
        #expect(await fixture.resolve(card, store: store, active: active) == .conflict)
        #expect(await store.saveAccountLink(rule))

        let unexpected = try await fixture.notice(store, "Pagamento carta ***8899 9,00 EUR presso CAFFE ROMA", offset: 80)
        #expect(await fixture.resolve(unexpected, store: store, active: active) == .unknown)
        let restarted = fixture.store()
        #expect(await fixture.resolve(card, store: restarted, active: active) == .conflict)
        #expect(await restarted.saveAccountLink(rule))
        #expect(await fixture.resolve(card, store: restarted, active: active) == .verified(home, .sourceOnly))
        #expect(await restarted.saveAccountLink(fixture.rule(.card, "7554330022110000", to: home)) == false)
    }

    @Test("An explicit internal transfer can resolve each owned side independently")
    func ownedTransferEndpoints() async throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let store = fixture.store()
        let from = Account(name: "Origine", type: .conto, initialBalance: 0)
        let to = Account(name: "Destinazione", type: .conto, initialBalance: 0)
        let draft = try await fixture.notice(store, "Giroconto 25,00 EUR dal tuo conto ••••6344 al tuo conto ••••7788")
        #expect(draft.suggestsOwnTransfer == true)
        #expect(await store.saveAccountLink(fixture.rule(.account, "6344", to: from.id)))
        let first = BankDraftAccounts(accounts: [from, to], snapshot: await store.currentSnapshot()).transferEndpoints(draft)
        #expect(first.debit.accountID == from.id)
        #expect(first.credit == .unknown)
        #expect(await store.saveAccountLink(fixture.rule(.account, "7788", to: to.id)))
        let both = BankDraftAccounts(accounts: [from, to], snapshot: await store.currentSnapshot()).transferEndpoints(draft)
        #expect(both.debit.accountID == from.id)
        #expect(both.credit.accountID == to.id)
    }

    @Test("An independent settings writer preserves drafts and source-only suspension recorded by Comandi")
    func separateWritersPreserveRulesAndDrafts() async throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let app = fixture.store()
        let shortcut = fixture.store()
        let account = UUID()
        let linked = fixture.rule(.sourceOnly, "", to: account)
        await app.setEnabled(true)
        #expect(await app.saveAccountLink(linked))
        let captured = try await fixture.notice(shortcut, "Pagamento carta ***9988 9,00 EUR presso CAFFE ROMA")
        await app.setEnabled(false)
        let reopened = fixture.store()
        let snapshot = await reopened.currentSnapshot()
        #expect(!snapshot.enabled)
        #expect(snapshot.activeDrafts.contains { $0.id == captured.id })
        #expect(snapshot.suspendedAccountRules?.contains(linked.id) == true)
        #expect(snapshot.accountLinks?.contains(linked) == true)
        let late = BankNotificationEnvelope(channel: .iosNotification, sourceId: "test-a", sourceLabel: "test-a",
            title: "", subtitle: "", body: "Pagamento carta ***9988 9,01 EUR presso BAR", postedAtEpochSeconds: fixture.now)
        #expect(await shortcut.ingest(envelope: late, requiresEnabled: true, allowGenericSources: true) == nil)

    }

}
