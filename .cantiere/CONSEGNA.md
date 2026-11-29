# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 15:33** · ramo `feature-import`
- **Task:** S-71c1 · Rifiniture `ImportApplier` (chiuso su richiesta di Matteo prima del completamento della run `MoneyTrackerTests`, modifiche lasciate in working copy non committate)

## Fatto (in working copy, non committato)
1. **`MoneyTracker/MoneyTrackerApp.swift` (punto 1):**
   - Introdotto `@MainActor final class AppSyncLifecycleCoordinator` (`shared` + `init()` isolabile per test) che coordina gli ingressi in chiaro (`syncOnForeground`/`syncOnLogin` + `RecurringMaterializer().materializeDue`, push in background, `schedulePush` su `ModelContext.didSave`, ritorno rete).
   - Se `SyncService.shared.isMigrating` è attivo, salta sia la sync in chiaro sia il ricalcolo ricorrenze e li mette in coda differita; traccia anche `activeLifecycleSyncCount` così il pull in chiaro (che non imposta `.syncing`) è visibile a `LiveImportSyncCoordinator.isSyncInProgress` (caso 24).
   - Al rilascio (`resumeSync()` e `.onChange(of: syncService.isMigrating)` `true -> false`) rilancia automaticamente quanto differito. Nessuna modifica in `Sync/`.
2. **`MoneyTracker/Export/Import/ImportApplier.swift` (punti 1, 2, 3, 4, 5):**
   - **Punto 1:** `LiveImportSyncCoordinator` integra `AppSyncLifecycleCoordinator` (`isSyncInProgress` include `isLifecycleSyncInProgress`), azzera `syncService.lastContext` durante `pauseSync()` (impedendo a `NWPathMonitor` di lanciare `pushResilient` al ritorno rete senza toccare `Sync/`), ripristina `lastContext` in `resumeSync()`, rileva eventuale ritorno rete durante la pausa e richiama `replayDeferredIfNeeded`. Persiste `accountDeletions`/`dirtyTransactionIds`/`hasPendingChanges` (`recordPostApplySyncState`) prima di `resumeSync()`. Nuovi metodi sul protocollo `ImportSyncCoordinating` con implementazione di default in `extension` per non toccare `ImportApplierTests.swift`.
   - **Punto 2:** `prepareDirtyTransactionsBeforeApply` unisce gli UUID delle transazioni pianificate in `syncService.dirtyTransactionIds` **prima** di `storeActor.applyPlan` (in `apply` e in `undoLastImport` `.replace`) e prima di `storeActor.undoAddJournal` (in `undoLastImport` `.add`).
   - **Punto 3:** codifica e scrittura del backup automatico (`writeAutomaticBackupOffMainActor`) e `ImportPlanner.plan` dell'Annulla `.replace` spostati in `Task.detached(priority: .userInitiated)`.
   - **Punto 4:** `AccountBalanceCache.shared.invalidateAll()` chiamato anche sul `@MainActor` subito dopo l'`await` di `applyPlan` e `undoAddJournal` (mantenendo anche le chiamate dentro `ImportStoreActor`).
   - **Punto 5:** in `undoLastImport` per `.replace`, esegue un backup automatico dello stato corrente (`currentSnapshot`) off-main-actor **prima** di `storeActor.applyPlan`, con cleanup automatico su rollback e `pruneBackups` su commit; esposto `backupFileName: String?` su `ImportUndoResult`.
3. **`MoneyTrackerTests/ImportApplierRefinementTests.swift` (nuovo file, test esistenti intatti):**
   - 6 test dedicati ai 5 punti S-71c1 (`syncOnForegroundAndRecurrencesSkippedDuringImportAndReplayedAfterResume`, `plainPullInProgressBlocksImportUntilFinishedCase24`, `networkReturnDuringPausedImportIsDeferredAndReplayedOnResume`, `dirtyTransactionIdsMergedBeforeApplyPlan`, `balanceCacheInvalidatedOnMainActorAfterApplyAndUndo`, `undoReplaceWritesAutomaticSafetyBackupPreservingPostImportData`), scritti senza `DispatchQueue.main.sync` né semafori bloccanti.
4. **Android:** `cd 03_CODICE/bucktrail-android && ./gradlew assembleDebug lintDebug testDebugUnitTest` già eseguito → **BUILD SUCCESSFUL**.
5. **Zone protette:** nessuna modifica in `Models/`, `Persistence/`, `Sync/`, `Auth/`, `Domain/`, `Intents/` né ai file di test esistenti.

## Non fatto (da completare dal prossimo agente)
- Completare la run dell'intero target `MoneyTrackerTests` senza `-only-testing` su `iPhone 18 Pro B` (`-destination 'platform=iOS Simulator,id=0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654' -skip-testing:MoneyTrackerUITests`) e verificare che tutti i test (inclusi i 6 nuovi di `ImportApplierRefinementTests`) passino verdi. (Il file compila senza errori/warning; l'ultima run è stata interrotta su richiesta di Matteo prima del termine.)
- Se la run rivela eventuali dettagli da rifinire nei nuovi test (es. `syncOnForegroundAndRecurrencesSkippedDuringImportAndReplayedAfterResume` usa un `Task` lanciato in `onAfterPause` — verificare che esegua prima di `resumeSync()`), sistemarli e rilanciare l'intero `MoneyTrackerTests`.
- Ri-verificare Android (`./gradlew assembleDebug lintDebug testDebugUnitTest` in `03_CODICE/bucktrail-android`).
- Segnare `[~]` su `S-71c1` in `.cantiere/PIANO.md`, aggiornare `.cantiere/CONSEGNA.md`, `.cantiere/DIARIO.md` e `.cantiere/STATO.md`.
- Fare un solo commit `[impresa] … (S-71c1)` con `MoneyTracker/MoneyTrackerApp.swift`, `MoneyTracker/Export/Import/ImportApplier.swift`, `MoneyTrackerTests/ImportApplierRefinementTests.swift` e `.cantiere/` (lasciando fuori `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`) + `git push` su `feature-import`.

## Fuori dal commit (modifica locale preesistente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`
