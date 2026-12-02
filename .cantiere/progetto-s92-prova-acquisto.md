# Progetto S-92 — 7 giorni di prova gratis, poi 4,99 € una tantum (iOS + Android)

> Architetto (Claude Code · Opus), 2026-12-01, lavoro notturno. **Proposta: va approvata (S-92z) prima del codice.**
> **Per chi esegue:** file autosufficiente. Leggi §1–§6 e la sezione del tuo task in §16. Non serve la chat.
> Legato a `.cantiere/progetto-s89-login.md` (account): leggerlo per §4 (sessione), §8 (cancellazione), §10 (logout/cambio utente).
> Ramo previsto `feature-acquisti` da `main` dopo la riunione S-89. Nessun codice scritto: solo progetto.

---

## 0. Indice
1. Obiettivo · 2. Stato attuale (codice) · 3. Regole Apple/Google verificate · 4. Come si fa la prova (opzioni e scelta) · 5. Decisioni dell'architetto ·
6. Diritti (entitlement): modello dati e macchina a stati · 7. Cosa resta usabile dopo la prova · 8. Acquisto, ripristino, più dispositivi, account ·
9. Verifica e server Supabase · 10. Anti-frode · 11. Offline, pending, Ask to Buy · 12. Utenti esistenti al lancio · 13. Prezzi, tasse, incasso ·
14. Paywall e testi · 15. Legame con S-83 e banca · 16. Task · 17. Configurazione store (Matteo) · 18. Test e sicurezza · 19. Rischi ·
20. Decisioni da approvare da Matteo

Fonti verificate il 2026-12-01 (web): App Store Review Guidelines (testo attuale di 3.1.1, 3.1.3(b), 5.1.1(v)); App Store Connect Help
«Turn on Family Sharing»; Apple Newsroom 2026-08 «changes for apps in the European Union»; Apple News ott. 2025 (offer codes per tutti i tipi
di IAP, promo code IAP ritirati dal 26-03-2026); note di rilascio Play Billing Library (9.0.0 del 2026-05-19, 9.1.0 del 2026-06-18);
Android Developers Blog 2026-06 «Play expanded billing»; riferimento API `purchases.productsv2`; documentazione «one-time products: purchase
options and offers». Dove scritto **«non verificato»** manca la fonte primaria.

---

## 1. Obiettivo
Chi installa Bucktrail usa **tutto** gratis per **7 giorni**; poi, per continuare ad aggiungere e modificare, paga **4,99 € una volta sola**
(prezzo locale nelle altre valute). Nessun abbonamento, nessun rinnovo. **I dati non si perdono mai**: dopo la prova senza acquisto l'app resta
aperta in **sola lettura** con esportazione e backup sempre possibili. Su iOS e Android; l'acquisto si ripristina su ogni dispositivo dello
stesso account store e, con l'account Bucktrail, vale anche sull'altra piattaforma (D2).

Fuori da v1: abbonamento del collegamento bancario (S-61, futuro, separato), regali, codici sconto pubblici, condivisione in famiglia (D4).

---

## 2. Stato attuale (letto nel codice il 2026-12-01)

| Cosa | iOS | Android |
|---|---|---|
| Acquisti in-app | **nessuno** (nessun `StoreKit` nel codice) | **nessuno** (nessuna libreria Billing in `app/build.gradle*`) |
| Piattaforma minima | `IPHONEOS_DEPLOYMENT_TARGET = 26.5`: StoreKit 2 completo (`Product`, `Transaction`, `AppTransaction`, viste StoreKit) | `minSdk 26`, `targetSdk 36`, `compileSdk 36`, `versionName 0.1.0` |
| Login | **obbligatorio** (`RootView` mostra il login se `!auth.isLoggedIn`; S-89 lo sostituisce con `AuthWelcomeView`) | **facoltativo** (DECISIONI «Account facoltativo su Android»): l'app funziona offline senza account |
| Demo | `@AppStorage("demoModeEnabled")`, contenitore SwiftData separato `demo.store`, banner demo (`MoneyTrackerApp.swift` ~r. 18, 107–133, 520–560) | database Room separato `bucktrail-demo.db`, `Repository.switchTo` |
| Scritture fuori dall'app | Siri/Comandi: `Intents/AddExpenseIntent.swift`, `AddMovementIntent.swift` (zona intoccabile) | `shortcuts/QuickAddActivity.kt`, `QuickAddTileService.kt`, `BalanceWidget.kt`, `ShortcutSetup.kt` |
| Export/backup | `Export/BackupExport.swift` (backup v2), `PDFReportGenerator.swift`, `SplitExport.swift` | `export/` (`JsonExport` v2) |
| Server | Supabase `zblpzufsikxhuzdtcucg`; S-89 introduce `03_CODICE/supabase/functions/` (Edge Functions Deno) | idem |
| Store | **nessun account Apple Developer** (`banca-modello-economico.md` §10: iscrizione Individual dopo il gate social del 6/12); Play Console: **stato non verificato** nei file | |

Conseguenza: oggi **non esistono utenti pubblici** (nessuna app negli store). Gli «utenti esistenti» sono Matteo e i suoi tester (§12).

---

## 3. Regole Apple e Google (verificate)

### 3.1 Apple
- **3.1.1, prova per app non in abbonamento** (testo attuale): *«Non-subscription apps may offer a free time-based trial period before presenting
  a full unlock option by setting up a Non-Consumable IAP item at Price Tier 0 that follows the naming convention: "XX-day Trial." Prior to the
  start of the trial, your app must clearly identify its duration, the content or services that will no longer be accessible when the trial
  ends, and any downstream charges the user would need to pay for full functionality.»*
- **3.1.1, sblocchi propri vietati**: *«Apps may not use their own mechanisms to unlock content or functionality, such as license keys …»* →
  lo sblocco pubblico passa **solo** da IAP. I «regali» manuali dal server sono ammessi solo per account interni di prova (§12).
- **3.1.1, ripristino**: *«you should make sure you have a restore mechanism for any restorable in-app purchases»* → pulsante «Ripristina acquisti».
- **3.1.3(b) Multiplatform Services**: *«Apps that operate across multiple platforms may allow users to access content, subscriptions, or features
  they have acquired in your app on other platforms … provided those items are also available as in-app purchases within the app.»* → l'acquisto
  fatto su Android può sbloccare iOS (D2), perché lo stesso sblocco è acquistabile anche su iOS.
- **5.1.1(v)**: login solo se l'app ha funzioni legate all'account (Bucktrail: sync) e cancellazione account in app (già fatta, S-89 §8).
- **Family Sharing**: si accende per singolo prodotto e **non si può più spegnere** (App Store Connect Help). Vedi D4.
- **Commissione**: dal 1° ottobre 2026 nell'UE **15 %** per chi è nel Small Business Program (Apple Newsroom 2026-08; 26 % standard). Nessuna
  commissione di pagamento separata citata nella fonte.
- **Offer code**: da ottobre 2025 valgono anche per i non consumabili; i promo code per IAP non si creano più dal 26-03-2026. Un thread del forum
  sviluppatori segnala riscatti falliti su non consumabili («This promotional offer is not available»): **funzionamento non verificato**, si prova in S-92t.

### 3.2 Google
- **Play Billing Library**: ultima trovata **9.1.0** (2026-06-18); 9.0.0 del 2026-05-19 con API poco cambiate rispetto a 8 (la versione «di rottura»).
  L'impresa usa l'**ultima 9.x stabile** al momento del lavoro e la scrive nel commit. Obbligatori: `enablePendingPurchases(PendingPurchasesParams…enableOneTimeProducts())`,
  `queryProductDetailsAsync` (le API `SkuDetails` non esistono più dalla 8).
- **Prodotti una tantum**: opzioni d'acquisto «Buy» e «Rent»; offerte solo **sconto** e **preordine**. **Nessuna prova gratuita** per i prodotti
  una tantum (le prove sono degli abbonamenti) e niente prodotti a 0 € (prezzo minimo imposto da Play Console; valore esatto **non verificato**).
- **Riconoscimento (acknowledge) entro 3 giorni**, altrimenti Google rimborsa da solo (guida all'integrazione Play Billing; regola nota, testo
  attuale **non riletto stanotte** → l'impresa la ricontrolla e la cita nel commit).
- **Commissioni EEA dal 30-06-2026**: servizio **10 %** sul primo milione di dollari l'anno + **5 %** di billing se si usa la fatturazione Play =
  **≈ 15 %** (Android Developers Blog 2026-06). Somma dei due e applicazione esatta agli acquisti una tantum: **da confermare in Play Console** (S-92q2).
- **Verifica server**: `purchases.productsv2.getproductpurchasev2` (Android Publisher API v3, scope `androidpublisher`), con stato di
  riconoscimento; rimborsi/annulli: `purchases.voidedpurchases.list`.
- **Accesso da contenuto comprato su iOS**: la policy Play sui pagamenti per «consumo di contenuti acquistati altrove» **non è stata riletta
  stanotte**: si ritiene ammesso purché l'app non inviti a pagare fuori da Play. Da confermare in S-92v prima di attivare D2 su Android.

---

## 4. Come si fa la prova di 7 giorni (opzioni e scelta)

| # | Opzione | Pro | Contro | Esito |
|---|---|---|---|---|
| A | **iOS: IAP non consumabile a 0 € «7-day Trial»** (3.1.1) | è la via **scritta** da Apple; la data d'inizio è `purchaseDate` **firmata da Apple** (non si trucca cambiando l'orologio); sopravvive a reinstallazione e cambio telefono (`Transaction.currentEntitlements`); è legata all'ID Apple, quindi un nuovo account Bucktrail **non** regala una prova nuova | un foglio App Store in più (Face ID) all'inizio; non esiste su Android | **Scelta per iOS** |
| B | Prova locale gestita dall'app (data salvata sul dispositivo) | semplice, offline, uguale sulle due piattaforme | su iOS non è la via di 3.1.1 (rischio rifiuto «meccanismo proprio»); azzerabile reinstallando o cambiando orologio | **Scelta per Android** (unica possibile senza account), rinforzata da C e §10 |
| C | Prova legata all'account sul server (`trial_started_at`) | vale su tutti i dispositivi e le piattaforme dell'account | Android senza account non l'avrebbe; offline al primo avvio non parte; un nuovo account = nuova prova | **Scelta come ancora in più**: se c'è un account, vale **la data più vecchia** tra A/B e C |
| D | App a pagamento (4,99 € al download) senza prova | zero codice | non è ciò che Matteo ha chiesto; meno download | Scartata |
| E | iOS: prova automatica dalla data di download (`AppTransaction.originalPurchaseDate`) | zero tocchi per l'utente | non è la via di 3.1.1; conta anche i giorni in cui l'app non è mai stata aperta | Scartata |
| F | Abbonamento con prova gratuita introduttiva | prova nativa negli store | **è un abbonamento**: contraddice «4,99 € una volta» (DECISIONI 2026-11-17) | Scartata |

