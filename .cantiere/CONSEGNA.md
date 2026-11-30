# CONSEGNA — MoneyTracker

- **Ultimo turno:** capocantiere (Claude Code · Sonnet) · **2026-11-30 23:18** · worktree `../MoneyTracker-s88`, ramo `s88-split-v2` @917c84d
- **Task:** collaudo + stress test + Commissione su S-88 (diff 93f1af4..917c84d)

## Fatto
- Collaudo del diff (senza suite, decisione Matteo): OK con riserve. Formato export↔import identico iOS/Android, retrocompatibile, zone intoccabili rispettate, 8 chiavi × 7 lingue × 2 piattaforme; le 3 deviazioni dichiarate sono approvate.
- Stress test: iOS MoneyTrackerTests 487/0, Android testDebugUnitTest 545/0 (3 saltati). ~40 casi (3000 divisioni + 6000 incassi, JSON troncato, tipi errati, doppioni, Annulla/re-import, v1/v2 senza split): nessun crash, nessuna perdita di dati. Test temporanei rimossi, worktree pulito.
- Commissione: Sicurezza 9 · Pulizia 9 · Logica 8 · Performance 9 · Robustezza 9 · Lingua 10 → non passa.

## Aperto / Prossimo
- S-88b (7 correzioni, prompt `.cantiere/tmp/prompt-s88b.md`) → Antigravity; poi collaudo del diff + nuovo giro Commissione; poi riunione su main con ok Matteo.
- S-88c: decisioni di Matteo (L2, L3, B4, limite 50.000 righe).
- Da provare in futuro: sync reale Supabase dopo un Sostituisci che cancella divisioni sincronizzate.
