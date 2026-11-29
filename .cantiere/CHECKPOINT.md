# CHECKPOINT — MoneyTracker

**Data:** 2026-11-29 12:47 · **Tag:** `checkpoint-2026-11-29-1247` · **Ramo:** `main` · **Fatto da:** capocantiere (Claude Code · Sonnet), checkpoint VELOCE (ultimo completo: 2026-11-28 12:06)

## Siamo qui

- **⏸️ RIPRESA 2026-11-29 15:11 (prima del /clear) — DUE SCHEDE ANTIGRAVITY IN PARALLELO:**
  - **Scheda 1** = `../MoneyTracker-split` (ramo `feature-split`, simulatore iPhone 18 Pro 37445D1E): sta facendo **S-80g** (consumatori iOS). Chiusi oggi: S-80m (mockup approvati, vincolanti per tutta la UI S-80), S-80a, S-80a1, S-80b, S-80b1 (riga Intents SchemaV4, ok Matteo), S-80c. Quando S-80g finisce: (1) collaudare S-80g; (2) **subito** dare alla scheda 1 il prompt di S-80c1 (sotto), che non aspetta il collaudo di S-80g (solo Android).
  - **Scheda 2** = questa cartella (ramo `feature-import`, simulatore «iPhone 18 Pro B» 0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654, creato oggi): sta facendo **S-71c1**. Chiusi oggi: S-71a, S-71a1, S-71b, S-71b1, S-71c. Dopo S-71c1: collaudo, poi S-71d (UI) → Antigravity.
  - **Prompt S-80c1 per la scheda 1 (da dare a Matteo dopo S-80g):** «Implementa SOLO S-80c1 sul ramo feature-split come descritto nella riga S-80c1 di .cantiere/PIANO.md: indice splits(expenseTransactionId) NON unico in Entities.kt, CREATE INDEX non UNIQUE nella Migration3To4, 4.json rigenerato, nel Migration3To4Test sostituisci la verifica della violazione con «due righe sulla stessa spesa accettate», e correggi il §3.2 di .cantiere/progetto-split-rimborsi.md. Le tre divergenze minori (Currency.defaultFractionDigits, UUID.fromString, case-folding) correggile solo se banali, altrimenti lasciale annotate. Non toccare UI, sync né altri test. ./gradlew assembleDebug lintDebug testDebugUnitTest verde in 03_CODICE/bucktrail-android. Un commit [impresa] … (S-80c1) con push; segna [~] nel PIANO e aggiorna CONSEGNA, DIARIO e STATO.»
  - Il PIANO di S-80 aggiornato sta sul ramo `feature-split` (leggerlo in `../MoneyTracker-split/.cantiere/PIANO.md`). Nuovi in coda: SC-10 post e SC-11 sito sulle funzioni nuove, solo dopo il merge su main.

- Sentiero completo, collaudato e **unito su `main`** (S-73h/j chiusi). Si lavora da `main`, un ramo nuovo per ogni funzione.
- **Aggiornamento 2026-11-29 12:48:** Matteo ha approvato S-71/S-81/S-82 «tutto come consigliato». In corso, in parallelo: **S-71a → Copilot** (ramo `feature-import`) e **S-80m → Antigravity** (mockup spese divise, ramo `feature-split`, output `.cantiere/tmp/s80/mockup/`). Prompt dati a Matteo in chat.
- L'architetto ha scritto i progetti di 3 funzioni nuove (commit d2746d0), approvati: S-71 Import (`.cantiere/progetto-s71-import.md`, ~40 h), S-81 Valute estere (`progetto-s81-valute.md`, ~45 h), S-82 Archivio con allegati sincronizzati (`progetto-s82-archivio.md`, ~105 h + fase C ~19 h). Ordine consigliato in DECISIONI 2026-11-29: S-71 → S-80 → S-81 → S-82 → S-60 (banca rinviata da Matteo); una versione di schema per funzione, solo additiva.
- Pulizia fatta: build Android cancellate (~350 MB). Voci PER-MATTEO chiuse: NotebookLM, TikTok, Android aggiornata; SC-2 tolto su richiesta.

## Fatto dall'ultimo checkpoint (00:59)

| Quando | Chi (strumento · modello) | Cosa |
|---|---|---|
| 00:59–03:13 | impresa + collaudatore (Antigravity · Gemini 4 Hydrogen; Claude Code · Sonnet) | S-73a..e (Conti come Home, data futura = pianificato, swipe), collaudo ok (iOS 255/255, Android 366/366) |
| 03:04 | impresa (Antigravity) | S-70h (segnaposto «0» e conteggio conti leggero), S-73f (sezione «Da confermare»); S-52a chiuso (senza conto 13/209) |
| 10:25 | impresa (Antigravity) | S-73g (conferma ✓ 44pt/48dp, card identica Home/Movimenti, conti archiviati esclusi, ja «確認待ち») |
| 10:50 | collaudatore (Claude Code · Sonnet) | collaudo ok S-73g; Commissione giro 1 10/9/10/9/9/10, aperto S-73i e proposte |
| 11:19 | impresa (Antigravity) | S-73i (interruttore «Già effettuato» per pianificati scaduti), `ProjectionRules.swift`, cache iOS |
| 12:05 | collaudatore (Claude Code · Sonnet) | Commissione giro 2 10/10/10/10/10/10; S-73i [x] |
| 01:51 | architetto (Claude Code · Opus) | progetto spese divise e rimborsi (S-80), approvato da Matteo, parcheggiato dopo Sentiero |
| 12:06 | capocantiere (checkpoint) | docs/MoneyTracker.md v3.31 e PDF rigenerato (12:07) |

