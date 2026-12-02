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
