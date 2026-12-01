import Foundation
import AuthenticationServices
import Testing
@testable import MoneyTracker

private final class NonceFixtureBundleMarker {}

@Suite("NonceFactory & shared vectors (S-89a)")
struct NonceFactoryTests {
    private struct VectorFile: Decodable {
        struct Entry: Decodable {
            let name: String
            let raw: String
            let valid: Bool
            let sha256Hex: String?
        }
        let vectors: [Entry]
    }

    private static func loadVectors() throws -> [VectorFile.Entry] {
        let bundle = Bundle(for: NonceFixtureBundleMarker.self)
        let url = try #require(
            bundle.url(forResource: "nonce-vectors", withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: "nonce-vectors", withExtension: "json")
        )
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(VectorFile.self, from: Data(contentsOf: url)).vectors
    }

    @Test("Shared nonce-vectors.json matches SHA-256 and rejects empty input")
    func sharedVectors() throws {
        let vectors = try Self.loadVectors()
        #expect(vectors.count >= 3)
        for v in vectors {
            if v.valid {
                let expected = try #require(v.sha256Hex, "Missing sha256_hex for \(v.name)")
                let actual = try NonceFactory.hash(v.raw)
                #expect(actual == expected, "Mismatch for \(v.name)")
                #expect(actual.count == 64)
            } else {
                #expect(throws: NonceError.emptyInput) {
                    _ = try NonceFactory.hash(v.raw)
                }
            }
        }
    }

    @Test("Generates 1000 unique 43-char base64url raw nonces with 64-char lowercase hex hashes")
    func thousandUniqueNonces() throws {
        let base64URLAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        let hexLowerAllowed = CharacterSet(charactersIn: "0123456789abcdef")
        var seen = Set<String>()
        seen.reserveCapacity(1000)

        for _ in 0..<1000 {
            let pair = try NonceFactory.generate()
            #expect(pair.raw.count == 43)
            #expect(pair.raw.unicodeScalars.allSatisfy { base64URLAllowed.contains($0) })
            #expect(!pair.raw.contains("="))
            #expect(pair.hashed.count == 64)
            #expect(pair.hashed.unicodeScalars.allSatisfy { hexLowerAllowed.contains($0) })
            #expect(try NonceFactory.hash(pair.raw) == pair.hashed)
            #expect(seen.insert(pair.raw).inserted)
        }
        #expect(seen.count == 1000)
    }
}

