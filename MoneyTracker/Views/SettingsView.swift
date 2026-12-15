import SwiftUI
import SwiftData
import AppIntents
import UniformTypeIdentifiers
import LocalAuthentication

// MARK: - In-memory CSV file (SEC-03: no temp file on disk; SEC-05: safe to share)
struct CSVFile: Transferable {
    let csvString: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in
            Data(file.csvString.utf8)
        }
        .suggestedFileName { _ in "transazioni.csv" }
    }
}

// MARK: - Full data export (JSON) — GDPR art. 20, diritto alla portabilità dei dati
//
// Il CSV sopra copre solo le transazioni (comodo per Excel/Numbers); questo export
// copre TUTTI i dati personali dell'utente in un unico file leggibile (conti, budget,
// obiettivi inclusi), così l'utente può richiedere/portare via l'intero suo profilo.

extension EnvironmentValues {
    @Entry var accountModelContext: ModelContext? = nil
}

struct SettingsView: View {
    var initialSubroute: GuideSettingsSubroute? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.accountModelContext) private var accountContext
    @Environment(\.dismiss)      private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var navPath: [GuideSettingsSubroute] = []
    @State private var didApplyInitialSubroute = false

    // PERF-04: replaced @Query (keeps all rows in memory) with lazy fetch for count + CSV
    @State private var transactionCount: Int = 0
    @State private var csvData: CSVFile? = nil
    @State private var isGeneratingCSV: Bool = false
    @AppStorage(OverdueConfirmDelay.appStorageKey) private var overdueDelayRaw = OverdueConfirmDelay.nextDay.rawValue
    @State private var jsonExportData: JSONExportFile? = nil
    @State private var isGeneratingJSON: Bool = false
    @State private var jsonExportError: String? = nil

    @AppStorage("currencyCode")          private var savedCurrency:       String = "EUR"
    @AppStorage("notificationsEnabled")  private var notificationsEnabled: Bool = true
    @AppStorage("demoModeEnabled")       private var demoModeEnabled:      Bool = false
    @AppStorage(Haptics.key)             private var hapticsEnabled:       Bool = true
    @AppStorage("appLockEnabled")        private var appLockEnabled:       Bool = false
    @AppStorage("showFixedExpensesTotal") private var showFixedExpensesTotal: Bool = true
    @AppStorage("showFixedIncomeTotal")   private var showFixedIncomeTotal:   Bool = true
    @AppStorage(SplitPreferences.includeInForecastKey) private var includeSplitsInForecast: Bool = true
    @AppStorage(SplitPreferences.reminderDaysKey) private var splitReminderDays: Int = 0

    // Letto una volta: cambia solo se l'utente aggiunge/rimuove Face ID o il codice
    // dispositivo mentre l'app è aperta, caso limite non ricontrollato ad ogni render.
    private let biometricAvailable = LAContextAuthenticator().isAvailable

    @State private var pickerCurrency: String = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
    @State private var pendingCurrency: String = ""
    @State private var showCurrencyConfirm = false

    // MARK: - Data

    private let currencyCodes: [(code: String, symbol: String)] = [
        ("EUR", "€"), ("USD", "$"), ("GBP", "£"), ("CHF", "₣"), ("JPY", "¥"),
        ("CAD", "CA$"), ("AUD", "A$"), ("SEK", "kr"), ("NOK", "kr"), ("DKK", "kr"),
        ("PLN", "zł"), ("RON", "lei"), ("HRK", "kn"), ("CZK", "Kč"), ("HUF", "Ft"),
    ]

    private var currencies: [(code: String, symbol: String, name: String)] {
        currencyCodes.map { pair in
            let localizedName = Locale.current.localizedString(forCurrencyCode: pair.code)
                             ?? pair.code
            return (pair.code, pair.symbol, localizedName)
        }
    }

    // MARK: - Body

    /// Promemoria crediti aperti (S-80 §6.7–6.8, Q3): Spento · 7 · 14 · 30 giorni. Locale, non sincronizzato.
    private var splitReminderRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Promemoria crediti aperti")
                    .scaledFont(size: 15)
                    .foregroundStyle(DS.ink)
                Text("split_reminder_setting_subtitle")
                    .scaledFont(size: 11)
                    .foregroundStyle(DS.smoke)
            }
            Spacer()
            Picker("Promemoria crediti aperti", selection: $splitReminderDays) {
                Text("Spento").tag(0)
                ForEach(SplitReminderPlanner.allowedDays, id: \.self) { days in
                    Text(String.localizedStringWithFormat(
                        NSLocalizedString("split_reminder_days", comment: "N days"), days
                    ))
                    .tag(days)
                }
            }
            .pickerStyle(.menu)
            .tint(DS.ink)
            .disabled(!notificationsEnabled)
            .accessibilityIdentifier("picker_splitReminderDays")
            .onChange(of: splitReminderDays) { _, days in
                if days > 0 { SystemNotificationManager.shared.requestPermission() }
            }
        }
        .opacity(notificationsEnabled ? 1 : 0.4)
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl) {

                    if StoreConfig.isPaywallEnabled {
                        StoreSettingsSection()
                        ThinDivider()
                    }

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Lingua")
                        Text("La lingua dell'app segue le preferenze di sistema.")
                            .scaledFont(size: 13)
                            .foregroundStyle(DS.smoke)
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            HStack {
                                Image(systemName: "gear")
                                    .scaledFont(size: 15)
                                Text("Apri Impostazioni iOS")
                                    .scaledFont(size: 15, weight: .medium)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .scaledFont(size: 12)
                            }
                            .foregroundStyle(DS.ink)
                        }
                        .buttonStyle(.plain)
                        .guideAnchor(.settingsAuditLogRow, cornerRadius: 12, padding: 4)
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Valuta")
                        Picker("", selection: $pickerCurrency) {
                            ForEach(currencies, id: \.code) { c in
                                Text(c.symbol + "  " + c.name).tag(c.code)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(DS.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onChange(of: pickerCurrency) { _, newVal in
                            guard newVal != savedCurrency else { return }
                            pendingCurrency = newVal
                            showCurrencyConfirm = true
                        }
                    }
                    .guideAnchor(.settingsCurrencyRow, cornerRadius: 12, padding: 4)
                    .id(GuideAnchorID.settingsCurrencyRow)
                    .sheet(isPresented: $showCurrencyConfirm) {
                        CurrencyConfirmSheet(
                            newSymbol: currencies.first(where: { $0.code == pendingCurrency })?.symbol ?? pendingCurrency,
                            newName:   currencies.first(where: { $0.code == pendingCurrency })?.name   ?? pendingCurrency
                        ) {
                            savedCurrency = pendingCurrency
                            showCurrencyConfirm = false
                        } onCancel: {
                            pickerCurrency = savedCurrency
                            showCurrencyConfirm = false
                        }
                        .presentationDetents([.height(272)])
                        .presentationDragIndicator(.visible)
                        .presentationCornerRadius(24)
                        .presentationBackground(DS.paper)
                        .interactiveDismissDisabled()
                    }
                    .onChange(of: savedCurrency) { _, newVal in
                        if pickerCurrency != newVal { pickerCurrency = newVal }
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Notifiche")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Avvisi automatici")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Budget quasi esaurito, spese fisse da confermare, scadenze obiettivi e soglie di saldo")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $notificationsEnabled)
                                .tint(DS.ink)
                                .labelsHidden()
                                .onChange(of: notificationsEnabled) { _, enabled in
                                    if enabled {
                                        SystemNotificationManager.shared.requestPermission()
                                    } else {
                                        SystemNotificationManager.shared.cancelAll()
                                    }
                                }
                        }

                        ThinDivider()

                        let overdueLayout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s))
                            : AnyLayout(HStackLayout(spacing: DS.Space.m))
                        overdueLayout {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NSLocalizedString("overdue_delay_title", value: "Spese fisse da confermare", comment: ""))
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text(NSLocalizedString("overdue_delay_subtitle", value: "Dopo quanto una spesa pianificata compare in «Da confermare»", comment: ""))
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            if !dynamicTypeSize.isAccessibilitySize {
                                Spacer(minLength: DS.Space.s)
                            }
                            Menu {
                                ForEach(OverdueConfirmDelay.allCases) { option in
                                    Button {
                                        overdueDelayRaw = option.rawValue
                                    } label: {
                                        HStack {
                                            Text(option.localizedTitle)
                                            if OverdueConfirmDelay.from(raw: overdueDelayRaw) == option {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(OverdueConfirmDelay.from(raw: overdueDelayRaw).localizedTitle)
                                        .scaledFont(size: 13, weight: .medium)
                                        .foregroundStyle(DS.ink)
                                        .lineLimit(1)
                                        // La scelta si legge intera: semmai va a capo la descrizione accanto.
                                        .fixedSize()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(DS.smoke)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DS.fog, in: RoundedRectangle(cornerRadius: 8))
                            }
                            .accessibilityIdentifier("settings_overdueDelay")
                        }
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Sicurezza")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Blocco con Face ID")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text(LocalizedStringKey(biometricAvailable
                                     ? "Richiede Face ID, Touch ID o il codice del dispositivo all'apertura"
                                     : "Nessun metodo di sblocco configurato su questo dispositivo"))
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            // PROP-03: disattivare una protezione di sicurezza è un'azione
                            // ad alto rischio (es. telefono già sbloccato in mano a
                            // qualcun altro) — richiede una nuova conferma biometrica,
                            // non basta che l'app fosse già aperta. Attivarla invece resta
                            // libero: non c'è nulla da proteggere nell'aumentare la sicurezza.
                            Toggle("", isOn: Binding(
                                get: { appLockEnabled },
                                set: { newValue in
                                    if newValue {
                                        appLockEnabled = true
                                    } else {
                                        Task {
                                            let authenticator = LAContextAuthenticator()
                                            var confirmed = true
                                            if authenticator.isAvailable {
                                                confirmed = await authenticator.authenticate()
                                            }
                                            if confirmed { appLockEnabled = false }
                                        }
                                    }
                                }
                            ))
                            .tint(DS.ink)
                            .labelsHidden()
                            .disabled(!biometricAvailable)
                        }
                        .guideAnchor(.settingsFaceIDRow, cornerRadius: 12, padding: 4)

                        ThinDivider()

                        if E2EFeature.isEnabled, SupabaseManager.shared.isLoggedIn, !demoModeEnabled {
                            E2ESettingsRow(controller: .shared)
                        }

                        Button {
                            showAuditLog = true
                        } label: {
                            HStack {
                                Text("Cronologia modifiche")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .scaledFont(size: 12)
                                    .foregroundStyle(DS.smoke)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .guideAnchor(.settingsAuditLogRow, cornerRadius: 12, padding: 4)
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Vibrazioni")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Un tocco breve quando salvi, cambi scheda o tieni premuta un'icona")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $hapticsEnabled)
                                .tint(DS.ink)
                                .labelsHidden()
                                .accessibilityLabel(Text("Vibrazioni"))
                                .accessibilityIdentifier("toggle_haptics")
                                .onChange(of: hapticsEnabled) { _, on in if on { haptic(.medium) } }
                        }
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Home")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Spese fisse mensili")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Mostra il totale delle spese fisse del mese in home")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $showFixedExpensesTotal)
                                .tint(DS.ink)
                                .labelsHidden()
                        }
                        ThinDivider()
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Entrate fisse mensili")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Mostra il totale delle entrate fisse del mese in home")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $showFixedIncomeTotal)
                                .tint(DS.ink)
                                .labelsHidden()
                        }
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Crediti da recuperare")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Includi nelle previsioni")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("Somma i crediti aperti al saldo atteso e a «A conti fatti»")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $includeSplitsInForecast)
                                .tint(DS.ink)
                                .labelsHidden()
                                .accessibilityIdentifier("toggle_splitsIncludeInForecast")
                        }
                        ThinDivider()
                        splitReminderRow
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Esportazione dati")

                        Text("Esporta tutte le transazioni in formato CSV, compatibile con Excel e Numbers.")
                            .scaledFont(size: 13)
                            .foregroundStyle(DS.smoke)

                        if let file = csvData {
                            ShareLink(
                                item: file,
                                preview: SharePreview("transazioni.csv", icon: Image(systemName: "tablecells"))
                            ) {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                        .scaledFont(size: 15)
                                    Text("Condividi CSV")
                                        .scaledFont(size: 15, weight: .medium)
                                }
                                .foregroundStyle(DS.paper)
                                .frame(maxWidth: .infinity)
                                .frame(height: DS.Layout.buttonHeight)
                                .background(DS.ink)
                                .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                            }
                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                        } else if isGeneratingCSV {
                            HStack {
                                ProgressView()
                                    .tint(DS.paper)
                                Text("Generazione in corso…")
                                    .scaledFont(size: 17, weight: .semibold)
                                    .foregroundStyle(DS.paper)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: DS.Layout.buttonHeight)
                            .background(DS.ink.opacity(0.6))
                            .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                        } else {
                            PrimaryButton(title: "Genera CSV") {
                                Task { @MainActor in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        isGeneratingCSV = true
                                    }
                                    generateCSV()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        isGeneratingCSV = false
                                    }
                                }
                            }
                        }

                        ThinDivider()

                        // GDPR art. 20 — export completo (conti, movimenti, ricorrenze, budget, obiettivi, spese divise).
                        Text("Esporta tutti i tuoi dati (conti, movimenti, ricorrenze, budget, obiettivi e spese divise) in un unico file JSON.")
                            .scaledFont(size: 13)
                            .foregroundStyle(DS.smoke)

                        if let file = jsonExportData {
                            ShareLink(
                                item: file,
                                preview: SharePreview("i-miei-dati-bucktrail.json", icon: Image(systemName: "doc.text"))
                            ) {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                        .scaledFont(size: 15)
                                    Text("Condividi tutti i dati (JSON)")
                                        .scaledFont(size: 15, weight: .medium)
                                }
                                .foregroundStyle(DS.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: DS.Layout.buttonHeight)
                                .background(DS.fog)
                                .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                            }
                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                        } else if isGeneratingJSON {
                            HStack {
                                ProgressView().tint(DS.ink)
                                Text("Generazione in corso…")
                                    .scaledFont(size: 15, weight: .medium)
                                    .foregroundStyle(DS.ink)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: DS.Layout.buttonHeight)
                            .background(DS.fog)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                        } else {
                            Button {
                                Task { @MainActor in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        isGeneratingJSON = true
                                    }
                                    generateFullExport()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        isGeneratingJSON = false
                                    }
                                }
                            } label: {
                                Text("Esporta tutti i dati (JSON)")
                                    .scaledFont(size: 15, weight: .medium)
                                    .foregroundStyle(DS.ink)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: DS.Layout.buttonHeight)
                                    .background(DS.fog)
                                    .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                            }
                        }
                        if let jsonExportError {
                            Text(jsonExportError)
                                .scaledFont(size: 13)
                                .foregroundStyle(DS.negative)
                        }
                    }

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Importazione dati")
                        ImportDataSection()
                    }
                    .guideAnchor(.settingsImportSection, cornerRadius: 14, padding: 4)
                    .id(GuideAnchorID.settingsImportSection)

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.l) {
                        SectionLabel(text: "Modalità Demo")
                        Text("Mostra l'app con dati di esempio senza esporre i tuoi dati reali. Utile per mostrare Bucktrail ad amici o colleghi.")
                            .scaledFont(size: 13)
                            .foregroundStyle(DS.smoke)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Attiva modalità demo")
                                    .scaledFont(size: 15)
                                    .foregroundStyle(DS.ink)
                                Text("I tuoi dati reali restano intatti e privati")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Toggle("", isOn: $demoModeEnabled)
                                .tint(.orange)
                                .labelsHidden()
                                .accessibilityIdentifier("toggle_demoMode")
                        }
                        .guideAnchor(.settingsDemoToggle, cornerRadius: 12, padding: 4)
                        .id(GuideAnchorID.settingsDemoToggle)

                        if demoModeEnabled {
                            HStack(spacing: DS.Space.s) {
                                Image(systemName: "info.circle.fill")
                                    .scaledFont(size: 13)
                                    .foregroundStyle(.orange)
                                Text("Stai usando dati di esempio. Per tornare ai tuoi dati reali disattiva l'interruttore.")
                                    .scaledFont(size: 12)
                                    .foregroundStyle(DS.smoke)
                            }
                            .padding(DS.Space.m)
                            .background(DS.fog.opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .transition(.scale(scale: 0.95).combined(with: .opacity))
                        }
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: demoModeEnabled)

                    ThinDivider()

                    AutomationSettingsSection(onCloseSettingsForAction: { dismiss() })

                    ThinDivider()

                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        SectionLabel(text: "Info")
                        HStack {
                            Text("Versione")
                                .scaledFont(size: 15)
                                .foregroundStyle(DS.smoke)
                            Spacer()
                            Text(Self.formattedAppVersion())
                                .scaledFont(size: 15)
                                .monospacedDigit()
                                .foregroundStyle(DS.smoke)
                                .accessibilityIdentifier("settings_appVersion")
                        }
                        ThinDivider()
                        HStack {
                            Text("Transazioni totali")
                                .scaledFont(size: 15)
                                .foregroundStyle(DS.smoke)
                            Spacer()
                            Text("\(transactionCount)")
                                .scaledFont(size: 15)
                                .foregroundStyle(DS.smoke)
                        }
                    }

                    ThinDivider()

                    CacheSettingsSection(onCleaned: showCacheCleanedToast)
                        .guideAnchor(.settingsCacheSection, cornerRadius: 14, padding: 4)
                        .id(GuideAnchorID.settingsCacheSection)

                    ThinDivider()

                    // MARK: Profilo / Account
                    accountSection
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
                guard let target = GuideStore.shared.requestedScrollAnchor else { return }
                switch target {
                case .settingsCurrencyRow, .settingsFaceIDRow, .settingsAuditLogRow:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.settingsCurrencyRow, anchor: .top)
                    }
                case .settingsImportSection, .settingsDemoToggle, .settingsSiriRow, .settingsWalletRow:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.settingsDemoToggle, anchor: .center)
                    }
                case .settingsCacheSection:
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollProxy.scrollTo(GuideAnchorID.settingsCacheSection, anchor: .bottom)
                    }
                default:
                    break
                }
            }
            }
            .overlay(alignment: .bottom) {
                if let toast = cacheToastMessage {
                    HStack(spacing: DS.Space.s) {
                        Image(systemName: "checkmark.circle.fill")
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.heroAccent)
                        Text(toast)
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(DS.heroText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, DS.Space.l)
                    .padding(.vertical, DS.Space.m)
                    .background(DS.hero, in: Capsule())
                    .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
                    .padding(.horizontal, DS.Layout.margin)
                    .padding(.bottom, DS.Space.l)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("toast_cacheCleaned")
                }
            }
            .navigationTitle("Impostazioni")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: GuideSettingsSubroute.self) { route in
                switch route {
                case .guideHub:
                    GuideHubView(onCloseSettingsForAction: { dismiss() })
                case .quickAdd:
                    GuideQuickAddInfoView()
                case .siri:
                    SiriAutomationPage()
                case .backTap:
                    AutomationPage("automation_shortcut_title") {
                        SectionLabel(text: "automation_movement_title")
                        BackTapSetupGuide()
                    }
                case .wallet:
                    AutomationPage(BankFeatureFlags.genericNotificationsEnabled ? "automation_bank_title" : "wallet_settings_title") {
                        Text(BankFeatureFlags.genericNotificationsEnabled ? "bank_notif_beta_caption" : "wallet_caption")
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        BankSettingsSection()
                    }
                }
            }
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        haptic(.soft)
                        GuideStore.shared.openMap(.settingsPart1)
                    } label: {
                        Image(systemName: "questionmark.circle")
                            .scaledFont(size: 16, weight: .medium)
                            .foregroundStyle(DS.smoke)
                    }
                    .accessibilityLabel(GuideL10n.string("guide_hub_maps_title", fallback: "Mappe"))
                    .accessibilityIdentifier("btn_settingsMapHelp")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    GhostButton(title: "Chiudi") { dismiss() }
                        .accessibilityIdentifier("btn_closeSettings")
                }
            }
            .sheet(isPresented: $showAuditLog) { AuditLogView() }
            .onAppear {
                // PERF-04: fetch only the count, not all rows
                transactionCount = (try? context.fetchCount(FetchDescriptor<Transaction>())) ?? 0
                if !didApplyInitialSubroute, let sub = initialSubroute {
                    didApplyInitialSubroute = true
                    navPath = [sub]
                }
            }
            .onChange(of: GuideStore.shared.requestedSettingsSubroute) { _, newSub in
                guard let newSub else { return }
                navPath = [newSub]
            }
            .onDisappear {
                cacheToastTask?.cancel()
            }
        }
        .guideHost(.settingsSheet)
        .onAppear { GuideStore.shared.settingsPresentedCount += 1 }
        .onDisappear {
            GuideStore.shared.settingsPresentedCount = max(0, GuideStore.shared.settingsPresentedCount - 1)
            // Chiusa la schermata Impostazioni, la mappa «?» di Impostazioni si toglie (come «Chiudi»).
            if GuideStore.shared.activeMap?.host == .settingsSheet, GuideStore.shared.settingsPresentedCount == 0 {
                GuideStore.shared.closeMap()
            }
        }
    }

    private func showCacheCleanedToast(freedBytes: Int64) {
        let message: String
        if freedBytes > 0 {
            let format = Bundle.main.localizedString(
                forKey: "cache_cleaned_toast_format",
                value: "Cache pulita · liberati %@",
                table: nil
            )
            message = String(format: format, AppCacheCleaner.formattedSize(freedBytes))
        } else {
            message = Bundle.main.localizedString(
                forKey: "cache_cleaned_toast_simple",
                value: "Cache già pulita",
                table: nil
            )
        }
        cacheToastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.22)) {
            cacheToastMessage = message
        }
        UIAccessibility.post(notification: .announcement, argument: message)
        cacheToastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.22)) {
                cacheToastMessage = nil
            }
        }
    }

    static func formattedAppVersion(bundle: Bundle = .main) -> String {
        #if COCI
        // Build personale di Matteo (.cantiere/strumenti/installa-coci.sh).
        return "2.0 COCI"
        #else
        let short = (bundle.infoDictionary?["CFBundleShortVersionString"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "2.0"
        let build = (bundle.infoDictionary?["CFBundleVersion"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "3"
        return "\(short) (\(build))"
        #endif
    }

    // MARK: - Account / Profilo

    @State private var showLogoutConfirm = false
    @State private var showChangePassword = false

    private var changePasswordFixtureActive: Bool {
        #if DEBUG
        ChangePasswordFixture.isActive
        #else
        false
        #endif
    }

    @ViewBuilder private var changePasswordSheet: some View {
        #if DEBUG
        if ChangePasswordFixture.isActive {
            ChangePasswordView(service: ChangePasswordFixture.Fake(), fixtureEmail: ChangePasswordFixture.email)
        } else {
            ChangePasswordView()
        }
        #else
        ChangePasswordView()
        #endif
    }
    // Diritto all'oblio (GDPR art. 17): due passaggi separati — un primo avviso, poi
    // una conferma testuale ("ELIMINA") — perché è irreversibile e cancella anche
    // l'account Supabase stesso, non solo i dati locali.
    @State private var showDeleteAccountWarning  = false
    @State private var showDeleteAccountConfirm  = false
    @State private var deleteAccountConfirmText  = ""
    @State private var isDeletingAccount         = false
    @State private var deleteAccountError: String? = nil
    @State private var showAppleRevokeFallbackAlert = false
    @State private var showUseOnAndroidSheet     = false
    @State private var androidPasswordResetSent  = false
    @State private var androidEmailCopied        = false
    @State private var showAuditLog = false
    @State private var cacheToastMessage: String? = nil
    @State private var cacheToastTask: Task<Void, Never>? = nil

    @ViewBuilder private var accountSection: some View {
        let auth = SupabaseManager.shared
        VStack(alignment: .leading, spacing: DS.Space.l) {
            SectionLabel(text: "Account")

            // Email utente + metodo di accesso + eventuale badge Email nascosta da Apple (§7)
            if let email = auth.userEmail {
                HStack(alignment: .top, spacing: DS.Space.m) {
                    Image(systemName: "person.circle")
                        .scaledFont(size: 20)
                        .foregroundStyle(DS.smoke)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(email)
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.ink)
                        Text(String(
                            format: Bundle.main.localizedString(
                                forKey: "auth_signed_in_with_format",
                                value: "Accesso con: %@",
                                table: nil
                            ),
                            AccountProviderFormatter.label(for: auth.userIdentityProviders)
                        ))
                        .scaledFont(size: 12)
                        .foregroundStyle(DS.smoke)
                        if RelayHintPolicy.isApplePrivateRelay(email: email) {
                            Text(Bundle.main.localizedString(
                                forKey: "auth_apple_private_relay_label",
                                value: "Email nascosta da Apple",
                                table: nil
                            ))
                            .scaledFont(size: 12)
                            .foregroundStyle(DS.smoke)
                        }
                    }
                }

                // §6.6: visibile SOLO se le identità sono soltanto `apple` (nessuna `email`)
                if auth.isAppleOnlyAccount {
                    ThinDivider()
                    Button {
                        androidPasswordResetSent = false
                        androidEmailCopied = false
                        showUseOnAndroidSheet = true
                    } label: {
                        HStack {
                            Image(systemName: "iphone.and.arrow.forward")
                                .scaledFont(size: 15)
                                .foregroundStyle(DS.accent)
                            Text(Bundle.main.localizedString(
                                forKey: "auth_use_on_android_row",
                                value: "Usa Bucktrail anche su Android",
                                table: nil
                            ))
                            .scaledFont(size: 15, weight: .medium)
                            .foregroundStyle(DS.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $showUseOnAndroidSheet) {
                        useOnAndroidSheet(email: email)
                    }
                }

                ThinDivider()
            }

            // Cambia password (o «Imposta una password» per gli account entrati solo con Apple/Google)
            if auth.isLoggedIn || changePasswordFixtureActive {
                let hasPassword = changePasswordFixtureActive || auth.userIdentityProviders.isEmpty || auth.userIdentityProviders.contains("email")
                Button { showChangePassword = true } label: {
                    HStack(spacing: DS.Space.m) {
                        Image(systemName: "key.fill").scaledFont(size: 15).foregroundStyle(DS.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hasPassword ? "pwd_title" : "pwd_set_title")
                                .scaledFont(size: 15, weight: .medium).foregroundStyle(DS.ink)
                            if hasPassword {
                                Text("pwd_row_subtitle").scaledFont(size: 12).foregroundStyle(DS.smoke)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").scaledFont(size: 12, weight: .semibold).foregroundStyle(DS.smoke)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_changePassword")
                .sheet(isPresented: $showChangePassword) { changePasswordSheet }
                ThinDivider()
            }

            // Logout
            Button {
                showLogoutConfirm = true
            } label: {
                HStack {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .scaledFont(size: 15)
                    Text("Esci dall'account")
                        .scaledFont(size: 15, weight: .medium)
                    Spacer()
                }
                .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .confirmationDialog("Esci dall'account?",
                                isPresented: $showLogoutConfirm,
                                titleVisibility: .visible) {
                Button("Esci", role: .destructive) {
                    Task {
                        await SyncService.shared.signOutAndClear(
                            context: accountContext ?? context, pushPending: !demoModeEnabled
                        )
                    }
                }
                Button("Annulla", role: .cancel) { }
            } message: {
                Text("Dovrai effettuare di nuovo il login la prossima volta.")
            }

            // Elimina account — diritto all'oblio (GDPR art. 17). Due passaggi: un
            // avviso con le conseguenze, poi una conferma testuale, perché è l'unica
            // azione dell'app che cancella dati in modo irreversibile.
            Button {
                showDeleteAccountWarning = true
            } label: {
                HStack {
                    Image(systemName: "trash.fill")
                        .scaledFont(size: 15)
                    Text("Elimina account")
                        .scaledFont(size: 15, weight: .medium)
                    Spacer()
                }
                .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .disabled(isDeletingAccount)
            .alert(
                NSLocalizedString("Elimina", comment: "Delete alert title"),
                isPresented: $showDeleteAccountWarning
            ) {
                Button("Continua", role: .destructive) {
                    deleteAccountConfirmText = ""
                    showDeleteAccountConfirm = true
                }
                Button("Annulla", role: .cancel) { }
            } message: {
                Text("Verranno cancellati per sempre tutti i tuoi conti, movimenti, budget e obiettivi, sia sul dispositivo che sul cloud. L'operazione non è reversibile.")
            }
            .alert("Conferma eliminazione", isPresented: $showDeleteAccountConfirm) {
                TextField("Scrivi ELIMINA", text: $deleteAccountConfirmText)
                    .autocorrectionDisabled()
                // PROP-03: azione irreversibile più ad alto impatto dell'app — richiede
                // una nuova conferma biometrica anche se il telefono era già sbloccato,
                // non solo la conferma testuale sopra.
                Button("Elimina definitivamente", role: .destructive) {
                    Task {
                        let authenticator = LAContextAuthenticator()
                        var confirmed = true
                        if authenticator.isAvailable {
                            confirmed = await authenticator.authenticate()
                        }
                        if confirmed {
                            deleteAccountAction()
                        } else {
                            deleteAccountConfirmText = ""
                        }
                    }
                }
                .disabled(deleteAccountConfirmText != "ELIMINA")
                Button("Annulla", role: .cancel) { deleteAccountConfirmText = "" }
            } message: {
                Text("Per confermare, scrivi ELIMINA in maiuscolo.")
            }

            if isDeletingAccount {
                HStack(spacing: DS.Space.s) {
                    ProgressView().tint(DS.smoke)
                    Text("Eliminazione in corso…")
                        .scaledFont(size: 13)
                        .foregroundStyle(DS.smoke)
                }
            }
            if let err = deleteAccountError {
                Text(err)
                    .scaledFont(size: 12)
                    .foregroundStyle(.red)
            }
        }
        .alert(
            Bundle.main.localizedString(
                forKey: "auth_apple_revoke_failed_title",
                value: "Impossibile scollegare Apple",
                table: nil
            ),
            isPresented: $showAppleRevokeFallbackAlert
        ) {
            Button(
                Bundle.main.localizedString(
                    forKey: "auth_delete_anyway",
                    value: "Elimina comunque",
                    table: nil
                ),
                role: .destructive
            ) {
                deleteAccountAction(forceWithoutRevoke: true)
            }
            Button("Annulla", role: .cancel) { }
        } message: {
            Text(Bundle.main.localizedString(
                forKey: "auth_apple_revoke_failed_message",
                value: "Non siamo riusciti a scollegare Apple. Puoi eliminare comunque l'account e poi togliere Bucktrail da Impostazioni → [il tuo nome] → Accedi con Apple.",
                table: nil
            ))
        }
    }

    @ViewBuilder
    private func useOnAndroidSheet(email: String) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                Text(Bundle.main.localizedString(
                    forKey: "auth_use_on_android_desc",
                    value: "Per accedere su Android con questo account, imposta una password e poi usa «Continua con email» con l'indirizzo qui sotto.",
                    table: nil
                ))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)

                HStack {
                    Text(email)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.ink)
                        .lineLimit(2)
                    Spacer()
                    Button(Bundle.main.localizedString(
                        forKey: androidEmailCopied ? "auth_copied" : "auth_copy",
                        value: androidEmailCopied ? "Copiata" : "Copia",
                        table: nil
                    )) {
                        UIPasteboard.general.string = email
                        androidEmailCopied = true
                    }
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.accent)
                }
                .padding(DS.Space.l)
                .background(RoundedRectangle(cornerRadius: DS.Layout.cardRadius).fill(DS.surface))
                .overlay(RoundedRectangle(cornerRadius: DS.Layout.cardRadius).strokeBorder(DS.fog, lineWidth: 1))

                if androidPasswordResetSent {
                    Text(Bundle.main.localizedString(
                        forKey: "auth_use_on_android_sent",
                        value: "Ti abbiamo mandato un'email: apri il link e scegli la password.",
                        table: nil
                    ))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.accent)
                } else {
                    Button {
                        Task {
                            try? await SupabaseManager.shared.resetPassword(email: email)
                            androidPasswordResetSent = true
                        }
                    } label: {
                        Text(Bundle.main.localizedString(
                            forKey: "auth_set_password",
                            value: "Imposta una password",
                            table: nil
                        ))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .frame(maxWidth: .infinity, minHeight: DS.Layout.buttonHeight)
                        .background(Capsule().fill(DS.accent))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }
            .padding(DS.Layout.margin)
            .background(DS.paper.ignoresSafeArea())
            .navigationTitle(Bundle.main.localizedString(
                forKey: "auth_use_on_android_row",
                value: "Usa Bucktrail anche su Android",
                table: nil
            ))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) {
                        showUseOnAndroidSheet = false
                    }
                }
            }
        }
    }

    private func deleteAccountAction(forceWithoutRevoke: Bool = false) {
        isDeletingAccount = true
        deleteAccountError = nil
        let auth = SupabaseManager.shared
        let flow = AccountDeletionFlow()
        Task {
            do {
                let outcome = try await flow.execute(
                    userID: auth.userID?.uuidString,
                    hasAppleIdentity: auth.hasAppleIdentity,
                    accessToken: auth.currentAccessToken,
                    accessTokenProvider: { await auth.freshAccessToken() },
                    forceDeleteWithoutRevoke: forceWithoutRevoke
                ) {
                    try await SyncService.shared.deleteAccount(context: accountContext ?? context)
                }
                if outcome == .revocationFailedNeedsChoice {
                    showAppleRevokeFallbackAlert = true
                }
            } catch {
                deleteAccountError = String(
                    format: NSLocalizedString("Impossibile eliminare l'account: %@", comment: ""),
                    error.localizedDescription
                )
            }
            isDeletingAccount = false
            deleteAccountConfirmText = ""
        }
    }

    // MARK: - CSV Export

    /// Sanitises a CSV field: quotes it and escapes formula-injection characters.
    /// SEC-05: prevents =CMD(), +HYPERLINK(), etc. being treated as formulas by spreadsheet apps.
    private func csvEscape(_ field: String) -> String {
        var s = field
        // Prefix fields that start with formula-injection chars with a single apostrophe.
        if let first = s.first, "=+-@\t\r\n".contains(first) {
            s = "'" + s
        }
        // Always wrap in double-quotes; escape internal quotes per RFC 4180.
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private func generateCSV() {
        // SEC-03: fetch transactions on demand (no permanent @Query keeping all rows in memory)
        let allTransactions = (try? context.fetch(
            FetchDescriptor<Transaction>(sortBy: [SortDescriptor(\Transaction.date, order: .reverse)])
        )) ?? []

        let h1 = csvEscape(NSLocalizedString("Data", comment: ""))
        let h2 = csvEscape(NSLocalizedString("Descrizione", comment: ""))
        let h3 = csvEscape(NSLocalizedString("Importo", comment: ""))
        let h4 = csvEscape(NSLocalizedString("Tipo", comment: ""))
        let h5 = csvEscape(NSLocalizedString("Categoria", comment: ""))
        let h6 = csvEscape(NSLocalizedString("Conto", comment: ""))
        let h7 = csvEscape(NSLocalizedString("Fatto", comment: ""))
        let h8 = csvEscape(NSLocalizedString("Ricorrenza", comment: ""))
        var csv = "\(h1),\(h2),\(h3),\(h4),\(h5),\(h6),\(h7),\(h8)"

        // S-80o: colonne «Divisione» e «Tua quota» in coda, solo se esiste almeno uno split.
        let splitIndex = SplitSnapshotAdapter.buildIndex(
            splits: (try? context.fetch(FetchDescriptor<Split>())) ?? [],
            payments: (try? context.fetch(FetchDescriptor<SplitPayment>())) ?? [],
            transactions: allTransactions,
            currencyCode: savedCurrency
        )
        let splitLabels = SplitExport.CSVLabels.localized
        let withSplitColumns = SplitExport.hasCSVColumns(splitIndex)
        if withSplitColumns {
            csv += "," + SplitExport.csvHeaders(splitLabels).map(csvEscape).joined(separator: ",")
        }
        csv += "\n"

        for t in allTransactions {
            let date   = csvEscape(FormatterCache.csvDate.string(from: t.date))
            let name   = csvEscape(t.name)
            let amount = csvEscape(t.amount.fixedFractionString)
            let tipo   = csvEscape(NSLocalizedString(t.transactionType == .uscita ? "Uscita" : "Entrata", comment: ""))
            let cat    = csvEscape(NSLocalizedString(t.category, comment: ""))
            let acc    = csvEscape(t.account?.name ?? "")
            let done   = csvEscape(NSLocalizedString(t.isDone ? "Sì" : "No", comment: ""))
            let rec    = csvEscape(t.recurringFrequency)
            csv += "\(date),\(name),\(amount),\(tipo),\(cat),\(acc),\(done),\(rec)"
            if withSplitColumns {
                csv += "," + SplitExport.csvValues(
                    transactionId: t.id, index: splitIndex, labels: splitLabels
                ).map(csvEscape).joined(separator: ",")
            }
            csv += "\n"
        }

        // SEC-03: share in memory — no temp file written to disk
        csvData = CSVFile(csvString: csv)
    }

    /// GDPR art. 20 — export completo e leggibile di tutti i dati personali dell'utente,
    /// non solo le transazioni (vedi generateCSV sopra).
    private func generateFullExport() {
        do {
            let backup = BackupExport(
                accounts: try context.fetch(FetchDescriptor<Account>()),
                categories: try context.fetch(FetchDescriptor<Category>()),
                transactions: try context.fetch(FetchDescriptor<Transaction>()),
                recurringRules: try context.fetch(FetchDescriptor<RecurringRule>()),
                budgets: try context.fetch(FetchDescriptor<Budget>()),
                goals: try context.fetch(FetchDescriptor<Goal>()),
                splits: context.supportsSplits ? try context.fetch(FetchDescriptor<Split>()) : [],
                splitPayments: context.supportsSplits ? try context.fetch(FetchDescriptor<SplitPayment>()) : [],
                exportedAt: Date(),
                userEmail: SupabaseManager.shared.userEmail,
                currencyCode: savedCurrency
            )
            jsonExportData = JSONExportFile(jsonString: try BackupExport.encode(backup))
            jsonExportError = nil
        } catch {
            jsonExportError = error.localizedDescription
        }
    }
}

