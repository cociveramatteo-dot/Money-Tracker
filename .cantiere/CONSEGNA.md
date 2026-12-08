# CONSEGNA — 2026-12-08 (capocantiere)
**Obiettivo del cantiere:** versione 1.0 stabile (decisioni in DECISIONI.md, REGOLE-PROGETTO.md). Ordine: 1) chiudere tutto, niente nuove funzioni · 2) tour demo (da discutere con Matteo) · 3) stress test totale (solo quando lo dice Matteo, testo in STRESS-TEST-TOTALE.md) · 4) prove reali di Matteo · 5) pubblicazione.

**Stato:** `redesign-sentiero` (f1e62f0 + registro) contiene tutto; iOS unit 714/714, Android build+lint+705 test (3 saltati). Sul telefono resta la COCI da d67c821 (firma fino al 14/12: «reinstalla COCI» prima, backup).
**Aperti (da chiudere prima del tour/stress):** vedi `.cantiere/tmp/debiti-aperti.md`: test 50 ms a freddo ancora intermittente (misurare il minimo di più ripetizioni, soglia invariata); parità decimali valute su tutta la tabella Android; test UI iOS (122) da rifare sull'insieme una classe per volta; blocchi T11 non alimentati dalla UI; learnedCategoryID formato diverso (compatibile).
**Squadra:** Matteo + Claude + Antigravity (`impresa.sh agy` si rilancia da solo; `guardia-impresa.sh` lo riavvia se si pianta). Una sola build/simulatore alla volta (Mac 8 GB).
