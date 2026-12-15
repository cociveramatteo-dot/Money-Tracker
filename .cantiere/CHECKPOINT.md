# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-15 18:29 · **Tag:** checkpoint-2026-12-15-1829 · **Fatto da:** capocantiere (Claude Code · Sonnet)

## Siamo qui
- **Accesso Apple e Google acceso** su iPhone e Android (2.0 COCI) e nel sito; non funzionano finché Matteo non configura Google (ID client, S-89q) e Apple (account a pagamento + Supabase, S-89r). Nessun identificativo inventato.
- **Android**: pulsante «Continua con Apple» (browser → `bucktrail://auth-callback`), avvisi rossi del sentiero in Home (TrailRisk, 5 test). **Non ancora portate**: nuvolette del sentiero, tocco sulle barre delle statistiche, importi che girano, tour; nessun Android collegato per provarla.
- **Archivio «screen app 100%»** in `SOCIAL/screen-app-100/` (IT chiaro, IT scuro, EN chiaro, ~110 schermate), rifacibile con `.cantiere/strumenti/screen-app-100.sh`.
- Giudice sito: grafica 84, uso 85, testi 88 (testi corretti dopo: description e Wallet in privacy); non 10/10, nessun secondo giudice. Resta aperto.
- Merge su `main` non fatto.

## Fatto dall'ultimo checkpoint (11/12 22:11)
| Quando | Chi | Cosa |
|---|---|---|
| 13–14/12 | capocantiere | Barra a icone, animazioni e vibrazioni, sentiero interattivo, avvisi di conto in rosso, grafici a tocco, sito (v3.54–3.55) |
| 15/12 notte | capocantiere | Tocco fuori chiude, veli a tutto schermo, sfocatura tra le app, barre dei fogli, tastiera, doppio tocco su Salva, salvataggio fallito senza doppioni, budget, testi DE/JA/ZH, `TrailView` divisa in più file; sito e documento |

## Aggiornamento sera (veloce)
- Android: nuvolette sentiero, tocco barre statistiche, importi animati (build/test/lint verdi, da provare su telefono). Unit iOS 774/0 in seriale. Secondo giudice (agy) 82/79/76, difetti in PIANO. Sito ridistribuito da Matteo (15/12 sera). Wallet: aspetto l'esito di Matteo.

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟡 | 15/12 pomeriggio: unit 774 verdi, 1 instabile (`E2EDeadVaultCleanupRetryTests`, attesa di stato sync, zona non toccata; StoreKit passato al secondo giro); Android: test+lint verdi; UI Auth verdi. 760 unit verdi; UI 192 (5 saltati): 1 fallito per un tocco a vuoto su Wallet, poi verde; movimenti, trasferimenti, conti e Wallet ripetuti sul codice finale |
| Stress test | 🟢 | tabella sotto |
| Commissione Suprema | 🟢 | 6 giudici 10/10 (prima dell'annullamento su salvataggio fallito, poi coperto dai test ripetuti) |
| Giudice sito | 🟡 | grafica 84, uso 80, testi 76 **prima** delle correzioni; difetti sui testi corretti, voto non ripetuto; nessun secondo giudice |
| Pagella (misurata) | 🟢 | 100/100 |
| Guardiano | 🟢 | 14/12 16:45, 0 problemi (precedente al sito di stanotte) |
| Lingue allineate | 🟢 | app 7 lingue, sito IT/EN |
| Sicurezza | 🟢 | vedi Rischi |
| Grafo | 🟢 | aggiornato |

## Stress test (iOS, simulatore)
| Prova | Esito |
|---|---|
| Uso casuale, navigazione ripetuta, giro completo, prestazioni, dati vecchi (suite UI intera) | 🟢 |
| Schermate in IT chiaro e scuro, DE, ES, FR, JA, ZH | 🟢 dopo le correzioni (ordine date JA/ZH verificato dai test) |
| Schermo piccolo (iPhone SE, simulatore temporaneo poi cancellato) | 🟢 |
| Doppio tocco su Salva, salvataggio fallito, tocco fuori | 🟢 (nuvoletta controllata a occhio dalle catture) |
| Telefono vero | ⚪ da provare (Matteo) |

## Bug
- Risolti: vedi `docs/MoneyTracker.md` v3.56. · Aperti: nessuno noto.

## Cantiere
- Eliminati: simulatore temporaneo, test temporaneo delle schermate. Fuori da git: cartelle datate di `graphify-out/`.

## Struttura (dal grafo)
17.344 nodi. `TrailView` è ora divisa in `TrailStop`, `TrailBubble`, `TrailCanvas`; `SentieroShapes` in `GoalPath`, `WhatIfTrail`, `TrailRefresh`; nuovi `OutsideTap` e `PrivacyCover`.

## Domani si riparte così
1. Matteo installa e prova (`PER-MATTEO.md`, voci 1–2) e carica il sito (voce 3).
2. Correggere quello che trova.
3. Poi: nome del comando Siri, accesso Apple/Google, Android.

## Cose che deve fare Matteo
- [ ] Installare la 2.0 COCI (telefono scollegato stanotte) e provarla.
- [ ] Caricare `SOCIAL/landing` su Cloudflare.
- [ ] Quando vuole: rinominare il comando «Bilancio Sentiero»; decidere su Apple/Google.

## Suggerimenti · Rischi
- L'archivio sul telefono è protetto dalla cifratura di iOS, non da una chiave dell'app; il blocco con Face ID è una porta, non cifra i dati. Cambiarlo tocca come sono salvati i dati veri: solo con l'ok di Matteo.
- `QA/log/` pesa 1,9 GB di vecchi rapporti di prova, fuori da git; disco con 7 GB liberi.
