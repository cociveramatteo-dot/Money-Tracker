# Progetto S-89 — Login con Apple e Google (iOS + Android)

> Architetto (Claude Code · Opus), 2026-12-01, lavoro notturno. **Proposta: va approvata (S-89z) prima del codice.**
> **Per chi esegue:** file autosufficiente. Leggi §1–§6 e la sezione del tuo task in §16. Non serve la chat.
> Fonti verificate il 2026-12-01: guide Supabase (Apple, Google, Identity Linking), Apple TN3194, note di rilascio GoogleSignIn-iOS, forum Apple 4.8. Dove scritto «non verificato» manca la fonte.

---

## 0. Indice
1. Obiettivo · 2. Stato attuale (codice) · 3. Vincoli e decisioni · 4. Flussi tecnici (nonce, token, Supabase) · 5. Schermata e badge ·
6. Collegamento account (linking) · 7. Email nascosta Apple · 8. Cancellazione account e revoca · 9. Protezione avanzata E2E senza password ·
10. Logout e cambio utente · 11. Offline ed errori · 12. Regole Apple/Google e grafica pulsanti · 13. Privacy · 14. Configurazione (Matteo) ·
15. Test e sicurezza · 16. Task · 17. Rischi · 18. Decisioni da approvare da Matteo

---

## 1. Obiettivo
All'apertura dell'app (iOS) o da Impostazioni → Account (Android) l'utente vede una schermata come il riferimento «halo»
(`/Users/matteo/Downloads/IMG_8197.jpg`): logo in alto, in basso tre pulsanti larghi a capsula
**«Continua con Apple» · «Continua con Google» · «Continua con email»**, un badge **«Ultimo usato»** sul metodo usato l'ultima volta,
in fondo i link **Privacy · Termini**. Apple e Google fanno entrare con un tocco; «Continua con email» apre **le schermate di oggi,
identiche** (accesso, registrazione, password dimenticata).

Risultato atteso: nessun doppione di account per chi usa la stessa email, nessun furto di account, nessun dato di un account visto
da un altro, cancellazione account conforme ad Apple 5.1.1(v), Protezione avanzata invariata.

Fuori da v1 (motivato in §3): collegamento manuale di un secondo metodo da Impostazioni, endpoint notifiche server-to-server di Apple,
«imposta una password» per account social (resta possibile col «Password dimenticata?» di oggi, §6.5).

---

## 2. Stato attuale (letto nel codice il 2026-12-01)

| Cosa | iOS | Android |
|---|---|---|
| Client Supabase | `supabase-swift` **2.48.0** (`Package.resolved`) in `Auth/SupabaseManager.swift` (singleton, `session` osservata, `authStateChanges`) | **nessuna libreria**: HTTP puro `sync/SupabaseApi.kt` (`HttpSupabaseApi`, `HttpURLConnection`), `sync/AuthManager.kt`, sessione cifrata con Keystore (`KeystoreSessionStore`) |
| Login obbligatorio? | **Sì**: `MoneyTrackerApp.swift` `RootView` mostra `LoginView()` se `!auth.isLoggedIn` | **No**: app locale; «Accedi o crea un account» in Impostazioni → Account (`ui/screens/AuthScreens.kt`, `AccountSection.kt`) — DECISIONI «Account facoltativo su Android» |
| Metodi | email+password (`signIn`, `signUp`, `resetPassword`) | uguale (`api.signIn/signUp/recover`) |
| Logout | `SyncService.signOutAndClear` → push in sospeso, poi `clearLocalData` (+ sessione E2E) e `auth.signOut(expectedUser:)` | `AuthManager.signOut(expectedUser)` + pulizia in `SyncService.kt` |
| Proprietà dello store locale | `SyncService.lastSyncedUser` (UUID in `UserDefaults`); `prepareE2ELogin` svuota lo store se cambia utente e **verifica che sia vuoto** prima di caricare | equivalente in `SyncEngine`/`SyncService.kt` |
| Eliminazione account | RPC `delete_own_account` (`delete from auth.users where id = auth.uid()`, cascata su 7+2 tabelle: DECISIONI 2026-11-26) con token «bloccato» sull'utente | `AuthManager.deleteAccount`/`deleteAccountToken` stessa RPC |
| Protezione avanzata | DEK casuale avvolta con **frase di sicurezza separata dalla password** e con chiave di recupero (`progetto-e2e-sync.md` §3.2; DECISIONI riga «Scartata: chiave derivata dalla password di login») | uguale |
| Email di servizio | Supabase → SMTP **Brevo** (S-50x), mittente su `bucktrailapp.com` (indirizzo esatto non verificato nei file: controllarlo in Supabase → Auth → SMTP) | uguale |
| Identificativi app | bundle `com.matteo.moneytracker.MoneyTracker` | `applicationId = com.bucktrail.android`, minSdk 26, targetSdk 36 |
| Sito | `SOCIAL/landing/privacy.html` + `privacy-en.html` (Cloudflare Pages); **nessuna pagina Termini** | — |

Conseguenza chiave: l'isolamento tra account è già fatto **per `user_id`**, non per email. Se il login social finisce sullo **stesso**
`user_id` (collegamento automatico, §6) i dati locali restano; se crea un `user_id` **nuovo**, i meccanismi esistenti svuotano lo store
prima di sincronizzare. S-89 non deve cambiare questa logica: **iOS non tocca `Sync/`**; Android tocca solo `sync/AuthManager.kt` e
`sync/SupabaseApi.kt` (il client di autenticazione sta in quel pacchetto).

---

## 3. Vincoli e decisioni

### 3.1 Vincolanti (di Matteo, PIANO S-89)
- Tre pulsanti grandi, badge «Ultimo usato», Privacy e Termini in fondo; email dietro «Continua con email» **com'è oggi**.
- Zona Auth/ autorizzata come lavoro nuovo, fuori dal restyling. Dopo S-88. **Colori: `[?]` Matteo** (§12.3): niente grafica definitiva prima.

### 3.2 Dell'architetto

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| L1 | **Token nativo → Supabase `signInWithIdToken` (grant `id_token`) con nonce**, su entrambe le piattaforme per Google e su iOS per Apple. | Nessuna pagina web, UX di sistema, Supabase verifica firma, `aud` e nonce. | OAuth web ovunque (pagina con dominio `…supabase.co`, più passaggi). |
| L2 | **iOS Apple: `AuthenticationServices`** (`ASAuthorizationAppleIDProvider`), scope **solo `.email`** (niente `.fullName`). | L'app non usa il nome: meno dati (privacy label più corta), e sparisce il problema «nome solo al primo login». | Chiedere il nome (dato inutile, va salvato subito o è perso). |
| L3 | **iOS Google: SDK `GoogleSignIn-iOS` ≥ 9.0.0** (SPM, versione fissata), che accetta un **nonce personalizzato** (release notes Google: «9.0.0 adds support for a custom nonce»; 10.x richiede iOS 15+). «Skip nonce check» di Supabase resta **spento**. Dopo il login Supabase si chiama `GIDSignIn.sharedInstance.signOut()`: l'unica sessione è quella Supabase. | Foglio di sistema su `google.com`; nonce = protezione da replay. | `signInWithOAuth` + `ASWebAuthenticationSession` (zero dipendenze, ma foglio su `zblpzufsikxhuzdtcucg.supabase.co`: sembra phishing; dominio personalizzato Supabase a pagamento). SDK < 9 con «Skip nonce check» (toglie una difesa). |
| L4 | **Android Google: Credential Manager** (`androidx.credentials` + `googleid`), opzione **`GetSignInWithGoogleOption`** (flusso da pulsante), `serverClientId` = **client Web**, nonce hash. | API raccomandata da Google; quella vecchia (`GoogleSignInClient`) è deprecata. | Google Sign-In legacy; One Tap automatico all'apertura (invadente). |
| L5 | **Android Apple: sì, via OAuth web PKCE** (Custom Tabs → Supabase `/authorize?provider=apple` → `bucktrail://auth-callback?code=…` → `/token?grant_type=pkce`). Lo stesso percorso fa da **ripiego per Google** su telefoni senza Google Play Services. *(da approvare: D1)* | Chi si è registrato con Apple su iPhone (soprattutto con email nascosta) altrimenti **non potrebbe mai entrare su Android**. | Niente Apple su Android (Google non lo chiede, ma blocca gli utenti iPhone→Android). |
| L6 | **Collegamento solo automatico** (comportamento di Supabase: stessa email verificata → stesso utente). **Collegamento manuale spento** in Supabase. *(D2)* | Il collegamento manuale ha avuto un problema di sicurezza pubblicato nel 2026 (ANT-2026-7WJV60DR, «Manual identity linking enables account takeover via unverified email», stato della correzione **non verificato**); con l'opzione spenta la superficie non esiste. | Pulsante «Collega Apple/Google» in Impostazioni in v1 (rimandato a S-89v2 dopo verifica della correzione). |
| L7 | **Revoca Apple alla cancellazione con ri-autenticazione**: al momento di «Elimina account» l'app chiede di nuovo «Continua con Apple», ottiene un `authorizationCode` fresco e lo manda a una **Edge Function `apple-revoke`** che lo scambia e revoca. **Nessun token Apple conservato sul server.** | Conforme a TN3194 senza tabelle nuove né segreti di lunga durata nel database; la ri-autenticazione è anche una conferma forte prima di un'azione irreversibile. | Conservare il refresh token Apple al login (tabella nuova, cifratura, rotazione, più superficie). Nessuna revoca (rischio rifiuto App Review). |
| L8 | **Protezione avanzata invariata**: la chiave **non** dipende dal metodo di accesso (già oggi è indipendente dalla password). | Vedi §9. | Chiave derivata da token/ID Apple o Google; passkey PRF (rimandata). |
| L9 | **Badge «Ultimo usato» solo sul dispositivo**, valore `apple|google|email`, mai l'email. | Nessun dato personale, niente sync. | Keychain (sopravvive alla reinstallazione su iOS: badge «fantasma»). |
| L10 | **Nonce: 32 byte casuali → base64url senza padding (43 caratteri) = nonce grezzo; al fornitore va `hex_minuscolo(SHA256(UTF-8(grezzo)))`; a Supabase va il grezzo.** Una funzione pura per piattaforma con **vettori condivisi**. | È lo schema che Supabase (GoTrue) verifica: confronta l'hash del nonce ricevuto con la claim `nonce` del token (pattern della guida Supabase Apple/Google: «hashed nonce» al fornitore, «raw nonce» a Supabase). | Nonce in chiaro al fornitore (Supabase lo rifiuta). |
| L11 | **Edge Function e script server in `03_CODICE/supabase/`** (non nella root, REGOLE-PROGETTO «Struttura cartella»). | Regola della root. | `supabase/` nella root. |
| L12 | **Una sola sessione: quella Supabase.** Logout = logout Supabase (+ `clearCredentialState` su Android); Apple non ha logout. | Meno stati da tenere allineati. | Tenere viva la sessione Google SDK. |

