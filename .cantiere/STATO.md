# STATO DEL CANTIERE

In turno: capocantiere (Claude Code · Sonnet) dalle 2026-12-07 18:13 — chiusura verso 1.0
Ultimo checkpoint: 2026-12-07 17:33 (checkpoint-2026-12-07-1733, completo, Commissione Suprema approvata senza bloccanti, su redesign-sentiero)
Fase: 2.0 COCI con «Collega avviso» installata e verificata sull’iPhone di Matteo il 2026-12-04 22:16. Saldo a righe, comando Bilancio Sentiero e pulsante di importazione confermati da Matteo. Spese ed entrate via Siri e Tocco posteriore confermati su iPhone. Ricezione bancaria confermata. Specifica del filtro generico aggiornata, ricerca e progetto della memoria personale e del filtro nella §22. S-83 include la memoria di sistema S-83n come grafo logico interno per account. Inventario dei flussi e dei dati da apprendere nella §22.7. Prima correzione filtro e conferma implementata su iOS e Android. Piano di passaggio nella §23. Gestione di consegne, autorizzazioni e conferma ripetuta disponibile su iOS e Android (§23.5), 13 e 20 test mirati verdi. Valuta, identificativi multipli e oscuramento completati su iOS e Android (§23.6). Giroconti manuali unificati su iOS e Android (§23.7), con i pianificati esclusi dalla previsione. Giroconti dalla cassetta disponibili con revisione e riconciliazione su riferimenti qualificati (§23.8). Card Sentiero aggiornata con badge crediti su due righe. Restano altri casi del filtro, prova sui telefoni e poi memoria di sistema S-83n.
Build installata 2026-12-05 11:55: 2.0 COCI da 3c1a332 (build 3), sopra l’app iPhone, con le correzioni della Commissione Suprema. Installazione confermata da CoreDevice. Matteo conferma di aver provato sull’iPhone i casi Conti collegati 1–3 e 11–14 (COCI da 3c1a332), senza segnalare problemi.
2026-12-05 10:23 S-83 iOS: riga del conto verificato compattata nelle bozze normali e nei giroconti. Test UI e verifica delle due catture su simulatore riusciti. Correzione confermata da Matteo sulla COCI installata.
Social: direttive in `SOCIAL/direttive-social.md`; Post-3 «Guida: HOME» approvato come tema, sequenza e impostazione delle slide 2–3; data e grafica finale da confermare. Post-4–12 approvati come tema e sequenza. Intero piano fino al Post-42 approvato da Matteo con copertura dell’app. Archivio permanente locale in `SOCIAL/schermate-app/`.
S-41: competenza mensile delle spese fisse singole in Home, implementata e verificata con la suite BalanceTrailTests e una prova mirata; da collaudare in UI.
S-42: annullamento eliminazione serie e layout Ultimi movimenti verificati in modalità demo su iPhone 18 Pro.
SC-4c: landing pubblicata e verificata su bucktrailapp.com in italiano e inglese. SC-3c: testi approvati, bio aggiornate da Matteo, messaggio fissato per i prossimi post. Matteo conferma anche post fissato e banner YouTube aggiornati; email di lancio rimandata.
SC-9: Post-3–42 in Drive. Post-23–42 esportati e verificati, 103 slide con Bucktrail su 120. I LEGGIMI di Post-39 e 41 segnalano le verifiche prima della pubblicazione.
Android 2026-11-23: B0–B11 completi, parità grafica e stress test fatti (commit fino a 0ec9d96); restano collaudo, commissioni, prove su telefono vero e prova sync reale. Social: post 5–15 (v2) pronti in Drive «Da postare». Android (storico): movimenti locali con data, modifica e pianificazione, migrazione Room verificata. Prossimi flussi locali: categorie e filtri. Supabase rinviato.
Banca (S-60): progetto esecutivo pronto in `.cantiere/progetto-banca.md` (Enable Banking, piano B Salt Edge); esecuzione dopo S-50. S-60t (verifiche commerciali/legali di Matteo) si può fare subito.
Social: calendario e pubblicazione gestiti direttamente da Matteo.
E2E: S-50 chiuso e collaudato (p, u, v, w, x, y) 2026-11-26; interruttore acceso in release iOS e Android. Resta la prova reale di Matteo con account di prova. Prossimo: S-70 → Codex.
E2E 2026-11-26 18:27: S-50u e S-50w collaudati [x] (iOS 187, Android 324, fake 19 verdi). Prossimo: S-50x Brevo.
S-51/S-51d 2026-11-27 12:13: S-51, S-51c, S-51d collaudati [x] (iOS 40, Android 332). S-51f diagnosticato (AsyncRenderer SwiftUI sulla closure del WindowGroup), correzione a Codex; poi S-51b. S-51e aperto.
S-51f e S-51b 2026-11-27 12:53: correzione e prova reale completate [~]. Su iOS 27.2 (24B8117) 12/12 verifiche su Supabase, assenza di nuovi crash e protezione finale disattivata con record preesistenti presenti. Build iOS, 40 test mirati iOS al rilancio e 332 unitari Android verdi. Prossimo: collaudo indipendente. Intermittenza del test t10 registrata in S-51h.
S-51f/S-51b 2026-11-27 13:00: collaudo ok [x] (73/73 test mirati, avvio senza crash). Aperti S-51g, S-51h, S-51e.
S-51g/S-51e/S-51h 2026-11-27 13:26: implementati [~]. Build Debug iOS e Android, 54 test mirati iOS, 334 unitari Android e tre ripetizioni di t10 verdi. Prova Supabase 12/12, protezione finale disattivata e record preesistenti presenti. Prossimo: collaudo indipendente.
S-51g/S-51e/S-51h 2026-11-27 13:34: collaudo ok [x] (iOS 46/46 mirati, t10 3/3, Android 334/334). S-51 chiuso. Prossimo: S-70 → Codex.
S-52b/c 2026-11-27 14:40: implementato [~]. Android 335 unitari verdi. Build iOS e regressione iniziale verificate. Da completare giro iOS finale e collaudo indipendente, poi SQL di S-52s a Matteo.
S-53 2026-11-27 16:30: prova S-50 di Matteo bloccata, attivazione Protezione fallisce sul Supabase vero (0/9 e 4/9). Annullata. Prossimo: S-53a → Codex, poi S-53b Matteo, poi S-70.
S-53a 2026-11-27 17:01: fix backup E2E (percorsi /private/var) [~], 30/30 test E2E. Prossimo: S-53b Matteo riprova da Xcode, poi collaudo, poi S-70.
S-54/S-55/S-56 2026-11-27 18:20: implementati da impresa (Antigravity) [~] su iOS e Android (`04ed36b`, `0f12838`, `3af6702`, `25073ed`). Verifiche iOS (211/211 pre-fix UI, 9/9 mirati + E2EUITests + DemoShowcaseUITests post-fix) e Android (`assembleDebug`, `lintDebug`, `testDebugUnitTest`) verdi; screenshot iOS in `.cantiere/tmp/`. Prossimo: collaudo indipendente.
S-50g2 e S-50z 2026-11-27 20:20: completati da impresa (Antigravity) [~] (`8c0b06e`, `d0dd4e3`). S-50g2: filtro locale su `console` + `requestfailed` in `giro.mjs` (0 errori sul giro reale, 16 errori su console finto iniettato). S-50z: `prova-release-r8.py` eseguito per intero verde (`PROVA R8 S-50z VERDE`). Prossimo: collaudo indipendente.
Checkpoint 2026-11-27 20:37 completo: S-50 chiuso, S-52/53/54/55/56/50z/50g2 chiusi. Prossimo: S-70a/a2/b/e/f → Antigravity. S-71 import → architetto dopo.
S-70 2026-11-27 21:43: collaudo ok [x] S-70a/a2/b/e/f (iOS 226/226 + WhatIfUITests 3/3, Android 350/350). Aperti: S-70d (Matteo: doppio tap su iPhone + approvazione screenshot D-014), S-70h rifiniture.
S-70i 2026-11-27 22:38: implementato da impresa (Antigravity) [~] in `IntentCategoryMenu.swift` + `IntentCategoryMenuTests.swift` (etichette `· Ultima usata` / `· Suggerita` sulla stessa riga, zero ripetizioni, troncamento solo sul nome, 7 lingue). Intero target `MoneyTrackerTests` verde (230/230 Swift Testing, 1 XCTest live-sync skipped). Prossimo: collaudo diff + prova reale `S-70d`.
S-72 2026-11-27 23:54: S-72b/a/d/c/e implementati da impresa (Antigravity) [~] su iOS+Android (`b5407e1`..`d7ccbbf`), `MoneyTrackerTests` 242/242 (53 suite) e Android `assembleDebug`/`testDebugUnitTest` verdi, 46 screenshot `.cantiere/tmp/s72/`. Prossimo: S-70j, poi collaudo indipendente S-72.
S-70j 2026-11-28 00:04: implementato da impresa (Antigravity) [~] `AddMovementIntent` (`Tipo` → `Importo` → `Descrizione` → `Categoria` in `perform()` con etichette minuscole in 7 lingue) + `MoneyTrackerShortcuts` + `AddMovementIntentTests`, `AddExpenseIntent`/`AddIncomeIntent` invariati; intero `MoneyTrackerTests` 247/247 (54 suite) verdi. Prossimo: collaudo S-72 + S-70j e prova reale `S-70d`.
S-72 + S-70j 2026-11-28 00:15: collaudo ok [x] (iOS 247/247, Android 361/361). Corretto ordine categorie in IntentCategoryMenu.collection. Aperti: S-72f (nomi categoria AX-XL), S-70d prova reale Matteo.
S-72f 2026-11-28 00:32: implementato da impresa (Antigravity) [~] su iOS (`StatisticsView.swift`) e Android (`StatisticsScreen.kt`), più test `SentieroStatisticsUITests.testGermanAXXL`. Verificati `MoneyTrackerTests` 247/247 (54 suite, 1 XCTest live-sync skipped), `testGermanAXXL` 1/1, Android `assembleDebug` + `lintDebug` + `testDebugUnitTest --rerun` 361/361 verdi, screenshot `de-axxl` in `.cantiere/tmp/s72f/`. Prossimo: collaudo indipendente `S-72f`.
S-70k 2026-11-28 00:43: implementato da impresa (Antigravity) [~] (`IntentCategoryMenu.movementChoices` senza `recentOfType`, `@IntentParameterDependency` in `IntentCategoryChoiceQuery`, `AddMovementIntentTests` aggiornati). `MoneyTrackerTests` 249/249 (54 suite, 1 XCTest live-sync skipped) verdi. Prossimo: collaudo diff + prova reale `S-70d`.
S-73 2026-11-28 00:53: diagnosi architetto. La fissa del 12/12 è pianificata (giusta); in Conti sbaglia la «→»/«A conti fatti» (futureBalance su tutti i mesi, Home usa S-41). Stesso su Android. Prossimo: S-73q Matteo (conferma + approva DECISIONI S-73), poi S-73a/b → Antigravity.
S-73a..e 2026-11-28 02:03: implementati da impresa (Antigravity) [~] (`1afbe71`, `64005ac`, `1806a3d`, `90e76a3` + `S-73e`): Conti e What-If esclusi allineati alla Home su iOS e Android; regola data futura ⇒ pianificato (opzione B) + regola Home estesa + swipe su futuri fatti; preservato `isDone` su modifica fissa effettuata. `MoneyTrackerTests` 255/255 (55 suite), `FutureTransactionPlannedUITests` 2/2, Android `assembleDebug`/`lintDebug`/`testDebugUnitTest` 366/366 verdi; screenshot in `.cantiere/tmp/s73/`. Prossimo: collaudo indipendente.
S-80 2026-11-28 01:51: progetto spese divise e rimborsi (architetto) in `.cantiere/progetto-split-rimborsi.md`, task S-80 in PIANO, dopo Sentiero su ramo `feature-split`. Aspetta Matteo: S-80q.
S-73 2026-11-28 02:25: collaudo ok [x] S-73a..e (iOS 255/255 + UI 2/2, Android 366/366). Aperto S-73f (proposta, non urgente).
S-70h + S-73f 2026-11-28 03:04: implementati da impresa (Antigravity · Gemini 4 Hydrogen) [~] (`3014da4` S-70h + commit S-73f): placeholder What-If `"0"` iOS/Android + `fetchCount` in `AddTransactionView`; segnalazione «Da confermare» in Home e Movimenti (ambra Sentiero, conferma 1-tap/swipe, 7 lingue, calcoli invariati). Verificati iOS `MoneyTrackerTests` 257/257 (57 suite, 1 skip) + `OverduePlannedUITests` light/dark, Android `assembleDebug`/`lintDebug`/`testDebugUnitTest` 367/367 + `OverduePlannedUiTest` light/dark; screenshot in `.cantiere/tmp/s73f/`. Prossimo: collaudo indipendente + ok visivo di Matteo su `.cantiere/tmp/s73f/`.
39: S-73g 2026-11-28 10:25: rifinitura card «Da confermare» completata da impresa (Antigravity · Gemini 4 Hydrogen) [~] su iOS e Android (pulsante solo icona ✓ 44pt/48dp, riga secondaria su 1 riga con data sempre visibile, bordo ambra identico in Home e Movimenti iOS, icona categoria, esclusi conti archiviati, ja `確認待ち`). Verificati `MoneyTrackerTests` 258/258 (57 suite, 1 skip live) + `OverduePlannedUITests` 2/2 light (it L + de XL) e 1/1 dark; Android `assembleDebug`/`lintDebug`/`testDebugUnitTest` 368/368 + `OverduePlannedUiTest` light/dark; screenshot in `.cantiere/tmp/s73g/`. Prossimo: ok grafico Matteo + collaudo diff S-73g.
S-71/S-81/S-82 2026-11-29 12:33: progetti dell'architetto pronti (`progetto-s71-import.md`, `progetto-s81-valute.md`, `progetto-s82-archivio.md`). Ordine consigliato S-71 → S-80 → S-81 → S-82; una versione di schema per funzione (DECISIONI 2026-11-29). Aspettano Matteo: S-71q, S-81q, S-82q.

