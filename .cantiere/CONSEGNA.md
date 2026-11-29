# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 15:01** · ramo `feature-import`
- **Task:** S-71c · iOS `ImportApplier` (atomico, pausa sync, backup automatico, diario, Annulla 7 giorni)

## Fatto
- Creato `MoneyTracker/Export/Import/ImportStorage.swift`:
  - `ImportBackupStorage` (I7, Q4, §5, §9, caso 27): backup automatico JSON v2 nella sola memoria privata dell'app (`Application Support/import/backups/`), protezione `.completeUntilFirstUserAuthentication`, `isExcludedFromBackup = true`, verifica spazio disco prima della scrittura (caso 27 → `.insufficientDiskSpace`), retention ultimi 3 backup e pulizia > 30 giorni.
  - `ImportJournal` (I8, Q1, caso 25, caso 28): salvato in `Application Support/import/journal.json` solo dopo il commit SwiftData, scadenza 7 giorni, importi serializzati come stringhe decimali POSIX (`ImportDecimalString`, mai `Double`), tracciamento ID creati, versioni precedenti degli aggiornati e snapshot dei movimenti importati per il rilevamento modifiche post-import (caso 25).
- Creato `MoneyTracker/Export/Import/ImportApplier.swift`:
  - `@ModelActor actor ImportStoreActor` (I9, I12): contesto SwiftData dedicato (`autosaveEnabled = false`), **un solo `save()`** per l'intero piano con rollback completo su errore e invalidazione `AccountBalanceCache.shared.invalidateAll()`.
  - Rispetta `materializedThrough` e i timestamp delle `RecurringRule` senza rimaterializzare (I12).
  - In Sostituisci (e in Annulla) **non elimina mai le categorie predefinite** (controllo sia su `isDefault` sia su `Category.defaults`), anche se presenti in `categoriesToDelete`.
  - Sicurezza `.cascade` su `Account`: crea/aggiorna e ricollega movimenti e budget prima delle eliminazioni e scollega eventuali sopravvissuti prima di eliminare un conto.
  - `LiveImportSyncCoordinator` (I10, casi 21–24, §10): usa le API esistenti di `SyncService` senza modificare `Sync/` — blocca modalità demo (caso 22), store volatile, chiusura account, E2E bloccata o in migrazione/ripristino (caso 21); attende sync attiva max 30 s (caso 24); mette in pausa con `isMigrating` e cancella `debounceTask`/`retryTask`, rilascia sempre in `defer`; in offline (caso 23) salva in locale e lascia `hasPendingChanges = true` + `dirtyTransactionIds`; in Sostituisci aggiorna anche `accountDeletions` per propagare le eliminazioni dei conti sul cloud (§7); su no-op (casi 2–3) 0 backup, 0 save, 0 traffico sync.
  - `inspectUndo(now:)` (caso 25) e `undoLastImport(now:)` (I8, Q1, caso 26): per «Aggiungi» elimina creati e ripristina versioni precedenti in 1 solo `save()`; per «Sostituisci» rilegge il backup automatico con `ImportReader` e lo riapplica in modalità `.replace` tramite `ImportPlanner` + `ImportStoreActor`; scade dopo 7 giorni lasciando il backup su disco (30 giorni).
  - Nei log solo conteggi/modalità/byte, mai nomi, email o importi (§9).
- Estesi `MoneyTracker/Export/BackupExport.swift` (`BackupExport(snapshot:exportedAt:)` e `encodeData` `nonisolated` per backup v2 off-main-thread senza toccare l'export esistente), `ImportTypes.swift` (`fallbackAccountName` opzionale su `ImportOptions`, `Codable` su `ImportMode`/`ImportEntityCounts`), `ImportPlanner.swift` (`fallbackAccountId` esposto e `fallbackAccountName` opzionale con default `"Importato"` per non rompere test esistenti).
- Localizzati nelle 7 lingue (`it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`) il conto `"Importato"` (`Importato`, `Imported`, `Importiert`, `Importado`, `Importé`, `インポート済み`, `已导入`) e la categoria `"Altro"` (`plutil -lint` ok su tutti e 7).
- Aggiunta suite `MoneyTrackerTests/ImportApplierTests.swift` (12 test: single `save()`, rollback atomico senza diario, andata/ritorno su dataset demo + precisione `Decimal` `123456789.12`/`0.1`/`1500` + saldi identici, idempotenza no-op, rispetto `materializedThrough`, protezione categorie predefinite anche se in `categoriesToDelete`, sicurezza cascade conti, localizzazione 7 lingue, retention backup 3/30g ed esclusione backup sistema, spazio disco insufficiente caso 27, Annulla Aggiungi + rilevamento movimenti modificati caso 25, Annulla Sostituisci caso 26, scadenza 7 giorni con backup superstite Q1, blocchi demo/E2E/offline casi 21–23, attesa e timeout sync caso 24, integrazione reale `SyncService` + `FakeSyncRemote` §11.3).

## Verifiche
- iOS: intero target `MoneyTrackerTests` senza `-only-testing` su `iPhone 18 Pro B` (`id=0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654`, UI test esclusi) → **313/313 Swift Testing passati (67 suite) + 1 XCTest skipped (`TwoDeviceLiveSyncTests`), 0 fallimenti (`TEST SUCCEEDED`)**.
- Android: `cd 03_CODICE/bucktrail-android && ANDROID_HOME="$HOME/Library/Android/sdk" ANDROID_SDK_ROOT="$HOME/Library/Android/sdk" ./gradlew assembleDebug lintDebug testDebugUnitTest` → **BUILD SUCCESSFUL**.
- `plutil -lint` OK su tutti e 7 i `Localizable.strings`; 0 warning sui file toccati; nessuna zona protetta (`Models/`, `Persistence/`, `Sync/`, `Auth/`, `Domain/`, `Intents/`, `Views/`) né test esistente modificati.

## Fuori dal commit (lasciato intenzionalmente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme` (modifica locale preesistente).

## Prossimo
- Collaudo indipendente di **S-71c** (Claude Code · Sonnet), poi **S-71d → Antigravity** (UI iOS anteprima, esito e Annulla, progetto §6).
