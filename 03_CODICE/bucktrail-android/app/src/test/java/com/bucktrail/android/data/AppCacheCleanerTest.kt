package com.bucktrail.android.data

import com.bucktrail.android.domain.CsvExport
import com.bucktrail.android.domain.PdfReport
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.nio.file.Files
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory

class AppCacheCleanerTest {

    private fun makeTempSandbox(): File =
        Files.createTempDirectory("s93b-android-test-").toFile()

    @Test
    fun calculatesAndCleansCacheAndExternalCacheDirectories() {
        val sandbox = makeTempSandbox()
        try {
            val cacheDir = File(sandbox, "cache").apply { mkdirs() }
            val exportsDir = File(cacheDir, "exports").apply { mkdirs() }
            val extCacheDir = File(sandbox, "external_cache").apply { mkdirs() }
            val thumbsDir = File(extCacheDir, "thumbs/sub").apply { mkdirs() }

            val pdf = File(exportsDir, "report_2026_12.pdf").apply { writeBytes(ByteArray(120_000) { 1 }) }
            val csv = File(exportsDir, "transazioni.csv").apply { writeBytes(ByteArray(15_000) { 2 }) }
            val thumb = File(thumbsDir, "mini.webp").apply { writeBytes(ByteArray(35_000) { 3 }) }

            val cleaner = AppCacheCleaner(listOf(cacheDir, extCacheDir))
            assertEquals(170_000L, cleaner.calculateSizeBlocking())

            val result = cleaner.cleanBlocking()
            assertEquals(170_000L, result.freedBytes)
            assertEquals(0L, result.remainingBytes)
            assertEquals(0L, cleaner.calculateSizeBlocking())

            assertFalse(pdf.exists())
            assertFalse(csv.exists())
            assertFalse(thumb.exists())
            assertTrue(cacheDir.exists())
            assertTrue(extCacheDir.exists())

            // Idempotenza
            val second = cleaner.cleanBlocking()
            assertEquals(0L, second.freedBytes)
            assertEquals(0L, second.remainingBytes)
        } finally {
            sandbox.deleteRecursively()
        }
    }

    @Test
    fun protectsUserDataDirectoriesSymlinksAndProtectedNames() {
        val sandbox = makeTempSandbox()
        try {
            val cacheDir = File(sandbox, "cache").apply { mkdirs() }
            val databasesDir = File(sandbox, "databases").apply { mkdirs() }
            val noBackupDir = File(sandbox, "no_backup").apply { mkdirs() }
            val filesDir = File(sandbox, "files").apply { mkdirs() }
            val sharedPrefsDir = File(sandbox, "shared_prefs").apply { mkdirs() }

            val dbFile = File(databasesDir, "bucktrail.db").apply { writeText("sqlite-user-data") }
            val inboxFile = File(noBackupDir, "bank-inbox-v1.json").apply { writeText("""{"drafts":[]}""") }
            val memoryFile = File(noBackupDir, "memory-v1-local.sqlite").apply { writeText("memory-data") }
            val importBackup = File(noBackupDir, "import/backup.json").apply { parentFile?.mkdirs(); writeText("""{"v":2}""") }
            val auditFile = File(filesDir, "audit-log.jsonl").apply { writeText("{}\n") }
            val prefsFile = File(sharedPrefsDir, "prefs.xml").apply { writeText("<map/>") }

            // Protezione difensiva nomi file utente anche dentro cacheDir
            val misplacedMemory = File(cacheDir, "memory-v1-guard.sqlite").apply { writeText("guard") }
            // Symlink verso directory esterna: mai seguito né eliminato il bersaglio
            val link = File(cacheDir, "symlink-outside")
            Files.createSymbolicLink(link.toPath(), noBackupDir.toPath())

            // File cache legittimo da rimuovere
            val junk = File(cacheDir, "temp_preview.pdf").apply { writeBytes(ByteArray(4_096) { 9 }) }

            val cleaner = AppCacheCleaner(listOf(cacheDir, cacheDir)) // deduplicazione verificata
            assertEquals(4_096L, cleaner.calculateSizeBlocking())

            val result = cleaner.cleanBlocking()
            assertEquals(4_096L, result.freedBytes)
            assertEquals(0L, result.remainingBytes)

            assertFalse(junk.exists())
            assertTrue(dbFile.exists())
            assertTrue(inboxFile.exists())
            assertTrue(memoryFile.exists())
            assertTrue(importBackup.exists())
            assertTrue(auditFile.exists())
            assertTrue(prefsFile.exists())
            assertTrue(misplacedMemory.exists())
            assertTrue(inboxFile.readText().contains("drafts"))

            // Post-pulizia: generare export CSV e layout PDF funziona ancora regolarmente
            val csvText = CsvExport.build(
                emptyList(),
                emptyMap(),
                ZoneId.of("UTC"),
                CsvExport.Labels(
                    headers = listOf("Data", "Desc", "Imp", "Tipo", "Cat", "Conto", "Fatto", "Ric"),
                    expense = "Uscita",
                    income = "Entrata",
                    yes = "Sì",
                    no = "No",
                    category = { it },
                ),
            )
            assertTrue(csvText.contains("Data"))
            val pages = PdfReport.layout(
                month = YearMonth.of(2026, 12),
                monthTitle = "Dicembre 2026",
                transactions = emptyList(),
                prevSpent = BigDecimal.ZERO,
                labels = PdfReport.Labels(
                    brand = "Bucktrail",
                    expenses = "Uscite",
                    income = "Entrate",
                    net = "Saldo",
                    vsPrevious = "vs mese prec.",
                    categoriesTitle = "Categorie",
                    movementsTitle = "Movimenti",
                    category = { it },
                ),
                money = { "$it €" },
                dayMonth = { "${it.dayOfMonth}/${it.monthValue}" },
            )
            assertTrue(pages.isNotEmpty())
        } finally {
            sandbox.deleteRecursively()
        }
    }

