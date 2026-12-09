# Avanzamento S-93a — Banca: archiviare il generico, tenere solo Wallet + ultime 4 cifre (iOS + Android)

Ultimo aggiornamento: 2026-12-09 (completato e verificato)
Ramo: `redesign-sentiero` (nessun push, mai `main`)

## Checklist completamento
- [x] **1. Archiviazione generico**: `BankFeatureFlags` iOS (`MoneyTracker/BankNotifications/BankFeatureFlags.swift`) e Android (`03_CODICE/bucktrail-android/.../banknotif/BankFeatureFlags.kt`) con `genericNotificationsEnabled = false` e `memoryPanelEnabled = false`. Motore e test archiviati conservati (`allowGenericSources = true` sui test del generico). `RegisterFromNotificationIntent` nascosto e disattivato. `BankNotificationListener` Android accetta solo Google Wallet (`com.google.android.apps.walletnfcrel`).
- [x] **2. Conti → Modifica conto (iOS + Android)**: rimosso «Collega il conto tramite notifiche», sostituito con interruttore «Pagamenti con il telefono (Wallet)» + riga «Gestisci associazioni» (lista ultime 4 cifre modificabili ed eliminabili + «Aggiungi cifre»). Implementate tutte le regole (a) accensione su aggiunta cifre, (b) accensione + salvataggio su associazione bozza Wallet con carta sconosciuta, (c) spegnimento disattiva matching, (d) riaccensione azzera le cifre del conto, validazione 4 cifre numeriche, gestione conflitti duplicati tra conti, migrazione idempotente delle associazioni 4 cifre esistenti senza perdita di dati.
- [x] **3. Impostazioni → Automazioni → Pagamenti con il telefono (iOS + Android)**: mantenuti ricezione bozze, Configura Wallet, Cassetta bozze, Conti collegati (riusando componente 4 cifre), Nomi esercenti memorizzati. Guida riscritta solo per Wallet (iOS: Comandi → Automazione → Transazione/Wallet → Registra pagamento Wallet; Android: accesso notifiche + Google Wallet) nelle 7 lingue.
- [x] **4. Memoria UI**: rimossa riga e accesso «Cosa ha imparato Bucktrail» da Impostazioni → Automazioni su iOS e Android (`memoryPanelEnabled = false`). Memoria interna attiva.
- [x] **5. Pulizia a tappeto**: banner Home Wallet, simulatore Wallet (niente UniCredit), editor bozza solo Wallet (niente giroconti bancari/catalogo banche), verifica grep su tutte le UI iOS e Android (nessun ingresso/testo visibile del generico o di «Cosa ha imparato Bucktrail»).
- [x] **6. Audit memoria + estensioni sicure**: scritto `.cantiere/tmp/audit-memoria.md`; colmate lacune sicure su iOS e Android (`recordManualMovement` in tempo reale, categoria auto-applicata, suggerimento conto «Ultimo usato», chip cliccabile importo ricorrente «Solitamente …»).
- [x] **7. Prove iOS + Android**:
  - iOS unitari completi: **719/719 test verdi** (151 suite, inclusi `WalletOnlyModeAndMemoryTests` e `BankNotifLocalizationTests` nelle 7 lingue).
  - iOS UI: **10/10 verdi** (`WalletAssociationsUITests` chiaro+scuro, `SiriAccountNotifR13UITests` IT+DE dark XL, `AutomationSettingsUITests` IT+DE dark AX-XL, `NewFlowsR15UITests`) + **3 classi UI archiviate skippate con `XCTSkip` motivato** (`BankAccountCatalogUITests`, `BankNotificationConnectionUITests`, `MemorySettingsUITests`).
  - iOS screenshot chiaro/scuro: 12 PNG ispezionati in `.cantiere/tmp/s93a-catture/` (01–06 light+dark), coerenti con Sentiero (`.cantiere/tmp/s91-catture/` 78, 79, 92, 93, 96), nessun testo tagliato.
  - Android: `assembleDebug`, `lintDebug` (0 errori), **710/710 unitari** (3 saltati, inclusi `WalletOnlyModeAndMemoryTest` e `BankNotifStringsTest` nelle 7 lingue).
  - Android Compose UI su emulatore `Bucktrail_API_36` (spento al termine): **4/4 verdi** (`WalletAssociationsUiTest` ×3, `ShortcutSetupUiTest` ×1) + `BankNotificationConnectionUiTest` skippato con `@Ignore` motivato.
