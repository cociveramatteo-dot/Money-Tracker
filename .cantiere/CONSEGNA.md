# CONSEGNA — 2026-11-30 19:35 · capocantiere (Claude Code · Sonnet) · checkpoint veloce

## Fatto oggi (pomeriggio)
- Collaudi ai limiti + Commissione 10/10 su tutto il lavoro degli ultimi 3 giorni, test rieseguiti:
  - S-80s spese divise → feature-split 0412943 (pushato)
  - S-71s4 import → feature-import 2e2bfd5 (pushato)
  - S-86 + S-86a/b/c main 27–29/11 → ramo collaudo-main3g 1c305ec (pushato, NON su main): iOS 273 + UI 69, Android 370
- S-86e: test UI iOS su simulatore pulito → `.cantiere/strumenti/test-ui-ios.sh` + regola in REGOLE-PROGETTO.

## Prossimo (deciso da Matteo)
- **Sito S-84 + SC-11 → lo fa il capocantiere dopo /clear.** Cartella clonata già pronta: `/Users/matteo/Desktop/APP/MoneyTracker-sito`, ramo `sito-s84`. Istruzioni complete: `.cantiere/tmp/prompt-sito-s84.md` (Matteo: «tecnico + contenuti ora», pubblicazione solo dopo il suo ok in APPROVAZIONI). Esecuzione consigliata: subagente operaio nella cartella clonata, poi collaudatore.
- S-86m: ok di Matteo per unire collaudo-main3g su main, poi riallineare feature-import e feature-split.
- Prove reali di Matteo: S-71r, S-80r.

## Note
- Fuori dai commit: modifica di Matteo a MoneyTracker.xcscheme.
- 22 GB liberi sul Mac (sotto soglia).
