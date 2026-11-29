# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (GitHub Copilot · Fusion) · **2026-11-29 14:15** · ramo `feature-import`
- **Task:** S-71b1 · correzioni collaudo import iOS

## Fatto
- `ImportReader`: formatter ISO8601 statici protetti da lock; CSV rileva il separatore dalla prima riga, analizza il corpo una volta e scansiona `unicodeScalars` senza materializzare `Array(text)`.
- `ImportPlanner`: tutti i `Dictionary(uniqueKeysWithValues:)` sostituiti con dizionari first-wins; ricomposizione trasferimenti v1 si ferma al cambio di giorno. `mergedTransaction` conserva già il gruppo trasferimento non vuoto dell'app per v1; aggiunto test di regressione.
- Aggiunti test indipendenti per profondità JSON al limite, esponenti enormi, NaN non-JSON, ID app duplicati e conservazione `transferGroupId` in Replace v1. Nessun test esistente modificato.
- Benchmark di lettura 190.000 movimenti, file sintetico di 28.310.072 byte: **73,31 s prima → 17,68 s dopo** (stesso runner e ambiente).

## Verifiche
- iOS: `ImportColloadoRegressionTests` **4/4 passati** su iPhone 18 Pro.
- La suite completa `MoneyTrackerTests` senza `-only-testing` e `./gradlew assembleDebug lintDebug testDebugUnitTest` sono richiesti a fine dei due task e restano da eseguire.
- Zone protette non toccate; fixture `backup-v2-full.json` invariata.

## Fuori dal commit
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme` (modifica locale preesistente).

## Prossimo
- **S-71a1 → Copilot:** ordinare gli account per `createdAt` prima di calcolare `sortOrder` nell'export v2 iOS e Android, mantenendo invariata la fixture.
