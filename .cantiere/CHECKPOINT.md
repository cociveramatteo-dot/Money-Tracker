# CHECKPOINT — MoneyTracker

**Data:** 2026-12-01 21:11 · **Tag:** `checkpoint-2026-12-01-2111` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (6°: il prossimo DEVE essere COMPLETO)

## Siamo qui

- **2026-12-01 21:11 (veloce).** Ramo `main`. Sessione dedicata al post social 18.
- **S-96 post 18 «Panoramica dell'app»** (Antigravity, commit `0d8e3c4` e `f36ba21`; collaudo a vista del capocantiere): sostituisce il vecchio post dell'aperitivo. 10 slide in fucsia («1 app. Al posto di 5.», Sentiero, spese divise, E se…?, abitudini, doppio tocco + banca, due griglie di funzioni, Da salvare, chiusura), firma FOUNDER @matte_coci_ sulla copertina, dati della demo realistici (2.345,64 €, fine mese 2.701,64 €), nessuna scritta demo, 0 pixel di differenza sugli altri post. Pronto in Drive `Da postare/Post-18-panoramica-app-bucktrail/`, **da pubblicare da Matteo** (con collaboratore/tag e adesivo link «Lista d'attesa» nella sua storia). Vecchio post archiviato in `_archivio-prima-riscrittura/`.
- Nota: la slide 6 presenta il collegamento bancario senza «In arrivo» (scelta di Matteo: sarà pronto al lancio; se slittasse, rivedere la slide).
- Roadmap di lancio invariata: S-89 → S-92 → S-83 → S-91 → S-90. S-93 indipendente.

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
| Build / test | 🟢 | nessun codice dell'app cambiato dal 30/11 (iOS 496/0, Android 555/0) |
| Sito | 🟢 | invariato dal checkpoint delle 18:23 (Lighthouse 100) |
| Guardiano notturno | 🟡 | ultimo giro 30/11 (prima delle correzioni): stanotte il primo sul sito nuovo |
| Pagella (misurata) | 🟡 | 94/100 (velocità 60 sui dati vecchi del guardiano); mancano i giudici |
| Ordine e spazio | 🟡 | 39 GB liberi 🟢; magazzino: avvisi noti (radice e nomi) |
| Grafo | 🟢 | `graphify update .` aggiornato |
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

1. Sessione nuova → «riprendiamo», poi «com'è andata stanotte?» per vedere il guardiano sul sito nuovo (atteso 🟢). Dopo 7 giorni dal post 18: confronto in `SOCIAL/diario-metriche.csv`.
2. Prompt in parallelo, ognuno nella sua cartella clonata: **S-89i** cambio identificativo → Copilot; **S-93** messaggio del 1° del mese → Antigravity.
3. Dopo S-89i: S-89i2 trasloco dati di Matteo (guidato), poi gli altri sotto-task S-89.
4. Il prossimo checkpoint è COMPLETO (con collaudo e Commissione).

## Cose che deve fare Matteo

- [ ] Pubblicare il post 18 (Drive `Da postare/Post-18-panoramica-app-bucktrail/`) e **rimettere la data automatica del Mac** se non già fatto.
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
