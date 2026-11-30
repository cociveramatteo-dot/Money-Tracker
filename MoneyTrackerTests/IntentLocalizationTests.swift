import Foundation
import Testing

/// S-86a: Siri phrases and Shortcuts summaries exist in every supported language.
struct IntentLocalizationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]

    private static let summaryKeys = [
        "Aggiungi ${amount} per ${name} su ${accountName} — ${categoryName}",
        "Aggiungi entrata di ${amount}: ${name} — ${categoryName}",
        "Aggiungi ${movementType} di ${amount}: ${name} su ${accountName} — ${category}",
    ]

    private static func table(_ name: String, language: String) throws -> [String: String] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let data = try Data(contentsOf: folder.appending(path: "\(name).strings"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: String])
    }

    private static func placeholders(_ text: String) -> Set<String> {
        let regex = /\$\{[A-Za-z]+\}/
        return Set(text.matches(of: regex).map { String($0.output) })
    }

    @Test(arguments: languages)
    func appShortcutPhrasesMatchItalianKeys(language: String) throws {
        let italian = try Self.table("AppShortcuts", language: "it")
        let phrases = try Self.table("AppShortcuts", language: language)
        #expect(Set(phrases.keys) == Set(italian.keys))
        for (key, value) in phrases {
            #expect(value.components(separatedBy: "${applicationName}").count == 2, "\(language)/\(key)")
            #expect(Self.placeholders(value) == ["${applicationName}"], "\(language)/\(key)")
        }
    }

    @Test(arguments: languages.filter { $0 != "it" })
    func parameterSummariesAreTranslated(language: String) throws {
        let strings = try Self.table("Localizable", language: language)
        for key in Self.summaryKeys {
            let value = try #require(strings[key], "\(language) misses \(key)")
            #expect(value != key, "\(language)/\(key)")
            #expect(Self.placeholders(value) == Self.placeholders(key), "\(language)/\(key)")
            #expect(!value.contains("€"), "\(language)/\(key) must not hardcode a currency")
        }
    }
}
