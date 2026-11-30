package com.bucktrail.android.data.importer

import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportReadError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneOffset
import kotlin.random.Random

/**
 * S-71s · File rotti, troncati, enormi e con codifiche strane: il lettore deve rispondere con un errore
 * o con righe non valide, mai con un crash. Gli esiti sono stampati con prefisso `S71S` (stesse prove di iOS).
 */
class ImportStressS71sTest {
    private fun fixture(name: String): ByteArray =
        requireNotNull(javaClass.classLoader!!.getResourceAsStream("import/$name")).use { it.readBytes() }

    @Test
    fun corruptedTruncatedHugeAndOddEncodingsNeverCrash() {
        val full = fixture("backup-v2-full.json")
        val csv = "Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n02/01/2026,Caffè,1.20,Uscita,Altro,Conto,Sì,\n"
        val header = "Data,Descrizione,Importo,Tipo,Categoria,Conto,Fatto,Ricorrenza\n"
        val cases = linkedMapOf(
            "troncato a metà" to full.copyOf(full.size / 2),
            "troncato di 1 byte" to full.copyOf(full.size - 1),
            "binario casuale" to Random(71).nextBytes(4096),
            "NUL in mezzo" to "{\"formatVersion\":2,\u0000\"transactions\":[]}".toByteArray(),
            "oltre 50 MB" to ByteArray(ImportLimits.MAX_FILE_BYTES + 1),
            "CSV UTF-16LE con BOM" to byteArrayOf(0xFF.toByte(), 0xFE.toByte()) + csv.toByteArray(Charsets.UTF_16LE),
            "CSV Latin-1" to csv.toByteArray(Charsets.ISO_8859_1),
            "CSV con BOM UTF-8 e CRLF" to byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()) + csv.replace("\n", "\r\n").toByteArray(),
            "CSV virgolette aperte" to (csv + "03/01/2026,\"non chiusa,5,Uscita,Altro,Conto,Sì,\n").toByteArray(),
            "CSV solo intestazione" to header.toByteArray(),
            "CSV nome di 5 MB" to (header + "02/01/2026," + "x".repeat(5_000_000) + ",1,Uscita,Altro,Conto,Sì,\n").toByteArray(),
            "JSON annidato profondo" to ("[".repeat(100_000) + "]".repeat(100_000)).toByteArray(),
        )
        val outcomes = cases.map { (label, data) ->
            val outcome = try {
                val file = ImportReader.read(data, ZoneOffset.UTC)
                "letto (${file.format}, ${file.transactions.size} mov., ${file.invalidRows.size} non validi)"
            } catch (e: ImportReadError) {
                e.toString()
            }
            println("S71S file: $label: $outcome")
            label to outcome
        }.toMap()
        assertEquals(12, outcomes.size)
        assertTrue(outcomes.getValue("oltre 50 MB").contains("FileTooLarge"))
    }
}
