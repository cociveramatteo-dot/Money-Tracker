import Foundation
import Testing

@Suite("Store Localization 7-Language Completeness (S-92j)")
struct StoreLocalizationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
    private static let requiredKeys = [
        "store_p1_title", "store_p3_title", "store_p3_body",
        "store_value_1", "store_value_2", "store_value_3",
        "store_p1_price_line", "store_p3_price_line", "store_after_trial_disclosure",
        "store_price_unavailable", "store_start_trial_cta", "store_buy_now_cta",
        "store_buy_now_a11y", "store_export_my_data", "store_restore_cta",
        "store_try_demo_cta", "store_not_now", "store_pending_message",
        "store_pending_short", "store_banner_readonly", "store_banner_unlock",
        "store_banner_not_started", "store_banner_start", "store_banner_buy",
        "store_dismiss_banner", "store_trial_last_day", "store_trial_less_than_day",
        "store_trial_days_remaining", "store_p5_title", "store_p5_subtitle",
        "store_p5_subtitle_other_platform", "store_p5_cta", "store_settings_section",
        "store_settings_status_label", "store_settings_unlock_cta",
        "store_status_loading", "store_status_demo", "store_status_purchased",
        "store_status_other_platform_ios", "store_status_not_started",
        "store_status_expired", "store_restore_success", "store_restore_not_found",
        "store_restore_failed", "store_error_offline", "store_error_unverified",
        "store_error_generic", "store_intent_requires_full"
    ]

    @Test("All 48 store_* keys exist and are non-empty across all 7 iOS languages")
    func allKeysPresent() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")

        for lang in Self.languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in Self.requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing or empty key '\(key)' in \(lang).lproj")
            }
        }
    }
}
