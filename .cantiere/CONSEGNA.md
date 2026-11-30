# CONSEGNA — MoneyTracker

- **Ultimo turno:** capocantiere (Claude Code · Sonnet) · **2026-11-30 23:40** · worktree `../MoneyTracker-s88`, ramo `s88-split-v2` @0e3e7cc
- **Task:** S-88b correzioni + collaudo + Commissione 2° giro

## Fatto
- Operaio: 7 correzioni iOS+Android in `ae30827` (M1, M2, limite 64 KiB + nomi 40, decimali estremi, divisione illeggibile Android, readSplits, schema iOS una volta + uscita anticipata). 5 test iOS + 6 Android + fixture condivisa. iOS 492/0, Android 551/0 (3 saltati).
- Collaudo diff 917c84d..ae30827: OK. Commissione su S-88 intero: 10/10/10/10/10/10 dopo lo spostamento di un commento (`0e3e7cc`, solo commento, suite non rieseguita).

## Aperto / Prossimo
- Riunione `s88-split-v2` → `main`: serve l'ok di Matteo.
- S-88c: decisioni di Matteo (messaggio Annulla con incassi, incassi su divisioni tenute in versione app, incassi ≤ 0, limite 50.000 righe).
- Test facoltativi suggeriti: M1 Android su applying, ramo «divisione già presa» in Sostituisci, owed 1e-200.
- Grafo non aggiornato nel worktree: `graphify update .` dopo il merge. Sync reale Supabase dopo Sostituisci non provata.
