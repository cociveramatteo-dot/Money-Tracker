# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-07 17:33 · **Tag:** `checkpoint-2026-12-07-1733` · **Fatto da:** capocantiere (Claude Code · Sonnet) · checkpoint completo

## Siamo qui
- `redesign-sentiero` contiene ora tutta l'ondata 2 di S-83 oltre alla memoria (n1–n5): associazioni e Wallet (w), classificazione e formati appresi (f1), trasferimenti (g), pannello «Cosa ha imparato» (u1), riuso della memoria (n3), più S-93 (notifica del 1° del mese) e S-91u (swipe Conti). Non è su `main`, non è sull'iPhone.
- Sul telefono resta la 2.0 COCI da `3c1a332`. La firma scade il 10/12 alle 00:06: reinstallazione il 9/12 (prima il tuo backup).
- Nessuna cartella clonata aperta, nessuna impresa al lavoro. Lancio, social e landing in pausa.
- Il Mac ha 8 GB: da ora i lavori girano UNO alla volta (una impresa, una build, un simulatore). Quattro insieme lo hanno mandato in crash.

## Fatto dall'ultimo checkpoint
| Quando | Chi | Cosa |
|---|---|---|
| 7/12 | Codex | S-93 notifica del 1° del mese; S-83f1 classificazione/formati/Ignora; avvio S-83u1 e S-83n3 |
| 7/12 | Antigravity | S-91u swipe Conti; S-83w associazioni+Wallet; S-83g trasferimenti |
| 7/12 | capocantiere | collaudo di ogni diff (6 lavori), correzioni (preselezione Android, Annulla, scelta T05, JSON Android, vettori T05b), riunioni, suite complete, Commissione, documento v3.37 |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟡 | Android `assembleDebug`, `lintDebug`, 700 unitari (3 saltati). iOS 701/702 seriali: rosso solo il test esistente `BankNotificationEngineTests` «run < 50ms», che sul primo vettore a freddo oscilla (58–100 ms) su questo Mac da 8 GB; la logica è giusta |
| Commissione Suprema | 🟡 | Approvata, nessun bloccante. Voti 10/10/10 su sicurezza, logica, lingue; 9 su pulizia (file molto grandi), performance e robustezza; i minori corretti ora, restano i file grandi |
| Guardiano notturno | 🟡 | ultimo rapporto 06/12: 0 errori, 2 avvisi (Instagram 429) |
| Pagella (misurata) | 🟡 | 97/100, riguarda il sito (in pausa); lingue 61 |
| Lingue allineate | 🟢 | iOS 1229 chiavi, Android 1216, uguali nelle 7 lingue, nessun duplicato |
| Sicurezza | 🟢 | nessun log di testi o importi; Sync/Auth/Export/schemi non toccati |
| Ordine e spazio | 🟢 | 35 GB liberi; tolti 25 MB di log |
| Grafo aggiornato | 🟢 | `graphify update .` fatto |

## Bug e debiti
- Aperti, minori: file molto grandi da spezzare (`BankInboxViews.swift`, `BankNotifUi.kt`, `BankInboxStore.swift/.kt`, `MemoryService.swift`); transazione Android sulla cancellazione del pannello memoria; formato `learnedCategoryID` diverso (compatibile) tra iOS e Android; blocchi T11 su allegati e modifiche remote non ancora alimentati dalla UI; `markConfirmed` separato dal salvataggio nel giroconto; test cronometrico a freddo (vedi sopra: serve un riscaldamento nel test, che è un test esistente e va deciso da Matteo).
- Da sapere (cambio di comportamento): Siri ora fa una domanda quando la memoria ha una proposta di categoria («Ti suggerisco X…»).

## Domani si riparte così
1. Sessione nuova → `riprendiamo`.
2. 9/12: «reinstalla COCI» (prima backup da Impostazioni → Esporta dati): la 2.0 COCI avrà tutta la memoria, i trasferimenti, il pannello e il riuso.
3. Poi: prove sul telefono (S-83r2) e sul Samsung; decidere se spezzare i file grandi e come sistemare il test dei 50 ms.

## Cose che deve fare Matteo
- [ ] 9/12: backup e poi «reinstalla COCI» (istruzioni in `PER-MATTEO.md`).
- [ ] S-83r2: prove su iPhone e Samsung (Conti collegati, casi del filtro, nuovi: trasferimenti, «Cosa ha imparato», suggerimenti di categoria, rimborsi).
- [ ] Decidere sul test «run < 50ms» (test esistente protetto): scaldare la prima chiamata nel test o alzare la soglia.
