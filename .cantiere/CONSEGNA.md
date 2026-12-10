# CONSEGNA — 2026-12-10 22:08 (capocantiere, Claude Code · Sonnet)

## Fatto oggi (10/12 sera)
- Registrazione iOS+Android con le 5 regole password, ripeti password, pulsante attivo solo se tutto ok (9c2a82f). Login non toccato (password già esistenti).
- Causa «nessuna connessione» su Android: build debug su server finto. Creato `.cantiere/strumenti/installa-coci-android.sh` (release R8, Supabase vero, «2.0 COCI», senza Apple/Google/paywall). Prova dal vivo di Matteo: reset e registrazione funzionano.
- Card Sentiero compatta (56de2cc): sentiero visibile solo con spesa fissa del mese (anche pagata), pianificato o credito da recuperare; altrimenti solo «Saldo attuale» + importo, margini 20 sopra e sotto.

## Dove sono installate
- iPhone di matthew: COCI con la card compatta. iPhone di Matteo: non serve (deciso).
- Android SM-A366B e SM-S948B: COCI con registrazione nuova, **ma SENZA la card compatta**. Matteo li ricollega più avanti → `.cantiere/strumenti/installa-coci-android.sh <seriale>`.

## Aperto
- Card compatta non verificata a vista (margini). Suite UI completa iOS/Android non rieseguita dopo oggi.
- Brevo SMTP, Apple/Google (a lancio), firma iPhone matthew (7 giorni da 2026-12-10 22:08).
- Nessun test automatico dedicato alla registrazione.