---

## 4. Flussi tecnici

### 4.1 Nonce (uguale su iOS e Android)
```
grezzo  = base64url_senza_padding( 32 byte da SecRandomCopyBytes / SecureRandom )   // 43 caratteri, mai loggato, mai salvato su disco
hash    = hex_minuscolo( SHA256( UTF-8(grezzo) ) )                                   // 64 caratteri
fornitore (Apple request.nonce / GIDSignIn nonce / GetSignInWithGoogleOption.setNonce) ← hash
Supabase signInWithIdToken(nonce:)                                                     ← grezzo
```
- Un nonce nuovo **per ogni tentativo**; si butta dopo successo, errore o annullamento.
- Prima di chiamare Supabase il client **controlla** che la claim `nonce` del token (decodifica base64 del payload, senza verificare la firma:
  quella la verifica Supabase) sia uguale a `hash`; se no → errore «riprova», niente chiamata. Difende dal token Google «in cache» con nonce vecchio
  (problema segnalato dalla comunità Supabase: «cached token … generated with a different nonce»).
- Vettori condivisi `nonce-vectors.json` (iOS `MoneyTrackerTests/Fixtures/`, Android `app/src/test/resources/`): almeno
  `"abc" → ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` (vettore standard SHA-256), stringa vuota rifiutata, un grezzo di 43 caratteri reale.
- Verifica lato server: la guida Supabase (esempi Flutter/Android) passa l'hash al fornitore e il grezzo a Supabase. Il confronto esatto nel
  sorgente GoTrue **non è stato verificato stanotte**: la prova reale S-89t lo conferma (un nonce sbagliato deve dare errore).

### 4.2 iOS — Apple
1. `AppleSignInCoordinator` (nuovo, `Auth/AppleSignInCoordinator.swift`): crea `ASAuthorizationAppleIDProvider().createRequest()`,
   `requestedScopes = [.email]`, `nonce = hash`; `ASAuthorizationController` con delegate trasformato in `async throws` (una `CheckedContinuation`
   chiamata **una sola volta**; `presentationAnchor` = finestra attiva).
2. Esito: `ASAuthorizationAppleIDCredential` → `identityToken` (Data UTF-8 → String), `authorizationCode` (serve solo in §8), `user` (sub).
3. `SupabaseManager.signInWithApple(idToken:rawNonce:)` → `client.auth.signInWithIdToken(credentials: OpenIDConnectCredentials(provider: .apple, idToken:, nonce: grezzo))`.
4. Successo → `LastLoginMethodStore.set(.apple)`; `UserDefaults` `auth.appleNativeUser = sub` (serve solo al controllo §11.3; non è un segreto).
5. Entitlement `com.apple.developer.applesignin = ["Default"]` in `MoneyTracker.entitlements` (con capability Xcode). **Prova reale solo con
   l'account Apple Developer pagato** (S-89r); prima si scrive e si testa con finti.

### 4.3 iOS — Google
1. SPM `https://github.com/google/GoogleSignIn-iOS` versione esatta ≥ 9.0.0 (l'impresa sceglie l'ultima stabile e la scrive nel commit).
2. `Info.plist`: `GIDClientID` = client iOS; `CFBundleURLTypes` con lo **schema invertito** del client iOS (`com.googleusercontent.apps.…`);
   `GIDServerClientID` **non** impostato (il token deve avere `aud` = client iOS, che sta nella lista Supabase).
3. `onOpenURL { GIDSignIn.sharedInstance.handle($0) }` nella scena.
4. `GoogleSignInCoordinator`: `GIDSignIn.sharedInstance.signIn(withPresenting:hint:nil, additionalScopes:nil, nonce: hash)` (firma esatta da
   leggere negli header della versione scelta) → `result.user.idToken?.tokenString` (+ `accessToken.tokenString`, facoltativo per Supabase).
5. `SupabaseManager.signInWithGoogle(idToken:accessToken:rawNonce:)` → `OpenIDConnectCredentials(provider: .google, …)`; poi
   `GIDSignIn.sharedInstance.signOut()` (L12). Scope: quelli base (openid, email, profile) — nessuno aggiuntivo.

### 4.4 Android — Google (Credential Manager)
1. Dipendenze: `androidx.credentials:credentials`, `androidx.credentials:credentials-play-services-auth`,
   `com.google.android.libraries.identity.googleid:googleid` (ultime stabili, scritte nel commit). Regole R8 se la documentazione le chiede.
2. `GetSignInWithGoogleOption.Builder(serverClientId = WEB_CLIENT_ID).setNonce(hash).build()` → `CredentialManager.getCredential(activity, request)`
   → `GoogleIdTokenCredential.createFrom(credential.data).idToken`.
3. `WEB_CLIENT_ID` da `BuildConfig` (letto al build come URL e chiave anon oggi; **non è un segreto**, ma resta fuori dai documenti).
4. `HttpSupabaseApi.signInWithIdToken(provider, idToken, nonce)` = `POST /auth/v1/token?grant_type=id_token`, corpo
   `{"provider":"google","id_token":…,"nonce":<grezzo>}` → stessa lettura `Session` di `signIn`. In `AuthManager`: `signInWithIdToken(…)` → `set(session)`.
5. Errori: `GetCredentialCancellationException` → silenzio; `NoCredentialException` / `GetCredentialProviderConfigurationException`
   (niente account Google o niente Play Services) → **ripiego web §4.5 con `provider=google`**; rete → messaggio offline.

### 4.5 Android — Apple (e ripiego Google) con OAuth web PKCE
1. `verifier` = 64 caratteri casuali in `[A-Za-z0-9-._~]`; `challenge = base64url_senza_padding(SHA256(verifier))`. Vettore RFC 7636 App. B:
   `dBjftJeZ4CVP-mB92K27uhbUJU2p1r-wW1gFWFOEjXk → E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM`.
2. Apre in **Custom Tab** (`androidx.browser`):
   `{base}/auth/v1/authorize?provider=apple&redirect_to=bucktrail%3A%2F%2Fauth-callback&code_challenge=<challenge>&code_challenge_method=s256`.
3. `AuthCallbackActivity` (nuova, `exported=true`, `launchMode=singleTask`, intent-filter `bucktrail://auth-callback`, nessun altro dato accettato):
   legge solo `code` (o `error`/`error_description`), poi `POST /auth/v1/token?grant_type=pkce` con `{"auth_code":code,"code_verifier":verifier}`.
