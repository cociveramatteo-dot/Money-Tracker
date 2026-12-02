import Foundation

/// Punto unico di configurazione per acquisti e prova gratuita (S-92).
///
/// In Debug e in demo il paywall e il flusso StoreKit/simulatore sono sempre
/// provabili. In Release resta spento (`isEnabledInRelease = false`) finché
/// Matteo non approva i prodotti sugli store e abilita il rilascio.
nonisolated enum StoreConfig {
    static let fullProductID = "bucktrail.full"
    static let trialProductID = "bucktrail.trial7d"

    static let allProductIDs: [String] = [fullProductID, trialProductID]

    /// Durata prova: 7 giorni esatti (168 ore).
    static let trialDurationSeconds: TimeInterval = 7 * 24 * 60 * 60

    /// Finestra avviso discreto in Home (decisione D9: solo ultimi 2 giorni).
    static let homeBannerThresholdSeconds: TimeInterval = 2 * 24 * 60 * 60

    /// Intervallo massimo tra due refresh dell'ora server (6 ore, §10.2).
    static let serverClockRefreshIntervalSeconds: TimeInterval = 6 * 60 * 60

    /// Timeout massimo dello stato `.loading` all'avvio (§6.2).
    static let initialLoadTimeoutSeconds: TimeInterval = 3.0

    /// Segnaposto di riferimento: App Apple ID (App Store Connect → App Information).
    /// Sul server va nel segreto Supabase `APPLE_APP_APPLE_ID`.
    static let appleAppAppleID = "[DA COMPLETARE]"

    /// Interruttore di rilascio: spento in Release finché Matteo non completa S-92q1/q4.
    static let isEnabledInRelease = false

    static var isPaywallEnabled: Bool {
        #if DEBUG
        return true
        #else
        return isEnabledInRelease
        #endif
    }

    static var privacyURL: URL {
        let isItalian = Locale.preferredLanguages.first?.lowercased().hasPrefix("it") == true
        return URL(string: isItalian ? "https://bucktrailapp.com/privacy.html" : "https://bucktrailapp.com/privacy-en.html")!
    }

    static var termsURL: URL {
        let isItalian = Locale.preferredLanguages.first?.lowercased().hasPrefix("it") == true
        return URL(string: isItalian ? "https://bucktrailapp.com/termini.html" : "https://bucktrailapp.com/terms-en.html")!
    }

    static let appleStandardEULAURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
