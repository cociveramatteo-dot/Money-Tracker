package com.bucktrail.android.store

import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.max
import kotlin.math.min

data class TrustedClockState(
    val hwmEpochSeconds: Long? = null,
    val offsetSeconds: Long? = null,
    val offsetUpdatedAtEpochSeconds: Long? = null,
    val uptimeAtHwmSeconds: Long? = null,
    val bootId: String? = null
)

data class TrustedClockReading(
    val nowEpochSeconds: Long,
    val updatedState: TrustedClockState
)

data class LocalTrialAnchor(
    val startEpochSeconds: Long,
    val verified: Boolean,
    val uptimeAtStartSeconds: Long,
    val bootId: String
)

/**
 * Orologio anti-manomissione (§10.2). Logica pura identica a `TrustedClock.swift`.
 */
object TrustedClock {
    fun now(
        state: TrustedClockState,
        deviceEpochSeconds: Long,
        uptimeSeconds: Long,
        bootId: String
    ): TrustedClockReading {
        val candidateDevice = deviceEpochSeconds + (state.offsetSeconds ?: 0L)
        val candidateHwm = state.hwmEpochSeconds?.let { hwm ->
            val sameBoot = state.bootId != null && state.bootId == bootId
            val elapsed = if (sameBoot && state.uptimeAtHwmSeconds != null && uptimeSeconds >= state.uptimeAtHwmSeconds) {
                uptimeSeconds - state.uptimeAtHwmSeconds
            } else {
                0L
            }
            hwm + elapsed
        } ?: Long.MIN_VALUE

        val result = max(candidateDevice, candidateHwm)
        val next = state.copy(
            hwmEpochSeconds = result,
            uptimeAtHwmSeconds = uptimeSeconds,
            bootId = bootId
        )
        return TrustedClockReading(nowEpochSeconds = result, updatedState = next)
    }

    fun applyServerTime(
        state: TrustedClockState,
        serverEpochSeconds: Long,
        deviceEpochSeconds: Long,
        uptimeSeconds: Long,
        bootId: String
    ): TrustedClockState = state.copy(
        offsetSeconds = serverEpochSeconds - deviceEpochSeconds,
        offsetUpdatedAtEpochSeconds = serverEpochSeconds,
        hwmEpochSeconds = serverEpochSeconds,
        uptimeAtHwmSeconds = uptimeSeconds,
        bootId = bootId
    )

    fun hasFreshServerOffset(
        state: TrustedClockState,
        nowEpochSeconds: Long,
        maxAgeSeconds: Long = StoreConfig.SERVER_CLOCK_REFRESH_INTERVAL_SECONDS
    ): Boolean {
        val updatedAt = state.offsetUpdatedAtEpochSeconds ?: return false
        if (state.offsetSeconds == null) return false
        val age = nowEpochSeconds - updatedAt
        return age in 0 until maxAgeSeconds
    }

    fun shouldRefreshServerTime(
        state: TrustedClockState,
        nowEpochSeconds: Long,
        intervalSeconds: Long = StoreConfig.SERVER_CLOCK_REFRESH_INTERVAL_SECONDS
    ): Boolean = !hasFreshServerOffset(state, nowEpochSeconds, intervalSeconds)

    fun createLocalTrialAnchor(
        state: TrustedClockState,
        deviceEpochSeconds: Long,
        uptimeSeconds: Long,
        bootId: String
    ): Pair<LocalTrialAnchor, TrustedClockReading> {
        val reading = now(state, deviceEpochSeconds, uptimeSeconds, bootId)
        val verified = hasFreshServerOffset(reading.updatedState, reading.nowEpochSeconds)
        val anchor = LocalTrialAnchor(
            startEpochSeconds = reading.nowEpochSeconds,
            verified = verified,
            uptimeAtStartSeconds = uptimeSeconds,
            bootId = bootId
        )
        return anchor to reading
    }

    fun reconcileLocalTrialAnchor(
        anchor: LocalTrialAnchor,
        serverEpochSeconds: Long,
        uptimeSeconds: Long,
        bootId: String
    ): LocalTrialAnchor {
        if (anchor.verified) return anchor
        val adjustedStart = if (anchor.bootId == bootId && uptimeSeconds >= anchor.uptimeAtStartSeconds) {
            serverEpochSeconds - (uptimeSeconds - anchor.uptimeAtStartSeconds)
        } else {
            min(anchor.startEpochSeconds, serverEpochSeconds)
        }
        return anchor.copy(startEpochSeconds = adjustedStart, verified = true)
    }

    fun parseHttpDate(headerValue: String): Long? {
        val trimmed = headerValue.trim()
        if (trimmed.isEmpty()) return null
        return runCatching {
            ZonedDateTime.parse(trimmed, DateTimeFormatter.RFC_1123_DATE_TIME).toEpochSecond()
        }.getOrNull()
    }
}
