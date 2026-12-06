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
        let store = BankInboxStore.intentShared
        let enabled = await store.isEnabled()
        guard enabled else { return .result() }

        let cleanedMerchant = (merchantText ?? nameText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let card = (cardText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let merchantSegment = cleanedMerchant.isEmpty
            ? (card.isEmpty ? "Apple Pay" : "Apple Pay · \(card)")
            : cleanedMerchant
        let cardSegment = card.isEmpty ? "" : " carta \(card)"

        let composedBody = "Pagamento \(amountText)\(cardSegment) presso \(merchantSegment)"
        let envelope = BankNotificationEnvelope(
            channel: .iosWallet,
            sourceId: "wallet",
            sourceLabel: card.isEmpty ? "Apple Wallet" : "Wallet · \(card)",
            title: "Apple Pay",
            subtitle: "",
            body: composedBody,
            postedAtEpochSeconds: Int64(Date().timeIntervalSince1970)
        )
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        _ = await store.ingest(envelope: envelope, appCurrency: currency, requiresEnabled: true)
        return .result()
    }
}
