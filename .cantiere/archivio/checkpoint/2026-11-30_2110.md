# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 21:10 (veloce) · **Tag:** `checkpoint-2026-11-30-2110` · **Ramo:** `feature-import` · **Fatto da:** capocantiere (Claude Code · Sonnet 5.5)

## Siamo qui

- **main = 1c305ec** (collaudo-main3g, ok di Matteo S-86m). feature-import (`a92eb83`) e feature-split (`119e1e4`) contengono main, pushati: test iOS 375/375 e 369/369, Android split 443/443.
- **Sito (S-84 + SC-11):** ramo `sito-s84` nella cartella clonata `../MoneyTracker-sito` (`9452c3b`), collaudato ok, NON pubblicato. Lighthouse mobile index/en 99–100, lingue/velocità 100 sul ramo. Sezione «Novità» IT/EN pronta: aspetta l'ok testi di Matteo e 2 schermate iPhone.
- Restano: prove reali S-71r e S-80r (Matteo), S-86f crash intermittente della suite iOS, S-83 in attesa dei testi notifiche.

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
| Build / test / lint | 🟢 | iOS import 375/375 (2° giro), split 369/369; Android split 443/443. |
| Crash intermittente | 🟡 | S-86f: 1° giro suite iOS feature-import crashato (signal trap), 2° giro verde. |
| Guardiano notturno | 🟡 | Giro 30/11: avvisi risolti sul ramo sito-s84 (non ancora pubblicato); YouTube «Header overflow» falso positivo. |
| Pagella (misurata) | 🟡 | Ramo principale 91/100 (sito vecchio: lingue 48, velocità 60). Sul ramo sito-s84: lingue 100, velocità 100, totale 99. |
| Ordine e spazio | 🔴 | 15 GB liberi su 228 GB (soglia 35). Magazzino: avvisi noti (cartelle Xcode e nomi Xcode, ammessi da REGOLE-PROGETTO). |
| Grafo aggiornato | 🟢 | `graphify update .` 2026-11-30 21:10. |
| Bibliotecario | 🟢 | Notebook allineato. |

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

1. Sessione nuova nella cartella del cantiere → «riprendiamo».
2. Matteo: ok testi «Novità» + 2 schermate iPhone (PER-MATTEO). Poi capocantiere: schermate al posto dei 4 [DA COMPLETARE] in `../MoneyTracker-sito`, riunione sito-s84 → feature-import, pubblicazione Cloudflare solo dopo ✅ in APPROVAZIONI.
3. S-86f crash intermittente suite iOS → architetto per la diagnosi (ripetere la suite senza parallelo).
4. Matteo: prove reali S-71r (import) e S-80r (spese divise); poi merge feature-import/feature-split → main con il suo ok.
5. Da segnalare in «Azienda»: bilingue.py (abbinamento via hreflang) ed esegui.sh del guardiano (bash 3.2). Spazio disco: 15 GB, proporre `spazio`.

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
