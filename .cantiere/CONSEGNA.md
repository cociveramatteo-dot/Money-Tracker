# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 14:36** · ramo `feature-split`
- **Task:** S-80a1 (correzioni collaudo `SplitMath`) + S-80b (modelli `Split`/`SplitPayment` + `SchemaV4`)

## Fatto

### 1. S-80a1 (`01c0452`, pushato su `origin/feature-split`)
1. **`usedMoneyTransactionIds` condiviso tra split** (`MoneyTracker/Splits/SplitMath.swift`, `MoneyTracker/Splits/SplitIndex.swift`): un singolo `Set<UUID>` creato in `SplitIndex.build` e passato `inout` a `SplitMath.evaluate` nell'ordine stabile `(createdAt, id)` degli split, impedendo il doppio conteggio di un movimento di entrata collegato a due split diversi. Aggiunto vettore **V29** in `MoneyTrackerTests/Fixtures/split-vectors.json`.
2. **Test I2 non tautologico** (`MoneyTrackerTests/SplitMathTests.swift`): `assertInvariantsI2I3I4` verifica ora indipendentemente che `q` e tutte le quote partecipanti siano multipli di `u`, `q·N ≤ A < (q+u)·N`, `0 ≤ M − q < N·u` con `includeMe`, e quote non crescenti in `{q, q+u}` con scarto `≤ u` (e `M == 0` o `0 < M < u` se sotto-unità) con `!includeMe`.
3. **Resto sotto l'unità con `!includeMe`** (`MoneyTracker/Splits/SplitMath.swift`, `split-vectors.json`): documentata la scelta (la frazione `< u` resta su `M = A − Σ owed_p`) con commento esplicito e vettore **V30** (`10.015` EUR in 2 senza utente → `5.01`, `5.00`, `M = 0.005`).
4. **Limite 50/51 partecipanti + nota `maxParticipantNameLength`** (`SplitSnapshots.swift`, `SplitMathTests.swift`): aggiunto commento su `maxParticipantNameLength` (applicato dal form UI) e test `accepts50ParticipantsAndRejects51()` (50 accettate, 51 rifiutate da codec ed `evaluate`).
- **Verifica S-80a1:** intero target `MoneyTrackerTests` su iPhone 18 Pro → **273 test in 62 suite passati** (`TEST SUCCEEDED`, 0 warning compilatore).

### 2. S-80b (commit successivo su `feature-split`, pushato su `origin/feature-split`)
1. **`MoneyTracker/Models/Split.swift`**: `SplitParticipant` (`Codable, Hashable, Identifiable, Sendable`) e `@Model final class Split` con tutti i campi §3.1 (incluso `createdAt` per lo spareggio, nessuna `@Relationship`). `participantsJSON` viene scritto esclusivamente tramite `SplitParticipantCodec.encode` (da `init(..., participants:)` e `setParticipants(_:)`).
2. **`MoneyTracker/Models/SplitPayment.swift`**: `@Model final class SplitPayment` con tutti i campi §3.1, `amount: Decimal` e `createdAt: Date`, nessuna `@Relationship`.
3. **`MoneyTracker/Models/SplitSnapshotAdapter.swift`**: adattatore modello→istantanea che mappa `Transaction` passando `type` esatto (`"Uscita"`/`"Entrata"`), `isDone`, `isTransfer`, `templateId`, `recurringFrequency` e `accountId`, oltre a `Split` e `SplitPayment` (inclusi `createdAt` e `amount: Decimal`) e `buildIndex(...)`.
4. **`MoneyTracker/Persistence/SchemaMigration.swift`**: aggiunti solo `SchemaV4` (`Schema.Version(4, 0, 0)`, modelli V3 + `Split` + `SplitPayment`) e lo stadio lightweight `migrateV3toV4`. **V1, V2 e V3 NON sono stati modificati** (non richiesto da SwiftData).
5. **Registrazione schema**: aggiornati a `SchemaV4.self` `MoneyTracker/MoneyTrackerApp.swift` (`realContainer`, `demoContainer` e `SharedStore.migrateLegacyStoreIfNeeded`) e `MoneyTracker/Views/E2E/E2EUITestHarness.swift`.
6. **`MoneyTracker/Sync/SyncService.swift` (`clearLocalStore`)**: elimina `Split` e `SplitPayment` sia nel batch delete sia nel fallback per istanza e ne verifica l'azzeramento (con controllo sulla presenza delle entità nello schema del container così i test esistenti su `SchemaV3` continuano a passare senza toccarli).
7. **`MoneyTrackerTests/SplitPersistenceTests.swift`**: 5 nuovi test:
   - migrazione lightweight V3→V4 su disco (conteggi, relazioni e tutti gli importi `Decimal` identici prima e dopo; 0 split post-migrazione; inserimento e riapertura V4);
   - migrazione completa V1→V2→V3→V4 su disco;
   - persistenza su disco di `Split`/`SplitPayment` con `Decimal` esatti, `createdAt` e `participantsJSON` uguale a `SplitParticipantCodec.encode`;
   - verifica completa di `SplitSnapshotAdapter` + `SplitIndex` (tutti i campi, spareggio `createdAt`, ineleggibilità di trasferimenti e ricorrenze);
   - `clearLocalStore` su store V4 (batch con `clearLocalStoreFallbackCount == 0` + percorso con record non salvati).
- **Verifica S-80b:** intero target `MoneyTrackerTests` su iPhone 18 Pro → **278 test in 63 suite passati** (`TEST SUCCEEDED`, 1 skip `TwoDeviceLiveSyncTests`, 0 warning compilatore). Nessun modello/modulo protetto (`Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, `Auth`, `Intents`) né alcun test esistente modificato.

## Aperto / Rilievo importante
- **`MoneyTracker/Intents/AddExpenseIntent.swift:18` (`IntentContainer.shared`):** NON modificato per rispettare il vincolo «non toccare Intents». Tuttavia nel log dei test è emerso che quando l'app host migra lo store App Group condiviso (`default.store`) a `SchemaV4`, `IntentContainer.shared` (ancora fermo a `SchemaV3.self`) fallisce l'apertura con `NSCocoaErrorDomain Code=134506 "A store file cannot be migrated backwards with staged migration."`. **Serve autorizzazione di Matteo / capocantiere** per aggiornare quella singola riga `SchemaV3.self` → `SchemaV4.self` (come già fatto in S-13b per V2→V3) prima del merge su `main`.

## Prossimo
- Collaudo indipendente del diff di **S-80a1** (`01c0452`) e **S-80b** + autorizzazione per il fix di 1 riga in `Intents/AddExpenseIntent.swift:18`; poi **S-80c** (Android logica + Room + copia identica dei 30 vettori JSON) → Antigravity.
