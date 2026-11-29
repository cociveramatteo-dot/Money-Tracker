# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Copilot · Fusion) · **2026-11-29 15:50** · ramo `feature-split`
- **Task:** S-80h · consumatori Android per spese divise e rimborsi

## Fatto
- Portati i consumatori S-80g: statistiche, budget/avvisi, totali movimenti, projection Home/conti e baseline E se; calcoli monetari in `BigDecimal`, confronti tramite `compareTo`.
- I dati split sono osservati tramite i flussi DAO già esistenti; nessuna modifica a Room (schema, DAO, entity o migrazioni), sync, UI di inserimento, file iOS o test esistenti.
- Aggiunta la preferenza locale `splits.includeInForecast` (default `true`) e i cinque testi in tutte le sette lingue Android.
- Aggiunto `SplitConsumersTest.kt` con golden test demo a zero split e casi split-aware. Aggiornata l'invalidazione dei baseline E se al variare di split e preferenza.
- Aggiornato il grafo con `graphify update .` (7.339 nodi, 16.420 archi, 543 comunità; HTML non generato perché il grafo supera il limite di 5.000 nodi).

## Verifiche
- `cd 03_CODICE/bucktrail-android && ANDROID_HOME="$HOME/Library/Android/sdk" ./gradlew assembleDebug lintDebug testDebugUnitTest`: **BUILD SUCCESSFUL**.
- `git diff --check` pulito.

## Aperto / Prossimo
- S-80h è `[~]`, in attesa di collaudo del diff.
