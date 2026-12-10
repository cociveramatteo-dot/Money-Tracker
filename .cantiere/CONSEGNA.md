# CONSEGNA — 2026-12-10 20:09 (capocantiere Claude)
**Mail di conferma/reset e cambio password: pronti, NON ancora online. Aspettano l'ok di Matteo sui mockup** (`.cantiere/mockup-password/`, 6 immagini).
- **Sito (`SOCIAL/landing`)**: `account-confermato.html`, `reset-password.html`, `auth.js`, `auth.css` (IT/EN, nessun tracciamento, token tolto dall'indirizzo). Provate in Chrome con server simulato: successo, errore, link scaduto, errore di rete, password non coincidenti, criteri. Chiamate verificate (verify → PUT /user con Bearer).
- **Mail**: `.cantiere/mail/` (conferma-account.html, reset-password.html, LEGGIMI.md con dove incollarle). I link usano `token_hash`, non dipendono dai Redirect URLs.
- **iPhone**: Impostazioni → Cambia password (`Auth/ChangePasswordView.swift`, `PasswordPolicy.swift`, `LivePasswordChanger.swift`, `SupabaseManager.changePassword`); schema `bucktrail://` in Info.plist; stringhe `pwd_*` in 7 lingue. Test: PasswordPolicyTests (5), UI testChangePasswordFlow/Success/ForgotLink verdi; E2EProtectionRemoved, guida «?» ancora verdi.
- **Android**: stessa schermata (`ui/screens/ChangePasswordScreen.kt`), `AuthManager.changePassword`, `SupabaseApi.updatePassword`; test unit (PasswordPolicy + 4 su AuthManager) e ChangePasswordUiTest (3) verdi; CacheCleanupUiTest verde; release R8 compila.
- **Commit**: ae76fd5 (iOS+web+mail+stringhe) + commit di chiusura (Android, docs, mockup).
**Aperto / da decidere:**
1. Matteo: guardare i mockup; poi fare i 4 passaggi in `PER-MATTEO.md` (Site URL, incolla le 2 mail, «pubblica le pagine», SMTP Brevo). Apple «Nascondi email» richiede la registrazione del dominio mail su Apple.
2. La registrazione resta a ≥6 caratteri: allinearla alle 5 regole? (decisione di Matteo)
3. 2026-12-10: reset password PROVATO DAL VIVO con successo (pagine online, template e Site URL su Supabase). Non ancora provata dal vivo la conferma di registrazione. CSP del sito corretta per le due pagine. La password dell'account di prova `cociveramatteo@gmail.com` è ora `Prova-2026`.
4. Stato installazioni invariato: COCI di prima su «iPhone di matthew» (la nuova funzione NON è ancora installata); «Bucktrail COPIA» ancora sul telefono.
