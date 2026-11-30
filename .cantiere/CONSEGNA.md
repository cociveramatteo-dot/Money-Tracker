# CONSEGNA — 2026-11-30 18:25 · capocantiere (Claude Code · Sonnet)

## Fatto
Prova ai limiti + Commissione Suprema su tutto il lavoro degli ultimi 3 giorni, test rieseguiti, correzioni in autonomia (DECISIONI 2026-11-30 14:40):
- **S-80s spese divise** → feature-split 0412943 (pushato): 5 bug, iOS 363 + UI 19, Android 443. Perf 9/10 accettato.
- **S-71s4 import** → feature-import 2e2bfd5 (pushato): 5 bug, iOS 369 + UI import 6/6, Android 456. 10/10 ×6.
- **S-86 main 27–29/11** → ramo collaudo-main3g b2fc639 (pushato, NON su main): 8 correzioni + S-86a (Siri 7 lingue) + S-86b (Oscura importi Statistiche/Abitudini). iOS 273 + UI 61, Android 370 + lint.

## Aperto
- S-86m: ok di Matteo per unire collaudo-main3g su main, poi merge di main in feature-import e feature-split (conflitti attesi in .cantiere/ e forse Localizable.strings / SyncService.swift).
- S-86a/b [~]: collaudo del solo diff.
- S-86c test UI instabile (E2EProtectionRemoved); S-86d suggerimenti; S-80s1 facoltativo.
- Simulatore «iPhone 18 Pro B»: prima dei test UI disinstallare l'app (archivi di rami con schema diverso).
- Fuori dai commit: modifica di Matteo a MoneyTracker.xcscheme. Grafo da aggiornare (graphify update .) al prossimo checkpoint.
