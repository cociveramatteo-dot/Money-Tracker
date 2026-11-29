# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 13:57** · ramo `feature-import`
- **Task:** S-71b · iOS `ImportReader` + `ImportPlanner` puri + vettori

## Fatto
1. **`MoneyTracker/Export/Import/ImportTypes.swift`** — tipi valore `nonisolated Sendable` puri (nessun SwiftData/SwiftUI): limiti OWASP §5/§9 (50 MB, 200.000 righe, max 1e9, date 1970–2100, troncamento 200/2000), `ImportFormat`, `ImportReadError`, `ImportPlanError`, `ImportWarning`, `ImportInvalidRow`, istantanee, `ImportFile`, `ImportAppSnapshot`, `ImportOptions`, `ImportPlan`.
2. **`MoneyTracker/Export/Import/ExactJSONParser.swift`** — parser RFC 8259 puro con limite profondità (`64`) che conserva il lessema numerico grezzo come `String`: nessuna conversione via `JSONDecoder`/`Double` (§4, nota collaudo S-71a).
3. **`MoneyTracker/Export/Import/ImportReader.swift`** — lettore puro (`read` + `readAsync` in `Task.detached`):
   - riconoscimento automatico `backupV2`, `legacyV1`, `csv` Bucktrail nelle 7 lingue (`it/en/de/es/fr/ja/zh-Hans`), separatori `,` `;` `\t`, decimali `.`/`,`, rimozione apostrofo SEC-05 (F4);
   - importi convertiti direttamente via `Decimal(string:locale:en_US_POSIX)` da numero o stringa (mai `Double`);
   - tolleranza campi opzionali assenti/null da `dropNull()` Android (es. `RecurringRuleRecord.notes`, `categoryIcon`, `endDate`, `materializedThrough`, `accountId`);
   - validazione riga per riga (nessun blocco totale), dedup ID duplicati nel file (caso 13), rifiuto `formatVersion > 2` (caso 9), avvisi chiavi future e allegati (casi 29–30).
4. **`MoneyTracker/Export/Import/ImportPlanner.swift`** — pianificatore puro (`plan` + `applying` per invarianti in memoria):
   - I2 (CSV solo `Aggiungi`), I3 (identità per `id`), I4 (doppioni per contenuto 5 campi con interruttore), I5 (conflitti `keepApp`/`useFile`, caso 16 conto archiviato), I6 (`Sostituisci` allineato per `id`, categorie predefinite mai eliminate §5.5), I12 (regole + occorrenze materializzate, caso 18), I13 (ricomposizione trasferimenti v1 entro 5 s + declassamento gambe orfane v1/v2 caso 19), casi 14–15 (nomi conto ambigui, conto nullo/fallback `"Importato"`), caso 31 (budget doppione).
5. **25 nuove fixture** (totale 26 con `backup-v2-full.json` invariata) in `MoneyTrackerTests/Fixtures/import/`: v2 completo round-trip, precisione decimale 18 cifre, `dropNull()` Android su `RecurringRuleRecord`, `formatVersion: 3`, chiavi future + allegati, ID duplicati nel file, righe non valide, conflitti/doppioni/budget doppione, ricorrenze con occorrenze, trasferimento orfano v2, v1 iOS e Android reali, trasferimenti v1 da ricomporre, conti ambigui/nulli, CSV nelle 7 lingue, CSV Excel `;`+`,`, file rotti/vuoto/non riconosciuto.
6. **Nuove suite di test:** `MoneyTrackerTests/ImportReaderTests.swift` e `MoneyTrackerTests/ImportPlannerTests.swift` (inclusi andata/ritorno con `BackupExport`, precisione 18 cifre, `dropNull` Android, invarianza saldi e Annulla di Sostituisci).

## Verifiche
- iOS: intero target `MoneyTrackerTests` eseguito senza `-only-testing` (`-skip-testing:MoneyTrackerUITests`) su iPhone 18 Pro → **293 test in 64 suite passati** (`TEST SUCCEEDED`, 1 XCTest `TwoDeviceLiveSyncTests` skipped, 0 warning nuovi).
- Android: `./gradlew assembleDebug lintDebug testDebugUnitTest` in `03_CODICE/bucktrail-android` → **`BUILD SUCCESSFUL`**.
- Zone protette (`Models/`, `Persistence/`, `Sync/`, `Auth/`, `Domain/`) e test esistenti: **non toccati**.

## Fuori dal commit (lasciato intenzionalmente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme` (modifica locale preesistente).

## Prossimo
- **S-71c → Antigravity:** iOS `ImportApplier` (`@ModelActor`, salvataggio atomico, pausa sync, backup automatico, diario, Annulla) su ramo `feature-import`. Prima (o in parallelo) collaudo del diff di S-71b se richiesto.
