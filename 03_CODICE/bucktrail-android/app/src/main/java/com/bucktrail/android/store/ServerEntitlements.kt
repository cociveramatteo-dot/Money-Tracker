package com.bucktrail.android.store

import com.bucktrail.android.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.format.DateTimeFormatter

data class ServerEntitlementResponse(
    val grantState: ServerGrantState,
    val trialStartedAtEpochSeconds: Long?
)

sealed interface VerifyPurchaseResult {
    data object Verified : VerifyPurchaseResult
    data object AlreadyLinked : VerifyPurchaseResult
    data object AccountMismatch : VerifyPurchaseResult
    data class Rejected(val code: Int) : VerifyPurchaseResult
    data object RetryableError : VerifyPurchaseResult
}

interface StoreHttpTransport {
    suspend fun send(
        method: String,
        url: String,
        headers: Map<String, String>,
        body: String?
    ): Pair<Int, String>
}

class UrlConnectionStoreTransport : StoreHttpTransport {
    override suspend fun send(
        method: String,
        url: String,
        headers: Map<String, String>,
        body: String?
    ): Pair<Int, String> = withContext(Dispatchers.IO) {
        val conn = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 8_000
            readTimeout = 8_000
            headers.forEach { (k, v) -> setRequestProperty(k, v) }
            if (body != null) {
                doOutput = true
                OutputStreamWriter(outputStream, Charsets.UTF_8).use { it.write(body) }
            }
        }
        try {
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            code to text
        } finally {
            conn.disconnect()
        }
    }
}

/**
 * Client ↔ server Android per `mt_entitlements`, `report_trial_start` e `verify-purchase` (S-92i, §9).
 */
class ServerEntitlementsClient(
    private val baseUrl: String = BuildConfig.SUPABASE_URL,
    private val anonKey: String = BuildConfig.SUPABASE_ANON_KEY,
    private val transport: StoreHttpTransport = UrlConnectionStoreTransport()
) {
    private val json = Json { ignoreUnknownKeys = true }

    @Volatile
    private var pendingGooglePurchase: VerifiedGooglePurchase? = null

    val hasPendingVerification: Boolean
        get() = pendingGooglePurchase != null

    fun enqueueGooglePurchase(purchase: VerifiedGooglePurchase) {
        pendingGooglePurchase = purchase
    }

    fun clearPendingQueue() {
        pendingGooglePurchase = null
    }

    suspend fun reportTrialStart(startedAtEpochSeconds: Long, jwt: String): Long? {
        if (baseUrl.isBlank()) return null
        val iso = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochSecond(startedAtEpochSeconds))
        val url = "${baseUrl.trimEnd('/')}/rest/v1/rpc/report_trial_start"
        val res = runCatching {
            transport.send("POST", url, authHeaders(jwt), """{"p_started":"$iso"}""")
        }.getOrNull() ?: return null
        if (res.first !in 200..299) return null
        return runCatching {
            val raw = json.parseToJsonElement(res.second).jsonPrimitive.content
            Instant.parse(raw).epochSecond
        }.getOrNull()
    }

    suspend fun fetchServerEntitlement(jwt: String): ServerEntitlementResponse? {
        if (baseUrl.isBlank()) return null
        val url = "${baseUrl.trimEnd('/')}/rest/v1/mt_entitlements?select=*"
        val res = runCatching {
            transport.send("GET", url, authHeaders(jwt), null)
        }.getOrNull() ?: return null
        if (res.first !in 200..299) return null
        return runCatching {
            val arr = json.parseToJsonElement(res.second).jsonArray
            if (arr.isEmpty()) {
                return@runCatching ServerEntitlementResponse(ServerGrantState.NONE, null)
            }
            val row = arr.first().jsonObject
            val trialStart = row["trial_started_at"]?.jsonPrimitive?.content
                ?.takeIf { it != "null" && it.isNotBlank() }
                ?.let { runCatching { Instant.parse(it).epochSecond }.getOrNull() }
            val store = row["purchase_store"]?.jsonPrimitive?.content?.takeIf { it != "null" }
            val revoked = row["revoked_at"]?.jsonPrimitive?.content?.let { it != "null" && it.isNotBlank() } == true

            val grant = when {
                revoked -> ServerGrantState.REVOKED
                store == "grant" -> ServerGrantState.GRANT
                store == "apple" -> ServerGrantState.OTHER_PLATFORM
                else -> ServerGrantState.NONE
            }
            ServerEntitlementResponse(grantState = grant, trialStartedAtEpochSeconds = trialStart)
        }.getOrNull()
    }

    suspend fun verifyGooglePurchase(
        purchase: VerifiedGooglePurchase,
        jwt: String
    ): VerifyPurchaseResult {
        if (baseUrl.isBlank()) return VerifyPurchaseResult.RetryableError
        val url = "${baseUrl.trimEnd('/')}/functions/v1/verify-purchase"
        val body = kotlinx.serialization.json.buildJsonObject {
            put("platform", kotlinx.serialization.json.JsonPrimitive("google"))
            put("productId", kotlinx.serialization.json.JsonPrimitive(purchase.productId))
            put("purchaseToken", kotlinx.serialization.json.JsonPrimitive(purchase.purchaseToken))
        }.toString()
        val res = runCatching {
            transport.send("POST", url, authHeaders(jwt), body)
        }.getOrNull() ?: run {
            enqueueGooglePurchase(purchase)
            return VerifyPurchaseResult.RetryableError
        }
        return when (res.first) {
            in 200..299 -> {
                clearPendingQueue()
                VerifyPurchaseResult.Verified
            }
            409 -> {
                clearPendingQueue()
                VerifyPurchaseResult.AlreadyLinked
            }
            403 -> {
                clearPendingQueue()
                VerifyPurchaseResult.AccountMismatch
            }
            in 400..499 -> {
                clearPendingQueue()
                VerifyPurchaseResult.Rejected(res.first)
            }
            else -> {
                enqueueGooglePurchase(purchase)
                VerifyPurchaseResult.RetryableError
            }
        }
    }

    suspend fun flushPendingVerificationIfNeeded(jwt: String): VerifyPurchaseResult? {
        val pending = pendingGooglePurchase ?: return null
        return verifyGooglePurchase(pending, jwt)
    }

    suspend fun syncWithRepository(
        repository: EntitlementRepository,
        userId: String,
        jwt: String
    ) {
        repository.latestVerifiedPurchase.value?.let { p ->
            enqueueGooglePurchase(p)
        }
        flushPendingVerificationIfNeeded(jwt)
        repository.effectiveTrialStartEpochSeconds?.let { localStart ->
            reportTrialStart(localStart, jwt)
        }
        fetchServerEntitlement(jwt)?.let { remote ->
            repository.applyServerEntitlement(
                userId = userId,
                grantState = remote.grantState,
                trialStartedAtEpochSeconds = remote.trialStartedAtEpochSeconds
            )
        }
    }

    private fun authHeaders(jwt: String): Map<String, String> = mapOf(
        "apikey" to anonKey,
        "Authorization" to "Bearer $jwt",
        "Content-Type" to "application/json"
    )
}
