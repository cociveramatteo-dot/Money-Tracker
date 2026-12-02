import Foundation
import Testing

struct ShortcutSetupLocalizationTests {
    @Test(arguments: ["it", "en", "de", "es", "fr", "ja", "zh-Hans"])
    func setupInstructionsAreTranslated(language: String) throws {
        let translations = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker/\(language).lproj/Localizable.strings")
        let strings = try #require(NSDictionary(contentsOf: translations) as? [String: String])
        let keys = [
            "siri_backtap_title", "siri_backtap_step_create", "siri_backtap_step_assign",
            "siri_backtap_create", "siri_backtap_try", "bank_notif_guide_ios_intro",
            "bank_notif_guide_trigger", "bank_notif_guide_action", "bank_notif_guide_legacy",
            "bank_notif_guide_verify", "bank_notif_guide_other_triggers", "bank_notif_intent_text",
            "bank_notif_intent_text_help", "bank_notif_intent_app", "bank_notif_intent_app_help"
        ]
        for key in keys {
            let value = try #require(strings[key], "Missing \(key) in \(language)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
