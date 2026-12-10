package com.bucktrail.android.data.importer

import com.bucktrail.android.domain.importer.ImportFormat
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportInvalidRow.EntityKind
import com.bucktrail.android.domain.importer.ImportInvalidRow.Reason
import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.domain.importer.uuidString
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.time.ZoneOffset

/** Stessi casi di `ImportReaderTests` iOS (S-71b) sulle fixture condivise `resources/import/` (S-71e1). */
class ImportReaderTest {
    private val utc = ZoneOffset.UTC

    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.getResourceAsStream("/import/$name")) { "fixture mancante: $name" }.use { it.readBytes() }

    private fun read(name: String) = ImportReader.read(fixture(name), utc)

    private fun assertAmount(expected: String, actual: BigDecimal?) {
        assertTrue("atteso $expected, letto $actual", actual != null && actual.compareTo(BigDecimal(expected)) == 0)
    }

    private fun assertReadError(expected: ImportReadError, block: () -> Unit) {
        try {
            block()
            fail("atteso $expected")
        } catch (e: ImportReadError) {
            assertEquals(expected, e)
        }
    }

    @Test fun readsCanonicalBackupV2Fixture() {
        val file = read("backup-v2-full.json")
        assertEquals(ImportFormat.BACKUP_V2, file.format)
        assertEquals(2, file.formatVersion)
        assertEquals("ios", file.platform)
        assertEquals("EUR", file.currencyCode)
        assertEquals("backup@example.test", file.userEmail)
        assertEquals(listOf(1, 1, 1, 1, 1, 1), listOf(file.accounts, file.categories, file.transactions, file.recurringRules, file.budgets, file.goals).map { it.size })
        assertTrue(file.invalidRows.isEmpty())
        assertTrue(file.warnings.isEmpty())
        assertAmount("1234.56", file.accounts[0].initialBalance)
        assertAmount("12.34", file.transactions[0].amount)
        assertAmount("15.75", file.recurringRules[0].amount)
        assertAmount("250.5", file.budgets[0].monthlyLimit)
        assertAmount("123.45", file.goals[0].currentAmount)
    }

    @Test fun readsAsyncOffMainThread() = runBlocking {
        val file = ImportReader.readAsync(fixture("backup-v2-demo-roundtrip.json"), utc)
        assertEquals(ImportFormat.BACKUP_V2, file.format)
        assertEquals(2, file.accounts.size)
        assertEquals(4, file.transactions.size)
        assertTrue(file.invalidRows.isEmpty())
    }

    @Test fun preservesExactDecimalPrecisionWithoutDouble() {
        val file = read("backup-v2-precision-amounts.json")
        assertEquals(ImportFormat.BACKUP_V2, file.format)
        assertEquals("JPY", file.currencyCode)
        assertTrue(file.invalidRows.isEmpty())
        assertEquals(1, file.accounts.size)
        // 18 cifre significative: con Double andrebbero perse
        assertEquals("123456789.123456789", file.accounts[0].initialBalance.toPlainString())
        val byName = file.transactions.associate { it.name to it.amount }
        assertAmount("123456789.12", byName["Importo grande esatto"])
        assertAmount("0.1", byName["Decimale binario 0.1"])
        assertAmount("1500", byName["Ramen JPY"])
        assertEquals("999999999.123456789", byName.getValue("18 cifre oltre Double").toPlainString())
        assertAmount("98765432.10", byName["Importo stringa"])
    }

    @Test fun toleratesAndroidDropNullMissingFieldsOnRecurringRule() {
        val file = read("backup-v2-android-dropnull-rule.json")
        assertEquals(ImportFormat.BACKUP_V2, file.format)
        assertEquals("android", file.platform)
        assertTrue(file.invalidRows.isEmpty())
        assertEquals(1, file.recurringRules.size)
        val rule = file.recurringRules[0]
        assertEquals("Abbonamento Android", rule.name)
        assertEquals("", rule.notes)
        assertEquals("repeat.circle.fill", rule.categoryIcon)
        assertNull(rule.accountId)
        assertNull(rule.endDate)
        assertNull(rule.materializedThrough)
        assertAmount("9.99", rule.amount)
        assertEquals(1, file.transactions.size)
        assertEquals("", file.transactions[0].notes)
        assertEquals("fork.knife", file.transactions[0].categoryIcon)
    }

    @Test fun rejectsFutureFormatVersion() {
        assertReadError(ImportReadError.UnsupportedFutureVersion(3)) { read("backup-v2-future-version.json") }
    }

    @Test fun warnsOnUnknownFutureFeaturesAndAttachments() {
        val file = read("backup-v2-future-features.json")
        assertEquals(ImportFormat.BACKUP_V2, file.format)
        assertTrue(ImportWarning.UnknownFutureFeaturesPresent(listOf("attachments", "loans", "transactionFx")) in file.warnings)
        assertTrue(ImportWarning.AttachmentsNotIncluded in file.warnings)
    }

    @Test fun keepsFirstAndRejectsDuplicateIdsInsideFile() {
        val file = read("backup-v2-duplicate-ids-in-file.json")
        assertEquals(listOf("Primo"), file.accounts.map { it.name })
        assertEquals(listOf("Prima copia"), file.transactions.map { it.name })
        assertTrue(ImportInvalidRow(EntityKind.ACCOUNT, 1, Reason.DUPLICATE_ID_IN_FILE) in file.invalidRows)
        assertTrue(ImportInvalidRow(EntityKind.TRANSACTION, 1, Reason.DUPLICATE_ID_IN_FILE) in file.invalidRows)
    }

    @Test fun validatesRowByRowAndKeepsValidRows() {
        val file = read("backup-v2-invalid-rows.json")
        assertEquals(listOf("Valido"), file.accounts.map { it.name })
        assertEquals(listOf("Spesa valida"), file.transactions.map { it.name })
        assertTrue(file.recurringRules.isEmpty())
        assertTrue(file.budgets.isEmpty())
        assertTrue(file.goals.isEmpty())
        val expected = listOf(
            ImportInvalidRow(EntityKind.ACCOUNT, 1, Reason.INVALID_ACCOUNT_TYPE),
            ImportInvalidRow(EntityKind.ACCOUNT, 2, Reason.INVALID_ID),
            ImportInvalidRow(EntityKind.TRANSACTION, 1, Reason.INVALID_AMOUNT),
            ImportInvalidRow(EntityKind.TRANSACTION, 2, Reason.INVALID_AMOUNT),
            ImportInvalidRow(EntityKind.TRANSACTION, 3, Reason.INVALID_DATE),
            ImportInvalidRow(EntityKind.TRANSACTION, 4, Reason.INVALID_DATE),
            ImportInvalidRow(EntityKind.TRANSACTION, 5, Reason.INVALID_TYPE),
            ImportInvalidRow(EntityKind.TRANSACTION, 6, Reason.MISSING_NAME),
            ImportInvalidRow(EntityKind.RECURRING_RULE, 0, Reason.INVALID_FREQUENCY),
            ImportInvalidRow(EntityKind.BUDGET, 0, Reason.INVALID_MONTH_OR_YEAR),
            ImportInvalidRow(EntityKind.GOAL, 0, Reason.INVALID_AMOUNT),
        )
        for (row in expected) assertTrue("manca $row", row in file.invalidRows)
    }

    @Test fun readsLegacyV1FromIosAndAndroid() {
        val ios = read("legacy-v1-ios.json")
        assertEquals(ImportFormat.LEGACY_V1, ios.format)
        assertNull(ios.formatVersion)
        assertTrue(ImportWarning.LegacyFormatIncomplete in ios.warnings)
        assertEquals(1, ios.accounts.size)
        assertEquals("000000", ios.accounts[0].colorHex)
        assertEquals(1, ios.transactions.size)
        assertEquals("Fineco", ios.transactions[0].accountName)
        assertEquals(1, ios.budgets.size)
        assertEquals(1, ios.goals.size)
        assertTrue(ios.invalidRows.isEmpty())

        val android = read("legacy-v1-android.json")
        assertEquals(ImportFormat.LEGACY_V1, android.format)
        assertTrue(ImportWarning.LegacyFormatIncomplete in android.warnings)
        assertEquals(1, android.accounts.size)
        assertAmount("450.25", android.accounts[0].initialBalance)
        assertEquals(1, android.transactions.size)
        assertAmount("2.2", android.transactions[0].amount)
        assertEquals(1, android.budgets.size)
        assertNull(android.budgets[0].accountName)
        assertEquals(1, android.goals.size)
        assertEquals("target", android.goals[0].emoji)
        assertTrue(android.invalidRows.isEmpty())
    }

    @Test fun readsCsvInAllSevenLanguagesAndUnescapesFormulas() {
        val it = read("csv-it.csv")
        assertEquals(ImportFormat.CSV, it.format)
        assertTrue(ImportWarning.LegacyFormatIncomplete in it.warnings)
        assertTrue(it.invalidRows.isEmpty())
        assertEquals(4, it.transactions.size)
        // F4: apostrofo davanti alle formule tolto
        assertEquals("=Bonus, trimestrale", it.transactions[0].name)
        assertEquals("Entrata", it.transactions[0].type)
        assertTrue(it.transactions[0].isDone)
        assertEquals("+Rimborso", it.transactions[1].name)
        assertEquals("-Storno", it.transactions[2].name)
        assertFalse(it.transactions[2].isDone)
        assertEquals("mensile", it.transactions[2].recurringFrequency)
        assertEquals("@Bar \"Centrale\"", it.transactions[3].name)
        assertEquals(2, it.accounts.size)

        for (name in listOf("csv-en.csv", "csv-de.csv", "csv-es.csv", "csv-fr.csv", "csv-ja.csv", "csv-zh-Hans.csv")) {
            val parsed = read(name)
            assertEquals(name, ImportFormat.CSV, parsed.format)
            assertTrue(name, parsed.invalidRows.isEmpty())
            assertEquals(name, 2, parsed.transactions.size)
            assertEquals(name, "Cibo", parsed.transactions[0].category)
        }
    }

    @Test fun csvSyntheticIdsMatchIos() {
        // Valori prodotti dal lettore iOS sulla stessa fixture (UUID deterministici SHA-256): stesso file -> stessi id.
        val file = read("csv-it.csv")
        assertEquals(listOf("D46B270B-26FE-58A3-AFD3-3130AFA15026", "5BE63C83-BBA6-5E77-B597-E0348EAFEDC3"), file.accounts.map { it.id.uuidString })
        assertEquals(
            listOf(
                "D2C0D3DB-0D45-5847-8A94-9714BCFB0E57", "E54F847D-42D1-53E6-8C29-F1F16711A3A8",
                "B6B7E40C-31B3-50F3-8B42-87C4744BDF6A", "2C5429ED-DDA9-55E7-BF77-BF6100B073F0",
            ),
            file.transactions.map { it.id.uuidString },
        )
    }

    @Test fun readsExcelSemicolonCsvWithCommaDecimalsAndInvalidRows() {
        val file = read("csv-excel-semicolon-comma.csv")
        assertEquals(ImportFormat.CSV, file.format)
        assertEquals(2, file.transactions.size)
        assertAmount("80.50", file.transactions[0].amount)
        assertAmount("1234.56", file.transactions[1].amount)
        assertEquals(
            listOf(
                ImportInvalidRow(EntityKind.TRANSACTION, 3, Reason.INVALID_DATE),
                ImportInvalidRow(EntityKind.TRANSACTION, 4, Reason.INVALID_AMOUNT),
            ),
            file.invalidRows,
        )
    }

    @Test fun rejectsBrokenEmptyUnrecognizedNonUtf8AndOversizedFiles() {
        assertReadError(ImportReadError.MalformedJson) { read("broken-malformed.json") }
        assertReadError(ImportReadError.UnrecognizedFormat) { read("broken-unrecognized.txt") }
        assertReadError(ImportReadError.EmptyFile) { read("broken-empty.json") }
        val invalidUtf8 = byteArrayOf(0xFF.toByte(), 0xFE.toByte(), 0x00, 0xC0.toByte())
        assertReadError(ImportReadError.UnreadableEncoding) { ImportReader.read(invalidUtf8, utc) }
        val oversized = ByteArray(ImportLimits.MAX_FILE_BYTES + 1)
        assertReadError(ImportReadError.FileTooLarge(ImportLimits.MAX_FILE_BYTES + 1, ImportLimits.MAX_FILE_BYTES)) {
            ImportReader.read(oversized, utc)
        }
    }

    @Test fun rejectsTooManyRowsBeforeParsingThem() {
        val rows = (0..ImportLimits.MAX_TOTAL_ROWS).joinToString(",") { "1" }
        val json = """{"formatVersion":2,"transactions":[$rows]}"""
        assertReadError(ImportReadError.TooManyRows(ImportLimits.MAX_TOTAL_ROWS + 1, ImportLimits.MAX_TOTAL_ROWS)) {
            ImportReader.read(json.toByteArray(), utc)
        }
    }

    @Test fun automaticBackupAboveRowLimitIsReadableForUndo() {
        // Un Sostituisci su 50.000 movimenti produce un backup di 50.001 righe: l'Annulla deve poterlo rileggere.
        val count = ImportLimits.MAX_TOTAL_ROWS + 1
        val rows = (1..count).joinToString(",") { i ->
            """{"id":"99999999-0000-4000-8000-${"%012d".format(i)}","name":"R$i","amount":1,""" +
                """"type":"Uscita","category":"Cibo","date":"2026-11-29T10:00:00Z"}"""
        }
        val json = """{"formatVersion":2,"transactions":[$rows]}"""
        assertReadError(ImportReadError.TooManyRows(count, ImportLimits.MAX_TOTAL_ROWS)) {
            ImportReader.read(json.toByteArray(), utc)
        }
        val file = ImportReader.read(json.toByteArray(), utc, Int.MAX_VALUE, enforceRowLimits = false)
        assertEquals(count, file.transactions.size)
    }

    @Test fun acceptsExactlyMaxTotalRows() {
        assertEquals(50_000, ImportLimits.MAX_TOTAL_ROWS)
        val rows = (1..ImportLimits.MAX_TOTAL_ROWS).joinToString(",") { i ->
            """{"id":"99999999-0000-4000-8000-${"%012d".format(i)}","name":"R$i","amount":1,""" +
                """"type":"Uscita","category":"Cibo","date":"2026-11-29T10:00:00Z"}"""
        }
        val json = """{"formatVersion":2,"transactions":[$rows]}"""
        val file = ImportReader.read(json.toByteArray(), utc)
        assertEquals(ImportLimits.MAX_TOTAL_ROWS, file.transactions.size)
    }

    @Test fun truncatesOverlongNameAndNotes() {
        val json = """
            {"formatVersion": 2, "exportedAt": "2026-11-29T10:00:00Z", "transactions": [{
              "id": "99999999-0000-4000-8000-000000000099", "name": "${"A".repeat(250)}", "amount": 10,
              "type": "Uscita", "category": "Cibo", "date": "2026-11-29T10:00:00Z", "notes": "${"B".repeat(2500)}"
            }]}
        """.trimIndent()
        val file = ImportReader.read(json.toByteArray(), utc)
        assertEquals(1, file.transactions.size)
        assertEquals(ImportLimits.MAX_NAME_LENGTH, file.transactions[0].name.length)
        assertEquals(ImportLimits.MAX_NOTES_LENGTH, file.transactions[0].notes.length)
    }

    @Test fun fixtureDirectoryContainsAllSharedFilesIdenticalToIos() {
        val androidDir = File(requireNotNull(javaClass.getResource("/import/backup-v2-full.json")).toURI()).parentFile!!
        val androidFiles = androidDir.listFiles()!!.filter { !it.name.startsWith(".") }
        assertTrue(androidFiles.size >= 20)
        // Copia identica delle fixture iOS (§4): se il sorgente iOS è presente nel cantiere, nessuna differenza.
        val iosDir = File("../../../MoneyTrackerTests/Fixtures/import")
        assumeTrue(iosDir.isDirectory)
        val iosFiles = iosDir.listFiles()!!.filter { !it.name.startsWith(".") }
        assertEquals(iosFiles.map { it.name }.sorted(), androidFiles.map { it.name }.sorted())
        for (ios in iosFiles) assertTrue(ios.name, ios.readBytes().contentEquals(File(androidDir, ios.name).readBytes()))
    }

    // Regressioni del collaudo S-71b1 (ImportColloadoRegressionTests iOS)

    @Test fun acceptsMaximumJsonDepthAndRejectsOneLevelMore() {
        val max = ImportLimits.MAX_JSON_DEPTH
        ExactJsonParser.parse(("[".repeat(max) + "0" + "]".repeat(max)).toByteArray())
        assertReadError(ImportReadError.MalformedJson) {
            ExactJsonParser.parse(("[".repeat(max + 1) + "0" + "]".repeat(max + 1)).toByteArray())
        }
    }

    @Test fun rejectsHugeExponentsAndNonJsonNaN() {
        val huge = """{"formatVersion":2,"transactions":[{"id":"D6000000-0000-4000-8000-000000000001","name":"Importato","amount":1e999999999999999999999999999999,"type":"Uscita","date":"2026-01-01T00:00:00Z"}]}"""
        val file = ImportReader.read(huge.toByteArray(), utc)
        assertTrue(file.transactions.isEmpty())
        assertEquals(Reason.INVALID_AMOUNT, file.invalidRows.first().reason)
        assertReadError(ImportReadError.MalformedJson) {
            ImportReader.read("""{"formatVersion":2,"transactions":[{"amount":NaN}]}""".toByteArray(), utc)
        }
    }

    @Test fun parserKeepsExactLexemesAndDecodesEscapes() {
        val value = ExactJsonParser.parse("""{"n":-0.10e+2,"s":"😀 é\n","b":true,"z":null}""".toByteArray())
        val obj = requireNotNull(value.objectValue)
        assertEquals("-0.10e+2", obj.getValue("n").numberLexeme)
        assertEquals("😀 é\n", obj.getValue("s").stringValue)
        assertEquals(true, obj.getValue("b").boolValue)
        assertTrue(obj.getValue("z").isNull)
        assertReadError(ImportReadError.MalformedJson) { ExactJsonParser.parse("""{"a":"\ud800"}""".toByteArray()) }
        assertReadError(ImportReadError.MalformedJson) { ExactJsonParser.parse("[01]".toByteArray()) }
    }

    @Test fun csvAmountsAcceptCommaOrDotAndThousands() {
        assertAmount("80.50", ImportReader.parseCsvAmount("80,50"))
        assertAmount("1234.56", ImportReader.parseCsvAmount("1.234,56"))
        assertAmount("1234.56", ImportReader.parseCsvAmount("1,234.56"))
        assertAmount("1234567", ImportReader.parseCsvAmount("1.234.567"))
        assertNull(ImportReader.parseCsvAmount("abc"))
        assertEquals("=x", ImportReader.unescapeCsvFormula("'=x"))
        assertEquals("'x", ImportReader.unescapeCsvFormula("'x"))
    }
}