**Scelta: A su iOS, B su Android, C su entrambe quando c'è un account.** La prova **parte solo con un tocco esplicito** su «Inizia 7 giorni gratis»
(su iOS è l'acquisto a 0 €; su Android un tocco nella stessa schermata, per parità). Prima del tocco il testo dice durata, cosa si blocca dopo e il
prezzo (obbligo 3.1.1). Durata: **168 ore esatte** (7 × 24 h) dall'inizio, non «7 giorni di calendario».

---

## 5. Decisioni dell'architetto

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| E1 | **Due prodotti iOS**: `bucktrail.full` (non consumabile, 4,99 €) e `bucktrail.trial7d` (non consumabile, 0 €, nome di riferimento «7-day Trial»). **Un prodotto Android**: `bucktrail.full` (una tantum, opzione «Buy», 4,99 €). | §4. Stesso ID sulle due piattaforme = meno confusione nel server. | Un ID diverso per piattaforma. |
| E2 | **StoreKit 2 puro** (`Product.products`, `product.purchase(options:)`, `Transaction.updates`, `Transaction.currentEntitlements`, `AppStore.sync()`); nessuna libreria esterna (niente RevenueCat). | iOS 26.5: tutto disponibile; meno dipendenze e nessun terzo che vede i dati d'acquisto. | RevenueCat (gratis fino a una soglia, ma terzo in più nella privacy e dipendenza). |
| E3 | **Play Billing Library 9.x** dietro un'interfaccia `BillingGateway` (finta nei test). | Testabile senza Play; la libreria si aggiorna in un posto solo. | Chiamate dirette dalla UI. |
| E4 | **Verifica sul dispositivo per sbloccare** (iOS: solo `VerificationResult.verified`; Android: stato `PURCHASED` + firma RSA del JSON con la chiave pubblica di licenza di Play Console) **+ verifica sul server solo per il passaggio tra piattaforme** (Edge Function, §9). | L'app funziona senza account (Android) e offline; StoreKit 2 verifica già la firma JWS; il server serve **solo** dove protegge qualcosa: l'acquisto fatto su un'altra piattaforma. | Server obbligatorio per sbloccare (blocca chi non ha account e chi è offline); solo dispositivo (niente acquisto valido tra iOS e Android). |
| E5 | **Una funzione pura `EntitlementPolicy`** per piattaforma, con **vettori JSON condivisi**, decide lo stato da: acquisti store, diritto dal server, inizi della prova, ora affidabile. | Una regola, due implementazioni identiche e verificate dagli stessi casi. | Logica sparsa nelle viste. |
| E6 | **Mai togliere lo sblocco per un errore**: si passa da «completo» a «sola lettura» solo con una **prova positiva** (rimborso/revoca firmati, o risposta store riuscita senza l'acquisto). Rete giù, Play assente, StoreKit lento → resta l'ultimo stato buono. | Un cliente pagante bloccato è il danno peggiore (recensioni, rimborsi). | Bloccare in dubbio. |
| E7 | **Sola lettura, non chiusura**: dopo la prova senza acquisto si vede tutto, si esporta tutto, sync e Protezione avanzata continuano (§7). | Promessa «i dati non si perdono mai»; GDPR (portabilità). | Bloccare l'app. |
| E8 | **Ora affidabile** (`TrustedClock`, §10.2): ora del server (`Date` della risposta Supabase) + «non si torna indietro» + tempo dall'accensione. | Cambiare l'orologio non allunga la prova. | Fidarsi dell'orologio del telefono. |
| E9 | **`appAccountToken` = `user_id` Supabase** nell'acquisto iOS; **`obfuscatedAccountId` = SHA-256 esadecimale di `user_id`** su Android (se c'è account). | Il server rifiuta di legare un acquisto a un account diverso da quello che l'ha fatto (§9.3). | Nessun legame (un acquisto potrebbe sbloccare infiniti account). |
| E10 | **Codice nuovo in cartelle nuove**: iOS `MoneyTracker/Store/`, Android `com.bucktrail.android.store`, server `03_CODICE/supabase/` (come S-89 L11). Nessun file in `Sync/`, `Models/`, `Persistence/`, `Domain/`. | Zone intoccabili; regola della root. | Mettere lo stato d'acquisto nel modello SwiftData/Room (migrazione inutile). |
| E11 | **Demo sempre libera** e non consuma la prova. | La demo è la vetrina. | Demo dentro la prova. |
| E12 | **Le ricorrenze e le notifiche non si toccano**: la materializzazione automatica continua anche in sola lettura. | Zone intoccabili; saldi coerenti; all'acquisto non arriva una valanga di movimenti. | Fermare le ricorrenze (codice in zona vietata, saldi sbagliati). |

---

## 6. Diritti: modello e macchina a stati

### 6.1 Ingressi della funzione pura `EntitlementPolicy.evaluate(input) -> Access`
| Campo | iOS | Android |
|---|---|---|
| `storePurchase` | `.verified` di `bucktrail.full` in `Transaction.currentEntitlements` (`ownershipType` qualunque) → `owned`; transazione con `revocationDate` → `revoked`; nessuna → `none`; non ancora letto → `unknown` | `queryPurchasesAsync(INAPP)` riuscita: `PURCHASED` + firma valida → `owned`; `PENDING` → `pending`; lista senza il prodotto → `none`; errore/Play assente → `unknown` |
| `cachedPurchase` | ultimo `owned` visto (Keychain, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) | ultimo `owned` visto (token + JSON + firma in `EncryptedSharedPreferences`/store Keystore già usato da `KeystoreSessionStore`) |
| `serverGrant` | riga `mt_entitlements` dell'utente loggato (§9) valida (`purchase_store` non nullo e `revoked_at` nullo); cache per `user_id` | idem |
| `trialStarts` | `purchaseDate` di `bucktrail.trial7d` (verificata) | `trial.localStart` (con `verified` sì/no, §10.2) in `SharedPreferences` **in chiaro** «store_trial» (non è un segreto; così entra nel Backup automatico Android, che non può ripristinare dati cifrati con chiavi Keystore). L'impresa controlla `android:allowBackup` e le regole di backup esistenti e **non** le cambia per altri dati: se il backup è spento, lo scrive in CONSEGNA (rischio R4). |
| `serverTrialStart` | `mt_entitlements.trial_started_at` (se loggato) | idem |
| `now` | `TrustedClock.now()` | idem |
| `isDemo` | `demoModeEnabled` | database demo attivo |

### 6.2 Regole (in quest'ordine; la prima che vale decide)
1. `isDemo` → **`full(.demo)`** (la demo non è mai bloccata e non tocca la prova).
2. `storePurchase == owned` → **`full(.purchased)`**; aggiorna `cachedPurchase`.
3. `storePurchase == revoked` → cancella `cachedPurchase`, continua dalla regola 5 (rimborso: niente sblocco).
4. `storePurchase == unknown` e `cachedPurchase` presente → **`full(.cached)`** (E6). `storePurchase == none` (risposta riuscita) → cancella la cache.
5. `serverGrant` valido → **`full(.otherPlatform)`** (o `.grant` per account interni).
6. `trialStart = min(tutti gli inizi noti)`; se esiste e `now < trialStart + 168 h` → **`trial(endsAt, remaining)`**.
7. Se esiste `trialStart` → **`expired`**. Altrimenti → **`notStarted`**.
8. In parallelo: `storePurchase == pending` (Ask to Buy / pagamento in contanti Play) aggiunge il flag `purchasePending` (solo testo, §11), **non** sblocca.

Stati in uscita: `full(reason)`, `trial(endsAt, remaining)`, `notStarted`, `expired`, più `loading` finché il primo giro di lettura non è finito
(massimo 3 s; in `loading` l'app si comporta come `full` ma **non** mostra paywall: evita il lampo della schermata d'acquisto al cliente che ha pagato).
`full` e `trial` = **accesso completo**; `notStarted` ed `expired` = **sola lettura** (§7) con testi diversi.

### 6.3 Giorni rimasti
`remaining = endsAt − now`; testo «N giorni» con `N = ceil(remaining / 24 h)`; sotto 24 h «meno di un giorno» (mai «0 giorni»). Vettori: inizio
2026-12-01T10:00Z, ora 2026-12-08T09:59Z → trial, «meno di un giorno»; ora 2026-12-08T10:00Z → expired; ora prima dell'inizio → trial con 7 giorni.

### 6.4 Quando si ricalcola
All'avvio, al ritorno in primo piano, a ogni `Transaction.updates` / `PurchasesUpdatedListener`, dopo login/logout/cambio utente (S-89 §10), dopo
ogni risposta del server, e con un timer che scatta a `endsAt` (così la scadenza avviene anche con l'app aperta). Pubblicato come
`@Observable EntitlementStore` (iOS, `@MainActor`) / `StateFlow<Access>` in `EntitlementRepository` (Android).

---

## 7. Cosa resta usabile dopo i 7 giorni senza acquisto (sola lettura)

| Area | Sola lettura (`notStarted`/`expired`) |
|---|---|
| Vedere tutto: Home, Movimenti, Conti, Budget, Obiettivi, Abitudini, Statistiche, spese divise, cronologia, ricerca e filtri | **sì** |
| What-If (simulazioni, non salvano) | **sì** |
| **Export/backup v2, PDF, CSV, export spese divise** | **sempre sì** (anche se il resto si rompe) |
| Sync (invio delle modifiche in sospeso fatte prima della scadenza, ricezione dagli altri dispositivi) | **sì, invariata** |
| Protezione avanzata: sblocco, chiave di recupero, attivazione/disattivazione | **sì** (è sicurezza, non funzione) |
| Impostazioni: lingua, aspetto, blocco Face ID, notifiche, logout, **elimina account**, **cancella tutti i dati** | **sì** |
| Ricorrenze già impostate (materializzazione automatica) e avvisi | **sì** (E12) |
| Demo | **sì, completa** |
| Creare / modificare / eliminare movimenti, trasferimenti, conti, categorie, budget, obiettivi, abitudini, spese divise e incassi, regole ricorrenti | **no** → paywall |
| **Import** (backup, CSV): scrive dati | **no** → paywall (l'export resta) |
| Siri/Comandi «Aggiungi spesa/movimento» (iOS `Intents/`) | **no**: l'intent risponde «Per aggiungere movimenti serve Bucktrail completo» e non scrive (serve autorizzazione zona `Intents/`, D7) |
| Android: aggiunta rapida (tile, scorciatoia, widget) | **no**: apre l'app sul paywall; il widget del saldo resta visibile |
| Lettura notifiche banca (S-83, quando ci sarà) | **no scrittura**: vedi §15 |

**Come si blocca (iOS)**: un modificatore unico `.requiresFullAccess(reason:)` in `Store/FullAccessGate.swift` da mettere su **ogni** pulsante/azione
che apre un modulo di scrittura o esegue una scrittura (incluse le `swipeActions` e i menu contestuali). In sola lettura sostituisce l'azione con
l'apertura del paywall (`PaywallSheet(context: .writeAttempt)`). **Android**: funzione `guardWrite(onAllowed:)` in `store/FullAccessGate.kt` usata
dagli stessi punti in Compose, più un controllo in `AppViewModel` prima di ogni metodo che scrive (seconda cintura: anche se un pulsante sfugge, la
scrittura non avviene e si apre il paywall).
**Censimento obbligatorio** (S-92d/S-92g): l'impresa elenca in `.cantiere/tmp/s92/punti-scrittura.md` ogni punto trovato con `grep` (iOS:
`modelContext.insert`, `.delete(`, `try context.save`, `Button` dei moduli `Add*View`, `swipeActions`; Android: metodi `suspend fun` di scrittura
in `AppViewModel`/`Repository`) e la riga dove ha messo il blocco. Il collaudatore lo ricontrolla.
**Mai** si cancella o nasconde un dato per lo stato d'acquisto. Nessun dato viene scritto o modificato quando si entra in sola lettura.

---

## 8. Acquisto, ripristino, più dispositivi, account

### 8.1 iOS
1. Avvio app: un `Task` **a vita dell'app** ascolta `Transaction.updates` (creato in `MoneyTrackerApp.init`, prima di tutto: altrimenti le
   transazioni arrivate da Ask to Buy o da altri dispositivi si perdono). Ogni transazione `.verified` → aggiorna lo stato → `await transaction.finish()`.
   `.unverified` → ignorata (log senza dati personali), **non** `finish`.
2. Poi controlla `Transaction.unfinished` (finisce quelle verificate rimaste in sospeso) e legge `Transaction.currentEntitlements`.
3. Acquisto: `product.purchase(options: [.appAccountToken(userID)])` (`userID` = UUID Supabase; iOS è sempre loggato fuori dalla demo).
   Esiti: `.success(.verified)` → finish + stato + server (§9) · `.success(.unverified)` → errore «acquisto non verificato, riprova o ripristina» ·
   `.pending` → §11 · `.userCancelled` → nulla.
4. **Ripristina acquisti**: `try await AppStore.sync()` (chiede l'ID Apple) → rilettura di `currentEntitlements`. Esiti: trovato → «Acquisto
   ripristinato»; niente → «Nessun acquisto trovato per questo ID Apple» con suggerimento «Hai comprato su Android? Accedi con lo stesso account
   Bucktrail» (D2).
5. Stesso ID Apple su un altro iPhone/iPad: lo sblocco arriva da solo (`currentEntitlements`), anche senza «Ripristina».

### 8.2 Android
1. `BillingClient` con `enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())` e
   `enableAutoServiceReconnection()` se presente nella 9.x (altrimenti riconnessione con attesa crescente 1-2-4-8 s, massimo 5 tentativi).
2. Avvio e ritorno in primo piano: `queryPurchasesAsync(QueryPurchasesParams … ProductType.INAPP)`.
3. Acquisto: `launchBillingFlow` con `ProductDetailsParams` di `bucktrail.full` e, se loggato, `setObfuscatedAccountId(sha256hex(userId))`.
4. Ogni `Purchase` con `PURCHASED`: verifica firma (chiave pubblica base64 di Play Console in `BuildConfig`, **non è un segreto**) → stato → **`acknowledgePurchase`
   se `!isAcknowledged`** (tentativi finché riesce; ripetuto a ogni avvio: entro 3 giorni o rimborso automatico) → server (§9) se loggato.
5. «Ripristina acquisti» = nuova `queryPurchasesAsync` (Play non ha un ripristino separato; il pulsante c'è comunque per parità e chiarezza).
6. Stesso account Google su un altro telefono: Play restituisce l'acquisto, sblocco automatico.

### 8.3 Account Bucktrail (legame con S-89)
| Caso | Esito |
|---|---|
| iOS, cambio account Bucktrail sullo stesso iPhone | L'acquisto appartiene all'**ID Apple**, non all'account: resta sbloccato. Il server lo tiene legato al **primo** account che l'ha registrato (§9.3). |
| Android senza account | Sblocco solo da Play (dispositivo). Al primo login, l'app manda l'acquisto al server e lo lega all'account. |
| Logout | Si cancella la cache `serverGrant` di quell'utente; acquisto store e prova locale restano (sono del telefono/dell'account store). |
| Eliminazione account (S-89 §8) | La riga `mt_entitlements` va via in cascata; l'acquisto store resta valido sul telefono e può essere legato a un nuovo account. Testo nella conferma: «Il tuo acquisto resta valido sul tuo ID Apple / account Google». |
| **iOS ↔ Android (D2, consigliato sì)** | Acquisto su una piattaforma + login con lo stesso account sull'altra → `full(.otherPlatform)`. Motivo: la sync iOS↔Android è un punto di forza e la promessa è «paghi una volta»; ammesso da Apple 3.1.3(b) perché `bucktrail.full` è comprabile anche su iOS. Senza account: niente passaggio (non c'è modo di sapere chi sei). |
| Family Sharing (D4, consigliato **spento**) | Se un giorno si accende: le transazioni `familyShared` sbloccano il dispositivo del familiare ma **non** vengono legate a un account sul server (niente passaggio di piattaforma). |
| Più account Bucktrail sullo stesso store | Un acquisto = **un** account sul server. Gli altri account sullo stesso telefono sono sbloccati dallo store locale, non sull'altra piattaforma. |

---

## 9. Verifica e server Supabase

### 9.1 Scelta
- **Sblocco sul dispositivo** (E4): StoreKit 2 verifica la firma JWS e il legame col dispositivo; Play restituisce i propri acquisti + firma RSA.
- **Server solo per**: (a) acquisto valido sull'altra piattaforma; (b) ancora della prova per account; (c) rimborsi visti dal server.
- Motivo: proteggere il server da acquisti falsi ha senso solo dove il server **regala** qualcosa (il passaggio di piattaforma). Un telefono con
  jailbreak/root e app modificata può aggirare qualunque controllo locale anche con un server: spendere lì non rende (§10).

### 9.2 SQL (lo esegue Matteo in S-92q4; file `03_CODICE/supabase/sql/s92-entitlements.sql`, copiato **identico** dall'impresa)
```sql
create table if not exists public.mt_entitlements (
  user_id            uuid primary key references auth.users(id) on delete cascade,
  trial_started_at   timestamptz,
  purchase_store     text check (purchase_store in ('apple','google','grant')),
  purchase_ref       text unique,          -- Apple originalTransactionId | Google orderId | 'grant:<testo>'
  purchase_token_sha text unique,          -- solo Google: sha256 hex del purchaseToken (mai il token in chiaro)
  purchased_at       timestamptz,
  revoked_at         timestamptz,
  environment        text check (environment in ('production','sandbox')),
  updated_at         timestamptz not null default now()
);
alter table public.mt_entitlements enable row level security;
revoke all on public.mt_entitlements from anon, authenticated;
grant select on public.mt_entitlements to authenticated;
create policy "mt_entitlements_select_own" on public.mt_entitlements
  for select to authenticated using (user_id = auth.uid());
-- nessuna policy insert/update/delete: scrivono solo le Edge Function (service role) e la RPC qui sotto

create or replace function public.report_trial_start(p_started timestamptz)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare v timestamptz;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  -- si accetta solo un inizio nel passato recente: un client può solo ACCORCIARE la propria prova
  p_started := least(greatest(p_started, now() - interval '400 days'), now());
  insert into public.mt_entitlements(user_id, trial_started_at) values (auth.uid(), p_started)
  on conflict (user_id) do update
    set trial_started_at = least(coalesce(public.mt_entitlements.trial_started_at, excluded.trial_started_at), excluded.trial_started_at),
        updated_at = now()
  returning trial_started_at into v;
  return v;
end $$;
revoke all on function public.report_trial_start(timestamptz) from public, anon;
grant execute on function public.report_trial_start(timestamptz) to authenticated;
```
La tabella è una tabella `mt_*` collegata a `auth.users`: la cascata di `delete_own_account` (DECISIONI 2026-11-26) la copre da sola. **Non** entra
nella sync né nell'export (è stato del negozio, non dato dell'utente). S-61 (banca) potrà aggiungere colonne o una tabella sorella.

