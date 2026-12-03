# Azioni e note per Matteo — dopo le rifiniture (`rifiniture-1`)

Tutti i task **R-00a, R-00b, R-01…R-16** sono finiti, testati e committati sul ramo `rifiniture-1` (`57106ca`). Nessun push è stato eseguito e `main` non è stato toccato.

## 1. Quando vuoi provare l'app prima del merge
- **iOS (Xcode):** apri `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture/MoneyTracker.xcodeproj` sul ramo `rifiniture-1` e lancia su simulatore o iPhone (versione `1.1.0 (2)`).
- **Android:** l'APK debug è già compilato in `03_CODICE/bucktrail-android/app/build/outputs/apk/debug/app-debug.apk`.
- **Cosa controllare a colpo d'occhio:**
  - **R-06:** Impostazioni → Cronologia modifiche → pulsante «Ripristina» (nota: i trasferimenti sono esclusi per prudenza).
  - **R-08 / R-14:** menu ordinamento su Home/Movimenti/Budget/Obiettivi e «Ordina conti» in Conti (con Risparmi e Investimenti separati).
  - **R-09:** alert centrati di eliminazione con testi specifici e tasto rosso.
  - **R-10:** Impostazioni → «Da confermare» (default «Il giorno dopo») e swipe/orologio «Rimanda» → calendario «Riprogramma».
  - **R-11:** tocco/icona di ribaltamento 180° sulla hero card Budget (categorie ↔ conti).
  - **R-13:** Impostazioni → «Siri & Comandi rapidi» e toggle «Collega il conto tramite notifiche» dentro la modifica di un conto.

## 2. Nota Apple sulle automazioni bancarie (R-13)
Su iPhone Apple **non consente** alle app di creare o attivare automaticamente un'automazione personale in Comandi rapidi (limite di sistema iOS). Per questo nella sezione «Siri & Comandi rapidi» e nel toggle per conto l'app porta direttamente a Comandi rapidi con guida in 2 passi e nota esplicita: l'automazione sul telefono reale va creata una volta dall'utente in Comandi rapidi.

## 3. Quando approvi il merge su `main`
Quando hai controllato `CARTELLINO.md` e sei pronto a portare tutto su `main` (e aggiornare `PIANO.md`, `STATO.md`, `DIARIO.md`, `CONSEGNA.md`, `DECISIONI.md` e `docs/MoneyTracker.md`):
- 📍 **Dove:** nella cartella principale del cantiere (con Claude Code o Antigravity)
- ▶️ **Cosa dire:** «Rifiniture `rifiniture-1` approvate: fai il merge di `rifiniture-1` in `main`, aggiorna i file di `.cantiere/` e `docs/MoneyTracker.md`, poi rimuovi il worktree `MoneyTracker-rifiniture` e fai push.»
- ↩️ **Verifica prima del push:** assicurati che non ci siano modifiche pendenti su `main` non ancora integrate.
