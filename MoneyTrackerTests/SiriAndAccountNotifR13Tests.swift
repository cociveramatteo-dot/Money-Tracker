import AppIntents
import Foundation
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Siri Shortcuts & Account Notification Link (R-13)")
struct SiriAndAccountNotifR13Tests {
    @Test("AccountNotificationLinkStore persiste per singolo conto")
    func perAccountPersistence() {
        let suiteName = "test.r13.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let a1 = UUID()
        let a2 = UUID()

        #expect(!AccountNotificationLinkStore.isLinked(accountId: a1, defaults: defaults))
        #expect(!AccountNotificationLinkStore.isLinked(accountId: a2, defaults: defaults))

        AccountNotificationLinkStore.setLinked(true, for: a1, defaults: defaults)
        #expect(AccountNotificationLinkStore.isLinked(accountId: a1, defaults: defaults))
        #expect(!AccountNotificationLinkStore.isLinked(accountId: a2, defaults: defaults))

        AccountNotificationLinkStore.setLinked(false, for: a1, defaults: defaults)
        #expect(!AccountNotificationLinkStore.isLinked(accountId: a1, defaults: defaults))
    }

    @Test("MoneyTrackerShortcuts espone le 4 scorciatoie pronte per Siri")
    func appShortcutsReady() {
        #expect(MoneyTrackerShortcuts.appShortcuts.count == 4)
    }

    @Test("Chiavi della sezione Siri e notifiche presenti in tutte le 7 lingue")
    func localizationKeysPresent() {
        let keys = [
            "Attiva",
            "siri_section_intro",
            "siri_shortcut_add_expense",
            "siri_phrase_add_expense",
            "siri_shortcut_add_income",
            "siri_phrase_add_income",
            "siri_shortcut_balance",
            "siri_phrase_balance",
            "siri_backtap_title",
            "siri_backtap_create",
            "siri_backtap_try",
            "siri_bank_automation_title",
            "siri_bank_automation_subtitle",
            "siri_backtap_step_create",
            "siri_backtap_step_assign",
            "account_bank_notif_linked_badge",
            "account_bank_notif_toggle",
            "account_bank_notif_subtitle",
            "account_bank_notif_step1",
            "account_bank_notif_step2_ios",
        ]
        for loc in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            guard let path = Bundle.main.path(forResource: loc, ofType: "lproj"),
                  let bundle = Bundle(path: path) else {
                Issue.record("Missing bundle \(loc)")
                continue
            }
            for k in keys {
                let v = bundle.localizedString(forKey: k, value: "__MISSING__", table: nil)
                #expect(v != "__MISSING__" && !v.isEmpty, "Missing key \(k) in \(loc)")
            }
        }
    }
}
