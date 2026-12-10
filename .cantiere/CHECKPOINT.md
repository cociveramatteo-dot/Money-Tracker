# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-10 21:07 · **Tag:** nessuno (nessun commit in questo verbale) · **Fatto da:** segretario (Claude Code · Haiku 5.5)

## Siamo qui
- 2.0 COCI = `redesign-sentiero` v3.48 (animazioni, «+» a 45°, copia 2.0 unita) e v3.49 (Cambia password iOS+Android, pagine web, mail IT+EN, stringhe `pwd_*` in 7 lingue).
- Reset password provato dal vivo (mail → pagina → «Fatto»). Conferma registrazione NON ancora provata. Android su telefono vero non provato.
- Matteo sta provando su iPhone e Android. Domani: prova registrazione, SMTP Brevo, firma COCI prima del 14–16/12.

## Fatto dall'ultimo checkpoint (10/12 00:51)
33 commit. Oggi:
| Quando | Chi | Cosa |
|---|---|---|
| 10/12 13:08–13:40 | capocantiere | 2.0 COPIA animazioni (iOS+Android), poi unita in COCI e copia cancellata; docs v3.48 |
| 10/12 19:01 | capocantiere | «+» con velo scuro (misura nella radice bloccava NavigationStressUITests); COCI installata su «iPhone di matthew» e «iPhone di Matteo» |
| 10/12 20:09 | capocantiere | Mail conferma/reset, cambio password iOS+Android, pagine web, 7 lingue, mockup; docs v3.49 |
| 10/12 20:59 | capocantiere | Prova dal vivo del reset; CSP del sito corretta per le 2 pagine auth |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟡 | Verdi: iOS PasswordPolicy (5), UI cambio password (3), E2E protezione, guida «?», NavigationStress (213 s). Android: unit password e AuthManager, ChangePasswordUiTest (3), CacheCleanup, release R8. Suite UI completa iOS e Android NON rieseguita dopo il merge. Test lanciati dal capocantiere; il collaudatore ha letto solo il diff |
| Collaudo / Commissione | 🟢 | Commissione Suprema sul lavoro di oggi: 6 giudici a 10/10, 0 bug aperti. Collaudo.sh: 0 errori, 5 avvisi vecchi (cache Gradle, console.log in supabase/functions, CLAUDE.md:27) |
| Guardiano notturno | ⚪ | rapporto del 06/12, vecchio |
| Pagella (misurata) | 🟡 | 96/100 (era 97). Non consegnabile: mancano i voti dei giudici. Lingue 61 dopo aver escluso le 2 pagine auth bilingui; restano 3 errori vecchi (id di sezione IT/EN in index, privacy, termini) |
| Lingue allineate | 🟡 | App: `pwd_*` in 7 lingue. Sito: `auth.js` solo IT/EN (le altre lingue vedono l'inglese) |
| Sicurezza | 🟢 | CSP del sito corretta solo per le 2 pagine auth. Token tolto dall'indirizzo. Nessuna modifica a Auth/Sync/Models lato app |
| Ordine e spazio | 🟡 | ~410 MB liberati. Disco: 11 GB liberi su 228, sotto soglia 35 GB (💽) |
| Grafo aggiornato | 🟢 | 16651 nodi, 42003 archi, 892 comunità |

## Bug
- Risolti: misura continua nella radice che bloccava NavigationStressUITests (ora velo sullo sfondo); CSP che bloccava la pagina di reset.
- Aperti: nessun bug nuovo. Decisioni di Matteo: registrazione ancora ≥6 caratteri (allineare alle 5 regole?); `auth.js` solo IT/EN.
- S-93f: chiuso il 10/12 04:40 (DIARIO e PIANO). Il checkpoint 00:51 lo dava ancora aperto: superato.

## Cantiere
- Spostati/rinominati: `01_PROGETTO/reports` e `research_notes` in minuscolo-con-trattini (riferimenti aggiornati); catalogo 77 file.
- Eliminati: screenshot intermedi in `.cantiere/tmp` (~410 MB). Copia «2.0 COPIA» cancellata dal Mac.
- Da confermare (Matteo): `.cantiere/tmp/ui-full-1.xcresult` 427 MB, `s94` 178 MB, `s96` 10 MB (→ magazzino); `graphify-out/2026-12-07`, `-09`, `-10` (doppioni ~22 MB l'una); `03_CODICE/bucktrail-android/.gradle` e `.kotlin` 37 MB; `app/build/outputs` (mapping.txt 94 MB).
- Da decidere: `.agent/` (symlink in radice, non ammesso); `00_CLIENTE` vuota (verificare su Drive); `magazzino.py` con falsi positivi.

## Struttura (dal grafo)
- iOS: `Auth/ChangePasswordView.swift`, `PasswordPolicy.swift`, `LivePasswordChanger.swift`, `SupabaseManager.changePassword`.
- Android: `ui/screens/ChangePasswordScreen.kt`, `AuthManager.changePassword`, `SupabaseApi.updatePassword`.
- Sito: `SOCIAL/landing` (`account-confermato.html`, `reset-password.html`, `auth.js`, `auth.css`). Mail in `.cantiere/mail/`.

## Domani si riparte così
1. Sessione nuova nella cartella → `riprendiamo` (leggi prima `.cantiere/PER-MATTEO.md`).
2. Matteo: prova la conferma registrazione con `cociveramatteo+prova1@gmail.com` (istruzioni in PER-MATTEO).
3. Matteo: posta in uscita Brevo. In chat scrivi «prepara SMTP» e segui i passi.
4. Matteo: prima del 14–16/12 scrivi «reinstalla COCI» (firma gratuita di 7 giorni). Fai prima il backup dei dati.
5. Nessun task di agente pronto: le decisioni di Matteo vengono prima.

## Cose che deve fare Matteo
- [ ] Prova conferma registrazione dal vivo (account `cociveramatteo+prova1@gmail.com`).
- [ ] Brevo: posta in uscita SMTP, mittente `ciao@bucktrailapp.com`.
- [ ] Apple «Nascondi la mia email»: registrare `bucktrailapp.com` quando si accende il login. Schema Google in Info.plist ancora `DA-COMPLETARE`.
- [ ] Reinstallare COCI prima del 14–16/12 («reinstalla COCI»).
- [ ] Eliminare «Bucktrail COPIA» dal telefono «matthew» a mano.
- [ ] Cambiare la password di `cociveramatteo@gmail.com` (ora «Prova-2026», impostata nella prova).
- [ ] Decidere: registrazione ≥6 caratteri; cartelle e file da confermare (sezione Cantiere); `.agent/`.
- [ ] Chiudere S-91/r/s/r2/r3 in PIANO da [~] a [x] (Matteo ha detto «va bene tutto» il 10/12).
- [ ] Decidere se rifare la suite UI completa iOS e Android (test eseguiti solo dal capocantiere).
- [ ] Android: l'APK debug è `~/Desktop/Bucktrail-Android-2026-12-10.apk` (firma di debug). Da mandare; non verificato se è installato.

## Suggerimenti · Rischi
- Finché Brevo non è attivo, le mail partono dal mittente standard di Supabase (poche all'ora, rischio spam).
- Non verificato: se i mockup password sono stati approvati da Matteo.
- Il «?» in Nuovo movimento con dati veri passa alla demo e perde il testo scritto (rischio dal checkpoint precedente, non ricontrollato).
- Mac con 8 GB: un lavoro alla volta.
