# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-11 18:42 · **Tipo:** completo · **Fatto da:** capocantiere (Claude Code · Sonnet)

## Siamo qui
- QA «App impeccabile» chiusa (QA-001…011): suite UI completa 183/184 (1 instabile, verde da solo), Android 735, iOS 757 (1 instabile Sync), scimmia 3/3, matrice iPad/iPhone, persone 3/3, Release iOS 0 warning.
- Decisione 11/12: gratis al lancio, poi abbonamento per tutti. Sito (landing, termini, privacy) e testi social riallineati, screenshot nuovi; **sito non pubblicato**.
- T-RS (Statistiche senza «Rettifica saldo», nuovo link comando) unito. Pagella: giudici non consultati.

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
| Build / test | 🟡 | Verdi: Header 2/2, scimmia 3/3, Android 735. Suite UI completa non rieseguita; Commissione Suprema non fatta su questi diff |
| Pagella (misurata) | 🟡 | 97/100, non consegnabile (mancano i giudici); lingue 61 (id sezioni IT/EN) |
| Guardiano | ⚪ | rapporto vecchio di 5 giorni |
| Ordine e spazio | 🟡 | Disco 19 GB liberi (soglia 35 💽). Cancellate DerivedData e xcresult (con ok di Matteo). `QA/shots/` (100+ MB, mp4 iPad 49 MB) NON in git, da spostare nel magazzino |
| Grafo | 🟢 | aggiornato |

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
1. `riprendiamo`. Task aperti: pagella con i giudici; ripensare i social dal post 19 (Matteo vuole cambiare approccio); preparare la pubblicazione del sito.
2. Prima di xcodebuild controllare lo spazio (`df -h /`, oggi ~12 GB liberi). Un solo xcodebuild alla volta.

## Cose che deve fare Matteo
- [ ] Rileggere `termini.html` / `terms-en.html` (testo legale) e pubblicare il sito su Cloudflare (a mano) quando è pronto.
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
