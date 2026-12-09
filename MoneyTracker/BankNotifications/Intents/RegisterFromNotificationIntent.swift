import AppIntents
import Foundation

/// S-83d §10.2 · Azione Comandi «Registra da notifica».
/// - `openAppWhenRun = false`, `authenticationPolicy = .alwaysAllowed` (funziona a telefono bloccato)
/// - Scrive SOLO nella cassetta locale `BankInboxStore`, MAI nel database SwiftData
/// - Zero rete, zero dialogo, mai `throw` verso Comandi, nessun parametro `Double`
struct RegisterFromNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Registra da notifica"
    static let description = IntentDescription("Salva come bozza un movimento letto da una notifica bancaria sul dispositivo.")
    static let openAppWhenRun: Bool = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    /// S-93a: archiviato per il lancio 1.0 (`BankFeatureFlags.genericNotificationsEnabled = false`).
    static var isDiscoverable: Bool { BankFeatureFlags.genericNotificationsEnabled }

    @Parameter(title: "bank_notif_intent_text", description: "bank_notif_intent_text_help")
    var text: String

    @Parameter(title: "Titolo", description: "Titolo facoltativo della notifica")
    var titleText: String?

    @Parameter(title: "bank_notif_intent_app", description: "bank_notif_intent_app_help")
    var appName: String?

    @Parameter(title: "Data", description: "Data della notifica (facoltativa)")
    var dateText: String?

    func perform() async throws -> some IntentResult {
        guard BankFeatureFlags.genericNotificationsEnabled else { return .result() }
        let store = BankInboxStore.intentShared
        let enabled = await store.isEnabled()
        guard enabled else { return .result() }

        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return .result() }

        let label = appName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLabel = label.flatMap { $0.isEmpty ? nil : $0 } ?? "Banca"
        let isSms = resolvedLabel.lowercased().hasPrefix("sms")
        let sourceId = BankTextNormalizer.foldForMatch(resolvedLabel)

        let envelope = BankNotificationEnvelope(
            channel: isSms ? .iosSms : .iosNotification,
            sourceId: sourceId.isEmpty ? "generic" : sourceId,
            sourceLabel: resolvedLabel,
            title: titleText ?? "",
            subtitle: "",
            body: trimmedText,
            postedAtEpochSeconds: Int64(Date().timeIntervalSince1970)
        )
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        _ = await store.ingest(envelope: envelope, appCurrency: currency, requiresEnabled: true, fromAutomation: true)
        return .result()
    }
}
