# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-03 07:40 · **Tag:** checkpoint-2026-12-03-0740 · **Fatto da:** capocantiere (Claude Code · Opus) · **completo**

## Siamo qui
- **Una sola versione: Bucktrail 2.0 (build 3)**, id `com.bucktrail.app`, su `main` e su GitHub. Nessun reparto aperto.
- **OGGI 14:15 meet Startup Geeks:** sul telefono di Matteo resta la Bucktrail **1.0** (build demo) per la presentazione. Il ramo `demo-presentazione` resta in git finché serve.
- In Xcode: Run installa la 2.0 (Debug firmata senza «Accedi con Apple», vedi DECISIONI).

## Fatto dall'ultimo checkpoint (01:20)
| Quando | Chi | Cosa |
|---|---|---|
| 01:02–02:26 | Codex | R-20…R-28 (24 commit), Android 618 verdi, Commissione 59/60 |
| 05:31 | capocantiere | ricontrollo: UI iOS 21/21 sulle classi toccate, StoreKit 4/4 |
| 06:35–07:22 | Codex | stress test Android: ST-01…ST-07 corretti (swipe/conferma, liste lunghe, percentuali, sola lettura, riprogramma, migrazione); fermato da Matteo per i crediti |
| 07:25 | capocantiere | R-20b: Ultimi movimenti mostra i movimenti futuri dalla mezzanotte del loro giorno (iOS+Android) |
| 07:30 | capocantiere | merge `rifiniture-1` → main (1efba0d), push, Commissione 56/60 + fix PDF Android, Debug senza Sign in with Apple, pulizia |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟢 | iOS: classi UI toccate verdi, StoreKit 4/4, build dispositivo Debug ok · Android assemble+lint+unit verdi dopo l'ultimo commit |
| Commissione Suprema | 🟡 | 56/60 sul diff finale; rilievi minori in S-99 (nessun bug visibile) |
| Pagella (misurata) | 🟡 | 92/100 (sito: velocità 60, lingue 61); mancano i giudici |
| Ordine e spazio | 🟢 | 40 GB liberi (erano 12). Simulatori azzerati, DerivedData vuota, worktree rimossi, rami vecchi cancellati |
| Grafo | 🟢 | `graphify update .` dopo l'ultimo codice |
| GitHub | 🟢 | main pushato |

## Bug
- Risolti: ST-01…ST-07 (Android), percentuali PDF non localizzate.
- Aperti: test UI instabili (S-97). Il crash dello swipe a destra visto da Matteo su Android non è stato riprodotto sulla build attuale: se ricapita, servono i passi esatti.

## Prossimi task (PIANO)
1. S-98 stress test iOS + resto Android (ramo `stress-1-wip` con il lavoro a metà) → Codex, quando Matteo decide i crediti.
2. S-99 rilievi Commissione → Codex. 3. S-97 test instabili → Codex. 4. S-91 tour, S-83n.

## Cose che deve fare Matteo
Vedi `PER-MATTEO.md` § LANCIO: provare la 2.0 con Run, crediti per S-98, Play Console, Apple Developer dal 6/12, commercialista.
