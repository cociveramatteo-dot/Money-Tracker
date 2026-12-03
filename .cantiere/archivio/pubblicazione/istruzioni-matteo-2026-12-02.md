# AZIONI DA MATTEO — Post-lavoro notturno Bucktrail

> Ogni azione include: 📍 dove · ▶️ cosa · ↩️ cosa riportare / dove incollare il dato nel codice.

---
## 1. S-89i2 · Trasloco dati sui tuoi telefoni dopo cambio identificativo (`com.bucktrail.app`)
L'identificativo dell'app è stato cambiato in `com.bucktrail.app` (App Group `group.com.bucktrail.app`). Per iPhone e Android è un'app nuova: la vecchia resta installata coi suoi dati finché non la togli.
- 📍 **Dove:** iPhone e telefono Android reali (PRIMA di installare la nuova versione da Xcode/adb).
- ▶️ **Cosa:**
  1. Apri la vecchia app Bucktrail, verifica che la sincronizzazione sia aggiornata, vai in **Impostazioni → Esporta backup** e salva il file in iCloud Drive / Google Drive.
  2. Sposta la vecchia icona Bucktrail in una cartella «VECCHIA» e spegni le sue notifiche.
  3. Installa la nuova app (Xcode su iPhone con Team `KWX3UQA25F` registra automaticamente `com.bucktrail.app` e `group.com.bucktrail.app`; se Apple dicesse che è già preso, ripiego `com.bucktrailapp.app`).
  4. Accedi con lo stesso account → controlla saldi e movimenti → se mancano categorie personalizzate fai **Impostazioni → Importa backup → Unisci**.
  5. Riconfigura permesso notifiche, Face ID, automazioni Comandi/Tocco posteriore e (su Android) widget/riquadro.
- ↩️ **Cosa riportare:** «Trasloco riuscito, conteggi uguali» (oppure «bundle `com.bucktrail.app` occupato»).

## 2. S-89q · Google Cloud Console (Login con Google, gratis)
- 📍 **Dove:** Browser → `https://console.cloud.google.com` (account `bucktrailapp@gmail.com`).
- ▶️ **Cosa:**
  1. Crea progetto «Bucktrail».
  2. Google Auth Platform → Branding: nome «Bucktrail», email `bucktrailapp@gmail.com`, **nessun logo**, home `https://bucktrailapp.com`, privacy `https://bucktrailapp.com/privacy`, termini `https://bucktrailapp.com/termini`, dominio autorizzato `bucktrailapp.com`.
  3. Audience: External → **Publish app**. Data Access: scope solo `openid`, `email`, `profile`.
  4. Clients → **Web application** «Supabase»: Authorized redirect URI `https://zblpzufsikxhuzdtcucg.supabase.co/auth/v1/callback`. Copia **Client ID web** e tieni il **Client secret** per Supabase (mai nel repo!).
  5. Clients → **iOS**: Bundle ID `com.bucktrail.app`. Copia **Client ID iOS**.
  6. Clients → **Android** (package `com.bucktrail.app`):
     - Debug SHA-1: nel Terminale nella cartella del cantiere esegui:
       ```zsh
       keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
       ```
     - Release / Play App Signing SHA-1: aggiungere quando avrai il keystore di release / Play Console.
- ↩️ **Dove incollare i dati nel codice:**
  - **Client ID iOS** (`<ID>.apps.googleusercontent.com`) + **schema invertito** (`com.googleusercontent.apps.<ID>`): in `MoneyTracker/Auth/SocialAuthConfig.swift` (`googleClientID`) e in `MoneyTracker/Info.plist` (`GIDClientID` e `CFBundleURLSchemes`).
  - **Client ID web**: in `03_CODICE/bucktrail-android/app/build.gradle.kts` (`GOOGLE_WEB_CLIENT_ID` di release, oppure proprietà Gradle `-PgoogleWebClientId=...`).

## 3. S-89r · Apple Developer Portal (Login con Apple — dopo iscrizione a pagamento)
- 📍 **Dove:** Browser → `https://developer.apple.com/account` → Certificates, Identifiers & Profiles.
- ▶️ **Cosa:**
  1. **App ID**: `com.bucktrail.app` → attiva **App Groups** (`group.com.bucktrail.app`) e **Sign In with Apple** (Primary App ID) → Save.
  2. **Team ID**: copia i 10 caratteri in alto a destra.
  3. **Chiave**: Keys → `+` → nome «Bucktrail Sign in with Apple» → spunta Sign in with Apple → Configure → Primary App ID `com.bucktrail.app` → Register → **Download** `.p8` (una sola volta! Conservala nel gestore password) e copia il **Key ID** (10 caratteri).
  4. **Email nascoste (A6, bloccante per release)**: Services → «Sign in with Apple for Email Communication» → Configure → aggiungi dominio `bucktrailapp.com` e l'indirizzo mittente SMTP configurato in Supabase/Brevo → verifica spunta verde SPF/DKIM.
