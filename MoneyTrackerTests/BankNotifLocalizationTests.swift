import Foundation
import Testing

@Suite("Bank Notifications Localization 7-Language Completeness (S-83h)")
struct BankNotifLocalizationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
    private static let requiredKeys = [
        "bank_notif_home_banner_title", "bank_notif_beta_caption", "bank_notif_review_cta",
        "bank_notif_inbox_title", "bank_notif_guide_short", "bank_notif_confirm_all_title",
        "bank_notif_confirm_all_message", "bank_notif_confirm_all_btn", "bank_notif_confirm_cta",
        "bank_notif_dismiss_cta", "bank_notif_empty_title", "bank_notif_empty_body",
        "bank_notif_open_guide_cta", "bank_notif_amount_missing", "bank_notif_preauth_warning",
        "bank_notif_fx_notice", "bank_notif_sms_notice", "bank_notif_possible_dup",
        "bank_notif_select_account_hint", "bank_notif_is_duplicate", "bank_notif_is_separate",
        "bank_notif_teach_section", "bank_notif_sim_title", "bank_notif_sim_btn",
        "bank_notif_direction_unknown", "bank_notif_original_merchant", "bank_notif_remember_account",
        "bank_notif_remember_merchant", "bank_notif_edit_title", "bank_notif_guide_title",
        "bank_notif_guide_intro", "bank_notif_open_shortcuts", "bank_notif_settings_section",
        "bank_notif_enable_toggle", "bank_notif_open_inbox", "bank_notif_merchant_memory_row",
        "bank_notif_merchant_memory_empty", "bank_notif_clear_all", "bank_notif_disable_title",
        "bank_notif_keep_drafts", "bank_notif_delete_drafts", "bank_notif_android_disclosure_title",
        "bank_notif_android_disclosure_body", "bank_notif_android_open_access",
        "bank_notif_android_choose_apps", "bank_notif_android_dup_warning",
        "bank_notif_android_apk_hint", "bank_notif_access_granted", "bank_notif_access_missing",
        "bank_notif_transfer_recorded_amount", "bank_notif_transfer_amount_to_confirm",
        "bank_notif_transfer_amount_review", "bank_accounts_transfer_conflict",
        // S-93a Wallet + Memory keys
        "wallet_settings_title", "wallet_settings_subtitle", "wallet_caption",
        "wallet_notif_enable_toggle", "wallet_notif_disable_title", "wallet_notif_open_guide_cta",
        "wallet_notif_merchant_memory_empty", "wallet_home_banner_title_one", "wallet_home_banner_title",
        "wallet_inbox_title", "wallet_empty_body", "wallet_sim_btn",
        "wallet_account_toggle_title", "wallet_account_toggle_hint_off", "wallet_account_no_digits",
        "wallet_manage_associations", "wallet_reception_off_hint", "wallet_digits_explanation",
        "wallet_digits_empty_title", "wallet_digits_empty_body", "wallet_add_digits",
        "wallet_edit_digits_title", "wallet_digits_input_hint", "wallet_digits_invalid",
        "wallet_digits_duplicate_same", "wallet_digits_conflict_title", "wallet_digits_conflict_message",
        "wallet_digits_conflict_keep_other", "wallet_digits_conflict_move_here", "wallet_digits_delete_confirm",
        "wallet_linked_accounts_caption", "wallet_guide_title", "wallet_guide_privacy_note",
        "wallet_guide_ios_step1", "wallet_guide_ios_step2", "wallet_guide_ios_step3",
        "wallet_guide_ios_step4", "memory_amount_proposal", "· Ultimo usato"
    ]

    @Test("Required bank notification keys exist and are non-empty across all 7 iOS languages")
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
