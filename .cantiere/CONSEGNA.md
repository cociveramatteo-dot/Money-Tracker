# CONSEGNA — 2026-12-15 05:54 (capocantiere, Claude Code · Sonnet)

## T-RIFINITURA — rifinitura di tutta l'app iOS e sito sulla 2.0 COCI
- **Fatto:** elenco in `docs/MoneyTracker.md` v3.56; esiti, stress test e rischi in `CHECKPOINT.md`.
- **Aperto:** installazione sull'iPhone (scollegato), prove di Matteo, sito da caricare su Cloudflare. Android non aggiornato.

---

# CONSEGNA — 2026-12-14 15:27 (capocantiere, Claude Code · Sonnet)

## Aggiornamento 2026-12-14 19:30 — T-SENTIERO3 e T-SITO4 (ramo redesign-sentiero)
- **Fatto:** tocco sulle barre di Statistiche e sui punti del sentiero; «Per categoria» segue il mese scelto; importi che girano quando si nascondono/mostrano (anche tenendo premuto il patrimonio in Conti); testi di giro guidato, suggerimento e punti «?» aggiornati (stesse tappe); sito IT/EN con schermate nuove, sentiero e scorciatoie; `docs/MoneyTracker.md` v3.55.
- **Verifica:** unitari 760 (1 fallito per i tempi, passato da solo); UI 196 passati, 6 saltati, 1 fallito (doppio tocco su «Salva incasso») poi passato con tutta la classe 6/6. Esclusi `StoreKitIntegrationTests` (si blocca sul simulatore) e le catture per il sito.
- **Installata:** 2.0 COCI su «iPhone di matthew» il 2026-12-14 (firma valida circa 7 giorni).
- **Aperto:** sito da caricare a mano su Cloudflare dopo l'ok di Matteo; Android non allineato; PDF master e Commissione Suprema al prossimo checkpoint; niente push.

## T-SENTIERO2 — richieste di Matteo del 14/12 pomeriggio (solo iOS)
- **Fatto:** barretta di sincronizzazione solo per problemi e ritorno (`SyncNotice`); «trascina per aggiornare» ad anello; sentiero scorribile col dito in orizzontale con nuvolette; sentiero solo con spese fisse da confermare **o** un rosso in arrivo (test `HomeHeroFooterTests` cambiato per la nuova regola); avvisi per conto/totale in rosso (`TrailRisk`, funzione pura) con trasferimento precompilato; esempio «Acconto vacanze» nella demo (seed 8).
- **Verifiche:** unit intera: falliti a tempo `ImportFlowModel` e `E2EDeadVault` (ripassati da soli 10/10), `StoreKitIntegrationTests` si blocca come prima. UI: 50 sulla Home e dintorni, 49 verdi + 1 ripassato da solo. Suite UI intera non rilanciata.
- **Installata:** 2.0 COCI su «iPhone di matthew» il 14/12 alle 15:34 (commit 49863cf, firma fino al 21/12 circa).
- **Aperto:** prove di Matteo. Android non aggiornato.

---

# CONSEGNA — 2026-12-14 13:29 (capocantiere, Claude Code · Sonnet)

