# CONSEGNA — 2026-12-08 (capocantiere)
**Obiettivo del cantiere:** versione 1.0 stabile (decisioni in DECISIONI.md, REGOLE-PROGETTO.md). Ordine: 1) chiudere tutto, niente nuove funzioni · 2) tour demo (da discutere con Matteo) · 3) stress test totale (solo quando lo dice Matteo, testo in STRESS-TEST-TOTALE.md) · 4) prove reali di Matteo · 5) pubblicazione.

**Stato:** `redesign-sentiero` (f1e62f0 + registro) contiene tutto; iOS unit 714/714, Android build+lint+705 test (3 saltati). Sul telefono resta la COCI da d67c821 (firma fino al 14/12: «reinstalla COCI» prima, backup).
**Aperti tecnici:** nessuno noto (debiti-aperti.md: restano solo blocchi T11 non alimentati dalla UI e learnedCategoryID di formato diverso ma compatibile; test UI su Android non rifatti). Lavoro chiuso 2026-12-08: file grandi spezzati, giroconto atomico, memoria Android, motore notifiche ottimizzato, tutti i test UI iOS (57 classi) e unit (iOS 714, Android 705) verdi.
**Prossimi passi (decide Matteo):** 1) tour della demo (S-91): da discutere e poi collaudare · 2) stress test totale (testo in STRESS-TEST-TOTALE.md, enfasi su conferma giroconti e Siri/Tocco posteriore concorrenti) · 3) prove reali di Matteo (un pomeriggio, dopo lo stress test) · 4) pubblicazione.
Promemoria: firma COCI sul telefono scade il 14/12 → «reinstalla COCI» (prima backup).
**Squadra:** Matteo + Claude + Antigravity (`impresa.sh agy` si rilancia da solo; `guardia-impresa.sh` lo riavvia se si pianta). Una sola build/simulatore alla volta (Mac 8 GB).
