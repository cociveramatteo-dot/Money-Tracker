# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 21:39 (veloce) · **Tag:** `checkpoint-2026-11-30-2139` · **Ramo:** `feature-import` · **Fatto da:** capocantiere (Claude Code · Sonnet 5.5)

## Siamo qui

- **main = 6757bab**: nome «Bucktrail» in tutti i testi visibili iOS (S-87) + sito S-84/SC-11. feature-import `9d4db96+` e feature-split `2df9491` contengono main, pushati, MoneyTrackerTests verdi su entrambi.
- **Sito bucktrailapp.com pubblicato** da Matteo (30/11 sera) con sezione «Novità» e schermate reali; verificato online IT/EN (200, niente segnaposto).
- S-85 chiuso. Nessuna cartella clonata aperta.
- Restano: prove reali S-71r e S-80r (Matteo), S-86f crash intermittente (Matteo: non ora), S-87t traduzioni Face ID/notifica, S-83 in attesa dei testi notifiche.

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
| Build / test / lint | 🟢 | MoneyTrackerTests verdi su feature-import e feature-split dopo S-87; controlli.py: 0 errori JSON (S-85). |
| Crash intermittente | 🟡 | S-86f aperto, rimandato da Matteo. |
| Guardiano notturno | 🟡 | Ultimo giro 30/11 sul sito vecchio; il sito nuovo è online da stasera, il prossimo giro lo misura. |
| Pagella (misurata) | 🟡 | 94/100 (velocità 60 e prestazioni 91 misurate sul sito vecchio; sul ramo nuovo erano 99–100). |
| Ordine e spazio | 🔴 | 13 GB liberi su 228 GB (soglia 35). Magazzino: avvisi noti (cartelle Xcode/SOCIAL/docs ammesse da REGOLE-PROGETTO). |
| Grafo aggiornato | 🟢 | `graphify update .` 2026-11-30 21:39. |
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
2. Matteo: prove reali S-71r (import) e S-80r (spese divise) → poi merge feature-import / feature-split su main con il suo ok (attenzione: schemi dati diversi).
3. S-87t traduzioni Face ID / «Sblocca Bucktrail…» / notifica resoconto → redattore o impresa (piccolo).
4. Spazio disco 13 GB: proporre «come siamo messi a spazio?».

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
