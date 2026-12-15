package com.bucktrail.android.auth

import android.app.Activity
import com.bucktrail.android.sync.AuthErrors
import com.bucktrail.android.sync.AuthManager
import com.bucktrail.android.sync.AuthMessage

/**
 * Orchestra il login Google su Android (S-89g, §4.4, §5.2, §10):
 * 1. Genera nonce fresco (grezzo + sha256 hex)
 * 2. Chiama Credential Manager con `hashed`
 * 3. Verifica la claim `nonce` nell'idToken prima di chiamare Supabase (§4.1)
 * 4. Invia `id_token` + `raw` a `AuthManager.signInWithIdToken` (unico punto `set(session)`)
 * 5. Salva `LoginMethod.GOOGLE` in `LastLoginMethodStorage` solo a login riuscito.
 */
class SocialSignInCoordinator(
    private val auth: AuthManager,
    private val googleGateway: GoogleSignInGateway,
    private val lastMethodStore: LastLoginMethodStorage,
    private val nonceGenerator: () -> NoncePair = { NonceFactory.generate() },
) {
    /** Ritorna `null` se riuscito o se l'utente ha annullato; altrimenti il messaggio d'errore mappato. */
    suspend fun signInWithGoogle(activity: Activity?): AuthMessage? = try {
        val pair = nonceGenerator()
        val idToken = googleGateway.requestIdToken(activity, pair.hashed)
        if (!IdTokenNonceValidator.matches(idToken, pair.hashed)) {
            throw GoogleSignInFailure.NonceMismatch()
        }
        auth.signInWithIdToken("google", idToken, pair.raw)
        lastMethodStore.set(LoginMethod.GOOGLE)
        null
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        AuthErrors.social(e)
    }

    /** Ritorno dal browser: `null` se riuscito, altrimenti il messaggio d'errore. */
    suspend fun completeApple(refreshToken: String): AuthMessage? = try {
        auth.signInWithRefreshToken(refreshToken)
        lastMethodStore.set(LoginMethod.APPLE)
        null
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        AuthErrors.social(e)
    }

    companion object {
        const val APPLE_REDIRECT = "bucktrail://auth-callback"

        /** Indirizzo da aprire nel browser per «Continua con Apple» (accesso web di Supabase, ritorno in `bucktrail://auth-callback`). */
        fun appleAuthorizeUrl(supabaseUrl: String): String =
            supabaseUrl.trimEnd('/') + "/auth/v1/authorize?provider=apple&redirect_to=" +
                java.net.URLEncoder.encode(APPLE_REDIRECT, "UTF-8")

        /** Estrae il refresh token dal ritorno `bucktrail://auth-callback#access_token=…&refresh_token=…`. */
        fun refreshTokenFrom(url: String?): String? {
            if (url == null || !url.startsWith(APPLE_REDIRECT)) return null
            val fragment = url.substringAfter('#', "")
            if (fragment.isEmpty()) return null
            return fragment.split('&').map { it.split('=', limit = 2) }
                .firstOrNull { it.size == 2 && it[0] == "refresh_token" }?.get(1)?.takeIf { it.isNotBlank() }
        }
    }

    /** Chiamato al logout: pulisce lo stato Credential Manager (best effort), MA conserva `auth.lastMethod` (§5.2, §10). */
    suspend fun onSignOut() {
        googleGateway.clearCredentialState()
    }

    /** Chiamato dopo eliminazione account: pulisce sia Credential Manager sia `auth.lastMethod` (§5.2, §8.5). */
    suspend fun onAccountDeleted() {
        googleGateway.clearCredentialState()
        lastMethodStore.clear()
    }
}