4. Il `verifier` vive in memoria e, per sopravvivere alla morte del processo mentre il Custom Tab è aperto, nello stesso store cifrato della
   sessione con **scadenza 10 minuti, uso singolo**. **Un callback senza flusso in sospeso si ignora** (vedi §15.2 «login CSRF»).
5. Formato esatto delle due chiamate: è quello usato da `supabase-js` per il flusso PKCE; **da confermare** sul server finto e nella prova reale
   (S-89t) — se Supabase rispondesse diversamente, l'impresa si ferma e lo scrive in CONSEGNA.
6. In Supabase: `bucktrail://auth-callback` nella lista **Redirect URLs** (S-89s).

### 4.6 Cosa verifica Supabase (e cosa no)
Supabase controlla firma (chiavi pubbliche Apple/Google), scadenza, `iss`, **`aud` ∈ lista «Client IDs»** del provider, nonce. Quindi:
la lista Client IDs contiene **solo** i nostri ID (un token emesso per un'altra app non entra). Il client non verifica firme (non serve e
duplicherebbe codice di sicurezza).

---

## 5. Schermata e badge

### 5.1 Struttura (colori `[?]`, §12.3)
- **iOS**: nuova `Auth/AuthWelcomeView.swift` diventa la radice al posto di `LoginView()` in `RootView` (`MoneyTrackerApp.swift`, solo quella riga).
  `NavigationStack`; «Continua con email» → `navigationDestination` verso **`LoginView` invariata** (che continua ad aprire `SignUpView`).
  L'unica modifica ammessa a `LoginView`: toglierle il `NavigationStack` interno se crea un doppio stack (verificarlo; altrimenti nulla).
- **Android**: nuova `AuthWelcomeScreen` in `ui/screens/AuthScreens.kt` (o file nuovo `AuthWelcomeScreen.kt`) mostrata dove oggi si apre il
  login a tutto schermo con «Chiudi»; «Continua con email» → le schermate di oggi.
- Dall'alto: logo Bucktrail + nome (dimensioni dal mockup S-89m), spazio, **tre pulsanti** alti ≥ 50 pt/dp a capsula, larghezza piena meno i margini
  `DS.Space`, distanza 12; sotto, piccoli, «Privacy» e «Termini» (aprono `https://bucktrailapp.com/privacy` / `/privacy-en` secondo la lingua e
  la pagina Termini, S-89k) con `SFSafariViewController` / Custom Tab.
- Ordine dei pulsanti: Apple, Google, email (come il riferimento; Apple in cima rispetta lo spirito della 4.8 e l'HIG che chiede che Apple non sia
  meno visibile degli altri).
- Durante un accesso: tutti i pulsanti disabilitati, indicatore di attività nel pulsante premuto; VoiceOver/TalkBack: etichette complete;
  Dynamic Type fino ad AX-XL senza testo tagliato (i pulsanti crescono in altezza).
- Riga errore sotto i pulsanti (stesso stile di `LoginView.errorSection`).

### 5.2 Badge «Ultimo usato»
- Chiave **`auth.lastMethod`** in `UserDefaults.standard` (iOS) / `SharedPreferences` «auth» (Android). Valori ammessi: `apple`, `google`, `email`;
  qualunque altro valore = nessun badge.
- Si scrive **solo dopo** una sessione Supabase ottenuta con quel metodo (email: dopo `signIn` riuscito; dopo `signUp` solo se la sessione arriva subito).
- **Logout: resta** (è proprio il momento in cui serve). **Eliminazione account: si cancella.** **Reinstallazione: sparisce** (UserDefaults e
  SharedPreferences vengono cancellati; su Android con Backup automatico attivo potrebbe tornare: escludere la chiave dal backup con
  `data_extraction_rules`/`full_backup_content` **solo se** l'app ha già regole di backup — altrimenti va bene anche che torni, è innocuo).
- Testo «Ultimo usato» in un'etichetta piccola a capsula sul bordo superiore destro del pulsante, come nel riferimento; per VoiceOver diventa parte
  dell'etichetta del pulsante («Continua con Google, ultimo usato»).

---

## 6. Collegamento con account esistenti (niente doppioni, niente furti)

### 6.1 Regola di Supabase usata
Documentazione «Identity Linking»: *«Supabase Auth automatically links identities with the same email address to a single user»*; i collegamenti
automatici verso un utente con **email non verificata** sono esclusi (*«insecure … could lead to pre-account takeover attacks»*); quando un'identità
nuova si collega, **le altre identità non confermate dell'utente vengono rimosse** (frase presente in una copia della documentazione: **da
confermare** nella prova S-89t, caso F3). Collegamento **manuale** spento (L6).

### 6.2 Casi

| # | Situazione | Esito atteso | Come si verifica |
|---|---|---|---|
| C1 | Account email **confermato** `a@gmail.com` → «Continua con Google» con `a@gmail.com` | **Stesso `user_id`**, dati e Protezione avanzata intatti, nessun doppione | S-89t: `auth.identities` mostra `email`+`google` sullo stesso utente |
| C2 | Come C1 con Apple che **condivide** l'email reale | Stesso `user_id` (Apple dichiara l'email verificata) | S-89t |
| C3 | Apple con **email nascosta** (`…@privaterelay.appleid.com`) e account email esistente | **Utente nuovo** (email diverse: non collegabile in automatico). Vedi §6.4 | S-89t |
| C4 | Account email **non confermato** (registrato ma link mai cliccato) → Google stessa email | Supabase collega al vero proprietario dell'email e **rimuove l'identità email non confermata**: la password scelta da chi non ha confermato **non deve più funzionare** | S-89t caso F3 (test di furto) |
| C5 | Account solo Google → «Continua con email» → «Crea un account» con la stessa email | Supabase risponde come se fosse andato a buon fine ma **non manda email** (anti-enumerazione, da documentazione). L'app mostra già «controlla la posta»: si aggiunge una riga «Non arriva? Forse ti sei registrato con Apple o Google: usa quei pulsanti» | S-89t |
| C6 | Account solo Google → «Accedi» con email+password | «Credenziali non valide» + suggerimento «Se ti sei registrato con Apple o Google usa quei pulsanti» (nessuna rivelazione: il suggerimento compare **sempre** con quell'errore) | unit test mappa errori |
| C7 | Account Google con email **non verificata** da Google (`email_verified=false`, raro: account Google con email esterna mai confermata) | Supabase non collega; comportamento esatto (utente nuovo o errore) **non verificato** | S-89t se si trova un account così; altrimenti rischio accettato (R5) |
| C8 | Stessa persona, Apple su iPhone (email nascosta) poi Android | Su Android «Continua con Apple» (L5) → stesso `sub` → stesso utente | S-89t |
| C9 | Google su Android, poi iPhone «Continua con Google» | stesso `sub` Google (stesso progetto Google Cloud) → stesso utente | S-89t |

### 6.3 Perché non c'è rischio di «mescolare» dati col collegamento
Il collegamento non cambia mai il `user_id` di chi è già dentro: o si entra nell'utente esistente (C1, C2, C4) o se ne crea uno nuovo (C3).
I dati locali seguono `lastSyncedUser` (§10). Nessun codice di unione tra due utenti.

### 6.4 Utente nuovo creato per sbaglio (C3)
- Al **primo** accesso con Apple di un utente appena creato (`user.createdAt` entro 2 minuti **e** una sola identità **e** email che finisce con
  `@privaterelay.appleid.com`) l'app mostra **una volta** un avviso: «Hai già un account Bucktrail con la tua email? Esci e usa "Continua con email".»
  Pulsanti «Esci» (logout normale) / «Ok». Su un dispositivo con store già vuoto non si perde nulla.
- Chi ha comunque due account: può spostare i dati con **Esporta backup (v2) dall'uno → Importa nell'altro** (S-71, già presente). Una riga nelle FAQ
  del sito (redattore, S-89k).
- Il collegamento manuale «Collega Apple» resta per S-89v2 (D2).

### 6.5 Account social che vuole anche la password
Non c'è un pulsante in v1. Funziona già: «Continua con email» → «Password dimenticata?» → link via email → nuova password (Supabase aggiunge l'accesso
con password allo stesso utente). Per gli indirizzi nascosti Apple serve l'inoltro configurato (§7). Comportamento da provare in S-89t (esiste una
segnalazione GitHub su metadati non aggiornati in questo caso: `supabase/auth#2472`, impatto non verificato).

---

