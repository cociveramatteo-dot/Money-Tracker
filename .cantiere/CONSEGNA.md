# CONSEGNA — MoneyTracker

> **Aggiornamento capocantiere 2026-11-30 23:39:** S-88 unito su `main` (6e74744 + 1827679, codice identico al ramo collaudato). S-88c collaudato: Commissione 10/10 dopo la correzione della regressione Android (`countSplitsRemovedByUndo` ora usa `readSplits()` + `readSplitPayments()` via dao, non tutto l'archivio); Android 555/0 (3 saltati), iOS 496/0 dell'operaio. Grafo aggiornato. **Push di main NON fatto** (bloccato dai permessi): lo fa Matteo con `git push origin main`. Ramo `feature-split` e worktree `../MoneyTracker-s88` ormai superati (eliminabili con ok di Matteo).

- **Ultimo turno:** operaio (Claude Code · Sonnet) · **2026-11-30 23:35** · cartella principale, ramo `main` (base @1827679)
- **Task:** S-88c rifiniture import spese divise (decisioni di Matteo del 2026-11-30), iOS + Android in parità

## Fatto
1. **Annulla conta anche gli incassi.** `countSplitsRemovedByUndo` (iOS `ImportApplier.swift`, Android `ImportApplier.kt`) restituisce divisioni e incassi; gli incassi = creati dall'import + quelli tolti dalla cascata I-S1 (stessa `cascadeDeletions` dell'Annulla, quindi anche quelli registrati dopo). Nuovo campo `removedSplitPaymentsCount` in `ImportUndoPreview`. Riga «Incassi delle spese divise che verranno rimossi: N.» nelle 7 lingue (iOS Localizable.strings, Android `import_undo_split_payments_removed` ×7), mostrata solo se N > 0.
2. **Incassi del file su divisione tenuta in versione app: scartati.** `planSplits` (iOS e Android) li conta in `skippedPayments` → avviso esistente «Incassi non importati: N…». Nessuna stringa nuova.
3. **Incassi ≤ 0:** accettati, nessun codice; voce in DECISIONI.md.
4. **Tetto righe separato:** 50.000 per le righe di sempre, 50.000 a parte per divisioni + incassi (`ImportLimits.maxSplitRows` / `MAX_SPLIT_ROWS`), stesso errore «troppe righe». Vale anche per il backup automatico dell'Annulla di «Sostituisci» (stesso lettore).

## Verifiche
- iOS MoneyTrackerTests su iPhone 18 Pro (simulatore): **496 test, 0 falliti** (+4 nuovi in `MoneyTrackerTests/ImportSplitsS88cTests.swift`).
- Android `./gradlew testDebugUnitTest`: **555 test, 0 falliti, 3 saltati** (+4 nuovi in `ImportSplitsS88cTest.kt`).
- `git diff --check` pulito. Fixture condivisa: `backup-v2-splits.json` (già uguale sulle due piattaforme); i file da 50.000 righe sono generati nei test.

## Scelte prese da solo
- Frase con i due punti («…: N.») come le chiavi S-88, così niente plurali/stringsdict.
- Test esistente toccato: `ImportFlowModelTest.kt` (Android), solo una riga aggiunta al finto `ImportStrings` perché l'interfaccia ha un metodo nuovo (`undoSplitPaymentsRemoved`); nessuna asserzione cambiata.
- Android: il conteggio dell'Annulla legge lo snapshot intero (`readSnapshot`) per avere anche gli incassi, come già fa `countModifiedTransactions`.
- Nel test Android del messaggio uso un `ImportStrings` finto via `java.lang.reflect.Proxy` (il finto di ImportFlowModelTest è privato).

## Aperto / Prossimo
- Collaudo del diff (S-88c in PIANO a [~]). Push non fatto. `graphify update .` da fare.
