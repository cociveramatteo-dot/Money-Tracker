# Commissione Suprema — ramo notte-lancio — 2026-12-02 (notte)

Perimetro: lettura integrale del diff `1797354..HEAD` (6 commit dell'operaio + 7 del collaudatore) e scansione di `main..HEAD`
(202 file, in gran parte redesign e social già verificati in precedenza: non riletti riga per riga). Nessun segreto trovato
(scansione chiavi/token sul diff `main..HEAD`).

## Esiti della suite (numeri veri)
| Prova | Esito |
|---|---|
| iOS unit (`MoneyTrackerTests`), 565 test | 564 ok, 1 KO: `StoreKitIntegrationTests/storeKitSessionEndToEnd` (solo nella suite completa; da solo passa se lanciato da una cartella fuori da Desktop; fallisce anche sul commit 1797354 → NON è una regressione) |
| iOS UI mirati (31 test: AuthWelcome, StorePaywall, AccountFlow, TransactionFlow, SentieroAccounts, SentieroPlanning, CategoryFlow, SplitFlow, ImportFlow) | 23 ok, 8 KO: 6 `SplitFlowUITests` + 2 `TransactionFlowUITests`. Riprodotti identici sul commit 1797354 (prima della cintura) per `testAddEditDeleteTransaction` e `testDoubleTapOnSavePaymentRecordsOnePayment`; gli altri 6 hanno lo stesso sintomo (pulsante «Done» non scrollabile / riga non trovata) ma NON sono stati rifatti sul commit vecchio |
| Android `assembleDebug lintDebug testDebugUnitTest` | ok; 593 test, 3 saltati, 0 falliti (dopo la correzione si aggiungono 3 stress test) |
| Node server (`apple-jws.test.ts`, `s92-store.test.ts`) | ok, tutti (14 + 11 test dopo le aggiunte) |

## Difetti trovati e corretti dal collaudatore
1. **ImportApplier senza cintura interna** (poteva importare/annullare in sola lettura se la UI veniva aggirata): `canWrite` iniettabile (default `FullAccessGate.allowWrite()`), nuovo errore `readOnlyAccess`; test `ImportReadOnlyGuardTests`. Commit 794f994, ed56baf. (Un primo tentativo con stato globale nei test faceva fallire 20 test in parallelo: sostituito con l'iniezione.)
2. **Server `verify-purchase` e `apple-notifications`**: corpo JSON `null`/`[]`/numero → eccezione non gestita (500). Ora 400 `invalid_json` + test. Commit 8314980 (apple-notifications è un endpoint pubblico).
3. **Performance matcher bozza/movimenti iOS** (`BankExistingTransactionMatcher.matches`): convertiva TUTTI i movimenti a ogni bozza a ogni ridisegno; ora prefiltro ±7 giorni + stesso importo (stessa regola del motore, stesso risultato). Commit 20ba269.
4. **Doppio tap su login Apple/Google**: nessuna guardia contro la rientranza; aggiunta `guard loadingMethod == nil`. Commit dopo 20ba269.
5. Stress test aggiunti (non indeboliti test esistenti): `BankInboxStressTests` (iOS), `BankInboxStressTest` (Android), stress catena Apple JWS e corpi JSON anomali (Node).

## Ricollaudo dei difetti del primo collaudo
- (a) Catena Apple: radice G3 incorporata con impronta SHA-256 fissata (verificata dal test), OID foglia/intermedio, validità, catena firmata passo passo, radice autofirmata, rifiuto autogenerato / scambiata / altra CA / scaduta, minimo 3 livelli, max 5. `apple-notifications` controlla bundleId, ambiente Sandbox e transazione senza bundleId. `verify-purchase` Apple e Google: acquisto revocato → 400 `transaction_revoked`; riattivazione solo da `REFUND_REVERSED`. **Risolto.**
- (b) Cintura iOS: la bypass esiste SOLO dentro `#if DEBUG` e solo con `XCTestConfigurationFilePath` (variabile del processo di test); in RELEASE il codice non è compilato, in DEBUG normale/UI test la variabile non c'è → cintura attiva. In RELEASE inoltre `StoreConfig.isPaywallEnabled == false` finché non cambia `isEnabledInRelease` (tutto sbloccato per scelta di rilascio). Punti di scrittura: viste, SplitDeletion (7 funzioni), ricorrenze, Intents (flag condiviso con scadenza prova), conferma bozze, ora anche ImportApplier. Non coperti volutamente: sync (pull), materializzazione ricorrenze automatica, seeding demo. **Risolto.**
- (c) Android `deleteAccount` svuota la cassetta (`clearAll`): presente. **Risolto.**
- (d) Anti-doppioni e limiti 30/h, 200/g: coerenti nei numeri e nel conteggio per fonte. Differenza residua: iOS conta le voci persistite su disco, Android tiene i contatori solo in memoria (si azzerano al riavvio del processo). Vedi rischi.
- (e) Notifica S-93 mese +2: identificatori `fixed_reminder` e `fixed_reminder_m2`, entrambi rimossi a ogni riprogrammazione; test presenti. **Risolto.**
- (f) Pulizia identità Apple nativa a logout / email / Google: presente (`AppleNativeUserStore().clear()`), test presente. **Risolto.**

## Voti finali (dopo 1 giro di correzioni)
| Giudice | Voto | Motivo / file |
|---|---|---|
| 1 Sicurezza & integrità dati | 9 | catena Apple e revoca ok; −1: contatori limiti Android non persistenti (`BankInboxStore.kt` `acceptedBySource`), un riavvio del servizio azzera il tetto 30/h |
| 2 Pulizia & architettura | 10 | cintura centralizzata, iniezione al posto dello stato globale; nessun debug dimenticato |
| 3 Logica & matematica | 9 | `BankExistingTransactionMatcher.cents` usa `NSDecimalNumber.int64Value` (importi oltre Int64 non definiti, ma nessun crash: le bozze con importi assurdi non vanno mai a conferma) |
| 4 Performance | 10 | prefiltro matcher; limiti per fonte O(n) con n ≤ 200/giorno/fonte |
| 5 Bug & robustezza | 9 | 1 test StoreKit KO nella suite completa e 8 UI KO (pre-esistenti, non causati dal diff) vanno risolti prima della consegna |
| 6 Lingua / i18n / UX | 10 | `store_intent_requires_full` presente nelle 7 lingue; stringhe nuove Android in 7 file |

Sotto il 10 restano 4 giudici: i punti residui NON si correggono qui perché richiedono decisioni di comportamento o lavoro
fuori dal task (persistenza dei contatori Android, riscrittura dei test UI/StoreKit): sono rischi noti, non nascosti.

## Rischi noti
1. `storeKitSessionEndToEnd` fallisce nella suite completa (prodotti StoreKit non caricati dentro un host con altri test); passa isolato fuori da Desktop. Il fallimento in suite c'era anche prima del diff.
2. 8 UI test KO (SplitFlow ×6, TransactionFlow ×2) — da indagare in un task a parte (simulatore/tastiera o regressione del redesign: sul commit 1797354 ne falliscono almeno 2 identici).
3. Android: contatori 30/h e 200/g in memoria.
4. Il collaudo di `main..HEAD` è per campione, non riga per riga.
5. Non testati: acquisto reale StoreKit/Play, login Apple/Google reali (servono dispositivo e account), notifiche bancarie reali.
