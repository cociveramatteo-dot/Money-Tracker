import Foundation
import Testing
@testable import MoneyTracker

@Suite("BankNotificationEngine Shared Vectors, Corpus & Fuzz (S-83a/b/n)")
struct BankNotificationEngineTests {
    private struct VectorCase: Decodable {
        let id: String
        let sourceId: String
        let sourceLabel: String
        let channel: String
        let title: String
        let subtitle: String
        let body: String
        let postedAt: Int64
        let appCurrency: String
        let expectedOutcome: String
        let expectedAmountCents: Int64?
        let expectedNoAmount: Bool?
        let expectedCurrency: String?
        let expectedDirection: String?
        let expectedKind: String?
        let expectedLast4: String?
        let expectedNoLast4: Bool?
        let expectedAbsentText: String?
        let expectedProfileId: String?
        let expectedPreauth: Bool?
        let expectedMerchantContains: String?
        let expectedDisplayName: String?
    }

    private struct FingerprintParity: Decodable {
        let channel: String
        let sourceId: String
        let direction: String
        let amountCents: Int64
        let currency: String
        let last4: String
        let normalizedMerchant: String
        let eventAtEpochSeconds: Int64
        let expectedSha256: String
    }

    private struct VectorsFile: Decodable {
        let version: Int
        let cases: [VectorCase]
        let fingerprintParity: FingerprintParity
    }

    private struct CorpusSample: Decodable {
        struct Expected: Decodable {
            let outcome: String
            let profileId: String?
            let direction: String
            let kind: String
            let amountCents: Int64
            let currency: String
            let last4: String?
        }
        let id: String
        let channel: String
        let sourceLabel: String
        let sourceId: String
        let title: String
        let subtitle: String
        let body: String
        let postedAtEpochSeconds: Int64
        let expected: Expected
    }

    private struct CorpusFile: Decodable {
        let version: Int
        let samples: [CorpusSample]
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func loadProfiles() throws -> [BankProfile] {
        let url = repoRoot().appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json")
        return try JSONDecoder().decode(BankProfilesFile.self, from: Data(contentsOf: url)).profiles
    }

    @Test("All shared vectors pass and run < 50ms each")
    func sharedVectorsPass() throws {
        let profiles = try loadProfiles()
        let url = repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-notification-vectors-v1.json")
        let file = try JSONDecoder().decode(VectorsFile.self, from: Data(contentsOf: url))
        #expect(file.cases.count >= 140)

        let utc = TimeZone(secondsFromGMT: 0)!
        if let first = file.cases.first, let channel = BankNotificationChannel(rawValue: first.channel) {
            _ = BankNotificationEngine.parse(
                envelope: BankNotificationEnvelope(
                    channel: channel,
                    sourceId: first.sourceId,
                    sourceLabel: first.sourceLabel,
                    title: first.title,
                    subtitle: first.subtitle,
                    body: first.body,
                    postedAtEpochSeconds: first.postedAt
                ),
                profiles: profiles,
                appCurrency: first.appCurrency,
                timeZone: utc
            )
        }
        for c in file.cases {
            let channel = try #require(BankNotificationChannel(rawValue: c.channel))
            let env = BankNotificationEnvelope(
                channel: channel,
                sourceId: c.sourceId,
                sourceLabel: c.sourceLabel,
                title: c.title,
                subtitle: c.subtitle,
                body: c.body,
                postedAtEpochSeconds: c.postedAt
            )
            var bestMs = Double.greatestFiniteMagnitude
            var res: BankParseResult?
            for _ in 0..<5 {
                let t0 = CFAbsoluteTimeGetCurrent()
                let attempt = BankNotificationEngine.parse(
                    envelope: env,
                    profiles: profiles,
                    appCurrency: c.appCurrency,
                    timeZone: utc
                )
                let elapsed = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                if elapsed < bestMs { bestMs = elapsed }
                res = attempt
            }
            let resValue = try #require(res)
            #expect(bestMs < 50.0, "\(c.id) took \(bestMs)ms (min of 5)")
            #expect(resValue.outcome.rawValue == c.expectedOutcome, "\(c.id): expected \(c.expectedOutcome), got \(resValue.outcome.rawValue)")
            if let expCents = c.expectedAmountCents {
                #expect(resValue.amount?.cents == expCents, "\(c.id): cents mismatch")
            }
            if c.expectedNoAmount == true {
                #expect(resValue.amount == nil, "\(c.id): amount should be unresolved")
            }
            if let expCur = c.expectedCurrency {
                #expect(resValue.amount?.currency == expCur, "\(c.id): currency mismatch")
            }
            if let expDir = c.expectedDirection {
                #expect(resValue.direction.rawValue == expDir, "\(c.id): direction mismatch")
            }
            if let expKind = c.expectedKind {
                #expect(resValue.kind.rawValue == expKind, "\(c.id): kind mismatch")
            }
            if let expLast4 = c.expectedLast4 {
                #expect(resValue.last4 == expLast4, "\(c.id): last4 mismatch")
            }
            if c.expectedNoLast4 == true {
                #expect(resValue.last4 == nil, "\(c.id): instrument should be unresolved")
            }
            if let absent = c.expectedAbsentText {
                #expect(![resValue.rawMerchant, resValue.cleanedMerchant, resValue.displayName, resValue.maskedTextForTeach]
                    .compactMap { $0 }.contains { $0.contains(absent) }, "\(c.id): sensitive text must be redacted")
            }
            if let expProfile = c.expectedProfileId {
                #expect(resValue.matchedProfileId == expProfile, "\(c.id): profile mismatch")
            }
            if let expPreauth = c.expectedPreauth {
                #expect(resValue.preauthSuspect == expPreauth, "\(c.id): preauth mismatch")
            }
            if let name = c.expectedDisplayName {
                #expect(resValue.displayName == name, "\(c.id): display name mismatch (\(resValue.displayName))")
            }
            if let expMerch = c.expectedMerchantContains {
                #expect(resValue.cleanedMerchant?.localizedCaseInsensitiveContains(expMerch) == true, "\(c.id): merchant '\(resValue.cleanedMerchant ?? "nil")' missing '\(expMerch)'")
            }
        }
    }

