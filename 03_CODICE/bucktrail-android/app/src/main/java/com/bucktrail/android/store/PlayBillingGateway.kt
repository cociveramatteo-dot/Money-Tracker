package com.bucktrail.android.store

import android.app.Activity
import android.content.Context
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * Implementazione Google Play Billing Library 9.x (§8.2).
 * Supporta pending purchases, auto-reconnection/backoff, obfuscatedAccountId e acknowledge.
 */
class PlayBillingGateway(context: Context) : BillingGateway {
    private val updatesFlow = MutableSharedFlow<List<BillingPurchaseRecord>>(extraBufferCapacity = 8)
    override val purchaseUpdates: Flow<List<BillingPurchaseRecord>> = updatesFlow.asSharedFlow()

    @Volatile
    private var cachedProductDetails: ProductDetails? = null

    private val listener = PurchasesUpdatedListener { result, purchases ->
        if (result.responseCode == BillingClient.BillingResponseCode.OK && purchases != null) {
            updatesFlow.tryEmit(purchases.map { it.toRecord() })
        }
    }

    private val client: BillingClient = BillingClient.newBuilder(context.applicationContext)
        .setListener(listener)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder()
                .enableOneTimeProducts()
                .build()
        )
        .enableAutoServiceReconnection()
        .build()

    private suspend fun ensureConnected(): Boolean {
        if (client.isReady) return true
        val delaysMs = listOf(1_000L, 2_000L, 4_000L, 8_000L)
        for (attempt in 0..delaysMs.size) {
            val ok = suspendCancellableCoroutine { cont ->
                client.startConnection(object : BillingClientStateListener {
                    override fun onBillingSetupFinished(result: BillingResult) {
                        if (cont.isActive) {
                            cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                        }
                    }

                    override fun onBillingServiceDisconnected() {
                        if (cont.isActive) cont.resume(false)
                    }
                })
            }
            if (ok) return true
            if (attempt < delaysMs.size) delay(delaysMs[attempt])
        }
        return false
    }

    override suspend fun queryFullProduct(): BillingProductInfo? {
        if (!ensureConnected()) return null
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(StoreConfig.FULL_PRODUCT_ID)
                        .setProductType(BillingClient.ProductType.INAPP)
                        .build()
                )
            )
            .build()
        val result = client.queryProductDetails(params)
        if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) return null
        val details = result.productDetailsList?.firstOrNull { it.productId == StoreConfig.FULL_PRODUCT_ID }
            ?: return null
        cachedProductDetails = details
        val formattedPrice = details.oneTimePurchaseOfferDetails?.formattedPrice
            ?: details.oneTimePurchaseOfferDetailsList?.firstOrNull()?.formattedPrice
            ?: return null
        return BillingProductInfo(
            productId = details.productId,
            title = details.name,
            description = details.description,
            formattedPrice = formattedPrice
        )
    }

    override suspend fun queryPurchases(): BillingQueryResult {
        if (!ensureConnected()) return BillingQueryResult.Error("billing_disconnected")
        val params = QueryPurchasesParams.newBuilder()
            .setProductType(BillingClient.ProductType.INAPP)
            .build()
        val result = client.queryPurchasesAsync(params)
        return if (result.billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
            BillingQueryResult.Success(result.purchasesList.map { it.toRecord() })
        } else {
            BillingQueryResult.Error("billing_error_${result.billingResult.responseCode}")
        }
    }

    override suspend fun launchFullPurchase(
        activity: Activity,
        obfuscatedAccountId: String?
    ): BillingLaunchResult {
        if (!ensureConnected()) return BillingLaunchResult.Error("billing_disconnected")
        if (cachedProductDetails == null) {
            queryFullProduct()
        }
        val details = cachedProductDetails ?: return BillingLaunchResult.ProductUnavailable
        val offerToken = details.oneTimePurchaseOfferDetails?.offerToken
            ?: details.oneTimePurchaseOfferDetailsList?.firstOrNull()?.offerToken

        val productParamsBuilder = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(details)
        if (!offerToken.isNullOrBlank()) {
            productParamsBuilder.setOfferToken(offerToken)
        }

        val flowBuilder = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(productParamsBuilder.build()))
        if (!obfuscatedAccountId.isNullOrBlank()) {
            flowBuilder.setObfuscatedAccountId(obfuscatedAccountId)
        }

        val result = client.launchBillingFlow(activity, flowBuilder.build())
        return when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> BillingLaunchResult.Launched
            BillingClient.BillingResponseCode.USER_CANCELED -> BillingLaunchResult.UserCancelled
            else -> BillingLaunchResult.Error("billing_launch_${result.responseCode}")
        }
    }

    override suspend fun acknowledgePurchase(purchaseToken: String): Boolean {
        if (!ensureConnected()) return false
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchaseToken)
            .build()
        val res = client.acknowledgePurchase(params)
        return res.responseCode == BillingClient.BillingResponseCode.OK
    }

    private fun Purchase.toRecord(): BillingPurchaseRecord = BillingPurchaseRecord(
        productIds = products,
        purchaseToken = purchaseToken,
        orderId = orderId,
        purchaseState = when (purchaseState) {
            Purchase.PurchaseState.PURCHASED -> BillingPurchaseState.PURCHASED
            Purchase.PurchaseState.PENDING -> BillingPurchaseState.PENDING
            else -> BillingPurchaseState.UNSPECIFIED
        },
        isAcknowledged = isAcknowledged,
        originalJson = originalJson,
        signatureBase64 = signature
    )
}
