# CONSEGNA — 2026-11-30 20:12 · capocantiere (Claude Code · Sonnet)

## Fatto
- S-86m (ok di Matteo): main = 1c305ec (fast-forward, pushato). main unito in feature-import (7db60ff, conflitti solo stringhe) e feature-split (119e1e4, conflitti stringhe + Transactions/Statistics/RecurringSeriesDetail/RecurrenceScreens.kt: tenuti split e «nascondi saldo»). Build iOS ok, MoneyTrackerTests import 375/375 (2° giro), split 369/369, Android split 443/443. Pushati.
- S-84 sito (operaio, collaudatore ok): ramo `sito-s84` in ../MoneyTracker-sito, commit 29a3c6b + 9452c3b. Lighthouse mobile index/en 99–100, pagella lingue 100 e velocità 100. NON pubblicato.
- SC-11: sezione «Novità» IT/EN (784c300), funzioni «In arrivo», 4 segnaposto schermata.

## Aperto
- SC-11: Matteo approva i testi + 2 schermate iPhone (PER-MATTEO). Poi: sostituire i segnaposto, riunione sito-s84 → feature-import, pubblicazione Cloudflare dopo ✅.
- S-86f: crash intermittente (signal trap) della suite iOS al 1° giro su feature-import.
- Da segnalare in «Azienda»: correzione bilingue.py (abbinamento via hreflang) e esegui.sh del guardiano che non gira con bash 3.2.
- NON togliere i TTF in SOCIAL/landing/fonts: li usano gli script dei caroselli.
- Fuori dai commit: modifica di Matteo a MoneyTracker.xcscheme.