## T-ANIM — animazioni e vibrazioni (ramo redesign-sentiero, solo iOS)
- **Fatto:** il sentiero della Home partiva coperto dall'apertura: ora aspetta (`AppReveal`). Aggiunte le animazioni mancanti delle due liste di Matteo, vibrazione durante l'apertura, domanda «Vibrazioni» una sola volta (7 lingue). `Auth/AppLockGate.swift` toccato solo per segnalare quando il contenuto è scoperto.
- **Crash trovato e corretto prima dell'installazione:** `TrailSeries` era isolato al filo principale (chiusura al cambio del saldo); test `TrailSeriesIsolationTests`.
- **Verifiche:** 192 test UI: 185 passati, 5 saltati, 2 falliti per il crash, poi ripassati (8/8 di Scadute e Spese divise). Unit 764: 1 fallito a tempo (`E2EDeadVaultCleanupRetryTests`), passa da solo. Dopo la correzione la suite UI intera non è stata rilanciata.
- **Non visto a occhio:** vibrazione di apertura e finestra «Vibrazioni», «+» che diventa foglio, icona categoria in volo, scorrimento del mese, dito sul grafico, riordino conti, zoom riga Home.
- **Non fatto (scelta):** icona che cresce nello swipe (restano le azioni native), sfumatura chiaro/scuro (la fa iOS), apertura a mezzo secondo (l'attuale è approvata: chiedere). Android non aggiornato.
- **Installata:** 2.0 COCI su «iPhone di matthew» il 14/12 (firma fino al 21/12 circa). `graphify-out/` lasciata fuori da git.

---

# CONSEGNA — 2026-12-14 04:59 (capocantiere, Claude Code · Sonnet)

## T-NOTTE — animazioni, vibrazioni, Wallet, velocità, sito (ramo redesign-sentiero)
- **Fatto:** elenco in `docs/MoneyTracker.md` v3.54; piano e voci scartate in `progetto-notte-2026-12-14.md`.
- **Verifiche:** iOS 192 test UI, 0 falliti (5 saltati), inclusi scimmia, stress di navigazione e prestazioni; dopo le ultime correzioni guida 15/15 e statistiche/scadute/oscura importi verdi. Unit iOS: 2 test import + 1 E2E scaduti a tempo sotto carico, ripassati da soli. Android: build e unit verdi, emulatore 1.500 tocchi casuali senza blocchi. Velocità: nessun peggioramento (avvio 4,46 s sul simulatore contro 4,5–5,7).
- **Revisione:** una sola, del capocantiere (non i 6 giudici indipendenti). Trovati e corretti: grafico che poteva restare sbiadito; spunta mostrata anche con salvataggio fallito.
- **Aperto:** vibrazioni e Wallet da provare sull'iPhone; in modalità demo il banner conta anche le bozze Wallet vere (da prima, decisione di Matteo); `StoreKitIntegrationTests` si blocca sul simulatore; sito da ricaricare su Cloudflare; COCI non ancora installata.

---

# CONSEGNA — 2026-12-13 (capocantiere, Claude Code · Sonnet)

## T-BARRA — barra, pannelli, «?», fluidità (iOS + Android, ramo redesign-sentiero, non pushato)
- **Cosa:** barra di sole icone col «+» accanto; pressione di 1 s → pannello scorciatoie (calendario delle aperture in Statistiche); «E se?» e «Storico» spostati nei pannelli; «?» sui dati veri; capitolo «Scorciatoie» nel giro; transizioni del giro corrette; cambi di scheda/filtro/segmento senza sovrapposizioni. Specifica e scelte: `progetto-barra-pannelli.md`.
- **Verifiche:** suite iOS intera prima delle ultime correzioni: 192 test UI, 3 falliti (2 da carico, ripassati; 1 helper del test, corretto); dopo le correzioni di fluidità 40/40 UI sulle parti toccate. Unit: guida ed E2E verdi. Android: unit/lint verdi e controllo a vista su emulatore (ultime 2 correzioni: build + vista).
- **Non passato:** `StoreKitIntegrationTests.storeKitSessionEndToEnd` si blocca (limite 600 s) anche da solo sul simulatore; acquisti non toccati.
- **Non fatto:** installata la 2.0 COCI su «iPhone di matthew» il 13/12 (firma fino al 20/12 circa); sito da rifare dopo (T-SITO3); Commissione Suprema e PDF master al prossimo checkpoint.
- `graphify-out/2026-12-13/` (copia automatica del grafo) lasciata fuori da git.

---

> 2026-12-12 10:14: COCI installata su iPhone di Marta (team UYADURRZ5F, com.bucktrail.app.marta, senza App Group). Da verificare l'avvio dopo l'autorizzazione del profilo.

# CONSEGNA — 2026-12-11 22:00 (capocantiere, Claude Code · Sonnet)

## T-SPLASH — animazione di apertura (da provare sul telefono)
- **Cosa:** all'avvio da app chiusa, prima di tutto (anche prima di Face ID/biometria e login), logo senza sfondo che si costruisce in ~3,4 s (barre, linea, freccia, onda verde/ambra sulla terza barra, scritta «Bucktrail»); tocco = salta alla fine; non riparte dallo stand-by; «Riduci movimento» = fotogramma finale subito. Dopo l'animazione parte Face ID/biometria.
- **Logo finale** al posto del cerchio a torta in: blocco, caricamento, benvenuto, accesso (iOS: `MoneyTrackerApp.swift`, `AppLockGate.swift`, `AuthWelcomeView.swift`, `LoginView.swift`; Android: `AppLockGate.kt`, `AuthScreens.kt`, `AuthWelcomeScreen.kt`).
- **File nuovi:** `MoneyTracker/Views/Components/BucktrailBrandMark.swift`, `03_CODICE/bucktrail-android/.../ui/components/BucktrailBrandMark.kt`, colore `LaunchBackground` (Assets) + `UILaunchScreen` in `Info.plist`.
- **Verifiche:** build iOS ok; fotogrammi sul simulatore iOS e sull'emulatore Android guardati (barre, linea, onda, scritta, dissolvenza); unit Android verdi; unit iOS: vedi DIARIO/risultato. Spenta nei test automatici (`--uitesting`, test unitari, strumentati Android).
- **Non provato:** tocco per saltare, Face ID dopo l'animazione, prima apertura con blocco attivo (serve il telefono). Prototipo: https://claude.ai/artifact/R5gWUvSdr8damXtpPpp71B
- **Master:** v3.53 nel changelog; PDF non rigenerato (al prossimo checkpoint).


## Fatto oggi (11/12)
- **QA «app impeccabile» chiusa davvero:** matrice iPad 35/35; Fase 7 persone 3/3; scimmia 3/3; Release iOS 0 warning; suite UI completa 183/184 (il fallito, `testAddEditDeleteTransaction`, passa da solo: attesa troppo corta); unitari iOS 757 (1 instabile Sync, QA-010); Android 735 verdi. Contaminazione della scimmia risolta (reset di «nascondi importi» in modalità test). Tema scuro iPad verificato dal sistema (QA-011). Commissione: collaudatore indipendente 4×10 e 2×9, rilievi corretti (non ripassata dopo le correzioni).
- **Decisione di Matteo:** gratis al lancio; poi abbonamento per tutti (idea 0,99–1,99 €/mese), banca diretta come livello alto. In `DECISIONI.md` e memoria. Paywall/login restano spenti.
- **Sito e social:** landing IT/EN, termini, privacy riscritti (gratis al lancio, funzioni di oggi, «Dopo il lancio»); direttive e post 5, 18, 24 aggiornati nei sorgenti; screenshot nuovi dalla build di oggi (tutti tranne `importa`, lasciato com'era). **Non pubblicati**: il sito si carica a mano su Cloudflare.
- **T-RS:** Statistiche senza «Rettifica saldo» in «Per categoria» (iOS+Android, con test) e link del comando «Aggiungi movimento» sostituito. Segnaposto dell'intent: nessuna modifica (deciso da Matteo). Collaudo diff OK; unito `ed87008`.
- docs v3.51; Android non toccato oltre il filtro.

## Aperto
- Pagella: i giudici non sono stati consultati → non consegnabile. La Commissione non è stata ripassata dopo le ultime correzioni (diff piccolo).
- Termini (testo legale) e data «Ultimo aggiornamento» da far rileggere a Matteo; `[DA COMPLETARE]` nelle clausole definitive.
- Slide 9 del Post-18 esportato ha ancora «Senza abbonamento»: Matteo ha detto di lasciarla; i post dal 19 in poi si ripensano.
- Docs master §8 dice ancora che le spese divise non sono implementate (le tratta come presenti il resto del documento): da correggere.
- Cose di Matteo: vedi PER-MATTEO.

## Aggiornamento 2026-12-11 19:59 — pagella sito 100/100
- Pagella completa **100/100, consegnabile** (guardiano verde, Lighthouse 100×4; giudice Claude 100/100/100; **un solo giudice**, per scelta di Matteo). Residuo accettato: nome conto «Checking Acc…» troncato negli screenshot inglesi (comportamento vero dell'app).
- Sito: menu a tendina (<66rem) con sezioni e lingua, barra su una riga, screenshot dell'app in inglese per `en.html` (`assets/*-en*.webp`, da `SiteScreenshotsEnglishUITests`), id sezioni IT/EN allineati, pagine legali ridisegnate, termini completati (11/12), nome unico «Avvisami al lancio».
- Strumenti: `esegui.sh` del guardiano ora gira sul Mac (bash 3.2) e `giro.mjs` salva anche le schermate a menu aperto.
- **Non pubblicato**: caricare `SOCIAL/landing` su Cloudflare a mano. Anteprima su richiesta di Matteo.