### 9.3 Edge Function `verify-purchase` (`03_CODICE/supabase/functions/verify-purchase/index.ts`, Deno, `verify_jwt` acceso)
- Utente da `supabase.auth.getUser(jwt)`. Solo `POST`, corpo ≤ 16 KB, timeout verso Apple/Google 8 s. Mai nei log: JWS, token, `user_id` completo.
- **Apple** `{platform:"apple", jws:"<Transaction.jwsRepresentation>"}`: verifica con la libreria ufficiale **`@apple/app-store-server-library`**
  (`SignedDataVerifier`, certificati radice Apple inclusi nella funzione, `bundleId` = quello dell'app, `appAppleId` dai segreti, ambiente
  `Production`; `Sandbox` accettato **solo** se il segreto `ALLOW_SANDBOX=true`). Controlli: `productId == "bucktrail.full"`, `revocationDate`
  nullo, `ownershipType == "PURCHASED"`, `appAccountToken` nullo **o** uguale a `user_id` (altrimenti 403 `account_mismatch`).
  `purchase_ref = originalTransactionId`. Compatibilità della libreria con Deno (`npm:` specifier): **non verificata** → se non gira, l'impresa
  verifica la catena x5c e la firma ES256 con `jose` + controllo OID Apple come da documentazione «JWSTransaction» e lo scrive in CONSEGNA.
