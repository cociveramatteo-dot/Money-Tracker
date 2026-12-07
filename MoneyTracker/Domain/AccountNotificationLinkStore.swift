import Foundation

/// Compatibility with the original per-account switch. New choices live in the bank inbox store.
nonisolated enum AccountNotificationLinkStore {
    static func key(for accountId: UUID) -> String {
        "accountBankNotif_\(accountId.uuidString)"
    }

    static func isLinked(accountId: UUID, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(for: accountId))
    }

    static func clearAll(defaults: UserDefaults = .standard) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("accountBankNotif_") {
            defaults.removeObject(forKey: key)
        }
    }

    static func setLinked(_ linked: Bool, for accountId: UUID, defaults: UserDefaults = .standard) {
        let key = key(for: accountId)
        if linked { defaults.set(true, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}

nonisolated struct BankNotificationConnection: Codable, Equatable, Sendable {
    var enabled = false
    var bank = ""

    var source: String { BankAccountDirectory.sourceKey(bank) }

    var hasBank: Bool {
        BankAccountDirectory.isConcreteSource(source) && bank.count <= 120 &&
            !BankAccountDirectory.containsSensitiveIdentifier(bank)
    }
}

nonisolated enum BankNotificationConnectionStatus: Equatable, Sendable {
    case off, waiting, connected
}

extension BankInboxSnapshot {
    nonisolated func connection(for id: UUID, legacyEnabled: Bool = false) -> BankNotificationConnection {
        if let saved = accountConnections?[id.uuidString] { return saved }
        if let link = (accountLinks ?? []).first(where: { $0.accountId == id && $0.enabled && $0.verified }) {
            let label = sourceHealth.first { BankAccountDirectory.sourceKey($0.sourceId) == link.sourceId }?.sourceLabel
            return BankNotificationConnection(enabled: true, bank: label ?? link.sourceId)
        }
        return BankNotificationConnection(enabled: legacyEnabled)
    }

    nonisolated func connectionStatus(_ connection: BankNotificationConnection) -> BankNotificationConnectionStatus {
        guard enabled, connection.enabled else { return .off }
        return automaticNotificationSources?.contains(connection.source) == true ? .connected : .waiting
    }

    nonisolated func connectionStatus(for id: UUID, legacyEnabled: Bool = false) -> BankNotificationConnectionStatus {
        connectionStatus(connection(for: id, legacyEnabled: legacyEnabled))
    }

    nonisolated var activeAccountLinks: [BankAccountLink] {
        (accountLinks ?? []).filter { accountConnections?[$0.accountId.uuidString]?.enabled != false }
    }

    nonisolated var activeAssociationEdges: [BankAssociationEdge] {
        (associationEdges ?? []).filter { edge in
            if BankAccountDirectory.isWalletSource(edge.sourceId) { return true }
            return accountConnections?[edge.accountId.uuidString]?.enabled != false
        }
    }
}
