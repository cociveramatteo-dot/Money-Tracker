# Progetto S-89 — Login con Apple e Google (iOS + Android)

> Architetto (Claude Code · Opus), 2026-12-01, lavoro notturno. **✅ Approvato da Matteo il 2026-12-01 17:10 (S-89z)** e aggiornato
> dall'architetto il 2026-12-01 17:15 (S-89p) con le sue scelte: **D1 b — niente Apple su Android** · **D6 b — nuovo identificativo
> `com.bucktrail.app`** (§19, task S-89i, da fare PRIMA di configurare Apple, Google e Supabase) · D2–D5 come consigliato.
> **Per chi esegue:** file autosufficiente. Leggi §1–§6 e la sezione del tuo task in §16. Non serve la chat.
> Fonti verificate il 2026-12-01: guide Supabase (Apple, Google, Identity Linking), Apple TN3194, note di rilascio GoogleSignIn-iOS, forum Apple 4.8. Dove scritto «non verificato» manca la fonte.

---

## 0. Indice
1. Obiettivo · 2. Stato attuale (codice) · 3. Vincoli e decisioni · 4. Flussi tecnici (nonce, token, Supabase) · 5. Schermata e badge ·
6. Collegamento account (linking) · 7. Email nascosta Apple · 8. Cancellazione account e revoca · 9. Protezione avanzata E2E senza password ·
10. Logout e cambio utente · 11. Offline ed errori · 12. Regole Apple/Google e grafica pulsanti · 13. Privacy · 14. Configurazione (Matteo) ·
15. Test e sicurezza · 16. Task · 17. Rischi · 18. Decisioni di Matteo (approvate) · 19. Cambio identificativo app (S-89i)

---

## 1. Obiettivo
All'apertura dell'app (iOS) o da Impostazioni → Account (Android) l'utente vede una schermata come il riferimento «halo»
(`/Users/matteo/Downloads/IMG_8197.jpg`): logo in alto, in basso tre pulsanti larghi a capsula
**«Continua con Apple» · «Continua con Google» · «Continua con email»**, un badge **«Ultimo usato»** sul metodo usato l'ultima volta,
in fondo i link **Privacy · Termini**. Apple e Google fanno entrare con un tocco; «Continua con email» apre **le schermate di oggi,
identiche** (accesso, registrazione, password dimenticata).
**Su Android i pulsanti sono due** (D1 b): «Continua con Google» · «Continua con email», più il link «Ti sei registrato con Apple su iPhone?» (§6.6).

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
| Identificativi app | bundle `com.matteo.moneytracker.MoneyTracker`, App Group `group.com.matteo.moneytracker.shared` → **diventano `com.bucktrail.app` e `group.com.bucktrail.app`** (S-89i, §19) | `applicationId = com.bucktrail.android` → **`com.bucktrail.app`** (S-89i); `namespace` resta `com.bucktrail.android`; minSdk 26, targetSdk 36 |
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
| L5 | **Android: niente Apple** (✅ D1 b, Matteo 2026-12-01). Nessun flusso web, nessun Services ID, nessun client secret Apple da rinnovare ogni 6 mesi. La conseguenza per chi usa l'email nascosta di Apple su iPhone è gestita in §6.6. | Scelta di Matteo: più semplice, meno superficie d'attacco (sparisce il callback `bucktrail://auth-callback`, minacce F5/F6), niente manutenzione semestrale. Google Play non chiede Apple. | OAuth web PKCE su Android (proposta originale: secret Apple ogni 6 mesi, Custom Tab, callback esposto). |
| L13 | **Niente ripiego web per Google su Android**: senza Google Play Services (o senza account Google) il pulsante Google mostra «Accesso con Google non disponibile su questo telefono. Usa "Continua con email".» | Il ripiego web viveva sullo stesso codice PKCE di L5: tenerlo solo per pochi telefoni (Huawei recenti, ROM senza Google) costerebbe tutto il codice e la sicurezza di L5. | Tenere PKCE solo per Google (≈ 2 h + F5/F6 per pochi utenti). |
| L14 | **Identificativo unico `com.bucktrail.app`** (✅ D6 b): bundle iOS, `applicationId` Android, App Group `group.com.bucktrail.app`. **Il `namespace` Android (pacchetto del codice) resta `com.bucktrail.android`.** Dettagli §19. | Il namespace non è visibile a nessuno (né utenti né Google/Play): da AGP 7 è indipendente dall'`applicationId`. Cambiarlo toccherebbe **249 file / 1 928 occorrenze** (contati il 2026-12-01), con conflitti certi sui rami S-92/S-83, zero benefici. | Cambiare anche il namespace (diff enorme, rischio regressioni). Tenere `com.bucktrail.android` su Android (Matteo ha scelto un nome unico). |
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
   (niente account Google o niente Play Services) → messaggio `auth_google_unavailable` «Accesso con Google non disponibile su questo telefono.
   Usa "Continua con email".» (L13); rete → messaggio offline.

### 4.5 Android — Apple: **eliminato** (D1 b, 2026-12-01)
Nessun flusso web, nessun PKCE, nessuna `AuthCallbackActivity`, nessuno schema `bucktrail://auth-callback`, nessuna dipendenza `androidx.browser`.
Gli schemi `bucktrail://home|add|balance` di oggi restano come sono. Cosa vede l'utente Apple su Android: §6.6.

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
  login a tutto schermo con «Chiudi»; **due pulsanti** (Google, email: D1 b); «Continua con email» → le schermate di oggi; sotto i pulsanti
  il link piccolo «Ti sei registrato con Apple su iPhone?» che apre il foglio §6.6.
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
| C8 | Stessa persona, Apple su iPhone con **email vera condivisa**, poi Android | Niente Apple su Android (D1 b). «Continua con Google» con la stessa email → collegamento automatico → stesso utente; oppure «Continua con email» → «Password dimenticata?» → stesso utente (§6.5) | S-89t |
| C10 | Stessa persona, Apple su iPhone con **email nascosta**, poi Android | Non può entrare con Google (email diversa) → percorso §6.6: su iPhone «Usa Bucktrail anche su Android» → imposta una password → su Android «Continua con email» con l'indirizzo `…@privaterelay.appleid.com` → **stesso utente** | S-89t (dipende dall'inoltro email A6 e da §6.5) |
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

