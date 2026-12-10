# CONSEGNA — 2026-12-10 21:07 (segretario, dopo checkpoint)
**Stato:** 2.0 COCI = v3.48 (animazioni) + v3.49 (Cambia password iOS+Android, pagine web, mail). Reset password PROVATO DAL VIVO con successo. Conferma registrazione NON ancora provata. Android su telefono vero NON provato.

**Fatto (dal 00:51):**
- iOS e Android: «Cambia password» (criteri, occhio, errori, esito), stringhe `pwd_*` in 7 lingue, schema `bucktrail://`.
- Sito: `account-confermato.html`, `reset-password.html`, `auth.js`, `auth.css` online. CSP corretta solo per le 2 pagine auth. Token tolto dall'indirizzo.
- Mail IT+EN in `.cantiere/mail/`. Su Supabase: Site URL `https://bucktrailapp.com` e i 2 modelli (Confirm signup, Reset Password) salvati da Matteo.
- Test eseguiti dal capocantiere: iOS PasswordPolicy (5), UI cambio password (3), E2E protezione, guida «?», NavigationStress (verde, 213 s). Android unit password e AuthManager, ChangePasswordUiTest (3), CacheCleanup, release R8 compilata (APK release non firmato, non installabile).
- Commissione Suprema sul lavoro di oggi: 6 giudici a 10/10, 0 bug aperti. Pagella misurata 96/100, non consegnabile (mancano i voti dei giudici).
- Non verificato: suite UI completa iOS e Android dopo il merge (non rieseguita). Il collaudatore non ha rieseguito i test (ha letto il diff).

**Installazioni:**
- «iPhone di matthew» (dati veri): COCI con Cambia password (commit 0af448f). Installata il 10/12 sera.
- «iPhone di Matteo» (altro telefono): COCI più vecchia e app 1.0. Non toccare.
- «Bucktrail COPIA» ancora sul telefono «matthew»: da eliminare a mano.
- Firma gratuita: scade intorno al 14–16/12. Rinnovare con «reinstalla COCI».
- Android: APK debug `~/Desktop/Bucktrail-Android-2026-12-10.apk` (firma di debug). Da mandare, non verificato se installato.

**Aperto / da decidere:**
1. Matteo: prova della conferma registrazione (`cociveramatteo+prova1@gmail.com`).
2. Matteo: posta in uscita Brevo (SMTP personalizzato, mittente `ciao@bucktrailapp.com`). Fino ad allora le mail partono dal mittente standard di Supabase.
3. Apple «Nascondi la mia email»: registrare `bucktrailapp.com` quando si accende il login. Schema Google in Info.plist: `DA-COMPLETARE`.
4. Registrazione ancora ≥6 caratteri: allinearla alle 5 regole? (decide Matteo)
5. `auth.js` del sito ha solo IT/EN: le altre 5 lingue vedono l'inglese.
6. Mockup password: approvazione di Matteo non verificata.
7. Cambiare la password di `cociveramatteo@gmail.com` (ora «Prova-2026», impostata nella prova).
8. Pulizie da confermare: vedi CHECKPOINT (sezione Cantiere).
