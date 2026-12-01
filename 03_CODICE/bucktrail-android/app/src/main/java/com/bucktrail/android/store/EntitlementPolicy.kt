package com.bucktrail.android.store

import java.security.MessageDigest
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

enum class StorePurchaseState {
    NONE, OWNED, REVOKED, PENDING, UNKNOWN
}

enum class ServerGrantState {
    NONE, OTHER_PLATFORM, GRANT, REVOKED
}

enum class FullAccessReason {
    DEMO, PURCHASED, CACHED, OTHER_PLATFORM, GRANT
}

sealed interface AccessState {
    data object Loading : AccessState
    data class Full(val reason: FullAccessReason) : AccessState
    data class Trial(val endsAtEpochSeconds: Long, val remainingSeconds: Long) : AccessState
    data object NotStarted : AccessState
    data object Expired : AccessState

    val canWrite: Boolean
        get() = when (this) {
            is Loading, is Full, is Trial -> true
            NotStarted, Expired -> false
        }

    val isReadOnly: Boolean
        get() = !canWrite
}

sealed interface TrialRemainingDisplay {
    data object LessThanOneDay : TrialRemainingDisplay
    data class Days(val count: Int) : TrialRemainingDisplay
}

data class EntitlementInputs(
    val isDemo: Boolean = false,
    val storePurchase: StorePurchaseState = StorePurchaseState.NONE,
    val cachedPurchase: Boolean = false,
    val serverGrant: ServerGrantState = ServerGrantState.NONE,
    val knownTrialStartsEpochSeconds: List<Long> = emptyList(),
    val nowEpochSeconds: Long
)

data class AccessEvaluation(
    val state: AccessState,
    val purchasePending: Boolean,
    val shouldUpdateCachedPurchase: Boolean,
    val shouldClearCachedPurchase: Boolean,
    val effectiveTrialStartEpochSeconds: Long?
)

/**
 * Funzione pura di decisione dello stato d'accesso (§6.2, §6.3).
 * Identica a `EntitlementPolicy.swift` su iOS (verificata dagli stessi vettori JSON).
 */
object EntitlementPolicy {
    fun evaluate(inputs: EntitlementInputs): AccessEvaluation {
        val pending = inputs.storePurchase == StorePurchaseState.PENDING
        val effectiveStart = inputs.knownTrialStartsEpochSeconds.minOrNull()

        // Regola 1: demo sempre completa
        if (inputs.isDemo) {
            return AccessEvaluation(
                state = AccessState.Full(FullAccessReason.DEMO),
                purchasePending = false,
                shouldUpdateCachedPurchase = false,
                shouldClearCachedPurchase = false,
                effectiveTrialStartEpochSeconds = effectiveStart
            )
        }

        // Regola 2: storePurchase == OWNED -> full(PURCHASED) + aggiorna cache
        if (inputs.storePurchase == StorePurchaseState.OWNED) {
            return AccessEvaluation(
                state = AccessState.Full(FullAccessReason.PURCHASED),
                purchasePending = false,
                shouldUpdateCachedPurchase = true,
                shouldClearCachedPurchase = false,
                effectiveTrialStartEpochSeconds = effectiveStart
            )
        }

        // Regola 3 & 4
        var clearCache = false
        when (inputs.storePurchase) {
            StorePurchaseState.REVOKED -> clearCache = true
            StorePurchaseState.UNKNOWN -> {
                if (inputs.cachedPurchase) {
                    return AccessEvaluation(
                        state = AccessState.Full(FullAccessReason.CACHED),
                        purchasePending = false,
                        shouldUpdateCachedPurchase = false,
                        shouldClearCachedPurchase = false,
                        effectiveTrialStartEpochSeconds = effectiveStart
                    )
                }
            }
            StorePurchaseState.NONE -> clearCache = true
            StorePurchaseState.PENDING, StorePurchaseState.OWNED -> Unit
        }

        // Regola 5: serverGrant valido
        when (inputs.serverGrant) {
            ServerGrantState.OTHER_PLATFORM -> return AccessEvaluation(
                state = AccessState.Full(FullAccessReason.OTHER_PLATFORM),
                purchasePending = pending,
                shouldUpdateCachedPurchase = false,
                shouldClearCachedPurchase = clearCache,
                effectiveTrialStartEpochSeconds = effectiveStart
            )
            ServerGrantState.GRANT -> return AccessEvaluation(
                state = AccessState.Full(FullAccessReason.GRANT),
                purchasePending = pending,
                shouldUpdateCachedPurchase = false,
                shouldClearCachedPurchase = clearCache,
                effectiveTrialStartEpochSeconds = effectiveStart
            )
            ServerGrantState.NONE, ServerGrantState.REVOKED -> Unit
        }

        // Regola 6 & 7: prova
        if (effectiveStart != null) {
            val endsAt = effectiveStart + StoreConfig.TRIAL_DURATION_SECONDS
            return if (inputs.nowEpochSeconds < endsAt) {
                val rawRemaining = endsAt - inputs.nowEpochSeconds
                val clamped = min(rawRemaining, StoreConfig.TRIAL_DURATION_SECONDS)
                AccessEvaluation(
                    state = AccessState.Trial(endsAtEpochSeconds = endsAt, remainingSeconds = clamped),
                    purchasePending = pending,
                    shouldUpdateCachedPurchase = false,
                    shouldClearCachedPurchase = clearCache,
                    effectiveTrialStartEpochSeconds = effectiveStart
                )
            } else {
                AccessEvaluation(
                    state = AccessState.Expired,
                    purchasePending = pending,
                    shouldUpdateCachedPurchase = false,
                    shouldClearCachedPurchase = clearCache,
                    effectiveTrialStartEpochSeconds = effectiveStart
                )
            }
        }

        return AccessEvaluation(
            state = AccessState.NotStarted,
            purchasePending = pending,
            shouldUpdateCachedPurchase = false,
            shouldClearCachedPurchase = clearCache,
            effectiveTrialStartEpochSeconds = null
        )
    }

    fun remainingDisplay(remainingSeconds: Long): TrialRemainingDisplay {
        val day = 24L * 60L * 60L
        if (remainingSeconds < day) return TrialRemainingDisplay.LessThanOneDay
        val days = ceil(remainingSeconds.toDouble() / day.toDouble()).toInt()
        return TrialRemainingDisplay.Days(min(7, max(1, days)))
    }

    fun shouldShowHomeTrialBanner(remainingSeconds: Long): Boolean =
        remainingSeconds in 1L..StoreConfig.HOME_BANNER_THRESHOLD_SECONDS

    fun sha256Hex(input: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(input.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}
