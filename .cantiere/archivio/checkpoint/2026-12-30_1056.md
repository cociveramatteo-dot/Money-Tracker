# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-15 18:29 · **Tag:** checkpoint-2026-12-15-1829 · **Fatto da:** capocantiere (Claude Code · Sonnet)

## Siamo qui
- **2026-12-30 10:56 · Social: reel di Tino «Il 20 del mese»** (mascotte disegnata con Gemini, animata da codice, voce di Google AI Studio). Video: `SOCIAL/clip-social/tino/tino-reel.mp4` (37,5 s), visuale in prima persona con l'app vera nel telefono. Ultima correzione (app non più tagliata) consegnata a Matteo, giudizio finale da avere.
- Si rifà con `python3 SOCIAL/video/tino_video.py`; app registrata con `python3 SOCIAL/video/registra-app.py` (poi ricontrollare i tagli `SCREENS`). Media fuori da git, copia in `02_RISORSE/lavorate/social-tino/`.
- **App:** 2.0 COCI reinstallata sull'iPhone il 29/12 (firma da rinnovare entro il 05/01). Include la correzione Wallet del 28/12.
- Merge su `main` non fatto. Voci tecniche precedenti (accesso Apple/Google, Android): vedi checkpoint in `archivio/checkpoint/`.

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
| Build / test | 🟢 | build COCI installata il 29/12; suite completa non rieseguita (checkpoint veloce) |
| Pagella (misurata) | 🟢 | 100/100, senza i voti dei giudici |
| Spazio / magazzino | 🟡 | file grandi in `QA/log/*.xcresult`: proposta di spostarli, non toccati |
| Guardiano | ⚪ | rapporto vecchio di 15 giorni |
| Commissione Suprema · `docs/MoneyTracker.md` | ⚪ | non eseguiti (checkpoint veloce); **il prossimo checkpoint deve essere completo** |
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
1. Matteo guarda `tino-reel.mp4` e dice se va bene o cosa cambiare (durata 37,5 s: si può scendere a circa 32 accorciando il ballo e togliendo le categorie).
2. Preparare titolo (max 90 caratteri), didascalia e 5 hashtag del reel, secondo `SOCIAL/direttive-social.md`.
3. Poi il prossimo episodio di Tino (nel finale: A abbonamenti, B soldi prestati).

## Cose che deve fare Matteo
- [ ] Installare la 2.0 COCI (telefono scollegato stanotte) e provarla.
- [ ] Caricare `SOCIAL/landing` su Cloudflare.
- [ ] Quando vuole: rinominare il comando «Bilancio Sentiero»; decidere su Apple/Google.

## Suggerimenti · Rischi
- L'archivio sul telefono è protetto dalla cifratura di iOS, non da una chiave dell'app; il blocco con Face ID è una porta, non cifra i dati. Cambiarlo tocca come sono salvati i dati veri: solo con l'ok di Matteo.
- `QA/log/` pesa 1,9 GB di vecchi rapporti di prova, fuori da git; disco con 7 GB liberi.
