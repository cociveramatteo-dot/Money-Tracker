# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (GitHub Copilot · Fusion) · **2026-11-29 14:20** · ramo `feature-import`
- **Task:** S-71b1 + S-71a1 · correzioni collaudo import e ordine export v2

## Fatto
- **S-71b1:** formatter ISO8601 statici e sincronizzati; CSV con separatore rilevato dalla prima riga, un solo passaggio sul corpo e scansione `unicodeScalars`; dizionari del planner first-wins; ricomposizione trasferimenti v1 interrotta al cambio di giorno. `mergedTransaction` già preservava il `transferGroupId` non vuoto dell'app per v1; aggiunta regressione.
- Aggiunti test indipendenti per profondità JSON massima, esponenti enormi, NaN non-JSON, ID app duplicati e conservazione gruppo v1. Nessun test esistente modificato.
- Benchmark di lettura 190.000 movimenti (file sintetico 28.310.072 byte): **73,31 s prima → 17,68 s dopo**, stesso runner e ambiente.
- **S-71a1:** export iOS ordina i conti per `createdAt` + UUID prima del `sortOrder`; Android ordina per `createdAt, id` sia in `JsonExport` sia nella query Room `accounts()`.
- La fixture canonica `backup-v2-full.json` è rimasta invariata. Nessuna zona protetta modificata.

## Verifiche
- iOS: intero target `MoneyTrackerTests`, senza `-only-testing` (UI test esclusi), **298 passati, 1 skip** su iPhone 18 Pro.
- Android: `cd 03_CODICE/bucktrail-android && ANDROID_HOME="$HOME/Library/Android/sdk" ANDROID_SDK_ROOT="$HOME/Library/Android/sdk" ./gradlew assembleDebug lintDebug testDebugUnitTest` → **BUILD SUCCESSFUL**.
- Test mirati aggiunti: regressioni import **4/4**; test ordine export iOS **1/1**, Android **BUILD SUCCESSFUL**.

## Fuori dal commit (lasciato intenzionalmente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme` (modifica locale preesistente).

## Prossimo
- Collaudo dei commit S-71b1 e S-71a1; poi **S-71c → Antigravity** per `ImportApplier`.