- **Google** `{platform:"google", productId, purchaseToken}`: token d'accesso del service account (JWT RS256 → `oauth2.googleapis.com/token`,
  scope `androidpublisher`) → `GET …/purchases/productsv2/tokens/{token}` (o `products/{productId}/tokens/{token}` v1 se la v2 non dà ciò che
  serve: l'impresa sceglie e motiva) → controlli: prodotto `bucktrail.full`, stato acquistato, non di prova (`testPurchase`/`purchaseType`) salvo
  `ALLOW_SANDBOX`, `obfuscatedExternalAccountId` nullo **o** uguale a `sha256hex(user_id)`. Se non riconosciuto → `acknowledge` dal server (cintura in più).
  `purchase_ref = orderId`, `purchase_token_sha = sha256(token)`.
- **Legame**: `insert … on conflict (user_id)` aggiorna; se `purchase_ref`/`purchase_token_sha` è già di **un altro** `user_id` → **409 `already_linked`**
  (nessuna modifica). Risposte: 200 `{state:"full"}`; 400 dati mancanti/firma non valida; 403 `account_mismatch`; 409; 502 store non raggiungibile.

### 9.4 Rimborsi e revoche
- **Sul dispositivo** (sempre): iOS `Transaction.updates` porta `revocationDate` e `currentEntitlements` non include più l'acquisto; Android
  `queryPurchasesAsync` non lo restituisce più → sola lettura (regola 3/4 di §6.2).
- **Sul server** (per D2): Edge Function **`apple-notifications`** (`verify_jwt` **spento**: l'autenticità è la firma) riceve le App Store Server
  Notifications **V2**, verifica `signedPayload` con `SignedDataVerifier`, gestisce `REFUND` e `REVOKE` → `revoked_at = now()`, `REFUND_REVERSED` →
  `revoked_at = null`, `TEST` → 200. Sempre 200 dopo una verifica riuscita (anche per tipi ignorati); 400 se firma non valida. Idempotente.
- **Google**: Edge Function **`google-voided-sync`** chiamata **una volta al giorno** da `pg_cron` + `pg_net` con intestazione `x-cron-secret`
  (segreto in Vault): `purchases.voidedpurchases.list` dalle ultime 48 h → `orderId` → `revoked_at`. **Scelta al posto di RTDN/Pub/Sub**: niente
  argomento Pub/Sub, niente verifica dei push OIDC, un giorno di ritardo su un rimborso da 4,99 € è accettabile. RTDN resta possibile in v2 (§17.2 nota).
- La funzione pura riceve `revoked` dal server come `serverGrant` non valido: si toglie solo il passaggio di piattaforma; lo store del dispositivo
  decide per sé.

---

## 10. Anti-frode

### 10.1 Tabella
| Attacco | Difesa | Resta |
|---|---|---|
| Cambiare l'orologio per allungare la prova | iOS: inizio = `purchaseDate` Apple; ovunque `TrustedClock` (§10.2) | offline perenne + orologio rimesso indietro ogni giorno a mano: prova «ferma». Accettato (assurdo, rompe le date dell'app stessa) |
| Reinstallare per una prova nuova | iOS: la prova è un acquisto dell'ID Apple, torna da sola. Android: inizio anche nel backup automatico Android (`SharedPreferences` incluse) e, con account, sul server (min) | Android senza account e senza backup: prova nuova reinstallando, ma l'app riparte vuota (i dati restano solo se esportati/importati a mano). Accettato |
| Nuovo account Bucktrail per una prova nuova | iOS: no (ID Apple). Android: l'inizio locale del telefono resta (min) | Android con dati cancellati + nuovo account. Accettato |
| Cancellare l'app | come reinstallare | — |
| Rimborso dopo l'acquisto | §9.4 | qualche ora (dispositivo) / 24 h (server Google) |
| Revoca Family Sharing | `REVOKE` / `revocationDate` | — |
| Un acquisto per infiniti account | `purchase_ref` unico + `appAccountToken`/`obfuscatedAccountId` (§9.3) | gli account sullo **stesso** telefono restano sbloccati dallo store (corretto: è l'acquirente) |
| Ricevuta falsa inviata al server | verifica firma Apple / interrogazione Google lato server | — |
| Ricevuta sandbox in produzione | `ALLOW_SANDBOX=false` in produzione | — |
| Jailbreak/root, app modificata, hook su StoreKit/Billing | **nessuna difesa locale specifica** (costo > beneficio); il server non concede il passaggio di piattaforma senza prova vera | sblocco locale illegittimo su quel telefono. Accettato |
| Play Integrity | **non usata in v1**: serve solo contro app modificate/dispositivi falsi, richiede chiamate server per ogni controllo | v2 se si vedono abusi |
| Manomettere `trial_started_at` | solo la RPC, che può solo **anticipare** l'inizio | — |
| Leggere i diritti di altri | RLS `user_id = auth.uid()`, nessuna scrittura client | — |

### 10.2 `TrustedClock` (logica pura + adattatori)
Persistito (iOS Keychain «ThisDeviceOnly», Android store cifrato): `hwm` (massima ora vista), `offset` (= ora server − ora dispositivo, può mancare),
`uptimeAtHwm` + `bootId` (iOS: `ProcessInfo.systemUptime` e ora d'avvio del kernel `kern.boottime`; Android: `SystemClock.elapsedRealtime()` e `Settings.Global.BOOT_COUNT`).
- `now() = max(dispositivo + (offset ?? 0), hwm + (uptimeOra − uptimeAtHwm se stesso avvio, altrimenti 0))`; poi `hwm = now()` (scrittura al più ogni 60 s e all'uscita).
- **Ora del server**: al massimo ogni 6 h quando c'è rete, `GET {SUPABASE_URL}/auth/v1/health` con `apikey` (non serve login); si legge l'intestazione `Date`
  (precisione 1 s). Se valida: `offset = server − dispositivo`; `hwm = server` (il server corregge anche un `hwm` sballato da un orologio avanti per errore).
- **Prova Android**: all'inizio si salva `start = now()`, `verified = (offset presente da meno di 6 h)`, `uptimeAtStart`, `bootId`. Al primo contatto
  col server, se `verified == false`: stesso avvio → `start = serverNow − (uptimeOra − uptimeAtStart)`; avvio diverso → `start = min(start, serverNow)`.
- Vettori nel JSON condiviso (orologio indietro, avanti, riavvio, offset assente, server più indietro di `hwm`).

---

## 11. Offline, acquisti in sospeso, Ask to Buy

| Caso | Comportamento |
|---|---|
| Prova che scade offline | Scade lo stesso (ora da `TrustedClock`, nessuna rete necessaria) → sola lettura. |
| Acquistato, offline | iOS: `currentEntitlements` funziona offline. Android: Play di solito risponde dalla cache; se no, `cachedPurchase` (E6). Sempre sbloccato. |
| Acquisto senza rete | Lo store mostra il proprio errore; l'app dice «Serve una connessione per acquistare. I tuoi dati restano qui.» |
| Login/verifica server senza rete | Si riprova al prossimo ritorno della rete (coda in memoria + al prossimo avvio). Lo sblocco locale non aspetta il server. |
| **Ask to Buy** (iOS, minori in famiglia) | `.pending` → testo «Richiesta inviata. Quando verrà approvata, Bucktrail si sbloccherà da solo.» Stato invariato (prova o sola lettura). L'approvazione arriva da `Transaction.updates`, anche giorni dopo e ad app chiusa (al prossimo avvio). Vale anche per l'acquisto a 0 € della prova. |
| **Pending Play** (contanti, metodi lenti) | `PENDING` → stesso testo; **non** si sblocca e **non** si riconosce. Diventa `PURCHASED` → listener o prossima `queryPurchasesAsync` → firma, sblocco, acknowledge. Se annullato → sparisce dalla lista, nessuna azione. |
| Acquisto interrotto (iOS: carta da aggiornare, termini) | Gestito da StoreKit; l'esito arriva da `Transaction.updates`. |
| Riconoscimento Play non riuscito (rete) | Ritentato a ogni avvio/ritorno in primo piano finché `isAcknowledged`; il server lo ritenta anche lui se l'utente è loggato. |

---

## 12. Utenti già esistenti al lancio

Fatti: nessuna app negli store (nessun account Apple Developer, Play Console non verificata) → **nessun utente pubblico da tutelare**. Esistono solo
gli account Supabase di Matteo e dei tester (app installata da Xcode / APK).

| Opzione | Pro | Contro |
|---|---|---|
| a) **Nessun «grandfathering» automatico; ai tester un codice regalo** (Apple offer code per `bucktrail.full`; Play «codici promozionali» del prodotto) | regole Apple rispettate (3.1.1); zero codice | offer code su non consumabili segnalati come difettosi in un thread (non verificato): da provare |
| b) Riga `grant` sul server per gli account creati prima del lancio (una query SQL) | un clic per Matteo | su iOS è un «meccanismo proprio» di sblocco (3.1.1): accettabile **solo** per account interni di prova, non per il pubblico |
| c) Sblocco automatico di tutti gli account esistenti tramite `AppTransaction.originalAppVersion` | è il metodo Apple per il passaggio app-a-pagamento → gratuita | non si applica: l'app non è mai stata venduta |

**Consiglio: a)** per i tester; **b)** solo per gli account di Matteo usati per lo sviluppo e la prova (esempio nel task S-92q4). Decisione D5.

