# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-11 21:20 · **Tipo:** veloce (nessun codice app cambiato dal completo delle 18:42) · **Fatto da:** capocantiere (Claude Code · Sonnet)

## Siamo qui
- QA «App impeccabile» chiusa; T-RS (Statistiche senza «Rettifica saldo», nuovo link comando) unito.
- **Sito pronto**: pagella 100/100 (guardiano verde, Lighthouse 100×4, giudice Claude 100/100/100; un solo giudice, scelta di Matteo). Termini completati, master corretto. Account Apple/Google + sincronizzazione ora tra le funzioni «Al lancio» (decisione 11/12). Matteo lo carica su Cloudflare a mano.
- Master `docs/MoneyTracker.md` v3.52 e PDF rigenerato.
- COCI reinstallata su «iPhone di matthew» dal commit del checkpoint (firma rinnovata: scade entro ~7 giorni).

## Fatto dall'ultimo checkpoint (11/12 18:42)
| Chi | Cosa |
|---|---|
| capocantiere | Pagella sito 6 giri → 100/100; menu a tendina, barra su una riga, screenshot inglesi, pagine legali, termini completati, roadmap spese divise |
| capocantiere | Account/sincronizzazione spostati «Al lancio» (sito IT/EN + FAQ); changelog v3.52; PDF master |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟢 | Nessun codice app cambiato dopo il completo; build Release COCI riuscita per l'installazione |
| Pagella (misurata) | 🟢 | 100/100 (completa con giudice Claude: consegnabile) |
| Guardiano | 🟢 | eseguito sul Mac oggi, 0 errori/avvisi |
| Ordine e spazio | 🟡 | `QA/log/unit-final.xcresult` 25 MB e `QA/shots/` pesanti fuori da git: da spostare nel magazzino |
| Grafo | 🟢 | aggiornato |

## Bug
- Nessuno nuovo. Residuo accettato: «Checking Acc…» troncato negli screenshot inglesi (comportamento reale dell'app).

## Cose che deve fare Matteo
- Caricare `SOCIAL/landing` su Cloudflare (in corso).
- Decidere quando accendere login e sincronizzazione (S-89/S-92): il sito li promette al lancio.
- «Reinstalla COCI Android» per i due Samsung; rinnovo firma iPhone entro 7 giorni.
- Social dal post 19: più avanti.

## Domani si riparte così
1. Dopo la pubblicazione: controllare bucktrailapp.com (niente «4,99 €»).
2. Pianificare accensione login/sync (S-89/S-92) con prove su iOS e Android.
3. Posta in uscita con Brevo (SMTP Supabase) prima del lancio.