## 7. Email nascosta Apple (Private Email Relay)
- L'indirizzo `…@privaterelay.appleid.com` è l'email dell'utente in Supabase; è unico per noi; l'app lo mostra in Impostazioni → Account come oggi
  mostra l'email, con sotto «Email nascosta da Apple».
- **Inoltro**: Apple consegna all'utente solo le email inviate da **domini/indirizzi registrati** nel portale («Sign in with Apple for Email
  Communication», guida Supabase: *«enables Apple to send relay emails through your domain»*) e che passano SPF (e DKIM). Quindi:
  1) registrare il dominio `bucktrailapp.com` e **l'indirizzo mittente esatto** che Supabase usa via Brevo (leggerlo in Supabase → Auth → SMTP);
  2) verificare in Brevo che il dominio sia **autenticato** (SPF/DKIM su Cloudflare). Stato attuale **non verificato** nei file. Istruzioni in §14.1 passo A6 e §14.3.
- Quali email arrivano a un utente Apple: solo «Password dimenticata?» (§6.5) ed eventuale cambio email. Nessun marketing (la lista d'attesa è un'altra cosa).
- **Recupero**: chi entra con Apple recupera l'accesso **rientrando con Apple** su qualunque dispositivo (Android compreso, L5). Se perde l'Apple Account
  e non ha impostato una password, non c'è recupero (come per qualunque servizio che usa solo Apple): scritto nelle FAQ.
- Se l'utente spegne l'inoltro in iCloud, le nostre email non arrivano: accettato (nessuna email indispensabile). Le notifiche server-to-server
  Apple (`email-disabled`, `consent-revoked`, `account-delete`) richiedono un endpoint: **rimandato a S-89v2** (R6).

---

## 8. Cancellazione account e revoca

### 8.1 iOS, utente con identità Apple (obbligo App Store 5.1.1(v) + TN3194)
Ordine in «Elimina account» (dopo la doppia conferma di oggi, in `Views/SettingsView.swift` → nuovo helper `Auth/AccountDeletionFlow.swift`):
1. Se `session.user.identities` contiene `provider == "apple"`: testo «Per completare l'eliminazione conferma con Apple» → richiesta Apple come §4.2
   (scope vuoto, nonce nuovo) → `authorizationCode` (valido pochi minuti, uso singolo).
