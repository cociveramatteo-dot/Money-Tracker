package com.bucktrail.android.store

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class CachedServerEntitlement(
    val userId: String,
    val grantState: ServerGrantState,
    val trialStartedAtEpochSeconds: Long?
)

data class StoreSecureState(
    val cachedFullPurchase: Boolean = false,
    val clockState: TrustedClockState = TrustedClockState(),
    val serverEntitlement: CachedServerEntitlement? = null,
    val hasShownThankYou: Boolean = false,
    val hasShownExpiredModal: Boolean = false
)

interface StorePersistence {
    fun loadSecureState(): StoreSecureState
    fun saveSecureState(state: StoreSecureState)
    fun loadLocalTrialAnchor(): LocalTrialAnchor?
    fun saveLocalTrialAnchor(anchor: LocalTrialAnchor)
}

interface AndroidClockProvider {
    fun deviceEpochSeconds(): Long
    fun uptimeSeconds(): Long
    fun bootId(): String
}

class LiveAndroidClockProvider(private val context: Context) : AndroidClockProvider {
    override fun deviceEpochSeconds(): Long = System.currentTimeMillis() / 1000L
    override fun uptimeSeconds(): Long = SystemClock.elapsedRealtime() / 1000L
    override fun bootId(): String {
        val count = runCatching {
            Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1)
        }.getOrDefault(-1)
        return "boot-$count"
    }
}

class InMemoryStorePersistence(
    private var secure: StoreSecureState = StoreSecureState(),
    private var anchor: LocalTrialAnchor? = null
) : StorePersistence {
    override fun loadSecureState(): StoreSecureState = secure
    override fun saveSecureState(state: StoreSecureState) { secure = state }
    override fun loadLocalTrialAnchor(): LocalTrialAnchor? = anchor
    override fun saveLocalTrialAnchor(anchor: LocalTrialAnchor) { this.anchor = anchor }
}

/**
 * Persistenza Android S-92f:
 * - Inizio prova locale: `SharedPreferences("store_trial")` in chiaro (§6.1, §16 S-92f).
 *   Nota: `AndroidManifest.xml` ha `android:allowBackup="false"`, quindi la reinstallazione senza account
 *   riparte vuota (R4 già accettato in §10.1/§19).
 * - Cache acquisto + TrustedClock + serverGrant: cifrati AES-256-GCM con chiave AndroidKeyStore (§18.2.11).
 */
class AndroidStorePersistence(context: Context) : StorePersistence {
    private val trialPrefs = context.getSharedPreferences("store_trial", Context.MODE_PRIVATE)
    private val securePrefs = context.getSharedPreferences("store_secure_v1", Context.MODE_PRIVATE)
    private val keyAlias = "bucktrail_store_cache_aes_v1"

    override fun loadLocalTrialAnchor(): LocalTrialAnchor? {
        if (!trialPrefs.contains("start")) return null
        return LocalTrialAnchor(
            startEpochSeconds = trialPrefs.getLong("start", 0L),
            verified = trialPrefs.getBoolean("verified", false),
            uptimeAtStartSeconds = trialPrefs.getLong("uptime", 0L),
            bootId = trialPrefs.getString("bootId", "") ?: ""
        )
    }

    override fun saveLocalTrialAnchor(anchor: LocalTrialAnchor) {
        trialPrefs.edit()
            .putLong("start", anchor.startEpochSeconds)
            .putBoolean("verified", anchor.verified)
            .putLong("uptime", anchor.uptimeAtStartSeconds)
            .putString("bootId", anchor.bootId)
            .apply()
    }

    override fun loadSecureState(): StoreSecureState {
        val blob = securePrefs.getString("blob", null) ?: return StoreSecureState()
        val plain = decrypt(blob) ?: return StoreSecureState()
        return parseState(plain)
    }

    override fun saveSecureState(state: StoreSecureState) {
        val encoded = serializeState(state)
        val cipher = encrypt(encoded) ?: return
        securePrefs.edit().putString("blob", cipher).apply()
    }

    private fun getOrCreateKey(): SecretKey? = runCatching {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(keyAlias, null) as? SecretKey) ?: run {
            val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            gen.init(
                KeyGenParameterSpec.Builder(
                    keyAlias,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build()
            )
            gen.generateKey()
        }
    }.getOrNull()

    private fun encrypt(plain: String): String? = runCatching {
        val key = getOrCreateKey() ?: return null
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val iv = cipher.iv
        val ct = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        Base64.getEncoder().encodeToString(iv) + ":" + Base64.getEncoder().encodeToString(ct)
    }.getOrNull()

    private fun decrypt(blob: String): String? = runCatching {
        val parts = blob.split(":")
        if (parts.size != 2) return null
        val key = getOrCreateKey() ?: return null
        val iv = Base64.getDecoder().decode(parts[0])
        val ct = Base64.getDecoder().decode(parts[1])
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
        String(cipher.doFinal(ct), Charsets.UTF_8)
    }.getOrNull()

    private fun serializeState(s: StoreSecureState): String = listOf(
        if (s.cachedFullPurchase) "1" else "0",
        s.clockState.hwmEpochSeconds?.toString() ?: "",
        s.clockState.offsetSeconds?.toString() ?: "",
        s.clockState.offsetUpdatedAtEpochSeconds?.toString() ?: "",
        s.clockState.uptimeAtHwmSeconds?.toString() ?: "",
        s.clockState.bootId ?: "",
        s.serverEntitlement?.userId ?: "",
        s.serverEntitlement?.grantState?.name ?: "",
        s.serverEntitlement?.trialStartedAtEpochSeconds?.toString() ?: "",
        if (s.hasShownThankYou) "1" else "0",
        if (s.hasShownExpiredModal) "1" else "0"
    ).joinToString("|")

    private fun parseState(raw: String): StoreSecureState {
        val p = raw.split("|")
        if (p.size < 11) return StoreSecureState()
        val serverUid = p[6].ifBlank { null }
        val serverGrant = p[7].ifBlank { null }?.let { runCatching { ServerGrantState.valueOf(it) }.getOrNull() }
        return StoreSecureState(
            cachedFullPurchase = p[0] == "1",
            clockState = TrustedClockState(
                hwmEpochSeconds = p[1].toLongOrNull(),
                offsetSeconds = p[2].toLongOrNull(),
                offsetUpdatedAtEpochSeconds = p[3].toLongOrNull(),
                uptimeAtHwmSeconds = p[4].toLongOrNull(),
                bootId = p[5].ifBlank { null }
            ),
            serverEntitlement = if (serverUid != null && serverGrant != null) {
                CachedServerEntitlement(
                    userId = serverUid,
                    grantState = serverGrant,
                    trialStartedAtEpochSeconds = p[8].toLongOrNull()
                )
            } else null,
            hasShownThankYou = p[9] == "1",
            hasShownExpiredModal = p[10] == "1"
        )
    }
}