---

## 13. Prezzi, tasse, quanto incassa Matteo

- **Apple**: si sceglie il prezzo per il paese base (Italia, **4,99 €** IVA inclusa, punto di prezzo esistente nella griglia Apple — conferma in
  App Store Connect, **non verificato** stanotte) e Apple calcola gli altri paesi (adeguamento automatico a cambi e tasse). La prova `trial7d` = **Gratis**.
- **Google**: prezzo predefinito 4,99 € e conversione automatica negli altri paesi (Play Console propone i prezzi locali; si possono ritoccare).
- **IVA**: nell'UE gli store vendono al cliente finale e versano loro l'IVA del paese del cliente (Apple e Google sono «fornitori presunti» per i
  servizi digitali: regola UE, applicazione ai singoli store **da verificare con il commercialista**). Il prezzo mostrato è IVA inclusa.
- **Netto per Matteo su una vendita italiana** (IVA 22 %, commissione 15 %): 4,99 ÷ 1,22 = 4,09 € → × 0,85 = **≈ 3,48 €** (come
  `banca-modello-economico.md` §2). In altri paesi UE l'IVA cambia (es. 19 % Germania → ≈ 3,56 €; valori indicativi). Pagamento degli store di
  norma mensile, con soglie minime (**non verificato** per i valori 2026).
- **Small Business Program Apple**: va **chiesto** (modulo) dopo aver accettato il Paid Apps Agreement; senza, 26 % nell'UE (Apple 2026-08) →
  netto ≈ 3,03 €. **Google**: 10 % + 5 % nell'EEA dal 30-06-2026 (iscrizione al livello ridotto e somma esatta **da confermare** in Play Console).
- **Obblighi per un privato in Italia** — **tutto da verificare con il commercialista** (S-92q5): se le vendite sono reddito «occasionale» (redditi
  diversi) o attività abituale con obbligo di Partita IVA; come si dichiarano gli incassi da Apple (Irlanda/Lussemburgo per l'UE, **non verificato**)
  e Google (Irlanda); moduli fiscali USA richiesti dagli store (W-8BEN per la ritenuta USA sulle vendite negli Stati Uniti); comunicazioni DAC7
  degli store verso il fisco; quadro RW se i soldi restano su conti esteri. Già nella lista domande di `banca-modello-economico.md` §8 punto 3.
- **Digital Services Act (UE)**: chi vende nell'UE deve dichiarare in App Store Connect lo stato di «trader» e **i suoi contatti (indirizzo,
  telefono, email) diventano pubblici** sulla pagina dell'app. Va deciso con consapevolezza (D8): un indirizzo/telefono dedicati riducono
  l'esposizione (soluzioni concrete da chiedere al commercialista: domicilio presso lo studio, numero virtuale). Per Google, quali dati di un
  account personale che vende diventano pubblici: **non verificato**.

---

## 14. Paywall e testi

