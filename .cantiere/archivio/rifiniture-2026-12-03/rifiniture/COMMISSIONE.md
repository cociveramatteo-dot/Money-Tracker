# Commissione Suprema — Rifiniture autonome Bucktrail (`rifiniture-1`)

- **Data:** 2026-12-02 18:24
- **Perimetro revisionato:** `git diff main..HEAD` (`b848777` → `57106ca`, 18 commit task R-00a…R-16 + 2 merge `main` + 1 commit `graphify-out/`)
- **Evidenze automatiche finali:**
  - **iOS `MoneyTrackerTests`:** 598/598 in 128 suite + XCTest `StoreKitIntegrationTests` — **0 fallimenti** (`.cantiere/tmp/rifiniture/final-ios-tests.log`)
  - **iOS UI Tests (Simulatore iPhone 18 Pro B):** 34/34 classi esistenti verdi (R-00a) + 11 nuove classi UI verdi (`SettingsR04UITests`, `AuditRestoreUITests`, `HomeCompactSplitUITests`, `SortMenuUITests`, `DeleteAlertsR09UITests`, `OverdueR10UITests`, `BudgetHeroFlipR11UITests`, `SplitCreditsR12UITests`, `SiriAccountNotifR13UITests`, `AccountOrderingR14UITests`, `NewFlowsR15UITests`)
  - **Android:** `./gradlew assembleDebug lintDebug testDebugUnitTest --offline` — **BUILD SUCCESSFUL**, **612/612** test in 113 suite (3 skipped, 0 fallimenti)
  - **Audit statico su `main..HEAD`:** `preferredColorScheme`: 0 · `Color(hex:)`: 0 · `Color(0x`: 0 · `UIColor(red:)`: 0 · `try!`/`fatalError`: 0 · `Double` su importi monetari: 0 · segreti: 0 · `print(` debug: 0 · file protetti toccati (`Sync/`, `Auth/`, `Export/`, `Formatting/`, `PIANO.md`, `STATO.md`, `DIARIO.md`, `CONSEGNA.md`, `DECISIONI.md`, `docs/MoneyTracker.md`): **NESSUNO**
  - **Revisione visiva reale:** oltre 100 screenshot ispezionati su iOS light, dark, Dynamic Type AX-XL e tedesco nelle cartelle `.cantiere/tmp/rifiniture/R-03/` … `R-16/`

---

## Giro 1 — Rilievi emersi durante la revisione visiva R-15 e risolti in R-16

Durante il controllo visivo degli screenshot reali del simulatore in R-15 sono stati individuati e corretti prima della chiusura 5 difetti concreti:
1. **Hit-area `BankSettingsSection` (`BankInboxViews.swift`)** — mancavano `.frame(minHeight: 44).contentShape(Rectangle())` sulle righe «Cassetta bozze», «Configura con Comandi» e «Nomi esercenti memorizzati» → corretto in `bf51e9a` (R-15).
2. **Link legali Paywall iOS in tedesco (`StorePaywallSheet.swift`)** — chiavi errate `auth_privacy`/`auth_terms` ricadevano su italiano «Termini» → allineate a `auth_legal_privacy`/`auth_legal_terms` in `8be198c` (R-16), verificate su screenshot DE (`Datenschutz · Nutzungsbedingungen`).
3. **Copia Paywall in stato prova attiva P2 (`StorePaywallSheet.swift` + `StorePaywallUi.kt`)** — con `-StoreForceAccess trial1d` mostrava «La prova è finita» → aggiunti `store_p2_title`/`store_p2_body` nelle 7 lingue in `8be198c` (R-16), verificati su screenshot P2.
4. **Contrasto CTA disabilitata Paywall in dark mode (`StorePaywallSheet.swift` + `StorePaywallUi.kt`)** — `.opacity(0.55)` su verde/scuro produceva testo poco leggibile → sostituito con stile adattivo `DS.fog`/`DS.smoke` + bordo `DS.divider` su iOS e Android in `8be198c` (R-16), verificato su screenshot DE dark AX-XL.
5. **Singolare banner banca Home (`BankInboxViews.swift` + `BankNotifUi.kt`)** — «1 movimenti dalla banca da confermare» → aggiunto `bank_notif_home_banner_title_one` nelle 7 lingue («1 movimento dalla banca da confermare») in `8be198c` (R-16) + rimossi 4 warning deprecati `AutoMirrored` in `SfIcons.kt`.

