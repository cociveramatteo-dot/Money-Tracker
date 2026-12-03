# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-03 08:35 · **Tag:** checkpoint-2026-12-03-0835 · **Fatto da:** capocantiere (Claude Code · Sonnet) · **veloce**

## Siamo qui
- **Bucktrail 2.0 (build 3)** su `main`. Nessun reparto aperto.
- **Sul telefono di Matteo:** Bucktrail versione **«2.0 COCI»** (Release, senza pagamento né prova di 7 giorni), per i suoi conti veri. La 1.0 non c'è più.
- **Reinstallare/aggiornare:** `.cantiere/strumenti/installa-coci.sh`, sopra l'app senza cancellarla. Mai Run da Xcode sul suo telefono. La firma gratuita scade al più tardi il 10/12: rinnovare entro il 9/12.
- Oggi 14:15 meet Startup Geeks. Il ramo `demo-presentazione` resta in git finché serve.

## Domani si riparte così
1. Chiedere a Matteo se «2.0 COCI» va (riga Versione e funzioni).
2. S-98 → Codex solo se Matteo decide i crediti. Entro il 9/12: «reinstalla COCI».

## Fatto dall'ultimo checkpoint (07:40)
| Quando | Chi | Cosa |
|---|---|---|
| 08:28–08:32 | capocantiere | build personale «2.0 COCI» installata sul telefono; script di reinstallazione; 5 righe in `SettingsView` dietro il flag `-D COCI` |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build / test | 🟢 | Release iOS compilata, installata e avviata sul telefono. Test non rilanciati (modifica di 5 righe attiva solo col flag) |
| Commissione Suprema | 🟡 | non rifatta (checkpoint veloce); resta 56/60, rilievi in S-99 |
| Pagella (misurata) | 🟡 | 92/100 (sito: velocità 60, lingue 61); mancano i giudici |
| Ordine e spazio | 🟡 | 35 GB liberi; il controllo magazzino segnala cartelle generate di build Android/Xcode |
| Grafo | 🟢 | aggiornato |
| Bibliotecario | 🟢 | notebook allineato |

## Bug
- Risolti: ST-01…ST-07 (Android), percentuali PDF non localizzate.
- Aperti: test UI instabili (S-97). Il crash dello swipe a destra visto da Matteo su Android non è stato riprodotto sulla build attuale: se ricapita, servono i passi esatti.

## Prossimi task (PIANO)
1. S-98 stress test iOS + resto Android (ramo `stress-1-wip` con il lavoro a metà) → Codex, quando Matteo decide i crediti.
2. S-99 rilievi Commissione → Codex. 3. S-97 test instabili → Codex. 4. S-91 tour, S-83n.

## Cose che deve fare Matteo
Vedi `PER-MATTEO.md` § LANCIO: provare «2.0 COCI», rinnovo entro il 9/12, crediti per S-98, Play Console, Apple Developer dal 6/12, commercialista.