- ↩️ **Cosa riportare:** Team ID, Key ID, esito A6 (verde/rosso). Poi in `MoneyTracker/Auth/SocialAuthConfig.swift` imposta `isEnabledInRelease = true` quando S-89s è completo.

## 4. S-89s · Supabase Dashboard (Provider Google, Apple + Edge Function `apple-revoke`)
- 📍 **Dove:** Browser → `https://supabase.com/dashboard` → progetto `zblpzufsikxhuzdtcucg`.
- ▶️ **Cosa:**
  1. Authentication → Providers → **Google**: Enable; Client IDs = `<web>,<iOS>,<android-debug>` (web per primo); Client Secret = secret del client web; **Skip nonce check: SPENTO** → Save.
  2. Authentication → Providers → **Apple**: Enable; Client IDs = `com.bucktrail.app`; Secret Key = vuoto → Save.
  3. Authentication → Providers (generali): **Allow manual linking: SPENTO**, **Confirm email: ACCESO**, **Allow new users to sign up: ACCESO**.
  4. Edge Functions → Secrets: imposta `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID=com.bucktrail.app`, `APPLE_PRIVATE_KEY` (contenuto del file `.p8`).
  5. Edge Functions → Deploy `apple-revoke` da `03_CODICE/supabase/functions/apple-revoke/index.ts` con **Verify JWT ACCESO**.
  6. Authentication → Emails/SMTP: annota l'indirizzo mittente per A6 e verifica in Brevo che `bucktrailapp.com` abbia SPF/DKIM autenticati.
- ↩️ **Cosa riportare:** conferma S1–S7 completati e screenshot di A6 verde.

---

---

## 5. S-92q1 · Apple StoreKit / App Store Connect (Prova 7 gg + 4,99 € una tantum)
- **📍 Dove:** `https://developer.apple.com/programs/enroll/` e `https://appstoreconnect.apple.com` (dopo il gate social del 6/12; stesso account di S-89r).
- **▶️ Cosa fare:**
  1. Completa l'iscrizione Apple Developer (99 $/anno, Individual) e accetta il **Paid Apps Agreement** (IBAN + modulo W-8BEN confermato dal commercialista in S-92q5).
  2. In **Business → Digital Services Act**: imposta lo stato di trader secondo la decisione D8.
  3. Iscriviti allo **Small Business Program** (`https://developer.apple.com/app-store/small-business-program/`).
  4. Crea l'app iOS con bundle ID `com.bucktrail.app`, nome `Bucktrail`, SKU `bucktrail-ios`.
  5. In **Monetization → In-App Purchases** crea due **Non-Consumable** (Family Sharing **SPENTO**, D4):
     - `bucktrail.full` · Reference Name `Bucktrail Full` · Italia **4,99 €** · testi 7 lingue da `.cantiere/tmp/s92/store-testi.md`
     - `bucktrail.trial7d` · Reference Name `7-day Trial` · prezzo **Free (0 €)** · testi 7 lingue da `.cantiere/tmp/s92/store-testi.md`
     - Note per App Review: copia la sezione §3 di `.cantiere/tmp/s92/store-testi.md`.
  6. In **App Information → App Store Server Notifications (Version 2)**: imposta Production e Sandbox URL = `https://zblpzufsikxhuzdtcucg.supabase.co/functions/v1/apple-notifications`.
  7. In **App Information**: copia il numero **Apple ID** dell'app.
  8. Crea almeno un Sandbox Test Account in **Users and Access → Sandbox → Test Accounts**.
- **↩️ Cosa riportare & dove incollare:**
  - App Apple ID → segreto Supabase `APPLE_APP_APPLE_ID` + opzionalmente `MoneyTracker/Store/StoreConfig.swift:27` (`appleAppAppleID`).
  - Quando i prodotti sono pronti e testati in sandbox/TestFlight → imposta `isEnabledInRelease = true` in `MoneyTracker/Store/StoreConfig.swift:30`.

