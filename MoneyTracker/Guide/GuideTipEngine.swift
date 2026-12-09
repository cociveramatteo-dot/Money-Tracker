import Foundation
import Observation

// MARK: - Primi passi (pure progress calculation)

struct GuideGettingStartedProgress: Equatable, Sendable {
    let didCompleteBasicsTour: Bool
    let hasAccount: Bool
    let hasExpense: Bool
    let hasPlannedOrFixed: Bool
    let hasTriedWhatIf: Bool

    var completedCount: Int {
        [didCompleteBasicsTour, hasAccount, hasExpense, hasPlannedOrFixed, hasTriedWhatIf]
            .filter { $0 }.count
    }

    var totalCount: Int { 5 }
    var isAllDone: Bool { completedCount == totalCount }
    var fraction: Double { Double(completedCount) / Double(totalCount) }
}

// MARK: - Tip Engine Context & Gate

struct GuideTipContext: Equatable, Sendable {
    var isDemoMode: Bool = false
    var isWelcomeVisible: Bool = false
    var isTourActive: Bool = false
    var isMapActive: Bool = false
    var isPaywallOpen: Bool = false
    var paywallShownInSession: Bool = false
    var isModalSheetOpen: Bool = false
    var suppressForUITesting: Bool = false
    var forcedTipID: GuideTipID? = nil
    var walletEnabled: Bool = GuideFeatures.isWalletFeatureEnabled
}

// MARK: - GuideTipEngine

/// Motore dei 12 suggerimenti contestuali (S-91i):
/// - Persistenza locale in `UserDefaults` (mai in SwiftData, mai sincronizzato)
/// - Regole globali: 1 solo visibile, max 1 nuovo/ora, mai con fogli/paywall/benvenuto/giro/mappa/demo,
///   max N visualizzazioni per tip (2 o 1), sparisce per sempre dopo chiusura ✕ o uso della funzione.
@MainActor
@Observable
final class GuideTipEngine {
    static let hourlyCooldownSeconds: TimeInterval = 3600

    private let defaults: UserDefaults
    private let nowProvider: () -> Date

    /// Tip attualmente mostrato (massimo 1 alla volta).
    private(set) var activeTipID: GuideTipID? = nil
    /// Contatore sessione per invalidare i render quando cambia lo stato dei tip.
    private(set) var revision: Int = 0
    /// Contatore aperture Home nella vita dell'app (per T02).
    private(set) var homeOpenCount: Int
    /// Contatore movimenti salvati manualmente (per T11/T12).
    private(set) var manualMovementsCount: Int

    private enum Keys {
        static let lastNewTipAt = "guide_tip_last_shown_at"
        static let homeOpens = "guide_tip_home_opens"
        static let manualMovements = "guide_tip_manual_movements"
        static func shownCount(_ id: GuideTipID) -> String { "guide_tip_\(id.rawValue)_shown" }
        static func dismissed(_ id: GuideTipID) -> String { "guide_tip_\(id.rawValue)_dismissed" }
    }

    init(
        defaults: UserDefaults = .standard,
        nowProvider: @escaping () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.nowProvider = nowProvider
        self.homeOpenCount = defaults.integer(forKey: Keys.homeOpens)
        self.manualMovementsCount = defaults.integer(forKey: Keys.manualMovements)
    }

    // MARK: - Counters

    func recordHomeOpen() {
        homeOpenCount += 1
        defaults.set(homeOpenCount, forKey: Keys.homeOpens)
        revision &+= 1
    }

    func recordManualMovementSaved() {
        manualMovementsCount += 1
        defaults.set(manualMovementsCount, forKey: Keys.manualMovements)
        revision &+= 1
    }

    // MARK: - Inspection

    func shownCount(for id: GuideTipID) -> Int {
        defaults.integer(forKey: Keys.shownCount(id))
    }

    func isDismissedOrDone(_ id: GuideTipID) -> Bool {
        defaults.bool(forKey: Keys.dismissed(id))
    }

