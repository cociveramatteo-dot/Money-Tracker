import CryptoKit
import Foundation

nonisolated enum StorePurchaseState: String, Codable, Equatable, Sendable {
    case none
    case owned
    case revoked
    case pending
    case unknown
}

nonisolated enum ServerGrantState: String, Codable, Equatable, Sendable {
    case none
    case otherPlatform
    case grant
    case revoked
}

nonisolated enum FullAccessReason: String, Codable, Equatable, Sendable {
    case demo
    case purchased
    case cached
    case otherPlatform
    case grant
}

nonisolated enum AccessState: Equatable, Sendable {
    case loading
    case full(FullAccessReason)
    case trial(endsAtEpochSeconds: TimeInterval, remainingSeconds: TimeInterval)
    case notStarted
    case expired

    /// `full`, `trial` e `loading` (max 3 s per evitare lampi) consentono le azioni;
    /// `notStarted` ed `expired` attivano la sola lettura (§6.2, §7).
    var canWrite: Bool {
        switch self {
        case .full, .trial, .loading:
            return true
        case .notStarted, .expired:
            return false
        }
    }

    var isReadOnly: Bool {
        !canWrite
    }

    var trialRemainingDisplay: TrialRemainingDisplay? {
        guard case let .trial(_, remaining) = self else { return nil }
        return EntitlementPolicy.remainingDisplay(remainingSeconds: remaining)
    }
}

nonisolated enum TrialRemainingDisplay: Equatable, Sendable {
    case lessThanOneDay
    case days(Int)
}

nonisolated struct EntitlementInputs: Equatable, Sendable {
    let isDemo: Bool
    let storePurchase: StorePurchaseState
    let cachedPurchase: Bool
    let serverGrant: ServerGrantState
    let knownTrialStartsEpochSeconds: [TimeInterval]
    let nowEpochSeconds: TimeInterval

    init(
        isDemo: Bool = false,
        storePurchase: StorePurchaseState = .none,
        cachedPurchase: Bool = false,
        serverGrant: ServerGrantState = .none,
        knownTrialStartsEpochSeconds: [TimeInterval] = [],
        nowEpochSeconds: TimeInterval
    ) {
        self.isDemo = isDemo
        self.storePurchase = storePurchase
        self.cachedPurchase = cachedPurchase
        self.serverGrant = serverGrant
        self.knownTrialStartsEpochSeconds = knownTrialStartsEpochSeconds
        self.nowEpochSeconds = nowEpochSeconds
    }
}

nonisolated struct AccessEvaluation: Equatable, Sendable {
    let state: AccessState
    let purchasePending: Bool
    let shouldUpdateCachedPurchase: Bool
    let shouldClearCachedPurchase: Bool
    let effectiveTrialStartEpochSeconds: TimeInterval?
}

/// Funzione pura di decisione dello stato d'accesso (§6.2, §6.3).
/// Nessuna dipendenza da StoreKit, SwiftUI, rete o orologio di sistema.
nonisolated enum EntitlementPolicy {
    static func evaluate(_ inputs: EntitlementInputs) -> AccessEvaluation {
        let pending = inputs.storePurchase == .pending
        let effectiveStart = inputs.knownTrialStartsEpochSeconds.min()

        // Regola 1: demo sempre completa (nessun pending/cache side effect)
        if inputs.isDemo {
            return AccessEvaluation(
                state: .full(.demo),
                purchasePending: false,
                shouldUpdateCachedPurchase: false,
                shouldClearCachedPurchase: false,
                effectiveTrialStartEpochSeconds: effectiveStart
            )
        }

        // Regola 2: storePurchase == owned -> full(.purchased) + aggiorna cache
        if inputs.storePurchase == .owned {
            return AccessEvaluation(
                state: .full(.purchased),
                purchasePending: false,
                shouldUpdateCachedPurchase: true,
                shouldClearCachedPurchase: false,
                effectiveTrialStartEpochSeconds: effectiveStart
            )
        }

        // Regola 3: storePurchase == revoked -> cancella cache, continua da regola 5
        // Regola 4: storePurchase == unknown && cachedPurchase -> full(.cached)
        //           storePurchase == none -> cancella cache
        var clearCache = false
        if inputs.storePurchase == .revoked {
            clearCache = true
        } else if inputs.storePurchase == .unknown && inputs.cachedPurchase {
            return AccessEvaluation(
                state: .full(.cached),
                purchasePending: false,
                shouldUpdateCachedPurchase: false,
                shouldClearCachedPurchase: false,
                effectiveTrialStartEpochSeconds: effectiveStart
            )
        } else if inputs.storePurchase == .none {
            clearCache = true
        }

        // Regola 5: serverGrant valido -> full(.otherPlatform) / full(.grant)
        switch inputs.serverGrant {
        case .otherPlatform:
            return AccessEvaluation(
                state: .full(.otherPlatform),
                purchasePending: pending,
                shouldUpdateCachedPurchase: false,
                shouldClearCachedPurchase: clearCache,
                effectiveTrialStartEpochSeconds: effectiveStart
            )
        case .grant:
            return AccessEvaluation(
                state: .full(.grant),
                purchasePending: pending,
                shouldUpdateCachedPurchase: false,
                shouldClearCachedPurchase: clearCache,
                effectiveTrialStartEpochSeconds: effectiveStart
            )
        case .none, .revoked:
            break
        }

        // Regola 6 & 7: prova (min degli inizi noti)
        if let start = effectiveStart {
            let endsAt = start + StoreConfig.trialDurationSeconds
            if inputs.nowEpochSeconds < endsAt {
                // Se l'orologio è prima dell'inizio (§6.3), rimane al massimo 7 giorni
                let rawRemaining = endsAt - inputs.nowEpochSeconds
                let clampedRemaining = min(rawRemaining, StoreConfig.trialDurationSeconds)
                return AccessEvaluation(
                    state: .trial(endsAtEpochSeconds: endsAt, remainingSeconds: clampedRemaining),
                    purchasePending: pending,
                    shouldUpdateCachedPurchase: false,
                    shouldClearCachedPurchase: clearCache,
                    effectiveTrialStartEpochSeconds: start
                )
            } else {
                return AccessEvaluation(
                    state: .expired,
                    purchasePending: pending,
                    shouldUpdateCachedPurchase: false,
                    shouldClearCachedPurchase: clearCache,
                    effectiveTrialStartEpochSeconds: start
                )
            }
        }

        return AccessEvaluation(
            state: .notStarted,
            purchasePending: pending,
            shouldUpdateCachedPurchase: false,
            shouldClearCachedPurchase: clearCache,
            effectiveTrialStartEpochSeconds: nil
        )
    }

    /// §6.3: sotto 24 h «meno di un giorno» (mai «0 giorni»); altrimenti ceil(remaining / 24h) fino a 7.
    static func remainingDisplay(remainingSeconds: TimeInterval) -> TrialRemainingDisplay {
        let day: TimeInterval = 24 * 60 * 60
        if remainingSeconds < day {
            return .lessThanOneDay
        }
        let days = Int(ceil(remainingSeconds / day))
        return .days(min(7, max(1, days)))
    }

    /// Decisione D9: avviso discreto in Home solo negli ultimi 2 giorni (<= 48 h).
    static func shouldShowHomeTrialBanner(remainingSeconds: TimeInterval) -> Bool {
        remainingSeconds > 0 && remainingSeconds <= StoreConfig.homeBannerThresholdSeconds
    }

    /// SHA-256 esadecimale minuscolo di `userId` (identico a Android per `obfuscatedAccountId`).
    static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
