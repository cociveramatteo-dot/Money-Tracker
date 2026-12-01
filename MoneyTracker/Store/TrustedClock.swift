import Foundation

nonisolated struct TrustedClockState: Codable, Equatable, Sendable {
    var hwmEpochSeconds: TimeInterval?
    var offsetSeconds: TimeInterval?
    var offsetUpdatedAtEpochSeconds: TimeInterval?
    var uptimeAtHwmSeconds: TimeInterval?
    var bootId: String?

    init(
        hwmEpochSeconds: TimeInterval? = nil,
        offsetSeconds: TimeInterval? = nil,
        offsetUpdatedAtEpochSeconds: TimeInterval? = nil,
        uptimeAtHwmSeconds: TimeInterval? = nil,
        bootId: String? = nil
    ) {
        self.hwmEpochSeconds = hwmEpochSeconds
        self.offsetSeconds = offsetSeconds
        self.offsetUpdatedAtEpochSeconds = offsetUpdatedAtEpochSeconds
        self.uptimeAtHwmSeconds = uptimeAtHwmSeconds
        self.bootId = bootId
    }
}

nonisolated struct TrustedClockReading: Equatable, Sendable {
    let nowEpochSeconds: TimeInterval
    let updatedState: TrustedClockState
}

nonisolated struct LocalTrialAnchor: Codable, Equatable, Sendable {
    var startEpochSeconds: TimeInterval
    var verified: Bool
    var uptimeAtStartSeconds: TimeInterval
    var bootId: String
}

/// Orologio anti-manomissione (§10.2). Logica pura priva di stato globale o I/O.
nonisolated enum TrustedClock {
    static func now(
        state: TrustedClockState,
        deviceEpochSeconds: TimeInterval,
        uptimeSeconds: TimeInterval,
        bootId: String
    ) -> TrustedClockReading {
        let candidateDevice = deviceEpochSeconds + (state.offsetSeconds ?? 0)
        let candidateHwm: TimeInterval
        if let hwm = state.hwmEpochSeconds {
            let sameBoot = (state.bootId != nil && state.bootId == bootId)
            let elapsed: TimeInterval
            if sameBoot, let prevUptime = state.uptimeAtHwmSeconds, uptimeSeconds >= prevUptime {
                elapsed = uptimeSeconds - prevUptime
            } else {
                elapsed = 0
            }
            candidateHwm = hwm + elapsed
        } else {
            candidateHwm = -.infinity
        }

        let result = max(candidateDevice, candidateHwm)
        var next = state
        next.hwmEpochSeconds = result
        next.uptimeAtHwmSeconds = uptimeSeconds
        next.bootId = bootId
        return TrustedClockReading(nowEpochSeconds: result, updatedState: next)
    }

    static func applyServerTime(
        state: TrustedClockState,
        serverEpochSeconds: TimeInterval,
        deviceEpochSeconds: TimeInterval,
        uptimeSeconds: TimeInterval,
        bootId: String
    ) -> TrustedClockState {
        var next = state
        next.offsetSeconds = serverEpochSeconds - deviceEpochSeconds
        next.offsetUpdatedAtEpochSeconds = serverEpochSeconds
        // Il server corregge anche un hwm sballato da orologio spostato avanti per errore (§10.2)
        next.hwmEpochSeconds = serverEpochSeconds
        next.uptimeAtHwmSeconds = uptimeSeconds
        next.bootId = bootId
        return next
    }

    static func hasFreshServerOffset(
        state: TrustedClockState,
        nowEpochSeconds: TimeInterval,
        maxAgeSeconds: TimeInterval = StoreConfig.serverClockRefreshIntervalSeconds
    ) -> Bool {
        guard state.offsetSeconds != nil, let updatedAt = state.offsetUpdatedAtEpochSeconds else {
            return false
        }
        return (nowEpochSeconds - updatedAt) < maxAgeSeconds && (nowEpochSeconds - updatedAt) >= 0
    }

    static func shouldRefreshServerTime(
        state: TrustedClockState,
        nowEpochSeconds: TimeInterval,
        intervalSeconds: TimeInterval = StoreConfig.serverClockRefreshIntervalSeconds
    ) -> Bool {
        !hasFreshServerOffset(state: state, nowEpochSeconds: nowEpochSeconds, maxAgeSeconds: intervalSeconds)
    }

    static func createLocalTrialAnchor(
        state: TrustedClockState,
        deviceEpochSeconds: TimeInterval,
        uptimeSeconds: TimeInterval,
        bootId: String
    ) -> (anchor: LocalTrialAnchor, reading: TrustedClockReading) {
        let reading = now(
            state: state,
            deviceEpochSeconds: deviceEpochSeconds,
            uptimeSeconds: uptimeSeconds,
            bootId: bootId
        )
        let verified = hasFreshServerOffset(state: reading.updatedState, nowEpochSeconds: reading.nowEpochSeconds)
        let anchor = LocalTrialAnchor(
            startEpochSeconds: reading.nowEpochSeconds,
            verified: verified,
            uptimeAtStartSeconds: uptimeSeconds,
            bootId: bootId
        )
        return (anchor, reading)
    }

    static func reconcileLocalTrialAnchor(
        anchor: LocalTrialAnchor,
        serverEpochSeconds: TimeInterval,
        uptimeSeconds: TimeInterval,
        bootId: String
    ) -> LocalTrialAnchor {
        if anchor.verified {
            return anchor
        }
        var next = anchor
        if anchor.bootId == bootId && uptimeSeconds >= anchor.uptimeAtStartSeconds {
            next.startEpochSeconds = serverEpochSeconds - (uptimeSeconds - anchor.uptimeAtStartSeconds)
        } else {
            next.startEpochSeconds = min(anchor.startEpochSeconds, serverEpochSeconds)
        }
        next.verified = true
        return next
    }

    /// Parsing dell'header HTTP `Date` (RFC 9110 / IMF-fixdate, precisione 1 s).
    static func parseHTTPDate(_ headerValue: String) -> TimeInterval? {
        let trimmed = headerValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: trimmed)?.timeIntervalSince1970
    }
}
