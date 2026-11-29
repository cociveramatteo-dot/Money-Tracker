# CONSEGNA — MoneyTracker

- **Ultimo turno:** architetto (Claude Code · Opus) · **2026-11-29 12:33** · ramo `main` (solo file `.cantiere/`, nessun codice)
- **Task:** S-71p (progetto import) + progetti S-81 (valute estere) e S-82 (Archivio)

## Fatto
1. `.cantiere/progetto-s71-import.md`: export v2 completo + import JSON v2/v1 e CSV Bucktrail, anteprima, Aggiungi/Sostituisci, doppioni, Annulla, nessun cambio di schema. ≈ 40 h.
2. `.cantiere/progetto-s81-valute.md`: modello `TransactionFx` 1:1, Frankfurter v1 (BCE) verificata il 2026-11-29 con riserva BCE, cambio provvisorio offline, importo manuale. ≈ 45 h.
3. `.cantiere/progetto-s82-archivio.md`: `ArchiveItem`/`ArchiveFolder`/`Attachment`, Storage Supabase privato con quota, E2E sui file, navigazione senza tab nuova, export PDF+ZIP, scadenze; due fasi (A 66 h, B 39 h) + fase C share extension 19 h.
4. DECISIONI «2026-11-29 · Proposte S-71/S-81/S-82»: ordine S-71 → S-80 → S-81 → S-82 → S-60; una versione di schema per funzione assegnata all'avvio del ramo (S-80 V4, S-81 V5, S-82 V6, S-60 V7).
5. PIANO: S-71 completato, S-81 e S-82 aggiunti (prima voce `[?]` approvazione di Matteo); nota in S-80o per estendere l'import.

## Falle trovate
- Export JSON di oggi incompleto (manca collegamento trasferimenti, ricorrenze, categorie, id conti, colori) → S-71a.
- Elenco valute: HRK abolita dal 2023, simbolo CHF «₣» errato → S-81z (se Matteo vuole).

## Fuori dal commit (lasciato intenzionalmente)
- `MoneyTracker.xcodeproj/xcshareddata/xcschemes/MoneyTracker.xcscheme` (non mio). Nessun push.

## Prossimo
- Matteo: leggere le sezioni «Domande per Matteo» dei tre progetti e approvare (S-71q, poi S-81q, S-82q). Dopo S-71q: S-71a → Copilot.
