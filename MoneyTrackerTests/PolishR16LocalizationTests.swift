import Foundation
import Testing
@testable import MoneyTracker

@Suite("R-16 · Rifiniture Paywall e banner banca (7 lingue)")
struct PolishR16LocalizationTests {
    private let langs = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
    private let keys = [
        "store_p2_title",
        "store_p2_body",
        "bank_notif_home_banner_title_one",
        "auth_legal_privacy",
        "auth_legal_terms",
    ]

    @Test("Chiavi R-16 presenti e non vuote in tutte le 7 lingue")
    func allKeysPresentInSevenLocales() throws {
        let bundle = Bundle(for: MoneyTrackerTestsBundleToken.self)
        let appBundle = Bundle.main
        for lang in langs {
            guard let path = appBundle.path(forResource: lang, ofType: "lproj"),
                  let langBundle = Bundle(path: path)
            else {
                Issue.record("Missing lproj for \(lang) (test bundle: \(bundle.bundlePath))")
                continue
            }
            for key in keys {
                let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: nil)
                #expect(value != "__MISSING__", "Missing \(key) in \(lang)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(key) in \(lang)")
                if lang == "de" && key == "auth_legal_terms" {
                    #expect(value != "Termini", "German legal terms must not fall back to Italian")
                }
            }
        }
    }
}

private final class MoneyTrackerTestsBundleToken {}