S-80m 2026-11-29 13:04: mockup spese divise completati da impresa (Antigravity · Gemini) [~] sul ramo `feature-split` — 20 PNG chiaro/scuro + `LEGGIMI.md` in `.cantiere/tmp/s80/mockup/` (esempio coerente cena 80 € in 3), ispezionati a vista; voce ⏳ in `APPROVAZIONI.md`. Nessun codice toccato. Approvato da Matteo 2026-11-29 13:45: i mockup sono il riferimento vincolante per S-80i/j/k/n.

S-80a 2026-11-29 14:21: logica pura `SplitMath` + `SplitIndex` + 28 vettori condivisi + `SplitMathTests` (1000 casi seme fisso I2–I4, I7, I9 + riscontro mockup S-80m) completata da impresa (Antigravity · Gemini) [~] sul ramo `feature-split`. Intero target `MoneyTrackerTests` 272/272 (62 suite, 1 skip live) verde, nessun file protetto o test esistente toccato. Prossimo: S-80b → Antigravity (e collaudo diff S-80a).

S-80a1 + S-80b 2026-11-29 14:36: completati da impresa (Antigravity · Gemini) [~] sul ramo `feature-split` con push. S-80a1 (`01c0452`): 4 correzioni collaudo `SplitMath` + V29/V30 in `split-vectors.json` + test 50/51 e I2 non tautologico (`MoneyTrackerTests` 273/273). S-80b: `Split`/`SplitPayment`/`SplitSnapshotAdapter` + `SchemaV4` lightweight (V1/V2/V3 intatti) + `MoneyTrackerApp`/`E2EUITestHarness` + `clearLocalStore` + `SplitPersistenceTests` su disco (`MoneyTrackerTests` 278/278 in 63 suite, 1 skip live). Rilievo aperto in CONSEGNA: `Intents/AddExpenseIntent.swift:18` non toccato per vincolo ma va allineato a `SchemaV4` (CoreData 134506 sullo store App Group). Prossimo: collaudo S-80a1 + S-80b, poi S-80c.

