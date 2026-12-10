import Foundation
import Combine
import Supabase

// MARK: - SupabaseManager
//
// Singleton che gestisce il client Supabase e lo stato di autenticazione.
// Osservato da MoneyTrackerApp e da qualsiasi vista che ha bisogno di
// reagire al login/logout (es. SettingsView).

@MainActor
final class SupabaseManager: ObservableObject {

    static let shared = SupabaseManager()

    // MARK: - Client

    let client = SupabaseClient(
        supabaseURL: SupabaseConfig.url,
        supabaseKey: SupabaseConfig.anonKey,
        options: SupabaseClientOptions(
            auth: SupabaseClientOptions.AuthOptions(
                emitLocalSessionAsInitialSession: true
            )
        )
    )

    // MARK: - State

    /// Sessione corrente — nil = utente non loggato.
    @Published var session: Session? = nil

    /// true durante il check iniziale della sessione salvata.
    @Published var isLoading = true

    // MARK: - Init

    private init() {
        #if DEBUG
        // UI fixtures use only the demo store or an injected in-memory backend.
        guard !MoneyTrackerApp.isUITesting else {
            isLoading = false
            return
        }
        #endif
        Task { await bootstrap() }
    }

    /// Carica la sessione persistita e avvia il listener di cambio stato.
    private func bootstrap() async {
        // Prova a recuperare la sessione salvata nel Keychain.
        session = try? await client.auth.session
        isLoading = false

        // Ascolta tutti i cambi di stato futuri (login, logout, token refresh...).
        // MainActor.run garantisce che session venga aggiornato sul main thread
        // anche se il SDK Supabase consegna l'evento su un thread background.
        for await (_, newSession) in client.auth.authStateChanges {
            await MainActor.run { session = newSession }
        }
    }

    // MARK: - Computed

    var isLoggedIn: Bool { session != nil }

    /// Email dell'utente loggato, se disponibile.
    var userEmail: String? { session?.user.email }

    /// UUID dell'utente loggato.
    var userID: UUID? { session?.user.id }

    /// Access token corrente (solo in memoria, mai loggato).
    var currentAccessToken: String? { session?.accessToken }

    /// Data di creazione dell'account utente (usata da RelayHintPolicy §6.4).
    var userCreatedAt: Date? { session?.user.createdAt }

    /// Provider delle identità collegate all'account (es. ["apple"], ["google", "email"]).
    var userIdentityProviders: [String] {
        let providers = session?.user.identities?.map { $0.provider.lowercased() } ?? []
        return Array(Set(providers)).sorted()
    }

    var hasAppleIdentity: Bool {
        userIdentityProviders.contains("apple")
    }

    /// Vero solo se l'utente ha esclusivamente l'identità `apple` (nessuna `email`) — §6.6.
    var isAppleOnlyAccount: Bool {
        let providers = userIdentityProviders
        return !providers.isEmpty && providers.contains("apple") && !providers.contains("email")
    }

    // MARK: - Auth actions

    /// Registrazione con email e password.
    /// Se Supabase ha la conferma email attiva, `session` sarà nil finché
    /// l'utente non clicca il link. In quel caso mostrare un messaggio all'utente.
    func signUp(email: String, password: String) async throws {
        let response = try await client.auth.signUp(email: email, password: password)
        if response.session != nil {
            LastLoginMethodStore().set(.email)
            AppleNativeUserStore().clear()
        }
    }

    /// Login con email e password.
    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
        LastLoginMethodStore().set(.email)
        AppleNativeUserStore().clear()
    }

    /// Login nativo con Sign in with Apple tramite ID token + raw nonce (S-89b, §4.2).
    /// Passa direttamente dalla sessione Supabase (`authStateChanges`) come il login email (§10).
    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .apple,
                idToken: idToken,
                nonce: rawNonce
            )
        )
    }

    /// Login nativo con Google Sign-In tramite ID token + raw nonce (S-89b, §4.3).
    func signInWithGoogle(idToken: String, accessToken: String?, rawNonce: String) async throws {
        try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .google,
                idToken: idToken,
                accessToken: accessToken,
                nonce: rawNonce
            )
        )
        // Entrando con Google l'identità Apple nativa precedente non appartiene più all'utente corrente.
        AppleNativeUserStore().clear()
    }

    /// Logout — invalida la sessione locale e sul server.
    func signOut(expectedUser: UUID? = nil) async throws {
        if let expectedUser, client.auth.currentSession?.user.id != expectedUser { return }
        try await client.auth.signOut()
        // L'identità Apple nativa vale solo per la sessione appena chiusa.
        AppleNativeUserStore().clear()
    }

    /// Access token aggiornato: rinnova la sessione se scaduta (usato dopo i fogli di sistema, che durano a lungo).
    func freshAccessToken() async -> String? {
        if let session = try? await client.auth.session { return session.accessToken }
        return currentAccessToken
    }

    /// Invia email di reset password.
    func resetPassword(email: String) async throws {
        try await client.auth.resetPasswordForEmail(email)
    }

    /// Cambio password dall'interno dell'account: prima controlla la password attuale (chiamata a parte, che NON
    /// tocca la sessione in corso), poi imposta la nuova.
    func changePassword(current: String, new: String) async throws {
        guard let email = userEmail else { throw PasswordChangeError.generic }
        try await LivePasswordChanger(client: client).change(email: email, current: current, new: new)
    }

    /// Diritto all'oblio (GDPR art. 17): elimina definitivamente l'account Supabase
    /// dell'utente loggato e tutti i suoi dati (conti, movimenti, budget, obiettivi).
    /// Esegue una funzione lato database che opera solo sull'utente della sessione
    /// corrente (vedi migrazione `gdpr_right_to_erasure`) — irreversibile.
    /// Il chiamante deve poi ripulire lo store locale e disconnettersi.
    func deleteAccount(expectedUser: UUID? = nil) async throws {
        guard E2EFeature.isEnabled else {
            try await client.rpc("delete_own_account").execute()
            return
        }

        let activeSession = try await client.auth.session
        let owner = activeSession.user.id
        guard expectedUser == nil || expectedUser == owner else { throw CancellationError() }
        let token = activeSession.accessToken
        let pinned = SupabaseClient(
            supabaseURL: SupabaseConfig.url, supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { token }))
        )
        try await Self.deleteRemoteAccount(client: pinned)
    }

    /// The caller pins the token. Deleting auth.users cascades to both E2E tables.
    static func deleteRemoteAccount(client: SupabaseClient) async throws {
        try await client.rpc("delete_own_account").execute()
    }
}
