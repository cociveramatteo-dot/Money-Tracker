import Darwin
import Foundation
import Security

nonisolated struct CachedServerEntitlement: Codable, Equatable, Sendable {
    let userID: String
    let grantState: ServerGrantState
    let trialStartedAtEpochSeconds: TimeInterval?
    let updatedAtEpochSeconds: TimeInterval
}

nonisolated struct StorePersistedCache: Codable, Equatable, Sendable {
    var cachedFullPurchase: Bool = false
    var clockState: TrustedClockState = TrustedClockState()
    var serverEntitlement: CachedServerEntitlement? = nil
    var hasShownThankYou: Bool = false
    var hasShownExpiredModal: Bool = false
}

nonisolated protocol StoreCacheStoring: Sendable {
    func load() -> StorePersistedCache
    func save(_ cache: StorePersistedCache)
}

/// Persistenza cifrata in Keychain con `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`
/// (§10.2, §18.2.11: non entra nei backup iCloud).
nonisolated final class KeychainStoreCache: StoreCacheStoring, @unchecked Sendable {
    private let service: String
    private let account: String
    private let lock = NSLock()

    init(
        service: String = "com.bucktrail.app.store-cache",
        account: String = "entitlement-state-v1"
    ) {
        self.service = service
        self.account = account
    }

    func load() -> StorePersistedCache {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return StorePersistedCache()
        }
        return (try? JSONDecoder().decode(StorePersistedCache.self, from: data)) ?? StorePersistedCache()
    }

    func save(_ cache: StorePersistedCache) {
        lock.lock()
        defer { lock.unlock() }

        guard let data = try? JSONEncoder().encode(cache) else { return }
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}

nonisolated final class InMemoryStoreCache: StoreCacheStoring, @unchecked Sendable {
    private var storage: StorePersistedCache
    private let lock = NSLock()

    init(initial: StorePersistedCache = StorePersistedCache()) {
        self.storage = initial
    }

    func load() -> StorePersistedCache {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func save(_ cache: StorePersistedCache) {
        lock.lock()
        defer { lock.unlock() }
        storage = cache
    }
}

/// Fornisce ora dispositivo, uptime e identificativo dell'avvio corrente (`kern.boottime`).
nonisolated protocol SystemClockProviding: Sendable {
    func deviceEpochSeconds() -> TimeInterval
    func uptimeSeconds() -> TimeInterval
    func bootIdentifier() -> String
}

nonisolated struct LiveSystemClockProvider: SystemClockProviding {
    func deviceEpochSeconds() -> TimeInterval {
        Date().timeIntervalSince1970
    }

    func uptimeSeconds() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    func bootIdentifier() -> String {
        var tv = timeval()
        var size = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        if sysctl(&mib, 2, &tv, &size, nil, 0) == 0 {
            return "\(tv.tv_sec).\(tv.tv_usec)"
        }
        return "unknown-boot"
    }
}

/// Flag condiviso in sola lettura nell'App Group per consentire agli App Intents (Siri/Shortcuts)
/// di verificare se l'utente può scrivere senza dover interrogare StoreKit nell'estensione.
nonisolated enum SharedWriteAccessFlag {
    private static let key = "bucktrail_store_can_write_v1"
    private static let trialEndsKey = "bucktrail_store_trial_ends_at_v1"
    private static let appGroupId = "group.com.bucktrail.app"

    /// `trialEndsAt` (epoch secondi) va indicato solo in stato prova: allo scadere, `canWrite()` torna `false`
    /// anche se l'app non viene riaperta per aggiornare il flag.
    static func setCanWrite(
        _ canWrite: Bool,
        trialEndsAt: TimeInterval? = nil,
        defaults: UserDefaults? = UserDefaults(suiteName: "group.com.bucktrail.app")
    ) {
        let store = defaults ?? .standard
        store.set(canWrite, forKey: key)
        if let trialEndsAt {
            store.set(trialEndsAt, forKey: trialEndsKey)
        } else {
            store.removeObject(forKey: trialEndsKey)
        }
    }

    static func canWrite(
        now: Date = Date(),
        defaults: UserDefaults? = UserDefaults(suiteName: "group.com.bucktrail.app")
    ) -> Bool {
        if !StoreConfig.isPaywallEnabled { return true }
        let store = defaults ?? .standard
        if store.object(forKey: key) == nil {
            // Finché l'app non ha scritto uno stato definitivo, non bloccare (comportamento `.loading`).
            return true
        }
        guard store.bool(forKey: key) else { return false }
        if let ends = store.object(forKey: trialEndsKey) as? Double {
            return now.timeIntervalSince1970 < ends
        }
        return true
    }
}
