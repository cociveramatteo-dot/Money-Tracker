# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 23:44 · **Tag:** `checkpoint-2026-11-30-2344` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE

## Siamo qui

- **2026-11-30 23:44 (veloce).** Cartella principale sul ramo `main` = 66f56b1+, **pushato**.
- **S-88 chiuso**: spese divise nel backup v2 + import (iOS+Android), riunito con feature-split su main. Collaudo, stress test (~40 casi, 0 bug gravi), S-88b (7 correzioni) e Commissione 10/10.
- **S-88c chiuso**: decisioni di Matteo (Annulla conta incassi, incassi scartati con «tieni l'app», incassi ≤ 0 accettati → DECISIONI, tetto 50.000 separato per spese divise). iOS 496/0, Android 555/0 (3 saltati). Commissione 10/10.
- Rami `feature-split` e `s88-split-v2` eliminati (locale + GitHub), worktree `MoneyTracker-s88` rimosso. Resta `../MoneyTracker-prova` (prova-tutto @7122bf1, vecchio: eliminabile con ok Matteo).
- Roadmap di lancio: ~~S-88~~ → **S-89 login Apple/Google** → S-92 prova 7 gg + 4,99 € → S-83 notifiche banca → S-91 tour demo → S-90 stress test totale.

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
| Build / test | 🟢 | main: iOS 496/0 (operaio S-88c), Android 555/0 (3 saltati, rieseguito dal capocantiere dopo l'ultima correzione) |
| Sync reale dopo import | 🟡 | «Sostituisci» che cancella spese divise sincronizzate + sync Supabase: mai provato |
| Guardiano notturno | 🟡 | 30/11: 0 errori, 7 avvisi (sito) |
| Pagella (misurata) | 🟡 | 94/100; bassa velocità sito 60 (LCP 4,0 s) |
| Ordine e spazio | 🔴 | **11 GB liberi** (soglia 35); magazzino 🟡 avvisi noti |
| Grafo | 🟢 | `graphify update .` 23:43 |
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

1. Sessione nuova → «riprendiamo».
2. S-89 login con Apple e Google (iOS + Android) → prima architetto (Opus) per il piano, poi impresa, poi collaudo di sicurezza. Zona Auth/ autorizzata da Matteo.
3. «come siamo messi a spazio?» (11 GB liberi): decidere se eliminare `../MoneyTracker-prova` e le build rigenerabili.
4. Facoltativi S-88: test M1 Android su applying, ramo «divisione già presa», owed 1e-200; prova sync reale dopo Sostituisci.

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
