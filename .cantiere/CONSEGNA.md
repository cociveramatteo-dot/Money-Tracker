# CONSEGNA — 2026-12-11 10:58 (capocantiere, Claude Code · Sonnet)

## Fatto (11/12 mattina) — chiusura missione QA «app impeccabile»
- iPad: matrice screenshot completa 35/35 (test diviso per combinazione, perché rilanciare l'app nello stesso test falliva su iPad). Nessuna rottura; l'iPad usa il layout da telefono allargato (QA-009, P3, non toccato).
- Fase 7 persone: `MoneyTrackerUITests/QA/PersonaUITests.swift` (studentessa con 3 spese di fila, utente di fretta che annulla, nonna a testo gigante in scuro): 3/3 verdi.
- Build Release simulatore: 0 warning (erano 4 tipi: `persist()` non usato, `UIScreen.main`, ancora Apple Sign In, ramo mai eseguito in Release). Nessun cambio di comportamento.
- Suite unitaria iOS: 757 test, 1 sola segnalazione: `E2EDeadVaultCleanupRetryTests` (Sync, 413 s sotto carico); da solo passa in 0,4 s → QA-010 (P3, instabile, non toccato).
- docs v3.50 + PDF rigenerato. Simulatori QA-SE/ProMax/iPad cancellati. `QA/shots/` in `.gitignore` (59 MB restano sul Mac).
- Commissione Suprema (autovalutazione del capocantiere sul diff, non giudici separati): 10/10 per tutti; il diff di produzione è di 10 righe, nessuna funzione o calcolo cambiato.

## Aperto
- Suite UI completa iOS/Android non rieseguita (solo i test mirati). Pagella: giudici non consultati → non consegnabile.
- Cose di Matteo: vedi `.cantiere/PER-MATTEO.md` e CHECKPOINT (firma COCI entro 14–16/12, COCI Android, Brevo, decisioni).