- [x] **8. Documentazione & chiusura**: aggiornati `.cantiere/progetto-s83-notifiche-banca.md`, `.cantiere/PIANO.md`, `.cantiere/DECISIONI.md`, `docs/MoneyTracker.md`, rigenerato `docs/MoneyTracker.pdf`, `graphify update .`, commit selettivi su `redesign-sentiero` e cartellino finale in `.cantiere/tmp/FINITO`.


---

# Avanzamento S-93b — Pulsante «Pulisci cache» in Impostazioni (iOS + Android)

Ultimo aggiornamento: 2026-12-09 (completato e verificato)
Ramo: `redesign-sentiero` (nessun push, mai `main`)

## Checklist completamento
- [x] **1. Audit storage & motore `AppCacheCleaner` (iOS + Android)**:
  - iOS (`MoneyTracker/Domain/AppCacheCleaner.swift`): calcola e pulisce fuori dal main thread `URLCache.shared`, `Library/Caches/` (escluse cartelle di sistema iOS e file SQLite gestiti da `URLCache`), `tmp/`, `Documents/Inbox/` e cache in memoria `AccountBalanceCache`; blocca symlink esterni e file utente protetti.
  - Android (`03_CODICE/bucktrail-android/.../data/AppCacheCleaner.kt`): calcola e pulisce su `Dispatchers.IO` `cacheDir` (incluso `cacheDir/exports/`) ed `externalCacheDir` con `CacheSizeFormatter` puro JVM in base 1000, protezione symlink e blocklist nomi utente. Mai toccati Room, DataStore/SharedPreferences, `filesDir`, `noBackupFilesDir` (cassetta bozze, memoria SQLite, backup import/E2E), AndroidKeyStore né `codeCacheDir`.
- [x] **2. UI Impostazioni tra «Info» e «Account» (iOS + Android)**:
  - iOS (`CacheSettingsSection.swift`, `SettingsView.swift`) e Android (`SettingsSheets.kt`, `Sheets.kt`): sezione «Cache» identica tra «Info» e «Account», pulsante primario Sentiero adattivo chiaro/scuro (`Libera X,X MB` / `Niente da pulire` disabilitato in `fog`/`smoke`), 2 righe corte di spiegazione in `inkSecondary` (`smoke`), nessun alert di conferma, feedback immediato con aptico + toast capsule non bloccante.
- [x] **3. Localizzazione 7 lingue**: tutte le 7 chiavi (`cache_section_title`, `cache_clean_button_format`, `cache_clean_empty`, `cache_cleaning_progress`, `cache_clean_explanation`, `cache_cleaned_toast_format`, `cache_cleaned_toast_simple`) tradotte in `it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans` su iOS e Android; verificate da test automatici e `CoreLocalizationAuditTests`.
- [x] **4. Prove iOS + Android + controllo visivo**:
  - iOS unitari completi: **725/725 verdi** (152 suite, 1 XCTest live-sync skippato, inclusi `AppCacheCleanerTests` 6/6 con verifica integrità dati utente + export PDF e import backup post-pulizia).
  - iOS UI (`CacheCleanupUITests`): **2/2 verdi** (chiaro, scuro, DE AX-XL, navigazione di tutte le schede e export PDF post-pulizia) + 6 screenshot verificati in `.cantiere/tmp/s93b-catture/`.
  - Android: `assembleDebug`, `lintDebug` (0 errori), **711/714 unitari** (3 saltati, 0 falliti, incluso `AppCacheCleanerTest` 4/4) + `CacheCleanupUiTest` verde in tema chiaro e scuro su `Bucktrail_API_36` (emulatore spento) + 4 screenshot verificati in `.cantiere/tmp/s93b-catture/`.
