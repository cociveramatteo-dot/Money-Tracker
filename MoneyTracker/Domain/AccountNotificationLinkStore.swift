import Foundation

/// R-13: Stato locale del collegamento notifiche bancarie per singolo conto (UserDefaults, nessuna modifica allo schema SwiftData).
enum AccountNotificationLinkStore {
    static let keyPrefix = "accountBankNotif_"

    static func key(for accountId: UUID) -> String {
        "\(keyPrefix)\(accountId.uuidString)"
    }

    static func isLinked(accountId: UUID, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(for: accountId))
    }

    static func setLinked(_ linked: Bool, for accountId: UUID, defaults: UserDefaults = .standard) {
        if linked {
            defaults.set(true, forKey: key(for: accountId))
        } else {
            defaults.removeObject(forKey: key(for: accountId))
        }
    }
}
