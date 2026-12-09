import Foundation
import Testing
@testable import MoneyTracker

/// Stress test cassetta notifiche bancarie (collaudo notte): raffiche, importi assurdi, testi strani, file ricaricabile.
@Suite("Bank inbox stress (collaudo notte S-83)", .serialized)
@MainActor
struct BankInboxStressTests {
    private static let t0: Int64 = 1_796_047_500

    private func makeStore(_ dir: URL) throws -> BankInboxStore {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json")
        let profiles = try JSONDecoder().decode(BankProfilesFile.self, from: Data(contentsOf: url)).profiles
        return BankInboxStore(fileURL: dir.appendingPathComponent("bank-inbox-v1.json"), profilesProvider: { profiles })
    }

    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("bank-stress-\(UUID().uuidString)")
    }

    private func env(_ body: String, at: Int64, source: String = "unicredit", title: String = "Pagamento carta", delivery: String? = nil) -> BankNotificationEnvelope {
        BankNotificationEnvelope(channel: .iosNotification, sourceId: source, sourceLabel: "UniCredit",
                                 title: title, subtitle: "", body: body, postedAtEpochSeconds: at, deliveryIdentity: delivery)
    }

    @Test("1000 replays of one delivery produce one draft, no crash")
    func identicalBurst() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        for i in 0..<1000 {
            let at = Self.t0 + Int64(i % 60)
            _ = await store.ingest(envelope: env("Pagamento di 12,00 € carta ***2813 presso BAR ROSSI", at: at, delivery: "same-delivery"), nowEpochSeconds: at, allowGenericSources: true)
        }
        let snap = await store.currentSnapshot()
        #expect(snap.drafts.count == 1)
        #expect(snap.drafts.first?.duplicateCount ?? 0 >= 1)
    }

    @Test("1000 distinct notifications from 40 sources never exceed 30 per source per hour")
    func manySourcesBurst() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        for i in 0..<1000 {
            let at = Self.t0 + Int64(i % 3000)
            _ = await store.ingest(envelope: env("Pagamento di \(i + 1),00 € carta ***2813 presso NEGOZIO \(i)", at: at, source: "src\(i % 40)"), nowEpochSeconds: at, allowGenericSources: true)
        }
        let snap = await store.currentSnapshot()
        for s in 0..<40 {
            let n = snap.drafts.filter { $0.sourceId == "src\(s)" }.count + snap.teachItems.filter { $0.sourceId == "src\(s)" }.count
            #expect(n <= BankInboxStore.maxEntriesPerSourcePerHour)
        }
        // il file su disco resta rileggibile
        let reloaded = try makeStore(dir)
        let again = await reloaded.currentSnapshot()
        #expect(again.drafts.count == snap.drafts.count)
    }

    @Test("Absurd amounts, negatives, emoji, RTL and 20k-character bodies never crash and keep the file valid")
    func weirdContent() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        let bodies = [
            "Pagamento di 99999999999999999999999,99 € carta ***2813 presso BAR",
            "Pagamento di -50,00 € carta ***2813 presso BAR",
            "Pagamento di 0,00 € carta ***2813 presso BAR",
            "Pagamento di 1.234.567,89 € presso 🍕🍕🍕 PIZZERIA 😀",
            "Pagamento di ١٢٣,٠٠ € presso مطعم",
            "Pagamento di 12,5 € presso " + String(repeating: "A", count: 20_000),
            "", "   ", "\u{0000}\u{FFFF}", "<script>alert(1)</script> 10,00 €",
            "支払い 1,000円 カード ***2813 ストア", "Payment of 5.00 EUR card ***2813 at CAFÉ ☕",
        ]
        for (i, b) in bodies.enumerated() {
            let at = Self.t0 + Int64(i) * 700
            _ = await store.ingest(envelope: env(b, at: at, title: i % 2 == 0 ? "" : "Título 🙂"), nowEpochSeconds: at, allowGenericSources: true)
        }
        let snap = await store.currentSnapshot()
        for d in snap.drafts { if let c = d.amountCents { #expect(c >= 0) } }
        let reloaded = try makeStore(dir)
        let again = await reloaded.currentSnapshot()
        #expect(again.drafts.count == snap.drafts.count)
    }

    @Test("Old pending drafts expire after 60 days, recent ones stay")
    func pendingTTL() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = try makeStore(dir)
        await store.setEnabled(true)
        _ = await store.ingest(envelope: env("Pagamento di 7,00 € carta ***2813 presso BAR ROSSI", at: Self.t0), nowEpochSeconds: Self.t0, allowGenericSources: true)
        let later = Self.t0 + 59 * 86_400
        _ = await store.ingest(envelope: env("Pagamento di 8,00 € carta ***2813 presso BAR BIANCHI", at: later), nowEpochSeconds: later, allowGenericSources: true)
        #expect(await store.currentSnapshot().drafts.count == 2)
        let muchLater = Self.t0 + 61 * 86_400
        _ = await store.ingest(envelope: env("Pagamento di 9,00 € carta ***2813 presso BAR VERDI", at: muchLater), nowEpochSeconds: muchLater, allowGenericSources: true)
        let snap = await store.currentSnapshot()
        #expect(!snap.drafts.contains { $0.createdAtEpochSeconds == Self.t0 })
    }
}
