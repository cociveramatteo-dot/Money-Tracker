import Foundation

// MARK: - AccountDeletionFlow (S-89e, §8.1, §8.5, TN3194)
//
// Se l'utente ha un'identità `apple`, prima di chiamare `delete_own_account` richiede
// una ri-autenticazione Sign in with Apple (scope vuoto, nonce fresco) e invia il
// `authorizationCode` alla Edge Function `apple-revoke`.
// Se la revoca fallisce o viene annullata, NON cancella l'account ma chiede all'utente
// («Elimina comunque» / «Annulla») con le istruzioni di revoca manuale (TN3194).
// Dopo la cancellazione riuscita pulisce `LastLoginMethodStore`, `AppleNativeUserStore` e `RelayHintStore`.

nonisolated enum AccountDeletionOutcome: Equatable, Sendable {
    case completed
    case revocationFailedNeedsChoice
}

protocol AppleRevocationClient: Sendable {
    func revoke(authorizationCode: String, accessToken: String) async throws
}

nonisolated enum AppleRevocationClientError: Error, Equatable, Sendable {
    case httpError(Int)
}

struct SupabaseAppleRevocationClient: AppleRevocationClient {
    let baseURL: URL
    let anonKey: String
    let session: URLSession

    init(
        baseURL: URL = SupabaseConfig.url,
        anonKey: String = SupabaseConfig.anonKey,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.session = session
    }

    func revoke(authorizationCode: String, accessToken: String) async throws {
        let url = baseURL.appendingPathComponent("functions/v1/apple-revoke")
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["code": authorizationCode])

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw AppleRevocationClientError.httpError(status)
        }
    }
}

@MainActor
final class AccountDeletionFlow {
    private let appleCoordinator: AppleSignInCoordinating
    private let revocationClient: AppleRevocationClient
    private let lastMethodStore: LastLoginMethodStore
    private let appleUserStore: AppleNativeUserStore
    private let relayHintStore: RelayHintStore
    private let nonceGenerator: () throws -> NoncePair

    init(
        appleCoordinator: AppleSignInCoordinating = AppleSignInCoordinator.shared,
        revocationClient: AppleRevocationClient = SupabaseAppleRevocationClient(),
        lastMethodStore: LastLoginMethodStore = LastLoginMethodStore(),
        appleUserStore: AppleNativeUserStore = AppleNativeUserStore(),
        relayHintStore: RelayHintStore = RelayHintStore(),
        nonceGenerator: @escaping () throws -> NoncePair = { try NonceFactory.generate() }
    ) {
        self.appleCoordinator = appleCoordinator
        self.revocationClient = revocationClient
        self.lastMethodStore = lastMethodStore
        self.appleUserStore = appleUserStore
        self.relayHintStore = relayHintStore
        self.nonceGenerator = nonceGenerator
    }

    func execute(
        userID: String?,
        hasAppleIdentity: Bool,
        accessToken: String?,
        accessTokenProvider: (() async -> String?)? = nil,
        forceDeleteWithoutRevoke: Bool = false,
        performDelete: () async throws -> Void
    ) async throws -> AccountDeletionOutcome {
        if hasAppleIdentity && !forceDeleteWithoutRevoke {
            do {
                let pair = try nonceGenerator()
                let reauth = try await appleCoordinator.signIn(hashedNonce: pair.hashed, includeEmailScope: false)
                // Il token si legge DOPO il foglio Apple (può durare a lungo): se serve la sessione si rinnova.
                let freshToken: String?
                if let accessTokenProvider { freshToken = await accessTokenProvider() } else { freshToken = accessToken }
                guard let code = reauth.authorizationCode, !code.isEmpty,
                      let token = freshToken, !token.isEmpty else {
                    return .revocationFailedNeedsChoice
                }
                try await revocationClient.revoke(authorizationCode: code, accessToken: token)
            } catch {
                return .revocationFailedNeedsChoice
            }
        }

        try await performDelete()

        // §8.5: pulizia stato locale login dopo eliminazione account riuscita
        lastMethodStore.clear()
        appleUserStore.clear()
        if let userID, !userID.isEmpty {
            relayHintStore.clear(forUserID: userID)
        }
        return .completed
    }
}

/// Formatta l'elenco dei metodi di accesso per Impostazioni → Account (S-89e).
nonisolated enum AccountProviderFormatter {
    static func label(for providers: [String], bundle: Bundle = .main) -> String {
        let normalized = Set(providers.map { $0.lowercased() })
        var names: [String] = []
        if normalized.contains("apple") { names.append("Apple") }
        if normalized.contains("google") { names.append("Google") }
        if normalized.contains("email") || names.isEmpty {
            names.append(bundle.localizedString(forKey: "auth_provider_email", value: "Email", table: nil))
        }
        return names.joined(separator: " · ")
    }

    static func isAppleOnly(providers: [String]) -> Bool {
        let normalized = Set(providers.map { $0.lowercased() })
        return !normalized.isEmpty && normalized.contains("apple") && !normalized.contains("email")
    }
}
