# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (GitHub Copilot · Fusion) · **2026-11-29 13:04** · ramo `feature-import`
- **Task:** S-71a · export JSON v2 completo su iOS e Android

## Fatto
1. iOS: estratto `GDPRExport` in `MoneyTracker/Export/BackupExport.swift`; `SettingsView` esporta categorie, regole ricorrenti, valuta e tutti i campi v2, mantenendo i campi precedenti.
2. Android: `JsonExport.buildV2` aggiunge i campi v2 e `AppViewModel` usa l'export completo; il metodo storico resta compatibile con i test esistenti.
3. Fixture canonica `MoneyTrackerTests/Fixtures/import/backup-v2-full.json` e copia Android identica; test di round-trip v2 su entrambe le piattaforme.
4. Aggiornato il grafo del codice. `graph.html` non rigenerato perché il grafo supera il limite di 5.000 nodi.

## Verifiche
- iOS: intero target `MoneyTrackerTests` verde (`TEST SUCCEEDED`, nessun `-only-testing`).
- Android: `./gradlew assembleDebug lintDebug testDebugUnitTest` verde (371 test; JDK 17 e `ANDROID_HOME` configurati).
- `git diff --check` e confronto delle due fixture: verdi.

## Fuori dal commit
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`: modifica preesistente, non inclusa.

## Prossimo
- **S-71b → Antigravity:** `ImportReader` e `ImportPlanner` puri iOS + vettori, seguendo `.cantiere/progetto-s71-import.md` §3 (I2–I5, I11–I13), §5, §8 e §11.1. Dopo questo push, lavorare sul ramo `feature-import`; non modificare test esistenti né le zone vietate.
