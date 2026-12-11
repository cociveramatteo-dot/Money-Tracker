# QA / STATO — missione «app impeccabile» (iniziata 2026-12-10 22:12)
Brief: prompt di Matteo del 10/12 sera (fasi 0–7). Autonomia totale; Matteo dorme. Risvegli programmati 11/12 alle 3:01 e 8:01 (cron di sessione: valgono solo se la sessione resta aperta).
Regole: ciclo test che fallisce → fix minimo → test verde; niente schema dati senza migrazione provata; niente install sui telefoni senza backup di Matteo; nessuna funzione tolta/nascosta. iOS prima; bug di calcolo verificati anche su Android.
Strumenti non disponibili: swiftlint (non installato), Instruments da riga di comando (uso misure XCTest/ContinuousClock).

## Fase corrente (11/12 10:58: MISSIONE COMPLETATA — iPad 35/35, Fase 7 3/3, Release 0 warning, docs v3.50. Sotto la storia: 11/12 02:50: Fase 6 scimmia 3/3 verde, 1.250 azioni, 0 crash; intestazioni a testo gigante corrette e verdi; resta iPad 21/35, Fase 7, Release, doc, checkpoint)
Fasi 0, 2, 5(parziale), 3(misure) fatte. In corso: FASE 4 (matrice screenshot 4 dispositivi: `QA/matrix.sh`, esito in QA/log/matrix-summary.log, immagini in QA/shots/<dispositivo>/) e suite unitaria Android (QA/log/android-unit-1.log). Poi FASE 6 (scimmia: MonkeyUITests, da lanciare), FASE 7 (persone), poi checkpoint con Commissione Suprema.

## Fatto (con commit)
- Baseline test: 744 test, 743 verdi; 1 KO ambientale noto (StoreKitIntegrationTests, SKTestSession blocca 600 s: già documentato il 10/12, non è codice). Da escludere con `-skip-testing:MoneyTrackerTests/StoreKitIntegrationTests`.
- QA-001 (P1) PrivacyInfo.xcprivacy creato + test. QA-002 (P2) import CSV Windows-1252, test fallisce senza fix. QA-004 (P2) arrotondamento unico half-up iOS+Android (1.000 incoerenze su 20.000 prima, 0 dopo). QA-003/005/006 P3 documentati.
- Fase 2: `MoneyTrackerTests/QA/TimeSimulationTests.swift`: 7 profili (1 giorno → 5 anni, 30k+ movimenti), 6 invarianti indipendenti, prova dei guasti iniettati (18 segnalazioni attese). Verde. Il tempo era già iniettabile (`now:`), nessun refactor.
- Fase 3: `ScalingTimingTests` e `PerformanceUITests`. Impronta Home: 140 ms @10k, 660 ms @50k movimenti (Mac); NON corretta per rischio di numeri non aggiornati → rischio residuo/proposta in REPORT.
- Fase 5: nessun token in UserDefaults, protezione file ok, nessun log con importi, try! solo su regex costanti.

## Note operative
- Simulatori temporanei creati: QA-SE, QA-ProMax, QA-iPad (da cancellare a fine lavoro con `xcrun simctl delete`).
- UI test: usare `.cantiere/strumenti/test-ui-ios.sh` (simulatore pulito); i valori QA-PERF si leggono dagli allegati xcresult (`xcresulttool export attachments`).
- Non lanciare due xcodebuild insieme.

## Prossimo passo
1) Guardare gli screenshot (fogli di confronto con PIL) e correggere difetti visivi. 2) Lanciare MonkeyUITests (3 test). 3) Fase 7. 4) Build Release senza warning, `docs/MoneyTracker.md` v3.50 + PDF, checkpoint, Commissione Suprema, cartellino.
