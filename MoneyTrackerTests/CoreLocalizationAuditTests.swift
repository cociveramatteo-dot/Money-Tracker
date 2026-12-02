import Foundation
import Testing

@Suite("Core iOS Localization Completeness (6 non-IT languages)")
struct CoreLocalizationAuditTests {
    private static let nonItalianLanguages = ["en", "de", "es", "fr", "ja", "zh-Hans"]
    private static let requiredKeys = [
        "Account creato! Controlla la tua email e clicca il link di conferma per accedere.",
        "Budget quasi esaurito",
        "Budget sforato",
        "Hai superato il limite per \"%@\"",
        "\"%@\" — %d%% utilizzato",
        "Obiettivo in scadenza",
        "\"%@\" scade tra 7 giorni",
        "Saldo basso",
        "Il conto \"%@\" è sceso sotto la soglia impostata.",
        "Hai 1 spesa fissa da segnare come pagata",
        "Hai %d spese fisse da segnare come pagate",
        "Tutti i conti",
        "1 transazione usa questa categoria. L'icona tornerà a quella predefinita. Continuare?",
        "%d transazioni usano questa categoria. Le icone torneranno a quella predefinita. Continuare?",
        "Sei sicuro di voler eliminare questa categoria?",
        "Impossibile eliminare l'account: %@",
    ]

    @Test("All 16 previously missing core NSLocalizedString keys exist across all 6 non-IT languages")
    func coreKeysPresent() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")

        var keySets: [String: Set<String>] = [:]
        for lang in Self.nonItalianLanguages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            keySets[lang] = Set(dict.keys)
            for key in Self.requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing or empty key '\(key)' in \(lang).lproj")
            }
        }
        // All 6 non-IT locales stay in 1:1 key parity with en.lproj
        let enKeys = try #require(keySets["en"])
        for lang in Self.nonItalianLanguages where lang != "en" {
            let missing = enKeys.subtracting(keySets[lang] ?? [])
            #expect(missing.isEmpty, "Keys missing in \(lang).lproj compared to en.lproj: \(missing.sorted().prefix(5))")
        }
    }
}
