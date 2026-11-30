# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 14:29 · **Tag:** `checkpoint-2026-11-30-1429` (da creare dal capocantiere) · **Ramo:** `feature-import` · **Fatto da:** segretario (Claude Code · Haiku 5.5)

## Siamo qui

- **feature-import (S-71 import):** pronto. iOS 359/359, Android 449, Commissione 10/10 ×6, limite 50.000 righe. Manca la prova reale di Matteo (S-71r), poi merge su `main` solo con il suo ok.
- **feature-split (S-80 spese divise):** su GitHub (`de5f5ca`, pushato). Uniti S-80n (Android UI), S-80p e S-80n1 (traduzioni 7 lingue, plurali), S-80p1 e S-80t (rifiniture tedesco AX-XL). Restano S-80s (stress test + Commissione) e S-80r (prova reale Matteo).
- **S-83 spese automatiche dalle notifiche banca:** prova reale su iPhone (iOS 27) riuscita. Il collegamento PSD2 è abbandonato per i costi. Si aspettano i testi veri delle notifiche prima di S-83p.

## Fatto dall'ultimo checkpoint (07:18 → 14:29)

| Quando | Chi (strumento · modello) | Cosa |
|---|---|---|
| 10:48 | capocantiere (Claude Code · Sonnet) | Decisioni di Matteo («tutto come consigliato»). Uniti S-80o1 e S-80o3 su feature-split (`d9375fd`, iOS 347/347). Uniti S-71s2b (limite 50k) e S-71s3 (flush sync Android) su feature-import (`853252d`). |
| 10:54 | collaudatore (Claude Code · Sonnet) | Collaudo S-71s2b/s3: ok con note minori, [x]. |
| 11:18 | collaudatore (Claude Code · Sonnet) | Commissione S-71 giro 2: 10/10 ×6 dopo 5 correzioni (`81be54d`, `db3ddc9`). iOS 359/359, Android 449. |
| 12:00 | capocantiere + collaudatore | S-80n collaudato (437/437 rifatti, fix boot receiver `bf57274`). Feature-split avanzato a `bf57274`. Worktree rimossa. |
| 13:35 | capocantiere + collaudatore | S-80p + S-80n1 collaudati. iOS 351/351, Android 437/437. Merge `ae97dbf` pushato. Worktree e ramo rimossi. |
| 14:27 | capocantiere + collaudatore | S-80p1 + S-80t collaudati. iOS 351 + UI, Android 437. Merge `de5f5ca` pushato. Worktree e ramo rimossi. |
| 14:20 | capocantiere (Claude Code · Sonnet) | Banca: prova trigger iOS 27 riuscita (anche a telefono bloccato). Ricerca notifiche banche: ✅ 5 banche, 🟡 12, ❓ 8. S-83 nel PIANO. Salt Edge: solo aziende, min 1000 €/mese. |
| 10:50 | capocantiere (Claude Code · Sonnet) | Decisioni: valute (S-81) e archivio (S-82) dopo il lancio. |

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟢 | Test iOS e Android verdi su entrambi i rami (vedi sopra). `collaudo.sh` 🔴 falso: 2 JSON rotti voluti per i test import (S-85). |
| Guardiano notturno | 🟡 | Giro 30/11 10:57: sito 0 errori, 7 avvisi. Heading-order su index/en (S-84). «Header overflow» su YouTube = falso positivo. Lighthouse 91/99/100/96. |
| Pagella (misurata) | 🟡 | 91/100, non consegnabile (mancano i giudici). Più bassa: lingue 48 e velocità 60, entrambe del SITO, non dell'app. |
| Lingue allineate | 🟢 | S-80p: 7 lingue con plurali veri. Collaudo 13:35. |
| Sicurezza | non verificato | Nessun controllo di sicurezza in questo turno. S-80s lo copre per lo split. |
| Ordine e spazio | 🟡 | 22 GB liberi su 228 GB (sotto soglia 35 GB). 5 `.DS_Store` tolti. Due doppioni screenshot da decidere. |
| Grafo aggiornato | 🟡 | 8803 nodi, 20615 archi, 599 comunità. 52 file JSON a zero nodi (avviso, non bloccante). |

## Bug