2. `POST {SupabaseURL}/functions/v1/apple-revoke` con `Authorization: Bearer <access token>` e corpo `{"code":"…"}`.
3. Risposta 200 → passo 4. Errore o annullamento → avviso «Non siamo riusciti a scollegare Apple. Puoi eliminare comunque l'account e poi togliere
   Bucktrail da Impostazioni → [il tuo nome] → Accedi con Apple.» con «Elimina comunque» / «Annulla». (TN3194: la cancellazione va completata anche
   senza token; l'utente va indirizzato alla revoca manuale.)
4. `SyncService.shared.deleteAccount(context:)` **invariato** (RPC `delete_own_account`, cascata su tutte le tabelle, pulizia locale, logout).
5. Dopo: `LastLoginMethodStore.clear()`, `auth.appleNativeUser` rimosso.

### 8.2 Edge Function `apple-revoke` (`03_CODICE/supabase/functions/apple-revoke/index.ts`, Deno/TypeScript)
- `verify_jwt` **attivo**. Ricava l'utente con `supabase.auth.getUser(jwt)` (client con chiave anon + header dell'utente: **niente service role**).
- Prende l'identità `apple` dell'utente (`identities[].provider == "apple"` → `id`/`provider_id` = `sub` Apple). Nessuna → 400 `no_apple_identity`.
- Genera il **client secret JWT** al volo: header `{alg:"ES256", kid:APPLE_KEY_ID}`, claims `{iss:APPLE_TEAM_ID, iat:ora, exp:ora+300, aud:"https://appleid.apple.com", sub:APPLE_CLIENT_ID}`
  firmato con la chiave `.p8` (libreria `jose`, versione fissata). `APPLE_CLIENT_ID` = bundle iOS (il codice nasce dall'app nativa).
- `POST https://appleid.apple.com/auth/token` (form: `client_id`, `client_secret`, `code`, `grant_type=authorization_code`) → `refresh_token`, `id_token`.
- Controlla che `id_token.sub` == `sub` dell'identità dell'utente e `aud` == `APPLE_CLIENT_ID` (il token arriva direttamente da Apple in TLS: basta
  decodificarlo). Diverso → **403 `apple_account_mismatch`** e **nessuna revoca** (non si scollega l'Apple ID di un altro).
- `POST https://appleid.apple.com/auth/revoke` (form: `client_id`, `client_secret`, `token=<refresh_token>`, `token_type_hint=refresh_token`) → 200 = ok.
- Risposte: 200 `{revoked:true}`; 400 codice mancante/scaduto (`invalid_grant`); 403; 502 Apple non raggiungibile. **Mai** registrare nei log codice,
  token o secret (solo esito e codice d'errore). Solo `POST`; corpo ≤ 4 KB; timeout verso Apple 8 s.
- Segreti in Supabase → Edge Functions → Secrets: `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID`, `APPLE_PRIVATE_KEY` (contenuto `.p8`). Mai nel repository.
- Test: Deno test con `fetch` finto (casi: ok, invalid_grant, sub diverso, Apple 500, metodo GET, corpo enorme, senza JWT).

### 8.3 Android, utente Apple
Il codice Apple ottenuto nel flusso web lo consuma Supabase: l'app non può revocare. Dopo l'eliminazione mostra le istruzioni di revoca manuale
(link `https://support.apple.com/102571`, testo come §8.1 punto 3). Conforme a TN3194; la regola 5.1.1(v) riguarda l'app iOS. *(Nota: il token emesso
per il Services ID va revocato con quel client_id: la funzione v1 non lo fa — R7.)*

### 8.4 Google
Google non chiede la revoca alla cancellazione. La sessione Google SDK non viene tenuta (L12); dopo l'eliminazione: iOS niente, Android
`CredentialManager.clearCredentialState()`. La privacy dice dove togliere l'accesso (`myaccount.google.com/permissions`, §13).

### 8.5 Cosa si cancella
- **Server**: `auth.users` dell'utente → cascata (identità, sessioni, refresh token Supabase, `mt_*`, `mt_e2e`, `mt_vault`, spese divise) — già verificato da Matteo (DECISIONI 2026-11-26).
- **Apple**: autorizzazione revocata (§8.1) o istruzioni manuali.
- **Locale**: come oggi (`clearLocalData`, chiave E2E dal Keychain/Keystore) + `auth.lastMethod`, `auth.appleNativeUser`, PKCE in sospeso (Android).

---

## 9. Protezione avanzata (E2E) senza password

### 9.1 Risposta alla domanda del PIANO («la chiave dipende dalla password?»)
**No.** Già oggi la DEK è casuale e avvolta con la **frase di sicurezza** (PBKDF2 600 000) e con la **chiave di recupero** (HKDF); la password
Supabase non entra mai nel calcolo (`progetto-e2e-sync.md` §3.2, DECISIONI «Scartata: chiave derivata dalla password di login»). Un utente Apple/Google
attiva, sblocca e recupera la Protezione avanzata **esattamente come uno email**.

### 9.2 Opzioni valutate

| Opzione | Pro | Contro | Esito |
|---|---|---|---|
| **A. Invariato: frase + chiave di recupero** | zero codice crittografico nuovo; già collaudato (S-50, Commissione 10/10); uguale su iOS/Android; indipendente dal metodo di accesso e dal collegamento | l'utente social deve inventare una frase (ma doveva farlo anche l'utente email: la frase è separata dalla password apposta) | **Scelta** |
| B. Chiave derivata da dati Apple/Google (`sub`, token) | nessuna frase | `sub` **non è segreto** (lo vede Supabase: annulla l'E2E); i token cambiano a ogni accesso | Scartata (insicura) |
| C. DEK nel portachiavi iCloud / Block Store Google | niente frase sul secondo dispositivo | due sistemi diversi, nessun passaggio iPhone↔Android, dipende dagli account cloud | Scartata per v1 |
| D. Passkey con estensione PRF | elegante, senza frase | supporto e parità iOS/Android da verificare, crittografia nuova da collaudare | Possibile S-89v2/S-50v2, non ora |

### 9.3 Scenari (tutti invariati rispetto a oggi)
- **Nuovo telefono**: «Continua con Apple/Google» → stesso utente → lo stato E2E si legge da `mt_e2e` → schermata di sblocco → frase o chiave di recupero.
- **Cambio metodo** (prima email, poi Google collegato in automatico, C1): stesso `user_id` → stessa DEK; l'AAD usa lo `user_id`, non l'email.
- **Utente nuovo per sbaglio (C3)**: è un altro `user_id`, senza E2E finché non la attiva: nessuna confusione di chiavi (le chiavi sono per `user_id`).
- **Frase dimenticata / tutto perso**: come oggi (chiave di recupero / «ricomincia»).
- **Solo testo da aggiornare**: K11 «Non usare la password dell'account» resta corretto; per gli utenti social si aggiunge nulla (decisione: nessun testo nuovo).

---

## 10. Logout e cambio utente (nessuna mescolanza)
- **Non si cambia la logica**: `SyncService.signOutAndClear` (iOS) / equivalente Android prova a inviare le modifiche, poi svuota lo store e chiude la
  sessione; al login successivo `lastSyncedUser`/`prepareE2ELogin` svuota e **verifica vuoto** se l'utente è diverso.
- Il login social passa dagli **stessi** punti del login email: iOS `SupabaseManager.session` → `authStateChanges` → `RootView` → `mainAppView.task`
  (sync di login); Android `AuthManager.set(session)` → stesso percorso dell'`signIn` di oggi. **Regola per l'impresa**: i metodi nuovi devono finire in
  `set(session)` / nella sessione del client Supabase e **in nessun altro modo**; vietato scrivere `lastSyncedUser` o toccare lo store.
- Aggiunte al logout: Android `CredentialManager.clearCredentialState()` (best effort, errori ignorati); iOS `GIDSignIn.signOut()` (già fatto dopo il login).
  `auth.lastMethod` **non** si cancella al logout.
- Android senza account (uso locale) che accede per la prima volta con Google/Apple: stesso comportamento di oggi col primo accesso email (dati locali
  caricati se il cloud è vuoto; regole di S-50/S-52 invariate).
- **Test obbligatori** (§15.1): utente A (email) con dati → logout → Google con utente B → nessun dato di A visibile né caricato su B; e viceversa con Apple.

---

## 11. Offline e casi d'errore

### 11.1 Tabella messaggi (chiavi nuove, 7 lingue in S-89j)

| Caso | iOS (origine) | Android (origine) | Comportamento |
|---|---|---|---|
| Annullato dall'utente | `ASAuthorizationError.canceled` (1001); `GIDSignInError.canceled` | `GetCredentialCancellationException`; Custom Tab chiuso senza callback | **nessun messaggio**, pulsanti riattivati |
| Nessun Apple Account / simulatore | `ASAuthorizationError.unknown` (1000) o `.notHandled` | — | «Accedi al tuo Apple Account nelle Impostazioni del telefono e riprova.» |
| Offline | `URLError.notConnectedToInternet` ecc.; Google SDK errore rete | `ApiException(Network)`; eccezioni di rete del Credential Manager | «Serve una connessione a internet per accedere.» (`auth_offline`, se esiste già si riusa) |
| Nonce non corrispondente / token scaduto / `invalid id token` | errore Supabase 400 | idem | «Accesso non riuscito. Riprova.» + nuovo nonce al tentativo successivo |
| Account disattivato (bannato) | errore Supabase con codice `user_banned` (verificare il codice esatto nella risposta) | idem | «Questo account è disattivato. Scrivi a ciao@bucktrailapp.com.» |
| Troppi tentativi | 429 / `over_request_rate_limit` | `ErrorKind.RateLimit` | messaggio rate limit di oggi |
| Provider spento in Supabase | `provider is not enabled` / `Unsupported provider` | idem | «Questo metodo di accesso non è disponibile al momento.» |
| Niente account Google / niente Play Services | — | `NoCredentialException`, `GetCredentialProviderConfigurationException` | ripiego web §4.5 |
| Callback PKCE con `error` o senza flusso in sospeso | — | `AuthCallbackActivity` | errore generico / ignorato |
| Email account social → login con password | «Invalid login credentials» | idem | messaggio di oggi + suggerimento C6 |

### 11.2 Sessione
Invariata: sessione salvata (Keychain/Keystore), rinnovo automatico; rinnovo **rifiutato** → uscita **senza** cancellare i dati locali (come oggi);
errori di rete → sessione tenuta. Il metodo di accesso non cambia niente qui (i refresh token sono Supabase).

### 11.3 Revoca Apple dall'esterno (iOS)
- All'avvio e al ritorno in primo piano, **solo se** `auth.appleNativeUser` esiste: `ASAuthorizationAppleIDProvider().getCredentialState(forUserID:)`.
  **Solo `.revoked`** → `signOutAndClear` (come un logout). `.notFound`/`.transferred`/errore → **nulla** (un utente entrato su Android via web può
  risultare «notFound» sull'iPhone: uscire sarebbe un falso allarme).
- Osservare `ASAuthorizationAppleIDProvider.credentialRevokedNotification` → stesso controllo.

### 11.4 Nome Apple
Non richiesto (L2): nessun caso «nome solo al primo login». Nessun campo nome nell'app.

---

## 12. Regole Apple/Google e grafica dei pulsanti

### 12.1 App Store
- **4.8 Login Services**: un'app che offre un login di terze parti (Google) deve offrire anche un'opzione equivalente che limita i dati a nome ed email,
  permette di tenere l'email privata e non traccia senza consenso; Apple dice che **Sign in with Apple soddisfa** tutti i requisiti (forum Apple
  Developer, thread 760302/760113). Offrendo Apple sullo stesso schermo e con la stessa evidenza siamo coperti. Testo esatto della guideline da rileggere
  su `developer.apple.com/app-store/review/guidelines/#login-services` al momento dell'invio (non ricopiato qui).
- **5.1.1(v)**: eliminazione account dall'app (già presente) + revoca token Apple (§8).
- Note per App Review: nessun account demo necessario per Apple/Google; si lascia un account email di prova come oggi.

### 12.2 Google
- **Branding «Sign in with Google»**: logo «G» a colori **originale, non modificato**, testo ammesso «Continua con Google»; temi ammessi
  chiaro (sfondo `#FFFFFF`, bordo `#747775`), scuro (`#131314`, bordo `#8E918F`), neutro (`#F2F2F2`) — valori dalle linee guida Google, **da ricontrollare**
  su `developers.google.com/identity/branding-guidelines` al momento del mockup. Forma a capsula ammessa.
- **Apple HIG**: pulsante nero, bianco o bianco con bordo; logo Apple dalle risorse ufficiali; titolo «Continua con Apple» ammesso; dimensioni e
  raggio personalizzabili entro le linee guida; Apple non meno visibile di Google. Su iOS si può usare `SignInWithAppleButton` (SwiftUI) con
  `.signInWithAppleButtonStyle(.white/.black)` scelto in base allo schema colori (**adattivo**, regola del progetto: mai colori fissi né `preferredColorScheme`).
- **Google Play**: Data safety aggiornata (§13); **link web per chiedere l'eliminazione dell'account** (requisito Play per app con account): la sezione
  «Eliminazione dell'account» della privacy deve avere un'ancora stabile (es. `https://bucktrailapp.com/privacy#elimina-account`) da indicare in Play Console.
- **Consenso OAuth Google**: app «Bucktrail», email di assistenza, dominio autorizzato `bucktrailapp.com`, link privacy e termini; scope solo
  `openid`, `email`, `profile` (non sensibili: nessuna verifica Google richiesta; **il logo** sulla schermata di consenso richiede la verifica del brand:
  consigliato non caricarlo all'inizio).

### 12.3 Colori `[?]` (decisione di Matteo, S-89c)
Spazio di scelta reale, vincolato dalle regole sopra:
- Pulsante Apple: solo **bianco** o **nero** (o bianco con bordo).
- Pulsante Google: solo i tre temi Google.
- Pulsante email e sfondo: liberi (palette Sentiero `DS`).
Il mockup S-89m propone **3 varianti** (es. A: sfondo scuro tipo «halo», Apple e Google bianchi, email grigio scuro; B: sfondo `DS.paper` chiaro,
Apple nero, Google chiaro con bordo, email contorno; C: adattiva chiaro/scuro che passa da A a B col tema di sistema). Matteo sceglie.

---

## 13. Privacy
### 13.1 Sito (`SOCIAL/landing/privacy.html` e `privacy-en.html`) — testi del redattore, approvazione di Matteo, pubblicazione come S-50v
Aggiungere una sezione «Accesso con Apple o Google»:
- Apple: riceviamo un identificativo, l'email o l'**indirizzo nascosto** creato da Apple; niente nome (non lo chiediamo).
- Google: riceviamo identificativo, email e, nel profilo di base, **nome e foto profilo**; il fornitore di autenticazione li conserva insieme all'account
  (Supabase salva le informazioni del token nei metadati dell'utente), **l'app non li usa**. Dichiararlo con onestà.
- Base giuridica: esecuzione del servizio (come l'account email). Nessun uso pubblicitario. Uso conforme alla «Google API Services User Data Policy»
  (frase richiesta per il consenso OAuth).
- Come scollegare: Apple (Impostazioni iPhone → nome → Accedi con Apple), Google (`myaccount.google.com/permissions`); eliminazione: già descritta,
  più la revoca Apple automatica su iPhone.
- Destinatari: Apple e Google come fornitori dell'accesso (scelti dall'utente); Supabase invariato.
- Ancora `#elimina-account` (e `#delete-account` in inglese) per Google Play.

### 13.2 Termini
**Non esiste una pagina Termini.** Serve per il link della schermata e per la schermata di consenso Google. Bozza del redattore (fatti dell'app, nessuna
clausola legale inventata, segnaposto `[DA COMPLETARE]` dove serve un professionista), approvazione di Matteo. Alternativa (D4): sul solo iOS linkare
l'EULA standard Apple.

### 13.3 App Store privacy label / Google Play Data safety (aggiornamento, compilato da Matteo con le istruzioni)
| Dato | Prima | Dopo S-89 |
|---|---|---|
| Email | raccolta, collegata all'utente, Funzionalità dell'app | invariato (può essere l'indirizzo nascosto) |
| ID utente | raccolto, collegato | invariato (+ identificativo Apple/Google) |
| Nome | non raccolto | **raccolto** (solo account Google: nel profilo di base; non usato), collegato, Funzionalità dell'app |
| Foto | non raccolta | nei metadati c'è solo l'**indirizzo (URL)** della foto profilo Google, non il file. Per l'architetto non è «Foto o video» (che riguarda i file), ma l'interpretazione **non è verificata** con Apple: in dubbio si dichiara |
| Tracciamento | no | no |
Su Play: Data safety → «Informazioni personali: Nome, Indirizzo email, ID utente»; dati cifrati in transito; eliminazione richiedibile (link §12.2).

---

## 14. Configurazione: cosa serve a Matteo (passo passo)
> Il capocantiere copia questi passi in `.cantiere/PER-MATTEO.md` quando tocca a lui. **Segreti** (file `.p8`, client secret Google): mai in chat,
> mai nel repository, mai nel magazzino in chiaro; si incollano solo nei campi indicati di Supabase. Conservare il `.p8` nel gestore di password
> (Apple lo fa scaricare **una sola volta**). Gli **ID** (Team ID, Key ID, client ID) non sono segreti: Matteo li riporta al capocantiere.

### 14.1 S-89r · Apple Developer (solo dopo l'iscrizione a pagamento, gate S-92) — circa 20 minuti
📍 Browser, `https://developer.apple.com/account` → Certificates, Identifiers & Profiles.
- **A1 App ID**: Identifiers → l'App ID `com.matteo.moneytracker.MoneyTracker` (se non c'è: «+» → App IDs → App → Bundle ID esplicito uguale) →
  spunta **Sign In with Apple** → «Edit» → «Enable as a primary App ID» → Save. ⚠️ Se prima del lancio si decide di cambiare bundle ID (D6), farlo **prima** di questo passo.
- **A2 Team ID**: in alto a destra (10 caratteri) → riportarlo.
- **A3 Services ID** (serve solo per Android, D1): Identifiers → «+» → Services IDs → Description «Bucktrail Android», Identifier
  `com.bucktrail.signin` → Continue → Register → aprirlo → spunta Sign In with Apple → Configure → Primary App ID = quello di A1;
  Domains: `zblpzufsikxhuzdtcucg.supabase.co`; Return URLs: `https://zblpzufsikxhuzdtcucg.supabase.co/auth/v1/callback` → Save.
- **A4 Chiave**: Keys → «+» → nome «Bucktrail Sign in with Apple» → spunta Sign in with Apple → Configure → Primary App ID A1 → Register →
  **Download** del file `AuthKey_XXXXXXXXXX.p8` (una volta sola) → riportare il **Key ID** (10 caratteri).
- **A5 Xcode**: lo fa l'impresa (capability nel progetto); Matteo deve solo avere l'account aggiunto in Xcode → Settings → Accounts.
- **A6 Email nascoste**: Services → «Sign in with Apple for Email Communication» → Configure → aggiungere il dominio `bucktrailapp.com` e l'indirizzo
  mittente che Supabase usa (lo legge il capocantiere in Supabase → Authentication → Emails/SMTP e lo scrive qui) → Apple controlla SPF:
  deve risultare verificato (spunta verde). ↩️ Screenshot dell'esito.
- ↩️ Riportare: Team ID, Key ID, «A3 fatto», «A6 verde/rosso».

### 14.2 S-89q · Google Cloud (gratis, si può fare subito) — circa 25 minuti
📍 `https://console.cloud.google.com` con l'account `bucktrailapp@gmail.com` (consigliato; non quello personale).
- **G1** Nuovo progetto «Bucktrail».
- **G2** Google Auth Platform → Branding: nome app «Bucktrail», email di assistenza `bucktrailapp@gmail.com`, **nessun logo** (eviterebbe la verifica),
  home `https://bucktrailapp.com`, privacy `https://bucktrailapp.com/privacy`, termini (dopo S-89k), dominio autorizzato `bucktrailapp.com`, contatto sviluppatore.
- **G3** Audience: External → **Publish app** (in produzione; con soli scope base non serve verifica).
- **G4** Data Access: scope `openid`, `.../auth/userinfo.email`, `.../auth/userinfo.profile`. Nient'altro.
- **G5** Clients → Create client → **Web application** «Supabase»: Authorized redirect URIs
  `https://zblpzufsikxhuzdtcucg.supabase.co/auth/v1/callback` → riportare **Client ID web**; il **Client secret** si incolla solo in Supabase (G→S2).
- **G6** Create client → **iOS**: bundle ID `com.matteo.moneytracker.MoneyTracker` → riportare **Client ID iOS** (lo schema invertito lo ricava l'impresa).
- **G7** Create client → **Android**, uno per ogni firma (stesso package `com.bucktrail.android`):
  - **debug**: Terminale, cartella del cantiere:
    ```
    keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
    ```
  - **release (chiave di caricamento)**: stesso comando sul keystore di release (percorso e alias: li conosce Matteo/il capocantiere; se non esiste ancora, si crea al primo rilascio Play → questo client si aggiunge allora);
  - **Play App Signing**: Play Console → app → Test e rilascio → Integrità dell'app → Firma dell'app → «SHA-1 del certificato della chiave di firma». Solo quando l'app esiste su Play Console (account sviluppatore Play: stato **non verificato** nei file).
- ↩️ Riportare: Client ID web, Client ID iOS, «client Android debug fatto», SHA-1 usati.

### 14.3 S-89s · Supabase (dopo S-89q; la parte Apple dopo S-89r) — circa 15 minuti
📍 `https://supabase.com/dashboard` → progetto `zblpzufsikxhuzdtcucg`.
- **S1** Authentication → Sign In / Providers → **Google**: Enable; **Client IDs**: `<web>,<iOS>,<android-debug>` (**web per primo**, separati da virgola);
  **Client Secret**: quello del client web; **Skip nonce check: SPENTO**. Save.
- **S2** Providers → **Apple**: Enable; **Client IDs**: `com.bucktrail.signin,com.matteo.moneytracker.MoneyTracker` (**Services ID per primo**: guida Supabase,
  altrimenti il web è rifiutato); **Secret Key (for OAuth)**: JWT generato dallo script `03_CODICE/supabase/scripts/apple-client-secret.mjs`
  (S-89f; lo lancia il capocantiere sul Mac di Matteo col `.p8`, dura **6 mesi**: promemoria fisso, R8). Save.
- **S3** Authentication → URL Configuration → Redirect URLs: aggiungere `bucktrail://auth-callback`.
- **S4** Authentication → Sign In / Providers (impostazioni generali): **Allow manual linking: SPENTO** (L6); **Confirm email: ACCESO** (già così, verificare);
  «Allow new users to sign up»: acceso.
- **S5** Edge Functions → Secrets: `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID` = `com.matteo.moneytracker.MoneyTracker`, `APPLE_PRIVATE_KEY` = contenuto del `.p8`.
- **S6** Edge Functions → Deploy new function → editor del browser → nome `apple-revoke` → incollare `03_CODICE/supabase/functions/apple-revoke/index.ts`
  → «Verify JWT» acceso → Deploy. (Alternativa con CLI se già installata: `supabase functions deploy apple-revoke --project-ref zblpzufsikxhuzdtcucg`.)
- **S7** Authentication → Emails/SMTP: leggere l'indirizzo mittente e riportarlo (serve ad A6). In Brevo → Mittenti e domini: `bucktrailapp.com` **autenticato** (SPF/DKIM). ↩️ screenshot.

### 14.4 Cosa si può fare senza account Apple pagato
Tutto il codice, i test unitari e UI, Google su iOS e Android (prove reali), server finto. **Apple** (iOS nativo, Android web, revoca) si prova davvero
solo dopo S-89r: il pulsante Apple esiste ma in build di prova senza capability dà errore → in **DEBUG** senza entitlement si mostra comunque, con
messaggio chiaro; **la release non parte senza S-89r** (il pulsante Apple è obbligatorio per 4.8 se c'è Google).

---

## 15. Test e sicurezza

### 15.1 Automatici
**iOS** (`MoneyTrackerTests`, intera suite verde; UI con `.cantiere/strumenti/test-ui-ios.sh`):
- `NonceFactoryTests`: vettori `nonce-vectors.json`; 1 000 grezzi tutti diversi, 43 caratteri, alfabeto base64url; hash 64 hex minuscoli.
- `IdTokenNonceCheckTests`: claim `nonce` uguale/diversa/assente/token malformato (2 o 4 parti, base64 rotto) → nessuna chiamata a Supabase se non coincide.
- `LastLoginMethodStoreTests`: set/get, valore sconosciuto → nil, clear all'eliminazione, **non** cancellato al logout.
- `SocialAuthErrorMapperTests`: tutti i casi §11.1 (annullato → nil).
- `AppleCredentialStatePolicyTests`: solo `.revoked` → logout; `.notFound`/`.transferred`/errore → niente; senza `appleNativeUser` → nessun controllo.
- `AccountDeletionFlowTests` (con revoca finta): Apple ok → RPC; revoca fallita + «Elimina comunque» → RPC; «Annulla» → nessuna RPC; utente senza Apple → nessuna ri-autenticazione.
- `RelayHintPolicyTests` (§6.4): mostra solo con utente nuovo + 1 identità + relay; una volta sola.
- Test di isolamento (riuso dei test esistenti di `lastSyncedUser`): sessione «social» finta per utente B dopo A → store svuotato prima della sync.
- **UI** (`isUITesting`, backend finto): schermata con 3 pulsanti; «Continua con email» → LoginView di oggi; badge con `auth.lastMethod` preimpostato;
  AX-XL tedesco senza tagli; chiaro/scuro; screenshot in `.cantiere/tmp/s89/`.

**Android** (`assembleDebug lintDebug testDebugUnitTest`):
- `NonceTest`, `PkceTest` (vettore RFC 7636), stessi vettori condivisi.
- `HttpSupabaseApiTest`: corpo e URL di `grant_type=id_token` e `grant_type=pkce`; risposta → `Session`; errori 400/403/422/429.
- `AuthManagerTest`: `signInWithIdToken` → `set(session)`; PKCE: callback senza flusso → ignorato; verifier scaduto (> 10 min) → errore; uso singolo.
- `AuthCallbackParsingTest`: solo schema/host esatti, `code` obbligatorio, parametri extra ignorati, `error` gestito.
- `LastLoginMethodTest`, mappa errori.
- **Server finto** `03_CODICE/bucktrail-android/scripts/fake-supabase.py`: `grant_type=id_token` (token finti firmati «fake», verifica nonce hash vs grezzo),
  `/authorize` → redirect con codice, `grant_type=pkce` con verifica S256.
**Edge Function**: test Deno §8.2.

### 15.2 Piano di sicurezza (il collaudatore verifica ogni riga)

| # | Minaccia | Difesa | Prova |
|---|---|---|---|
| F1 | Replay di un id token rubato | nonce per tentativo, legato a un grezzo che esiste solo in memoria; token di breve durata; TLS | test nonce sbagliato → rifiuto (S-89t) |
| F2 | Token emesso per **un'altra app** | Supabase verifica `aud` ∈ Client IDs; lista con **solo** i nostri ID | revisione configurazione S1/S2 |
| F3 | **Pre-account takeover** (attaccante registra l'email della vittima senza confermarla) | «Confirm email» acceso; collegamento automatico solo con email verificata; rimozione identità non confermate | S-89t: account email non confermato + login Google della vittima → la password dell'attaccante **non** funziona più. **Se funziona: blocco del rilascio** e task all'architetto |
| F4 | Collegamento manuale malevolo (ANT-2026-7WJV60DR) | collegamento manuale **spento** | revisione S4 |
| F5 | **Login CSRF** su Android (link `bucktrail://auth-callback?code=<codice dell'attaccante>` → la vittima entra nell'account dell'attaccante e ci carica i suoi dati) | PKCE: il codice dell'attaccante non corrisponde al verifier della vittima; callback senza flusso in sospeso ignorato | test unitario + prova manuale con `adb shell am start -d "bucktrail://auth-callback?code=x"` |
| F6 | Intercettazione dello schema `bucktrail://` da un'altra app | PKCE (il codice da solo è inutile) | revisione |
| F7 | Sessione rubata dal dispositivo | invariata: Keychain / Keystore; nessun token Apple/Google salvato | revisione: grep di `identityToken`, `idToken`, `authorizationCode` → mai su disco né nei log |
| F8 | Revoca dell'Apple ID di un altro | Edge Function confronta `sub` del codice con l'identità dell'utente del JWT | test Deno «sub diverso» → 403, nessuna revoca |
| F9 | Abuso della Edge Function | JWT obbligatorio, solo POST, corpo piccolo, nessun service role, nessun log di segreti | test Deno |
| F10 | Fuga del `.p8` | solo nei Secrets Supabase e nel gestore di password; revoca e nuova chiave se esposto (guida Supabase) | revisione repository (`git grep -n "BEGIN PRIVATE KEY"` vuoto) |
| F11 | Mescolanza dati tra account | logica `lastSyncedUser` invariata; metodi nuovi passano solo da `set(session)` | test §10 |
| F12 | Enumerazione degli account | messaggi identici per «esiste/non esiste» (C5, C6) | revisione testi |
| F13 | Dipendenze nuove (GoogleSignIn, AppAuth, credentials) | versioni fissate, solo fonti ufficiali Google/AndroidX | revisione `Package.resolved` e Gradle |

### 15.3 Prove reali S-89t (Matteo + capocantiere, account di prova, mai l'account vero dei dati)
Google iOS e Android (C1, C5, C6, C9), Apple iOS (C2, C3, avviso §6.4), Apple Android (C8), F3, nonce sbagliato (build di debug con interruttore
che altera il grezzo), logout/cambio utente con dati, offline, eliminazione con revoca (in iPhone: Impostazioni → Accedi con Apple → Bucktrail sparisce),
eliminazione Android utente Apple (istruzioni mostrate), badge dopo logout e dopo reinstallazione. **Collaudo indipendente obbligatorio** (sicurezza e
autorizzazioni, AGENTS §6.7) + Commissione Suprema 10/10 prima della riunione su `main`.

---

## 16. Task (ramo `feature-login` da `main` **dopo** la riunione S-88)
Regole per tutti: un commit per task; iOS intera `MoneyTrackerTests` verde; Android `assembleDebug lintDebug testDebugUnitTest`; **nessun test esistente
modificato**; mai `preferredColorScheme`; iOS **non tocca `Sync/`**, `Models/`, `Persistence/`, `Domain/`; Android tocca in `sync/` solo
`AuthManager.kt`, `SupabaseApi.kt` (+ file nuovi). Zone autorizzate da Matteo per S-89: `Auth/` (iOS), autenticazione Android, `SettingsView` (sezione
account e eliminazione), `MoneyTrackerApp.swift` (solo la riga della radice e `onOpenURL`), entitlements, Info.plist, Gradle, manifest, sito.

| Task | Cosa | File principali | Fatto quando | A chi | Ore | Dopo |
|---|---|---|---|---|---|---|
| **S-89z** | Approvare il progetto e le decisioni D1–D6 (§18) | — | risposte in DECISIONI | **Matteo** `[?]` | 0,2 | — |
| **S-89c** | Scegliere i colori tra le varianti del mockup | APPROVAZIONI | ✅ in APPROVAZIONI | **Matteo** `[?]` | 0,2 | S-89m |
| **S-89q** | Google Cloud §14.2 | — | ID riportati | **Matteo** `[?]` | 0,4 | S-89z |
| **S-89r** | Apple Developer §14.1 | — | ID riportati, A6 verde | **Matteo** `[?]` | 0,4 | pagamento Apple (gate S-92) |
| **S-89s** | Supabase §14.3 | — | screenshot S1–S7 | **Matteo** `[?]` (S2/S5/S6 dopo S-89r) | 0,3 | S-89q, S-89f |
| S-89m | Mockup iOS+Android chiaro/scuro, 3 varianti colore §12.3, badge, errore, stato «in corso», AX-XL | `.cantiere/tmp/s89/mockup/` | Matteo sceglie (S-89c) | Antigravity | 2 | S-89z |
| S-89a | iOS logica pura: `NonceFactory`, controllo claim nonce, `LastLoginMethodStore`, mappa errori, politiche §11.3 e §6.4, vettori condivisi | `Auth/` file nuovi, `MoneyTrackerTests/` | test §15.1 verdi | Antigravity (riserva Copilot) | 3 | S-89z |
| S-89b | iOS Apple + Google: coordinatori, `SupabaseManager.signInWithApple/Google`, SPM GoogleSignIn, entitlements, Info.plist, `onOpenURL` | `Auth/AppleSignInCoordinator.swift`, `Auth/GoogleSignInCoordinator.swift`, `SupabaseManager.swift` | Google funziona su simulatore col progetto Google vero; Apple compila e mostra errore chiaro senza capability | Antigravity | 4 | S-89a, S-89q |
| S-89d | iOS schermata `AuthWelcomeView` + radice + badge + Privacy/Termini + testi C5/C6 | `Auth/AuthWelcomeView.swift`, `MoneyTrackerApp.swift` (1 riga), `LoginView`/`SignUpView` solo righe suggerimento | UI test §15.1, screenshot = mockup scelto | Antigravity | 4 | S-89b, S-89c |
| S-89e | iOS Impostazioni: «Accesso con: Apple/Google/Email» (+ «Email nascosta da Apple»), eliminazione con revoca §8.1, controllo credenziale §11.3, avviso §6.4 | `Auth/AccountDeletionFlow.swift`, `Views/SettingsView.swift` (sezione account) | test §15.1 | Antigravity | 4 | S-89d, S-89f |
| S-89f | Edge Function `apple-revoke` + test Deno + script `apple-client-secret.mjs` (genera il secret 6 mesi per S2, legge il `.p8` da percorso, stampa solo il JWT) + README di 10 righe | `03_CODICE/supabase/functions/apple-revoke/`, `03_CODICE/supabase/scripts/` | test Deno verdi; nessun segreto nel repo | Antigravity (poi collaudatore) | 3 | S-89z |
| S-89g | Android logica: nonce, PKCE, `signInWithIdToken`, `exchangePkce`, `AuthManager`, `AuthCallbackActivity`, Credential Manager, ripiego web, `clearCredentialState`; server finto esteso | `sync/AuthManager.kt`, `sync/SupabaseApi.kt`, `auth/*` nuovi, manifest, Gradle, `scripts/fake-supabase.py` | test §15.1 verdi; login Google su emulatore col progetto vero | Antigravity | 7 | S-89a (vettori), S-89q |
| S-89h | Android UI: `AuthWelcomeScreen`, badge, Impostazioni → Account «Accesso con», istruzioni revoca Apple dopo eliminazione, avviso §6.4; aggiornare `android-parita.md` | `ui/screens/*` | screenshot = iOS; parità scritta | Antigravity | 5 | S-89g, S-89c |
| S-89j | Testi 7 lingue (pulsanti, badge, errori §11.1, avvisi §6.4/§8, suggerimenti C5/C6) + test di presenza chiavi | `*.lproj`, `values-*/strings.xml` | test chiavi verdi; giro tedesco AX-XL | redattore (Sonnet) | 1,5 | S-89d, S-89h |
| S-89k | Privacy it/en §13.1 (con ancora eliminazione), pagina Termini it/en §13.2, FAQ (due account, recupero Apple), testi privacy label/Data safety §13.3 | `SOCIAL/landing/` | ✅ Matteo in APPROVAZIONI, poi pubblicazione | redattore + **Matteo** | 2 | S-89z |
| S-89x | Collaudo sicurezza (§15.2 riga per riga) + `stress-test` + Commissione Suprema 10/10 | — | tutti 10/10 | collaudatore (Sonnet) | 3 | S-89e, S-89h, S-89j |
| S-89t | Prove reali §15.3 | — | tutti i casi ok, F3 ok | **Matteo** + capocantiere | 1 | S-89x, S-89s, S-89r |
| S-89v2 | (dopo il lancio, facoltativo) collegamento manuale da Impostazioni quando la correzione Supabase è verificata; endpoint notifiche server-to-server Apple; revoca anche per token del Services ID | — | progetto a parte | architetto | — | lancio |
| **Totale** | | | | | **≈ 38,5 h imprese** + ~2,5 h Matteo | |

**Ordine e parallelismo**: S-89z → (S-89q, S-89m, S-89a, S-89f, S-89k in parallelo, worktree separati) → S-89c → (S-89b+S-89d+S-89e iOS) ∥ (S-89g+S-89h Android) →
S-89j → S-89x → S-89t (Apple solo dopo S-89r) → riunione su `main` con ok di Matteo. Su iOS Google non può uscire senza Apple (4.8): se S-89r
ritarda, o si aspetta (consigliato) o si unisce con l'interruttore `SocialLogin.isEnabledOnIOS = false` (iOS mostra la schermata di oggi, Android ha Google): D5.

---

## 17. Rischi
- **R1 Account Apple Developer non ancora pagato** → Apple non provabile; release iOS ferma (D5).
- **R2 Comportamento esatto di Supabase** su nonce, PKCE manuale, rimozione identità non confermate: preso dalla documentazione e dagli esempi, **non dal
  sorgente**; tutto coperto da S-89t, con F3 bloccante.
- **R3 Doppio account con email nascosta Apple** (C3) → avviso §6.4 + backup/import; collegamento manuale in v2.
- **R4 Dipendenze nuove** (GoogleSignIn + AppAuth/GTM su iOS; credentials/googleid su Android) → versioni fissate; peso app da misurare.
- **R5 Account Google con email non verificata** (C7): comportamento non verificato; caso raro.
- **R6 Niente notifiche server-to-server Apple in v1**: se l'utente revoca da Impostazioni iPhone, il server non lo sa (l'app sì, §11.3).
- **R7 Revoca Apple per chi ha usato solo Android** non automatica (istruzioni manuali).
- **R8 Secret Apple per OAuth (Android) scade ogni 6 mesi** → Android Apple smette di funzionare: promemoria nel calendario di Matteo + riga in
  `PER-MATTEO.md` con la data; script S-89f per rigenerarlo in 1 minuto.
- **R9 Bundle ID** `com.matteo.moneytracker.MoneyTracker`: se si vuole cambiarlo (es. `com.bucktrail…`) va fatto **prima** di S-89r/S-89q (D6), dopo diventa costoso.
- **R10 Play Console** non ancora verificata nei file: senza, niente SHA-1 di Play App Signing → il login Google della versione Play non funziona finché non si aggiunge il client.

---

## 18. Decisioni da approvare da Matteo (S-89z)

| # | Domanda | Opzioni | Consiglio |
|---|---|---|---|
| **D1** | Apple anche su Android? | **a) sì, via pagina web** (chi si iscrive con Apple su iPhone entra anche su Android; serve rinnovare un codice ogni 6 mesi) · b) no (più semplice, ma chi usa Apple con email nascosta non potrà mai usare Android) | **a** |
| **D2** | Pulsante «Collega Apple/Google» nelle Impostazioni? | a) no in v1, collegamento solo automatico per stessa email · b) sì subito (c'è stato un problema di sicurezza noto su questa funzione di Supabase, correzione da verificare) | **a** |
| **D3** | Quali dati chiediamo? | **a) solo email** (Apple senza nome; Google dà comunque il nome base) · b) anche il nome per salutare l'utente | **a** |
| **D4** | Link «Termini» in fondo | **a) pagina Termini nostra** sul sito (bozza del redattore, tu approvi; per clausole legali serve un professionista) · b) solo «Privacy» · c) su iPhone i termini standard Apple | **a**, con b come ripiego se non sei pronto |
| **D5** | Se l'account Apple Developer non è ancora pagato quando il codice è pronto | **a) aspettare** e uscire insieme su iOS e Android · b) uscire prima con Google solo su Android | **a** (niente due versioni diverse da spiegare) |
| **D6** | Identificativo dell'app iPhone `com.matteo.moneytracker.MoneyTracker` | a) tenerlo · b) cambiarlo ora in uno «Bucktrail» (dopo la pubblicazione non si può più) | decidi tu **prima** di S-89q/S-89r; nessun impatto per gli utenti oggi |
| **S-89c** | Colori della schermata | 3 varianti nel mockup (Apple solo bianco/nero, Google solo bianco/scuro/grigio per regole dei marchi) | dopo il mockup |
