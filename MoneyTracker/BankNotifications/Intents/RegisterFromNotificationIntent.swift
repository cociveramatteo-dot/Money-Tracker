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
    @Parameter(title: "bank_notif_intent_text", description: "bank_notif_intent_text_help")
    var text: String

    @Parameter(title: "Titolo", description: "Titolo facoltativo della notifica")
    var titleText: String?

    @Parameter(title: "bank_notif_intent_app", description: "bank_notif_intent_app_help")
    var appName: String?

    @Parameter(title: "Data", description: "Data della notifica (facoltativa)")
    var dateText: String?

    func perform() async throws -> some IntentResult {
        // S-93a: le notifiche delle banche sono archiviate; il comando pronto resta per quelle di Wallet.
        guard BankFeatureFlags.genericNotificationsEnabled else {
            await Self.saveWalletNotification(title: titleText ?? "", body: text, appName: appName,
                                              store: .intentShared)
            return .result()
        }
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

    /// Notifica di Wallet: titolo = nome della carta, poi negozio («Nome. Città, Regione») e importo.
    /// Senza un importo (biglietti, avvisi) non si salva niente.
    @discardableResult
    static func saveWalletNotification(title: String, body: String, appName: String?,
                                       store: BankInboxStore) async -> BankDraftItem? {
        guard isWalletApp(appName) else { return nil }
        // iOS scrive gli importi con spazi non separabili («3,50\u{00A0}€») che il lettore non riconosce.
        let body = body.replacingOccurrences(of: #"[\u00A0\u202F\u2009]"#, with: " ", options: .regularExpression)
        let text = [title, body].joined(separator: "\n")
        guard case .found(let amount) = BankAmountParser.extract(normalizedText: body) else { return nil }
        let amountText = String(format: "%d.%02d %@", Int(amount.cents / 100), Int(amount.cents % 100), amount.currency)
        let digits = text.range(of: #"[•*·]{2,}[ ]?[0-9]{4}"#, options: .regularExpression).map { String(text[$0]) }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = digits ?? (["", "apple pay", "wallet"].contains(name.lowercased()) ? nil : name)
        return await RegisterWalletTransactionIntent.save(
            amountText: amountText, merchantText: merchant(in: body), cardText: card, store: store
        )
    }

    /// «BANK_NAME» è il segnaposto del modello: chi non lo cambia va accettato lo stesso. Un nome di banca no,
    /// così le vecchie automazioni della banca restano mute.
    nonisolated static func isWalletApp(_ name: String?) -> Bool {
        let value = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.isEmpty || value == "bank_name"
            || ["wallet", "apple pay", "钱包", "ウォレット"].contains { value.contains($0) }
    }

    /// Prima riga del testo che non sia solo l'importo, senza «. Città, Regione» in coda.
    nonisolated static func merchant(in body: String) -> String? {
        let noise = [
            #"(?i)(?:(?:€|\$|£|¥|EUR|USD|GBP|CHF)[ ]?[0-9][0-9.,]*|[0-9][0-9.,]*[ ]?(?:€|\$|£|¥|EUR|USD|GBP|CHF))"#,
            #"[•*·]{2,}[ ]?[0-9]{4}"#,
        ]
        for line in body.split(whereSeparator: \.isNewline) {
            var cleaned = noise.reduce(String(line)) {
                $0.replacingOccurrences(of: $1, with: "", options: .regularExpression)
            }.trimmingCharacters(in: .whitespaces)
            cleaned = cleaned
                .replacingOccurrences(of: #"\.\s+[^.]+,\s*[^.,]+$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
            if !cleaned.isEmpty { return cleaned }
        }
        return nil
    }
}
