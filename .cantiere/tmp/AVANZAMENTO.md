# Avanzamento S-91a — Tour e Guida Android

- **Data:** 2026-12-09
- **Ramo:** `redesign-sentiero`
- **Stato:** ✅ **COMPLETATO E VERIFICATO (0 difetti aperti)**

## Fasi concluse
1. **Fase 1 · Catture Android:** 57 screenshot reali su `Bucktrail_API_36` (`1080×2400`, `420dpi`, `it-IT`, `09:41`, tema chiaro/scuro + vuoti) in `.cantiere/tmp/s91-android-catture/` + `INDICE.md` con coordinate `uiautomator`.
2. **Fase 2 · Tavole Android:** 17 tavole PNG in `.cantiere/tmp/s91-android-mockup/` costruite dalle catture reali Android con adattamenti piattaforma (5.1 tile Impostazioni rapide, 5.2 widget Saldo/scorciatoia icona, 5.3 Google Wallet, gesti Android, navigazione a gesti).
3. **Fase 3 · Implementazione Compose + 7 lingue:** modulo `com.bucktrail.android.ui.guide` (10 file), `SfIcons.kt`, 301 chiavi `guide_*` nelle 7 lingue (`values*`), integrazione su tutte le schermate e i fogli `Dialog` (`ROOT`, `ADD_TRANSACTION`, `WHAT_IF`, `EDIT_ACCOUNT`, `SPLIT_DETAIL`, `SETTINGS`), `GuideAutoScrollEffect` su `positionInRoot() + size`, DataStore dedicato `bucktrail_guide_prefs`.
4. **Controllo visivo rigoroso & test:**
   - 90 screenshot reali verificati (54 chiaro, 12 scuro, 12 `de-DE` `font_scale=1.5`, 12 `360×760 dp`) in `.cantiere/tmp/s91-android-finale/`.
   - 7 difetti individuati e corretti durante l'ispezione visiva; 0 difetti aperti (`.cantiere/tmp/s91-controllo-android.md`).
   - Confronto di parità iOS↔Android scritto in `.cantiere/tmp/s91-parita.md`.
   - Unit test `GuideTourAndTipsTest` (6/6) + tutta la suite unitaria Android verdi.
   - Compose UI `GuideS91UiTest` (Benvenuto + Capitolo 1 con dati reali intatti) + regressione (`CacheCleanupUiTest`, `ShortcutSetupUiTest`, `HomeHeroCreditsUiTest`, `LedgerCrudUiTest`, `LayoutRegressionTest`) verdi.
   - `assembleDebug`, `assembleRelease` (R8 + `lintVitalRelease`), `lintDebug`, `testDebugUnitTest` tutti verdi.
   - Emulatore Android spento (`adb devices` vuoto).
5. **Documentazione, grafo, commit e FINITO:** aggiornati `docs/MoneyTracker.md` + `docs/MoneyTracker.pdf`, `.cantiere/DECISIONI.md`, `.cantiere/PIANO.md`, `.cantiere/android-parita.md`, `graphify update .`, commit selettivi su `redesign-sentiero`, scritto `.cantiere/tmp/FINITO`.
NOTA DI MATTEO (2026-12-09 15:05): leggi in fondo a .cantiere/tmp/p-91r.md la sezione PRECISAZIONE con le foto in .cantiere/tmp/s91r-foto/: correggi tappe 1.2, 1.3, 1.4 e 4.2 come descritto (le foto prevalgono sulle ipotesi).
