# CONSEGNA — MoneyTracker

- **Ultimo turno:** operaio (Claude Code · Sonnet) · **2026-11-30 23:24** · worktree `../MoneyTracker-s88`, ramo `s88-split-v2`, commit `ae30827` (sopra 917c84d)
- **Task:** S-88b · correzioni collaudo, stress test e Commissione su S-88 (prompt `.cantiere/tmp/prompt-s88b.md`)

## Fatto (iOS + Android in parità)
1. M1 · `ImportPlanner.swift` ~820-857 / `ImportPlanner.kt` ~654-693: `claimedExpenseIds` (vuoto in Sostituisci, spese dell'app in Aggiungi), riempito a ogni divisione accettata; seconda divisione sulla stessa spesa saltata (`skippedSplits`, `skippedFileSplitIds`, avviso).
2. M2 · `ImportPlanner.swift` ~897-902 / `ImportPlanner.kt` ~730-733: la cascata riceve le divisioni dell'app con l'aggiornamento applicato (`update[id] ?? split`) + quelle create.
3. L1/B3 · `ImportReader.swift` ~787, 834 / `ImportReader.kt` ~488, 514: participantsJSON (grezzo o ricodificato) oltre 64 KiB in byte UTF-8 → `invalidFields`; nomi troncati a 40 (`prefix` / `take`, come gli editor). Commento «stesse regole della sync» corretto.
4. B2 · nuovo `parseSplitAmount` (`ImportReader.swift` ~927, `ImportReader.kt` ~569) usato per importo degli incassi e `owed` dei partecipanti: rifiuta importi ≠ 0 con |x| < 0,000001 (su iOS anche quelli che `Decimal` arrotonda a zero) o con più di 38 cifre significative.
5. Android `ImportApplier.kt` ~1616: divisione esistente illeggibile → `createdSplitIds`.
6. Android `ImportApplier.kt` ~314, 328, 1692: `ImportDatabaseStore.readSplits()` (default `readSnapshot().splits` per gli store dei test, Room usa `dao.splits()`), usato da `countSplitsRemovedByUndo`.
7. iOS `ImportApplier.swift` ~775, 1132: `splitEntityNames` statico; ritorno anticipato in `applySplitDeletions` se il piano non tocca divisioni né incassi.

## Test
- Nuovi: `MoneyTrackerTests/ImportSplitsS88bTests.swift` (5), `03_CODICE/bucktrail-android/.../ImportSplitsS88bTest.kt` (6, incluso diario con divisione illeggibile + Annulla), fixture condivisa identica `backup-v2-splits-s88b.json` (iOS Fixtures/import, Android test/resources/import).
- iOS MoneyTrackerTests intera su simulatore iPhone 18 Pro B: **492 test in 95 suite, 0 falliti** (prima 487).
- Android `testDebugUnitTest`: **551 test, 0 falliti, 3 saltati** (prima 545).
- `git diff --check` pulito. Test esistenti non modificati.

## Scelte prese in autonomia
- B2 applicato anche a `owed` dei partecipanti (è un importo della divisione); la riga con owed fuori regola diventa `invalidFields` come gli altri partecipanti illeggibili.
- Troncamento nomi: iOS conta caratteri (grafemi), Android unità UTF-16, identico al comportamento dei rispettivi editor (come chiesto).
- Il ricontrollo «ricodificato» oltre 64 KiB è in pratica irraggiungibile (max 50 partecipanti, nomi ≤ 40): coperto dallo stesso controllo, testato sul grezzo.
- Grafo non aggiornato nel worktree (`graphify update .` da fare al checkpoint/merge per non gonfiare il diff).

## Aperto / Prossimo
- Collaudo del diff `917c84d..ae30827` + nuovo giro Commissione; poi riunione su main con ok Matteo.
- S-88c: decisioni di Matteo (L2, L3, B4, limite 50.000 righe) — non toccate.
