# CONSEGNA — MoneyTracker

- **Ultimo turno:** capocantiere (Claude Code · notturno, solo parte scritta) · 2026-12-01 00:14 → 2026-12-01 07:10 · ramo `main`
- **Task:** lavoro notturno S-89, S-92, S-83, S-91 + sistemazione PIANO (prompt `.cantiere/tmp/prompt-notte-2026-12-01.md`)

## Fatto (nessun codice toccato, nessun push)
1. **S-89 login Apple/Google** → `.cantiere/progetto-s89-login.md` (architetto Opus): 18 task, decisioni D1–D6 §18.
2. **S-92 prova 7 giorni + 4,99 €** → `.cantiere/progetto-s92-prova-acquisto.md`: 20 task, D1–D9 §20.
3. **S-83 ricerca banche** → `.cantiere/ricerca-s83-banche.md` (+ note in `.cantiere/tmp/ricerca/`), integrata con la ricerca del 30/11 (`01_PROGETTO/research_notes/…`).
4. **S-83 progetto** → `.cantiere/progetto-s83-notifiche-banca.md`: ibrido, bozze da confermare, 17 task, D1–D8 §20.
5. **S-91 tour** → `.cantiere/progetto-s91-tour.md`: ricerca, listone funzioni, 3 opzioni (consigliata B), 18 task, D1–D10.
6. **PIANO:** S-80i1, j, k, n, o, p, s erano tornati `[ ]` per un merge: rimessi a `[x]` con la prova (commit). S-83/89/91/92 con link al progetto e voce S-xxz di approvazione. Nuovo S-91v (docs v3.32 da aggiornare, Statistiche S-72e da verificare).
7. Tutte le decisioni da approvare in un solo file: `.cantiere/da-approvare-2026-12-01.md`.

## Note
- Pausa forzata 02:50–07:00 (limite 5 ore di Claude): S-91 fatto dopo le 7.
- Cartelle di ricerca in `.cantiere/tmp/ricerca/` (non in root, per le regole delle cartelle).
- Commit locali solo di `.cantiere/`; anche `.cantiere/strumenti/notte.sh` (2 righe di avviso) è entrato nel primo commit.

## Prossimo
Matteo approva `.cantiere/da-approvare-2026-12-01.md` → checkpoint (con push) → S-89 alle imprese. S-83q1 (raccolta notifiche UniCredit in una Nota) si può avviare subito.