### 6.6 Utente Apple che vuole usare Android (conseguenza di D1 b)
**Il limite, detto chiaro:** su Android non c'è «Continua con Apple». Chi si è registrato su iPhone con Apple **e** «Nascondi la mia email» ha come
email un indirizzo `…@privaterelay.appleid.com`, diverso dalla sua email Google: **su Android non entra né con Apple né con Google**. Può entrare
solo con email e password, dopo averne impostata una. Chi invece ha condiviso l'email vera entra con Google (stessa email) o con «Password dimenticata?» (C8).

**Cosa vede l'utente Android** — link «Ti sei registrato con Apple su iPhone?» sotto i pulsanti → foglio (chiavi `auth_apple_android_*`, 7 lingue):
> **Accesso con Apple non disponibile su Android**
> Il tuo account Bucktrail funziona anche qui, con email e password.
> • Se con Apple hai condiviso la tua email: tocca «Continua con Google» con la stessa email, oppure «Continua con email» → «Password dimenticata?».
> • Se hai scelto «Nascondi la mia email»: sull'iPhone apri Bucktrail → Impostazioni → Account → «Usa Bucktrail anche su Android» e imposta
>   una password. Poi qui tocca «Continua con email» e accedi con l'indirizzo che vedi sull'iPhone (finisce con @privaterelay.appleid.com).
> [Ho capito]

**Cosa c'è su iPhone** (S-89e) — in Impostazioni → Account, **solo** se le identità dell'utente sono soltanto `apple` (nessuna `email`): riga
«Usa Bucktrail anche su Android» → foglio con: l'email di accesso (con «Copia»), una riga di spiegazione e il pulsante **«Imposta una password»**, che
chiama la `resetPassword(email:)` di oggi su quell'indirizzo → «Ti abbiamo mandato un'email: apri il link e scegli la password.» Nessun codice
nuovo lato server, nessun dato nuovo. Funziona solo se l'inoltro email Apple è attivo (A6 verde, §7): **A6 diventa bloccante** per la release.

**Se l'utente ha già creato un account nuovo su Android** (con Google o email) prima di leggere il foglio: ha due account; vale §6.4 (backup → import),
più una riga nelle FAQ (S-89k).

**Messaggi C5/C6 su Android**: il suggerimento dice «usa "Continua con Google"» (non nomina Apple); su iOS resta «usa Apple o Google».

---

## 7. Email nascosta Apple (Private Email Relay)
- L'indirizzo `…@privaterelay.appleid.com` è l'email dell'utente in Supabase; è unico per noi; l'app lo mostra in Impostazioni → Account come oggi
  mostra l'email, con sotto «Email nascosta da Apple».
- **Inoltro**: Apple consegna all'utente solo le email inviate da **domini/indirizzi registrati** nel portale («Sign in with Apple for Email
  Communication», guida Supabase: *«enables Apple to send relay emails through your domain»*) e che passano SPF (e DKIM). Quindi:
  1) registrare il dominio `bucktrailapp.com` e **l'indirizzo mittente esatto** che Supabase usa via Brevo (leggerlo in Supabase → Auth → SMTP);
  2) verificare in Brevo che il dominio sia **autenticato** (SPF/DKIM su Cloudflare). Stato attuale **non verificato** nei file. Istruzioni in §14.1 passo A6 e §14.3.
- Quali email arrivano a un utente Apple: solo «Password dimenticata?» (§6.5) ed eventuale cambio email. Nessun marketing (la lista d'attesa è un'altra cosa).
- **Recupero**: chi entra con Apple recupera l'accesso **rientrando con Apple** su qualunque dispositivo Apple; su Android solo con email+password (§6.6).
  Se perde l'Apple Account e non ha impostato una password, non c'è recupero (come per qualunque servizio che usa solo Apple): scritto nelle FAQ.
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

### 8.3 Android, account con identità Apple (entrato con email+password, §6.6)
Su Android non si può ottenere un codice Apple, quindi l'app non revoca. Se `identities` contiene `apple`, dopo l'eliminazione mostra le istruzioni di
revoca manuale (link `https://support.apple.com/102571`, testo come §8.1 punto 3). Conforme a TN3194; la regola 5.1.1(v) riguarda l'app iOS.
Con D1 b non esistono token Apple del Services ID (sparisce la vecchia nota R7).

### 8.4 Google
Google non chiede la revoca alla cancellazione. La sessione Google SDK non viene tenuta (L12); dopo l'eliminazione: iOS niente, Android
`CredentialManager.clearCredentialState()`. La privacy dice dove togliere l'accesso (`myaccount.google.com/permissions`, §13).

### 8.5 Cosa si cancella
- **Server**: `auth.users` dell'utente → cascata (identità, sessioni, refresh token Supabase, `mt_*`, `mt_e2e`, `mt_vault`, spese divise) — già verificato da Matteo (DECISIONI 2026-11-26).
- **Apple**: autorizzazione revocata (§8.1) o istruzioni manuali.
- **Locale**: come oggi (`clearLocalData`, chiave E2E dal Keychain/Keystore) + `auth.lastMethod`, `auth.appleNativeUser`.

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
- Android senza account (uso locale) che accede per la prima volta con Google: stesso comportamento di oggi col primo accesso email (dati locali
  caricati se il cloud è vuoto; regole di S-50/S-52 invariate).
- **Test obbligatori** (§15.1): utente A (email) con dati → logout → Google con utente B → nessun dato di A visibile né caricato su B; e viceversa con Apple.

