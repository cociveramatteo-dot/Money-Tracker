# CONSEGNA — 2026-12-10 04:40 (capocantiere Claude, stress test totale)
Stress test 360° eseguito da solo, iOS poi Android (mandato di Matteo). Log completo: `.cantiere/stress-test-2026-12-10.md`.
Corretti: «?» di Movimenti tolto; Annulla import oltre 50.000 righe (iOS+Android); nome conto spezzato a testo accessibile; ordine conti deterministico; PDF Android atomico; S-93f.
Test: iOS 735 unitari + 160 UI (2 instabili a fine run, passano da soli); Android 725 JVM + 72 strumentati; release R8 + lint ok; monkey 35.000 eventi senza crash.
Aperti: (1) StoreKitIntegrationTests/storeKitSessionEndToEnd si blocca 600 s se il progetto sta su Desktop (SKTestSession): si salta con `-skip-testing`; (2) tedesco su Android non provato su emulatore; (3) Commissione Suprema non rieseguita su queste modifiche; (4) reinstallare COCI su iPhone prima del 16/12 (con backup) per avere le correzioni; nulla è stato installato sul telefono.
Da fare da Matteo: provare sul telefono dopo la reinstallazione COCI: Movimenti senza «?», Conti con testo grande, Annulla di un'importazione.
