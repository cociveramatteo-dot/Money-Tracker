import Foundation

// MARK: - LastLoginMethodStore & AppleNativeUserStore (S-89a, §5.2, L9)

nonisolated enum LoginMethod: String, Sendable, Equatable, CaseIterable {
    case apple
    case google
    case email
}

/// Memorizza solo sul dispositivo (UserDefaults, mai sincronizzato, mai in Keychain)
/// l'ultimo metodo di accesso riuscito per mostrare il badge «Ultimo usato».
/// - Logout: resta intatto.
/// - Eliminazione account: viene cancellato (`clear()`).
/// - Reinstallazione: sparisce naturalmente con UserDefaults.
nonisolated struct LastLoginMethodStore: @unchecked Sendable {
    static let key = "auth.lastMethod"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func get() -> LoginMethod? {
        guard let raw = defaults.string(forKey: Self.key) else { return nil }
        return LoginMethod(rawValue: raw)
    }

    func set(_ method: LoginMethod) {
        defaults.set(method.rawValue, forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}

/// Memorizza l'identificativo opaco `user` restituito da Sign in with Apple (`sub`)
/// esclusivamente per il controllo di revoca esterna (§11.3). Non è un segreto.
nonisolated struct AppleNativeUserStore: @unchecked Sendable {
    static let key = "auth.appleNativeUser"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func get() -> String? {
        guard let value = defaults.string(forKey: Self.key), !value.isEmpty else { return nil }
        return value
    }

    func set(_ userID: String) {
        defaults.set(userID, forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