- Risolti: nessun bug nuovo in questo turno. Commissione S-71: 5 correzioni (`81be54d`, `db3ddc9`).
- Aperti: S-84 (heading-order sito, piccolo), S-85 (`collaudo.sh` ignori `broken-*`, piccolo), S-80t1 (rifiniture tedesco e Android 200%, non bloccante).

## Cantiere

- Spostati: screenshot s80n, s80p, s80p1 in `02_RISORSE/lavorate/screenshot-collaudi/2026-11-30/` (magazzino). Ricerche banche in git (`e2e5652`).
- Eliminati: 5 `.DS_Store`. Cartelle clonate `MoneyTracker-s80n` e `MoneyTracker-s80p1` rimosse (con i loro rami).
- Da confermare (Matteo): doppione `screenshot-app-iphone/` vs `screenshot-app/`. Ramo vecchio `fix/nightly-20260727-0411` (non unito): tenere o cancellare.

## Struttura (dal grafo)

- iOS, import: `MoneyTracker/` con `ImportReader`, `ImportPlanner`, `ImportApplier`, `ImportStorage`. Split: nuova cartella `MoneyTracker/Splits/`.
- Android, import: `domain/importer/` e `data/importer/` in `03_CODICE/bucktrail-android`.
- Riunione futura feature-split ↔ feature-import: attesi conflitti nei file di `.cantiere/`.

## Domani si riparte così

1. Sessione nuova nella cartella del cantiere → scrivere «riprendiamo».
2. Matteo: S-71r prova reale dell'import. Istruzioni in `.cantiere/PER-MATTEO.md`. Poi merge `feature-import` → `main` solo con il suo ok.
3. S-80s stress test + Commissione su feature-split → collaudatore (Claude · Sonnet, skill `stress-test`). Prima di partire chiedere a Matteo: «i test li rifà il collaudatore o bastano quelli dell'impresa?». Prompt: «Sei il collaudatore di MoneyTracker. Cartella /Users/matteo/Desktop/APP/MoneyTracker, ramo feature-split. Fai lo stress test (skill stress-test) e la Commissione Suprema su S-80 (progetto `.cantiere/progetto-split-rimborsi.md` §14.3–14.4). Solo lettura del diff. Scrivi l'esito in PIANO (S-80s) e in DIARIO.»
4. Piccoli in parallelo (worktree creati dal capocantiere prima): S-84 e S-85 → Copilot. Prompt: «Esegui S-85 in MoneyTracker: strumento collaudo.sh deve ignorare i file `broken-*.json` nei test. Lavora solo nel tuo worktree sul tuo ramo. Build e test prima del commit. Commit: `[copilot] … (S-85)`.»
5. Poi S-80r (Matteo) e S-83t (testi notifiche, quando capitano). S-83p solo dopo i testi.

## Cose che deve fare Matteo

- [ ] S-71r · prova reale dell'import (20 min). Istruzioni in `.cantiere/PER-MATTEO.md`. Rispondere «import ok» o cosa non va.
- [ ] S-80r · prova reale spese divise (dopo S-80s). Istruzioni nel PIANO.
- [ ] S-83t · testi veri delle notifiche UniCredit (carta, bonifico in uscita, prelievo) e screenshot da Comandi.
- [ ] S-80q · rifare gli screenshot social con le cifre della demo v7.
- [ ] Banca S-60: S-60r, S-60t, S-60u sono legati al PSD2 abbandonato. Dire se si chiudono o si sospendono.
- [ ] Decidere: doppioni screenshot, ramo `fix/nightly-20260727-0411`, pulizia build Android (~110 MB).
- Approvazioni: nessuna voce ⏳ in `.cantiere/APPROVAZIONI.md`.

## Suggerimenti · Rischi

- Pagella 91 e guardiano 🟡: non bloccano l'app, sono del sito. Per una consegna servono i giudici.
- `collaudo.sh` 🔴 falso fino a S-85: non usarlo come verdetto finché non è corretto.
- Rami su GitHub non ancora uniti in `main`: `feature-import` (S-71) e `feature-split` (S-80). Nessun merge su `main` senza ok di Matteo.
- S-83 tocca Intents/ (nuovo App Intent): va autorizzato da Matteo prima del codice (S-83p).
- Tag `checkpoint-2026-11-30-1429` e commit del checkpoint: li fa il capocantiere.
