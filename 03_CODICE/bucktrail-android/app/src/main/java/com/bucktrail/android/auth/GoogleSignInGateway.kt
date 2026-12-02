package com.bucktrail.android.auth

import android.app.Activity
import android.content.Context
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException
import androidx.credentials.exceptions.NoCredentialException
import com.bucktrail.android.BuildConfig
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import java.io.IOException

/** Configurazione unica del login social su Android (S-89g, D1 b: solo Google + Email). */
object SocialAuthConfig {
    val isEnabled: Boolean get() = BuildConfig.SOCIAL_LOGIN_ENABLED
    val googleWebClientId: String get() = BuildConfig.GOOGLE_WEB_CLIENT_ID

    fun isGoogleConfigured(clientId: String = googleWebClientId): Boolean {
        val trimmed = clientId.trim()
        return trimmed.isNotEmpty() &&
            !trimmed.contains("[DA COMPLETARE]") &&
            trimmed.endsWith(".apps.googleusercontent.com")
    }
}

sealed class GoogleSignInFailure(message: String) : Exception(message) {
    class Cancelled : GoogleSignInFailure("cancelled")
    class Unavailable : GoogleSignInFailure("google_unavailable")
    class NotConfigured : GoogleSignInFailure("google_not_configured")
    class Network(detail: String) : GoogleSignInFailure(detail)
    class NonceMismatch : GoogleSignInFailure("nonce_mismatch")
    class Generic(detail: String) : GoogleSignInFailure(detail)
}

interface GoogleSignInGateway {
    suspend fun requestIdToken(activity: Activity?, hashedNonce: String): String
    suspend fun clearCredentialState()
}

/**
 * Implementazione nativa Android con Credential Manager (`GetSignInWithGoogleOption`, L4, L13).
 * Nessun ripiego web PKCE, nessuna libreria GoogleSignIn legacy, nessun Apple su Android (D1 b).
 */
class CredentialManagerGoogleSignInGateway(
    private val appContext: Context,
    private val webClientId: String = SocialAuthConfig.googleWebClientId,
) : GoogleSignInGateway {

    override suspend fun requestIdToken(activity: Activity?, hashedNonce: String): String {
        if (!SocialAuthConfig.isGoogleConfigured(webClientId)) {
            throw GoogleSignInFailure.NotConfigured()
        }
        val host = activity ?: throw GoogleSignInFailure.Generic("Missing activity")
        val option = GetSignInWithGoogleOption.Builder(webClientId.trim())
            .setNonce(hashedNonce)
            .build()
        val request = GetCredentialRequest.Builder()
            .addCredentialOption(option)
            .build()
        val manager = CredentialManager.create(host)
        return try {
            val response = manager.getCredential(host, request)
            val credential = response.credential
            if (credential is CustomCredential &&
                credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
            ) {
                GoogleIdTokenCredential.createFrom(credential.data).idToken
            } else {
                throw GoogleSignInFailure.Generic("Unexpected credential type")
            }
        } catch (_: GetCredentialCancellationException) {
            throw GoogleSignInFailure.Cancelled()
        } catch (_: NoCredentialException) {
            throw GoogleSignInFailure.Unavailable()
        } catch (_: GetCredentialProviderConfigurationException) {
            throw GoogleSignInFailure.Unavailable()
        } catch (e: IOException) {
            throw GoogleSignInFailure.Network(e.message ?: "network")
        } catch (e: GoogleSignInFailure) {
            throw e
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            val msg = (e.message ?: "").lowercase()
            when {
                msg.contains("cancel") -> throw GoogleSignInFailure.Cancelled()
                msg.contains("network") || msg.contains("timeout") || msg.contains("connection") ->
                    throw GoogleSignInFailure.Network(e.message ?: "network")
                msg.contains("play services") || msg.contains("no credential") ->
                    throw GoogleSignInFailure.Unavailable()
                else -> throw GoogleSignInFailure.Generic(e.message ?: e.javaClass.simpleName)
            }
        }
    }

    override suspend fun clearCredentialState() {
        runCatching {
            CredentialManager.create(appContext).clearCredentialState(ClearCredentialStateRequest())
        }
    }
}
