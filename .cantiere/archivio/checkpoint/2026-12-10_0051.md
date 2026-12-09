# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-10 00:51 · **Tag:** `checkpoint-2026-12-10-0051` · **Fatto da:** capocantiere (Claude Code · Sonnet) · checkpoint completo (fasi eseguite senza subagenti)

## Siamo qui
- `redesign-sentiero`: Guida e tour completi (S-91, S-91r/s/r2/r3) su iOS e Android, parità di logica. Matteo ha provato la build sul telefono: «va bene tutto».
- Sul telefono c'è la 2.0 COCI dal commit `1d4393f` (installata il 10/12). La firma gratuita scade intorno al 16/12: reinstallare prima con `installa-coci.sh`.
- Nessuna cartella clonata aperta, nessuna impresa al lavoro. Lancio, social e landing in pausa.

## Fatto dall'ultimo checkpoint (07/12 17:33)
57 commit. Ultimi giorni:
| Quando | Chi | Cosa |
|---|---|---|
| 09/12 | capocantiere | S-91r2: Indietro nel tour, occhio senza avanzamento, scorrimento bloccato, Primi passi a tendina, via Mappe/«Rivedi suggerimenti», «?» ovunque, demo fresca |
| 10/12 | capocantiere | S-91r3: pillola Primi passi accanto al «+» (lunga in Statistiche), aperta sopra la tab bar; spazi in Conti; «?» e tour più fluidi; docs v3.45 |
| 07–09/12 | agy + capocantiere | S-93z collaudo (cache, tour), S-91 Guida iOS+Android |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟢 | iOS UI Guida 10/10, unit 735; Android Guida 4/4. Avvisi collaudo: solo file .gradle ignorati e console.log in supabase |
| Guardiano notturno | ⚪ | non applicabile (app nativa) |
| Pagella (misurata) | 🟡 | 97/100; lingue 61 (misura del sito, non dell'app); mancano giudici |
| Lingue allineate | 🟢 | 7 lingue iOS e Android per le stringhe nuove |
| Sicurezza | 🟢 | nessuna modifica a Auth/Sync/Models |
| Ordine e spazio | 🟢 | magazzino collegato; nessun file pesante in git |
| Grafo aggiornato | 🟢 | graphify update eseguito |

## Bug
- Risolti: tutti i punti di Matteo su tour, Primi passi, «?», demo, spazi Conti.
- Aperti: S-93f (BankTransferDraftTests oscilla, stato condiviso SyncService).

## Cantiere
- Spostati/eliminati: niente. Da confermare (Matteo): niente.

## Struttura (dal grafo)
Guide iOS in `MoneyTracker/Guide/` (store, catalogo, overlay, pannello Primi passi), Android in `ui/guide/`. Demo su contenitore dati separato, azzerato a ogni tour e «?».

## Domani si riparte così
1. Sessione nuova nella cartella → `riprendiamo`
2. Reinstallare COCI prima del 16/12 (firma 7 giorni), con backup.
3. Poi: S-93f (test oscillante) → operaio/impresa; Commissione Suprema completa non ancora eseguita sul tour; eventuale mappa «?» per il foglio Trasferimenti.

## Cose che deve fare Matteo
- [ ] Chiudere S-91/r/s/r2/r3 in PIANO (da [~] a [x]) se tutto ok.
- [ ] Prima del 16/12: dire «installa COCI» per rinnovare la firma.

## Suggerimenti · Rischi
- Il «?» in Nuovo movimento con dati veri passa alla demo e perde il testo scritto.
- Il Mac ha 8 GB: un lavoro alla volta.
