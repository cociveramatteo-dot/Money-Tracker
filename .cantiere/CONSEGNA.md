# CONSEGNA — 2026-11-30 14:29

**Da:** segretario (Claude Code · Haiku 5.5), checkpoint COMPLETO. Stato dopo le riunioni delle 13:35 e delle 14:27.

## Fatto oggi (dal 07:18)

- **feature-import (S-71, import):** pronto per la prova. Limite 50.000 righe su iOS e Android. Flush sync Android dopo import e Annulla. Correzioni della Commissione giro 2 (`81be54d`, `db3ddc9`). iOS 359/359, Android 449, Commissione 10/10 ×6. Su GitHub, NON su `main`.
- **feature-split (S-80, spese divise):** uniti S-80o1 e S-80o3 (`d9375fd`), S-80n Android UI (`bf57274`), S-80p + S-80n1 (`ae97dbf`), S-80p1 + S-80t (`de5f5ca`). Pushato. Test: iOS 351 + UI, Android 437.
- **S-83 (spese automatiche dalle notifiche banca):** prova trigger iOS 27 riuscita. Ricerca notifiche banche fatta. In attesa dei testi veri (S-83t).
- **Decisioni di Matteo (30/11, «tutto come consigliato»):** S-71s2b limite 50k, S-71s3 flush sync, S-80 ad Antigravity. S-81 valute e S-82 archivio dopo il lancio. Collegamento PSD2 abbandonato.

## Cosa resta

- **Matteo:** S-71r prova reale import (poi merge su `main` con il suo ok). S-80r prova reale spese divise (dopo S-80s). S-83t testi notifiche UniCredit. S-80q screenshot social. Decisioni su doppioni screenshot e ramo `fix/nightly-20260727-0411`.
- **Collaudatore:** S-80s stress test + Commissione su feature-split. Chiedere prima a Matteo se i test li rifà il collaudatore.
- **Impresa piccola:** S-84 (heading-order sito, facoltativo) e S-85 (`collaudo.sh` ignori `broken-*`). S-80t1 rifiniture non bloccanti.
- **Riunione futura:** feature-split ↔ feature-import, attesi conflitti in `.cantiere/`.

## Cose non verificate

- Sicurezza: nessun controllo in questo turno.
- Guardiano: l'ultimo giro è del 30/11 10:57 (🟡). Non riletto dopo le riunioni.
- `collaudo.sh`: 🔴 falso, finché S-85 non è fatto.
- Tag `checkpoint-2026-11-30-1429` e commit del checkpoint: al capocantiere.

## Note

- Rami non nel `main`: `feature-import`, `feature-split`. Nessuna cartella clonata aperta.
- Spazio Mac: 22 GB liberi su 228 (sotto soglia 35 GB).
