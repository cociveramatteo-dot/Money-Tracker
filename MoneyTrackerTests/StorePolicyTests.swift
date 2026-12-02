import Foundation
import Testing
@testable import MoneyTracker

@Suite("Store Policy & TrustedClock Shared Vectors (S-92a)")
struct StorePolicyTests {
    private struct VectorFile: Decodable {
        let version: Int
        let policy: [PolicyCase]
        let remainingDisplay: [RemainingCase]
        let trustedClock: [ClockCase]
        let sha256: [HashCase]
        let httpDate: [HttpDateCase]
    }

    private struct PolicyCase: Decodable {
        let id: String
        let isDemo: Bool
        let storePurchase: String
        let cachedPurchase: Bool
        let serverGrant: String
        let trialStarts: [TimeInterval]
        let now: TimeInterval
        let expectedState: String
        let expectedReason: String?
        let expectedPending: Bool
        let expectedUpdateCache: Bool
        let expectedClearCache: Bool
        let expectedRemainingSeconds: TimeInterval?
        let expectedRemainingDisplay: String?
    }

    private struct RemainingCase: Decodable {
        let id: String
        let remainingSeconds: TimeInterval
        let expected: String
        let showHomeBanner: Bool
    }

    private struct RawClockState: Decodable {
        let hwm: TimeInterval?
        let offset: TimeInterval?
        let offsetUpdatedAt: TimeInterval?
        let uptimeAtHwm: TimeInterval?
        let bootId: String?

        func toModel() -> TrustedClockState {
            TrustedClockState(
                hwmEpochSeconds: hwm,
                offsetSeconds: offset,
                offsetUpdatedAtEpochSeconds: offsetUpdatedAt,
                uptimeAtHwmSeconds: uptimeAtHwm,
                bootId: bootId
            )
        }
    }

    private struct RawAnchor: Decodable {
        let start: TimeInterval
        let verified: Bool
        let uptimeAtStart: TimeInterval
        let bootId: String

        func toModel() -> LocalTrialAnchor {
            LocalTrialAnchor(
                startEpochSeconds: start,
                verified: verified,
                uptimeAtStartSeconds: uptimeAtStart,
                bootId: bootId
            )
        }
    }

    private struct ClockCase: Decodable {
        let id: String
        let action: String?
        let state: RawClockState?
        let anchor: RawAnchor?
        let device: TimeInterval?
        let server: TimeInterval?
        let uptime: TimeInterval
        let bootId: String
        let expectedNow: TimeInterval?
        let expectedHwm: TimeInterval?
        let expectedOffset: TimeInterval?
        let expectedStart: TimeInterval?
        let expectedVerified: Bool?
    }

    private struct HashCase: Decodable {
        let id: String
        let input: String
        let expected: String
    }

    private struct HttpDateCase: Decodable {
        let id: String
        let header: String
        let expected: TimeInterval?
    }

    private func loadVectors() throws -> VectorFile {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let fixtureURL = testFileURL
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/store-vectors.json")
        let data = try Data(contentsOf: fixtureURL)
        return try JSONDecoder().decode(VectorFile.self, from: data)
    }

    private func formatDisplay(_ display: TrialRemainingDisplay) -> String {
        switch display {
        case .lessThanOneDay: return "lessThanOneDay"
        case .days(let n): return "days:\(n)"
        }
    }

