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

    @Parameter(title: "Testo", description: "Trascina qui la variabile Notifica")
    var text: String

    @Parameter(title: "Titolo", description: "Titolo facoltativo della notifica")
    var titleText: String?

    @Parameter(title: "App", description: "Nome dell'app bancaria (facoltativo)")
    var appName: String?

    @Parameter(title: "Data", description: "Data della notifica (facoltativa)")
    var dateText: String?

    func perform() async throws -> some IntentResult {
        let store = BankInboxStore.shared
        let enabled = await store.isEnabled()
        guard enabled else { return .result() }

        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return .result() }

        let label = appName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLabel = (label?.isEmpty == false) ? label! : "Banca"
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
        _ = await store.ingest(envelope: envelope)
        return .result()
    }
}