---

## 11. Offline e casi d'errore

### 11.1 Tabella messaggi (chiavi nuove, 7 lingue in S-89j)

| Caso | iOS (origine) | Android (origine) | Comportamento |
|---|---|---|---|
| Annullato dall'utente | `ASAuthorizationError.canceled` (1001); `GIDSignInError.canceled` | `GetCredentialCancellationException` | **nessun messaggio**, pulsanti riattivati |
| Nessun Apple Account / simulatore | `ASAuthorizationError.unknown` (1000) o `.notHandled` | — | «Accedi al tuo Apple Account nelle Impostazioni del telefono e riprova.» |
| Offline | `URLError.notConnectedToInternet` ecc.; Google SDK errore rete | `ApiException(Network)`; eccezioni di rete del Credential Manager | «Serve una connessione a internet per accedere.» (`auth_offline`, se esiste già si riusa) |
| Nonce non corrispondente / token scaduto / `invalid id token` | errore Supabase 400 | idem | «Accesso non riuscito. Riprova.» + nuovo nonce al tentativo successivo |
| Account disattivato (bannato) | errore Supabase con codice `user_banned` (verificare il codice esatto nella risposta) | idem | «Questo account è disattivato. Scrivi a ciao@bucktrailapp.com.» |
| Troppi tentativi | 429 / `over_request_rate_limit` | `ErrorKind.RateLimit` | messaggio rate limit di oggi |
| Provider spento in Supabase | `provider is not enabled` / `Unsupported provider` | idem | «Questo metodo di accesso non è disponibile al momento.» |
| Niente account Google / niente Play Services | — | `NoCredentialException`, `GetCredentialProviderConfigurationException` | «Accesso con Google non disponibile su questo telefono. Usa "Continua con email".» (L13) |
| Email account social → login con password | «Invalid login credentials» | idem | messaggio di oggi + suggerimento C6 (su Android senza Apple, §6.6) |

### 11.2 Sessione
Invariata: sessione salvata (Keychain/Keystore), rinnovo automatico; rinnovo **rifiutato** → uscita **senza** cancellare i dati locali (come oggi);
errori di rete → sessione tenuta. Il metodo di accesso non cambia niente qui (i refresh token sono Supabase).

### 11.3 Revoca Apple dall'esterno (iOS)
- All'avvio e al ritorno in primo piano, **solo se** `auth.appleNativeUser` esiste: `ASAuthorizationAppleIDProvider().getCredentialState(forUserID:)`.
  **Solo `.revoked`** → `signOutAndClear` (come un logout). `.notFound`/`.transferred`/errore → **nulla** (falsi allarmi possibili, es. Apple
  Account cambiato sul telefono: uscire sarebbe peggio del rischio).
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

> **Prima di tutto §14: S-89i (cambio identificativo, §19) deve essere unito su `main`.** Tutti gli ID qui sotto sono già quelli nuovi.

### 14.1 S-89r · Apple Developer (solo dopo l'iscrizione a pagamento, gate S-92) — circa 15 minuti
📍 Browser, `https://developer.apple.com/account` → Certificates, Identifiers & Profiles.
- **A1 App ID**: Identifiers → l'App ID `com.bucktrail.app` (di solito lo crea già Xcode alla prima installazione su iPhone con firma automatica, S-89i2;
  se non c'è: «+» → App IDs → App → Bundle ID esplicito `com.bucktrail.app`) → spunta **App Groups** (gruppo `group.com.bucktrail.app`) e
  **Sign In with Apple** → «Edit» → «Enable as a primary App ID» → Save. Il vecchio App ID `com.matteo.moneytracker.MoneyTracker` non si usa più (non cancellarlo: innocuo).
- **A2 Team ID**: in alto a destra (10 caratteri) → riportarlo.
- ~~A3 Services ID~~: **non serve** (D1 b, niente Apple su Android).
- **A4 Chiave**: Keys → «+» → nome «Bucktrail Sign in with Apple» → spunta Sign in with Apple → Configure → Primary App ID A1 → Register →
  **Download** del file `AuthKey_XXXXXXXXXX.p8` (una volta sola) → riportare il **Key ID** (10 caratteri).
- **A5 Xcode**: lo fa l'impresa (capability nel progetto); Matteo deve solo avere l'account aggiunto in Xcode → Settings → Accounts.
- **A6 Email nascoste**: Services → «Sign in with Apple for Email Communication» → Configure → aggiungere il dominio `bucktrailapp.com` e l'indirizzo
  mittente che Supabase usa (lo legge il capocantiere in Supabase → Authentication → Emails/SMTP e lo scrive qui) → Apple controlla SPF:
  deve risultare verificato (spunta verde). ↩️ Screenshot dell'esito. **Bloccante per la release** (senza inoltro il percorso §6.6 non funziona).
- ↩️ Riportare: Team ID, Key ID, «A6 verde/rosso».

### 14.2 S-89q · Google Cloud (gratis, si può fare subito) — circa 25 minuti
📍 `https://console.cloud.google.com` con l'account `bucktrailapp@gmail.com` (consigliato; non quello personale).
- **G1** Nuovo progetto «Bucktrail».
- **G2** Google Auth Platform → Branding: nome app «Bucktrail», email di assistenza `bucktrailapp@gmail.com`, **nessun logo** (eviterebbe la verifica),
  home `https://bucktrailapp.com`, privacy `https://bucktrailapp.com/privacy`, termini (dopo S-89k), dominio autorizzato `bucktrailapp.com`, contatto sviluppatore.
- **G3** Audience: External → **Publish app** (in produzione; con soli scope base non serve verifica).
- **G4** Data Access: scope `openid`, `.../auth/userinfo.email`, `.../auth/userinfo.profile`. Nient'altro.
- **G5** Clients → Create client → **Web application** «Supabase»: Authorized redirect URIs
  `https://zblpzufsikxhuzdtcucg.supabase.co/auth/v1/callback` → riportare **Client ID web**; il **Client secret** si incolla solo in Supabase (G→S2).