### 14.1 Schermate (iOS `MoneyTracker/Store/Views/`, Android `store/ui/`; mockup S-92m, colori `[?]` Matteo S-92c)
| # | Quando | Contenuto |
|---|---|---|
| P1 **Inizio** | iOS: subito dopo il primo login (o dopo la schermata S-89) se `notStarted`; Android: primo avvio dopo l'introduzione. Chiudibile (resta sola lettura con banner «Inizia la prova») | Titolo; 3 righe di valore (tutto in un'app, niente abbonamento, i dati restano tuoi); **«7 giorni gratis. Poi {prezzo} una volta sola, niente abbonamento.»**; **«Dopo 7 giorni potrai sempre vedere ed esportare i tuoi dati; per aggiungerli o modificarli serve l'acquisto.»** (obbligo 3.1.1); pulsante primario **«Inizia 7 giorni gratis»**; secondario **«Acquista ora · {prezzo}»**; link «Ripristina acquisti»; link «Guarda la demo»; in fondo «Privacy · Termini» |
| P2 **Giorni rimasti** | durante la prova | Impostazioni → «Bucktrail completo»: «Prova: N giorni rimasti» sempre; Home: striscia discreta **solo negli ultimi 2 giorni** («Ultimo giorno di prova · Acquista»), chiudibile una volta al giorno |
| P3 **Scadenza** | primo avvio in `expired` (una volta), poi a ogni tentativo di scrittura | «La prova è finita. I tuoi dati sono al sicuro: puoi vederli ed esportarli quando vuoi.» + Acquista + Ripristina + «Esporta i miei dati» (porta all'export esistente) + «Non ora». Banner fisso piccolo «Sola lettura · Sblocca» in alto |
| P4 **Acquisto** | foglio di sistema | stati: in corso (pulsanti disabilitati), in attesa (§11), errore (testo + Riprova), annullato (niente) |
| P5 **Grazie** | dopo `full(.purchased/.otherPlatform)` nuovo | «Grazie! Bucktrail è tuo per sempre.» una volta sola; poi Impostazioni mostra «Acquistato» (+ «su Android» / «su iPhone» per `.otherPlatform`) |
| Impostazioni | sempre | sezione «Bucktrail completo»: stato, Acquista, Ripristina, (Android) «Gestisci su Google Play» |

- **Prezzo mai scritto a mano**: `Product.displayPrice` / `ProductDetails.oneTimePurchaseOfferDetails.formattedPrice`. Se i prodotti non si
  caricano (offline, store giù): pulsante «Acquista» disabilitato con «Prezzo non disponibile, riprova» — mai un prezzo inventato.
- Componenti: **viste proprie** in SwiftUI/Compose con `DS`/tema (non `ProductView` di StoreKit: deve sembrare Bucktrail e uguale su Android).
- Accessibilità: Dynamic Type fino ad AX-XL, VoiceOver/TalkBack («Acquista ora, 4,99 euro, acquisto unico»), contrasto chiaro/scuro, niente
  `preferredColorScheme`.
- **Termini**: link alla pagina Termini di S-89 (S-89k) con una sezione «Acquisti» (prova, prezzo una tantum, rimborsi gestiti da Apple/Google,
  cosa succede dopo la prova). Su iOS, se la pagina Termini non c'è, si usa l'EULA standard Apple (`https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`).
- **Regole rispettate**: 3.1.1 (durata, cosa si perde, prezzo **prima** della prova; ripristino); nessun pulsante finto, nessun conto alla rovescia
  falso, «Non ora» sempre visibile (le linee guida vietano interfacce ingannevoli per acquisti; testo esatto 3.1.2/5.6 **non riletto** perché le
  regole sui paywall sono scritte per gli abbonamenti).

### 14.2 Testi
Chiavi nuove `store.*` in `Localizable.strings`/`.stringsdict` ×7 e `strings.xml` ×7 (plurali per «N giorni»). Bozza it/en del redattore
(S-92j), **approvazione di Matteo in APPROVAZIONI** (AGENTS §6.6), poi le altre 5 lingue. Nomi e descrizioni dei prodotti negli store (7 lingue,
S-92k): `bucktrail.full` «Bucktrail completo» / «Sblocca per sempre tutte le funzioni»; `bucktrail.trial7d` «Prova di 7 giorni» / «Prova gratuita
di tutte le funzioni per 7 giorni». Il redattore controlla la coerenza col messaggio di brand («senza abbonamento», «4,99 € una volta»).

---

## 15. Legame con S-83 (notifiche banca) e col modello banca

- **S-83 (lettura notifiche banca, iOS Comandi + Android listener) è incluso nei 4,99 €**: non ha costi continui (tutto sul telefono). In sola
  lettura **non scrive** movimenti; per non perdere nulla, le notifiche catturate vanno in una **coda «da confermare»** (se S-83 la prevede) che
  si svuota dopo l'acquisto, altrimenti si scartano con un avviso una volta al giorno «Bucktrail ha ricevuto N avvisi della banca: sbloccalo per
  registrarli». Da decidere nel progetto S-83p (nota per l'architetto di S-83).
- **Collegamento bancario via Enable Banking/Salt Edge (S-60/S-61)**: **non** incluso; resta un eventuale abbonamento separato (DECISIONI
  2026-11-25), oggi fermo per i costi. `mt_entitlements` e `verify-purchase` sono pensati per ospitarlo dopo (colonna o tabella sorella).
- **Brand**: «4,99 € una volta, senza abbonamento» resta vero per l'app. Se un giorno arriva l'abbonamento banca, il testo diventa «l'app si paga
  una volta; il collegamento bancario è facoltativo e a parte» (`banca-modello-economico.md` §5).

---

## 16. Task (ramo `feature-acquisti` da `main` **dopo** la riunione S-89)

**Regole per tutti**: un commit per task; iOS intera `MoneyTrackerTests` verde (test UI con `.cantiere/strumenti/test-ui-ios.sh`); Android
`assembleDebug lintDebug testDebugUnitTest`; **nessun test esistente modificato**; mai `preferredColorScheme`; iOS **non tocca** `Sync/`,
`Models/`, `Persistence/`, `Domain/`, `Export/` (l'export si **chiama**, non si modifica), ricorrenze, notifiche; Android non tocca `sync/`,
`data/` (salvo leggere), `domain/`. **Zone autorizzate con S-92z (D7)**: iOS `MoneyTracker/Store/` (nuova), `MoneyTrackerApp.swift` (avvio del listener e
iniezione dello store: poche righe), `Views/SettingsView.swift` (sezione «Bucktrail completo»), i punti di scrittura nelle viste (solo il
modificatore), `Intents/AddExpenseIntent.swift` e `AddMovementIntent.swift` (**solo** il controllo iniziale); Android `store/` (nuovo),
`ui/AppViewModel.kt` (controllo prima delle scritture), `shortcuts/*` (controllo), `ui/screens/*` (paywall e sezione), Gradle, manifest;
`03_CODICE/supabase/` (sql, functions); file `.storekit`. Testi: `*.lproj`, `values-*/strings.xml`.
**Nessun segreto nel repository** (chiavi `.p8`, JSON del service account, `CRON_SECRET`): solo nei segreti Supabase.

| Task | Cosa | File principali | Fatto quando (verificabile) | A chi | Ore | Dopo |
|---|---|---|---|---|---|---|
| **S-92z** | Approvare progetto e D1–D9 (§20) | — | risposte in DECISIONI | **Matteo** `[?]` | 0,2 | — |
| **S-92c** | Scegliere i colori del paywall tra le varianti del mockup | APPROVAZIONI | ✅ in APPROVAZIONI | **Matteo** `[?]` | 0,2 | S-92m |
| **S-92q1** | Apple: iscrizione, accordi, fisco, banca, trader DSA, Small Business Program, prodotti, URL notifiche, tester sandbox (§17.1) | — | ID e screenshot riportati | **Matteo** `[?]` | 1,5 | gate social 6/12, D6 di S-89 (bundle ID), D8 |
| **S-92q2** | Google Play: account, profilo pagamenti, app, test chiuso, prodotto, chiave di licenza, tester, service account (§17.2) | — | chiave pubblica e email service account riportate | **Matteo** `[?]` | 1,5 (+14 giorni test chiuso, se richiesto) | S-89q (progetto Google Cloud), primo AAB da S-92g |
| **S-92q4** | Supabase: SQL, segreti, deploy funzioni, pianificazione giornaliera, grant di sviluppo (§17.3) | — | screenshot; `select` sulla tabella dal proprio account funziona | **Matteo** `[?]` (il capocantiere guida) | 0,5 | S-92h |
| **S-92q5** | Commercialista: §13 (redditi, P.IVA, W-8BEN, DAC7, trader DSA) | — | risposte scritte in DECISIONI | **Matteo** `[?]` | — | prima della prima vendita |
| S-92m | Mockup iOS+Android chiaro/scuro di P1, P3, banner P2/P3, P5, sezione Impostazioni, stato «in attesa»; 3 varianti colore; AX-XL tedesco | `.cantiere/tmp/s92/mockup/` | Matteo sceglie (S-92c) | Antigravity | 2 | S-92z |
| S-92a | **Logica pura** iOS+Android: `EntitlementPolicy`, `TrustedClock`, testo giorni rimasti, `sha256hex(userId)`; vettori JSON condivisi `store-vectors.json` (≥ 30 casi da §6.2, §6.3, §10.2) | iOS `Store/EntitlementPolicy.swift`, `Store/TrustedClock.swift`; Android `store/EntitlementPolicy.kt`, `store/TrustedClock.kt`; fixture `MoneyTrackerTests/Fixtures/` e `app/src/test/resources/` | stessi vettori verdi sulle due piattaforme; nessuna dipendenza da StoreKit/Billing | Antigravity (riserva Copilot) | 4 | S-92z (si può fare in un worktree durante S-89) |
| S-92b | iOS StoreKit: `StoreService` (prodotti, acquisto con `appAccountToken`, listener `Transaction.updates` dall'avvio, `unfinished`, `currentEntitlements`, `AppStore.sync`, prova a 0 €, revoca), cache Keychain, `EntitlementStore`, ora server da `/auth/v1/health`; file `Bucktrail.storekit` con i due prodotti; test `SKTestSession` | `Store/*.swift`, `MoneyTrackerApp.swift` (righe di avvio), `Bucktrail.storekit`, `MoneyTrackerTests/Store*` | test §18.1 iOS verdi; acquisto e ripristino funzionano nel simulatore col file `.storekit` | Antigravity | 7 | S-92a, riunione S-89 |
| S-92d | iOS blocco sola lettura: `.requiresFullAccess`, censimento punti di scrittura, import bloccato, Intents (risposta senza scrittura), banner; opzione DEBUG `-StoreForceAccess <stato>` (solo `#if DEBUG`) | viste con pulsanti di scrittura, `Store/FullAccessGate.swift`, `Intents/Add*Intent.swift`, `.cantiere/tmp/s92/punti-scrittura.md` | UI test: in `expired` ogni punto del censimento apre il paywall e il conteggio dei movimenti non cambia; export funziona; demo libera | Antigravity | 6 | S-92b |
| S-92e | iOS schermate P1–P5 + sezione Impostazioni, prezzo da `displayPrice`, link Privacy/Termini, accessibilità | `Store/Views/*`, `Views/SettingsView.swift` (sezione) | screenshot = mockup scelto; UI test P1→prova→P2; AX-XL senza tagli | Antigravity | 5 | S-92d, S-92c |
| S-92f | Android Billing: `BillingGateway` (9.x), pending, `queryPurchasesAsync`, firma RSA, acknowledge con ritenti, cache cifrata, prova locale (SharedPreferences in chiaro) + `TrustedClock`, `EntitlementRepository`, ora server | `store/*.kt`, `app/build.gradle*`, `BuildConfig` (chiave pubblica) | test §18.1 Android verdi con `FakeBillingGateway` | Antigravity | 7 | S-92a, riunione S-89 |
| S-92g | Android blocco + schermate: `guardWrite`, controllo in `AppViewModel`, scorciatoie/tile/widget, paywall P1–P5, sezione Impostazioni, «Gestisci su Google Play»; aggiornare `android-parita.md`; produrre l'AAB per il test interno | `store/ui/*`, `ui/AppViewModel.kt`, `shortcuts/*`, `ui/screens/*` | screenshot = iOS; test unitari: in `expired` nessun metodo di scrittura del ViewModel scrive | Antigravity | 8 | S-92f, S-92c |
| S-92h | **Server**: `s92-entitlements.sql` (§9.2 identico), funzioni `verify-purchase`, `apple-notifications`, `google-voided-sync` + test Deno; estensione `scripts/fake-supabase.py` (tabella, RPC, funzioni finte) | `03_CODICE/supabase/sql/`, `03_CODICE/supabase/functions/*` | test Deno verdi (casi §18.1 server); nessun segreto nel repo; README 10 righe | Antigravity (poi collaudatore) | 8 | S-92z (in parallelo, worktree) |
| S-92i | Client ↔ server (iOS + Android): `report_trial_start`, lettura `mt_entitlements`, invio acquisto a `verify-purchase` dopo acquisto/login, coda in caso di rete assente, pulizia cache al logout/cambio utente | `Store/ServerEntitlements.swift`, `store/ServerEntitlements.kt` | test con server finto: acquisto iOS → Android sbloccato (`.otherPlatform`); 409 gestito; logout pulisce | Antigravity | 4 | S-92b, S-92f, S-92h |
| S-92j | Testi app 7 lingue (§14), sezione «Acquisti» dei Termini e privacy (dati d'acquisto, §18.3) it/en, risposte App Privacy / Data safety | `*.lproj`, `values-*/strings.xml`, `SOCIAL/landing/` | test di presenza chiavi; ✅ Matteo in APPROVAZIONI | redattore (Sonnet) + **Matteo** | 2 | S-92e, S-92g |
| S-92k | Nomi/descrizioni prodotti 7 lingue + note per la revisione Apple («la prova è l'IAP `bucktrail.trial7d` secondo 3.1.1; dopo resta la sola lettura con export») | `.cantiere/tmp/s92/store-testi.md` | Matteo li incolla in S-92q1/q2 | redattore | 1 | S-92z |
| S-92x | Collaudo sicurezza §18.2 riga per riga + censimento punti di scrittura + skill `stress-test` + Commissione 10/10 | — | tutti 10/10 | collaudatore (Sonnet) | 4 | S-92i, S-92j |
| S-92v | Verifiche documentali rimaste «non verificate» (§3.2 policy Play contenuti comprati altrove, acknowledge 3 giorni, prezzo minimo Play, Deno + libreria Apple, offer code non consumabili) | aggiornare questo file | ogni voce con fonte o «resta rischio» | architetto (Opus) o capocantiere con ricerca | 0,5 | prima di S-92x |
| S-92t | Prove reali §18.4 (sandbox, TestFlight, Play test interno, passaggio piattaforma, rimborso) | — | tutti i casi ok | **Matteo** + capocantiere | 2 | S-92x, S-92q1, S-92q2, S-92q4 |
| **Totale** | | | | | **≈ 58 h imprese** + ~4 h Matteo (+ attese store) | |

**Ordine e parallelismo**: S-92z → (S-92a, S-92h, S-92m, S-92k in worktree separati; possono partire **mentre S-89 è in corso**, non toccano file di
S-89) → riunione S-89 su `main` → ramo `feature-acquisti` → (S-92b → S-92d → S-92e) ∥ (S-92f → S-92g) → S-92i → S-92j → S-92v → S-92x → S-92t → riunione
su `main` con ok di Matteo. **Si può scrivere e collaudare tutto senza account Apple** (file `.storekit` + `SKTestSession`); Android senza Play Console
con il gateway finto. Servono gli account solo per S-92t.
**Legame con S-89**: S-92 usa `user_id`, sessione e cancellazione account di S-89 (§8.3); tocca la stessa `SettingsView` e la stessa cartella
`03_CODICE/supabase/` → **mai in parallelo sugli stessi file**; S-92b/d/e/f/g/i partono dopo la riunione S-89. Se S-89 slittasse, S-92 si può
fare su `main` con il login email di oggi (nessuna dipendenza da Apple/Google login), poi S-89 si innesta senza cambi.
**Release**: iOS non esce senza S-92q1 completo (prodotti approvati insieme alla prima versione). Android: il prodotto si crea solo dopo il primo AAB
caricato.

---

## 17. Configurazione store: cosa serve a Matteo (passo passo)

> Il capocantiere copia questi passi in `.cantiere/PER-MATTEO.md` quando tocca a lui. **Segreti** (JSON del service account, eventuale `.p8`,
> `CRON_SECRET`): mai in chat, mai nel repository, mai nel magazzino in chiaro; si incollano solo nei segreti Supabase; copia nel gestore di password.
> Gli **ID** (App Apple ID, chiave pubblica di licenza Play, email del service account) non sono segreti: Matteo li riporta al capocantiere.
> Le voci dei menu sono quelle note al 2026-12-01; se un nome è cambiato, cercare la voce equivalente e dirlo al capocantiere.

### 17.1 S-92q1 · Apple (dopo il gate social del 6/12; stesso account di S-89r) — circa 90 minuti in più giorni
📍 Browser.
1. **Prima**: decidere il bundle ID (S-89 D6). Poi `https://developer.apple.com/programs/enroll/` → Individual → pagamento 99 $/anno con
   l'Apple Account (con autenticazione a due fattori). ↩️ «iscrizione attiva».
2. `https://appstoreconnect.apple.com` → **Business** (ex «Accordi, imposte e coordinate bancarie») → **Paid Apps Agreement** → leggi e accetta.
3. Stessa pagina → **Bank Account** → aggiungi IBAN (conto intestato a te). → **Tax Forms** → modulo USA **W-8BEN** (persona fisica, Italia; la
   parte sul trattato Italia–USA la conferma il commercialista, S-92q5). ↩️ «accordo attivo» (stato verde «Active»).
4. **Digital Services Act**: Business → stato di «trader» → solo **dopo** la decisione D8 (i contatti diventano pubblici nell'UE).
5. **Small Business Program**: `https://developer.apple.com/app-store/small-business-program/` → Enroll (serve l'accordo del punto 2). ↩️ email di conferma.
6. App Store Connect → **Apps** → «+» → New App: iOS, nome «Bucktrail» (se libero), lingua principale Italiano, bundle ID, SKU `bucktrail-ios`.
7. App → **Monetization → In-App Purchases** → «+»:
   - **Non-Consumable**, Reference Name `Bucktrail Full`, Product ID `bucktrail.full` → Availability: tutti i paesi → Price Schedule: paese base
     **Italia, 4,99 €** → Localizations: 7 lingue (testi S-92k) → Review Information: screenshot del paywall + note S-92k → **Family Sharing: NON
     attivare** (D4, irreversibile) → Save.
   - **Non-Consumable**, Reference Name **`7-day Trial`**, Product ID `bucktrail.trial7d`, prezzo **Free (0)**, localizzazioni «Prova di 7 giorni»
     (S-92k), stesso screenshot → Save.
   - Entrambi si inviano **insieme alla prima versione dell'app** (casella In-App Purchases nella pagina della versione).
8. App → **App Information** → **App Store Server Notifications**: Production Server URL e Sandbox Server URL =
   `https://zblpzufsikxhuzdtcucg.supabase.co/functions/v1/apple-notifications`, **Version 2**. ↩️ screenshot.
9. Stessa pagina: copia **Apple ID** dell'app (numero) → ↩️ al capocantiere (segreto Supabase `APPLE_APP_APPLE_ID`, non è segreto davvero).
10. **Users and Access → Sandbox → Test Accounts** → «+» → una email **mai usata** per un Apple Account (es. un alias della tua). Sull'iPhone di
    prova: Impostazioni → Sviluppatore → Account Apple sandbox (posizione esatta dipende dalla versione di iOS). ↩️ «tester creato».
11. **Chiave App Store Server API** (Users and Access → Integrations → In-App Purchase): **non serve in v1** (la verifica usa solo le firme).

### 17.2 S-92q2 · Google Play — circa 90 minuti + eventuale test chiuso
📍 Browser, account `bucktrailapp@gmail.com` (lo stesso del progetto Google Cloud di S-89q).
1. `https://play.google.com/console/signup` → account **personale** → 25 $ una tantum → verifica d'identità (documento) e del telefono. ↩️ «account verificato».
2. Play Console → **Impostazioni → Profilo pagamenti** (o «Configura monetizzazione») → crea il profilo commerciante: nome, indirizzo, dati fiscali, IBAN.
3. **Crea app**: nome Bucktrail, lingua italiano, **App**, **Gratuita** (l'app è gratuita con acquisto in-app), dichiarazioni.
4. **Account personali nuovi**: Google chiede un **test chiuso con almeno 12 tester per 14 giorni** prima della produzione (requisito noto, numero
   attuale **da ricontrollare** in Console). Iniziarlo presto con amici/tester.
5. Il capocantiere ti dà l'AAB di S-92g → **Test e rilascio → Test interno** → crea release → carica. (Serve perché Play mostri la sezione prodotti.)
6. **Monetizza → Prodotti → Prodotti a pagamento singolo** → Crea: ID `bucktrail.full`, nome e descrizione (S-92k) → opzione d'acquisto **«Acquista»**
   (ID `buy`) → prezzo **4,99 €** → «Aggiorna i prezzi negli altri paesi» → Salva → **Attiva**.
7. **Monetizza → Configurazione monetizzazione → Licenze**: copia la **chiave pubblica** (testo lungo base64) → ↩️ al capocantiere (va nel codice, non è segreta).
8. **Impostazioni → Test delle licenze**: aggiungi i tuoi indirizzi Gmail di prova → risposta «RESPOND_NORMALLY».
9. **Service account** (per D2): `https://console.cloud.google.com` progetto «Bucktrail» → API e servizi → Libreria → **Google Play Android Developer
   API** → Abilita → IAM → Account di servizio → Crea «bucktrail-play-verify» (nessun ruolo) → Chiavi → Aggiungi chiave → **JSON** (si scarica: è
   un **segreto**) → Play Console → **Utenti e autorizzazioni** → Invita nuovo utente → email del service account → app Bucktrail → permessi
   **«Visualizzare dati finanziari»** e **«Gestire ordini e abbonamenti»** → Invita. Le autorizzazioni possono metterci fino a un giorno ad attivarsi
   (**non verificato** il tempo attuale). ↩️ email del service account.
10. **Notifiche in tempo reale (RTDN/Pub/Sub)**: **non servono in v1** (§9.4). Se un giorno servissero: Cloud → Pub/Sub → argomento → concedere
    «Publisher» a `google-play-developer-notifications@system.gserviceaccount.com` → Play Console → Configurazione monetizzazione → nome argomento.
11. Commissioni: verificare in Console se va attivata l'iscrizione al livello ridotto (10 %/15 %) e riportare lo screenshot.

### 17.3 S-92q4 · Supabase (dopo S-92h) — circa 30 minuti, guidato dal capocantiere
📍 `https://supabase.com/dashboard` → progetto `zblpzufsikxhuzdtcucg`.
1. **SQL Editor** → incolla `03_CODICE/supabase/sql/s92-entitlements.sql` → Run → «Success». Poi Table Editor → `mt_entitlements` → RLS «enabled».
2. **Edge Functions → Secrets**: `APPLE_BUNDLE_ID`, `APPLE_APP_APPLE_ID` (dal punto 17.1-9), `ALLOW_SANDBOX` = `true` **fino al lancio, poi `false`**,
   `GOOGLE_PACKAGE_NAME` = `com.bucktrail.android`, `GOOGLE_SERVICE_ACCOUNT_JSON` (contenuto del JSON), `CRON_SECRET` (40 caratteri casuali generati
   dal capocantiere sul Mac di Matteo: `openssl rand -hex 20`).
3. **Deploy** (editor del browser o CLI): `verify-purchase` (Verify JWT **acceso**), `apple-notifications` (Verify JWT **spento**),
   `google-voided-sync` (Verify JWT **spento**, protetta da `x-cron-secret`).
4. **Pianificazione giornaliera** (SQL Editor; il testo esatto lo prepara S-92h nel README): estensioni `pg_cron` e `pg_net` attive → `cron.schedule`
   alle 04:00 UTC con `net.http_post` verso `/functions/v1/google-voided-sync` e intestazione `x-cron-secret` letta da Vault.
5. **Account di sviluppo di Matteo** (D5 b): `insert into public.mt_entitlements(user_id, purchase_store, purchase_ref) values ('<uuid>', 'grant', 'grant:matteo-dev-1');`
   (l'UUID lo legge il capocantiere in Authentication → Users). ↩️ screenshot.
6. Prova: da App Store Connect → Notifications → «Request a Test Notification» (o dall'app in sandbox) → nei log della funzione deve comparire `TEST ok`.

---

## 18. Test e sicurezza

### 18.1 Automatici
- **Vettori condivisi** (`store-vectors.json`, S-92a): ogni regola di §6.2 (incl. demo, cache, revoca, pending, server, min degli inizi), §6.3
  (bordi 167:59/168:00, prima dell'inizio), §10.2 (orologio indietro/avanti, riavvio, offset assente, server corregge `hwm`, inizio Android non verificato).
- **iOS con `SKTestSession`** sul file `Bucktrail.storekit`: acquisto `full` → `full(.purchased)`; acquisto prova → `trial`; `askToBuyEnabled` → `.pending`
  e poi approvazione → sblocco da `Transaction.updates`; `refundTransaction` → sola lettura; transazione non verificata ignorata; `clearTransactions`
  + `AppStore.sync`; errori simulati (rete, prodotto non disponibile) → resta l'ultimo stato buono; prodotti non caricati → nessun prezzo inventato.
- **iOS UI** (con `-StoreForceAccess`, solo DEBUG): `expired` → ogni punto del censimento apre il paywall e il numero di movimenti/conti/categorie
  non cambia; export v2 e PDF funzionano; demo libera; P1 → «Inizia» → P2; `full` → nessun paywall; Siri intent in `expired` non scrive (test unitario dell'intent).
- **Android** (`FakeBillingGateway`): `PENDING`→`PURCHASED`; firma non valida → niente sblocco; acknowledge fallisce e viene ritentato; errore di
  query con cache → sbloccato; lista vuota riuscita → cache cancellata; nessun metodo di scrittura di `AppViewModel` scrive in `expired`; scorciatoie aprono il paywall.
- **Server (Deno)**: Apple JWS valido / firma falsa / `productId` diverso / `revocationDate` / `familyShared` / `appAccountToken` di un altro → 403 /
  sandbox con `ALLOW_SANDBOX=false` → 400 / già legato ad altro utente → 409 / stesso utente due volte → 200 idempotente; Google acquistato / pending /
  test con e senza `ALLOW_SANDBOX` / account offuscato diverso / Google 500 → 502; notifiche `REFUND`, `REFUND_REVERSED`, `REVOKE`, `TEST`, firma falsa →
  400; `google-voided-sync` senza segreto → 401; metodo GET → 405; corpo enorme → 413. Per i test Apple si usa una catena di certificati **di prova**
  passata alla funzione solo nei test (mai in produzione).
- **RPC** (server finto e SQL review): `report_trial_start` con data futura → `now()`; con data più recente di quella salvata → non cambia; senza login → errore.

### 18.2 Piano di sicurezza (il collaudatore verifica ogni riga)
1. RLS: un utente legge solo la propria riga; `insert/update/delete` dal client falliscono (prova col server finto **e** query in S-92t).
2. Nessun segreto nel repository (`git grep` di `BEGIN PRIVATE KEY`, `private_key`, `CRON_SECRET`, `service_role`).
3. `apple-notifications` accetta solo payload firmati Apple; `google-voided-sync` solo col segreto; `verify-purchase` solo con JWT.
4. Un acquisto non si lega a due account (409) e non si lega a un account diverso da `appAccountToken`/`obfuscatedAccountId`.
5. Sandbox rifiutata in produzione (`ALLOW_SANDBOX=false` controllato nella lista del lancio).
6. Nessun log con JWS, token, `user_id` completo, email.
7. Sola lettura: censimento completo, seconda cintura Android, nessuna perdita o modifica di dati entrando/uscendo dalla sola lettura.
8. E6: nessuno scenario di errore porta un pagante in sola lettura (provare: aereo, Play disattivato, StoreKit che fallisce).
9. `TrustedClock`: cambio orologio non allunga la prova (vettori + prova manuale).
10. Export sempre disponibile in ogni stato (anche `loading` e con store guasto).
11. OWASP MASVS (cenni): dati d'acquisto in Keychain «ThisDeviceOnly» / store cifrato Keystore; nessun dato d'acquisto nei backup iCloud dell'app
    (Keychain «ThisDeviceOnly» non migra; la prova iOS torna comunque da Apple).

### 18.3 Privacy
- Nuovi dati sul server: identificativo della transazione Apple / ordine Google (+ hash del token), date di prova e acquisto, legati all'`user_id`.
  Finalità: far valere l'acquisto sull'altra piattaforma. Base giuridica: contratto. Conservazione: finché esiste l'account (cascata).
- **App Privacy (Apple)**: «Acquisti → Cronologia acquisti», collegata all'identità, finalità «Funzionalità dell'app», nessun tracciamento.
  **Data safety (Google)**: «Informazioni finanziarie → Cronologia acquisti», raccolta, non condivisa, cifrata in transito, eliminabile.
- Informativa sul sito: paragrafo «Acquisti in-app» (S-92j): pagamento gestito da Apple/Google, noi non vediamo carta né dati di pagamento.

### 18.4 Prove reali S-92t (Matteo + capocantiere; account di prova, mai l'account con i dati veri)
1. iPhone sandbox: P1 → prova (foglio a 0 €) → giorni rimasti; acquisto `full`; cancella e reinstalla → ancora sbloccato senza «Ripristina»; secondo
   dispositivo con «Ripristina».
2. Prova scaduta in sandbox: con `-StoreForceAccess expired` (DEBUG) e con un account sandbox che ha la prova vecchia (le date sandbox non si accelerano
   per i non consumabili: per la scadenza vera si usa il server finto / la build DEBUG).
3. Rimborso sandbox (foglio «Richiedi rimborso» in DEBUG con `Transaction.beginRefundRequest`, approvazione dalle impostazioni sandbox) → sola lettura
   sul telefono **e** `revoked_at` sul server.
4. TestFlight: stessa sequenza (in TestFlight gli acquisti non si pagano).
5. Android test interno con tester delle licenze: carta «approva sempre», «rifiuta sempre», «approva dopo qualche minuto» (pending) → sblocco solo dopo.
6. Passaggio piattaforma: acquisto su iPhone sandbox con account Bucktrail X → login X su Android → «Acquistato su iPhone»; logout → sola lettura (se
   la prova locale è scaduta); login Y → niente.
7. Orologio: Android, prova iniziata, data spostata avanti/indietro, modalità aereo → nessun giorno regalato.
8. Offline: telefono pagante in modalità aereo per 2 giorni → sempre sbloccato.

---

## 19. Rischi
- **R1 Account Apple non pagato** fino al 6/12 → niente sandbox/TestFlight; il codice si fa e si collauda col file `.storekit`. Rilascio iOS fermo fino a S-92q1.
- **R2 Revisione Apple della prova a 0 €**: è la via scritta in 3.1.1, ma la revisione può chiedere testi più chiari → testi P1 scritti sulla frase della linea guida; note per il revisore (S-92k).
- **R3 Test chiuso Play** (12 tester × 14 giorni per account personali, se ancora vigente) → può spostare il lancio Android di due settimane: iniziarlo appena c'è l'AAB.
- **R4 Prova Android azzerabile** reinstallando senza account/backup → accettato (4,99 €; la reinstallazione cancella i dati).
- **R5 Jailbreak/root** → sblocco locale illegittimo possibile; accettato.
- **R6 Policy Play sul contenuto comprato su iOS** non riletta → se vietato, D2 si applica solo in direzione Android→iOS (iOS lo consente per 3.1.3(b)).
- **R7 Libreria Apple in Deno** non verificata → piano B con `jose` (§9.3), più codice crittografico da collaudare.
- **R8 Contatti pubblici per il DSA** (D8) → decisione personale di Matteo prima di vendere nell'UE.
- **R9 Fisco** (P.IVA, redditi esteri) non chiarito → S-92q5 prima della prima vendita.
- **R10 Censimento incompleto** dei punti di scrittura → un buco lascia scrivere in sola lettura (non è un danno ai dati, solo mancato incasso); seconda cintura Android, UI test iOS, collaudatore.
- **R11 Offer code su non consumabili** forse difettosi → ripiego: per i tester un acquisto in TestFlight/sandbox o la riga `grant` (solo account interni).
- **R12 Conflitto con S-89** sulla stessa `SettingsView` e su `03_CODICE/supabase/` → ordine §16.

---

## 20. Decisioni da approvare da Matteo (S-92z)

| # | Domanda | Opzioni | Consiglio |
|---|---|---|---|
| **D1** | Come si fa la prova | **a) iPhone: «acquisto» gratuito «Prova di 7 giorni» (la via di Apple); Android: prova sul telefono; con account vale la data più vecchia** · b) prova solo sul telefono ovunque (rischio rifiuto Apple) · c) solo con account (Android obbligherebbe al login) | **a** |
| **D2** | L'acquisto vale sull'altra piattaforma (iPhone ↔ Android) con lo stesso account? | **a) sì** (≈ 12 h di lavoro in più: server, service account Google) · b) no, si paga per piattaforma | **a**: la sync iPhone↔Android è un punto forte e la promessa è «paghi una volta» |
| **D3** | Dopo la prova senza acquisto | **a) sola lettura: vedi, esporti, sincronizzi, cancelli l'account; niente aggiunte/modifiche, Siri compreso** · b) blocco totale salvo export | **a** |
| **D4** | Condivisione in famiglia Apple | **a) spenta al lancio** (si può accendere dopo, ma non spegnere) · b) accesa | **a** |
| **D5** | Tu e i tester prima del lancio | **a) codici regalo degli store per i tester + sblocco dal server solo per i tuoi account di sviluppo** · b) sblocco dal server per tutti gli account esistenti | **a** |
| **D6** | Prezzo e programmi | **a) 4,99 € in Italia, altri paesi automatici; iscrizione Small Business Program Apple e livello ridotto Google** (netto ≈ 3,48 € in Italia) · b) prezzo diverso | **a** |
| **D7** | Zone del codice da aprire per S-92 (§16: Siri/Intents solo il controllo iniziale, avvio app, Impostazioni, Android ViewModel e scorciatoie, cartella server) | a) sì · b) no (Siri resterebbe libero dopo la prova) | **a** |
| **D8** | Contatti pubblici richiesti dall'UE (DSA) per chi vende | a) i tuoi dati personali · **b) prima chiedi al commercialista un indirizzo/telefono dedicati** | **b** |
| **D9** | Avviso dei giorni rimasti in Home | **a) solo negli ultimi 2 giorni** (sempre visibile in Impostazioni) · b) tutti i giorni | **a** |
| **S-92c** | Colori del paywall | 3 varianti nel mockup S-92m | dopo il mockup |


