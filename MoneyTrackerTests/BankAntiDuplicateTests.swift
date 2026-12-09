import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@Suite("Bank inbox: anti-doppioni, limiti per sorgente, TTL (S-83)", .serialized)
@MainActor
struct BankAntiDuplicateTests {
    private static let t0: Int64 = 1_796_047_500

    private func loadProfiles() throws -> [BankProfile] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json")
        return try JSONDecoder().decode(BankProfilesFile.self, from: Data(contentsOf: url)).profiles
    }

    private func makeStore(_ dir: URL) throws -> BankInboxStore {
        let profiles = try loadProfiles()
        return BankInboxStore(fileURL: dir.appendingPathComponent("bank-inbox-v1.json"), profilesProvider: { profiles })
    }

    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("bank-anti-dup-\(UUID().uuidString)")
    }

    private func envelope(euros: Int, at epoch: Int64, source: String = "unicredit") -> BankNotificationEnvelope {
        BankNotificationEnvelope(
            channel: .iosNotification,
            sourceId: source,
            sourceLabel: "UniCredit",
            title: "Pagamento carta",
            subtitle: "",
            body: "Pagamento di \(euros),00 € carta ***2813 presso BAR ROSSI",
            postedAtEpochSeconds: epoch
        )
    }

    @Test("Hourly limit: the 31st entry from one source is ignored and counted in sourceHealth")
    func hourlyLimit() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        for n in 1...31 {
            _ = await store.ingest(envelope: envelope(euros: n, at: Self.t0 + Int64(n)), nowEpochSeconds: Self.t0 + Int64(n), allowGenericSources: true)
        }
        let snap = await store.currentSnapshot()
        #expect(snap.drafts.count == BankInboxStore.maxEntriesPerSourcePerHour)
        #expect(snap.sourceHealth.first { $0.sourceId == "unicredit" }?.ignoredCount == 1)
        // Un'altra sorgente non è toccata dal limite.
        let other = await store.ingest(envelope: envelope(euros: 99, at: Self.t0 + 40, source: "intesa"), nowEpochSeconds: Self.t0 + 40, allowGenericSources: true)
        #expect(other != nil)
    }

    @Test("Daily limit: never more than 200 entries per source per day")
    func dailyLimit() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        var euros = 1
        for hour in 0..<8 {
            for _ in 0..<30 {
                let at = Self.t0 + Int64(hour) * 3_700 + Int64(euros)
                _ = await store.ingest(envelope: envelope(euros: euros, at: at), nowEpochSeconds: at, allowGenericSources: true)
                euros += 1
            }
        }
        let snap = await store.currentSnapshot()
        #expect(snap.drafts.count <= BankInboxStore.maxEntriesPerSourcePerDay)
        #expect((snap.sourceHealth.first { $0.sourceId == "unicredit" }?.ignoredCount ?? 0) > 0)
    }

    @Test("Pending drafts older than 60 days are pruned")
    func pendingTTL() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        let first = await store.ingest(envelope: envelope(euros: 5, at: Self.t0), nowEpochSeconds: Self.t0, allowGenericSources: true)
        #expect(first != nil)
        let later = Self.t0 + 61 * 86_400
        _ = await store.ingest(envelope: envelope(euros: 6, at: later), nowEpochSeconds: later, allowGenericSources: true)
        let snap = await store.currentSnapshot()
        #expect(snap.drafts.count == 1)
        #expect(snap.drafts.first?.amountCents == 600)
    }

    @Test("Writers reload the snapshot from disk first (another process may have written)")
    func writersReloadFromDisk() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let appStore = try makeStore(dir)
        await appStore.setEnabled(true)
        let intentStore = try makeStore(dir)
        let draft = try #require(await intentStore.ingest(envelope: envelope(euros: 7, at: Self.t0), nowEpochSeconds: Self.t0, allowGenericSources: true))
        // appStore ha lo snapshot vecchio (senza la bozza): deve ricaricare prima di scrivere.
        await appStore.dismissDraft(draftId: draft.id)
        let snap = await appStore.currentSnapshot()
        #expect(snap.drafts.first { $0.id == draft.id }?.status == .dismissed)
    }

    @Test("Old files without ignoredCount / existingMatchDismissed still decode")
    func backwardCompatibleDecoding() throws {
        let json = #"{"sourceId":"x","sourceLabel":"X","lastReceivedEpochSeconds":1,"errorCount":0}"#
        let health = try JSONDecoder().decode(BankSourceHealth.self, from: Data(json.utf8))
        #expect(health.ignoredCount == 0)
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
        return container
    }

    @Test("Existing transaction with same amount/direction nearby is proposed; «È un altro» silences it; «È questo» links and dismisses")
    func existingMatchFlow() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        let draft = try #require(await store.ingest(envelope: envelope(euros: 12, at: Self.t0), nowEpochSeconds: Self.t0, allowGenericSources: true))

        let container = try makeContainer()
        let context = container.mainContext
        defer { withExtendedLifetime(container) {} }
        let account = Account(name: "Principale", type: .conto, initialBalance: 0)
        context.insert(account)
        let match = Transaction(
            name: "Bar Rossi", amount: 12, type: .uscita, category: "Cibo",
            date: Date(timeIntervalSince1970: TimeInterval(Self.t0 - 3_600)), account: account
        )
        let wrongAmount = Transaction(
            name: "Bar Rossi", amount: Decimal(string: "12.01")!, type: .uscita, category: "Cibo",
            date: Date(timeIntervalSince1970: TimeInterval(Self.t0)), account: account
        )
        let wrongDirection = Transaction(
            name: "Rimborso", amount: 12, type: .entrata, category: "Altro",
            date: Date(timeIntervalSince1970: TimeInterval(Self.t0)), account: account
        )
        let tooOld = Transaction(
            name: "Bar Rossi", amount: 12, type: .uscita, category: "Cibo",
            date: Date(timeIntervalSince1970: TimeInterval(Self.t0 - 10 * 86_400)), account: account
        )
        [match, wrongAmount, wrongDirection, tooOld].forEach(context.insert)
        let all = [match, wrongAmount, wrongDirection, tooOld]

        let found = BankExistingTransactionMatcher.matches(for: draft, in: all)
        #expect(found.map(\.id) == [match.id])

        await store.dismissExistingMatchFlag(draftId: draft.id)
        let afterOther = try #require(await store.currentSnapshot().drafts.first)
        #expect(afterOther.existingMatchDismissed == true)
        #expect(afterOther.status == .pending)
        #expect(BankExistingTransactionMatcher.matches(for: afterOther, in: all).isEmpty)

        await store.linkDraftToExistingTransaction(draftId: draft.id, transactionId: match.id.uuidString)
        let afterThis = try #require(await store.currentSnapshot().drafts.first)
        #expect(afterThis.status == .dismissed)
        #expect(afterThis.linkedTransactionId == match.id.uuidString)
    }

    @Test("Cents conversion is exact for Decimal amounts")
    func centsConversion() {
        #expect(BankExistingTransactionMatcher.cents(Decimal(string: "4.50")!) == 450)
        #expect(BankExistingTransactionMatcher.cents(Decimal(string: "0.1")!) == 10)
        #expect(BankExistingTransactionMatcher.cents(Decimal(string: "1234.56")!) == 123_456)
    }

    @Test("Bank App Intent titles exist in all 7 languages")
    func intentTitlesLocalized() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let keys = ["Registra da notifica", "Registra pagamento Wallet",
                    "bank_notif_maybe_registered", "bank_notif_is_this", "bank_notif_is_other"]
        for lang in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                #expect(!(dict[key] ?? "").isEmpty, "Missing '\(key)' in \(lang)")
            }
        }
    }
}
