# Commissione Suprema — import S-71, secondo giro (2026-11-30)

Ramo `feature-import`. Collaudatore (Claude Code · Sonnet). Perimetro: import/export v2 iOS (`MoneyTracker/Export/Import/`,
`Export/BackupExport.swift`, `Views/Import/`) e Android (`data/importer`, `domain/importer`, `ui/ImportFlowModel.kt`,
`ui/screens/ImportScreen.kt`). Primo giro: 7/7/8/4/7/9. Da allora chiusi S-71s1, s1b, s2, s2b, s3, s4, s4b, s5, s6.
Su indicazione di Matteo (tramite capocantiere): correggere da soli tutto ciò che sta nel perimetro dell'import.

## Primo passaggio (prima delle correzioni)

| Giudice | Voto | Diagnosi |
|---|---|---|
| 1. Sicurezza e integrità dati | 8 | `ImportApplier.swift` ~1412 (apply): se la scrittura del diario fallisce dopo il salvataggio, iOS lasciava attivo il diario dell'import **precedente** (scrittura atomica fallita = file vecchio intatto). «Annulla ultima importazione» avrebbe annullato l'import sbagliato (con un Sostituisci precedente: ripristino di un backup ormai vecchio). Android lo gestiva già (`clearJournal()` nel catch). |
| 2. Pulizia e architettura | 10 | Applicatore lineare (`TransactionAccountLinker`), lettura/piano/backup/diario fuori dal main, coordinatore di sync isolato da `Sync/`. Ok. |
| 3. Logica e matematica | 10 | Decimal/BigDecimal ovunque (parser esatto, diario con importi come stringa POSIX), limiti 50k/50 MB coerenti sui due lati, duplicati con chiave Decimal, ripristino esatto dei movimenti senza conto (S-71s6). Divergenza >2 decimali (Android in centesimi) documentata in S-71s5: scelta, non difetto. |
| 4. Performance e fluidità | 9 | `ImportApplier.swift` `pruneBackups` e `removeBackup` (elenco e cancellazione di file fino a 50 MB) ancora sul main actor in apply e Annulla. Il resto (190k ~35 s, 20k < 5 s, diario e backup fuori dal main) è a posto. |
| 5. Bug e robustezza | 9 | Android `ui/ImportFlowModel.kt:281-292` `refresh()` lanciava una lettura del diario per ogni apertura senza annullare la precedente: una lettura vecchia poteva sovrascrivere lo stato scritto da `refreshSync()` dopo Applica/Annulla; `runCatching` inghiottiva anche l'annullamento e scriveva `null`. (iOS ha già la generazione, S-71s4.) |
| 6. Lingua, i18n, UX | 8 | (a) «Dettagli» dei non validi mostrava i codici interni in inglese su entrambe le piattaforme (`ImportPreviewSheet.swift:207` `"transaction #3 · invalidAmount"`, `ImportScreen.kt:1034`), anche per l'utente giapponese o tedesco. (b) iOS non avvisava quando l'import riesce ma il diario no (Android sì, `import_banner_no_undo`): l'utente non capiva perché manca «Annulla». |

## Correzioni fatte

- **iOS** `ImportApplier.swift`: diario non scritto → `clearJournalOffMainActor()` (parità Android); `pruneBackups`/`removeBackup`
  fuori dal main (`Task.detached`); seam di test `journalWriteHook` (come `beforeSaveHook`).
- **iOS** `ImportFlowModel.swift`: `noUndoWarning(for:)` mostrato nel banner (`ImportDataSection.swift`, id `import_bannerNoUndo`);
  `invalidRowText(_:)` con entità e motivo tradotti (`ImportPreviewSheet.swift`).
- **iOS** 7 `Localizable.strings`: 11 chiavi nuove (Movimento, 10 motivi, avviso senza Annulla); Conto/Categoria/Ricorrenza/
  Budget/Obiettivo riusano le chiavi esistenti (in `it` aggiunte, prima assenti).
- **Android** `ImportScreen.kt`: righe dei non validi tradotte (`invalidEntityLabelRes`/`invalidReasonLabelRes`, riuso di
  `conto`, `categoria`, `ricorrenza`, `budget`, `obiettivo`), 11 stringhe nuove × 7 lingue.
- **Android** `ImportFlowModel.kt`: `journalJob` annullato a ogni `refresh()`/`refreshSync()`, `ensureActive()` prima di scrivere
  lo stato, l'annullamento non diventa più «nessun diario».
- **Test** `MoneyTrackerTests/ImportCommissioneGiro2Tests.swift` (3): diario fallito → nessun Annulla possibile e avviso
  (rosso senza correzione: 3 errori), dettagli leggibili per tutte le 60 combinazioni, 17 chiavi presenti e tradotte in 7 lingue.

Commit: `81be54d` (Android) e commit iOS con questo verbale.

## Verifiche
- Android `assembleDebug lintDebug testDebugUnitTest`: verdi (449 test, lint senza errori, MissingTranslation incluso).
- iOS `MoneyTrackerTests` intero target 359/359 (76 suite) + `ImportFlowUITests` 5/5 + `ImportBannerExpiryUITests` 1/1: TEST SUCCEEDED.

## Secondo passaggio (dopo le correzioni)

| Giudice | Voto | Nota |
|---|---|---|
| 1. Sicurezza e integrità dati | 10 | Nessun diario «vecchio» sopravvive a un import riuscito; backup/diario protetti ed esclusi da iCloud; niente dati personali nei log. |
| 2. Pulizia e architettura | 10 | Correzioni locali, stesse forme già in uso (hook di test, helper statici nel flow model). |
| 3. Logica e matematica | 10 | Invariato. |
| 4. Performance e fluidità | 10 | Nessun lavoro su file nel main actor nel percorso apply/Annulla. |
| 5. Bug e robustezza | 10 | Gara del diario Android chiusa. |
| 6. Lingua, i18n, UX | 10 | Nessun codice interno a schermo; avviso senza Annulla su entrambe le piattaforme, 7 lingue. |

## Note non bloccanti (nessun task)
- Android rilegge il diario completo a ogni apertura della schermata: dopo S-71s2 il diario è leggero (id + impronta),
  quindi trascurabile; un'intestazione separata come iOS sarebbe solo un'ottimizzazione.
- Il banner (con l'avviso senza Annulla) sparisce dopo 8 s come su Android: coerente con §6.3.

## Verdetto
Pronto per la prova reale di Matteo **S-71r**.
