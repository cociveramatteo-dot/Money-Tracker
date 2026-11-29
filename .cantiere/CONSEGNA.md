# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 15:32** · ramo `feature-split`
- **Task:** S-80c1 · Android: indice `splits(expenseTransactionId)` NON unico (caso 51, parità iOS)

## Fatto
1. **Indice non unico su `splits(expenseTransactionId)` (parità iOS / caso 51):**
   - `03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/Entities.kt`: `SplitEntity` aggiornato a `Index(value = ["expenseTransactionId"])` (non unico).
   - `03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/Migrations.kt`: `Migration3To4.createStatements` aggiornato da `CREATE UNIQUE INDEX` a `CREATE INDEX IF NOT EXISTS \`index_splits_expenseTransactionId\` ON \`splits\` (\`expenseTransactionId\`)`.
   - `03_CODICE/bucktrail-android/app/schemas/com.bucktrail.android.BucktrailDatabase/4.json`: rigenerato da Room KAPT (`"unique": false`, `createSql` senza `UNIQUE`, `identityHash` aggiornato a `fc373a5cac55a880a1c4fd95d2adeae8`).
   - `03_CODICE/bucktrail-android/app/src/test/java/com/bucktrail/android/data/Migration3To4Test.kt`: rimosso il test di violazione `UNIQUE` e sostituito con inserimento di due righe `splits` sulla stessa spesa (`tx1`), verificando che entrambe vengano accettate (conteggio 2) oltre alla corrispondenza esatta SQL con `4.json`.
   - `.cantiere/progetto-split-rimborsi.md` (§3.2): aggiornata la specifica da «unico» a «non unico (duplicati gestiti dal caso 51, parità con iOS)».
2. **Tre divergenze minori (facoltative):**
   - **Corretta (banale):** `03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/domain/SplitMath.kt` (`SplitParticipantCodec.decode`): aggiunta validazione regex canonica `8-4-4-4-12` (`canonicalUuidPattern`) prima di `UUID.fromString`, così gli UUID malformati (es. `1-2-3-4-5`) vengono rifiutati come su iOS.
   - **Lasciate annotate (non banali):**
     1. `SplitMath.kt:258` (`Currency.getInstance(code).defaultFractionDigits`): diverge da `NumberFormatter` iOS/CLDR su pochissime valute secondarie (es. IQD); replicare la tabella CLDR di Apple senza introdurre dipendenze o divergenze da ISO 4217 non è banale.
     2. `SplitIndex.kt:281` (`normalizePersonName`): usa `Normalizer.NFD` + `lowercase(Locale.ROOT)` anziché Unicode case-folding completo (es. `ß` → `ss`), perché `android.icu` non è disponibile nei test unitari JVM puri senza aggiungere ICU4J.

## Verifiche
- `cd 03_CODICE/bucktrail-android && ANDROID_HOME=/Users/matteo/Library/Android/sdk ./gradlew assembleDebug lintDebug testDebugUnitTest --rerun`: **`BUILD SUCCESSFUL`** — **380 test in 67 suite**, 0 falliti, 0 errori, 0 saltati.
- `git diff --check` pulito; nessun file iOS, nessuna UI Android, nessun file sync né altro test toccato.

## Aperto / Prossimo
- Collaudo diff di **S-80c1** (insieme o dopo S-80g), poi **S-80h** (Android consumatori) o **S-80d** (SQL Supabase + server finto).