- **G6** Create client → **iOS**: bundle ID `com.bucktrail.app` → riportare **Client ID iOS** (lo schema invertito lo ricava l'impresa).
- **G7** Create client → **Android**, uno per ogni firma (package `com.bucktrail.app`):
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
- **S2** Providers → **Apple**: Enable; **Client IDs**: `com.bucktrail.app` (solo il bundle iOS: niente Services ID, D1 b); **Secret Key (for OAuth)**:
  **vuoto** — serve solo al flusso web, che non usiamo (guida Supabase: per il solo accesso nativo basta il bundle ID). Se il pannello non salva
  senza, **fermarsi e dirlo al capocantiere** (si genera una volta un JWT con il codice di S-89f; nessun rinnovo da pianificare perché il flusso web non c'è). Save.
- ~~S3 Redirect URLs~~: **niente da aggiungere** (nessuno schema di ritorno: D1 b, L13). Il cambio identificativo non tocca i Redirect URLs: oggi l'app non ne usa
  (verificato: nessun `redirectTo` in `Auth/`, nessuno in `sync/SupabaseApi.kt`); le email di conferma/reset continuano a puntare al Site URL web.
- **S4** Authentication → Sign In / Providers (impostazioni generali): **Allow manual linking: SPENTO** (L6); **Confirm email: ACCESO** (già così, verificare);
  «Allow new users to sign up»: acceso.
- **S5** Edge Functions → Secrets: `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID` = `com.bucktrail.app`, `APPLE_PRIVATE_KEY` = contenuto del `.p8`.
- **S6** Edge Functions → Deploy new function → editor del browser → nome `apple-revoke` → incollare `03_CODICE/supabase/functions/apple-revoke/index.ts`
  → «Verify JWT» acceso → Deploy. (Alternativa con CLI se già installata: `supabase functions deploy apple-revoke --project-ref zblpzufsikxhuzdtcucg`.)
- **S7** Authentication → Emails/SMTP: leggere l'indirizzo mittente e riportarlo (serve ad A6). In Brevo → Mittenti e domini: `bucktrailapp.com` **autenticato** (SPF/DKIM). ↩️ screenshot.

### 14.4 Cosa si può fare senza account Apple pagato
Tutto il codice, i test unitari e UI, Google su iOS e Android (prove reali), server finto. **Apple** (iOS nativo e revoca) si prova davvero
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
- `NonceTest` con gli stessi vettori condivisi.
- `HttpSupabaseApiTest`: corpo e URL di `grant_type=id_token`; risposta → `Session`; errori 400/403/422/429.
- `AuthManagerTest`: `signInWithIdToken` → `set(session)`; Google non disponibile → messaggio L13, nessuna chiamata.
- `LastLoginMethodTest`, mappa errori (compreso `auth_google_unavailable`); suggerimento C5/C6 su Android senza la parola «Apple».
- Manifest: **nessun** intent-filter `auth-callback` (test o lint personalizzato che lo verifica).
- **Server finto** `03_CODICE/bucktrail-android/scripts/fake-supabase.py`: `grant_type=id_token` (token finti firmati «fake», verifica nonce hash vs grezzo).
**Edge Function**: test Deno §8.2.

### 15.2 Piano di sicurezza (il collaudatore verifica ogni riga)

| # | Minaccia | Difesa | Prova |
|---|---|---|---|
| F1 | Replay di un id token rubato | nonce per tentativo, legato a un grezzo che esiste solo in memoria; token di breve durata; TLS | test nonce sbagliato → rifiuto (S-89t) |
| F2 | Token emesso per **un'altra app** | Supabase verifica `aud` ∈ Client IDs; lista con **solo** i nostri ID | revisione configurazione S1/S2 |
| F3 | **Pre-account takeover** (attaccante registra l'email della vittima senza confermarla) | «Confirm email» acceso; collegamento automatico solo con email verificata; rimozione identità non confermate | S-89t: account email non confermato + login Google della vittima → la password dell'attaccante **non** funziona più. **Se funziona: blocco del rilascio** e task all'architetto |
| F4 | Collegamento manuale malevolo (ANT-2026-7WJV60DR) | collegamento manuale **spento** | revisione S4 |
| F5 | ~~Login CSRF via callback~~ | **non applicabile**: nessun callback di login (D1 b, L13) | revisione: nessun `auth-callback` nel manifest |
| F6 | Intercettazione dello schema `bucktrail://` | lo schema non trasporta mai codici o token di login (solo `home`/`add`/`balance` di oggi) | revisione |
| F7 | Sessione rubata dal dispositivo | invariata: Keychain / Keystore; nessun token Apple/Google salvato | revisione: grep di `identityToken`, `idToken`, `authorizationCode` → mai su disco né nei log |
| F8 | Revoca dell'Apple ID di un altro | Edge Function confronta `sub` del codice con l'identità dell'utente del JWT | test Deno «sub diverso» → 403, nessuna revoca |
| F9 | Abuso della Edge Function | JWT obbligatorio, solo POST, corpo piccolo, nessun service role, nessun log di segreti | test Deno |
| F10 | Fuga del `.p8` | solo nei Secrets Supabase e nel gestore di password; revoca e nuova chiave se esposto (guida Supabase) | revisione repository (`git grep -n "BEGIN PRIVATE KEY"` vuoto) |
| F11 | Mescolanza dati tra account | logica `lastSyncedUser` invariata; metodi nuovi passano solo da `set(session)` | test §10 |
| F14 | Due app installate insieme (vecchio e nuovo identificativo, §19) che scrivono lo stesso archivio | App Group **nuovo** `group.com.bucktrail.app`: le due app non condividono archivio né Keychain | revisione S-89i: nessuna traccia di `group.com.matteo` |
| F12 | Enumerazione degli account | messaggi identici per «esiste/non esiste» (C5, C6) | revisione testi |
| F13 | Dipendenze nuove (GoogleSignIn con AppAuth/GTM su iOS, credentials/googleid su Android) | versioni fissate, solo fonti ufficiali Google/AndroidX | revisione `Package.resolved` e Gradle |

### 15.3 Prove reali S-89t (Matteo + capocantiere, account di prova, mai l'account vero dei dati)
Google iOS e Android (C1, C5, C6, C9), Apple iOS (C2, C3, avviso §6.4), utente Apple su Android (C8, C10 con «Imposta una password» e foglio §6.6), F3, nonce sbagliato (build di debug con interruttore
che altera il grezzo), logout/cambio utente con dati, offline, eliminazione con revoca (in iPhone: Impostazioni → Accedi con Apple → Bucktrail sparisce),
eliminazione da Android di un account con identità Apple (istruzioni mostrate), badge dopo logout e dopo reinstallazione. **Collaudo indipendente obbligatorio** (sicurezza e
autorizzazioni, AGENTS §6.7) + Commissione Suprema 10/10 prima della riunione su `main`.

---

## 16. Task (ramo `feature-login` da `main` **dopo** la riunione S-88)
Regole per tutti: un commit per task; iOS intera `MoneyTrackerTests` verde; Android `assembleDebug lintDebug testDebugUnitTest`; **nessun test esistente
modificato**; mai `preferredColorScheme`; iOS **non tocca `Sync/`**, `Models/`, `Persistence/`, `Domain/`; Android tocca in `sync/` solo
`AuthManager.kt`, `SupabaseApi.kt` (+ file nuovi). Zone autorizzate da Matteo per S-89: `Auth/` (iOS), autenticazione Android, `SettingsView` (sezione
account e eliminazione), `MoneyTrackerApp.swift` (solo la riga della radice e `onOpenURL`), entitlements, Info.plist, Gradle, manifest, sito.

| Task | Cosa | File principali | Fatto quando | A chi | Ore | Dopo |
|---|---|---|---|---|---|---|
| ~~S-89z~~ | ✅ Fatto 2026-12-01 17:10: progetto e D1–D6 approvati (§18) | — | risposte in DECISIONI | Matteo | 0,2 | — |
| **S-89i** | **Cambio identificativo** `com.bucktrail.app` su iOS e Android (§19.3): bundle app e test, entitlements + App Group, `SharedStore.appGroupId`, `applicationId`, `shortcuts.xml`, script e regole | §19.3 (elenco completo righe) | verifiche §19.4 tutte verdi | **Copilot** (riserva Antigravity) | 1,5 | riunione S-88; **prima** di S-89q/r/s e di ogni altro task S-89 |
| **S-89i2** | Trasloco dati sui telefoni di Matteo (§19.5) | — | conteggi uguali tra app vecchia e nuova; backup salvato | **Matteo** `[?]` + capocantiere | 0,5 | S-89i su `main` |
| **S-89c** | Scegliere i colori tra le varianti del mockup | APPROVAZIONI | ✅ in APPROVAZIONI | **Matteo** `[?]` | 0,2 | S-89m |
| **S-89q** | Google Cloud §14.2 (con `com.bucktrail.app`) | — | ID riportati | **Matteo** `[?]` | 0,4 | S-89i su `main` |
| **S-89r** | Apple Developer §14.1 (senza Services ID) | — | ID riportati, A6 verde | **Matteo** `[?]` | 0,3 | S-89i, pagamento Apple (gate S-92) |
| **S-89s** | Supabase §14.3 (senza Redirect URL né secret Apple) | — | screenshot S1, S2, S4–S7 | **Matteo** `[?]` (S2/S5/S6 dopo S-89r) | 0,2 | S-89q, S-89f |
| S-89m | Mockup iOS+Android chiaro/scuro, 3 varianti colore §12.3, badge, errore, stato «in corso», AX-XL | `.cantiere/tmp/s89/mockup/` | Matteo sceglie (S-89c) | Antigravity | 2 | S-89z |
| S-89a | iOS logica pura: `NonceFactory`, controllo claim nonce, `LastLoginMethodStore`, mappa errori, politiche §11.3 e §6.4, vettori condivisi | `Auth/` file nuovi, `MoneyTrackerTests/` | test §15.1 verdi | Antigravity (riserva Copilot) | 3 | S-89z |
| S-89b | iOS Apple + Google: coordinatori, `SupabaseManager.signInWithApple/Google`, SPM GoogleSignIn, entitlements, Info.plist, `onOpenURL` | `Auth/AppleSignInCoordinator.swift`, `Auth/GoogleSignInCoordinator.swift`, `SupabaseManager.swift` | Google funziona su simulatore col progetto Google vero; Apple compila e mostra errore chiaro senza capability | Antigravity | 4 | S-89a, S-89q |
| S-89d | iOS schermata `AuthWelcomeView` + radice + badge + Privacy/Termini + testi C5/C6 | `Auth/AuthWelcomeView.swift`, `MoneyTrackerApp.swift` (1 riga), `LoginView`/`SignUpView` solo righe suggerimento | UI test §15.1, screenshot = mockup scelto | Antigravity | 4 | S-89b, S-89c |
| S-89e | iOS Impostazioni: «Accesso con: Apple/Google/Email» (+ «Email nascosta da Apple»), riga «Usa Bucktrail anche su Android» con «Imposta una password» §6.6, eliminazione con revoca §8.1, controllo credenziale §11.3, avviso §6.4 | `Auth/AccountDeletionFlow.swift`, `Views/SettingsView.swift` (sezione account) | test §15.1 (+ riga §6.6 visibile solo con sole identità `apple`) | Antigravity | 5 | S-89d, S-89f |
| S-89f | Edge Function `apple-revoke` + test Deno + README di 10 righe (niente script del secret semestrale: D1 b) | `03_CODICE/supabase/functions/apple-revoke/` | test Deno verdi; nessun segreto nel repo | Antigravity (poi collaudatore) | 2,5 | S-89i |
| S-89g | Android logica: nonce, `signInWithIdToken`, `AuthManager`, Credential Manager, messaggio «Google non disponibile» (L13), `clearCredentialState`; server finto esteso (solo `id_token`). **Niente PKCE, niente `AuthCallbackActivity`, niente Custom Tab** (D1 b) | `sync/AuthManager.kt`, `sync/SupabaseApi.kt`, `auth/*` nuovi, Gradle, `scripts/fake-supabase.py` | test §15.1 verdi; login Google su emulatore col progetto vero | Antigravity | 5 | S-89a (vettori), S-89q |
| S-89h | Android UI: `AuthWelcomeScreen` a **due pulsanti** + link e foglio «Ti sei registrato con Apple su iPhone?» §6.6, badge, Impostazioni → Account «Accesso con», istruzioni revoca Apple dopo eliminazione (§8.3), avviso §6.4; aggiornare `android-parita.md` (differenza voluta: niente Apple) | `ui/screens/*` | screenshot = iOS salvo il pulsante Apple; parità scritta | Antigravity | 5 | S-89g, S-89c |
| S-89j | Testi 7 lingue (pulsanti, badge, errori §11.1, avvisi §6.4/§8, suggerimenti C5/C6 con variante Android, foglio e riga §6.6) + test di presenza chiavi | `*.lproj`, `values-*/strings.xml` | test chiavi verdi; giro tedesco AX-XL | redattore (Sonnet) | 2 | S-89d, S-89h |
| S-89k | Privacy it/en §13.1 (con ancora eliminazione), pagina Termini it/en §13.2, FAQ (due account, recupero Apple, **«Mi sono registrato con Apple: come entro su Android?»** §6.6), testi privacy label/Data safety §13.3 | `SOCIAL/landing/` | ✅ Matteo in APPROVAZIONI, poi pubblicazione | redattore + **Matteo** | 2 | S-89z |
| S-89x | Collaudo sicurezza (§15.2 riga per riga) + `stress-test` + Commissione Suprema 10/10 | — | tutti 10/10 | collaudatore (Sonnet) | 2,5 | S-89e, S-89h, S-89j |
| S-89t | Prove reali §15.3 | — | tutti i casi ok, F3 ok | **Matteo** + capocantiere | 1 | S-89x, S-89s, S-89r, S-89i2 |
| S-89v2 | (dopo il lancio, facoltativo) collegamento manuale da Impostazioni quando la correzione Supabase è verificata; endpoint notifiche server-to-server Apple; (se mai servisse) Apple su Android | — | progetto a parte | architetto | — | lancio |
| **Totale** | | | | | **≈ 38,5 h imprese** (−3 h per D1 b, +1,5 h S-89i, +1,5 h §6.6) + **~3 h Matteo** | |

**Ordine e parallelismo**: riunione S-88 → **S-89i** (solo, su un ramo suo, unito su `main` prima di tutto il resto: tocca `project.pbxproj`, che
ogni ramo tocca) → S-89i2 (quando Matteo può) ∥ (S-89q, S-89m, S-89a, S-89f, S-89k in parallelo, worktree separati da `main` **con** S-89i) → S-89c → (S-89b+S-89d+S-89e iOS) ∥ (S-89g+S-89h Android) →
S-89j → S-89x → S-89t (Apple solo dopo S-89r) → riunione su `main` con ok di Matteo. Su iOS Google non può uscire senza Apple (4.8): se S-89r
ritarda, o si aspetta (consigliato) o si unisce con l'interruttore `SocialLogin.isEnabledOnIOS = false` (iOS mostra la schermata di oggi, Android ha Google): D5.

---

## 17. Rischi
- **R1 Account Apple Developer non ancora pagato** → Apple non provabile; release iOS ferma (D5).
- **R2 Comportamento esatto di Supabase** su nonce, rimozione identità non confermate, password aggiunta a un utente solo-Apple (§6.6): preso dalla documentazione e dagli esempi, **non dal
  sorgente**; tutto coperto da S-89t, con F3 bloccante.
- **R3 Doppio account con email nascosta Apple** (C3) → avviso §6.4 + backup/import; collegamento manuale in v2.
- **R4 Dipendenze nuove** (GoogleSignIn + AppAuth/GTM su iOS; credentials/googleid su Android) → versioni fissate; peso app da misurare.
- **R5 Account Google con email non verificata** (C7): comportamento non verificato; caso raro.
- **R6 Niente notifiche server-to-server Apple in v1**: se l'utente revoca da Impostazioni iPhone, il server non lo sa (l'app sì, §11.3).
- **R7 Utente Apple con email nascosta su Android (D1 b)**: non entra finché non imposta una password dall'iPhone (§6.6); se l'inoltro email Apple (A6)
  non è verde, **non può farlo affatto** → A6 bloccante per la release. Chi crea per errore un secondo account su Android: backup → import (§6.4).
  Revoca Apple alla cancellazione fatta da Android: solo istruzioni manuali (§8.3).
- ~~R8 Secret Apple semestrale~~: **sparito** con D1 b.
- **R9 Cambio identificativo (S-89i, §19)**: (a) `com.bucktrail.app` potrebbe essere **già preso** da un'altra squadra sul portale Apple o su Play
  (gli identificativi sono unici al mondo e non si possono verificare prima): se Xcode o Play Console lo rifiutano → l'impresa/Matteo si fermano, `[?]`
  Matteo sceglie il ripiego (proposta: `com.bucktrailapp.app`, che è il suo dominio rovesciato); (b) **dati sui telefoni di Matteo**: la nuova app parte
  vuota → procedura §19.5 obbligatoria prima di cancellare la vecchia; (c) conflitti con rami aperti che toccano `project.pbxproj` → S-89i si fa da
  solo e si unisce subito.
- **R11 Dipendenze con S-92 e S-83**: l'app in App Store Connect (S-92q1) e su Play Console (S-92q2) va creata **con il nuovo identificativo** → dopo S-89i;
  su Android il permesso «Accesso alle notifiche» (S-83) è legato al pacchetto: dopo il cambio va ridato.
- **R10 Play Console** non ancora verificata nei file: senza, niente SHA-1 di Play App Signing → il login Google della versione Play non funziona finché non si aggiunge il client.

---

## 18. Decisioni di Matteo — ✅ approvate il 2026-12-01 17:10 (S-89z)

| # | Domanda | Opzioni | Consiglio | ✅ Scelta di Matteo |
|---|---|---|---|---|
| **D1** | Apple anche su Android? | a) sì, via pagina web (secret da rinnovare ogni 6 mesi) · b) no | a | **b — niente Apple su Android** → L5, L13, §4.5, §6.6, R7 |
| **D2** | Pulsante «Collega Apple/Google» nelle Impostazioni? | a) no in v1, collegamento solo automatico per stessa email · b) sì subito | a | **a** |
| **D3** | Quali dati chiediamo? | a) solo email · b) anche il nome | a | **a** |
| **D4** | Link «Termini» in fondo | a) pagina Termini nostra · b) solo «Privacy» · c) su iPhone i termini standard Apple | a (b ripiego) | **a** |
| **D5** | Account Apple Developer non pagato a codice pronto | a) aspettare e uscire insieme iOS + Android · b) prima Google solo su Android | a | **a** |
| **D6** | Identificativo app `com.matteo.moneytracker.MoneyTracker` | a) tenerlo · b) cambiarlo in uno «Bucktrail» | decidi tu | **b — `com.bucktrail.app`** (nome scelto da Matteo) → L14, §19, S-89i |
| **S-89c** | Colori della schermata | 3 varianti nel mockup | dopo il mockup | `[?]` dopo S-89m |

