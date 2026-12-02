import Foundation
import Testing
@testable import MoneyTracker

@Suite("AccountDeletionFlow & provider display (S-89e)")
@MainActor
struct AccountDeletionFlowTests {
    private final class FakeAppleCoordinator: AppleSignInCoordinating {
        var calls = 0
        var lastIncludeEmailScope: Bool?
        var nextResult: Result<AppleSignInResult, Error> = .success(
            AppleSignInResult(idToken: "id", authorizationCode: "fresh-code", userID: "sub-1", email: nil)
        )

        func signIn(hashedNonce: String, includeEmailScope: Bool) async throws -> AppleSignInResult {
            calls += 1
            lastIncludeEmailScope = includeEmailScope
            return try nextResult.get()
        }

        func checkCredentialState(userID: String) async -> AppleCredentialCheckState { .authorized }
    }

    private final class FakeRevocationClient: AppleRevocationClient, @unchecked Sendable {
        var revokedCodes: [String] = []
        var shouldFail = false

        func revoke(authorizationCode: String, accessToken: String) async throws {
            if shouldFail { throw AppleRevocationClientError.httpError(502) }
            revokedCodes.append(authorizationCode)
        }
    }

    @Test("Apple account: re-auth with empty scope -> revoke -> RPC -> clears local auth stores")
    func appleRevokeSuccess() async throws {
        let suite = "AccountDeletionFlowTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let lastStore = LastLoginMethodStore(defaults: defaults)
        let appleStore = AppleNativeUserStore(defaults: defaults)
        let relayStore = RelayHintStore(defaults: defaults)
        lastStore.set(.apple)
        appleStore.set("sub-1")
        relayStore.markShown(forUserID: "user-1")

        let apple = FakeAppleCoordinator()
        let revoker = FakeRevocationClient()
        let flow = AccountDeletionFlow(
            appleCoordinator: apple,
            revocationClient: revoker,
            lastMethodStore: lastStore,
            appleUserStore: appleStore,
            relayHintStore: relayStore
        )

        var rpcCalled = false
        let outcome = try await flow.execute(
            userID: "user-1",
            hasAppleIdentity: true,
            accessToken: "jwt-1",
            forceDeleteWithoutRevoke: false
        ) {
            rpcCalled = true
        }

        #expect(outcome == .completed)
        #expect(apple.calls == 1)
        #expect(apple.lastIncludeEmailScope == false)
        #expect(revoker.revokedCodes == ["fresh-code"])
        #expect(rpcCalled)
        #expect(lastStore.get() == nil)
        #expect(appleStore.get() == nil)
        #expect(!relayStore.hasShown(forUserID: "user-1"))
    }

    @Test("Apple revocation failure returns choice and does NOT run delete RPC")
    func appleRevokeFailureStopsBeforeRPC() async throws {
        let apple = FakeAppleCoordinator()
        let revoker = FakeRevocationClient()
        revoker.shouldFail = true
        let flow = AccountDeletionFlow(appleCoordinator: apple, revocationClient: revoker)

        var rpcCalled = false
        let outcome = try await flow.execute(
            userID: "user-1",
            hasAppleIdentity: true,
            accessToken: "jwt-1",
            forceDeleteWithoutRevoke: false
        ) {
            rpcCalled = true
        }

        #expect(outcome == .revocationFailedNeedsChoice)
        #expect(!rpcCalled)
    }

    @Test("Force delete after revocation failure skips Apple re-auth and executes RPC")
    func forceDeleteProceeds() async throws {
        let apple = FakeAppleCoordinator()
        let revoker = FakeRevocationClient()
        let flow = AccountDeletionFlow(appleCoordinator: apple, revocationClient: revoker)

        var rpcCalled = false
        let outcome = try await flow.execute(
            userID: "user-1",
            hasAppleIdentity: true,
            accessToken: "jwt-1",
            forceDeleteWithoutRevoke: true
        ) {
            rpcCalled = true
        }

        #expect(outcome == .completed)
        #expect(apple.calls == 0)
        #expect(revoker.revokedCodes.isEmpty)
        #expect(rpcCalled)
    }

    @Test("Non-Apple account skips re-auth and calls RPC directly")
    func nonAppleSkipsReauth() async throws {
        let apple = FakeAppleCoordinator()
        let revoker = FakeRevocationClient()
        let flow = AccountDeletionFlow(appleCoordinator: apple, revocationClient: revoker)

        var rpcCalled = false
        let outcome = try await flow.execute(
            userID: "user-2",
            hasAppleIdentity: false,
            accessToken: "jwt-2",
            forceDeleteWithoutRevoke: false
        ) {
            rpcCalled = true
        }

        #expect(outcome == .completed)
        #expect(apple.calls == 0)
        #expect(revoker.revokedCodes.isEmpty)
        #expect(rpcCalled)
    }

    @Test("Android migration row visible only for Apple-only accounts (§6.6)")
    func appleOnlyDetection() {
        #expect(AccountProviderFormatter.isAppleOnly(providers: ["apple"]))
        #expect(!AccountProviderFormatter.isAppleOnly(providers: ["apple", "email"]))
        #expect(!AccountProviderFormatter.isAppleOnly(providers: ["google"]))
        #expect(!AccountProviderFormatter.isAppleOnly(providers: ["email"]))
        #expect(!AccountProviderFormatter.isAppleOnly(providers: []))
        #expect(AccountProviderFormatter.label(for: ["apple", "google"]) == "Apple · Google")
    }

    @Test("Access token is read AFTER the Apple sheet via the provider (fresh session)")
    func tokenReadAfterAppleSheet() async throws {
        let suite = "AccountDeletionFlowTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let revoker = RecordingTokenRevoker()
        let flow = AccountDeletionFlow(
            appleCoordinator: FakeAppleCoordinator(),
            revocationClient: revoker,
            lastMethodStore: LastLoginMethodStore(defaults: defaults),
            appleUserStore: AppleNativeUserStore(defaults: defaults),
            relayHintStore: RelayHintStore(defaults: defaults)
        )
        let outcome = try await flow.execute(
            userID: "user-1",
            hasAppleIdentity: true,
            accessToken: "jwt-stale",
            accessTokenProvider: { "jwt-fresh" },
            forceDeleteWithoutRevoke: false
        ) {}
        #expect(outcome == .completed)
        #expect(revoker.tokens == ["jwt-fresh"])
    }

    private final class RecordingTokenRevoker: AppleRevocationClient, @unchecked Sendable {
        var tokens: [String] = []
        func revoke(authorizationCode: String, accessToken: String) async throws { tokens.append(accessToken) }
    }
}
