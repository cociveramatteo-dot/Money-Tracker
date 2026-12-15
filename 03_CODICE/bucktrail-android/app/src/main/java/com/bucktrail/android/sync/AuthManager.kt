package com.bucktrail.android.sync

import com.bucktrail.android.auth.PasswordChangeFailure
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Dove vive la sessione (Android: Keystore, `KeystoreSessionStore`; nei test: memoria). */
interface SessionStore {
    fun load(): Session?
    fun save(session: Session?)
}

class NotSignedInException : Exception("not signed in")

class PasswordChangeException(val failure: com.bucktrail.android.auth.PasswordChangeFailure) : Exception(failure.name)

/** Esito della registrazione: sessione aperta, oppure account creato in attesa di conferma via email. */
enum class SignUpResult { SignedIn, ConfirmationNeeded }

/**
 * `SupabaseManager` iOS: sessione osservabile, `isLoading` finché non è letta, accesso/registrazione/uscita/reset/eliminazione.
 * I token si rinnovano da soli; se il rinnovo viene rifiutato la sessione si chiude SENZA toccare i dati locali (come iOS).
 */
class AuthManager(
    private val api: SupabaseApi, private val store: SessionStore,
    private val nowSeconds: () -> Long = { System.currentTimeMillis() / 1000 },
) : SyncEngine.AuthGateway {
    private val _session = MutableStateFlow<Session?>(null)
    val session: StateFlow<Session?> = _session.asStateFlow()
    private val _isLoading = MutableStateFlow(true)
    val isLoading: StateFlow<Boolean> = _isLoading.asStateFlow()
    private val lock = Mutex()

    val isLoggedIn: Boolean get() = _session.value != null
    override val userId: String? get() = _session.value?.userId
    val email: String? get() = _session.value?.email

    /** Carica la sessione salvata (nessuna rete). */
    fun bootstrap() {
        _session.value = runCatching { store.load() }.getOrNull()
        _isLoading.value = false
    }

    private fun set(s: Session?) { _session.value = s; runCatching { store.save(s) } }

    suspend fun signIn(email: String, password: String) { set(api.signIn(email, password)) }

    /** Accesso nativo con ID token: finisce in `set(session)` esattamente come `signIn` (§10). */
    suspend fun signInWithIdToken(provider: String, idToken: String, rawNonce: String) {
        set(api.signInWithIdToken(provider, idToken, rawNonce))
    }

    /** Accesso con Apple dal browser: il ritorno porta un refresh token, che si scambia con la sessione vera. */
    suspend fun signInWithRefreshToken(refreshToken: String) { set(api.refresh(refreshToken)) }

    suspend fun signUp(email: String, password: String): SignUpResult {
        val s = api.signUp(email, password)
        return if (s != null) { set(s); SignUpResult.SignedIn } else SignUpResult.ConfirmationNeeded
    }

    suspend fun resetPassword(email: String) = api.recover(email)

    /**
     * Cambio password dall'account: prima controlla la password attuale con un accesso «a vuoto» (la sessione in corso
     * non viene toccata), poi imposta la nuova. Lancia [PasswordChangeException].
     */
    suspend fun changePassword(current: String, new: String) {
        val email = _session.value?.email ?: throw PasswordChangeException(PasswordChangeFailure.Generic)
        if (current == new) throw PasswordChangeException(PasswordChangeFailure.SameAsCurrent)
        try { api.signIn(email, current) }
        catch (e: ApiException) {
            throw PasswordChangeException(
                if (AuthErrors.login(e) == AuthMessage.InvalidCredentials) PasswordChangeFailure.WrongCurrent
                else if (e.kind == ErrorKind.Network) PasswordChangeFailure.Network else PasswordChangeFailure.Generic,
            )
        }
        try { authed { api.updatePassword(it, new) } }
        catch (e: NotSignedInException) { throw PasswordChangeException(PasswordChangeFailure.Generic) }
        catch (e: ApiException) {
            val r = (e.message ?: "").lowercase()
            throw PasswordChangeException(
                if (r.contains("different from the old") || r.contains("same_password") || e.code == "same_password") PasswordChangeFailure.SameAsCurrent
                else if (e.kind == ErrorKind.Network) PasswordChangeFailure.Network else PasswordChangeFailure.Generic,
            )
        }
    }

    /** Esce: chiama il server se può, ma la sessione locale si chiude comunque. */
    suspend fun signOut(expectedUser: String? = null) {
        val s = _session.value
        if (expectedUser != null && s?.userId != expectedUser) return
        set(null)
        if (s != null) runCatching { api.signOut(s.accessToken) }
    }

    /** Diritto all'oblio: RPC lato database che agisce sull'utente della sessione. */
    suspend fun deleteAccount() { authed { api.rpc("delete_own_account", it) } }

    internal suspend fun deleteAccountToken(owner: String): String = authed(expectedUser = owner) { token ->
        api.rpc("delete_own_account", token)
        token
    }

    private suspend fun validToken(forceRefresh: Boolean = false, expectedUser: String? = null): String = lock.withLock {
        val s = _session.value ?: throw NotSignedInException()
        if (expectedUser != null && s.userId != expectedUser) throw NotSignedInException()
        if (!forceRefresh && !s.isExpiring(nowSeconds())) return s.accessToken
        try {
            val fresh = api.refresh(s.refreshToken)
            if (expectedUser != null && (fresh.userId != expectedUser || _session.value != s)) {
                throw NotSignedInException()
            }
            set(fresh)
            fresh.accessToken
        } catch (e: ApiException) {
            // rifiuto esplicito = sessione scaduta: si esce senza cancellare i dati. Errori di rete/server: si tiene la sessione.
            if (_session.value == s && (e.kind == ErrorKind.Unauthorized || e.kind == ErrorKind.Client)) set(null)
            throw e
        }
    }

    /** Esegue `block` con un token valido; su 401 rinnova una volta e riprova. */
    override suspend fun <T> authed(block: suspend (token: String) -> T): T = authed(expectedUser = null, block = block)

    private suspend fun <T> authed(expectedUser: String?, block: suspend (token: String) -> T): T {
        val token = validToken(expectedUser = expectedUser)
        return try {
            block(token)
        } catch (e: ApiException) {
            if (e.kind != ErrorKind.Unauthorized) throw e
            block(validToken(forceRefresh = true, expectedUser = expectedUser))
        }
    }
}