S-80c 2026-11-29 15:02: Android logica pura `SplitMath.kt`/`SplitIndex.kt` + Room v4 (`SplitEntity`, `SplitPaymentEntity`, DAO, `clearLocalData`, `Migration3To4`, `schemas/4.json`) + copia identica dei 30 vettori (`cmp` 0 diff) + `SplitMathTest`/`Migration3To4Test`/`Migration3To4InstrumentedTest` (`MigrationTestHelper`) completati da impresa (Antigravity · Gemini) [~] su `feature-split` con push. `./gradlew assembleDebug lintDebug testDebugUnitTest compileDebugAndroidTestKotlin` verde (380 test in 67 suite, 0 errori). Prossimo: collaudo S-80c, poi S-80d.

S-80g 2026-11-29 15:19: consumatori iOS (`SplitIndexCache` a impronta caso 52, `SplitPreferences`, `SplitConsumers`, Statistiche, Budget + `NotificationManager.checkBudgets`, Totali Movimenti + intestazioni giornaliere, Fisse del mese, Abitudini, Previsioni Home hero «+X da recuperare» / Conti / E se, impostazione `splits.includeInForecast` in `SettingsView`, 5 chiavi × 7 lingue, `SplitConsumersTests` golden demo I5 + I6 + cache + tutti i consumatori) completati da impresa (Antigravity · Gemini) [~] su `feature-split` con push. Intero target `MoneyTrackerTests` senza `-only-testing` su iPhone 18 Pro verde (287/287 in 64 suite, 1 skip live), 0 file protetti o test esistenti toccati. Prossimo: collaudo S-80g, poi S-80c1 / S-80h.