@Suite("IdTokenNonceValidator (S-89a)")
struct IdTokenNonceCheckTests {
    private static func makeJWT(payload: [String: Any]) throws -> String {
        let headerData = try JSONSerialization.data(withJSONObject: ["alg": "RS256", "typ": "JWT"])
        let payloadData = try JSONSerialization.data(withJSONObject: payload)
        func b64url(_ data: Data) -> String {
            data.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return "\(b64url(headerData)).\(b64url(payloadData)).sig"
    }

    @Test("Matches exact nonce claim and rejects mismatched, absent, or malformed JWTs")
    func nonceChecks() throws {
        let pair = try NonceFactory.generate()
        let good = try Self.makeJWT(payload: ["sub": "u1", "nonce": pair.hashed])
        let wrong = try Self.makeJWT(payload: ["sub": "u1", "nonce": "0000"])
        let missing = try Self.makeJWT(payload: ["sub": "u1"])

        #expect(IdTokenNonceValidator.matches(idToken: good, expectedHashedNonce: pair.hashed))
        #expect(!IdTokenNonceValidator.matches(idToken: good, expectedHashedNonce: ""))
        #expect(!IdTokenNonceValidator.matches(idToken: wrong, expectedHashedNonce: pair.hashed))
        #expect(!IdTokenNonceValidator.matches(idToken: missing, expectedHashedNonce: pair.hashed))
        #expect(!IdTokenNonceValidator.matches(idToken: "only.twoparts", expectedHashedNonce: pair.hashed))
        #expect(!IdTokenNonceValidator.matches(idToken: "a.b.c.d", expectedHashedNonce: pair.hashed))
        #expect(!IdTokenNonceValidator.matches(idToken: "a.!!!notbase64!!!.c", expectedHashedNonce: pair.hashed))
    }
}

@Suite("LastLoginMethodStore (S-89a)")
struct LastLoginMethodStoreTests {
    @Test("Stores, reads, ignores unknown values, survives logout, clears on account deletion")
    func storeLifecycle() throws {
        let suiteName = "LastLoginMethodStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = LastLoginMethodStore(defaults: defaults)
        #expect(store.get() == nil)

        for method in LoginMethod.allCases {
            store.set(method)
            #expect(store.get() == method)
        }

        // Unknown raw value must return nil
        defaults.set("facebook", forKey: LastLoginMethodStore.key)
        #expect(store.get() == nil)

        // Survives simulated logout (store is not cleared on logout)
        store.set(.google)
        #expect(store.get() == .google)

        // Cleared on account deletion
        store.clear()
        #expect(store.get() == nil)
    }
}

@Suite("SocialAuthErrorMapper (S-89a)")
struct SocialAuthErrorMapperTests {
    @Test("Maps all §11.1 error cases and silences user cancellation")
    func errorMapping() {
        #expect(SocialAuthErrorMapper.messageKey(for: SocialAuthError.cancelled) == nil)
        #expect(SocialAuthErrorMapper.messageKey(for: ASAuthorizationError(.canceled)) == nil)
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: "com.google.GIDSignIn", code: -5)) == nil)

        #expect(SocialAuthErrorMapper.messageKey(for: ASAuthorizationError(.unknown)) == "auth_error_apple_account_missing")
        #expect(SocialAuthErrorMapper.messageKey(for: ASAuthorizationError(.notHandled)) == "auth_error_apple_account_missing")
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)) == "auth_error_offline")
        #expect(SocialAuthErrorMapper.messageKey(for: SocialAuthError.nonceMismatch) == "auth_error_social_retry")
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: "Auth", code: 403, userInfo: [NSLocalizedDescriptionKey: "user_banned"])) == "auth_error_account_banned")
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: "Auth", code: 429, userInfo: [NSLocalizedDescriptionKey: "over_request_rate_limit"])) == "auth_error_rate_limit")
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: "Auth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Unsupported provider: provider is not enabled"])) == "auth_error_provider_disabled")
        #expect(SocialAuthErrorMapper.messageKey(for: NSError(domain: "Auth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid login credentials"])) == "auth_error_invalid_credentials_with_social_hint")
        #expect(SocialAuthErrorMapper.messageKey(for: SocialAuthError.notConfigured(.google)) == "auth_error_google_not_configured")
        #expect(SocialAuthErrorMapper.messageKey(for: SocialAuthError.notConfigured(.apple)) == "auth_error_apple_not_configured")
    }
}

@Suite("AppleCredentialStatePolicy (S-89a)")
struct AppleCredentialStatePolicyTests {
    @Test("Only revoked with stored Apple user triggers signOut")
    func policyDecisions() {
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: nil, state: .revoked) == .skipCheck)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "", state: .revoked) == .skipCheck)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: .revoked) == .signOut)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: .authorized) == .ignore)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: .notFound) == .ignore)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: .transferred) == .ignore)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: .error) == .ignore)
        #expect(AppleCredentialStatePolicy.decide(storedAppleUserID: "001234.abc", state: nil) == .ignore)
    }
}

@Suite("RelayHintPolicy (S-89a)")
struct RelayHintPolicyTests {
    @Test("Shows only once for newly created single-identity Apple private relay user")
    func relayPolicy() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let recent = now.addingTimeInterval(-30)
        let old = now.addingTimeInterval(-180)

        #expect(RelayHintPolicy.shouldShow(
            email: "abc123@privaterelay.appleid.com",
            createdAt: recent,
            identityCount: 1,
            now: now,
            alreadyShown: false
        ))
        // Already shown -> false
        #expect(!RelayHintPolicy.shouldShow(
            email: "abc123@privaterelay.appleid.com",
            createdAt: recent,
            identityCount: 1,
            now: now,
            alreadyShown: true
        ))
        // Non-relay email -> false
        #expect(!RelayHintPolicy.shouldShow(
            email: "user@gmail.com",
            createdAt: recent,
            identityCount: 1,
            now: now,
            alreadyShown: false
        ))
        // Multiple identities -> false
        #expect(!RelayHintPolicy.shouldShow(
            email: "abc123@privaterelay.appleid.com",
            createdAt: recent,
            identityCount: 2,
            now: now,
            alreadyShown: false
        ))
        // Older than 2 minutes -> false
        #expect(!RelayHintPolicy.shouldShow(
            email: "abc123@privaterelay.appleid.com",
            createdAt: old,
            identityCount: 1,
            now: now,
            alreadyShown: false
        ))

        let suiteName = "RelayHintStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RelayHintStore(defaults: defaults)
        #expect(!store.hasShown(forUserID: "u1"))
        store.markShown(forUserID: "u1")
        #expect(store.hasShown(forUserID: "u1"))
        store.clear(forUserID: "u1")
        #expect(!store.hasShown(forUserID: "u1"))
    }
}
