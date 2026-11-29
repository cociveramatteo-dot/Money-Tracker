# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Codex · GPT-6) · **2026-11-29 16:32** · ramo `feature-import`
- **Task:** S-71c2 · ripristino dirty quando fallisce `applyPlan`

## Fatto

- `ImportApplier.swift` rileva gli ID dirty aggiunti dalla preparazione e li passa a `rollbackDirtyTransactions(_:)` quando fallisce il salvataggio di un import o di Annulla Sostituisci. Il coordinatore live li sottrae prima di riattivare il sync, conservando gli ID già presenti.
- Nuova suite `ImportDirtyRollbackTests` con coordinatore live, archivio isolato ed errore in `beforeSaveHook`. Entrambi i test confrontano l'insieme dirty prima e dopo il fallimento. Annulla Sostituisci verifica anche un ID da ripristinare già presente tra i dirty.

## Verifiche

- Prima della correzione entrambi i test hanno riprodotto il bug con un ID dirty in più.
- `xcodebuild test -project MoneyTracker.xcodeproj -scheme MoneyTracker -destination 'platform=iOS Simulator,id=0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654' -skip-testing:MoneyTrackerUITests` verde. MoneyTrackerTests: 330 passati, 1 test live saltato come previsto.
- `git diff --check` sui file del commit.

## Aperto

- Collaudo del diff S-71c2.

## Fuori dal commit

- Modifica locale preesistente a `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`.
- Aggiornamento locale del grafo Graphify.
