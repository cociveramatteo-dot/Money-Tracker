# CONSEGNA — 2026-11-30 21:36 · capocantiere (Claude Code · Sonnet)

## Fatto
- S-85: `.cantiere/strumenti/controlli.py` ignora i `broken-*.json` di test import (5ca5f8a, chiuso da Matteo senza collaudo).
- S-87: testi visibili iOS «MoneyTracker» → «Bucktrail» (splash, login, blocco, Face ID, impostazioni, PDF, nome backup `i-miei-dati-bucktrail.json`, notifica resoconto mensile). main 6757bab, feature-import 3a6cc51, feature-split 2df9491, MoneyTrackerTests verdi su import e split. Identificativi tecnici invariati.
- SC-11: schermate `dettaglio-credito.png` e `importa-dati.png` (Drive 02_RISORSE/lavorate/screenshot-app-iphone) approvate; nel sito come WebP (260741f). Sito S-84+SC-11 su main e feature-import. Ok pubblicazione di Matteo.
- Cartelle clonate: tutte rimosse.

## Aperto
- Matteo carica `SOCIAL/landing` su Cloudflare Pages (PER-MATTEO) → poi verificare bucktrailapp.com IT/EN.
- S-87t (PIANO): traduzioni mancanti Face ID / «Sblocca Bucktrail…» / notifica resoconto.
- `.shot--todo` in `SOCIAL/landing/style.css` non più usata (pulizia).
- Schema Xcode modificato da Xcode (TestPlan default) non committato: innocuo.
