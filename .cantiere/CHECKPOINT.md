# CHECKPOINT — MoneyTracker

**Data:** 2026-12-01 17:20 · **Tag:** `checkpoint-2026-12-01-1720` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (4° di fila: il prossimo è COMPLETO)

## Siamo qui

- **2026-12-01 17:20 (veloce).** Ramo `main`, pushato. Nessun codice toccato dall'ultimo checkpoint: solo progetti e decisioni.
- **Progetti approvati da Matteo** (S-89z, S-92z, S-83z, S-91z): scelte nella colonna «Tua scelta» di `.cantiere/da-approvare-2026-12-01.md` e in DECISIONI. Diverse dal consiglio: niente Apple su Android; nuovo identificativo **`com.bucktrail.app`**; contatti DSA con i dati di Matteo; swipe Conti uniformato ai Movimenti (S-91u).
- **S-89p fatto** (architetto, `6d9d9e2`): progetto login aggiornato; primo sotto-task **S-89i** cambio identificativo (Copilot, ~1,5 h), ok di Matteo alla riga `appGroupId` in `Persistence/SharedStore.swift`.
- **Nuovi task:** S-83n (ricordare nome e categoria dell'esercente, anche per un futuro PSD2), S-93 (messaggio del 1° del mese, scelta C, + difetto del conteggio fermo).
- Roadmap di lancio: S-89 → S-92 → S-83 → S-91 → S-90. S-93 è indipendente.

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
| Build / test | 🟢 | nessun codice cambiato dal 30/11 (iOS 496/0, Android 555/0) |
| Guardiano notturno | 🟡 | 30/11: 0 errori, 7 avvisi (sito) |
| Pagella (misurata) | 🟡 | 94/100; velocità sito 60 (LCP 4,0 s) |
| Ordine e spazio | 🟡 | 41 GB liberi 🟢; magazzino: 8 fuori posto in radice e 460 nomi (avvisi noti) |
| Grafo | 🟢 | `graphify update .` 17:20 |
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
2. Prompt in parallelo, ognuno nella sua cartella clonata: **S-89i** cambio identificativo → Copilot; **S-93** messaggio del 1° del mese → Antigravity.
3. Dopo S-89i: S-89i2 trasloco dati di Matteo (guidato), poi gli altri sotto-task S-89 (mockup S-89m, a, b…).
4. Il prossimo checkpoint è COMPLETO (con collaudo e Commissione).

## Cose che deve fare Matteo

- [ ] Pulizia disco: cancellare build Android rigenerabili (~110 MB) e `.gradle`/temporanei SOCIAL (`_out`, `_work`). Dire sì o no. Non verificato.
- [ ] Doppioni: `screenshot-app-iphone/` vs `screenshot-app/`; `social-manuale-versioni/` vs `non-committati-2026-11-18/`. Cosa tenere.
- [ ] NotebookLM: 6 fonti da aggiungere (`.cantiere/PER-MATTEO.md`).
- [ ] Banca (S-60): risposta di Enable Banking e 4 domande al professionista (`.cantiere/PER-MATTEO.md`).
- [ ] S-83q1: raccogliere in una Nota le notifiche UniCredit vere (2 settimane).
- [ ] Approvazioni: nessuna voce ⏳ in `.cantiere/APPROVAZIONI.md` (trovata solo la legenda).

## Suggerimenti · Rischi

- Il guardiano è 🔴 solo per il beacon CORS del sito in locale: non blocca l'app. Non verificato se il prossimo giro notturno sarà verde.
- Pagella 84/100 solo per il sito (robustezza 32, velocità 56, LCP 4,2 s). Nessun task assegnato: non verificato se entra nel lancio.
- `AGENTS.md` §2 dice ancora «Antigravity sospeso fino al 2026-11-20»: i fatti dicono che lavora. Da aggiornare, non fatto in questo turno.
- `MoneyTracker.xcscheme` locale (`-E2EEnabled YES`): non va committato.
- Tag `checkpoint-2026-11-28-1206` e commit del checkpoint: da fare dal capocantiere.