---

## 21. Esito verifiche documentali (S-92v · 2026-12-02)

| Punto | Esito | Fonte / Note |
|---|---|---|
| **Acknowledge Google Play entro 3 giorni** | **Verificato** | Android Developers — *Integrate Google Play Billing Library / One-time purchase lifecycle*: obbligatorio confermare (`acknowledgePurchase`) entro **3 giorni**, altrimenti rimborso automatico e revoca. Per i **license tester** la finestra scende a **5 minuti**. |
| **Policy Google Play su contenuti comprati su iOS (D2)** | **Verificato** | Google Play Payments Policy: gli utenti possono accedere da Android a contenuti/sblocchi acquistati su altra piattaforma tramite login account, a condizione che l'app Android offra l'acquisto anche via Google Play Billing e non includa link/inviti ad acquistare fuori da Google Play. |
| **Apple Offer Codes su non-consumabili (D5 / R11)** | **Verificato (con nota)** | Documentazione Apple StoreKit 2: supportati su tutti i tipi IAP inclusi Non-Consumable da iOS 16.3+ (`offerCodeRedemption`, `Transaction.OfferType.code`, server `offerType = 3`). Resta comunque prudente provarli in S-92t; ripiego `grant` per account interni confermato. |
| **Prezzo minimo Google Play in EUR (Italia)** | **Verificato** | Google Play Console Help: fascia minima EUR intorno a 0,50–0,99 € (IVA inclusa); 4,99 € è ampiamente sopra la soglia. Verifica finale del tier esatto in Console durante S-92q2. |
| **Compatibilità `@apple/app-store-server-library` su Deno Edge Runtime (R7)** | **Mitigato / resta rischio minore** | Non provabile senza deploy Supabase/Deno live; in S-92h è stato implementato il piano B (`npm:jose@5.9.6` ES256 + `x5c`) testato con 8/8 test automatici. Validazione catena completa Apple Root CA G3 in S-92t. |
| **Requisito test chiuso Play (12 tester × 14 giorni, R3) & commissione 10 %/15 % EEA** | **Resta rischio** | Dipende dall'interfaccia attuale di Google Play Console al momento di S-92q2. |
| **Obblighi fiscali privati Italia / W-8BEN / DAC7 / DSA contatti (R8, R9)** | **Resta rischio** | Richiede conferma del commercialista (S-92q5) prima della prima vendita pubblica. |
