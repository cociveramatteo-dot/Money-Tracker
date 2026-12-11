# CONSEGNA — 2026-12-11 18:42 (capocantiere, Claude Code · Sonnet)

## Fatto oggi (11/12)
- **QA «app impeccabile» chiusa davvero:** matrice iPad 35/35; Fase 7 persone 3/3; scimmia 3/3; Release iOS 0 warning; suite UI completa 183/184 (il fallito, `testAddEditDeleteTransaction`, passa da solo: attesa troppo corta); unitari iOS 757 (1 instabile Sync, QA-010); Android 735 verdi. Contaminazione della scimmia risolta (reset di «nascondi importi» in modalità test). Tema scuro iPad verificato dal sistema (QA-011). Commissione: collaudatore indipendente 4×10 e 2×9, rilievi corretti (non ripassata dopo le correzioni).
- **Decisione di Matteo:** gratis al lancio; poi abbonamento per tutti (idea 0,99–1,99 €/mese), banca diretta come livello alto. In `DECISIONI.md` e memoria. Paywall/login restano spenti.
- **Sito e social:** landing IT/EN, termini, privacy riscritti (gratis al lancio, funzioni di oggi, «Dopo il lancio»); direttive e post 5, 18, 24 aggiornati nei sorgenti; screenshot nuovi dalla build di oggi (tutti tranne `importa`, lasciato com'era). **Non pubblicati**: il sito si carica a mano su Cloudflare.
- **T-RS:** Statistiche senza «Rettifica saldo» in «Per categoria» (iOS+Android, con test) e link del comando «Aggiungi movimento» sostituito. Segnaposto dell'intent: nessuna modifica (deciso da Matteo). Collaudo diff OK; unito `ed87008`.
- docs v3.51; Android non toccato oltre il filtro.

## Aperto
- Pagella: i giudici non sono stati consultati → non consegnabile. La Commissione non è stata ripassata dopo le ultime correzioni (diff piccolo).
- Termini (testo legale) e data «Ultimo aggiornamento» da far rileggere a Matteo; `[DA COMPLETARE]` nelle clausole definitive.
- Slide 9 del Post-18 esportato ha ancora «Senza abbonamento»: Matteo ha detto di lasciarla; i post dal 19 in poi si ripensano.
- Docs master §8 dice ancora che le spese divise non sono implementate (le tratta come presenti il resto del documento): da correggere.
- Cose di Matteo: vedi PER-MATTEO.
