# CONSEGNA — 2026-12-07 17:33 · Checkpoint completo

- In `redesign-sentiero` (pushato col backup, non su main, non su iPhone): tutta l'ondata 2 di S-83 (w, f1, g, u1, n3, i2, x2) più S-93 e S-91u. Ogni diff collaudato; Commissione Suprema senza bloccanti.
- Verifiche: Android assemble + lint + 700 unitari; iOS 701/702 seriali. Il rosso è il test esistente `BankNotificationEngineTests` «run < 50ms» sul primo vettore a freddo (58–100 ms).
- Aperto: reinstallazione COCI il 9/12 (prima backup), prove S-83r2, file grandi da spezzare, test dei 50 ms. Cambio da comunicare: Siri fa una domanda quando la memoria ha una proposta.
- Mac da 8 GB: un solo lavoro pesante alla volta.

## Riferimento precedente — 2026-12-07 03:00 · Checkpoint completo

- In `redesign-sentiero` (pushato con il backup, non su main, non su iPhone): memoria S-83n completa (n1–n5) su iOS e Android; Commissione Suprema 6×10/10 con correzioni di robustezza della memoria (payload Android malformato, migrazione legacy, apertura iOS). Documento master v3.36 e PDF rigenerati.
- Verifiche: iOS 669/669 unitari seriali, Android assemble + lint + 665 unitari (3 saltati).
- Aperto: reinstallazione COCI il 9/12 (prima il backup di Matteo), prova della memoria Android sul Samsung, S-83u1 e ondata 2 di S-83. Copia automatica del grafo `graphify-out/2026-12-07/` lasciata fuori da git.

## Riferimento precedente — 2026-12-07 02:47 · S-83n5 tetto agli ID compattati

- In `redesign-sentiero` (non su main, non su iPhone, non pushato): la memoria bancaria ricorda al massimo gli ultimi 200 ID di avvisi già riassunti per ogni collegamento, su iOS e Android. I conteggi non cambiano; un avviso più vecchio di quei 200 che dovesse ripresentarsi verrebbe contato di nuovo (caso considerato irrealistico).
- Verifiche: iOS MemoryServiceTests 23/23, Android test della memoria 15/15, vettori v1-parita identici. Non rifatti `lintDebug` Android né le suite complete (modifica piccola e mirata).
- Aperto: memoria Android da provare su Samsung con dati reali. Firma COCI in scadenza il 10/12 alle 00:06 (reinstallazione prevista il 9/12). Lasciata fuori dal commit la copia automatica del grafo `graphify-out/2026-12-07/`.

## Riferimento precedente — 2026-12-07 02:41 · Riunione S-83n4 (parità interna memoria)

- In `redesign-sentiero` (non su main, non su iPhone, non pushato): iOS e Android tengono la memoria bancaria allo stesso modo. Oltre 20 evidenze per arco le più vecchie vengono riassunte nel payload (con gli ID, così lo stesso evento non conta due volte); la potatura toglie gli archi `observed` e `void`, mai `verified`/`revoked`; una categoria con nome duplicato non viene associata su nessuna delle due.
- Verifiche: Codex su 28b5f04: iOS 25/25 mirati e suite completa seriale ok, Android assemble+lint+unit ok. Collaudo del diff ok. Il codice unito è identico a quello testato.
- Aperto: S-83n5 (bassa: la lista degli ID compattati cresce senza tetto). Memoria Android da provare su Samsung con dati reali. Firma COCI in scadenza il 10/12 alle 00:06 (reinstallazione prevista il 9/12).

## Riferimento precedente — 2026-12-07 02:07 · S-83n3 correzioni memoria + grafo

- In `redesign-sentiero` (non su main, non su iPhone, non pushato): corretti i difetti della memoria trovati alla riunione. I collegamenti si aggiornano per differenza e le conferme ripetute ora contano; file danneggiati messi da parte solo se davvero corrotti, con copie numerate cancellate da «Dimentica tutto»; indice dei movimenti costruito in background; timbro di apprendimento solo se la scrittura è riuscita; stesso file di memoria per id maiuscolo/minuscolo; conti archiviati trattati uguale su iOS e Android.
- La memoria S-83n non è mai stata installata sul telefono (COCI da 3c1a332): nessuna migrazione necessaria.
- Verifiche: iOS 661 test ok (escluso `storeKitSessionEndToEnd`), poi 31/31 mirati dopo l'ultima correzione; Android assemble+lint+660 unit ok (3 saltati). Collaudo del diff ok. Grafo rigenerato (14.313 nodi, 35.585 relazioni).
- Aperto: S-83n4 (bassa: parità interna di compattazione/potatura fra iOS e Android) → Codex. Memoria Android da provare su Samsung con dati reali. Firma COCI in scadenza il 10/12 alle 00:06 (reinstallazione prevista il 9/12). Lasciata fuori dal commit la copia automatica del grafo `graphify-out/2026-12-07/`.

## Riferimento precedente — 2026-12-07 01:50 · Riunione S-83 (ondata 1)

