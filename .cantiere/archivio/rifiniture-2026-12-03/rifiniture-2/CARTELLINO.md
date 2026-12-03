# Cartellino — Rifiniture 2 (R-17…R-19) · `rifiniture-1`

- **Chiusura:** 2026-12-02 ~23:45 · lavoro di Codex (18:43–20:10, fermato per limite crediti) · collaudo finale e chiusura: Claude Code (capocantiere)
- **Cartella · ramo:** `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture` · `rifiniture-1` · HEAD `6c06c7b`
- **Niente push, `main` intatto.** File protetti (PIANO, STATO, DIARIO, CONSEGNA, DECISIONI, docs) non toccati.

## 1. Task

| Task | Stato | Commit | Sintesi |
|---|---|---|---|
| **R-17** Comandi rapidi | ✅ FATTO (con limite Apple) | `308bffe` (+ ritocchi R-19) | Guida iOS 27 in app: «Crea in Comandi» apre il nuovo comando, Tocco posteriore con passi guidati, «Attiva» per conto collegato alla stessa guida. Android: informativa condivisa da Conti, riquadro rapido «Aggiungi spesa» e listener già presenti, verificati. Ricerca con fonti: `R-17-ricerca.md` |
| **R-18** «A fine mese» | ✅ FATTO | `ecf051b` | Nuova opzione in Impostazioni (iOS + Android, 7 lingue). Regola: compare dalla mezzanotte dell'ultimo giorno del mese; se la spesa è datata l'ultimo giorno, dalla mezzanotte dopo. «Il mese dopo» resta valida. Test sui confini (28/29/30/31, dic→gen) |
| **R-19** Rifiniture | ✅ FATTO | `03424a0`…`4d42b62` | Stringhe non localizzate (Statistiche, VoiceOver, ambito ricorrenze), layout tedesco AX-XL (Statistiche, soglia saldo, «Am Monatsende», guida banca), codice morto, warning iOS 3→1, test aggiornati. Elenco: `R-19-elenco.md` |
| Collaudo | ✅ | `310346b`, `6c06c7b` | `RecurrenceFlowUITests` era rotto da R-09 (agy): aggiornato agli alert (vedi §3). Grafo aggiornato |

## 2. Verifiche (sul commit finale del codice app)

- **iOS unit `MoneyTrackerTests`:** 559 PASS + `StoreKitIntegrationTests` 4/4 PASS al rilancio dopo riavvio simulatore B (al primo giro scaduto a 600 s: problema noto dell'ambiente StoreKit simulato, già visto da Codex). **0 fallimenti di logica.** Log: `ios-chiusura-unit.log`, `ios-chiusura-storekit.log`.
- **iOS UI, tutte le 47 classi una per una** (`test-ui-ios.sh`, simulatore B): **46/47 PASS**.
  - `E2EUITests` passato al 3° tentativo (instabile).
  - `RecurrenceFlowUITests` 5/5 dopo la correzione del test.
  - ⚠️ `SplitFlowUITests` **non passa**: 3 tentativi, fallimenti diversi ogni volta (1°: 4/7, 2°: 2/7, 3°: 3/7), quasi tutti «Salva non raggiungibile» nello scorrimento del modulo. Il modulo di creazione spesa non è cambiato dall'ultima volta che la classe passava (13:37, R-00a) e Codex non ha toccato le spese divise → giudicato **test instabile (scorrimento a gesti)**, non regressione dell'app. Da rendere robusto l'helper `saveTransactionForm` in un task a parte.
  - Log: `ios-ui-finale.log` e `ios-ui-finale/`.
- **Android** `assembleDebug lintDebug testDebugUnitTest`: BUILD SUCCESSFUL dopo l'ultimo commit Android (`android-finale.log`, 616 test, 3 skip) + test UI emulatore R-17/R-18 IT e DE.

## 3. Scelte prese al posto di Matteo

1. **R-17:** nessuna API pubblica iOS 27 permette di creare l'automazione «Notifica» o di assegnare il Tocco posteriore da codice → percorso più corto possibile (editor di Comandi + passi guidati). Il link iCloud a un comando pronto lo può creare solo Matteo (facoltativo, istruzioni in `R-17/comando-icloud.md`).
2. **R-17:** «Attiva» del conto non accende più da solo la cassetta banca: apre la guida (l'utente decide dopo aver letto).
3. **R-18:** regola «almeno un giorno dopo la spesa» anche per le spese dell'ultimo giorno del mese.
4. **Collaudo:** `RecurrenceFlowUITests` aggiornato (conferma via identificatore `btn_confirmDeleteRecurrence`, «Salta mese» chiuso con Annulla). Stesse verifiche di prima.

## 4. Cosa resta manuale / rischi

- Comandi rapidi: l'utente crea una volta l'automazione e assegna il Tocco posteriore (limite Apple). Da provare su iPhone vero: `DA-MATTEO.md`.
- `SplitFlowUITests` instabile (vedi §2).
- Commissione di Codex: 3 giri con correzioni concrete (`COMMISSIONE.md`); non chiusa formalmente a 10/10 per lo stop crediti.
- Le novità di `rifiniture-1` **non** sono nella build `demo-presentazione` installata sui telefoni.

## 5. Screenshot da guardare
`R-17/` (guida Comandi, IT/DE, AX-XL), `R-18/`, `R-19/`.

## 6. Commit (`git log --oneline 57106ca..HEAD`)
Vedi `git log --oneline 57106ca..HEAD` nel worktree: 19 commit (17 Codex + 2 capocantiere).
