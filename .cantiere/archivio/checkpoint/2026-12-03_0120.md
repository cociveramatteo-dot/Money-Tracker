# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-03 01:20 · **Tag:** checkpoint-2026-12-03-0120 · **Fatto da:** capocantiere (Claude Code · Opus) · **completo** (dopo 9 veloci)

## Siamo qui
- **OGGI 2026-12-03 ore 14:15: meet Startup Geeks.** Demo dalla build `demo-presentazione` (1.0) su «iPhone di matthew» (telefono di Matteo) e, di riserva, su «iPhone di Matteo». Sul telefono di Matteo c'è anche la build di prova `com.bucktrail.app`: durante il meet aprire la Bucktrail **1.0** (Impostazioni → versione).
- **Reparto `../MoneyTracker-rifiniture` · `rifiniture-1`:** R-00a…R-16 (Antigravity) + R-17…R-19 (Codex) **fatti e collaudati** (cartellini in `.cantiere/tmp/rifiniture/` e `rifiniture-2/` del worktree). Matteo li ha provati sul telefono (build 1.1.0) e ha chiesto 9 correzioni R-20…R-28: **Codex al lavoro** (loop `loop-codex-3.sh`, lanciato 00:55), FINITO atteso in `.cantiere/tmp/rifiniture-3/`.
- `main` = d20356f, **56+ commit NON pushati** (notte-lancio: S-89 login, S-92 prova/acquisto, S-83 notifiche banca, S-93): push solo con l'ok di Matteo.

## Fatto dall'ultimo checkpoint (2026-12-02 15:35)
| Quando | Chi (strumento · modello) | Cosa |
|---|---|---|
| 02/12 09:52–18:26 | impresa (Antigravity) | R-00a…R-16 su `rifiniture-1` (21 commit), iOS 598/598, Android 612/612 |
| 02/12 18:43–20:10 | impresa (Codex) | R-17 guida Comandi iOS 27 + riquadro Android, R-18 «A fine mese», R-19 rifiniture (17 commit); fermo per crediti |
| 02/12 20:20–23:45 | capocantiere (Claude Code) | chiusura rifiniture-2: unit iOS 559 + StoreKit 4/4, UI 46/47, `RecurrenceFlowUITests` corretto (`310346b`), grafo (`6c06c7b`), CARTELLINO |
| 02/12 18:50 | capocantiere | demo installata anche su «iPhone di Matteo» (profilo aggiornato) |
| 03/12 00:30 | capocantiere | build di prova 1.1.0 `com.bucktrail.app` su «iPhone di matthew» (senza Accedi con Apple: team personale), app 1.0 intatta |
| 03/12 00:55 | capocantiere | prompt R-20…R-28 a Codex (`.cantiere/tmp/rifiniture/prompt-rifiniture-3-codex.md`) |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟡 | `rifiniture-1` @6c06c7b: iOS unit 560/560, UI 46/47 (`SplitFlowUITests` instabile, falliva già nella notte-lancio), Android 616 ok. `main` non ritestato in questo turno |
| Guardiano notturno | 🟡 | ultimo giro 30/11 (0 errori, 4 avvisi sito); nessun push da allora |
| Pagella (misurata) | 🟡 | 92/100 (velocità 60, lingue 61 del sito); mancano i giudici |
| Lingue allineate | 🟢 | 7 lingue, test chiavi verdi sul ramo |
| Sicurezza | 🟢 | nessun segreto nei diff (Commissioni agy/Codex) |
| Ordine e spazio | 🔴 | **disco: 13 GB liberi** (soglia 35). DerivedData 7 GB. Magazzino: avvisi noti (radice: eccezioni ammesse da REGOLE) |
| Grafo aggiornato | 🟢 | `graphify update .` su main e sul ramo |
| Notebook | 🟢 | allineato (6 fonti) |

## Bug
- Risolti: test `RecurrenceFlowUITests` rotto da R-09 (agy l'aveva dichiarato verde senza rilanciarlo).
- Aperti: `SplitFlowUITests` instabile (scorrimento a «Salva») → task nuovo; `E2EUITests` passa al 3° tentativo; StoreKit nella suite completa scade finché non si riavvia il simulatore B.

## Cantiere
- Eliminati: `.DS_Store`, build temporanea del simulatore (scratch). Nessun file di Matteo toccato.
- Da confermare (Matteo): cartella `Desktop/APP/backup-iphone-bucktrail-2026-12-03` (copia parziale, non serve più) → cancellare?

## Struttura (dal grafo)
- Nessun codice nuovo su `main` in questo turno: tutto il codice nuovo è sul ramo `rifiniture-1` (nuovi: `BackTapSetupSheet.swift`, `RescheduleDateSheet.swift`, `DeleteConfirmationAlert.swift`, SchemaV5/Room v5 `AccountOrderConfig`).

## Domani si riparte così
1. Sessione nuova → «riprendiamo». Controllo `rifiniture-3/FINITO` e CARTELLINO di Codex, poi rilancio i test UI toccati (simulatore B) e reinstallo la 2.0 sul telefono di Matteo (stessa ricetta: `CODE_SIGN_ENTITLEMENTS` senza Sign in with Apple, id `com.bucktrail.app`, la 1.0 resta).
2. Dopo l'ok di Matteo sulla 2.0: riunione `rifiniture-1` → `main` (PIANO/DIARIO/DECISIONI/docs), `git worktree remove ../MoneyTracker-rifiniture`, push con il suo ok (include notte-lancio).
3. Poi: S-91 tour (decidere argomenti con Matteo), S-83n, test instabili → Codex; S-90 stress test per ultimo.

## Cose che deve fare Matteo
- [ ] Dopo il meet: provare la 2.0 sul telefono e dire «rifiniture approvate: merge in main».
- [ ] Ok al push su GitHub (56+ commit della notte-lancio + rifiniture).
- [ ] **Lancio:** aprire subito Google Play Console (test chiuso 12 tester × 14 giorni); Apple Developer dal 6/12 (attenzione Individual vs Organization per app finanziarie); poi configurazione Apple/Google/Supabase e App Store Connect (istruzioni da preparare in PER-MATTEO).
- [ ] Commercialista: vendita da privato o P.IVA.
- [ ] S-83q1: raccogliere notifiche vere della banca.
- [ ] Spazio disco: 13 GB liberi, serve fare pulizia (DerivedData vecchi, build Android): dire sì e la faccio.

## Suggerimenti · Rischi
- I cartellini delle imprese dichiarano «tutto verde» anche quando non hanno rilanciato: il capocantiere ricontrolla sempre le classi UI una per una prima del merge.
- Codex si ferma per crediti dopo ~1,5 h: il loop lo rilancia, ma può slittare di ore.
- Disco quasi pieno: le build Xcode possono fallire sotto ~10 GB.