## 6. S-92q2 · Google Play Console (Prodotto `bucktrail.full` + chiave licenza + service account)
- **📍 Dove:** `https://play.google.com/console` e `https://console.cloud.google.com` (account `bucktrailapp@gmail.com`).
- **▶️ Cosa fare:**
  1. Completa la registrazione Google Play Console (25 $ una tantum) e crea il profilo commerciante (dati fiscali, IBAN).
  2. Crea app `Bucktrail` (Gratuita, con acquisti in-app, `applicationId = com.bucktrail.app`).
  3. Carica il primo AAB in **Test e rilascio → Test interno** (avvia presto anche il test chiuso 12 tester × 14 giorni se richiesto per account personali).
  4. In **Monetizza → Prodotti → Prodotti a pagamento singolo**: crea `bucktrail.full` (opzione `buy`, **4,99 €**, prezzi automatici negli altri paesi, testi 7 lingue da `.cantiere/tmp/s92/store-testi.md`) e **Attiva**.
  5. In **Monetizza → Configurazione monetizzazione → Licenze**: copia la **chiave pubblica base64** (NON è un segreto).
  6. In **Impostazioni → Test delle licenze**: aggiungi i tuoi Gmail di prova (`RESPOND_NORMALLY`).
  7. In Google Cloud (progetto Bucktrail): abilita **Google Play Android Developer API** → crea Service Account `bucktrail-play-verify` → scarica chiave **JSON** (SEGRETO: solo su Supabase, mai in git/chat!) → invita l'email del service account in Play Console (**Utenti e autorizzazioni**) con permessi «Visualizzare dati finanziari» e «Gestire ordini e abbonamenti».
- **↩️ Cosa riportare & dove incollare:**
  - Chiave pubblica base64 Play → proprietà Gradle `-PplayLicensePublicKey=...` o `03_CODICE/bucktrail-android/app/build.gradle.kts:47,57` (`PLAY_LICENSE_PUBLIC_KEY`).
  - JSON Service Account → segreto Supabase `GOOGLE_SERVICE_ACCOUNT_JSON`.
  - Quando i test interni sono verdi → imposta `STORE_PAYWALL_ENABLED = true` nel blocco `release` di `03_CODICE/bucktrail-android/app/build.gradle.kts:60`.

## 7. S-92q4 · Supabase (SQL, segreti e deploy Edge Functions S-92)
- **📍 Dove:** `https://supabase.com/dashboard` → progetto `zblpzufsikxhuzdtcucg`.
- **▶️ Cosa fare:**
  1. **SQL Editor**: esegui tutto il file `03_CODICE/supabase/sql/s92-entitlements.sql` e verifica RLS `enabled` su `mt_entitlements`.
  2. **Edge Functions → Secrets**: aggiungi `APPLE_BUNDLE_ID=com.bucktrail.app`, `APPLE_APP_APPLE_ID=<da S-92q1>`, `ALLOW_SANDBOX=true` (da mettere `false` al lancio!), `GOOGLE_PACKAGE_NAME=com.bucktrail.app`, `GOOGLE_SERVICE_ACCOUNT_JSON=<JSON di S-92q2>`, `CRON_SECRET=<openssl rand -hex 20>` (copia anche nel Vault Supabase con nome `CRON_SECRET`).
  3. **Deploy funzioni** da `03_CODICE/supabase/functions/`:
     - `verify-purchase` (Verify JWT **ON**)
     - `apple-notifications` (Verify JWT **OFF**)
     - `google-voided-sync` (Verify JWT **OFF**)
  4. **SQL Editor**: pianifica il cron giornaliero `pg_cron` copiando lo snippet in `03_CODICE/supabase/functions/README-s92.md`.
  5. **Grant di sviluppo (opzionale D5 b)**:
     ```sql
     insert into public.mt_entitlements(user_id, purchase_store, purchase_ref)
     values ('<tuo-uuid>', 'grant', 'grant:matteo-dev-1');
     ```
- **↩️ Cosa riportare:** screenshot di `mt_entitlements` (RLS attiva) + `TEST ok` nei log di `apple-notifications`.

## 8. S-92q5 · Commercialista (prima della prima vendita pubblica)
- **📍 Dove:** colloquio / email con il commercialista.
- **▶️ Cosa chiedere:** inquadramento fiscale vendite app da privato in Italia (occasionale vs Partita IVA), dichiarazione incassi da Apple/Google UE, modulo USA W-8BEN (trattato Italia–USA), comunicazioni DAC7, quadro RW, indirizzo/telefono per obbligo trader DSA UE.
- **↩️ Cosa riportare:** risposte sintetiche da registrare in `.cantiere/DECISIONI.md`.

---

## 9. S-83q1 / S-83s · Raccolta campioni notifiche bancarie e spike su iPhone vero
- **📍 Dove:** WhatsApp/Telegram (amici/tester) + il tuo iPhone con iOS 27 (app Comandi).
- **▶️ Cosa fare:**
  1. **S-83q1 (raccolta campioni reali):** manda il messaggio pronto in `.cantiere/tmp/s83/messaggio-raccolta.md` ad amici con banche diverse (Intesa, Fineco, Poste, Revolut, BBVA, ING, N26, Nexi, ecc.) per aggiungere i profili verificati oltre ai 2 UniCredit già presenti.
  2. **S-83s (spike su iPhone reale):** crea un'automazione in Comandi («Quando ricevo una notifica da UniCredit» → Esegui subito → azione Bucktrail «Registra da notifica» con Testo = Notifica) e verifica:
     - come Comandi serializza «Notifica» (solo corpo o titolo + corpo);
     - se «Riassumi notifiche» di Apple Intelligence altera il testo;
     - nome esatto passato nel campo `App` (per confermare `iosAppNames` in `bank-profiles-v1.json`);
     - se l'automazione Messaggi parte senza conferma su iOS 27.
  3. **S-83q2 (Android):** verifica su un telefono Android il nome pacchetto esatto di UniCredit (`com.unicredit`?) e testa l'accesso alle notifiche da APK (impostazioni con restrizioni su Android 13+).
