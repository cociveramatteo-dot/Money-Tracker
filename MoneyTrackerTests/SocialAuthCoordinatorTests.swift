import Foundation
import Testing
@testable import MoneyTracker

@Suite("SocialSignInService orchestration (S-89b)")
@MainActor
struct SocialAuthCoordinatorTests {
    private final class FakeAppleCoordinator: AppleSignInCoordinating {
        var receivedHashedNonce: String?
        var receivedIncludeEmailScope: Bool?
        var nextResult: Result<AppleSignInResult, Error> = .failure(SocialAuthError.cancelled)
        var credentialState: AppleCredentialCheckState = .authorized

        func signIn(hashedNonce: String, includeEmailScope: Bool) async throws -> AppleSignInResult {
            receivedHashedNonce = hashedNonce
            receivedIncludeEmailScope = includeEmailScope
            return try nextResult.get()
        }

        func checkCredentialState(userID: String) async -> AppleCredentialCheckState {
            credentialState
        }
    }

    private final class FakeGoogleCoordinator: GoogleSignInCoordinating {
        var receivedHashedNonce: String?
        var nextResult: Result<GoogleSignInResult, Error> = .failure(SocialAuthError.cancelled)
        var clearedCount = 0

        func signIn(hashedNonce: String) async throws -> GoogleSignInResult {
            receivedHashedNonce = hashedNonce
            return try nextResult.get()
        }

        func clearSDKSession() { clearedCount += 1 }
    }

    private final class FakeSubmitter: SocialAuthSubmitting {
        var appleCalls: [(idToken: String, rawNonce: String)] = []
        var googleCalls: [(idToken: String, accessToken: String?, rawNonce: String)] = []
        var nextError: Error?

        func signInWithApple(idToken: String, rawNonce: String) async throws {
            if let nextError { throw nextError }
            appleCalls.append((idToken, rawNonce))
        }

        func signInWithGoogle(idToken: String, accessToken: String?, rawNonce: String) async throws {
            if let nextError { throw nextError }
            googleCalls.append((idToken, accessToken, rawNonce))
        }
    }

    private static func jwt(nonce: String) throws -> String {
        let h = try JSONSerialization.data(withJSONObject: ["alg": "RS256"])
        let p = try JSONSerialization.data(withJSONObject: ["sub": "user-1", "nonce": nonce])
        func b64(_ d: Data) -> String {
            d.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return "\(b64(h)).\(b64(p)).sig"
    }

    @Test("Apple login passes hashed nonce to provider, raw nonce to Supabase, persists lastMethod and appleUser")
    func appleHappyPath() async throws {
        let suite = "SocialAuthCoordinatorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let pair = try NonceFactory.generate()
        let apple = FakeAppleCoordinator()
        let google = FakeGoogleCoordinator()
        let submitter = FakeSubmitter()
        let token = try Self.jwt(nonce: pair.hashed)
        apple.nextResult = .success(AppleSignInResult(idToken: token, authorizationCode: "code-1", userID: "apple-sub-1", email: "a@privaterelay.appleid.com"))

        let service = SocialSignInService(
            appleCoordinator: apple,
            googleCoordinator: google,
            submitter: submitter,
            lastMethodStore: LastLoginMethodStore(defaults: defaults),
            appleUserStore: AppleNativeUserStore(defaults: defaults),
            nonceGenerator: { pair }
        )

        try await service.signInWithApple()

        #expect(apple.receivedHashedNonce == pair.hashed)
        #expect(apple.receivedIncludeEmailScope == true)
        #expect(submitter.appleCalls.count == 1)
        #expect(submitter.appleCalls.first?.rawNonce == pair.raw)
        #expect(submitter.appleCalls.first?.idToken == token)
        #expect(LastLoginMethodStore(defaults: defaults).get() == .apple)
        #expect(AppleNativeUserStore(defaults: defaults).get() == "apple-sub-1")
    }

    @Test("Cached Google token with mismatched nonce aborts BEFORE calling Supabase")
    func googleNonceMismatchBlocksSupabase() async throws {
        let suite = "SocialAuthCoordinatorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let pair = try NonceFactory.generate()
        let apple = FakeAppleCoordinator()
        let google = FakeGoogleCoordinator()
        let submitter = FakeSubmitter()
        let staleToken = try Self.jwt(nonce: "stale-nonce-from-previous-attempt")
        google.nextResult = .success(GoogleSignInResult(idToken: staleToken, accessToken: "acc-1"))

        let service = SocialSignInService(
            appleCoordinator: apple,
            googleCoordinator: google,
            submitter: submitter,
            lastMethodStore: LastLoginMethodStore(defaults: defaults),
            appleUserStore: AppleNativeUserStore(defaults: defaults),
            nonceGenerator: { pair }
        )

        await #expect(throws: SocialAuthError.nonceMismatch) {
            try await service.signInWithGoogle()
        }
        #expect(submitter.googleCalls.isEmpty)
        #expect(LastLoginMethodStore(defaults: defaults).get() == nil)
    }

    @Test("Google login succeeds with matching nonce and persists lastMethod = google")
    func googleHappyPath() async throws {
        let suite = "SocialAuthCoordinatorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let pair = try NonceFactory.generate()
        let apple = FakeAppleCoordinator()
        let google = FakeGoogleCoordinator()
        let submitter = FakeSubmitter()
        let token = try Self.jwt(nonce: pair.hashed)
        google.nextResult = .success(GoogleSignInResult(idToken: token, accessToken: "acc-1"))

        let service = SocialSignInService(
            appleCoordinator: apple,
            googleCoordinator: google,
            submitter: submitter,
            lastMethodStore: LastLoginMethodStore(defaults: defaults),
            appleUserStore: AppleNativeUserStore(defaults: defaults),
            nonceGenerator: { pair }
        )

        try await service.signInWithGoogle()

        #expect(google.receivedHashedNonce == pair.hashed)
        #expect(submitter.googleCalls.count == 1)
        #expect(submitter.googleCalls.first?.rawNonce == pair.raw)
        #expect(submitter.googleCalls.first?.accessToken == "acc-1")
        #expect(LastLoginMethodStore(defaults: defaults).get() == .google)
    }

    @Test("GoogleSignInCoordinator returns notConfigured when placeholder clientID is active")
    func unconfiguredGoogleThrowsCleanly() async {
        #expect(!SocialLogin.isGoogleConfigured)
        await #expect(throws: SocialAuthError.notConfigured(.google)) {
            _ = try await GoogleSignInCoordinator.shared.signIn(hashedNonce: "abc")
        }
    }
}