    var lastNewTipShownAt: Date? {
        let stamp = defaults.double(forKey: Keys.lastNewTipAt)
        return stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
    }

    // MARK: - Eligibility & Display

    /// Valuta se `id` può comparire dato il contesto globale e la condizione specifica della vista.
    func canShow(_ id: GuideTipID, conditionMet: Bool, context: GuideTipContext) -> Bool {
        _ = revision
        if let forced = context.forcedTipID {
            return forced == id
        }
        guard conditionMet else { return false }
        guard !context.suppressForUITesting else { return false }
        guard !context.isDemoMode else { return false }
        guard !context.isWelcomeVisible, !context.isTourActive, !context.isMapActive else { return false }
        guard !context.isPaywallOpen, !context.paywallShownInSession else { return false }

        let def = GuideCatalog.tip(for: id)
        if def.requiresWalletFeature && !context.walletEnabled { return false }
        if def.scope == .mainTab && context.isModalSheetOpen { return false }

        guard !isDismissedOrDone(id) else { return false }

        // Se è già il tip attivo in questo momento, continua a mostrarlo senza riapplicare cooldown.
        if activeTipID == id { return true }
        // Massimo uno visibile alla volta.
        if activeTipID != nil { return false }

        // Massimo N comparse (2 o 1).
        guard shownCount(for: id) < def.maxDisplays else { return false }

        // Massimo 1 nuovo suggerimento all'ora (tollerante a clock skew negativo).
        if let last = lastNewTipShownAt {
            let elapsed = nowProvider().timeIntervalSince(last)
            if elapsed >= 0 && elapsed < Self.hourlyCooldownSeconds { return false }
        }
        return true
    }

    /// Chiamato quando la card del tip appare effettivamente sullo schermo.
    /// Registra la comparsa (max 1 incremento per presentazione) e imposta `activeTipID`.
    @discardableResult
    func markDisplayedIfEligible(_ id: GuideTipID, conditionMet: Bool, context: GuideTipContext) -> Bool {
        if let forced = context.forcedTipID {
            return forced == id
        }
        guard canShow(id, conditionMet: conditionMet, context: context) else { return false }
        if activeTipID == id { return true }

        let nextCount = shownCount(for: id) + 1
        defaults.set(nextCount, forKey: Keys.shownCount(id))
        defaults.set(nowProvider().timeIntervalSince1970, forKey: Keys.lastNewTipAt)
        activeTipID = id
        revision &+= 1
        return true
    }

    /// Libera lo slot `activeTipID` quando la vista esce dallo schermo (senza invalidare il tip: potrà
    /// tornare una seconda volta se `shownCount < maxDisplays` e trascorre il cooldown).
    func releaseActiveSlot(ifShowing id: GuideTipID) {
        guard activeTipID == id else { return }
        activeTipID = nil
        revision &+= 1
    }

    /// L'utente chiude esplicitamente il suggerimento con ✕ → sparisce per sempre.
    func dismiss(_ id: GuideTipID) {
        defaults.set(true, forKey: Keys.dismissed(id))
        if activeTipID == id { activeTipID = nil }
        revision &+= 1
    }

    /// L'utente ha usato la funzione corrispondente → i suggerimenti collegati spariscono per sempre.
    func recordAction(_ action: GuideTipAction) {
        var changed = false
        for def in GuideCatalog.allTips where def.invalidatingAction == action {
            if !isDismissedOrDone(def.id) {
                defaults.set(true, forKey: Keys.dismissed(def.id))
                changed = true
            }
            if activeTipID == def.id {
                activeTipID = nil
                changed = true
            }
        }
        if changed { revision &+= 1 }
    }

    /// «Rivedi i suggerimenti»: riaccende tutti i suggerimenti senza riavviare l'app.
    func resetAllTips() {
        for id in GuideTipID.allCases {
            defaults.removeObject(forKey: Keys.shownCount(id))
            defaults.removeObject(forKey: Keys.dismissed(id))
        }
        defaults.removeObject(forKey: Keys.lastNewTipAt)
        activeTipID = nil
        revision &+= 1
    }
}