- [x] **5. Documentazione & grafo**: aggiornati `docs/MoneyTracker.md` (v3.39), `docs/MoneyTracker.pdf`, `.cantiere/DECISIONI.md`, `.cantiere/PIANO.md` e `graphify update .`.
- [x] **Nota per S-91 (tour & Guida):** la nuova sezione «Cache» è stata inclusa nella Mappa Impostazioni 2/2 su iOS in S-91i (da replicare su Android in S-91a).


---

# Avanzamento S-91i — Tour e Guida nell'app iOS

Ultimo aggiornamento: 2026-12-09 (completato e verificato)
Ramo: `redesign-sentiero` (nessun push, mai `main`)

## Checklist completamento
- [x] **1. Modulo `MoneyTracker/Guide/`**: `GuideAnchor.swift` (`GuideAnchorRegistry` live su `.onGeometryChange`), `GuideCatalog.swift` (5 capitoli, 18 tappe, 10 mappe, 12 tip), `GuideTipEngine.swift` (motore deterministico in `UserDefaults` + `GuideGettingStartedProgress`), `GuideStore.swift` (orchestratore demo-safe con ripristino dati reali e seeder scaduta solo demo), `WelcomeView.swift` (4 schermate con anteprime SwiftUI adattive), `SpotlightOverlay.swift` (velo edge-to-edge + anello `#5FD19B` + buco pass-through + bolla smart + scelta capitolo + «Fatto» + 10 mappe a pallini), `GuideHubView.swift` (Guida, Gesti utili, Mappe, Primi passi, Siri/Back Tap, Wallet, E2E, Prova/acquisto dietro flag, Rivedi benvenuto/suggerimenti), `GuideEmptyStateView.swift`, `GuideTipCard.swift`, `GuideGettingStartedCard.swift`.
- [x] **2. Integrazione viste & entry point**: `MoneyTrackerApp.swift`, `ContentView.swift`, `DashboardView.swift`, `HomeHeroCard.swift`, `HomeOpenCreditsCard.swift`, `TransactionsView.swift`, `AddTransactionView.swift`, `SplitEditor.swift`, `WhatIfView.swift`, `PianificaView.swift`, `StatisticsView.swift`, `HabitsView.swift`, `SplitDetailView.swift`, `AccountsView.swift`, `SettingsView.swift`, `AutomationSettingsSection.swift`, `BankSettingsViews.swift`, `SplitCreditsFilterView.swift`, `StorePaywallSheet.swift`.
- [x] **3. Localizzazione 7 lingue**: 295 nuove chiavi in `it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`, `plutil -lint` OK, verificate da `GuideTourAndTipsTests` + `CoreLocalizationAuditTests`.
- [x] **4. Controllo visivo rigoroso su simulatore iPhone 18 Pro B**: 57 screenshot reali in `.cantiere/tmp/s91-ios-finale/` (non committati) controllati uno per uno (chiaro, scuro, DE XL, tutte le 18 tappe, 10 mappe, tip, stati vuoti, Guida, Primi passi); 8 difetti trovati e corretti (velo edge-to-edge su `RootView`, migrazione da `anchorPreference` a `GuideAnchorRegistry`, padding 1.3, card 2.2, box riepilogo 3.1, legenda mappe compatta senza troncamenti né pallini coperti, «Rivedi il benvenuto» dentro sheet Impostazioni); tabella compilata in `.cantiere/tmp/s91-controllo-ios.md` (0 difetti aperti).
- [x] **5. Test**: iOS unitari completi **732/732 verdi** (153 suite, inclusi `GuideTourAndTipsTests` 7/7); `GuideS91UITests` **8/8 verdi**; regressione UI su 8 classi esistenti **17/17 verdi**.
- [x] **6. Documentazione, PDF, grafo & commit**: aggiornati `docs/MoneyTracker.md` (sezione §6 + v3.40), rigenerato `docs/MoneyTracker.pdf`, aggiornati `.cantiere/DECISIONI.md`, `.cantiere/PIANO.md` (S-91 → `[~]`), `.cantiere/MAPPA.md`, `graphify update .`, commit selettivi su `redesign-sentiero`, cartellino finale in `.cantiere/tmp/FINITO`.