- **↩️ Cosa riportare:** nuovi testi di notifica (mascherati) da aggiungere a `bank-notification-corpus-v1.json` e `bank-profiles-v1.json` (in `MoneyTracker/BankNotifications/Engine/` e `03_CODICE/bucktrail-android/app/src/main/assets/`).


---

## 10. Approvazioni grafica, colori, testi e clausole legali (prima della pubblicazione)
- **📍 Dove:** Browser locale (per i mockup HTML) + editor/chat col capocantiere.
- **▶️ Cosa fare:**
  1. **Colori e grafica (Variante C Adattiva Sentiero scelta in autonomia):** apri nel browser i 3 mockup e conferma `✅` (o chiedi modifiche):
     - S-89m (Login Apple/Google): `.cantiere/tmp/s89/mockup/index.html`
     - S-92m (Paywall P1–P5): `.cantiere/tmp/s92/mockup/index.html`
     - S-83m (Cassetta bozze bancarie): `.cantiere/tmp/s83/mockup/index.html`
  2. **Clausole legali Termini d'uso:** fai verificare da un professionista il paragrafo `[DA COMPLETARE]` prima di pubblicare il sito:
     - `SOCIAL/landing/termini.html:41`
     - `SOCIAL/landing/terms-en.html:41`
  3. **Testi store & note App Review / Play:** rileggi `.cantiere/tmp/s92/store-testi.md`, `.cantiere/tmp/s89/privacy-store.md`, `.cantiere/tmp/s83/note-revisori.md`.
  4. **Pubblicazione landing (`SOCIAL/landing/`):** privacy aggiornata (login social, acquisti in-app, notifiche bancarie on-device), termini e 2 FAQ Apple/Android sono **solo scritti in locale, NON pubblicati** (hash CSP `<style>` invariato). Pubblica su Cloudflare Pages solo dopo la tua approvazione.
- **↩️ Cosa riportare:** ok su mockup S-89c / S-92c / S-83c, clausole legali definitive, via libera al merge `notte-lancio` → `main` dopo il collaudo del capocantiere.

---

## Mappa rapida: Dato mancante → dove incollarlo (`file:riga`)

| Dato / Interruttore | Dove incollare (`file:riga`) |
|---|---|
| Google Client ID iOS (`<ID>.apps.googleusercontent.com`) | `MoneyTracker/Auth/SocialAuthConfig.swift:26` (`googleClientID`) e `MoneyTracker/Info.plist:6` (`GIDClientID`) |
| Google URL Scheme invertito (`com.googleusercontent.apps.<ID>`) | `MoneyTracker/Info.plist` (`CFBundleURLSchemes` sotto `CFBundleURLTypes`) |
| Google Web Client ID (Android) | `03_CODICE/bucktrail-android/app/build.gradle.kts:42,53` (`GOOGLE_WEB_CLIENT_ID` o `-PgoogleWebClientId=...`) |
| Apple App Apple ID (numerico, da App Store Connect) | `MoneyTracker/Store/StoreConfig.swift:28` (`appleAppAppleID`) + segreto Supabase `APPLE_APP_APPLE_ID` |
| Google Play License Public Key (base64) | `03_CODICE/bucktrail-android/app/build.gradle.kts:47,59` (`PLAY_LICENSE_PUBLIC_KEY` o `-PplayLicensePublicKey=...`) |
| Interruttore release Login Social iOS | `MoneyTracker/Auth/SocialAuthConfig.swift:13` (`isEnabledInRelease = false` → `true`) |
| Interruttore release Login Social Android | `03_CODICE/bucktrail-android/app/build.gradle.kts:58` (`SOCIAL_LOGIN_ENABLED` `"false"` → `"true"`) |
| Interruttore release Paywall/Acquisti iOS | `MoneyTracker/Store/StoreConfig.swift:31` (`isEnabledInRelease = false` → `true`) |
| Interruttore release Paywall/Acquisti Android | `03_CODICE/bucktrail-android/app/build.gradle.kts:62` (`STORE_PAYWALL_ENABLED` `"false"` → `"true"`) |
| Clausole legali Termini (IT / EN) | `SOCIAL/landing/termini.html:41` e `SOCIAL/landing/terms-en.html:41` |