Prove reali di Matteo (sync due dispositivi, scorciatoie Android) fatte e spuntate.

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build / test / lint | 🟢 | Nessun codice cambiato dopo l'ultima prova (iOS 267/267, Android 370/370 al 28/11) |
| Guardiano notturno | 🟡 | 29/11 09:51: 0 errori, 7 avvisi; verde su main dopo il merge della fix S-50g2 |
| Pagella (misurata) | 🟡 | 94/100 (robustezza 98). Basso solo velocità sito 56 (LCP 4,2 s) |
| Lingue | 🟢 | invariato |
| Ordine e spazio | 🟡 | 25 GB liberi (soglia 35). Avvisi di magazzino.py sulla radice Xcode attesi (struttura permessa da REGOLE-PROGETTO) |
| Grafo | 🟢 | `graphify update .` eseguito |
| Notebook | 🟢 | 6 fonti registrate, allineato |

## Bug

- Risolti: S-73 (Conti e «A conti fatti» diversi dalla Home); S-70h; S-52a; S-73e (fissa «già effettuata» non più riportata a pianificata).
- Aperti: nessun bug. Bassa priorità: S-73h (icona coerente) → Copilot; S-73j (2 test cache) → Copilot.

## Cantiere

- Spostati/rinominati: nessuno.
- Eliminati: solo temporanei (-38 MB in `.cantiere/tmp`, S-54/55-56/70/72/72f/73).
- Magazzino: CATALOGO 54 file. MAPPA aggiornata con S-80.
- Da confermare (Matteo): vedi «Cose che deve fare Matteo».

## Struttura (dal grafo)

- Codice iOS in `MoneyTracker/`, Android in `03_CODICE/bucktrail-android/`. Nuovo file `MoneyTracker/Views/ProjectionRules.swift` (regola previsione fuori dalle View).
- Il progetto S-80 (spese divise) è solo progettato in `.cantiere/progetto-split-rimborsi.md`: nessun codice.

## Domani si riparte così

1. Sessione nuova → «riprendiamo».
2. Progetti già approvati (12:48). Controllare a che punto sono S-71a (Copilot, `feature-import`) e S-80m (Antigravity, `feature-split`): leggere CONSEGNA/DIARIO e `git log` dei due rami.
3. S-71a finito → collaudo diff, poi prompt S-71b → Antigravity.
4. S-80m finito → mostrare a Matteo i mockup in `.cantiere/tmp/s80/mockup/` per l'approvazione (APPROVAZIONI.md).

## Cose che deve fare Matteo

- [ ] Merge di `redesign-sentiero` su `main`: dire sì o no (Sentiero completo e collaudato).
- [ ] S-80 spese divise: dopo Sentiero, parte solo con il suo via libera (progetto approvato in DECISIONI 2026-11-28 · S-80).
- [ ] Pulizia disco: cancellare build Android rigenerabili (~110 MB) e `.gradle`/temporanei SOCIAL (`_out`, `_work`). Dire sì o no. Non verificato.
- [ ] Doppioni: `screenshot-app-iphone/` vs `screenshot-app/`; `social-manuale-versioni/` vs `non-committati-2026-11-18/`. Cosa tenere.
- [ ] NotebookLM: 6 fonti da aggiungere (`.cantiere/PER-MATTEO.md`).
- [ ] Banca (S-60): risposta di Enable Banking e 4 domande al professionista (`.cantiere/PER-MATTEO.md`).
- [ ] Approvazioni: nessuna voce ⏳ in `.cantiere/APPROVAZIONI.md` (trovata solo la legenda).

## Suggerimenti · Rischi

- Il guardiano è 🔴 solo per il beacon CORS del sito in locale: non blocca l'app. Non verificato se il prossimo giro notturno sarà verde.
- Pagella 84/100 solo per il sito (robustezza 32, velocità 56, LCP 4,2 s). Nessun task assegnato: non verificato se entra nel lancio.
- `AGENTS.md` §2 dice ancora «Antigravity sospeso fino al 2026-11-20»: i fatti dicono che lavora. Da aggiornare, non fatto in questo turno.
- `MoneyTracker.xcscheme` locale (`-E2EEnabled YES`): non va committato.
- Tag `checkpoint-2026-11-28-1206` e commit del checkpoint: da fare dal capocantiere.