// MARK: - CurrencyConfirmSheet

private struct CurrencyConfirmSheet: View {
    let newSymbol: String
    let newName:   String
    let onConfirm: () -> Void
    let onCancel:  () -> Void

    var body: some View {
        VStack(spacing: 0) {

            VStack(spacing: 4) {
                Text(newSymbol)
                    .scaledFont(size: 52, weight: .black)
                    .foregroundStyle(DS.ink)
                Text(newName)
                    .scaledFont(size: 16, weight: .medium)
                    .foregroundStyle(DS.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, DS.Space.xl)
            .padding(.bottom, DS.Space.m)

            Text("Il simbolo verrà aggiornato ovunque nell'app. Gli importi restano invariati.")
                .scaledFont(size: 13)
                .foregroundStyle(DS.smoke)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DS.Layout.margin)

            Spacer()

            HStack(spacing: DS.Space.m) {
                Button {
                    haptic(.soft)
                    onCancel()
                } label: {
                    Text("Annulla")
                        .scaledFont(size: 16)
                        .foregroundStyle(DS.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: DS.Layout.buttonHeight)
                        .background(DS.fog)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                }
                .buttonStyle(.plain)

                Button {
                    haptic(.medium)
                    onConfirm()
                } label: {
                    Text("Conferma")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(DS.paper)
                        .frame(maxWidth: .infinity)
                        .frame(height: DS.Layout.buttonHeight)
                        .background(DS.ink)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, DS.Layout.margin)
            .padding(.bottom, DS.Space.l)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.paper)
    }
}
