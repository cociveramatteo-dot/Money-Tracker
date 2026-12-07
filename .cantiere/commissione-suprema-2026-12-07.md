# Commissione Suprema — redesign-sentiero — 2026-12-07 (notte)

Perimetro: diff `checkpoint-2026-12-07-0212..HEAD` (S-83n4 di Codex, riunione, S-83n5 e correzioni della commissione), letto per intero dal capocantiere (Claude Code · Opus). Nessuna stringa visibile cambiata, nessun segreto.

## Primo giro
| Giudice | Voto | Motivo |
|---|---|---|
| Sicurezza & integrità dati | 10 | nessun dato sensibile nuovo; filtro testo sensibile prima della scrittura |
| Pulizia & architettura | 10 | compattazione spostata nello store iOS, stessa forma su Android |
| Logica & matematica | 10 | contatori da baseline + righe vive, ordine (at,id), tetto 200 ID con contatori invariati |
| Performance & fluidità | 10 | lettura payload solo al controllo di idempotenza, lista limitata a 200 |
| Bug & robustezza | 8 | Android: `Json.parseToJsonElement`/`jsonArray`/`getValue` lanciano su payload malformato e `write` cattura solo `IOException`/corruzione → possibile crash; migrazione legacy con `!!` e `toLong` senza difese; iOS: `normalizeEvidenceLimit` che fallisce in apertura rende la memoria indisponibile |
| Lingua & coerenza i18n/UX | 10 | nessuna stringa toccata |

## Correzioni
1. Android `MemoryService.kt`: `parsePayload` con `runCatching`, `compactedEvents` e `baseline` con cast sicuri (`as?`, `contentOrNull`, `longOrNull`).
2. Android migrazione `evidence_payload_v1`: righe `compacted:*`/`baseline:*` malformate scartate.
3. iOS `MemoryStore.swift`: `try? normalizeEvidenceLimit()` (riprovata alla prossima apertura).
4. Test nuovo Android `malformedPayloadAndLegacyRowsNeverBreakTheGraph`.

## Secondo giro: 6×10/10
Verifiche: iOS `MoneyTrackerTests` 669/669 seriale (escluso `storeKitSessionEndToEnd`); Android `assembleDebug lintDebug testDebugUnitTest` verdi, 665 test, 3 saltati (al primo lancio, in parallelo con la suite iOS, `BankNotificationEngineTest.deterministicFuzzRunsUnder50MsPerMessageWithoutCrashing` aveva superato la soglia di tempo: ripetuto a macchina libera, verde).
