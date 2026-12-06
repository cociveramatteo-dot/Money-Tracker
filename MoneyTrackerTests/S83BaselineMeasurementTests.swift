import Foundation
import Testing
@testable import MoneyTracker

@Suite("S-83f0 parser measurement")
struct S83BaselineMeasurementTests {
    private struct Expected: Decodable {
        let outcome: String?
        let amountCents: Int64?
        let currency: String?
        let direction: String?
        let kind: String?
        let last4: String?
        let merchantContains: String?
    }

    private struct Sample: Decodable {
        let id: String
        let group: String
        let channel: String
        let sourceLabel: String
        let sourceId: String
        let title: String
        let subtitle: String
        let body: String
        let postedAtEpochSeconds: Int64
        let requiredFields: [String]
        let expected: Expected?
    }

    private struct Corpus: Decodable {
        let samples: [Sample]
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func measurementFixture() throws -> Data {
        try Data(contentsOf: repoRoot()
            .appendingPathComponent("MoneyTrackerTests/Fixtures/s83f0-baseline-v1.json"))
    }

    private func compare(_ expected: String, _ actual: String?, contains: Bool = false) -> [String: String] {
        guard let actual else {
            return ["expected": expected, "actual": "<missing>", "status": "missing"]
        }
        let matches = contains
            ? actual.localizedCaseInsensitiveContains(expected)
            : actual == expected
        return ["expected": expected, "actual": actual, "status": matches ? "correct" : "wrong"]
    }

    @Test("iOS and Android measurement fixture bytes are identical")
    func sharedFixtureParity() throws {
        let ios = try measurementFixture()
        let android = try Data(contentsOf: repoRoot()
            .appendingPathComponent("03_CODICE/bucktrail-android/app/src/test/resources/s83f0-baseline-v1.json"))
        #expect(ios == android)
    }

    @Test("Measure all positive and negative samples without baseline assertions")
    func measureCurrentParser() throws {
        let corpus = try JSONDecoder().decode(Corpus.self, from: measurementFixture())
        #expect(corpus.samples.filter { $0.group == "movement" }.count == 19)
        #expect(corpus.samples.filter { $0.group == "negative" }.count == 8)

        let profilesURL = repoRoot().appendingPathComponent("MoneyTracker/BankNotifications/Engine/bank-profiles-v1.json")
        let profiles = try JSONDecoder().decode(
            BankProfilesFile.self,
            from: Data(contentsOf: profilesURL)
        ).profiles
        let utc = TimeZone(secondsFromGMT: 0)!

        for sample in corpus.samples {
            let envelope = BankNotificationEnvelope(
                channel: try #require(BankNotificationChannel(rawValue: sample.channel)),
                sourceId: sample.sourceId,
                sourceLabel: sample.sourceLabel,
                title: sample.title,
                subtitle: sample.subtitle,
                body: sample.body,
                postedAtEpochSeconds: sample.postedAtEpochSeconds
            )
            let result = BankNotificationEngine.parse(
                envelope: envelope,
                profiles: profiles,
                appCurrency: "EUR",
                timeZone: utc
            )
            let actualMerchant = result.cleanedMerchant ?? result.displayName.nilIfEmpty
            var comparisons: [String: [String: String]] = [:]
            if let expected = sample.expected {
                if let value = expected.outcome {
                    comparisons["outcome"] = compare(value, result.outcome.rawValue)
                }
                if let value = expected.amountCents {
                    comparisons["amountCents"] = compare(String(value), result.amount.map { String($0.cents) })
                }
                if let value = expected.currency {
                    comparisons["currency"] = compare(value, result.amount?.currency)
                }
                if let value = expected.direction {
                    comparisons["direction"] = compare(value, result.direction.rawValue)
                }
                if let value = expected.kind {
                    comparisons["kind"] = compare(value, result.kind.rawValue)
                }
                if let value = expected.last4 {
                    comparisons["last4"] = compare(value, result.last4)
                }
                if let value = expected.merchantContains {
                    comparisons["merchantContains"] = compare(value, actualMerchant, contains: true)
                }
            }

            let complete = sample.group == "movement"
                && result.outcome == .draft
                && sample.requiredFields.allSatisfy { field in
                    switch field {
                    case "amount": result.amount != nil
                    case "currency": result.amount?.currency.isEmpty == false
                    case "direction": result.direction != .unknown
                    case "last4": result.last4?.isEmpty == false
                    case "merchant": actualMerchant?.isEmpty == false
                    default: false
                    }
                }
            let record: [String: Any] = [
                "platform": "iOS",
                "id": sample.id,
                "outcome": result.outcome.rawValue,
                "amountCents": result.amount?.cents as Any? ?? NSNull(),
                "currency": result.amount?.currency as Any? ?? NSNull(),
                "direction": result.direction.rawValue,
                "kind": result.kind.rawValue,
                "last4": result.last4 as Any? ?? NSNull(),
                "merchant": actualMerchant as Any? ?? NSNull(),
                "completeDraft": complete,
                "fieldComparisons": comparisons
            ]
            let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
            print("S83F0_RESULT \(String(decoding: data, as: UTF8.self))")
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