    @Test
    fun formatsByteCountsPerLocale() {
        assertEquals("0 B", CacheSizeFormatter.format(0L, Locale.ITALIAN))
        assertEquals("512 B", CacheSizeFormatter.format(512L, Locale.ITALIAN))
        assertEquals("12 KB", CacheSizeFormatter.format(12_000L, Locale.ITALIAN))
        assertEquals("3,2 MB", CacheSizeFormatter.format(3_200_000L, Locale.ITALIAN))
        assertEquals("3.2 MB", CacheSizeFormatter.format(3_200_000L, Locale.US))
        assertEquals("3,2 MB", CacheSizeFormatter.format(3_200_000L, Locale.GERMAN))
        assertEquals("3,2 Mo", CacheSizeFormatter.format(3_200_000L, Locale.FRENCH))
    }

    @Test
    fun allCacheStringsPresentInAllSevenLanguages() {
        val folders = listOf(
            "values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans"
        )
        val requiredKeys = listOf(
            "cache_section_title",
            "cache_clean_button_format",
            "cache_clean_empty",
            "cache_cleaning_progress",
            "cache_clean_explanation",
            "cache_cleaned_toast_format",
            "cache_cleaned_toast_simple",
        )
        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val factory = DocumentBuilderFactory.newInstance()
        for (folder in folders) {
            val xml = File(resDir, "$folder/strings.xml")
            assertTrue("Missing $xml", xml.isFile)
            val doc = factory.newDocumentBuilder().parse(xml)
            val nodes = doc.getElementsByTagName("string")
            val map = mutableMapOf<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val key = n.attributes.getNamedItem("name")?.nodeValue ?: continue
                map[key] = n.textContent.trim()
            }
            for (key in requiredKeys) {
                assertTrue("Missing '$key' in $folder/strings.xml", !map[key].isNullOrBlank())
            }
            assertTrue("Missing %1\$s in $folder cache_clean_button_format", map["cache_clean_button_format"]!!.contains("%1\$s"))
            assertTrue("Missing %1\$s in $folder cache_cleaned_toast_format", map["cache_cleaned_toast_format"]!!.contains("%1\$s"))
        }
    }
}
