import Foundation

// MARK: - SocialSignInService (S-89b, §4.1–§4.3, §10)
//
// Orchestra:
// 1. Generazione nonce fresco (grezzo + sha256 hex)
// 2. Richiesta al fornitore nativo con `hashed`
// 3. Controllo claim `nonce` del token ricevuto (difesa da token Google in cache, §4.1)
// 4. Scambio verso Supabase con `raw` (solo se il nonce combacia)
// 5. Aggiornamento `LastLoginMethodStore` (e `AppleNativeUserStore` per Apple) solo dopo successo.

@MainActor
protocol SocialAuthSubmitting: AnyObject {
    func signInWithApple(idToken: String, rawNonce: String) async throws
    func signInWithGoogle(idToken: String, accessToken: String?, rawNonce: String) async throws
}

extension SupabaseManager: SocialAuthSubmitting {}

@MainActor
final class SocialSignInService {
    static let shared = SocialSignInService()

    private let appleCoordinator: AppleSignInCoordinating
    private let googleCoordinator: GoogleSignInCoordinating
    private let submitter: SocialAuthSubmitting
    private let lastMethodStore: LastLoginMethodStore
    private let appleUserStore: AppleNativeUserStore
    private let nonceGenerator: () throws -> NoncePair

    init(
        appleCoordinator: AppleSignInCoordinating = AppleSignInCoordinator.shared,
        googleCoordinator: GoogleSignInCoordinating = GoogleSignInCoordinator.shared,
        submitter: SocialAuthSubmitting = SupabaseManager.shared,
        lastMethodStore: LastLoginMethodStore = LastLoginMethodStore(),
        appleUserStore: AppleNativeUserStore = AppleNativeUserStore(),
        nonceGenerator: @escaping () throws -> NoncePair = { try NonceFactory.generate() }
    ) {
        self.appleCoordinator = appleCoordinator
        self.googleCoordinator = googleCoordinator
        self.submitter = submitter
        self.lastMethodStore = lastMethodStore
        self.appleUserStore = appleUserStore
        self.nonceGenerator = nonceGenerator
    }

    func signInWithApple() async throws {
        let pair = try nonceGenerator()
        let result = try await appleCoordinator.signIn(hashedNonce: pair.hashed, includeEmailScope: true)
        guard IdTokenNonceValidator.matches(idToken: result.idToken, expectedHashedNonce: pair.hashed) else {
            throw SocialAuthError.nonceMismatch
        }
        try await submitter.signInWithApple(idToken: result.idToken, rawNonce: pair.raw)
        lastMethodStore.set(.apple)
        appleUserStore.set(result.userID)
    }

    func signInWithGoogle() async throws {
        let pair = try nonceGenerator()
        let result = try await googleCoordinator.signIn(hashedNonce: pair.hashed)
        guard IdTokenNonceValidator.matches(idToken: result.idToken, expectedHashedNonce: pair.hashed) else {
            throw SocialAuthError.nonceMismatch
        }
        try await submitter.signInWithGoogle(
            idToken: result.idToken,
            accessToken: result.accessToken,
            rawNonce: pair.raw
        )
        lastMethodStore.set(.google)
        appleUserStore.clear()
    }
}
