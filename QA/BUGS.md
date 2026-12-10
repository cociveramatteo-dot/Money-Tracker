# QA / BUGS — missione «app impeccabile»
Gravità: P0 perde/falsa soldi o dati · P1 blocca un flusso o il rilascio · P2 fastidio chiaro · P3 dettaglio.
Ciclo: test che fallisce → fix minimo → test verde → regression test che resta nella suite.

| ID | Gravità | Cosa | Causa | Stato | Test di regressione |
|---|---|---|---|---|---|
| QA-001 | P1 | Nessun `PrivacyInfo.xcprivacy`: l'App Store rifiuta le app che usano API «a motivo richiesto» senza dichiararle (UserDefaults ×54 file, date dei file, spazio disco, uptime) | Mai creato | Fix scritto (`MoneyTracker/PrivacyInfo.xcprivacy`), da verificare in build | `QA/PrivacyManifestTests` |
| QA-002 | P2 | Un CSV salvato da Excel su Windows (Windows-1252) con una lettera accentata veniva rifiutato come «file illeggibile» | Il lettore accettava solo UTF-8 | Fix scritto (`ImportReader.legacyCSVText`: solo CSV, mai JSON, mai file con byte NUL), da verificare | `QA/ImportEncodingTests` (4 test) |
| QA-003 | P3 | Ricorrenze: con un fuso orario a UTC+13 o più (Nuova Zelanda, Fiji) il mezzogiorno di Roma cade a mezzanotte del giorno dopo, quindi l'ancora di una serie può spostarsi di un giorno | `RecurrenceCalculator` usa il fuso corrente del telefono | Rischio accettato e documentato (richiederebbe di salvare il fuso nella serie = cambio dati). Entrambe le piattaforme coinvolte | — |
