# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 15:02** · ramo `feature-split`
- **Task:** S-80c · Android logica + Room

## Fatto
1. **`03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/domain/SplitMath.kt`** e **`SplitIndex.kt`** — traduzione 1:1 di `MoneyTracker/Splits/*.swift`:
   - `BigDecimal` ovunque, zero `Double`, tutti i confronti numerici tramite `compareTo`/`signum`, `floor_u` tramite `divide(n, scale, RoundingMode.DOWN)`;
   - spareggio UUID sempre tramite `toString()` (mai `UUID.compareTo`), verificato esplicitamente con test dedicato su `7fffffff-…` vs `80000000-…`;
   - insieme unico `usedMoneyTransactionIds` creato in `SplitIndex.build` e condiviso tra tutti gli split nell'ordine stabile `(createdAt, id.toString())` (S-80a1);
   - resto sotto l'unità con `!includeMe` lasciato su `M` (V30), codec `SplitParticipantCodec` tollerante (chiavi ordinate, `BigDecimal` come stringa, decodifica numerica dal lessema raw senza `Double`, limiti 50 partecipanti / 64 KiB).
2. **Entità Room, adattatori e schema v4**:
   - `data/Entities.kt`: `SplitEntity` (`splits`, indice unico `expenseTransactionId`, nessuna FK, factory `fromParticipants` via `SplitParticipantCodec.encode`), `SplitPaymentEntity` (`split_payments`, indice `splitId`, `amount: String` decimale esatto, nessuna FK) e adattatori `toSplitTxSnapshot()` / `toSnapshot()`.
   - `BucktrailDatabase.kt`: versione `3 → 4` con `SplitEntity` e `SplitPaymentEntity`; generato e tracciato `app/schemas/com.bucktrail.android.BucktrailDatabase/4.json`.
   - `data/Dao.kt`: CRUD/query per `splits` e `split_payments`, e `clearLocalData()` aggiornato per eliminare anche `split_payments` e `splits` (copre sia logout `RoomLocalStore.clear()` sia reset demo `replaceWithDemo()`).
   - `data/Migrations.kt` e `BucktrailApplication.kt`: `Migration3To4` solo additiva (`CREATE TABLE`/`CREATE INDEX`), registrata sia su `database` sia su `demoDatabase`.
3. **Vettori condivisi e test**:
   - `app/src/test/resources/split-vectors.json`: copia byte-per-byte di `MoneyTrackerTests/Fixtures/split-vectors.json` (30 vettori V01–V30, `cmp` 0 differenze, SHA-256 `c99c8f26b40989dec80b1d78681a1277661318c7e217728b3b77c37b5a8491a7`).
   - `domain/SplitMathTest.kt`: esegue tutti i 30 vettori condivisi, riscontro esatto mockup S-80m, codec, limite 50/51, spareggio UUID unsigned, adattatori Room e 1000 casi di proprietà a seme fisso (I2 non tautologico, I3, I4, I7, I9).
   - `data/Migration3To4Test.kt` (JVM + SQLite JDBC reale): carica `schemas/3.json`, popola tutte le 6 tabelle v3, esegue `Migration3To4.run`, verifica conteggi e importi 100% identici prima/dopo, corrispondenza esatta SQL con `schemas/4.json`, vincolo `UNIQUE(expenseTransactionId)` e pulizia delle nuove tabelle.
   - `androidTest/.../data/Migration3To4InstrumentedTest.kt` (`MigrationTestHelper` Room, `androidx.room:room-testing:2.7.2` in `app/build.gradle.kts`): migrazione validata 3→4 contro `4.json`, persistenza DAO e `clearLocalData()`.

## Verifiche
- `ANDROID_HOME=~/Library/Android/sdk ./gradlew assembleDebug lintDebug testDebugUnitTest compileDebugAndroidTestKotlin` → **BUILD SUCCESSFUL**, **380 test JVM in 67 suite** (`failures=0, errors=0, skipped=0`), 0 nuovi warning.
- `cmp MoneyTrackerTests/Fixtures/split-vectors.json 03_CODICE/bucktrail-android/app/src/test/resources/split-vectors.json` → exit 0 (identici).
- Nessuna UI, nessuna sync, nessun test esistente modificato.

## Note per i prossimi task
- `Migration3To4InstrumentedTest` (`MigrationTestHelper`) è compilato e verificato con `compileDebugAndroidTestKotlin` (non eseguito su emulatore in questo turno perché il gate richiesto era `assembleDebug lintDebug testDebugUnitTest`; eseguibile in S-80s o su emulatore).
- Nota per **S-80f** (Android sync): `splits(expenseTransactionId)` ha indice `UNIQUE` come da progetto §3.2; in fase di pull S-80f dovrà gestire eventuali conflitti duplicati remoti (caso 51) scegliendo il più vecchio `(createdAt, id)` o allineando la strategia di persistenza.

## Prossimo
- Collaudo indipendente di **S-80c**, poi **S-80d** (SQL Supabase → architetto Claude Opus + `fake-supabase.py` → Antigravity).