S-80c1 2026-11-29 15:32: Android indice `splits(expenseTransactionId)` reso NON unico per caso 51 (`Entities.kt`, `Migrations.kt`, `4.json` rigenerato, `Migration3To4Test.kt` con due righe sulla stessa spesa accettate, `.cantiere/progetto-split-rimborsi.md` §3.2 corretto) + validazione UUID canonico in `SplitMath.kt` (lasciate annotate le 2 minori non banali `Currency.defaultFractionDigits` e case-folding); completato da impresa (Antigravity · Gemini) [~] su `feature-split` con push. `./gradlew assembleDebug lintDebug testDebugUnitTest` verde (380 test in 67 suite, 0 errori), 0 file iOS/UI/sync toccati. Prossimo: collaudo diff S-80c1, poi S-80h / S-80d.

**Mappa reparti (2026-11-30 23:07):** `../MoneyTracker-s88` · `s88-split-v2` · S-88 · subagenti Claude · fatto, da collaudare · `../MoneyTracker-prova` · `prova-tutto` @7122bf1 · versione di prova · Matteo.
Reparti: nessuno aperto. S-94 e S-95 pubblicati e approvati da Matteo (2026-12-01 18:20).

Mappa reparti 2026-12-01 23:55: ../MoneyTracker-notte · ramo notte-lancio · notte S-89i→S-89→S-92→S-83→S-93→rifiniture · Antigravity (agy -p, script notte.sh, stop 09:00) · in corso. Collaudo e riunione al mattino.

