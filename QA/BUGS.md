# QA / BUGS — missione «app impeccabile»
Gravità: P0 perde/falsa soldi o dati · P1 blocca un flusso o il rilascio · P2 fastidio chiaro · P3 dettaglio.
Ciclo: test che fallisce → fix minimo → test verde → regression test che resta nella suite.

| ID | Gravità | Cosa | Causa | Stato | Test di regressione |
|---|---|---|---|---|---|
| QA-001 | P1 | Nessun `PrivacyInfo.xcprivacy`: l'App Store rifiuta le app che usano API «a motivo richiesto» senza dichiararle (UserDefaults ×54 file, date dei file, spazio disco, uptime) | Mai creato | Fix scritto (`MoneyTracker/PrivacyInfo.xcprivacy`), da verificare in build | `QA/PrivacyManifestTests` |
