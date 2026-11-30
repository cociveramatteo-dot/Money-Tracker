# CHECKPOINT — MoneyTracker

**Data:** 2026-11-29 12:47 · **Tag:** `checkpoint-2026-11-29-1247` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (ultimo completo: 2026-11-28 12:06)

## Siamo qui

- **2026-11-30 23:07 (veloce).** Cartella principale sul ramo `feature-split`.
- **main = 87ca784**: Sentiero + Bucktrail (S-87, collaudato) + traduzioni S-87t + **Import/Export S-71** (riunito, iOS 372/0, Android 456/0), pushato.
- **S-88** (spese divise nel backup v2 + riunione di feature-split): FATTO in `../MoneyTracker-s88`, ramo `s88-split-v2` (93f1af4, 7122bf1, ed72c30, 917c84d), iOS 487/0, Android 545/0. Da collaudare.
- Versione di prova per Matteo: `../MoneyTracker-prova` (ramo `prova-tutto` @7122bf1) + APK `Il mio Drive/Bucktrail-APK/bucktrail-tutto-2026-11-30.apk`. Niente Sostituisci/Annulla sui dati veri.
- Matteo ha provato import (S-71r) e spese divise (S-80r): ok. Roadmap di lancio decisa (DECISIONI 2026-11-30): S-88 → S-89 login Apple/Google → S-92 prova 7 gg + 4,99 € → S-83 notifiche banca → S-91 tour demo → S-90 stress test totale. Dopo il lancio: S-82 scontrini, S-81 valute.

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
| Build / test | 🟢 | main 87ca784: iOS 372/0, Android 456/0 · s88-split-v2: iOS 487/0, Android 545/0 |
| Guardiano notturno | 🟡 | 30/11: 0 errori, 7 avvisi (sito) |
| Pagella (misurata) | 🟡 | robustezza 98, codice/sicurezza/lingue 100; bassa velocità sito 60 (LCP 4,0 s) |
| Ordine e spazio | 🔴 | **11 GB liberi** (soglia 35): pesano le build nelle cartelle clonate (DerivedData, Android build) |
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

1. Sessione nuova → «riprendiamo: lancia collaudo + stress test + Commissione su S-88 (ramo s88-split-v2, diff 93f1af4..917c84d)».
2. Decisione Matteo: il collaudatore NON riesegue la suite (legge il diff, con attenzione ad Android `toSyncSnapshot` con gli split); la suite la rilanciano stress-test e riunione.
3. Poi, con ok Matteo: riunione `s88-split-v2` → `main`, build+test, push; rimuovere worktree `MoneyTracker-s88` e `MoneyTracker-prova`, chiudere `feature-split`.
4. Poi S-89 → architetto (dopo S-88). Spazio: proporre «come siamo messi a spazio?».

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