Mappa reparti 2026-12-02 09:40: ../MoneyTracker-rifiniture · ramo rifiniture-1 · R-01..R-14 · Antigravity (loop.sh, nessun orario) · da lanciare. notte-lancio unito in main (314b7eb), non pushato; worktree ../MoneyTracker-notte da rimuovere al push.
Mappa reparti 2026-12-02 09:55: ../MoneyTracker-rifiniture · rifiniture-1 · R-00a/b, R-01..R-14 · Antigravity (loop.sh, lanciato 09:52) · IN CORSO. Controllare AVANZAMENTO.md e FINITO.
Mappa reparti 2026-12-02 13:05: ../MoneyTracker-demo · ramo demo-presentazione @c4abb36 (main prima della notte, senza login Apple/Google) · build per il meet startup del 3/12 · Claude Code · build Release ok, da installare sul telefono di Matteo.
Mappa reparti 2026-12-03 01:20: ../MoneyTracker-rifiniture · rifiniture-1 · R-20…R-28 (correzioni di Matteo) · Codex (loop-codex-3.sh, lanciato 00:55) · IN CORSO, FINITO in .cantiere/tmp/rifiniture-3/ · ../MoneyTracker-demo · demo-presentazione @c4abb36 · build del meet 3/12 · da tenere fino a dopo il meet.
Mappa reparti 2026-12-03 07:40: nessun reparto aperto. rifiniture-1 unito in main (1efba0d) e pushato; worktree rifiniture e demo rimossi. Rami tenuti: demo-presentazione (build del meet 3/12), stress-1-wip (lavoro non finito di Codex), feature-import.

2026-12-03 15:59: lancio rimandato a data indefinita; voci di pubblicazione in `.cantiere/ARCHIVIO-PUBBLICAZIONE.md` (non riproporle).
2026-12-03 16:02: social e landing in pausa; notifiche banca (S-83) da fare; stress test totale solo quando lo dice Matteo.

