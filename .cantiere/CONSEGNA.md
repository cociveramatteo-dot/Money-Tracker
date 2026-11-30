# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Copilot · Fusion) · **2026-11-29 16:01** · ramo `feature-split`
- **Task:** S-80h1 · correzioni collaudo consumatori Android

## Fatto
- Aggiunto `SplitConsumers.habits` in Kotlin, senza modificare `RecurringSeriesDetector`: esclude rimborsi puri e ricalcola importi aggregati con `SplitIndex.statsAmount`.
- Cablate Abitudini e dettaglio serie in `RecurrenceScreens.kt`; il calcolo Compose si invalida anche al cambiare di `data.splitIndex`.
- `Statistics.categories` esclude categorie split con importo `<= 0`.
- Creato `SplitHabitsConsumersTest.kt` (nessun test esistente modificato): copertura senza split, split con rimborso puro, golden I5 sulla demo e `Statistics.fixedTotals`.

## Verifiche
- `cd 03_CODICE/bucktrail-android && ANDROID_HOME="$HOME/Library/Android/sdk" ./gradlew assembleDebug lintDebug testDebugUnitTest`: **BUILD SUCCESSFUL**.
- `git diff --check` pulito. KAPT stampa warning preesistenti sugli option non riconosciuti (`room.internal.schemaInput`, `room.internal.schemaOutput`, `kapt.kotlin.generated`).

## Aperto / Prossimo
- S-80h1 `[~]`, da collaudare.
- Riprendere S-80i iOS su `feature-split`; i file Android di S-80h1 vanno nel commit separato già previsto.
