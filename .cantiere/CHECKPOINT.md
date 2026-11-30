# CHECKPOINT — MoneyTracker

**Data:** 2026-11-30 03:31 · **Tag:** `checkpoint-2026-11-30-0331` · **Ramo:** `feature-import` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE notturno (ultimo completo: 2026-11-28 12:06)

## Siamo qui

- **Notte 2026-11-30, in autonomia (Matteo torna ~09:00).** Dopo la chiusura improvvisa delle 01:16 i lavori a metà sono stati salvati come WIP e chiusi: nulla perso.
- **Reparti:** nessuna cartella clonata aperta (solo la principale). Ripartenza automatica launchd 05:00/07:00 attiva (da rimuovere al ritorno di Matteo, comando in STATO).
- **Ramo `feature-split` (S-80 spese divise, su GitHub):** uniti S-80e sync iOS, S-80f sync Android, S-80f1/f2 (23514 solo vault + test parità), S-80o export/demo, S-80i1/j1/j2 (Antigravity). Android verde; iOS: la suite d'insieme crasha solo per test in parallelo su container condivisi (vedi S-80o1).
- **Rami in attesa di Matteo (su GitHub, NON uniti):** `feature-split-s80o1` (container di test isolati, tocca 27 test esistenti solo nella costruzione) e `feature-split-s80o3` (copia a valori in SyncService prima degli await, preventiva: crash non riproducibile in app). Con entrambi: iOS 329/329 verde 2 volte.
- **Ramo `feature-import` (S-71 import, questa cartella):** uniti S-71e2 applicatore Android + S-71f UI Android (collaudo con 2 correzioni, 431/431, UI test 4/4). Prossimo S-71s stress test.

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
| Build / test / lint | 🟡 | Android verde (feature-split e import). iOS feature-split: verde 329/329 ×2 solo con S-80o1; senza, crash noto dei test in parallelo |
| Guardiano notturno | 🟡 | non riletto stanotte |
| Pagella (misurata) | 🟡 | 91/100, invariata (sito: velocità 56, lingue 48) |
| Ordine e spazio | 🟡 | magazzino.py invariato; puliti build Android (175 MB), cache, 6 simulatori, rami uniti; screenshot vecchi (s73f/g, s80i-collaudo) spostati in magazzino `02_RISORSE/lavorate/screenshot-collaudi/` |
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

1. «riprendiamo». Togliere la ripartenza automatica (comando in STATO) e leggere il cartellino finale in CONSEGNA.
2. Decisioni di Matteo: unire S-80o1 (consigliato) e S-80o3 (preventivo); «Riapri» su persona saldata con incassi veri (S-80j); S-80f3 guardie sync (facoltativo).
3. Dopo le decisioni: suite d'insieme iOS verde su feature-split, poi S-80k (iOS filtro, per persona, notifiche) → Antigravity; S-71s stress test import → collaudatore.
4. Demo v7 cambia le cifre di novembre/ottobre: rifare gli screenshot social che le mostrano.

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
