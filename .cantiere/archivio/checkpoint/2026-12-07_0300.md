# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-07 03:00 · **Tag:** `checkpoint-2026-12-07-0300` · **Fatto da:** capocantiere (Claude Code · Opus) · checkpoint completo

## Siamo qui
- `redesign-sentiero` contiene tutta l'ondata 1 di S-83 e la memoria bancaria di sistema S-83n completa su iOS e Android (n1–n5), con rappresentazione interna identica fra le piattaforme. Non è su `main` né sull'iPhone.
- Sul telefono resta la 2.0 COCI da `3c1a332` (senza S-83c e senza memoria). La firma scade il 10/12 alle 00:06: reinstallazione prevista il 9/12.
- Nessun lavoro in corso e nessuna cartella clonata aperta. Lancio, social e landing in pausa (decisione del 3/12).

## Fatto dall'ultimo checkpoint
| Quando | Chi (strumento · modello) | Cosa |
|---|---|---|
| 7/12 02:09–02:31 | impresa (Codex) | S-83n4: compattazione, potatura e categoria duplicata uguali su iOS e Android; vettori `memory-vectors-v1-parita.json`; test di recupero, sola lettura e impronta S12 (28b5f04) |
| 7/12 02:41 | capocantiere (Claude Code · Opus) | Collaudo del diff S-83n4 ok, riunione in `redesign-sentiero` (dfc3317), worktree rimosso |
| 7/12 02:50 | capocantiere (Claude Code · Opus) | S-83n5: tetto di 200 ID compattati per collegamento su iOS e Android, con test (177975b) |
| 7/12 02:58 | capocantiere (Claude Code · Opus) | Checkpoint completo: Commissione Suprema 6×10/10 dopo un giro di correzioni (`.cantiere/commissione-suprema-2026-12-07.md`), documento master v3.36 e PDF |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟢 | iOS 669/669 unitari seriali su `iPhone 18 Pro B` (escluso `storeKitSessionEndToEnd`); Android `assembleDebug`, `lintDebug`, 665 unitari (3 saltati). Un test di tempi del parser Android fallisce solo se lanciato in parallelo alla suite iOS |
| Guardiano notturno | 🟡 | 06/12 09:58: 0 errori, 2 avvisi (Instagram risponde 429 ai controlli automatici) |
| Pagella (misurata) | 🟡 | 97/100, riguarda il sito (in pausa); più bassa: lingue 61 |
| Lingue allineate | 🟢 | nessuna stringa cambiata in questo giro |
| Sicurezza | 🟢 | Commissione: 10/10; payload Android ora tollerante a dati malformati |
| Ordine e spazio | 🟢 | dopo la pulizia del Mac: 42 GB liberi (erano 16). Cantiere senza cartelle di build |
| Grafo aggiornato | 🟢 | `graphify update .` eseguito |

## Bug
- Risolti: robustezza memoria Android (payload e righe legacy malformate), normalizzazione iOS non più bloccante all'apertura, crescita senza limite degli ID compattati (S-83n5).
- Aperti: nessuno nuovo. Avvisi noti del collaudo: `console.log` nelle funzioni Supabase, file cache Gradle da 18 MB.

## Cantiere
- Eliminati: 1 file spazzatura. Catalogo del magazzino aggiornato (77 file, 16 senza descrizione). Notebook del bibliotecario allineato.
- Da confermare (Matteo): niente.

## Struttura (dal grafo)
- Memoria: `MemoryStore` (iOS) possiede compattazione e normalizzazione; `MemoryService` usa lo store. Su Android `MemoryGraph` tiene payload, compattazione, migrazione e potatura.
- I vettori `memory-vectors-v1.json` (congelati) e `memory-vectors-v1-parita.json` (supplementari) sono eseguiti da entrambe le suite, con controllo di uguaglianza byte per byte.

## Domani si riparte così
1. Sessione nuova nella cartella → `riprendiamo`
2. 9/12: reinstallazione COCI (scrivi «reinstalla COCI»). Prima Matteo esporta un backup: arriva la memoria nuova.
3. Poi: memoria Android da provare sul Samsung S26 Ultra con dati veri; quindi S-83u1 «Cosa ha imparato» e l'ondata 2 di S-83 (filtro, §35) → da assegnare con `assegna`.

## Cose che deve fare Matteo
- [ ] 9/12: backup (Impostazioni → Esporta dati) e poi «reinstalla COCI» al capocantiere.
- [ ] Prove S-83 su iPhone e Samsung descritte in `.cantiere/PER-MATTEO.md` (Conti collegati, casi del filtro).

## Suggerimenti · Rischi
- Pulizia del Mac fatta: la prima build iOS e Android sarà più lenta (cache ricreate, Gradle riscarica i pacchetti che mancano).
- `redesign-sentiero` è molto avanti rispetto a `main`: l'unione su `main` solo con l'ok di Matteo.
