package com.bucktrail.android.domain.importer

import java.math.BigDecimal
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.text.Normalizer
import java.util.Locale
import java.util.UUID

/** UUID deterministico (SHA-256 di "namespace:seed", bit di versione 5): stesso risultato di `ImportDeterministicUUID` iOS. */
object ImportDeterministicUuid {
    fun make(namespace: String, seed: String): UUID {
        val digest = MessageDigest.getInstance("SHA-256").digest("$namespace:$seed".toByteArray(Charsets.UTF_8))
        val bytes = digest.copyOf(16)
        bytes[6] = ((bytes[6].toInt() and 0x0F) or 0x50).toByte()
        bytes[8] = ((bytes[8].toInt() and 0x3F) or 0x80).toByte()
        val buffer = ByteBuffer.wrap(bytes)
        return UUID(buffer.long, buffer.long)
    }
}

/** Normalizzazione dei nomi come `ImportTextNormalizer` iOS: spazi compressi, senza maiuscole né accenti. */
object ImportTextNormalizer {
    private val combiningMarks = Regex("\\p{Mn}+")

    fun normalizeKey(raw: String): String {
        val collapsed = buildString {
            var pendingSpace = false
            for (c in raw.trimSwift()) {
                if (c.isWhitespace()) {
                    pendingSpace = true
                } else {
                    if (pendingSpace && isNotEmpty()) append(' ')
                    pendingSpace = false
                    append(c)
                }
            }
        }
        val caseFolded = collapsed.uppercase(Locale.ROOT).lowercase(Locale.ROOT)
        val withoutMarks = combiningMarks.replace(Normalizer.normalize(caseFolded, Normalizer.Form.NFD), "")
        return Normalizer.normalize(withoutMarks, Normalizer.Form.NFC)
    }

    /**
     * Taglia a `limit` caratteri visibili (grafemi, come `String.count` in Swift). Segmentazione propria e
     * deterministica (uguale su JVM e Android): segni combinanti, selettori di variante, modificatori e
     * sequenze ZWJ delle emoji, bandiere (coppie di indicatori regionali) e CR LF restano un solo carattere.
     */
    fun truncate(raw: String, limit: Int): String {
        if (raw.length <= limit) return raw
        var count = 0
        var i = 0
        var prev = -1
        var regionalRun = 0
        while (i < raw.length) {
            val cp = raw.codePointAt(i)
            val isRegional = cp in 0x1F1E6..0x1F1FF
            val extendsCluster = prev >= 0 && (
                (prev == 0x0D && cp == 0x0A) || prev == 0x200D || isExtend(cp) ||
                    (isRegional && regionalRun % 2 == 1)
                )
            if (!extendsCluster) {
                if (count == limit) return raw.substring(0, i)
                count += 1
            }
            regionalRun = if (isRegional) regionalRun + 1 else 0
            prev = cp
            i += Character.charCount(cp)
        }
        return raw
    }

    private fun isExtend(cp: Int): Boolean {
        val type = Character.getType(cp)
        return type == Character.NON_SPACING_MARK.toInt() || type == Character.ENCLOSING_MARK.toInt() ||
            type == Character.COMBINING_SPACING_MARK.toInt() || cp == 0x200D ||
            cp in 0xFE00..0xFE0F || cp in 0xE0100..0xE01EF || cp in 0x1F3FB..0x1F3FF || cp in 0xE0020..0xE007F
    }
}

/** Equivalente di `trimmingCharacters(in: .whitespacesAndNewlines)`. */
internal fun String.trimSwift(): String = trim(Char::isWhitespace)

/** Equivalente di `trimmingCharacters(in: .whitespaces)` (senza a capo), usato per gli id. */
internal fun String.trimSpacesOnly(): String = trim { it.isWhitespace() && it != '\n' && it != '\r' && it != '\u000B' && it != '\u000C' && it != '\u0085' && it != '\u2028' && it != '\u2029' }

/** Chiave d'uguaglianza di un importo indipendente dalla scala (Swift: `Decimal` 1.0 == 1.00). */
internal fun BigDecimal.amountKey(): BigDecimal = if (signum() == 0) BigDecimal.ZERO else stripTrailingZeros()

/** Testo dell'importo come `"\(decimal)"` di Swift: senza zeri finali né notazione esponenziale. */
internal fun BigDecimal.swiftDescription(): String = amountKey().toPlainString()

private val uuidPattern = Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")

/** Come `UUID(uuidString:)` di Swift: solo la forma 8-4-4-4-12 esadecimale, maiuscole o minuscole. */
fun parseUuidOrNull(raw: String): UUID? = if (uuidPattern.matches(raw)) UUID.fromString(raw) else null

/** Nome canonico italiano della categoria predefinita -> icona (come `Category.defaults` / `ImportReader.defaultCategoryIcons` iOS). */
object ImportDefaultCategories {
    val icons: Map<String, String> = mapOf(
        "Cibo" to "fork.knife",
        "Trasporti" to "car.fill",
        "Svago" to "gamecontroller.fill",
        "Shopping" to "bag.fill",
        "Salute" to "heart.fill",
        "Casa" to "house.fill",
        "Abbonamenti" to "repeat.circle.fill",
        "Lavoro" to "briefcase.fill",
        "Istruzione" to "book.fill",
        "Viaggi" to "airplane",
        "Regali" to "gift.fill",
        "Risparmio" to "banknote",
        "Giroconto" to "arrow.left.arrow.right",
        "Altro" to "tray.fill",
        "Rettifica saldo" to "arrow.triangle.2.circlepath",
    )
}
