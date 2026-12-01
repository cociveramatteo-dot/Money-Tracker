package com.bucktrail.android.auth

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

data class NoncePair(val raw: String, val hashed: String)

/**
 * Generatore nonce condiviso iOS/Android (S-89g, §4.1, L10):
 * - grezzo: 32 byte casuali -> base64url senza padding (43 caratteri; mai loggato, mai salvato)
 * - hash: hex minuscolo di SHA-256(UTF-8(grezzo)) (64 caratteri)
 */
object NonceFactory {
    const val BYTE_LENGTH = 32
    const val EXPECTED_RAW_LENGTH = 43
    const val EXPECTED_HASH_LENGTH = 64

    private val secureRandom = SecureRandom()

    fun generate(): NoncePair {
        val bytes = ByteArray(BYTE_LENGTH)
        secureRandom.nextBytes(bytes)
        val raw = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
        return NoncePair(raw = raw, hashed = hash(raw))
    }

    fun hash(raw: String): String {
        require(raw.isNotEmpty()) { "Nonce raw input must not be empty" }
        val digest = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}

/**
 * Verifica lato client la claim `nonce` del payload JWT prima di inviare il token a Supabase (§4.1).
 * Difende da token Google in cache generati con un nonce di un tentativo precedente.
 */
object IdTokenNonceValidator {
    fun extractNonce(idToken: String): String? {
        val parts = idToken.split('.')
        if (parts.size != 3 || parts[1].isEmpty()) return null
        return runCatching {
            val payloadBytes = Base64.getUrlDecoder().decode(parts[1])
            val payloadObj = Json.parseToJsonElement(payloadBytes.toString(Charsets.UTF_8)).jsonObject
            (payloadObj["nonce"] as? JsonPrimitive)?.contentOrNull
        }.getOrNull()
    }

    fun matches(idToken: String, expectedHashedNonce: String): Boolean {
        if (expectedHashedNonce.isEmpty()) return false
        val actual = extractNonce(idToken) ?: return false
        return actual == expectedHashedNonce
    }
}