2026-12-03 17:31: S-83 Automazioni iOS, 4 UI + 15 unit verdi; build «2.0 COCI» pronta sul Mac, anteprime dei due modelli aperte in Comandi sul simulatore. Prossimo: autorizzazione di Matteo e installazione sopra l’app.

2026-12-03 17:36: «2.0 COCI» con Automazioni installata sopra Bucktrail sullo stesso iPhone, tramite `installa-coci.sh` e con via di Matteo. `devicectl` conferma `com.bucktrail.app` 2.0 (build 3).

2026-12-03 18:09: S-83 rifinitura Automazioni completata sul Mac, test UI italiano e Release COCI verdi.

2026-12-03 18:14: rifinitura S-83 da `4da4f06` installata con lo script COCI sopra Bucktrail sullo stesso iPhone. Il dispositivo conferma 2.0 build 3.

2026-12-03 20:59: S-83siri, segnalazione su campi incompleti via Siri registrata. In attesa dell’esempio di Matteo.

2026-12-03 21:22: S-83siri [~], dialoghi guidati per spese ed entrate e saldo conti a elenco completati. Release 2.0 COCI firmata sul Mac, pronta per installazione al via di Matteo. Prova vocale su iPhone aperta.

2026-12-04 01:30: S-83siri installata sopra Bucktrail da `ad658c7` con `installa-coci.sh`. Verificata sul dispositivo 2.0 build 3. Prova vocale sul telefono aperta.

2026-12-04 14:46: Siri su iPhone comprime il saldo in un paragrafo. Scheda a righe completata; Release 2.0 COCI firmata. Restano installazione al via di Matteo e prova visiva su Siri.

2026-12-04 14:54: 2.0 COCI da `f95713c` installata sopra Bucktrail con `installa-coci.sh`. Verificata sul dispositivo 2.0 build 3. Resta verifica visiva della scheda Siri.

2026-12-04 15:01: 2.0 COCI installata sopra Bucktrail con installa-coci.sh e confermata su iPhone 2.0 build 3. Resta la prova della nuova frase del saldo.

2026-12-04 15:03: Siri offre ancora Wallet con la nuova frase. Pronta la prova del comando personale Bilancio Sentiero sull’iPhone.

2026-12-04 15:08: Matteo conferma la prova Siri del comando Bilancio Sentiero su iPhone.

2026-12-04 15:20: 2.0 COCI installata sopra Bucktrail con pulsante Bilancio Sentiero e confermata 2.0 build 3 su iPhone.
2026-12-04 23:10: S-80hero [~] completato da impresa (Antigravity · Gemini 4 Neon) su iOS e Android: badge «Da recuperare» della card Sentiero interamente cliccabile (apre Movimenti → Da rimborsare → Aperti via callback «Vedi tutti») e visibile per ogni credito aperto residuo > 0 anche con «Includi nelle previsioni» OFF, senza saldo atteso ridondante. Verifiche: iOS 20/20 (6 unit + 9 SplitConsumers + 5 UI), Android assembleDebug/lintDebug + 8/8 unit mirati + 4/4 Compose UI su Bucktrail_API_36, grafo aggiornato. Da collaudare.
2026-12-04 23:32: S-80lock [~] rifinito e verificato da impresa (Antigravity · Gemini 4 Neon): aggiunto `accessibilityViewIsModal` sulla privacy window iOS e corretto contrasto pulsante «Sblocca» in tema scuro (verifica visiva chiaro/scuro OK); iOS `AppLockStateTests` 6/6 (toggle Impostazioni live + privacy window sopra `.sheet`), Android `assembleDebug`/`lintDebug`/`compileDebugAndroidTestKotlin`/test mirati verdi, grafo aggiornato. Passaggio unico a Codex per collaudo diff S-80hero + S-80lock, integrazione in 2.0 COCI e prove su telefono per Matteo.

