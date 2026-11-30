package com.bucktrail.android.data.importer

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.BudgetEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.GoalEntity
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.RecurringRuleEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.PrettyJson
import com.bucktrail.android.domain.importer.ImportConflictResolution
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlanner
import com.bucktrail.android.sync.Snapshot
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit

/**
 * S-71s2 · Backup e diario scritti un pezzo alla volta: stesso testo di prima, diario leggero (id + impronta
 * dei movimenti creati), lettura del diario nel formato vecchio, avviso quando il diario non si può scrivere.
 */
class ImportStreamingS71s2Test {
    private lateinit var tempDir: File

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("bucktrail-import-s71s2").toFile()
    }

    @After
    fun tearDown() {
        tempDir.walkBottomUp().forEach { it.setWritable(true); it.delete() }
    }

    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")) { "Fixture mancante: $name" }.use { it.readBytes() }

    private val v2Fixtures = listOf(
        "backup-v2-full.json",
        "backup-v2-android-dropnull-rule.json",
        "backup-v2-conflicts-and-duplicates.json",
        "backup-v2-demo-roundtrip.json",
        "backup-v2-precision-amounts.json",
        "backup-v2-recurring-with-occurrences.json",
        "backup-v2-orphan-transfer.json",
        "backup-v2-invalid-rows.json",
    )

    private fun loaded(name: String): Pair<InMemoryImportStore, ImportApplier> = runBlocking {
        val store = InMemoryImportStore()
        val applier = ImportApplier(store, ImportBackupStorage(File(tempDir, "load-$name")), NoopSyncCoordinator())
        val file = ImportReader.read(fixture(name), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(
            file, applier.snapshotApp(null, "EUR"),
            ImportOptions(mode = ImportMode.REPLACE, conflictResolution = ImportConflictResolution.USE_FILE, importPossibleDuplicates = true),
            ZoneOffset.UTC,
        )
        applier.apply(plan, userEmail = file.userEmail, currencyCode = file.currencyCode ?: "EUR")
        store to applier
    }

    @Test
    fun streamingExportIsByteIdenticalToPreviousSerializerOnAllV2Vectors() = runBlocking {
        val exportedAt = Instant.parse("2026-11-30T03:00:00Z")
        for (name in v2Fixtures) {
            val raw = loaded(name).first.readSnapshot()
            for (email in listOf(null, "a/b\"c@x.it")) {
                val reference = LegacyJsonExport.buildV2(raw, exportedAt, email, "EUR")
                val built = JsonExport.buildV2(raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules, exportedAt, email, "EUR")
                val streamed = StringBuilder().also {
                    JsonExport.writeV2(it, raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules, exportedAt, email, "EUR")
                }.toString()
                assertEquals("$name: buildV2 diverso dal formato precedente", reference, built)
                assertEquals("$name: writeV2 diverso dal formato precedente", reference, streamed)
            }
        }
    }

    @Test
    fun streamingExportHandlesSpecialCharactersAndEmptyLists() {
        val exportedAt = Instant.parse("2026-11-30T03:00:00Z")
        val account = AccountEntity(id = "a1b2c3d4-0000-4000-8000-000000000001", name = "Conto \"€\" / ünï \\ 🌲", type = "Conto Bancario", initialBalanceCents = -1_050, createdAt = 0L)
        val tx = TransactionEntity(
            id = "a1b2c3d4-0000-4000-8000-000000000002", accountId = account.id, name = "Riga\nnuova\tTab\u0001\u000C\b\r", amountCents = 12_345_678,
            type = "Uscita", category = "Casa", categoryIcon = "house", date = 1_700_000_000_123L, createdAt = 1_700_000_000_999L, notes = "日本語 · 中文",
        )
        val raw = ImportRawStoreSnapshot(listOf(account), emptyList(), listOf(tx), emptyList(), emptyList(), emptyList())
        val reference = LegacyJsonExport.buildV2(raw, exportedAt, null, "JPY")
        val streamed = StringBuilder().also {
            JsonExport.writeV2(it, raw.accounts, raw.transactions, raw.budgets, raw.goals, raw.categories, raw.recurringRules, exportedAt, null, "JPY")
        }.toString()
        assertEquals(reference, streamed)
        val empty = ImportRawStoreSnapshot(emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), emptyList())
        assertEquals(
            LegacyJsonExport.buildV2(empty, exportedAt, null, "EUR"),
            JsonExport.buildV2(emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), exportedAt, null, "EUR"),
        )
    }

    @Test
    fun automaticBackupFileMatchesBuildV2AndLeavesNoTemporaryFiles() = runBlocking {
        val (store, _) = loaded("backup-v2-full.json")
        val storage = ImportBackupStorage(File(tempDir, "backup-check"))
        val applier = ImportApplier(store, storage, NoopSyncCoordinator())
        val before = store.readSnapshot()
        val now = Instant.parse("2026-11-30T03:10:00Z")
        val file = ImportReader.read(fixture("backup-v2-precision-amounts.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val result = applier.apply(plan, userEmail = "m@x.it", currencyCode = "EUR", now = now)
        val expected = JsonExport.buildV2(before.accounts, before.transactions, before.budgets, before.goals, before.categories, before.recurringRules, now, "m@x.it", "EUR")
        assertEquals(expected, String(storage.readBackupData(result.backupFileName!!), Charsets.UTF_8))
        val leftovers = (storage.backupsDirectory.listFiles().orEmpty().toList() + storage.baseDirectory.listFiles().orEmpty().toList()).filter { it.name.startsWith(".tmp-") }
        assertTrue("file temporanei rimasti: $leftovers", leftovers.isEmpty())
    }

    @Test
    fun journalStoresOnlyIdsAndDigestsForCreatedTransactionsAndUndoStillWorks() = runBlocking {
        val store = InMemoryImportStore()
        val storage = ImportBackupStorage(File(tempDir, "light"))
        val applier = ImportApplier(store, storage, NoopSyncCoordinator())
        val t0 = Instant.parse("2026-11-30T03:20:00Z")
        val file = ImportReader.read(fixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val result = applier.apply(plan, userEmail = null, currencyCode = "EUR", now = t0)
        val created = result.counts.created.transactions
        assertTrue(created > 0)

        val root = Json.parseToJsonElement(storage.journalFile.readText()).jsonObject
        assertEquals(ImportJournal.CURRENT_VERSION, root.getValue("version").toString().toInt())
        assertEquals(0, root.getValue("importedTransactions").jsonArray.size)
        assertEquals(created, root.getValue("createdTransactionIds").jsonArray.size)
        assertEquals(created, root.getValue("createdTransactionDigests").jsonArray.size)
        val decoded = storage.loadJournal()!!
        assertEquals(result.journal, decoded)

        assertEquals(0, applier.inspectUndo(t0.plusSeconds(5))!!.modifiedImportedTransactionsCount)
        val target = store.readSnapshot().transactions.first()
        store.replaceTransaction(target.copy(amountCents = target.amountCents + 1))
        assertEquals(1, applier.inspectUndo(t0.plusSeconds(6))!!.modifiedImportedTransactionsCount)

        val undone = applier.undoLastImport(now = t0.plusSeconds(10), zone = ZoneOffset.UTC)
        assertEquals(created, undone.counts.deleted.transactions)
        assertTrue(store.readSnapshot().transactions.isEmpty())
        assertNull(storage.loadJournal())
    }

    @Test
    fun legacyVersion1JournalIsStillReadAndUndone() = runBlocking {
        val store = InMemoryImportStore()
        val storage = ImportBackupStorage(File(tempDir, "legacy"))
        val applier = ImportApplier(store, storage, NoopSyncCoordinator())
        val t0 = Instant.parse("2026-11-30T03:30:00Z")
        val file = ImportReader.read(fixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val journal = applier.apply(plan, userEmail = null, currencyCode = "EUR", now = t0).journal!!

        // Diario come lo scriveva la versione precedente: version 1, creati interi in importedTransactions, niente impronte.
        val raw = store.readSnapshot()
        val records = raw.transactions.map { tx ->
            ImportJournal.TransactionRecord(
                id = java.util.UUID.fromString(tx.id), name = tx.name, amount = Amounts.fromCents(tx.amountCents), type = tx.type,
                category = tx.category, categoryIcon = tx.categoryIcon, date = Instant.ofEpochMilli(tx.date), isDone = tx.isDone,
                isFixed = tx.isFixed, isTransfer = tx.isTransfer, transferGroupId = tx.transferGroupId.uppercase(), notes = tx.notes,
                recurringFrequency = tx.recurringFrequency, templateId = tx.templateId.uppercase(),
                accountId = tx.accountId?.let(java.util.UUID::fromString), createdAt = Instant.ofEpochMilli(tx.createdAt),
            )
        }
        val legacy = journal.copy(version = 1, importedTransactions = records, createdTransactionDigests = emptyList())
        val legacyJson = Json.parseToJsonElement(ImportJournalCodec.encode(legacy)).jsonObject
        assertTrue(legacyJson.containsKey("createdTransactionDigests"))
        storage.journalFile.writeText(JsonObject(legacyJson - "createdTransactionDigests").toString())

        val loadedJournal = assertNotNullJournal(storage.loadJournal())
        assertEquals(1, loadedJournal.version)
        assertEquals(records.size, loadedJournal.importedTransactions.size)
        assertTrue(loadedJournal.createdTransactionDigests.isEmpty())
        assertEquals(0, applier.inspectUndo(t0.plusSeconds(5))!!.modifiedImportedTransactionsCount)
        val target = raw.transactions.first()
        store.replaceTransaction(target.copy(name = target.name + " (modificato)"))
        assertEquals(1, applier.inspectUndo(t0.plusSeconds(6))!!.modifiedImportedTransactionsCount)

        applier.undoLastImport(now = t0.plusSeconds(10), zone = ZoneOffset.UTC)
        assertTrue(store.readSnapshot().transactions.isEmpty())
    }

    @Test
    fun journalWriteFailureKeepsImportAndReportsNoUndo() = runBlocking {
        val store = InMemoryImportStore()
        val storage = ImportBackupStorage(File(tempDir, "journal-fail"))
        val applier = ImportApplier(store, storage, NoopSyncCoordinator())
        // Una cartella non vuota al posto di journal.json: il rename atomico del diario fallisce (IOException).
        File(storage.journalFile, "blocco").apply { parentFile!!.mkdirs(); writeText("x") }
        val file = ImportReader.read(fixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        val result = applier.apply(plan, userEmail = null, currencyCode = "EUR")
        assertNull("senza diario il risultato deve dirlo (journal = null)", result.journal)
        assertTrue(result.counts.hasAnyChanges)
        assertNotNull(result.backupFileName)
        assertFalse(store.readSnapshot().transactions.isEmpty())
        assertNull(applier.inspectUndo())
        val leftovers = storage.baseDirectory.listFiles().orEmpty().filter { it.name.startsWith(".tmp-") }
        assertTrue("file temporanei rimasti: $leftovers", leftovers.isEmpty())
    }

    @Test
    fun backupFailingMidWriteLeavesNoBackupNorTemporaryFile() {
        val storage = ImportBackupStorage(File(tempDir, "mid-fail"))
        var failed = false
        try {
            storage.writeAutomaticBackup(now = Instant.parse("2026-11-30T05:00:00Z"), estimatedBytes = 10L) { out ->
                out.write("{\n  \"accounts\" : [")
                out.flush()
                throw java.io.IOException("disco pieno a metà")
            }
        } catch (_: ImportApplyError) {
            failed = true
        }
        assertTrue(failed)
        val files = storage.backupsDirectory.listFiles().orEmpty().toList() + storage.baseDirectory.listFiles().orEmpty().filter { it.isFile }
        assertTrue("nessun backup né file temporaneo dopo un errore a metà: $files", files.isEmpty())
    }

    @Test
    fun transactionDigestIsDeterministicAcrossLocales() {
        val snap = com.bucktrail.android.domain.importer.ImportTransactionSnapshot(
            id = java.util.UUID.randomUUID(), name = "Caffè ☕", amount = java.math.BigDecimal("1234.50"), type = "Uscita",
            date = Instant.ofEpochMilli(1_700_000_000_123L), accountId = java.util.UUID.randomUUID(), createdAt = Instant.EPOCH,
        )
        val default = java.util.Locale.getDefault()
        try {
            val reference = ImportJournal.transactionDigest(snap)
            for (tag in listOf("ar-EG", "tr-TR", "hi-IN", "fa-IR")) {
                java.util.Locale.setDefault(java.util.Locale.forLanguageTag(tag))
                assertEquals(tag, reference, ImportJournal.transactionDigest(snap))
            }
            assertEquals(16, reference.length)
            assertEquals(reference, ImportJournal.transactionDigest(snap.copy(amount = java.math.BigDecimal("1234.5000"))))
            assertFalse(reference == ImportJournal.transactionDigest(snap.copy(notes = "x")))
            assertFalse(reference == ImportJournal.transactionDigest(snap.copy(date = Instant.ofEpochMilli(1_700_000_001_123L))))
        } finally {
            java.util.Locale.setDefault(default)
        }
    }

    // ---- Stress (si accende con S71S_STRESS=1; S71S_COUNT movimenti, predefinito il limite di righe meno i 3 conti; misure con prefisso S71S2) ----

    /**
     * Solo il percorso dell'app (niente export in memoria fatto dal test): Aggiungi → Annulla, poi Sostituisci con
     * [count] movimenti già presenti (backup grande scritto a pezzi) → Annulla Sostituisci.
     */
    @Test
    fun stressAppPathAddUndoReplaceUndoS71s2() = runBlocking {
        org.junit.Assume.assumeTrue(System.getenv("S71S_STRESS") == "1")
        val count = System.getenv("S71S_COUNT")?.toIntOrNull() ?: (com.bucktrail.android.domain.importer.ImportLimits.MAX_TOTAL_ROWS - 3)
        val rt = Runtime.getRuntime()
        val peak = java.util.concurrent.atomic.AtomicLong(0L)
        val sampler = Thread {
            try {
                while (true) {
                    peak.accumulateAndGet((rt.totalMemory() - rt.freeMemory()) / 1_048_576, ::maxOf)
                    Thread.sleep(20)
                }
            } catch (_: InterruptedException) {}
        }.apply { isDaemon = true; start() }
        suspend fun <T> step(label: String, body: suspend () -> T): T {
            System.gc(); peak.set(0L)
            val t0 = System.nanoTime()
            val value = body()
            println("S71S2 $label ($count): ${"%.2f".format((System.nanoTime() - t0) / 1e9)} s, picco heap ${peak.get()} MB (max ${rt.maxMemory() / 1_048_576} MB)")
            return value
        }
        try {
            val store = InMemoryImportStore()
            val storage = ImportBackupStorage(File(tempDir, "stress"), diskSpaceProvider = { 50_000_000_000L })
            val applier = ImportApplier(store, storage, NoopSyncCoordinator())

            val added = step("applica Aggiungi") { applyGenerated(applier, count) }
            assertEquals(count, added)
            println("S71S2 diario dopo Aggiungi ($count): ${storage.journalFile.length()} byte")
            assertNotNull(applier.inspectUndo())
            val undoneAdd = step("Annulla Aggiungi") { applier.undoLastImport(zone = ZoneOffset.UTC) }
            assertEquals(count, undoneAdd.counts.deleted.transactions)
            assertTrue(store.readSnapshot().transactions.isEmpty())

            assertEquals(count, applyGenerated(applier, count))
            val replaced = step("applica Sostituisci") { replaceWithSmallFixture(applier) }
            println("S71S2 backup prima del Sostituisci ($count): ${storage.backupFile(replaced)!!.length()} byte")
            try {
                val undone = step("Annulla Sostituisci") { applier.undoLastImport(zone = ZoneOffset.UTC) }
                assertEquals(count, undone.counts.created.transactions)
            } catch (e: OutOfMemoryError) {
                println("S71S2 Annulla Sostituisci ($count): memoria esaurita (lettura del backup, vedi task successivo)")
                throw e
            }
        } finally {
            sampler.interrupt()
        }
    }

    /** File compatto con [count] movimenti su 3 conti, letto, pianificato e applicato in Aggiungi; restituisce i creati. */
    private suspend fun applyGenerated(applier: ImportApplier, count: Int): Int {
        fun id(prefix: String, i: Int) = "$prefix-0000-4000-8000-" + "%012X".format(i)
        val sb = StringBuilder(count * 230)
        sb.append("""{"formatVersion":2,"app":"Bucktrail","platform":"android","exportedAt":"2026-11-29T10:00:00Z","currencyCode":"EUR","categories":[],"budgets":[],"goals":[],"recurringRules":[],"accounts":[""")
        for (a in 0 until 3) {
            if (a > 0) sb.append(',')
            sb.append("""{"id":"${id("A7100000", a)}","name":"Conto $a","type":"Conto Bancario","initialBalance":1000,"sortOrder":$a,"createdAt":"2016-01-01T00:00:00Z"}""")
        }
        sb.append("""],"transactions":[""")
        for (i in 0 until count) {
            if (i > 0) sb.append(',')
            val cents = 100 + (i * 37) % 99_900
            val date = Instant.ofEpochSecond(1_451_606_400L + i * 1_650L).toString()
            sb.append("""{"id":"${id("B7100000", i)}","name":"Movimento $i","amount":${cents / 100}.${"%02d".format(cents % 100)},"type":"Uscita","date":"$date","category":"Casa","accountId":"${id("A7100000", i % 3)}"}""")
        }
        sb.append("]}")
        val file = ImportReader.read(sb.toString().toByteArray(Charsets.UTF_8), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(file, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.ADD), ZoneOffset.UTC)
        return applier.apply(plan, userEmail = null, currencyCode = "EUR").counts.created.transactions
    }

    private suspend fun replaceWithSmallFixture(applier: ImportApplier): String {
        val small = ImportReader.read(fixture("backup-v2-full.json"), ZoneOffset.UTC)
        val plan = ImportPlanner.plan(small, applier.snapshotApp(null, "EUR"), ImportOptions(mode = ImportMode.REPLACE), ZoneOffset.UTC)
        return applier.apply(plan, userEmail = null, currencyCode = "EUR").backupFileName!!
    }

    private fun assertNotNullJournal(journal: ImportJournal?): ImportJournal {
        assertNotNull(journal)
        return journal!!
    }

    // ---- Riferimento congelato: serializzatore v2 com'era prima di S-71s2 (stringhe annidate in memoria) ----

    private object LegacyJsonExport {
        private fun iso(millis: Long) = Instant.ofEpochMilli(millis).truncatedTo(ChronoUnit.SECONDS).toString()
        private fun money(cents: Long) = PrettyJson.Num(Amounts.fromCents(cents).stripTrailingZeros().toPlainString())
        private fun id(raw: String) = raw.uppercase()

        fun buildV2(raw: ImportRawStoreSnapshot, exportedAt: Instant, userEmail: String?, currencyCode: String): String {
            val orderedAccounts = raw.accounts.sortedWith(compareBy<AccountEntity> { it.createdAt }.thenBy { it.id })
            val names = orderedAccounts.associate { it.id to it.name }
            fun Map<String, Any?>.dropNull() = filterValues { it != null }
            val root = mutableMapOf<String, Any?>(
                "exportedAt" to exportedAt.truncatedTo(ChronoUnit.SECONDS).toString(),
                "userEmail" to userEmail,
                "accounts" to orderedAccounts.mapIndexed { index, account ->
                    mutableMapOf<String, Any?>(
                        "id" to id(account.id), "name" to account.name, "type" to account.type,
                        "initialBalance" to money(account.initialBalanceCents), "isArchived" to account.isArchived,
                        "isExcludedFromTotal" to account.isExcludedFromTotal, "createdAt" to iso(account.createdAt),
                        "colorHex" to account.colorHex, "sortOrder" to PrettyJson.Num("$index"),
                    ).dropNull()
                },
                "transactions" to raw.transactions.map { t ->
                    mutableMapOf<String, Any?>(
                        "id" to id(t.id), "name" to t.name, "type" to t.type, "category" to t.category, "notes" to t.notes,
                        "amount" to money(t.amountCents), "date" to iso(t.date), "createdAt" to iso(t.createdAt), "isDone" to t.isDone,
                        "isFixed" to t.isFixed, "isTransfer" to t.isTransfer, "accountName" to t.accountId?.let { names[it] },
                        "accountId" to t.accountId?.let(::id), "categoryIcon" to t.categoryIcon,
                        "transferGroupId" to t.transferGroupId.uppercase(), "recurringFrequency" to t.recurringFrequency,
                        "templateId" to t.templateId.uppercase(),
                    ).dropNull()
                },
                "budgets" to raw.budgets.map { b ->
                    mutableMapOf<String, Any?>(
                        "id" to id(b.id), "category" to b.category, "monthlyLimit" to money(b.monthlyLimitCents),
                        "month" to PrettyJson.Num("${b.month}"), "year" to PrettyJson.Num("${b.year}"),
                        "accountName" to b.accountId?.let { names[it] }, "accountId" to b.accountId?.let(::id),
                        "categoryIcon" to b.categoryIcon, "createdAt" to iso(b.createdAt),
                    ).dropNull()
                },
                "goals" to raw.goals.map { g ->
                    mutableMapOf<String, Any?>(
                        "id" to id(g.id), "name" to g.name, "targetAmount" to money(g.targetCents), "currentAmount" to money(g.currentCents),
                        "deadline" to g.deadline?.let(::iso), "isCompleted" to g.isCompleted, "emoji" to g.emoji, "createdAt" to iso(g.createdAt),
                    ).dropNull()
                },
                "formatVersion" to PrettyJson.Num("2"),
                "app" to "Bucktrail",
                "platform" to "android",
                "currencyCode" to currencyCode,
                "categories" to raw.categories.map { c ->
                    mapOf(
                        "id" to id(c.id), "name" to c.name, "icon" to c.icon, "isDefault" to c.isDefault,
                        "sortOrder" to PrettyJson.Num("${c.sortOrder}"), "createdAt" to iso(c.createdAt),
                    )
                },
                "recurringRules" to raw.recurringRules.map { r ->
                    mapOf(
                        "id" to id(r.id), "name" to r.name, "type" to r.type, "category" to r.category, "categoryIcon" to r.categoryIcon,
                        "notes" to r.notes, "amount" to Amounts.fromCents(r.amountCents).stripTrailingZeros().toPlainString(),
                        "isFixed" to r.isFixed, "accountId" to r.accountId?.let(::id), "frequency" to r.frequency,
                        "startDate" to iso(r.startDate), "endDate" to r.endDate?.let(::iso), "exceptionsJSON" to r.exceptionsJson,
                        "materializedThrough" to r.materializedThrough?.let(::iso), "createdAt" to iso(r.createdAt),
                    ).dropNull()
                },
            )
            return write(root.dropNull())
        }

        /** PrettyJson.write prima di S-71s2, copiato senza modifiche. */
        fun write(value: Any?, indent: Int = 0): String = when (value) {
            null -> "null"
            is Boolean -> value.toString()
            is PrettyJson.Num -> value.text
            is String -> quote(value)
            is Map<*, *> -> if (value.isEmpty()) "{\n${"  ".repeat(indent)}}" else {
                val pad = "  ".repeat(indent + 1)
                value.entries.sortedBy { it.key as String }.joinToString(",\n", "{\n", "\n${"  ".repeat(indent)}}") { "$pad${quote(it.key as String)} : ${write(it.value, indent + 1)}" }
            }
            is List<*> -> if (value.isEmpty()) "[\n${"  ".repeat(indent)}]" else {
                val pad = "  ".repeat(indent + 1)
                value.joinToString(",\n", "[\n", "\n${"  ".repeat(indent)}]") { "$pad${write(it, indent + 1)}" }
            }
            else -> quote(value.toString())
        }

        private fun quote(s: String): String {
            val sb = StringBuilder("\"")
            for (ch in s) when (ch) {
                '"' -> sb.append("\\\"")
                '\\' -> sb.append("\\\\")
                '/' -> sb.append("\\/")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                '\b' -> sb.append("\\b")
                '\u000C' -> sb.append("\\f")
                else -> if (ch < ' ') sb.append(String.format("\\u%04x", ch.code)) else sb.append(ch)
            }
            return sb.append('"').toString()
        }
    }

    // ---- Fakes ----

    private class NoopSyncCoordinator : ImportSyncCoordinator {
        override fun checkEligibility() {}
        override val isSyncInProgress: Boolean = false
        override fun pauseSync() {}
        override fun resumeSync(hasLocalChanges: Boolean, postApplySnapshot: Snapshot?) {}
    }

    /** Archivio in memoria con transazione «tutto o niente» (copia di lavoro confermata solo se il blocco riesce). */
    private class InMemoryImportStore : ImportDatabaseStore {
        private var data = Tables()

        private data class Tables(
            val accounts: LinkedHashMap<String, AccountEntity> = LinkedHashMap(),
            val categories: LinkedHashMap<String, CategoryEntity> = LinkedHashMap(),
            val transactions: LinkedHashMap<String, TransactionEntity> = LinkedHashMap(),
            val rules: LinkedHashMap<String, RecurringRuleEntity> = LinkedHashMap(),
            val budgets: LinkedHashMap<String, BudgetEntity> = LinkedHashMap(),
            val goals: LinkedHashMap<String, GoalEntity> = LinkedHashMap(),
        ) {
            fun copy() = Tables(LinkedHashMap(accounts), LinkedHashMap(categories), LinkedHashMap(transactions), LinkedHashMap(rules), LinkedHashMap(budgets), LinkedHashMap(goals))
            fun snapshot() = ImportRawStoreSnapshot(
                accounts.values.toList(), categories.values.toList(), transactions.values.toList(),
                rules.values.toList(), budgets.values.toList(), goals.values.toList(),
            )
        }

        fun replaceTransaction(tx: TransactionEntity) {
            data.transactions[tx.id] = tx
        }

        override suspend fun readSnapshot(): ImportRawStoreSnapshot = data.snapshot()

        override suspend fun <T> runInTransaction(block: suspend (ImportStoreSession) -> T): T {
            val work = data.copy()
            val session = object : ImportStoreSession {
                override suspend fun readSnapshot() = work.snapshot()
                override suspend fun upsertAccounts(accounts: List<AccountEntity>) { accounts.forEach { work.accounts[it.id] = it } }
                override suspend fun upsertCategories(categories: List<CategoryEntity>) { categories.forEach { work.categories[it.id] = it } }
                override suspend fun upsertRules(rules: List<RecurringRuleEntity>) { rules.forEach { work.rules[it.id] = it } }
                override suspend fun upsertTransactions(transactions: List<TransactionEntity>) { transactions.forEach { work.transactions[it.id] = it } }
                override suspend fun upsertBudgets(budgets: List<BudgetEntity>) { budgets.forEach { work.budgets[it.id] = it } }
                override suspend fun upsertGoals(goals: List<GoalEntity>) { goals.forEach { work.goals[it.id] = it } }
                override suspend fun deleteTransactions(ids: List<String>) { ids.forEach { work.transactions.remove(it) } }
                override suspend fun deleteBudgets(ids: List<String>) { ids.forEach { work.budgets.remove(it) } }
                override suspend fun deleteGoals(ids: List<String>) { ids.forEach { work.goals.remove(it) } }
                override suspend fun deleteRules(ids: List<String>) { ids.forEach { work.rules.remove(it) } }
                override suspend fun deleteCategories(ids: List<String>) { ids.forEach { work.categories.remove(it) } }
                override suspend fun deleteAccounts(ids: List<String>) { ids.forEach { work.accounts.remove(it) } }
                override suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>) {
                    val set = accountIds.toSet()
                    work.transactions.replaceAll { _, tx -> if (tx.accountId in set) tx.copy(accountId = null) else tx }
                }
                override suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>) {
                    val set = accountIds.toSet()
                    work.budgets.replaceAll { _, b -> if (b.accountId in set) b.copy(accountId = null) else b }
                }
            }
            val result = block(session)
            data = work
            return result
        }
    }
}
