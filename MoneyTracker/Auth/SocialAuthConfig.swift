import Foundation

// MARK: - SocialAuthConfig (S-89)
//
// Unico punto di configurazione per il login social (Apple + Google) su iOS.
// In DEBUG e modalità demo la nuova schermata di accesso con i 3 bottoni è sempre visibile
// e provabile; in RELEASE resta controllata da `isEnabledInRelease` finché Matteo non completa
// S-89q (Google Cloud), S-89r (Apple Developer) e S-89s (Supabase) e imposta qui i propri ID.

enum SocialLogin {
    /// Interruttore di rilascio: acceso (decisione di Matteo, 15/12) anche se Google (S-89q) e Apple a pagamento (S-89r) non sono ancora configurati: i bottoni ci sono e mostrano un avviso chiaro.
    /// In DEBUG il flusso nuovo è sempre visibile e testabile.
    static let isEnabledInRelease = true

    static var isEnabledOnIOS: Bool {
        #if DEBUG
        return true
        #else
        return isEnabledInRelease
        #endif
    }

    /// Client ID iOS da Google Cloud Console (S-89q).
    /// Quando configurato, inserire anche lo stesso valore in `MoneyTracker/Info.plist` (`GIDClientID`)
    /// e lo schema invertito (`com.googleusercontent.apps.<ID>`) in `CFBundleURLSchemes`.
    static let googleClientID = "[DA COMPLETARE]"

    static var isGoogleConfigured: Bool {
        let trimmed = googleClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty
            && !trimmed.contains("[DA COMPLETARE]")
            && trimmed.hasSuffix(".apps.googleusercontent.com")
    }

    /// URL Privacy e Termini (S-89k), in italiano o inglese in base alla lingua corrente.
    static func privacyURL(locale: Locale = .current) -> URL {
        let isItalian = locale.language.languageCode?.identifier == "it"
        let path = isItalian ? "https://bucktrailapp.com/privacy" : "https://bucktrailapp.com/privacy-en"
        return URL(string: path)!
    }

    static func termsURL(locale: Locale = .current) -> URL {
        let isItalian = locale.language.languageCode?.identifier == "it"
        let path = isItalian ? "https://bucktrailapp.com/termini" : "https://bucktrailapp.com/terms-en"
        return URL(string: path)!
    }
}