2026-12-05 10:35 · Mappa reparti: nessun worktree aperto. Conti collegati iOS e Android integrati tramite commit equivalenti. Checkpoint completo per riunione in main.
2026-12-05 11:36 · Commissione Suprema completata da impresa (Antigravity · Gemini 4 Neon) riprendendo i 4 rami di Codex (`commissione-ios`, `commissione-privacy`, `commissione-android`, `commissione-transfer`): tutti riuniti su `redesign-sentiero` e `main`, 3 worktree temporanei rimossi, 5 fix aggiuntivi di parità/integrità (regex `operationText` iOS con `memo`/`motif`, `AccountBalanceCache.invalidateAll()` su giroconto bancario iOS, blocco conflitto regole verificate sullo stesso suffisso iOS, campo importo vuoto su `needsAmountReview` iOS, distinzione avviso ambiguo su Android). Verdetto 6/6 giudici a 10/10. Verifiche: iOS 51/51 unit mirati (10 suite, incluse stress) + 10/10 `AppLockStateTests` su iPad (multi-scena) + 5/5 UI su `iPhone 18 Pro B`; Android `assembleDebug`/`lintDebug` (0 errori) + 640/640 unit (3 skipped) + 8/8 strumentali su `Bucktrail_API_36`; `docs/MoneyTracker.md`+PDF e grafo (`14.102` nodi, `33.529` relazioni) aggiornati; push e backup Drive. Mappa reparti: nessun worktree aperto.

**Mappa reparti (2026-12-06 17:30):** nessun worktree aperto; `s-83c-conti` unito in `redesign-sentiero` (65baa54) e rimosso.

**Mappa reparti (2026-12-06 19:26):** ../MoneyTracker-s83c1 · s83c1 · S-83c1 · Codex · in corso · ../MoneyTracker-s83f0 · s83f0 · S-83f0 · Copilot · in corso · ../MoneyTracker-s83u0 · s83u0 · S-83u0 · Antigravity · in corso · ../MoneyTracker-s83n1 · s83n1 · S-83n1 · Antigravity · in corso · ../MoneyTracker-s83n2 · s83n2 · S-83n2 · Codex · parte da sola dopo lo schema di n1. Runner: .cantiere/strumenti/impresa.sh (riparte da solo dopo fine crediti). Avanzamento: .cantiere/tmp/s83-avanzamento.md.

**Mappa reparti (2026-12-07 01:50):** riunione S-83 fatta: c1, f0, n1, n2 uniti in `redesign-sentiero` (non su main, non su iPhone, non pushato). Worktree s83c1/s83f0/s83n1/s83n2 rimossi; s83u0 resta ramo (PNG mockup). Nessun reparto aperto. Prossimo: S-83n3 (correzioni memoria) → Codex.

**Mappa reparti (2026-12-07 02:07):** nessun reparto aperto. S-83n3 chiuso in `redesign-sentiero` (non su main, non su iPhone, non pushato). Prossimo: S-83n4 (bassa) → Codex.

**Mappa reparti (2026-12-07 02:41):** nessuna cartella clonata attiva. S-83n4 unito in redesign-sentiero (dfc3317) e collaudato.
Ultimo checkpoint: 2026-12-07 17:33 (checkpoint-2026-12-07-1733, completo, Commissione Suprema approvata senza bloccanti, su redesign-sentiero)
**Mappa reparti (2026-12-07 12:20):** dopo il crash del Mac (8 GB) le 4 imprese dell'ondata 2 NON girano più insieme: coda una alla volta (.cantiere/tmp/coda.sh). ../MoneyTracker-s93 (Codex, 1° in coda) · ../MoneyTracker-s91u (Antigravity, 2°) · ../MoneyTracker-s83w (Antigravity, 3°) · ../MoneyTracker-s83f1 (lavoro a metà, ultimo).
**Mappa reparti (2026-12-07 17:35):** nessuna cartella clonata aperta. Tutto l'ondata 2 di S-83 unito in redesign-sentiero.

## Mappa dei reparti (2026-12-07 18:13)
| Cartella | Ramo | Task | Esecutore | Stato |
|---|---|---|---|---|
| ../MoneyTracker-chiusura1 | chiusura1 | spezzare file grandi iOS/Android, test 50 ms, markConfirmed atomico, cancellazione memoria transazionale | Antigravity (via impresa.sh, si rilancia da solo) | in corso dalle 18:12, log .cantiere/tmp/impresa-chiusura1.log |
| (principale, sola lettura) | redesign-sentiero | riconciliazione dei 17 task [~] | collaudatore (Sonnet) | in corso, report .cantiere/tmp/riconciliazione-piano.md |
Regola: una sola build/simulatore alla volta (Mac 8 GB). Codex non c'è più.
