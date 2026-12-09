import Foundation
import Testing
@testable import MoneyTracker

@Suite("S-83f1 memoria delle notifiche")
struct BankFormatVectorsTests {
    private struct Fixture: Decodable {
        struct Ignore: Decodable {
            let source: String
            let first: String
            let next: String
            let otherSource: String
            let security: String
        }
        struct Update: Decodable {
            let source: String
            let initial: String
            let changed: String
            let initialCents: Int64
            let updatedCents: Int64
        }
        let source: String
        let title: String
        let base: String
        let first: String
        let third: String
        let changed: String
        let baseCents: Int64
        let firstCents: Int64
        let correctedCents: Int64
        let cases: [String]
        let ignore: Ignore
        let update: Update
    }
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }
    private var fixtureURL: URL { root.appendingPathComponent("MoneyTrackerTests/Fixtures/bank-format-vectors-v1.json") }
    private let epoch: Int64 = 1_796_047_500

    private func tempDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func envelope(_ source: String, _ body: String, title: String = "", at: Int64) -> BankNotificationEnvelope {
        BankNotificationEnvelope(channel: .androidNotification, sourceId: source, sourceLabel: source,
                                 title: title, subtitle: "", body: body, postedAtEpochSeconds: at)
    }

    @Test("Format vectors match Android byte for byte")
    func identical() throws {
        let android = root.appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/bank-format-vectors-v1.json")
        #expect(try Data(contentsOf: fixtureURL) == Data(contentsOf: android))
    }

    @Test("E06, E07, E12, E13 through confirmation and the persistent memory service", arguments: [false, true])
    func learnedFormats(profilesEnabled: Bool) async throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: fixtureURL))
        let file = directory.appendingPathComponent("inbox.json")
        let memory = MemoryService(directoryURL: directory, accessMode: .readWrite)
        let profiles = profilesEnabled ? BankNotificationEngine.loadBundledProfiles() : []
        let inbox = BankInboxStore(fileURL: file, profilesProvider: { profiles }, memoryService: memory)
        @Sendable func receive(_ inbox: BankInboxStore, _ body: String, at: Int64) async throws -> BankDraftItem {
            try #require(await inbox.ingest(envelope: envelope(f.source, body, title: f.title, at: at), nowEpochSeconds: at, allowGenericSources: true))
        }
        func confirm(_ draft: BankDraftItem, cents: Int64, at: Int64) async {
            await inbox.markConfirmed(draftId: draft.id, linkedTransactionId: UUID().uuidString,
                                      formatConfirmation: BankFormatConfirmation(cents: cents, currency: "EUR", direction: .out),
                                      nowEpochSeconds: at)
        }

        let initial = try await receive(inbox, f.base, at: epoch)
        #expect(initial.status == .incomplete && initial.amountCents == nil)
        await confirm(initial, cents: f.baseCents, at: epoch + 1)
        let restarted = BankInboxStore(fileURL: file, profilesProvider: { profiles }, memoryService: memory)
        let provisional = try await receive(restarted, f.first, at: epoch + 120)
        #expect(provisional.amountCents == f.firstCents && provisional.currency == "EUR")
        #expect(provisional.fieldOrigins?["amount"] == "template" && provisional.parsedWithProvisionalFormat)
        #expect((await restarted.currentSnapshot()).drafts.first { $0.id == initial.id }?.maskedText == nil)

        await confirm(provisional, cents: f.firstCents, at: epoch + 121)
        let consolidated = try await receive(inbox, f.third, at: epoch + 240)
        #expect(consolidated.amountCents == f.correctedCents && consolidated.templateId == provisional.templateId)
        #expect(!consolidated.parsedWithProvisionalFormat)
        let changed = try await receive(inbox, f.changed, at: epoch + 360)
        #expect(changed.templateId == nil && changed.amountCents == nil)

        let correction1 = try await receive(inbox, f.first, at: epoch + 3600)
        await confirm(correction1, cents: f.correctedCents, at: epoch + 3601)
        let correction2 = try await receive(inbox, f.first, at: epoch + 7200)
        #expect(correction2.parsedWithProvisionalFormat && correction2.amountCents == f.firstCents)
        await confirm(correction2, cents: f.correctedCents, at: epoch + 7201)
        let disabled = try await receive(inbox, f.first, at: epoch + 10800)
        #expect(disabled.amountCents == nil && disabled.templateId == nil)
        #expect(await memory.loadFormatTemplates(sourceKey: f.source).first?.corrections == 2)
        #expect(await inbox.recoverPendingLearning(nowEpochSeconds: epoch + 10801) == 0)
    }

    @Test("C23–C25 learn ignore by source and count only actual matches")
    func ignoreMemory() async throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: fixtureURL)).ignore
        let memory = MemoryService(directoryURL: directory, accessMode: .readWrite)
        let inbox = BankInboxStore(fileURL: directory.appendingPathComponent("inbox.json"), memoryService: memory)
        let first = envelope(f.source, f.first, at: epoch)
        let firstKey = try #require(BankNotificationClassifier.ignoreSignature(envelope: first))
        #expect(await memory.recordIgnoreSignature(sourceKey: f.source, signature: firstKey, at: epoch))
        _ = await inbox.ingest(envelope: envelope(f.source, f.next, at: epoch + 1), nowEpochSeconds: epoch + 1, allowGenericSources: true)
        _ = await inbox.ingest(envelope: envelope(f.otherSource, f.next, at: epoch + 2), nowEpochSeconds: epoch + 2, allowGenericSources: true)
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: firstKey) == 1)
        let reader = BankInboxStore(fileURL: directory.appendingPathComponent("inbox.json"), memoryReadOnly: true)
        _ = await reader.ingest(envelope: envelope(f.source, f.next, at: epoch + 10), nowEpochSeconds: epoch + 10, allowGenericSources: true)
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: firstKey) == 1)
        _ = await inbox.currentSnapshot()
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: firstKey) == 2)
        _ = await inbox.currentSnapshot()
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: firstKey) == 2)
        let otp = envelope(f.source, f.security, at: epoch + 3)
        let otpKey = try #require(BankNotificationClassifier.ignoreSignature(envelope: otp))
        #expect(await memory.recordIgnoreSignature(sourceKey: f.source, signature: otpKey, at: epoch + 3))
        _ = await inbox.ingest(envelope: otp, nowEpochSeconds: epoch + 3, allowGenericSources: true)
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: otpKey) == 0)
        #expect((await inbox.currentSnapshot()).teachItems.isEmpty)
        let draft = try #require(await inbox.ingest(
            envelope: envelope(f.source, "Paid €2.00 at Bar Roma", at: epoch + 4), nowEpochSeconds: epoch + 4, allowGenericSources: true))
        #expect(await inbox.ignoreMessages(like: draft.id, nowEpochSeconds: epoch + 5))
        #expect((await inbox.currentSnapshot()).activeDrafts.isEmpty)
        let key = try #require(draft.ignoreSignature)
        #expect(await memory.removeIgnoreSignature(sourceKey: f.source, signature: key))
        #expect(await memory.ignoreHits(sourceKey: f.source, signature: key) == nil)
    }

    @Test("E10 updates the matching draft in place")
    func update() async throws {
        let directory = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: fixtureURL)).update
        let inbox = BankInboxStore(fileURL: directory.appendingPathComponent("inbox.json"))
        let before = try #require(await inbox.ingest(envelope: envelope(f.source, f.initial, at: epoch), nowEpochSeconds: epoch, allowGenericSources: true))
        let after = try #require(await inbox.ingest(envelope: envelope(f.source, f.changed, at: epoch + 60), nowEpochSeconds: epoch + 60, allowGenericSources: true))
        #expect(before.amountCents == f.initialCents)
        #expect(after.id == before.id && after.amountCents == f.updatedCents && after.amountUpdated == true)
        #expect((await inbox.currentSnapshot()).activeDrafts.count == 1)
    }
}
