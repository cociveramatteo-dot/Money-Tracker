import Foundation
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

    @Test("Ingest, 10-min dedup, S-83n merchant memory, card link and corrupt JSON recovery")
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
            postedAtEpochSeconds: 1_796_047_500
        )
        let d1 = await store.ingest(envelope: env, nowEpochSeconds: 1_796_047_500)
        #expect(d1 != nil)
        #expect(d1?.amountCents == 450)
        #expect(d1?.last4 == "2813")

        // Duplicate within 10 min increments duplicateCount without creating second draft
        let d2 = await store.ingest(
            envelope: BankNotificationEnvelope(
                channel: .iosNotification,
                sourceId: "unicredit",
                sourceLabel: "UniCredit",
                title: "Pagamento carta",
                subtitle: "",
                body: "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
                postedAtEpochSeconds: 1_796_047_620
            ),
            nowEpochSeconds: 1_796_047_620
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
            nowEpochSeconds: 1_796_060_000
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
            nowEpochSeconds: 1_796_060_700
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
            nowEpochSeconds: 1_796_060_800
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
}