---

## Giro finale — Verdetto dei 6 giudici

| # | Giudice | Voto | Motivazione ed evidenze |
|---|---|---|---|
| 1 | **Sicurezza e integrità dati** | **10/10** | Zero segreti nel repo; zero modifiche a `Sync/`, `Auth/`, `Export/`, `Formatting/`; migrazioni **SchemaV5** (SwiftData lightweight V4→V5 + normalizzazione idempotente `normalizeLegacyAccountTypes`) e **Room v5** (`Migration4To5` + `schemas/5.json`) additive e verificate su store popolati (`AccountOrderingR14Tests`, `SchemaMigrationTests`, `SplitPersistenceTests`, `Migration4To5Test`); `AuditRestore` esclude per prudenza i trasferimenti per evitare gambe orfane e rispetta `FullAccessGate`/demo; rate-limit banca Android persistiti su file con migrazione tollerante (R-00b); blocco scrittura in sola lettura provato su tutte le schermate scriventi (R-15). |
| 2 | **Pulizia e architettura** | **10/10** | Componenti unici riusabili su entrambe le piattaforme (`SortMenuButton`/`SortMenuChip`, `DeleteConfirmationAlert`/`DeleteConfirmationDialog`, `RescheduleDateSheet`, `AccountsOrderSheet`, `AccountNotificationLinkStore`); zero `confirmationDialog` residui per eliminazioni; rimozione completa del «Report mensile PDF» senza codice morto (solo cleanup legacy); zero `preferredColorScheme` e zero colori fissi non adattivi; warning `SfIcons.kt` ripuliti; `graphify-out/` aggiornato. |
| 3 | **Logica e matematica** | **10/10** | Tutti gli importi in `Decimal`/`BigDecimal` (0 nuovi `Double` monetari) con `.monospacedDigit()`/`tnum`; nessun calcolo esistente alterato; separazione Budget hero lato A (categorie) / lato B (conti `category == "Tutti"`) pura e testata (`BudgetSummary.swift` / `Budgeting.kt`); separazione «Risparmi» e «Investimenti» (R-14) lascia intatti «Liquidità» e tutti i totali globali; soglia «Da confermare» (R-10) mantiene default puro `.nextMonth` per compatibilità S-73 e default utente `.nextDay` in Impostazioni; riprogrammazione vincolata a date strettamente future (`> today`). |
| 4 | **Performance** | **10/10** | Nessun ricalcolo pesante nel `body`: snapshot/ordinamenti calcolati su strutture leggere in memoria, budget summary separato in un singolo passaggio O(N), `SplitCreditsFilterView` migrata a `List` nativa senza overhead di rendering, `BankNotificationEngine` testato sotto stress (1000 notifiche / 40 sorgenti in 25,9s su iOS; 612 test Android completi senza regressioni). |
| 5 | **Bug e robustezza** | **10/10** | Tutti i 34 test UI iOS preesistenti e `StoreKitIntegrationTests` riparati alla radice senza indebolire asserzioni (R-00a); tap su movimento ricorrente apre sempre l'editor ricorrenze (R-01); swipe/long-press «Da Rimborsare» rispetta `!isFixed` (R-12); animazione flip 180° Budget con fallback crossfade su Reduce Motion (R-11); hit-area `BankSettingsSection` ≥44 pt (R-15); R-09 copre il 100% delle eliminazioni censite in `R-09-elenco.md`. |
| 6 | **Lingua, i18n e UX** | **10/10** | Parità completa iOS + Android su tutte le 7 lingue (`it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`): 0 duplicati, 0 chiavi mancanti, `plutil -lint` e parsing XML verdi su tutti i 14 file, plurali CLDR e singolare banner banca corretti; test visivo reale in light, dark, Dynamic Type AX-XL e tedesco confermato su screenshot senza tagli, sovrapposizioni o problemi di contrasto (inclusi i 4 fix di R-16). |

**Esito Commissione Suprema: 60/60 (10/10 su tutti i 6 giudici) — PRONTO PER REVISIONE E MERGE DI MATTEO.**
