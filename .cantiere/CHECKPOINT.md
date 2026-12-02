# CHECKPOINT — MoneyTracker

**Data:** 2026-12-02 13:15 · **Tag:** `checkpoint-2026-12-02-1315` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (8°: il prossimo DEVE essere COMPLETO, sempre prima di una consegna)

## Siamo qui

- **2026-12-02 15:35 (veloce, 9°: il prossimo DEVE essere COMPLETO).** Ramo `main` (3c5011c + modifiche), **NON pushato** (56 commit avanti a origin: notte-lancio unita, aspetta l'ok di Matteo, `prompt-merge-push.md`). In questo checkpoint il `git push` di `backup.sh` NON è stato lanciato apposta.
- **DOMANI 2026-12-03: meet Startup Geeks.** Demo dalla build stabile `../MoneyTracker-demo` (`demo-presentazione` @c4abb36), già sull'iPhone di Matteo. PDF scheda in `04_CONSEGNE/presentazione-startup-geeks-2026-12-03.pdf`. Mai attivare la Protezione avanzata sul suo account vero.
- **Reparto `../MoneyTracker-rifiniture` · `rifiniture-1` · Antigravity (loop.sh, attivo):** commit fino a R-06 (`b81879d`), R-00a e R-00b chiusi (suite UI iOS verde); in lavorazione R-07; restano R-08…R-14. Il prompt di R-13 è stato aggiornato alle 15:2x (tasto unico doppio tap + notifiche banca, con verifica iOS 27): lo legge solo al prossimo giro di `loop.sh`.
- **Banca (S-60):** risposta di Enable Banking arrivata: €500/mese per 12 mesi (500 conti inclusi, poi €0,50), serve P.IVA/ditta individuale, nessuna registrazione Banca d'Italia, loro titolari del dato. open-banking.io ESCLUSO (vieta uso per clienti propri, solo server). Salt Edge/Powens/Yapily: preventivi da chiedere. Idea: lista d'attesa e firmare solo con ~150-200 interessati; abbonamento di partenza ipotizzato €3,99. Non ancora scritto in `progetto-banca.md`.
- Smistati i 2 PDF (Innovits v2, Junto) da `99_DA_SMISTARE` a `04_CONSEGNE` (Drive); MAPPA aggiornata.

## Fatto dall'ultimo checkpoint (21:11)

- 01-02 dic notte: Antigravity su `notte-lancio` (S-89, S-92, S-83, S-93); 09:40 collaudo diff, 3 correttori, ricollaudo + stress + Commissione 9/10/9/10/9/10, merge su `main`. Aperti: 9 test KO preesistenti, persistenza contatori Android, rifiniture R-01..R-14 (ora in corso).

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟡 | non rilanciati dal capocantiere; agy dichiara suite UI iOS verde (R-00a) |
| Sito | 🟢 | invariato (Lighthouse 100) |
| Guardiano notturno | 🟡 | ultimo giro 30/11 |
| Pagella (misurata) | 🟡 | 92/100 (velocità 60, lingue 61 sito); mancano i giudici |
| Ordine e spazio | 🟡 | magazzino: avvisi noti (gradle/kotlin temporanei) |
| Grafo | 🟢 | `graphify update .` fatto |
| Notebook | 🟢 | allineato (6 fonti) |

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

1. Dopo il meet: «riprendiamo». Portami cosa hanno detto/offerto Startup Geeks e aggiorniamo il PDF.
2. Guardo lo stato di agy (AVANZAMENTO/FINITO in `rifiniture-1`). Se ha finito R-14: collaudo (ti chiedo chi rifà i test), riunione su `main`, push con il tuo ok. Verificare che R-13 abbia il testo nuovo (iOS 27).
3. Checkpoint COMPLETO. Banca: scrivere il confronto in `progetto-banca.md` e le mail a Salt Edge/Powens/Yapily (se Matteo vuole).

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