    @Test("Real corpus samples pass and every profile references valid corpus samples")
    func corpusAndProfiles() throws {
        let profiles = try loadProfiles()
        let url = repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-notification-corpus-v1.json")
        let corpus = try JSONDecoder().decode(CorpusFile.self, from: Data(contentsOf: url))
        let sampleIDs = Set(corpus.samples.map(\.id))

        #expect(!profiles.isEmpty)
        for p in profiles {
            #expect(!p.samples.isEmpty, "Profile \(p.id) missing samples")
            for sid in p.samples {
                #expect(sampleIDs.contains(sid), "Profile \(p.id) references missing sample \(sid)")
            }
        }

        for s in corpus.samples {
            let env = BankNotificationEnvelope(
                channel: try #require(BankNotificationChannel(rawValue: s.channel)),
                sourceId: s.sourceId,
                sourceLabel: s.sourceLabel,
                title: s.title,
                subtitle: s.subtitle,
                body: s.body,
                postedAtEpochSeconds: s.postedAtEpochSeconds
            )
            let res = BankNotificationEngine.parse(envelope: env, profiles: profiles)
            #expect(res.outcome.rawValue == s.expected.outcome, "\(s.id)")
            #expect(res.amount?.cents == s.expected.amountCents, "\(s.id)")
            #expect(res.direction.rawValue == s.expected.direction, "\(s.id)")
            if let expProfile = s.expected.profileId {
                #expect(res.matchedProfileId == expProfile, "\(s.id)")
            }
            if let expLast4 = s.expected.last4 {
                #expect(res.last4 == expLast4, "\(s.id)")
            }
        }
    }

    @Test("SHA-256 fingerprint parity matches Android exactly")
    func fingerprintParity() throws {
        let url = repoRoot().appendingPathComponent("MoneyTrackerTests/Fixtures/bank-notification-vectors-v1.json")
        let fp = try JSONDecoder().decode(VectorsFile.self, from: Data(contentsOf: url)).fingerprintParity
        let computed = BankFingerprint.compute(
            channel: try #require(BankNotificationChannel(rawValue: fp.channel)),
            sourceId: fp.sourceId,
            direction: try #require(BankMovementDirection(rawValue: fp.direction)),
            amountCents: fp.amountCents,
            currency: fp.currency,
            last4: fp.last4,
            normalizedMerchant: fp.normalizedMerchant,
            eventAtEpochSeconds: fp.eventAtEpochSeconds
        )
        #expect(computed == fp.expectedSha256)
    }

    @Test("S-83n merchant memory applies custom name and category")
    func merchantMemoryS83n() {
        let memory = [
            MerchantMemoryRule(
                merchantKey: "bar nnao mm",
                rawExample: "Bar Nnao Mm",
                customName: "Bar",
                categoryName: "Caffè & Bar",
                updatedAtEpochSeconds: 1_796_047_500
            )
        ]
        let env = BankNotificationEnvelope(
            channel: .iosNotification,
            sourceId: "unicredit",
            sourceLabel: "UniCredit",
            title: "Pagamento carta",
            subtitle: "",
            body: "Pagamento di 3,50 € presso BAR NNAO MM",
            postedAtEpochSeconds: 1_796_047_600
        )
        let res = BankNotificationEngine.parse(envelope: env, merchantMemory: memory)
        #expect(res.outcome == .draft)
        #expect(res.displayName == "Bar")
        #expect(res.memoryAppliedName == "Bar")
        #expect(res.memoryAppliedCategory == "Caffè & Bar")
    }

    @Test("Engine source files contain zero Double and zero network imports")
    func staticSafetyCheck() throws {
        let engineDir = repoRoot().appendingPathComponent("MoneyTracker/BankNotifications/Engine")
        let files = try FileManager.default.contentsOfDirectory(at: engineDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(files.count >= 3)
        for f in files {
            let content = try String(contentsOf: f, encoding: .utf8)
            let codeOnly = content
                .split(separator: "\n", omittingEmptySubsequences: false)
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .joined(separator: "\n")
            #expect(!codeOnly.contains("Double"), "Engine must never use Double for money: \(f.lastPathComponent)")
            #expect(!codeOnly.contains("URLSession"), "Engine must never import/use network: \(f.lastPathComponent)")
            #expect(!codeOnly.contains("import SwiftData"), "Engine must stay pure without SwiftData: \(f.lastPathComponent)")
        }
    }
}
