# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Claude Code · Sonnet, operaio) · **2026-11-29 16:18** · ramo `feature-import`
- **Task:** S-71d · iOS UI anteprima, esito, Annulla (progetto §6, §8, §11.2)

## Fatto
1. `MoneyTracker/Export/Import/ImportFlowModel.swift` (nuovo): view model `@Observable`. Lettura file (limite 50 MB prima di leggere, security-scoped) e `ImportReader`/`ImportPlanner` in `Task.detached`; lettura annullabile; ripianifica su cambio modalità/doppioni/conti. `ImportFailure`: messaggio umano + codice tecnico senza dati personali (casi 9–11, 21, 22, 24, 27 e tutti gli `ImportApplyError`). Testi delle conferme di Annulla (Aggiungi: movimenti senza conto + caso 25; Sostituisci: si perde ciò che è dopo + copia automatica) e di Sostituisci.
2. `MoneyTracker/Views/Import/ImportDataSection.swift` (nuovo): sezione «Importazione dati» in Impostazioni sotto l'esportazione: «Importa dati…» (`fileImporter` json/csv), motivo se non disponibile (casi 21/22), banner 8 s «Importati N movimenti · Annulla», riga «Annulla ultima importazione (gg/mm)», alert di conferma.
3. `MoneyTracker/Views/Import/ImportPreviewSheet.swift` (nuovo): foglio di anteprima §6.2 (intestazione file, avvisi, Aggiungi/Sostituisci solo se l'app non è vuota, CSV senza Sostituisci, Entreranno/Saltati/doppioni/non validi, scelta conti e conto per movimenti senza conto, «Verranno eliminati» + Vedi), pulsante «Importa N movimenti», seconda conferma Sostituisci, sovrapposizione «Importazione in corso…» con chiusura bloccata, errori con Dettagli copiabili. Righe in colonna in AX.
4. `MoneyTracker/Views/Import/ImportUITestHarness.swift` (nuovo, solo DEBUG): con `-ImportUITestHarness` archivio in memoria separato + sync finta, file scelti da menu (backup demo, demo ridotto, file rotto).
5. `SettingsView.swift`: solo l'aggiunta della sezione. 71 stringhe in 7 `Localizable.strings` + 3 plurali in 7 `Localizable.stringsdict` (plutil ok).
6. Test: `MoneyTrackerTests/ImportFlowModelTests.swift` (9), `MoneyTrackerUITests/ImportFlowUITests.swift` (5).

## Verifiche
- Intero `MoneyTrackerTests` su iPhone 18 Pro B: 328/328 (69 suite).
- `ImportFlowUITests` 4/4 in chiaro + `testDarkAppearance` 1/1 con simulatore in scuro (`xcrun simctl ui <id> appearance dark`, poi rimesso light).
- 14 screenshot in `.cantiere/tmp/s71/` (chiaro, scuro, de AX-XL), non in git.

## Aperto
- Collaudo S-71d e ok grafico di Matteo sugli screenshot.
- S-71c2 (già in PIANO). S-71g (testi: revisione del redattore).
- Zone protette e test esistenti non toccati.

## Fuori dal commit (modifica locale preesistente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`
