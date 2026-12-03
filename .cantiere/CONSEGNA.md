# CONSEGNA — MoneyTracker

- **Ultimo turno:** capocantiere (Claude Code · Opus) · 2026-12-02 18:40 → 2026-12-03 01:22 · ramo `main` (codice solo su `rifiniture-1`)
- **Task:** collaudo e chiusura rifiniture (R-00a…R-19), build di prova sul telefono, correzioni R-20…R-28 a Codex, checkpoint completo

## Fatto
1. Rifiniture-2 (Codex, R-17…R-19) chiuse dal capocantiere: unit iOS 560, UI 46/47, Android 616; `RecurrenceFlowUITests` aggiornato agli alert di R-09 (`310346b`); CARTELLINO in `../MoneyTracker-rifiniture/.cantiere/tmp/rifiniture-2/`.
2. Build di prova 1.1.0 (`com.bucktrail.app`, senza Sign in with Apple) su «iPhone di matthew»: Matteo ha provato tutto e chiesto R-20…R-28.
3. Codex lanciato su R-20…R-28 (`loop-codex-3.sh`), prompt in `.cantiere/tmp/rifiniture/prompt-rifiniture-3-codex.md`.

## Aperto
- `SplitFlowUITests` instabile (già prima delle rifiniture): task da creare.
- Push e merge `rifiniture-1` → `main`: aspettano l'ok di Matteo.
- File non in git modificati da altri: nessuno.

## Prossimo
Collaudo del CARTELLINO di Codex (`rifiniture-3`), reinstallazione 2.0 sul telefono di Matteo, poi riunione su `main` con il suo ok.
