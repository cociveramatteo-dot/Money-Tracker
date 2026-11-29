# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Codex · GPT-6) · **2026-11-29 16:55** · ramo `feature-import`
- **Task:** S-71d1 · rifiniture UI import

## Fatto

- Il banner rinvia la chiusura se la conferma di Annulla è aperta allo scadere degli 8 s. Si chiude quando termina la conferma e «Annulla» è disattivato con `isBusy`.
- Il riquadro informativo usa i token `DS.Layout.infoRadius` e `DS.infoBackground`. Il riempimento mantiene lo stesso aspetto adattivo.
- `readFileData(at:)` propaga la cancellazione al task detached e la controlla prima e dopo l'accesso sincrono al file. Se l'I/O è già in corso, il controllo scatta al suo ritorno.
- In `ImportFlowModelTests.swift` il solo cambio è il timeout da 10 a 30 s. La nuova suite `ImportBannerExpiryUITests` copre «Indietro» dopo la scadenza del banner.

## Verifiche

- Su iPhone 18 Pro B (`0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654`): MoneyTrackerTests 331 passati e 1 skip live previsto, ImportFlowUITests 5/5, ImportBannerExpiryUITests 1/1.
- `git diff --check` sui file del commit.

## Aperto

- Collaudo del diff S-71d1.

## Fuori dal commit

- Modifica locale preesistente a `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme`.
- Aggiornamento locale di `graphify-out/`.
