# CHECKPOINT — MoneyTracker

**Data:** 2026-12-02 09:55 · **Tag:** `checkpoint-2026-12-02-0955` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (7°: il prossimo DEVE essere COMPLETO, con collaudo e Commissione)

## Siamo qui

- **2026-12-02 09:55 (veloce).** Ramo `main` (b848777), pulito. La notte-lancio (S-89 login, S-92 prova+acquisto, S-83 notifiche banca, S-93) è unita in `main` (314b7eb) ma **NON pushata**: il push aspetta l'ok di Matteo (prompt in `.cantiere/tmp/rifiniture/prompt-merge-push.md`). Worktree `MoneyTracker-notte` rimosso.
- **REPARTO IN CORSO:** `../MoneyTracker-rifiniture` · ramo `rifiniture-1` · Antigravity lanciato da Matteo alle 09:52 con `caffeinate -dimsu .cantiere/tmp/rifiniture/loop.sh` (rilancia `agy` finché non esiste il file `FINITO`, nessun orario). Lavora in autonomia su R-00a (test rotti: 8 UI SplitFlow/TransactionFlow + StoreKit nella suite completa), R-00b (contatori notifiche banca Android persistenti), poi R-01…R-14 (testo in `prompt-rifiniture.md`). Primo segno visto: ramo allineato a `main`. Avanzamento riga per riga in `../MoneyTracker-rifiniture/.cantiere/tmp/rifiniture/AVANZAMENTO.md`; esito finale in `FINITO` o `BLOCCATO`.
- **Alla ripresa:** guardare AVANZAMENTO/FINITO e `git log main..rifiniture-1`; se finito → collaudo del diff (chiedere a Matteo chi rifà i test), riunione su `main`, poi push con ok di Matteo.
- Social: post 18 pronto in Drive, da pubblicare da Matteo.

## Fatto dall'ultimo checkpoint (21:11)

- 01-02 dic notte: Antigravity su `notte-lancio` (S-89, S-92, S-83, S-93); 09:40 collaudo diff, 3 correttori, ricollaudo + stress + Commissione 9/10/9/10/9/10, merge su `main`. Aperti: 9 test KO preesistenti, persistenza contatori Android, rifiniture R-01..R-14 (ora in corso).

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟡 | non rilanciati: 9 test KO preesistenti noti (8 UI SplitFlow/TransactionFlow, StoreKit in suite completa) → R-00a |
| Sito | 🟢 | invariato dal checkpoint delle 18:23 (Lighthouse 100) |
| Guardiano notturno | 🟡 | ultimo giro 30/11 (prima delle correzioni): stanotte il primo sul sito nuovo |
| Pagella (misurata) | 🟡 | 92/100 (velocità 60, lingue 61 sito); mancano i giudici |
| Ordine e spazio | 🟡 | 31 GB liberi 🟢; magazzino: avvisi noti |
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

1. Sessione nuova → «riprendiamo»: leggo AVANZAMENTO/FINITO del reparto `rifiniture-1` e ti dico a che punto è (cartellino se ha finito).
2. Se finito: collaudo del diff (ti chiedo chi rifà i test), riunione su `main`, poi push con il tuo ok (`prompt-merge-push.md`).
3. Poi S-91, S-90; S-89i2 trasloco dati (guidato). Il prossimo checkpoint è COMPLETO.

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
