import Foundation

// MARK: - RelayHintPolicy (S-89a, §6.4)
//
// Al primo accesso con Apple di un utente appena creato con email nascosta
// (`@privaterelay.appleid.com`), `user.createdAt` entro 2 minuti e una sola identità,
// l'app mostra una sola volta un avviso per chi aveva già un account email.

nonisolated enum RelayHintPolicy {
    nonisolated static let relaySuffix = "@privaterelay.appleid.com"
    nonisolated static let newUserWindowSeconds: TimeInterval = 120
    nonisolated static let clockSkewToleranceSeconds: TimeInterval = 10

    nonisolated static func isApplePrivateRelay(email: String?) -> Bool {
        guard let email else { return false }
        return email.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasSuffix(relaySuffix)
    }

    nonisolated static func shouldShow(
        email: String?,
        createdAt: Date?,
        identityCount: Int,
        now: Date = Date(),
        alreadyShown: Bool
    ) -> Bool {
        guard !alreadyShown else { return false }
        guard identityCount == 1 else { return false }
        guard isApplePrivateRelay(email: email) else { return false }
        guard let createdAt else { return false }
        let age = now.timeIntervalSince(createdAt)
        return age >= -clockSkewToleranceSeconds && age <= newUserWindowSeconds
    }
}

nonisolated struct RelayHintStore: @unchecked Sendable {
    static let keyPrefix = "auth.relayHintShown."
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func hasShown(forUserID userID: String) -> Bool {
        defaults.bool(forKey: Self.keyPrefix + userID.lowercased())
    }

    func markShown(forUserID userID: String) {
        defaults.set(true, forKey: Self.keyPrefix + userID.lowercased())
    }

    func clear(forUserID userID: String) {
        defaults.removeObject(forKey: Self.keyPrefix + userID.lowercased())
    }
}
