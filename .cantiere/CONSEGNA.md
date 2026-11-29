# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 15:19** · ramo `feature-split`
- **Task:** S-80g · iOS consumatori (statistiche, budget, totali, previsione)

## Fatto
1. **Cache a impronta e punto unico `SplitIndex` (`MoneyTracker/Models/SplitSnapshotAdapter.swift`, `MoneyTracker/Views/SplitConsumers.swift`)**:
   - `SplitIndexCache` (caso 52): impronta su valuta, split, incassi e soli movimenti effettivamente referenziati; fast path O(1) con zero split (`SplitIndex.empty`, `buildCount == 0`); nessuna scansione o ricostruzione sui render non legati ai dati.
   - `SplitPreferences` (`splits.includeInForecast`, default `true` anche quando assente da `UserDefaults`, §6.8) ed estensioni di comodità su `SplitIndex` (`statsAmount(of:)`, `isSplitExpense(_:)`, `isReimbursement(_:)` per `Transaction`, lasciando `MoneyTracker/Splits/` puro senza SwiftData).
   - `SplitConsumers`: calcoli puri in `Decimal` condivisi fra viste e test (`monthStatistics`, `monthlyTrendDecimals`, `prevMonthSpent`, `budgetSpent`, `monthlyFixedTotals`, `habits`, `forecastWithCredits`).
2. **Tutti i consumatori della tabella §8 (da Statistiche a E se)**:
   - **Statistiche** (`Views/StatisticsView.swift`): totali mese, categorie (omette eventuali categorie a 0 € generate da split `!includeMe` aperti), trend 6M/12M e mese precedente tramite `SplitIndex.statsAmount`.
   - **Budget e notifiche** (`Views/PianificaView.swift`, `Views/BudgetView.swift` `BudgetHistorySheet`, `Domain/NotificationManager.swift`): `spent` via `SplitIndex.statsAmount`; `SystemNotificationManager.checkBudgets` delega a `budgetAlerts(context:forMonth:)` caricando gli incassi e i movimenti collegati anche di mesi diversi quando esistono split (A3 / D3), con fast path `.empty` quando non ci sono split.
   - **Totali Movimenti** (`Views/MovementSectionTotals.swift`, `Views/MovementListLayout.swift`, `Views/TransactionsView.swift`): `MovementSectionTotals.compute(..., splitIndex:)` (default `.empty`, firme esistenti intatte) e totali delle intestazioni giornaliere via `signedStatsAmount(using:)` (coerenti al centesimo con mockup 04: `−23,34 €` e `−100,00 €`).
   - **Fisse del mese** (`Views/DashboardView.swift`): spese ed entrate fisse del mese tramite `SplitIndex.statsAmount` (Q1).
   - **Abitudini** (`Views/HabitsView.swift`, `Views/RecurringSeriesDetailView.swift`): usa `SplitConsumers.habits(from:splitIndex:)` senza toccare `Domain/RecurringSeriesDetector.swift` (rimborsi senza eccedenza esclusi dal rilevamento; totali/media/ultimo calcolati su `statsAmount`).
   - **Previsione Home / Conti / E se + Impostazione** (§4.6, §6.3, §6.8):
     - `HomeHeroCard.swift` + `DashboardView.swift`: saldo atteso = `trail.expectedBalance + appliedCredits` con pillola tratteggiata ambra `person.2.fill` + `+%@ da recuperare` coerente con i mockup approvati `05/06 Home` (rispetta `hideBalance` e Dynamic Type AX-XL); `BalanceTrail`, saldo attuale e carte conto invariati.
     - `AccountsView.swift`: intestazione «A conti fatti» = `Σ conti + appliedCredits` con sottoriga `di cui %@ da recuperare`; `MonthlyPlannedBalance` e «→» dei singoli conti invariati (A8).
     - `WhatIfScenario.swift` + `WhatIfView.swift`: la baseline `"all"` include `appliedCredits` (con nota `di cui %@ da recuperare` quando > 0), mentre i singoli conti non includono crediti (A8).
     - `SettingsView.swift`: sezione «Crediti da recuperare» con toggle «Includi nelle previsioni» legato a `splits.includeInForecast` (default `true`).
3. **Localizzazione e test**:
   - Aggiunte le 5 nuove chiavi in tutti i 7 `Localizable.strings` (`it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`), tutte valide con `plutil -lint`.
   - Nuovo `MoneyTrackerTests/SplitConsumersTests.swift`: golden test I5 sul dataset completo di `DemoDataSeeder` (zero split = numeri identici in ogni consumatore), test I6 (setting ON/OFF, conto escluso A8, pianificato mese futuro caso 25, saldo/curva/«→» intatti, `SplitPreferences`), un test per ogni consumatore (Statistiche + D3, Budget + `NotificationManager.budgetAlerts` cross-mese, Totali Movimenti + riscontro mockup 04, Fisse del mese, Abitudini), test cache a impronta caso 52, verifica 7 lingue.

## Verifiche
- `xcodebuild test -project MoneyTracker.xcodeproj -scheme MoneyTracker -destination 'platform=iOS Simulator,id=37445D1E-DEF7-4A32-9A39-EA9EACCA3E48' -skip-testing:MoneyTrackerUITests` (intero target `MoneyTrackerTests`, senza `-only-testing`): **`** TEST SUCCEEDED **`**, **287 test in 64 suite** (1 XCTest `TwoDeviceLiveSyncTests` skipped), 0 errori, 0 nuovi warning.
- `plutil -lint MoneyTracker/*.lproj/Localizable.strings` → OK su tutte le 7 lingue.
- `git diff --check` pulito; nessun file protetto (`Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, `Auth`, `Intents`, `Sync`, `MonthlyPlannedBalance`, `Export`) né test esistente modificato; nessun `preferredColorScheme`.

## Aperto / Prossimo
- Collaudo indipendente di **S-80g** (poi **S-80c1** o **S-80h** Android consumatori).
