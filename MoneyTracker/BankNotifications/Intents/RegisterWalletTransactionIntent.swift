import AppIntents
import Foundation

/// S-83d §10.3 · Azione Comandi «Registra pagamento Wallet» (disponibile anche su iOS < 27).
/// Tutti i parametri sono `String` (importo passato attraverso `BankAmountParser` -> `Decimal`, mai `Double`).
struct RegisterWalletTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "Registra pagamento Wallet"
    static let description = IntentDescription("Salva come bozza un pagamento Apple Pay / Wallet sul dispositivo.")
    static let openAppWhenRun: Bool = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Importo", description: "Importo della transazione Wallet")
    var amountText: String

    @Parameter(title: "Esercente", description: "Nome esercente")
    var merchantText: String?

    @Parameter(title: "Carta", description: "Carta o pass usato")
    var cardText: String?

    @Parameter(title: "Nome", description: "Nome facoltativo")
    var nameText: String?

    func perform() async throws -> some IntentResult {
        await Self.save(amountText: amountText, merchantText: merchantText ?? nameText, cardText: cardText,
                        store: .intentShared)
        return .result()
    }

    /// Salvataggio come bozza Wallet, comune a questa azione e alla notifica di Wallet letta dal comando pronto.
    @discardableResult
    static func save(amountText: String, merchantText: String?, cardText: String?,
                     store: BankInboxStore) async -> BankDraftItem? {
        guard await store.isEnabled() else { return nil }

        let cleanedMerchant = (merchantText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let card = (cardText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedAmount = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isMissingOrZeroAmount = Self.isZeroOrEmptyAmount(cleanedAmount)
        let merchantSegment = cleanedMerchant.isEmpty ? "Apple Pay" : cleanedMerchant
        let amountSegment = isMissingOrZeroAmount ? "" : " \(cleanedAmount)"

        // §27.4: passa la carta nel campo strutturato `instrumentHint` invece di comporla nel corpo.
        let composedBody = "Pagamento\(amountSegment) presso \(merchantSegment)"
        let envelope = BankNotificationEnvelope(
            channel: .iosWallet,
            sourceId: BankAccountDirectory.appleWalletSourceId,
            sourceLabel: "Apple Wallet",
            title: "Apple Pay",
            subtitle: "",
            body: composedBody,
            postedAtEpochSeconds: Int64(Date().timeIntervalSince1970),
            instrumentHint: card.isEmpty ? nil : card
        )
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        return await store.ingest(envelope: envelope, appCurrency: currency, requiresEnabled: true)
    }

    nonisolated static func isZeroOrEmptyAmount(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let stripped = trimmed
            .replacingOccurrences(of: #"(?i)(?:eur|usd|gbp|chf|cad|aud|jpy|euro|€|\$|£|¥)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        if stripped.isEmpty { return true }
        if let decimal = Decimal(string: stripped, locale: Locale(identifier: "en_US_POSIX")) {
            return decimal <= 0
        }
        return false
    }
}
