# QA / STATO — missione «app impeccabile» (iniziata 2026-12-10 22:12)
Brief: prompt di Matteo del 10/12 sera (fasi 0–7). Autonomia totale; Matteo dorme. Risvegli programmati 11/12 alle 3:01 e 8:01 (cron di sessione: valgono solo se la sessione resta aperta).
Regole: ciclo test che fallisce → fix minimo → test verde; niente schema dati senza migrazione provata; niente install sui telefoni senza backup di Matteo; nessuna funzione tolta/nascosta. iOS prima; bug di calcolo verificati anche su Android.
Strumenti non disponibili: swiftlint (non installato), Instruments da riga di comando (uso misure XCTest/ContinuousClock).

## Fase corrente
FASE 0 (baseline) quasi chiusa → FASE 2 (simulatore nel tempo scritto, da far girare) → poi 1, 3, 4, 5, 6, 7.

## Fatto
- Baseline test unitari lanciata (QA/log/baseline-unit.log). Suite esistente: 747 test, 155 file.
- Scansioni statiche: 0 TODO/FIXME; importi in Decimal ovunque (Double solo nella migrazione legacy e in Intent vocale); `try!` solo su regex costanti; protezione file presente; Swift 6.
- QA-001 (P1): mancava PrivacyInfo.xcprivacy → creato + test (da verificare in build).
- MoneyTrackerTests/QA/TimeSimulationTests.swift scritto (7 profili 1 giorno→5 anni, 6 invarianti indipendenti), da lanciare.

## Prossimo passo
1) Quando baseline finita: leggere esito, scrivere QA/BASELINE.md. 2) Lanciare QA/TimeSimulationTests e QA/PrivacyManifestTests. 3) Fase 1: audit import (encoding/BOM/duplicati/atomicità), ricorrenze 29-31, StoreKit orologio.
