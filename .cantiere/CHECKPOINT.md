# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 07:18 · **Tag:** `checkpoint-2026-11-30-0718` · **Ramo:** `feature-import` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE di fine notte (ultimo completo: 2026-11-28 12:06 — il prossimo va fatto completo)

## Siamo qui

- **Fine notte 2026-11-30 (autonomia, Matteo torna ~09:00).** Tutto unito, verificato e su GitHub. Nessuna cartella clonata, nessun turno aperto.
- **`feature-split` (S-80 spese divise):** fatti S-80a…k, S-80o, S-80e/f (sync) + rifiniture (f1, f2, k1, j3). Verifica d'insieme: iOS 346/346 (test in serie), Android verde. Restano S-80n (Android UI, 12 h → Antigravity), S-80p (traduzioni), S-80s (stress + Commissione), S-80r (prova reale Matteo).
- **`feature-import` (S-71 import):** fatti S-71a…f, S-71s (stress) con s1, s1b, s2, s4, s5, s6. Verifica: iOS 355/355, Android verde. Restano S-71s2c (solo se il limite righe resta 200k), S-71r (prova reale Matteo), poi Commissione 10/10 e merge su main con l'ok di Matteo.
- **In attesa di Matteo:** rami `feature-split-s80o1` e `feature-split-s80o3`; decisioni S-71s2b (limite righe), S-71s3 (sync Android durevole), S-71s7 (conto di ripiego), «Riapri» persona saldata (S-80j), S-80f3 (guardie sync).
- **Nota test iOS:** la suite completa in parallelo può crashare (container in memoria condivisi): finché S-80o1 non è unito, usare `-parallel-testing-enabled NO`.

## Fatto dall'ultimo checkpoint (00:59)

| Quando | Chi (strumento · modello) | Cosa |
|---|---|---|
| 00:59–03:13 | impresa + collaudatore (Antigravity · Gemini 4 Hydrogen; Claude Code · Sonnet) | S-73a..e (Conti come Home, data futura = pianificato, swipe), collaudo ok (iOS 255/255, Android 366/366) |
| 03:04 | impresa (Antigravity) | S-70h (segnaposto «0» e conteggio conti leggero), S-73f (sezione «Da confermare»); S-52a chiuso (senza conto 13/209) |
| 10:25 | impresa (Antigravity) | S-73g (conferma ✓ 44pt/48dp, card identica Home/Movimenti, conti archiviati esclusi, ja «確認待ち») |
| 10:50 | collaudatore (Claude Code · Sonnet) | collaudo ok S-73g; Commissione giro 1 10/9/10/9/9/10, aperto S-73i e proposte |
| 11:19 | impresa (Antigravity) | S-73i (interruttore «Già effettuato» per pianificati scaduti), `ProjectionRules.swift`, cache iOS |
| 12:05 | collaudatore (Claude Code · Sonnet) | Commissione giro 2 10/10/10/10/10/10; S-73i [x] |
| 01:51 | architetto (Claude Code · Opus) | progetto spese divise e rimborsi (S-80), approvato da Matteo, parcheggiato dopo Sentiero |
| 12:06 | capocantiere (checkpoint) | docs/MoneyTracker.md v3.31 e PDF rigenerato (12:07) |

Prove reali di Matteo (sync due dispositivi, scorciatoie Android) fatte e spuntate.

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟢 | feature-split iOS 346/346 + Android verde; feature-import iOS 355/355 + Android verde (07:17, test in serie) |
| Guardiano notturno | 🟡 | non riletto stanotte |
| Pagella (misurata) | 🟡 | 91/100 invariata (sito: velocità 56, lingue 48) |
| Ordine e spazio | 🟡 | nessuna cartella clonata, simulatori di lavoro e build Android rimossi; magazzino.py invariato |
| Grafo | 🟢 | `graphify update .` eseguito |
| Notebook | 🟢 | allineato |

## Bug

- Risolti: S-73 (Conti e «A conti fatti» diversi dalla Home); S-70h; S-52a; S-73e (fissa «già effettuata» non più riportata a pianificata).
- Aperti: nessun bug. Bassa priorità: S-73h (icona coerente) → Copilot; S-73j (2 test cache) → Copilot.

## Cantiere

- Spostati/rinominati: nessuno.
- Eliminati: solo temporanei (-38 MB in `.cantiere/tmp`, S-54/55-56/70/72/72f/73).
- Magazzino: CATALOGO 54 file. MAPPA aggiornata con S-80.
- Da confermare (Matteo): vedi «Cose che deve fare Matteo».

## Struttura (dal grafo)

- Codice iOS in `MoneyTracker/`, Android in `03_CODICE/bucktrail-android/`. Nuovo file `MoneyTracker/Views/ProjectionRules.swift` (regola previsione fuori dalle View).
- Il progetto S-80 (spese divise) è solo progettato in `.cantiere/progetto-split-rimborsi.md`: nessun codice.

## Domani si riparte così

1. «riprendiamo» → leggere CONSEGNA e le decisioni in PER-MATTEO.
2. Dopo le decisioni: unire S-80o1 (se sì) e S-80o3 (se sì) su feature-split.
3. S-80n Android UI spese divise → Antigravity (prompt dal capocantiere, worktree da feature-split).
4. S-71r prova reale import (Matteo), poi Commissione S-71 e merge su main con il suo ok. Prossimo checkpoint: COMPLETO.

## Cose che deve fare Matteo

- [ ] Merge di `redesign-sentiero` su `main`: dire sì o no (Sentiero completo e collaudato).
- [ ] S-80 spese divise: dopo Sentiero, parte solo con il suo via libera (progetto approvato in DECISIONI 2026-11-28 · S-80).
- [ ] Pulizia disco: cancellare build Android rigenerabili (~110 MB) e `.gradle`/temporanei SOCIAL (`_out`, `_work`). Dire sì o no. Non verificato.
- [ ] Doppioni: `screenshot-app-iphone/` vs `screenshot-app/`; `social-manuale-versioni/` vs `non-committati-2026-11-18/`. Cosa tenere.
- [ ] NotebookLM: 6 fonti da aggiungere (`.cantiere/PER-MATTEO.md`).
- [ ] Banca (S-60): risposta di Enable Banking e 4 domande al professionista (`.cantiere/PER-MATTEO.md`).
- [ ] Approvazioni: nessuna voce ⏳ in `.cantiere/APPROVAZIONI.md` (trovata solo la legenda).

## Suggerimenti · Rischi

- Il guardiano è 🔴 solo per il beacon CORS del sito in locale: non blocca l'app. Non verificato se il prossimo giro notturno sarà verde.
- Pagella 84/100 solo per il sito (robustezza 32, velocità 56, LCP 4,2 s). Nessun task assegnato: non verificato se entra nel lancio.
- `AGENTS.md` §2 dice ancora «Antigravity sospeso fino al 2026-11-20»: i fatti dicono che lavora. Da aggiornare, non fatto in questo turno.
- `MoneyTracker.xcscheme` locale (`-E2EEnabled YES`): non va committato.
- Tag `checkpoint-2026-11-28-1206` e commit del checkpoint: da fare dal capocantiere.
