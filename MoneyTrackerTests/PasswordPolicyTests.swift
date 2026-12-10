import Testing
import Foundation
@testable import MoneyTracker

@Suite("Password policy e cambio password")
@MainActor
struct PasswordPolicyTests {

    @Test("Le cinque regole, una per una")
    func criteriaOneByOne() {
        #expect(PasswordPolicy.evaluate("") == [false, false, false, false, false])
        #expect(PasswordPolicy.evaluate("abcdefgh") == [true, true, false, false, false])
        #expect(PasswordPolicy.evaluate("ABCDEFGH") == [true, false, true, false, false])
        #expect(PasswordPolicy.evaluate("12345678") == [true, false, false, true, false])
        #expect(PasswordPolicy.evaluate("!!!!!!!!") == [true, false, false, false, true])
        #expect(PasswordPolicy.evaluate("aA1!") == [false, true, true, true, true])
    }

    @Test("Valida solo se tutte e cinque sono soddisfatte")
    func validity() {
        #expect(PasswordPolicy.isValid("Ciao-1234"))
        #expect(!PasswordPolicy.isValid("Ciao1234"))       // manca il carattere speciale
        #expect(!PasswordPolicy.isValid("ciao-1234"))      // manca la maiuscola
        #expect(!PasswordPolicy.isValid("CIAO-1234"))      // manca la minuscola
        #expect(!PasswordPolicy.isValid("Ciao-abcd"))      // manca il numero
        #expect(!PasswordPolicy.isValid("Ci-1234"))        // troppo corta
    }

    @Test("Lo spazio e le lettere accentate non contano come carattere speciale; l'ASCII sì")
    func specialCharacterRules() {
        #expect(PasswordPolicy.evaluate("Ciao 1234")[4] == false)
        #expect(PasswordPolicy.evaluate("Ciaoè1234")[4] == true)   // «è» non è alfanumerico ASCII
        #expect(PasswordPolicy.evaluate("Ciao_1234")[4] == true)
        #expect(PasswordPolicy.evaluate("Ciao€1234")[4] == true)
    }

    @Test("Le chiavi delle regole esistono in tutte le lingue")
    func keysLocalizedEverywhere() throws {
        let langs = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        for lang in langs {
            let path = try #require(Bundle.main.path(forResource: lang, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in PasswordPolicy.criteriaKeys + ["pwd_title", "pwd_confirm", "pwd_mismatch", "pwd_wrong_current", "pwd_done_title"] {
                let value = bundle.localizedString(forKey: key, value: "§§", table: nil)
                #expect(value != "§§" && !value.isEmpty, "manca \(key) in \(lang)")
            }
        }
    }

    @Test("Gli errori della rete e del server diventano il messaggio giusto")
    func errorMapping() {
        #expect(LivePasswordChanger.map(URLError(.notConnectedToInternet)) == .network)
        #expect(LivePasswordChanger.map(PasswordChangeError.wrongCurrent) == .wrongCurrent)
        struct E: Error, LocalizedError { var errorDescription: String? { "New password should be different from the old password." } }
        #expect(LivePasswordChanger.map(E()) == .sameAsCurrent)
        struct F: Error, LocalizedError { var errorDescription: String? { "boom" } }
        #expect(LivePasswordChanger.map(F()) == .generic)
    }
}
