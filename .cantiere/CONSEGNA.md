# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 14:21** · ramo `feature-split`
- **Task:** S-80a · iOS logica pura `SplitMath` + `SplitIndex` + vettori

## Fatto
1. **`MoneyTracker/Splits/SplitSnapshots.swift`** — istantanee pure `nonisolated Sendable` senza SwiftData (`SplitTxSnapshot`, `SplitParticipantSnapshot`, `SplitSnapshot`, `SplitPaymentSnapshot`, `SplitLimits`) + `SplitParticipantCodec` con chiavi ordinate, `Decimal` come stringa (§3.1, S-16) e decodifica tollerante senza `Double` (limite 50 partecipanti / 64 KiB, §13).
2. **`MoneyTracker/Splits/SplitMath.swift`** — motore di calcolo puro su `Decimal` (mai `Double`, tutte le regole §4.1–§4.5):
   - unità minima `u` per valuta (`EUR` 0.01, `JPY` 1, `KWD` 0.001, caso 23) e `floor_u` con `NSDecimalRound(..., .down)`;
   - divisione in parti uguali (regola A6: resto all'utente se `includeMe`, altrimenti ai primi partecipanti per `order`) e personalizzata;
   - validità §4.2 (A11 uscite singole, A14 `schemaVersion > 1` / `direction != "credit"` sola lettura, caso 51 split duplicati sulla stessa spesa: vince il più vecchio, caso 28–29 limiti `0 < A <= 1e9`);
   - incassi in ordine stabile `(date, createdAt, id)` con dedup per `id` (I8), verità sul movimento collegato per `money` (A3, caso 15), eccedenza solo su `money` (A5; compensazioni `offset` mai eccedenza), «Altri incassi» (`participantId` nil/sconosciuto, caso 33) applicati ai non saldati in ordine `order`;
   - stati `open`/`settled`/`archived`, `C`, `F`, `S = A − ΣR − C` in ogni stato (D2, D3).
3. **`MoneyTracker/Splits/SplitIndex.swift`** — indice puro `O(n)` per tutti i consumatori (§8): `statsAmount`, `isSplitExpense`, `isReimbursement`, `reimbursementOutcome`, `result(for:)`, `openCredits(includedAccountIds:projectionDay:)` (§4.6, A8, casi 22/25), `personSummaries()` (§6.6, casi 30–31). Con zero split restituisce sempre `tx.amount` (I5).
4. **`MoneyTrackerTests/Fixtures/split-vectors.json`** — **28 vettori condivisi** (V01–V28, ≥ 25 richiesti) pronti per la parità Android S-80c: casi 1–7, 9–11, 15, 22, 23 (JPY), 25, 28, 29 (1e9), 33, 34, 42 (schema 2 / debt), 51 (split duplicati), KWD 3 decimali, JSON rotto, offset oltre dovuto.
5. **`MoneyTrackerTests/SplitMathTests.swift`** — esegue tutti i 28 vettori, verifica l'identità esatta coi numeri dei mockup approvati S-80m (cena 80 € in 3 → 26,66/26,66/26,68 €, rimborso 30 € → 26,66 € + eccedenza 3,34 €, totale `openCredits` 86,66 €, riepilogo per persona Anna 46,66 € / Luca 25,00 € / senza nome 15,00 €), codec e **test di proprietà su 1000 casi a seme fisso** (`SplitMix64`) per gli invarianti **I2, I3, I4, I7, I9**.

## Verifiche
- Intero target `MoneyTrackerTests` eseguito senza `-only-testing` (`-skip-testing:MoneyTrackerUITests`) su iPhone 18 Pro → **272 test in 62 suite passati** (`TEST SUCCEEDED`, 1 skip `TwoDeviceLiveSyncTests`, 0 warning nuovi).
- Nessun modello, UI, sync o test esistente toccato (`Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, Auth, Intents intatti).

## Prossimo
- **S-80b → Antigravity:** iOS modelli `Split`/`SplitPayment` + `SchemaV4` (migrazione lightweight V3→V4, adattatore istantanee, `clearLocalStore`, test migrazione su disco) sul ramo `feature-split`. Prima (o in parallelo) collaudo del diff di S-80a se richiesto.