---

## 19. Cambio identificativo app → `com.bucktrail.app` (D6 b · task S-89i e S-89i2)

### 19.1 Nomi nuovi
| Cosa | Oggi | Dopo |
|---|---|---|
| Bundle app iOS (Debug e Release) | `com.matteo.moneytracker.MoneyTracker` | **`com.bucktrail.app`** |
| Bundle test unitari / test UI | `com.matteo.moneytracker.MoneyTrackerTests` / `…UITests` | `com.bucktrail.app.tests` / `com.bucktrail.app.uitests` |
| App Group (entitlements + codice) | `group.com.matteo.moneytracker.shared` | **`group.com.bucktrail.app`** — **nuovo, non riusato**: tenendo quello vecchio, app vecchia e nuova installate insieme aprirebbero lo **stesso archivio** con utenti di sincronizzazione diversi (rischio svuotamento o doppioni, F14) |
| Keychain access group | nessuno dichiarato: Apple usa `<TeamID>.<bundle>` | cambia da solo col bundle (nessuna riga da toccare). Le voci Keychain hanno nomi propri (`com.bucktrail.e2e.dek`, sessione Supabase) e restano invariate nel codice |
| URL scheme iOS / redirect Supabase | nessuno oggi | nessuno (Google aggiunge in S-89b il suo schema `com.googleusercontent.apps.…`, che non dipende dal bundle) |
| `applicationId` Android | `com.bucktrail.android` | **`com.bucktrail.app`** |
| `namespace` Android (pacchetto Kotlin, classe `R`) | `com.bucktrail.android` | **invariato** (L14) |
| Nome visibile | Bucktrail | Bucktrail (invariato) |
| Target, schema e cartelle Xcode (`MoneyTracker`) | — | **invariati** (REGOLE-PROGETTO: il codice non si sposta) |
| Estensioni / widget / Siri | iOS: **nessun target estensione** (le App Intents stanno nell'app; verificato: 3 target = app, test, test UI); Android: widget e riquadro dentro l'app | nessun lavoro in più |

### 19.2 Occorrenze trovate (grep reale del 2026-12-01, `main` @047cdc9)
- **iOS e strumenti — 13 righe da cambiare in 7 file:** `MoneyTracker.xcodeproj/project.pbxproj` **6** (righe 358, 399 app; 548, 606 test; 567, 587 test UI) ·
  `MoneyTracker/MoneyTracker.entitlements` **1** (riga 7, App Group) · `MoneyTracker/Persistence/SharedStore.swift` **2** (riga 28 costante `appGroupId` + commento riga 20) ·
  `.cantiere/strumenti/test-ui-ios.sh` **1** (riga 11 `APP_ID`) · `.cantiere/REGOLE-PROGETTO.md` **1** (riga 115, comando `simctl uninstall`) ·
  `03_CODICE/bucktrail-android/scripts/prova-due-dispositivi.py` **1** (riga 22 `BUNDLE`) · `docs/MoneyTracker.md` **1** (riga 5, «il bundle non cambia»: la aggiorna il
  capocantiere al checkpoint, step 1; le righe 781/796 sono changelog storico e restano).
- **Android — 8 righe in 5 file:** `app/build.gradle.kts` riga 22 `applicationId` · `app/src/main/res/xml/shortcuts.xml` righe 8, 14, 20 (`android:targetPackage`
  deve essere l'**applicationId**; `targetClass` resta `com.bucktrail.android.shortcuts.…`) · `scripts/prova-release-r8.py` righe 29 e 844 ·
  `scripts/prova-due-dispositivi.py` riga 23 · `README.md` riga 26 («identificatore provvisorio» → quello nuovo).
- **Non si toccano:** `namespace` + 1 928 occorrenze di `com.bucktrail.android` in 249 file (pacchetti Kotlin, `proguard-rules.pro`); `FileProvider` usa già
  `${applicationId}` / `context.packageName` (si adegua da solo); test iOS: nessuno contiene il bundle; storico in `.cantiere/` (DIARIO, PIANO, progetti, da-approvare).

### 19.3 S-89i · cosa fa l'impresa (worktree `../MoneyTracker-s89i`, ramo `s89i-identificativo` da `main` dopo la riunione S-88)
1. **Autorizzazione zona intoccabile:** `Persistence/SharedStore.swift` è in `Persistence/`. Si cambia **solo** la stringa `appGroupId` (riga 28) e il commento (riga 20):
   fa parte di D6 b (senza, l'App Group resterebbe quello vecchio → rischio F14). Il capocantiere chiede a Matteo la conferma di questa riga prima di lanciare.
2. iOS: le 6 righe `PRODUCT_BUNDLE_IDENTIFIER` (§19.1) e l'App Group in `MoneyTracker.entitlements`; **nient'altro** nel `.pbxproj` (niente cambio di team, target o nomi).
3. Android: `applicationId = "com.bucktrail.app"`; `shortcuts.xml` `targetPackage` ×3; `namespace` **invariato**.
4. Script e regole: `test-ui-ios.sh`, `REGOLE-PROGETTO.md` riga 115, `prova-due-dispositivi.py` ×2, `prova-release-r8.py` ×2, README Android.
5. Un solo commit: `[impresa] S-89i identificativo app com.bucktrail.app (S-89i)`.

### 19.4 Verifiche di S-89i (tutte obbligatorie, esito in CONSEGNA)
- `git grep -n "com\.matteo\.moneytracker" -- ':!.cantiere/DIARIO.md' ':!.cantiere/PIANO.md' ':!.cantiere/progetto-*' ':!.cantiere/da-approvare-*' ':!.cantiere/CHECKPOINT.md' ':!docs/'` → **vuoto**.
- Una volta sola, prima dei test: `xcrun simctl uninstall 0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654 com.matteo.moneytracker.MoneyTracker` (toglie la vecchia app dal simulatore B;
  il simulatore «iPhone 18 Pro» di Matteo **non si tocca**).
- iOS: build + **intera** `MoneyTrackerTests` verde sul simulatore B; test UI con `.cantiere/strumenti/test-ui-ios.sh` (che ora toglie `com.bucktrail.app`).
- iOS, app compilata: `/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" <…>/MoneyTracker.app/Info.plist` = `com.bucktrail.app`;
  `codesign -d --entitlements - <…>/MoneyTracker.app` contiene `group.com.bucktrail.app`.
- iOS, avvio sul simulatore B con dati demo: l'app apre l'archivio nel container dell'App Group (nessun messaggio «store in posizione locale» nei log `Persistence`);
  l'intent «Aggiungi spesa» (test esistenti) scrive nello stesso archivio.
- Android: `./gradlew assembleDebug lintDebug testDebugUnitTest` verde; `apkanalyzer manifest application-id app/build/outputs/apk/debug/app-debug.apk` = `com.bucktrail.app`;
  installata sull'emulatore: scorciatoie (pressione lunga sull'icona → «Aggiungi spesa» apre la schermata giusta), condivisione dell'export (FileProvider) funzionante.
- Firma: per il simulatore non serve; **l'installazione su iPhone vero la fa S-89i2** (Xcode con firma automatica registra il nuovo App ID e il nuovo App Group sul team
  `KWX3UQA25F`). Se Xcode dice che l'identificativo non è disponibile → R9 (a).

### 19.5 S-89i2 · Come Matteo non perde i suoi dati (iPhone e Android)
Cambiare identificativo = per il telefono è **un'app diversa**: la nuova parte vuota, la vecchia resta installata con i suoi dati finché non la cancelli.
Nessuna migrazione automatica (archivio, Keychain e preferenze sono legati all'identificativo). Si fa come un **cambio di telefono**, che l'app sa già fare:
1. **Prima** (app vecchia): aprila, controlla di essere nell'account vero e che la sincronizzazione sia finita; poi Impostazioni → **Esporta backup**
   e salva il file in iCloud Drive/Drive. Il backup serve per ciò che **non** si sincronizza (es. le categorie personalizzate: DECISIONI «categorie non sincronizzate»).
   Su Android, se usi l'app **senza account**, il backup è l'**unica** copia: obbligatorio.
2. Metti l'icona vecchia in una cartella «VECCHIA» (le due app si chiamano entrambe «Bucktrail»).
3. Il capocantiere installa la nuova versione via cavo (Xcode / `adb install`).
4. App nuova: accedi con lo stesso account → la sincronizzazione scarica i dati (come su un telefono nuovo). Confronta con l'app vecchia: saldo dei conti in Home,
   numero di movimenti del mese, spese divise. Se manca qualcosa (tipicamente le categorie): Impostazioni → **Importa backup → «Unisci»** (riconosce gli stessi
   elementi per id e salta i doppioni, S-71).
5. Da rifare a mano nell'app nuova: permesso notifiche e promemoria, Face ID, preferenze (es. oscura importi), **automazioni di Comandi/Tocco posteriore**
   (puntano all'app vecchia), su Android widget/riquadro e — quando ci sarà S-83 — il permesso «Accesso alle notifiche».
   Protezione avanzata: oggi **non è attiva** sul tuo account vero; se lo fosse servirebbero la frase o la chiave di recupero (la chiave nel Keychain non passa).
6. App vecchia: spegni le sue notifiche (Impostazioni iPhone → Notifiche → la «Bucktrail» vecchia) per non ricevere promemoria doppi; **cancellala dopo una settimana**
   di uso normale, tenendo il file di backup.
- **Simulatori ed emulatori:** dati di prova, nessun trasloco. Simulatore B: lo pulisce S-89i. Il tuo simulatore «iPhone 18 Pro»: la vecchia app resta lì finché non la togli tu.
