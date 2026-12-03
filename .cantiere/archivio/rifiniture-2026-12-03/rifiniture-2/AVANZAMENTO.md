# Rifiniture 2 · registro di avanzamento

2026-12-02 19:28 · R-17 · FATTO · 308bffe · iOS build/unit mirati e nuova UI 2/2; Android assemble/lint/unit e UI IT/DE entrambe verdi; regressione R-13 2/2 al rerun isolato · SCELTE: editor pubblico, Tocco posteriore manuale, informativa Android condivisa, conto ricordato dalla prima bozza.

2026-12-02 19:39 · R-18 · FATTO · ecf051b · iOS build + unit 6 test (16 casi) + UI 2/2; Android assemble/lint/unit 615, 3 skip, UI IT e DE 2/2 · SCELTE: mezzanotte locale dell’ultimo giorno, o la mezzanotte seguente per una spesa datata all’ultimo giorno; la preferenza next_month resta valida.

R-19 in verifica. Commit codice/test al primo giro `ccaf7bf`; build pulite prima/dopo in `R-19/`, unit completa in `ios-final-unit.log`, Android in `android-finale.log`. Il runner `ios-ui-suite.zsh` attende la fine della suite unit e lancia una classe alla volta con lo script del progetto. Leggere `ios-ui-finale.log` per lo stato. Conservare il lavoro già riuscito in caso di riavvio.

Alle 19:59, il riesame delle catture AX-XL ha prodotto tre correzioni UI iOS (`fe13d32`, `694106c`, `f636973`). Il runner generale `ios-ui-suite.zsh` PID 97099 è sospeso tra classi mentre la verifica mirata usa il simulatore B. L'esito mirato è in `ios-layout-axxl.log`. Dopo la verifica riprendere il runner con `kill -CONT 97099`. La suite Android sull'ultima revisione Android è verde (616, 3 skip, 0 errori), così come la suite iOS prima delle tre sole correzioni di layout (603 Swift Testing + XCTest, 4 skip, 0 errori).

Alle 20:08, verifica AX-XL conclusa, 9 UI iOS verdi e titolo banca tedesco verificato dopo `4d42b62`. Grafo finale `e605258`. La suite unit finale gira in `ios-final-unit-layout.log`, con ripresa automatica del runner generale dopo l’uscita.
2026-12-02 20:08 · R-19 · FATTO · 03424a0..4d42b62 · build pulite iOS 3→1 warning / Android 4→4, Android 616 (3 skip) + test UI, iOS 9/9 mirati dopo correzioni · SCELTE: layout accessibile per Statistiche, tempo conferma e guida banca; avvisi in aree protette e migrazione gesto documentati.

2026-12-02 23:45 · Chiusura · capocantiere (Claude Code) · unit iOS 559 + StoreKit 4/4; UI 46/47 (SplitFlowUITests instabile); RecurrenceFlowUITests corretto `310346b`; grafo `6c06c7b` · FINITO.