- In `redesign-sentiero` (non su main, non su iPhone, non pushato): S-83c1 rifiniture associazioni, S-83f0 corpus e baseline (4/19 bozze complete, 21%), S-83n1/n2 memoria bancaria iOS e Android (SQLite per account, import legacy, «Dimentica tutto»).
- Collaudo memoria non conforme: corretti nella riunione B1 (il file legacy dei collegamenti non si svuotava e passava all'account successivo) e B2 (il logout iOS cancellava la memoria; ora la cancellano solo elimina account e «Cancella tutto», come Android). Test di regressione aggiunto.
- Verifiche: suite iOS 658 ok (escluso `storeKitSessionEndToEnd`, si blocca sul login Apple), Android assemble+lint+660 unit ok (3 saltati); dopo la correzione 32/32 mirati iOS verdi.
- Aperto: S-83n3 (B3–B8 memoria + 2 parità da c1) → Codex. Memoria Android da provare su Samsung S26 Ultra con dati reali. Grafo non rigenerato dopo la riunione. Firma COCI in scadenza il 10/12 alle 00:06 (reinstallazione prevista il 9/12).

## Riferimento precedente — 2026-12-06 17:30 · S-83c unito in redesign-sentiero

- Tab Conti e Conti collegati condividono i dati; nessun collegamento ON con «Ricevi bozze» spento; stati spento / In attesa / Collegato (dopo il primo avviso automatico). iOS + Android. Merge 65baa54, non su main, non su iPhone.
- Per Matteo: la COCI sul telefono NON ha ancora S-83c. Con la reinstallazione del 9/12 (`reinstalla COCI`) arriva insieme. Dopo l'aggiornamento i conti già collegati risultano «In attesa» fino al primo avviso automatico: previsto.
- Aperto: S-83c1 (3 rifiniture minori, opzionale), S-83v, S-83n.

## Riferimento precedente — 2026-12-05 19:48 · S-83c collaudo non passato

- Ramo `s-83c-conti` (885d7e1 Codex, 5483b73 test). Difetti D1–D7 in PIANO. Non unire finché D1 non è corretto.

## Riferimento precedente — 2026-12-05 18:55 · S-83c assegnato a Codex

- Cartella `../MoneyTracker-s83c`, ramo `s-83c-conti`. Requisiti in PIANO (S-83c). Alla consegna: riunione, collaudo del diff (chiedere a Matteo chi rifà i test).
- Aperto: S-83v, poi S-83n. Firma COCI in scadenza il 10/12 alle 00:06.

## Riferimento precedente — 2026-12-05 12:15 · Casi Conti collegati provati da Matteo

- Matteo conferma di aver provato sull’iPhone i casi Conti collegati 1–3 e 11–14 (COCI da 3c1a332), senza segnalare problemi.
- Aperto: S-83 notifiche reali e rettifiche del filtro, poi S-83n. Firma COCI in scadenza il 10/12 alle 00:06.

## Riferimento precedente — 2026-12-05 11:55 · 2.0 COCI da 3c1a332 installata

- Installata con `installa-coci.sh` sopra l’app sull’iPhone di Matteo, con le correzioni della Commissione Suprema (sostituisce la nota su `5508d01` qui sotto). La firma NON si è allungata: il profilo scade il 10/12 alle 00:06.
- Da fare (Matteo): controllare apertura e dati, poi i casi 1–3 e 11–14 dei Conti collegati in Demo (`PER-MATTEO.md`).

## Riferimento precedente — 2026-12-05 11:36 · Commissione Suprema 6×10/10 e Checkpoint su main

- **Ripresa e riunione.** Recuperati tutti e quattro i rami lasciati da Codex (`commissione-ios` `9a51b20`, `commissione-privacy` `f2b24c6`, `commissione-android` e `commissione-transfer`), fermati i processi residui bloccati e unito tutto senza conflitti su `redesign-sentiero` e `main` (tag `checkpoint-2026-12-05-1136`). Rimossi i 3 worktree temporanei e i 4 rami di appoggio.
- **Correzioni aggiunte in audit (Commissione Suprema 6×10/10):**
  - Parità regex `BankTransferDraft.operationText` su iOS (aggiunti `memo` e `motif` come su Android) + test su causali/memo/motif per riferimenti ed evidenze conto.
  - Aggiunto `AccountBalanceCache.shared.invalidateAll()` su iOS in `BankDraftConfirmationService.confirmOwnTransfer` alla creazione di nuove gambe.
  - Rilevamento conflitto tra collegamenti verificati sullo stesso identificativo in `BankDraftAccounts.transferEndpoints` (`contradictsVerifiedRoute = true`), con test di regressione.
  - Campo importo vuoto (invece dell'importo errato dell'avviso) quando `needsAmountReview` è attivo su «Collega avviso» in `BankInboxViews.swift`, in parità con Android.
  - Distinzione avviso ambiguo vs conflitto associazioni in `BankNotifUi.kt` su «Collega avviso», in parità con iOS.
- **Verifiche eseguite sul codice finale:**
  - **iOS (`iPhone 18 Pro B`, iOS 27.2):** 51/51 test unitari mirati (10 suite, incluse `BankInboxStressTests`, `BankTransferDraftTests`, `BankAccountDirectoryTests`, `BankNotifLocalizationTests`, `TransferPresentationTests`, `AppLockStateTests`, `ProjectionMonthTests`, `HomeHeroFooterTests`, `SplitConsumersTests`) e 5/5 UI tests (`BankAccountCatalogUITests`, `TransferPresentationUITests`, `HomeHeroCreditsNavigationUITests`) **verdi**.
  - **iPad (`Bucktrail · Commissione Privacy iPad`):** `AppLockStateTests` **10/10 verdi**, incluso test multi-scena `twoIPadScenesKeepIndependentCovers`.
  - **Android (`Bucktrail_API_36` + JVM):** `assembleDebug`, `lintDebug` (0 errori), `compileDebugAndroidTestKotlin`, **640/640** unit test (3 skipped), e **8/8** test strumentali (`RecordedBankTransferUiTest` + `PlannedExpenseSwipeUiTest`) **verdi**.
  - **Localizzazioni e statico:** `plutil -lint` su 7 `Localizable.strings` iOS + parse XML su 7 `strings.xml` Android + `git diff --check` puliti.
- **Documenti, grafo e copie:** aggiornati `docs/MoneyTracker.md`, `docs/MoneyTracker.pdf`, `graphify-out/` (14.102 nodi, 33.529 relazioni), GitHub (`redesign-sentiero`, `main`, tag) e backup nel magazzino Drive.
- **Nota COCI:** sull'iPhone di Matteo resta installata la 2.0 COCI da `5508d01`; nessun aggiornamento su telefono senza il via di Matteo.

## Riferimento precedente — 2026-12-05 10:35 · Checkpoint Bucktrail

- **Riunione.** `redesign-sentiero` contiene filtro bancario, giroconti, Conti collegati, Sentiero, privacy e l’aggiornamento COCI verificato sull’iPhone. Il tag `checkpoint-2026-12-05-1035` identifica lo stato consegnato a `main`.
- **Collaudo.** iOS 623 test superati nel giro senza StoreKit e suite di stress banca/E2E. Android build e lint riusciti, 634 test superati e 3 saltati. Test UI e verifica su iPhone del conto bloccato riusciti.
- **Ripresa.** [CHECKPOINT.md](CHECKPOINT.md) raccoglie commit, verifiche e copie. Restano le rettifiche del filtro, i casi con notifiche bancarie reali e la memoria di sistema S-83n.

## Riferimento precedente — 2026-12-05 10:27 · COCI con correzione S-83 installata

- **Installazione verificata.** La release 2.0 COCI, build 3, da `5508d01` è stata aggiornata sopra Bucktrail via `installa-coci.sh`. CoreDevice conferma `com.bucktrail.app` installata.
- **Prova sul telefono.** Matteo ha confermato il fix della riga del conto verificato su iPhone.

## Riferimento precedente — 2026-12-05 10:23 · Riga del conto verificato

- **Segnalazione di Matteo.** Le prove funzionali sulla COCI sono riuscite. Le due schermate di «Modifica bozza» mostravano uno spazio bianco sotto il conto verificato.
- **Correzione iOS.** La riga condivisa usa un layout compatto e mantiene nome del conto, lucchetto accessibile e accesso a «Gestisci associazione». La correzione è nel ramo `redesign-sentiero`. La precedente 2.0 COCI era quella da `3d42f91`.
- **Verifica.** `BankAccountCatalogUITests` verde sul simulatore iPhone 18 Pro B. Ispezionate le catture di pagamento e giroconto. Nel giroconto «A» segue subito «Da» e nel pagamento «Gestisci associazione» apre Conti collegati. Grafo aggiornato.

## Riferimento precedente — 2026-12-05 10:03 · 2.0 COCI integrata installata

- **Installazione verificata:** 2.0 COCI dal commit `3d42f91`, installata sopra Bucktrail con `.cantiere/strumenti/installa-coci.sh`. CoreDevice conferma installazione riuscita di `com.bucktrail.app`, versione 2.0 build 3.
- **Contenuto:** Conti collegati (S-83), badge Da recuperare interamente cliccabile e visibile con previsione OFF (S-80hero), copertura privacy (S-80lock).
- **Prossima prova:** usare `PER-MATTEO.md` per simulare le notifiche in Demo e provare Sentiero e blocco app sull’iPhone. Le prove funzionali sul dispositivo spettano al collaudo di Matteo.

## Riferimento precedente · build integrata e firmata

- **Build pronta sul Mac, in attesa di installazione:** `/Users/matteo/Library/Developer/Xcode/DerivedData/Bucktrail-COCI-2026-12-05.qSoogh/MoneyTracker.app`. Release `-D COCI` verificata nei log, firma valida, bundle `com.bucktrail.app` 2.0 build 3 e iPhone incluso nel profilo. Profilo in scadenza il 10 dicembre alle 00:06 ora italiana. Nessuna modifica allo schema SwiftData o Room. Da installare sopra Bucktrail tramite lo script di progetto dopo il via di Matteo.
- **Conti collegati S-83:** integrati iOS `ed1e409` e Android `375bb52` con i tre commit Antigravity. Il conto viene bloccato solo con un collegamento verificato e univoco. Conti propri, sorgenti dedicate, causali, ambiguità e archivio coperti dalle prove. Restano avvisi reali, rettifiche e memoria generale S-83n.
- **Collaudo S-80hero:** lettura indipendente del diff, regola ON/OFF e tre prove UI integrate verdi. Badge cliccabile verso Aperti, indipendente dall’inclusione dei crediti nella previsione.
- **Collaudo S-80lock:** corretti avvio Android, prompt seriale, proprietà condivisa del flag sicuro e risultati d’autenticazione di cicli precedenti. iOS copre i fogli e mantiene il velo tra pausa e background. Prove reali del gesto e della biometria da fare al telefono.
- **Verifiche:** iOS 33 test mirati nel primo giro integrato, 8 AppLock sul codice finale e 4 casi UI riusciti complessivi, con rilancio del test Conti collegati dopo la correzione dello scroll. Android build, lint senza errori, unit mirati e prova strumentale di FLAG_SECURE verdi. Corretto l’atteso 930 € per il test S-83 che includeva un giroconto pianificato. Grafo aggiornato.
- **Prove di Matteo:** `PER-MATTEO.md` raccoglie testi sintetici e attesi per Conti collegati, filtro bancario, card Sentiero e privacy. Dopo l’installazione partire dalle prove 1–3 e 11–14 del catalogo, poi Sentiero e privacy.

## Riferimento precedente · consegna Antigravity

- **S-80lock (`[~]` — verifiche estese completate):**
  - Aggiunto `accessibilityViewIsModal = true` su `AppLockCoverWindowController` (VoiceOver isolato mentre la copertura è attiva) e corretto un bug di contrasto del pulsante «Sblocca» in tema scuro emerso dall’ispezione visiva delle catture (`.foregroundStyle(DS.paper)` su `.background(DS.ink, in: RoundedRectangle(cornerRadius: 14))` al posto di `.borderedProminent`).
  - **iOS (`iPhone 18 Pro B`, iOS 27.2):** `AppLockStateTests` **6/6 verdi** (blocco disattivo, biometria assente, ciclo completo swoosh/background/rientro/annullamento senza loop/sblocco manuale, inactive senza background, cambio toggle Impostazioni OFF→ON→OFF a caldo, `AppLockCoverWindowController` sopra `.sheet` modale aperto con verifica livello finestra, isolamento VoiceOver e render in tema chiaro/scuro; ispezionate visivamente le catture chiaro e scuro con e senza pulsante «Sblocca»).
  - **Android:** `assembleDebug`, `lintDebug`, `compileDebugAndroidTestKotlin` e test mirati (`HomeHeroFooterStateTest` 6/6 + `SplitConsumersTest` 2/2) **verdi** (0 errori lint).
  - **Grafo:** aggiornato con `graphify update .`.
- **Passaggio unico a Codex:** collaudo indipendente del diff completo di **S-80hero** (`4ee03f0`) e **S-80lock** (`3eac853` + commit corrente), eventuale controllo Android strumentale/manuale su `AppLockGate.kt` e `OverduePlannedMovementsTest:38` (preesistente da S-83), integrazione del lavoro parallelo di Codex (Conti collegati / S-83) con S-80hero + S-80lock nella stessa build **2.0 COCI** (chiedere prima via libera a Matteo per `.cantiere/strumenti/installa-coci.sh`) e checklist ordinata delle prove pratiche su telefono per Matteo.

## Riferimento precedente · copertura privacy immediata blocco app (S-80lock) + passaggio a Codex con S-80hero

- **S-80lock (`[~]`):** implementato su iOS (`MoneyTracker/Auth/AppLockGate.swift`) e Android (`03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/security/AppLockGate.kt`) + unit test iOS (`MoneyTrackerTests/AppLockStateTests.swift`).
  - **iOS:** appena parte lo swoosh / passaggio in app switcher (`willResignActive` / `.inactive`), se e solo se `appLockEnabled == true && authenticator.isAvailable`, compare istantaneamente (senza fade-in) una copertura branded Bucktrail (`DS.paper`, `chart.pie.fill`, `"Bucktrail"`) sia come `.overlay` sia tramite una `UIWindow` dedicata (`AppLockCoverWindowController`, `windowLevel = .normal + 100`) che copre anche eventuali `.sheet`/modali aperti restando sotto gli avvisi di sistema (Face ID / passcode). Al passaggio in background (`didEnterBackground` / `.background`) l’app si blocca (`isLocked = true`, `needsAutoUnlock = true`); al rientro la copertura resta sempre visibile finché Face ID/Touch ID/codice riesce. Se l’utente annulla Face ID, non c’è loop infinito e compare il pulsante «Sblocca». Se il blocco è spento o il dispositivo non ha biometria/codice, nessuna copertura e nessun blocco.
  - **Android:** `FLAG_SECURE` applicato alla finestra solo quando `appLockEnabled && Authenticator.isAvailable(context)` (rimosso se disattivo), copertura branded Bucktrail istantanea (`EnterTransition.None`) già su `ON_PAUSE` (anche via `Dialog` sopra i fogli), blocco su `ON_STOP` con `isForeground` per non invocare il prompt biometrico in background, sblocco automatico una sola volta su rientro e pulsante «Sblocca» se annullato.
  - **Controlli minimi eseguiti (quota Antigravity al 7%):** iOS `AppLockStateTests` 4/4 verdi su `iPhone 18 Pro B`; Android `compileDebugKotlin` verde. **NON** eseguiti per limite quota: `graphify update .` dopo S-80lock, test UI/suite estese su S-80lock, `lintDebug`/`testDebugUnitTest`/test Android di AppLockGate, verifica su simulatore/dispositivo del comportamento di `AppLockCoverWindowController` con sheet aperti, Centro Notifiche, Face ID annullato, cambio toggle Impostazioni e rotazione/tema scuro.
- **Passaggio unico a Codex:** collaudare insieme **S-80hero** (`4ee03f0`) e **S-80lock**, eseguire tutte le verifiche pesanti/mancanti su iOS e Android, risolvere eventuali problemi, aggiornare il grafo, unire il proprio lavoro parallelo (Conti collegati / S-83) con S-80hero + S-80lock nella stessa build **2.0 COCI** (solo dopo via libera di Matteo per l’installazione su iPhone con `.cantiere/strumenti/installa-coci.sh`) e consegnare a Matteo la checklist completa delle prove da fare su telefono.

## Riferimento precedente · badge «Da recuperare» card Sentiero (S-80hero)

- **S-80hero (`[~]`):** completato su iOS (`HomeHeroCard.swift`, `DashboardView.swift`) e Android (`ui/screens/HomeScreen.kt`). L’intero badge «Da recuperare» della card Sentiero mantiene icona, colori, bordo tratteggiato e layout su due righe, diventa cliccabile come pulsante (`Button` / `Role.Button`) e apre **Movimenti → Da rimborsare → Aperti** riusando il callback esistente di «Vedi tutti» (`openReimbursements` / `onOpenReimbursements`).
- **Visibilità ON/OFF e previsioni:** il badge usa il totale dei crediti aperti residui (`openCreditsTotal > 0`) e resta visibile anche con «Includi nelle previsioni» OFF, mentre «Saldo atteso a fine mese» e «A conti fatti» continuano a usare `appliedCredits` (quindi escludono i crediti con OFF). Se con OFF (o senza crediti applicati) non ci sono movimenti pianificati, il footer mostra solo il badge senza introdurre un saldo atteso ridondante. Con crediti assenti o tutti saldati il badge è nascosto. Saldi nascosti, VoiceOver/TalkBack e caratteri grandi (AX-XL / fontScale 1.6×) verificati.
- **Verifiche iOS (`iPhone 18 Pro B`, iOS 27.2):** `HomeHeroFooterTests` 6/6, `SplitConsumersTests` 9/9 (15 esecuzioni sulle 7 lingue), `HomeHeroCreditsNavigationUITests` 3/3 (tocco + reset da Saldati, ON/OFF Home e Conti, saldi nascosti + AX-XL), `HomeTrailCreditsUITests` 2/2 — totale 20/20 test (26 esecuzioni), 0 errori, 0 runtime warnings.
- **Verifiche Android (`Bucktrail_API_36` + JVM):** `assembleDebug`, `lintDebug`, `compileDebugAndroidTestKotlin` verdi; unit mirati `HomeHeroFooterStateTest` 6/6 + `SplitConsumersTest` 2/2 verdi; Compose UI `HomeHeroCreditsUiTest` 4/4 su `Bucktrail_API_36` verdi (tocco + `Role.Button` + OFF con pianificati, OFF senza pianificati senza saldo atteso ridondante, crediti saldati, saldi nascosti + fontScale 1.6×). Nella suite unitaria completa `testDebugUnitTest` (629/630, 3 skipped) fallisce 1 test preesistente non correlato (`OverduePlannedMovementsTest.kt:38`, dovuto all’esclusione dei giroconti pianificati introdotta in S-83).
- **Grafo:** aggiornato con `graphify update .`. Nessuna installazione su telefoni né pubblicazione. Prossimo: collaudo del diff di S-80hero (e conferma di Matteo per S-83 §23.9).

## Riferimento precedente · gestione conti collegati e passaggio UI ad Antigravity

- **S-80hero:** task e criteri in PIANO. Badge crediti Sentiero cliccabile con la navigazione esistente e visibile anche con previsione OFF. Esecuzione assegnata ad Antigravity via CLI, da avviare da Matteo.
- **S-83:** proposta per «Conti collegati», strumenti, sorgenti e regole di blocco in §23.9. Serve confermare il flusso prima dell’implementazione. Nessuna modifica al codice.

## Riferimento precedente · correzione secondo avviso del giroconto

- **Correzione:** l’avviso collegato mostra il percorso del giroconto registrato e «Collega avviso». Il collegamento riusa la coppia in Movimenti anche se la data contabile o il conto sono cambiati dopo la prima conferma. L’importo richiesto resta quello registrato. Cambia solo lo stato della bozza, senza nuove scritture dei conti.
- **Verifiche:** iOS 11 test mirati verdi, compreso il secondo avviso dopo modifica della data e del conto, tentativi incompatibili e conferme concorrenti. Android 19 test mirati e build Debug verdi. Collaudo del diff e grafo aggiornato.
- **iPhone:** 2.0 COCI installata sopra Bucktrail con lo script di progetto. CoreDevice conferma app installata, versione 2.0 build 3. Xcode ha ripetuto il diagnostico SwiftCompile con exit code 0 e l’avviso AppleSignIn già visto.
- **Prova aperta:** Matteo può riaprire la seconda bozza esistente in Demo e collegarla al giroconto. Cercare una sola riga e gli stessi saldi dopo il collegamento. Indicazioni in PER-MATTEO e progetto S-83 §23.8.

## Riferimento precedente · installazione COCI e checklist S-83

- **Installato su iPhone:** Bucktrail 2.0 COCI da `dfa5d1c` con lo script ufficiale sopra l’app. CoreDevice conferma installazione riuscita di `com.bucktrail.app`, versione 2.0 build 3. La release contiene il filtro, i giroconti manuali e bancari e la card Sentiero.
- **Verifica:** lo script è terminato con exit code 0. Xcode ha ripetuto il diagnostico SwiftCompile con exit code 0 e l’avviso su AppleSignIn già visto nelle installazioni precedenti. Nessuna prova funzionale sui dati reali.
- **Matteo:** `PER-MATTEO.md` contiene testi da copiare, risultati attesi e istruzioni per Comandi, Demo e prova con le prossime notifiche effettive.
- **Ripresa:** §23.8 del progetto S-83. Raccogliere gli esiti, completare i casi di rettifica e poi S-83n.

## Riferimento precedente · giroconti bancari e card Sentiero

- **Giroconti bancari:** revisione «Trasferimento tra conti» su iOS e Android. Servono due conti attivi distinti, conferma esplicita e importo valido. Titolo «Trasferimento», senza categoria. Le due scritture alimentano i conti e compaiono come una riga.
- **Riconciliazione:** riferimenti qualificati conservati come impronte, ID stabili per entrambi i lati, verifica dei movimenti già collegati e conferme serializzate localmente. Conti, importi o collegamenti incompatibili richiedono revisione. L’autosuggerimento usa criteri più restrittivi e i soli avvisi di importo simile non vengono uniti.
- **Home:** rimossi numero e delta dei pianificati dalla card Sentiero. Il badge «Da recuperare» mostra etichetta e importo su due righe. A caratteri di accessibilità va sotto il saldo atteso. Previsione e opzione di inclusione dei crediti conservate.
- **Verifiche:** iOS 24 test mirati e 2 prove UI verdi, schermate iPhone ispezionate in italiano normale e Accessibilità XL. Android 31 test mirati e build Debug verdi. Prove con avvisi sintetici, inclusi riferimento in ritardo, modifica del conto, movimento singolo già registrato e tentativi concorrenti. Nessuna prova bancaria reale o installazione su telefoni. Grafo aggiornato.
- **Ripresa:** §23.8 del progetto S-83. Aperti i casi di aggiornamenti delle operazioni già confermate, la prova con notifiche vere e la memoria di sistema S-83n.

## Riferimento precedente · giroconti manuali S-83

- **Giroconti su iOS e Android:** una riga in Movimenti con importo senza segno, percorso da conto a conto e titolo facoltativo. «Trasferimento» è il titolo predefinito. Il modulo e la riga non mostrano categoria.
- **Contabilità:** le due scritture collegate aggiornano i saldi correnti. Il raggruppamento e le azioni riconoscono gli ID con maiuscole diverse e le coppie importate con orari diversi nello stesso giorno. I giroconti restano fuori da statistiche, spese fisse, budget e previsione, che ora esclude anche quelli ancora da effettuare.
- **Verifiche iOS:** 20 test mirati verdi e un test UI su iPhone 18 Pro B. Il test crea un giroconto con titolo, verifica una riga senza segno e riapre il modulo, verificando titolo e assenza di categoria nella scheda.
- **Verifiche Android:** 30 test mirati, build Debug, creazione e conferma del giroconto e aggiornamento di una coppia con ID misto sull’emulatore API 36. I due test strumentali passano eseguiti separatamente. Nel primo avvio congiunto, il secondo test ha lasciato entrambe le gambe pianificate.
- **Collaudo del diff:** risolti i casi di identificativo e orario individuati dal collaudatore indipendente. Grafo aggiornato.
- **Ripresa:** §23.7 del progetto S-83. Aggiungere i giroconti nella cassetta bancaria con il titolo «Trasferimento», poi completare l’aggiornamento delle operazioni già confermate e il collaudo del filtro. S-83n resta successivo. Nessuna installazione su telefoni reali.

## Riferimento precedente · valute, titoli e identificativi S-83

- **Fatto su iOS e Android:** lettura delle cifre Unicode e dei codici valuta qualificati. Simboli ambigui e conflitti lasciano l'importo da completare. Gli importi di saldo e commissioni restano esclusi. La valuta effettiva della bozza è confrontata con quella corrente anche al momento della conferma.
- **Conti e nomi:** se sono presenti più identificativi discordanti non si propone un conto e non si usa quel riferimento per saldare una preautorizzazione. Il filtro conserva il beneficiario quando lo riconosce e oscura i numeri carta completi, anche raggruppati, prima della bozza o del testo da insegnare.
- **Verifiche:** 171 vettori condivisi e identici, 14 test iOS, 1 UI di regressione su iPhone 18 Pro B e 21 test Android più assembleDebug verdi. Collaudo indipendente del diff con correzioni riviste a lettura. Grafo aggiornato.
- **Ripresa:** §23.6 del progetto S-83. Aperti giroconti, aggiornamenti di operazioni confermate e prova con notifiche vere. Completare il filtro prima di S-83n. Nessuna decisione necessaria per il lavoro sul Mac. Per l'installazione di 2.0 COCI sull'iPhone serve il via di Matteo.

## Riferimento precedente · autorizzazioni e conferme

- **Fatto su iOS e Android:** distingue riconsegna e movimenti simili. Una preautorizzazione esplicita resta in attesa. Addebito e rilascio si collegano con riferimento, sorgente e carta compatibili. Il rilascio anticipato rimane riconoscibile anche dopo il riavvio. Rimborsi effettivi separati. Un OTP non può chiudere una bozza.
- **Conferma:** ID stabile della bozza, controllo sullo stato corrente e recupero di una riga già scritta se la cassetta non è stata aggiornata. Nessun cambio allo schema dei movimenti. Il test iOS verifica che il retry non sovrascriva la riga né apprenda una seconda volta.
- **Verifiche:** 13 test iOS su iPhone 18 Pro B e 20 test Android più assembleDebug, tutti verdi. Vettori condivisi identici, sette lingue, grafo aggiornato. Collaudo indipendente del diff con correzioni verificate a lettura. Nessuna prova di questo giro su telefoni reali.
- **Ripresa:** §23.2 e §23.5 del progetto S-83. Aperti gli aggiornamenti di operazioni già confermate, la riconciliazione fra sorgenti, trasferimenti e i casi residui del filtro. S-83n resta nel piano per la memoria SQLite condivisa. La COCI sull'iPhone di Matteo è ancora quella precedente.

## Riferimento precedente · filtro e piano di passaggio

- **App:** filtro e conferma aggiornati su iOS e Android. Nessun primo conto o direzione presunti. Una regola generica di banca già presente resta nello store ma non precompila un conto. Le associazioni per carta riconosciuta continuano a funzionare. Importo e titolo conservano i campi interpretabili nelle bozze incomplete. Il parser separa saldo, commissioni e importo addebitato dove i segnali sono chiari, e taglia i metadati dal titolo.
- **Verifiche:** 10 test mirati iOS (incluse suite stress, store e motore), 1 regressione UI iOS sul conto obbligatorio (build Debug, iPhone 18 Pro B), 19 test mirati Android e assembleDebug verdi. I 153 vettori condivisi sono identici e passano su entrambe le piattaforme. Grafo aggiornato.
- **Piano:** progetto-s83-notifiche-banca.md §23 con fasi, dipendenze, file, prove e istruzioni di passaggio. I precedenti campioni di Matteo sono stati eliminati. Test iniziali con sintetici e corpus già presente. La prova reale userà notifiche future.
- **Aperto:** estendere il filtro ai casi rimanenti della §23.2, sistemare ciclo di vita e conferme concorrenti, costruire la memoria di sistema S-83n, collaudo indipendente e prove sui telefoni. Nessuna installazione su iPhone di Matteo. La suite completa e l'interfaccia Android non sono state eseguite.

## Riferimento precedente · piano esecutivo

- Confermato nel codice il ripiego su primo conto su iOS e Android. Identificati il ripiego iOS su uscita in caso di direzione ignota e i limiti dell’estrazione di importo ed esercente.
- Ordine esecutivo e criteri di verifica in §22.8. Campioni della banca di Matteo in PER-MATTEO. Il codice non è stato modificato.

## Riferimento precedente · inventario della memoria

- Inventario dei flussi iOS e Android nella §22.7 del progetto S-83: associazioni persistenti, contesto dal dato esistente e dati estranei all’apprendimento. Verificati grafo, modelli e file mirati.
- Aggiornato S-83n. È progettazione, codice e verifiche funzionali restano da realizzare.

## Riferimento precedente · architettura della memoria

- S-83 include filtro e memoria di sistema. S-83n realizza un grafo di associazioni tipizzate in SQLite locale dedicato per account, usato da cassetta, manuale, Siri, conti e rimborsi.
- Specifica, scelta e criteri di verifica in progetto-s83-notifiche-banca.md §22.6. Implementazione aperta.

## Riferimento precedente · ricerca

- Ricerca, architettura proposta, contratto dei campi e piano di verifica in progetto-s83-notifiche-banca.md §22. La memoria impara dalle azioni salvate e serve banca, inserimento manuale, Siri, conti e crediti.
- Verificati i punti di integrazione esistenti via grafo e lettura dei file mirati. Il codice non è stato modificato.
- Aperti implementazione, misure su un corpus reale indipendente e scelta sulla sincronizzazione tra dispositivi.

## Riferimento precedente · filtro generico

- Matteo conferma la ricezione su iPhone. Il filtro corrente assegna Portafoglio, può perdere l’importo e conserva descrizioni troppo lunghe.
- Estesi nel progetto S-83 §0.1 gli esiti e i casi di accettazione del filtro generico. Lavoro di specifica, codice da implementare.
- Prossimo punto con Matteo: memoria degli identificativi e collegamenti ai crediti.

## Riferimento precedente · collaudo Siri e Tocco posteriore

- Matteo conferma su Bucktrail 2.0 COCI spesa ed entrata via Siri e Tocco posteriore. S-83siri chiuso.
- S-83 resta aperto per le modifiche alle Notifiche banca e la prova della prima bozza. In attesa dei dettagli di Matteo.

## Riferimento precedente · checkpoint locale del 2026-12-04 15:54

- **Collaudo di Matteo:** pulsante + di Bilancio Sentiero funzionante sull’iPhone. S-83siri-ui chiuso.
- **Ripresa:** leggere CHECKPOINT.md (`checkpoint-2026-12-04-1554`). Controlli rapidi eseguiti. Restano le prove già registrate in PER-MATTEO.

## Installazione e collaudo

- **S-83siri-ui:** la schermata Automazioni Siri indica che spese ed entrate sono già pronte. Saldo conti mostra la frase «Ehi Siri, Bilancio Sentiero» e il pulsante + allineato a destra. Il modello iCloud fornito da Matteo contiene la sola azione Controlla saldo di Bucktrail.
- **Collaudo:** due test UI verdi, italiano con testo L e tedesco AX-XL. Ispezionate le schermate e verificato sul simulatore il pannello di importazione Apple con «Aggiungi comando rapido». Localizzazioni controllate in sette lingue.
- **Installazione verificata:** 2.0 COCI installata sopra Bucktrail con `installa-coci.sh`, dispositivo conferma 2.0 build 3. Il log riporta il diagnostico SwiftCompile con exit code 0 e l’avviso di deprecazione già osservati.

## Conferma precedente di Siri

- **Saldo conti verificato su iPhone da Matteo:** «Ehi Siri, Bilancio Sentiero» attiva il comando personale con l’azione «Controlla saldo» di Bucktrail. La prova risolve la scelta Bucktrail o Wallet per questo percorso.

## Versione installata

- **S-83siri, selezione Bucktrail o Wallet:** Matteo conferma la scheda a righe e segnala che Siri chiede quale app usare. Sostituite le due frasi generiche di Saldo conti con «Mostra il riepilogo conti di Bucktrail». Guida e localizzazioni aggiornate nelle sette lingue.
- **Collaudo e installazione:** 6 test superati (17 esecuzioni contando i casi parametrici). Release firmata con una sola frase registrata e scheda a righe presente. Installazione sopra Bucktrail con `installa-coci.sh`, dispositivo conferma 2.0 build 3. Il log riporta il diagnostico SwiftCompile con exit code 0 e l’avviso di deprecazione già osservati.

## Installazione precedente e scheda a righe

- **Installazione verificata:** 2.0 COCI da `f95713c`, con scheda Siri Saldo conti a righe, sopra Bucktrail con `installa-coci.sh`. Il dispositivo conferma 2.0 build 3. Il log Xcode ripete il diagnostico SwiftCompile con exit code 0 e l’avviso di deprecazione già osservati. Lo script ha completato l’installazione.
- **Aperto:** Matteo apre Bucktrail e verifica la scheda con «Ehi Siri, controlla saldo Bucktrail».

## Modifiche installate e verifiche

- **S-83siri, Saldo conti:** sul telefono Siri ha compattato il dialogo in un paragrafo. Il comando restituisce ora una scheda SwiftUI con il titolo e una vista di testo per ogni riga. Mantiene il dialogo completo per la lettura vocale.
- **Verifica:** 4 test unitari mirati superati. Release 2.0 COCI firmata, profilo valido per l’iPhone COCI; nei metadati Saldo conti espone dialogo e scheda.

## Installazione precedente

- **Installazione verificata:** 2.0 COCI da `ad658c7` installata sopra Bucktrail sull’iPhone con `installa-coci.sh`. Il dispositivo conferma `com.bucktrail.app` 2.0 build 3. Lo schema dati è lo stesso. Xcode ha emesso un diagnostico anomalo di compilazione con exit code 0 e l’avviso di deprecazione in AppleSignInCoordinator. Lo script è terminato con exit code 0 e il dispositivo ha confermato l’installazione.
- **Aperto:** dopo aver aperto Bucktrail una volta, Matteo prova spesa, entrata e saldo con Siri sull’iPhone.

## Modifiche installate e collaudo

- **S-83siri:** dialoghi Siri per spese ed entrate con richieste naturali di descrizione, importo e conto. La categoria viene chiesta quando per quella descrizione non c’è un riscontro nello storico o un suggerimento. Conto o categoria non riconosciuti richiedono un nuovo tentativo prima del salvataggio.
- **Saldo conti:** introduzione e righe puntate con nome, saldo e valuta, in ordine decrescente di saldo e alfabetico a parità. Conti esclusi dal totale inclusi e conti archiviati omessi.
- **Collaudo:** 605 unitari superati e 4 saltati secondo configurazione. Il test di integrazione StoreKit si è fermato nella suite completa ed è stato escluso dal rilancio. Due test UI di Automazioni superati (italiano e tedesco AX-XL). Localizzazioni verificate in tutte le 7 lingue. Il simulatore ha mostrato la frase di avvio in Siri, senza arrivare al dialogo.

Checkpoint di riferimento: `checkpoint-2026-12-03-1819` (locale).
