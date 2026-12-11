# QA / BUGS — missione «app impeccabile»
Gravità: P0 perde/falsa soldi o dati · P1 blocca un flusso o il rilascio · P2 fastidio chiaro · P3 dettaglio.
Ciclo: test che fallisce → fix minimo → test verde → regression test che resta nella suite.

| ID | Gravità | Cosa | Causa | Stato | Test di regressione |
|---|---|---|---|---|---|
| QA-001 | P1 | Nessun `PrivacyInfo.xcprivacy`: l'App Store rifiuta le app che usano API «a motivo richiesto» senza dichiararle (UserDefaults ×54 file, date dei file, spazio disco, uptime) | Mai creato | Fix scritto (`MoneyTracker/PrivacyInfo.xcprivacy`), da verificare in build | `QA/PrivacyManifestTests` |
| QA-002 | P2 | Un CSV salvato da Excel su Windows (Windows-1252) con una lettera accentata veniva rifiutato come «file illeggibile» | Il lettore accettava solo UTF-8 | Fix scritto (`ImportReader.legacyCSVText`: solo CSV, mai JSON, mai file con byte NUL), da verificare | `QA/ImportEncodingTests` (4 test) |
| QA-003 | P3 | Ricorrenze: con un fuso orario a UTC+13 o più (Nuova Zelanda, Fiji) il mezzogiorno di Roma cade a mezzanotte del giorno dopo, quindi l'ancora di una serie può spostarsi di un giorno | `RecurrenceCalculator` usa il fuso corrente del telefono | Rischio accettato e documentato (richiederebbe di salvare il fuso nella serie = cambio dati). Entrambe le piattaforme coinvolte | — |
| QA-004 | P2 | Arrotondamento incoerente: importo dettato a Siri (`%.2f`, «al pari») ≠ importo digitato («da 5 in su»): 0,125 → 0,12 contro 0,13; visualizzazione di medie e percentuali anch'essa «al pari» (12,5% → 12%) | Tre regole diverse in tre punti | Corretto iOS+Android: una sola regola half-up | iOS `QA/MoneyRoundingTests` (3+2), Android `DisplayRoundingTest` (2). Verificato che falliscono senza il fix |
| QA-005 | P3 | `Descrizione` duplicata (stesso valore) in 6 `Localizable.strings` | Copia/incolla | Noto, innocuo (stesso valore), non toccato | — |
| QA-006 | P3 | Budget: percentuale nella riga budget è troncata (`Int(pct*100)`: 99,9% → 99%), nella card è arrotondata | Scelta voluta per non mostrare 100% quando il budget non è esaurito | Lasciato com'è, documentato | — |
| QA-007 | P3 | Titolo «Nuovo movimento» a testo normale poteva troncarsi nell'intestazione | Spazio dell'intestazione | Verificato a vista nella matrice (l'etichetta di accessibilità resta intera) | — |
| QA-008 | P2 | A testo gigante «PDF» (Statistiche) andava a capo lettera per lettera e le icone di Pianifica/Conti uscivano dallo schermo o si ingrandivano | Intestazioni senza limite di scala | Corretto (9691385) | `HeaderLayoutUITests` (2) |
| QA-009 | P3 | iPad: l'app usa il layout da telefono allargato (modali piccole al centro, contenuto largo) | Nessun layout dedicato iPad (app pensata per iPhone) | Documentato, non toccato: nessuna rottura, solo resa non ottimizzata | matrice iPad 35/35 |
| QA-010 | P3 | `E2EDeadVaultCleanupRetryTests.retriesAfterA4Failure` ha fallito una volta nella suite completa (`status == .idle` dopo 413 s di attesa) | Dipendenza dai tempi con Mac sotto carico; da solo passa in 0,4 s. Area Sync, non toccata | Noto, instabile sotto carico; non corretto (zona intoccabile) | — |
