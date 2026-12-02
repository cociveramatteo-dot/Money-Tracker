import Foundation
import Testing

@Suite("Social Auth localization (S-89j)")
struct SocialAuthLocalizationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]

    private static let requiredKeys: [String] = [
        "auth_welcome_subtitle",
        "auth_continue_apple",
        "auth_continue_google",
        "auth_continue_email",
        "auth_last_used",
        "auth_legal_privacy",
        "auth_legal_terms",
        "auth_error_apple_account_missing",
        "auth_error_google_not_configured",
        "auth_error_apple_not_configured",
        "auth_error_offline",
        "auth_error_social_retry",
        "auth_error_account_banned",
        "auth_error_rate_limit",
        "auth_error_provider_disabled",
        "auth_error_invalid_credentials_with_social_hint",
        "auth_signup_social_hint",
        "auth_provider_email",
        "auth_signed_in_with_format",
        "auth_apple_private_relay_label",
        "auth_use_on_android_row",
        "auth_use_on_android_desc",
        "auth_use_on_android_sent",
        "auth_set_password",
        "auth_copy",
        "auth_copied",
        "auth_apple_revoke_failed_title",
        "auth_apple_revoke_failed_message",
        "auth_delete_anyway",
        "auth_relay_hint_title",
        "auth_relay_hint_message",
    ]

    private static func loadStrings(language: String) throws -> [String: String] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let data = try Data(contentsOf: folder.appending(path: "Localizable.strings"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: String])
    }

    @Test("All 31 S-89 social auth keys exist, are non-empty, and match format placeholders in all 7 languages")
    func allSocialAuthKeysPresent() throws {
        for lang in Self.languages {
            let dict = try Self.loadStrings(language: lang)
            for key in Self.requiredKeys {
                let value = try #require(dict[key], "Missing \(lang)/\(key)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(lang)/\(key)")
                #expect(!value.contains("..."), "ASCII ellipsis in \(lang)/\(key)")
            }
            let fmt = try #require(dict["auth_signed_in_with_format"])
            #expect(fmt.contains("%@"), "Missing %@ placeholder in \(lang)/auth_signed_in_with_format")
        }
    }
}