/** Messaggio da mostrare per un errore di accesso/registrazione. La mappatura è sul testo in minuscolo (substring), come iOS. */
sealed interface AuthMessage {
    data object InvalidCredentials : AuthMessage
    data object EmailNotConfirmed : AuthMessage
    data object RateLimit : AuthMessage
    data object Offline : AuthMessage
    data object AlreadyExists : AuthMessage
    data object PasswordTooShort : AuthMessage
    data object InvalidEmail : AuthMessage
    data object GoogleUnavailable : AuthMessage
    data object GoogleNotConfigured : AuthMessage
    data object AccountBanned : AuthMessage
    data object ProviderDisabled : AuthMessage
    data object SocialRetry : AuthMessage
    data class Generic(val detail: String) : AuthMessage
}

object AuthErrors {
    private fun raw(e: Throwable) = if (e is ApiException && e.kind == ErrorKind.Network) "network" else (e.message ?: e.toString())

    fun login(e: Throwable): AuthMessage {
        val r = raw(e).lowercase()
        return when {
            r.contains("invalid login") || r.contains("invalid credentials") || r.contains("invalid email or password") -> AuthMessage.InvalidCredentials
            r.contains("email not confirmed") -> AuthMessage.EmailNotConfirmed
            r.contains("user_banned") || r.contains("user is banned") -> AuthMessage.AccountBanned
            r.contains("rate limit") || r.contains("too many") -> AuthMessage.RateLimit
            r.contains("network") || r.contains("connection") -> AuthMessage.Offline
            else -> AuthMessage.Generic(raw(e))
        }
    }

    /** Mappatura errori login social Android (§11.1, L13). Restituisce `null` se annullato dall'utente. */
    fun social(e: Throwable): AuthMessage? {
        if (e is com.bucktrail.android.auth.GoogleSignInFailure) {
            return when (e) {
                is com.bucktrail.android.auth.GoogleSignInFailure.Cancelled -> null
                is com.bucktrail.android.auth.GoogleSignInFailure.Unavailable -> AuthMessage.GoogleUnavailable
                is com.bucktrail.android.auth.GoogleSignInFailure.NotConfigured -> AuthMessage.GoogleNotConfigured
                is com.bucktrail.android.auth.GoogleSignInFailure.Network -> AuthMessage.Offline
                is com.bucktrail.android.auth.GoogleSignInFailure.NonceMismatch -> AuthMessage.SocialRetry
                is com.bucktrail.android.auth.GoogleSignInFailure.Generic -> AuthMessage.SocialRetry
            }
        }
        val r = raw(e).lowercase()
        return when {
            r.contains("cancel") -> null
            r.contains("user_banned") || r.contains("user is banned") || r.contains("banned") -> AuthMessage.AccountBanned
            r.contains("over_request_rate_limit") || r.contains("rate limit") || r.contains("too many") ||
                (e is ApiException && e.kind == ErrorKind.RateLimit) -> AuthMessage.RateLimit
            r.contains("provider is not enabled") || r.contains("unsupported provider") -> AuthMessage.ProviderDisabled
            r.contains("network") || r.contains("connection") || r.contains("offline") ||
                (e is ApiException && e.kind == ErrorKind.Network) -> AuthMessage.Offline
            r.contains("nonce") || r.contains("invalid id token") || r.contains("token") -> AuthMessage.SocialRetry
            else -> AuthMessage.SocialRetry
        }
    }

    fun signUp(e: Throwable): AuthMessage {
        val r = raw(e).lowercase()
        return when {
            r.contains("already registered") || r.contains("already exists") || r.contains("user already") -> AuthMessage.AlreadyExists
            r.contains("password") && r.contains("6") -> AuthMessage.PasswordTooShort
            r.contains("invalid email") -> AuthMessage.InvalidEmail
            r.contains("rate limit") || r.contains("too many") -> AuthMessage.RateLimit
            r.contains("network") || r.contains("connection") -> AuthMessage.Offline
            else -> AuthMessage.Generic(raw(e))
        }
    }
}
