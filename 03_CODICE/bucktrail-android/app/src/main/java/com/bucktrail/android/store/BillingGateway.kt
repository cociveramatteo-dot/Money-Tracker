package com.bucktrail.android.store

import android.app.Activity
import android.util.Base64
import kotlinx.coroutines.flow.Flow
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.X509EncodedKeySpec

data class BillingProductInfo(
    val productId: String,
    val title: String,
    val description: String,
    val formattedPrice: String
)

enum class BillingPurchaseState {
    PURCHASED, PENDING, UNSPECIFIED
}

data class BillingPurchaseRecord(
    val productIds: List<String>,
    val purchaseToken: String,
    val orderId: String?,
    val purchaseState: BillingPurchaseState,
    val isAcknowledged: Boolean,
    val originalJson: String,
    val signatureBase64: String
)

sealed interface BillingQueryResult {
    data class Success(val purchases: List<BillingPurchaseRecord>) : BillingQueryResult
    data class Error(val message: String) : BillingQueryResult
}

sealed interface BillingLaunchResult {
    data object Launched : BillingLaunchResult
    data object ProductUnavailable : BillingLaunchResult
    data object UserCancelled : BillingLaunchResult
    data class Error(val message: String) : BillingLaunchResult
}

interface BillingGateway {
    val purchaseUpdates: Flow<List<BillingPurchaseRecord>>
    suspend fun queryFullProduct(): BillingProductInfo?
    suspend fun queryPurchases(): BillingQueryResult
    suspend fun launchFullPurchase(activity: Activity, obfuscatedAccountId: String?): BillingLaunchResult
    suspend fun acknowledgePurchase(purchaseToken: String): Boolean
}

/**
 * Verifica firma RSA-SHA1 delle ricevute Google Play (chiave pubblica base64 di Play Console, §8.2.4).
 * Non è un segreto: sta in `BuildConfig.PLAY_LICENSE_PUBLIC_KEY`.
 */
object PlaySignatureVerifier {
    fun verify(
        base64PublicKey: String,
        signedData: String,
        signatureBase64: String
    ): Boolean {
        if (base64PublicKey.isBlank() || base64PublicKey.contains("[DA COMPLETARE]")) {
            return false
        }
        if (signedData.isBlank() || signatureBase64.isBlank()) {
            return false
        }
        return runCatching {
            val keyBytes = java.util.Base64.getDecoder().decode(base64PublicKey.trim())
            val keySpec = X509EncodedKeySpec(keyBytes)
            val publicKey = KeyFactory.getInstance("RSA").generatePublic(keySpec)
            val sig = Signature.getInstance("SHA1withRSA")
            sig.initVerify(publicKey)
            sig.update(signedData.toByteArray(Charsets.UTF_8))
            val sigBytes = java.util.Base64.getDecoder().decode(signatureBase64.trim())
            sig.verify(sigBytes)
        }.getOrDefault(false)
    }
}
