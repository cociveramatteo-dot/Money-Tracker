# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-11 22:11 · **Tipo:** veloce · **Fatto da:** capocantiere (Claude Code · Sonnet)

## Siamo qui
- **Animazione di apertura «Bucktrail» fatta** (T-SPLASH, iOS + Android): solo all'avvio da app chiusa, prima di Face ID/login, tocco = salta; logo finale al posto del cerchio a torta in blocco, caricamento, benvenuto, accesso. Provata da Matteo sull'iPhone (COCI reinstallata): funziona tutto. Android non provato su telefono (emulatore sì).
- Sito pubblicato su Cloudflare e controllato (IT/EN, niente «4,99 €»). QA chiusa, pagella sito 100/100.
- Master `docs/MoneyTracker.md` v3.53 e PDF rigenerato.

## Fatto dall'ultimo checkpoint (11/12 21:20)
| Chi | Cosa |
|---|---|
| capocantiere + Claude Design | Prototipo animazione approvato da Matteo; implementata su iOS (SwiftUI Canvas) e Android (Compose Canvas) con orologio condiviso, Face ID dopo l'animazione, Launch Screen a tema; commit 232b502 |
| capocantiere | COCI reinstallata sull'iPhone di Matteo (firma rinnovata: scade entro ~18/12) |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟡 | Build iOS e unit Android verdi; unit iOS 763: 3 test rossi solo sotto carico (2 import, 1 E2E retry), tutti verdi se lanciati da soli (instabilità già nota QA-010) |
| Pagella (misurata) | 🟢 | 100/100 (completa solo con giudici) |
| Guardiano | 🟢 | sito invariato |
| Ordine e spazio | 🟡 | `QA/log/unit-final.xcresult` 25 MB e `QA/shots/` da spostare nel magazzino |
| Grafo | 🟢 | aggiornato |

## Bug
- Nessuno nuovo. Residuo accettato: «Checking Acc…» troncato negli screenshot inglesi (comportamento reale dell'app).

## Cose che deve fare Matteo
- Caricare `SOCIAL/landing` su Cloudflare (in corso).
- Decidere quando accendere login e sincronizzazione (S-89/S-92): il sito li promette al lancio.
- «Reinstalla COCI Android» per i due Samsung; rinnovo firma iPhone entro 7 giorni.
- Social dal post 19: più avanti.

## Domani si riparte così
1. Decidere quando accendere login e sincronizzazione (S-89/S-92); posta Brevo (SMTP) prima di accenderli.
2. Android: provare l'animazione sul Samsung quando serve («reinstalla COCI Android»).
3. Rinnovare la firma dell'iPhone entro ~18/12 («reinstalla COCI»); social dal post 19 più avanti.