    @Test("All policy vectors match §6.2 and §6.3")
    func policyVectors() throws {
        let file = try loadVectors()
        #expect(file.policy.count >= 18)

        for c in file.policy {
            let storePurchase = try #require(StorePurchaseState(rawValue: c.storePurchase))
            let serverGrant = try #require(ServerGrantState(rawValue: c.serverGrant))
            let eval = EntitlementPolicy.evaluate(
                EntitlementInputs(
                    isDemo: c.isDemo,
                    storePurchase: storePurchase,
                    cachedPurchase: c.cachedPurchase,
                    serverGrant: serverGrant,
                    knownTrialStartsEpochSeconds: c.trialStarts,
                    nowEpochSeconds: c.now
                )
            )

            #expect(eval.purchasePending == c.expectedPending, "\(c.id): pending mismatch")
            #expect(eval.shouldUpdateCachedPurchase == c.expectedUpdateCache, "\(c.id): updateCache mismatch")
            #expect(eval.shouldClearCachedPurchase == c.expectedClearCache, "\(c.id): clearCache mismatch")

            switch eval.state {
            case .full(let reason):
                #expect(c.expectedState == "full", "\(c.id): expected \(c.expectedState)")
                #expect(reason.rawValue == c.expectedReason, "\(c.id): reason mismatch")
            case .trial(_, let remaining):
                #expect(c.expectedState == "trial", "\(c.id): expected \(c.expectedState)")
                if let expRem = c.expectedRemainingSeconds {
                    #expect(remaining == expRem, "\(c.id): remaining mismatch")
                }
                if let expDisp = c.expectedRemainingDisplay {
                    #expect(formatDisplay(EntitlementPolicy.remainingDisplay(remainingSeconds: remaining)) == expDisp, "\(c.id): display mismatch")
                }
            case .notStarted:
                #expect(c.expectedState == "notStarted", "\(c.id): expected \(c.expectedState)")
            case .expired:
                #expect(c.expectedState == "expired", "\(c.id): expected \(c.expectedState)")
            case .loading:
                Issue.record("\(c.id): evaluate must never return .loading")
            }
        }
    }

    @Test("Remaining display and D9 Home banner threshold vectors")
    func remainingDisplayVectors() throws {
        let file = try loadVectors()
        for c in file.remainingDisplay {
            let actual = formatDisplay(EntitlementPolicy.remainingDisplay(remainingSeconds: c.remainingSeconds))
            #expect(actual == c.expected, "\(c.id): display mismatch")
            let show = EntitlementPolicy.shouldShowHomeTrialBanner(remainingSeconds: c.remainingSeconds)
            #expect(show == c.showHomeBanner, "\(c.id): banner mismatch")
        }
    }

    @Test("TrustedClock vectors match §10.2")
    func trustedClockVectors() throws {
        let file = try loadVectors()
        for c in file.trustedClock {
            switch c.action ?? "now" {
            case "now":
                let state = try #require(c.state).toModel()
                let device = try #require(c.device)
                let reading = TrustedClock.now(state: state, deviceEpochSeconds: device, uptimeSeconds: c.uptime, bootId: c.bootId)
                #expect(reading.nowEpochSeconds == c.expectedNow, "\(c.id): now mismatch")
                #expect(reading.updatedState.hwmEpochSeconds == c.expectedHwm, "\(c.id): hwm mismatch")
            case "applyServer":
                let state = try #require(c.state).toModel()
                let server = try #require(c.server)
                let device = try #require(c.device)
                let updated = TrustedClock.applyServerTime(state: state, serverEpochSeconds: server, deviceEpochSeconds: device, uptimeSeconds: c.uptime, bootId: c.bootId)
                #expect(updated.offsetSeconds == c.expectedOffset, "\(c.id): offset mismatch")
                #expect(updated.hwmEpochSeconds == c.expectedHwm, "\(c.id): hwm mismatch")
            case "reconcile":
                let anchor = try #require(c.anchor).toModel()
                let server = try #require(c.server)
                let reconciled = TrustedClock.reconcileLocalTrialAnchor(anchor: anchor, serverEpochSeconds: server, uptimeSeconds: c.uptime, bootId: c.bootId)
                #expect(reconciled.startEpochSeconds == c.expectedStart, "\(c.id): start mismatch")
                #expect(reconciled.verified == c.expectedVerified, "\(c.id): verified mismatch")
            default:
                Issue.record("Unknown action \(c.action ?? "")")
            }
        }
    }

    @Test("SHA-256 and HTTP Date parsing vectors")
    func hashAndDateVectors() throws {
        let file = try loadVectors()
        for c in file.sha256 {
            #expect(EntitlementPolicy.sha256Hex(c.input) == c.expected, "\(c.id)")
        }
        for c in file.httpDate {
            #expect(TrustedClock.parseHTTPDate(c.header) == c.expected, "\(c.id)")
        }
    }

    @Test("Release switch defaults off while Debug paywall is active")
    func releaseConfigSafety() {
        #expect(StoreConfig.isEnabledInRelease == false)
        #expect(StoreConfig.isPaywallEnabled == true)
        #expect(StoreConfig.fullProductID == "bucktrail.full")
        #expect(StoreConfig.trialProductID == "bucktrail.trial7d")
    }
}
