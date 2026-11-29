package com.bucktrail.android.data.importer

import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportReadError
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction

/**
 * Valore JSON (RFC 8259) che conserva il testo esatto dei numeri: gli importi passano a BigDecimal senza mai
 * attraversare Double. Traduzione 1:1 di `ExactJSONValue` iOS.
 */
sealed class ExactJsonValue {
    data class Obj(val fields: Map<String, ExactJsonValue>) : ExactJsonValue()
    data class Arr(val items: List<ExactJsonValue>) : ExactJsonValue()
    data class Str(val value: String) : ExactJsonValue()
    data class Num(val lexeme: String) : ExactJsonValue()
    data class Bool(val value: Boolean) : ExactJsonValue()
    data object Null : ExactJsonValue()

    val objectValue: Map<String, ExactJsonValue>? get() = (this as? Obj)?.fields
    val arrayValue: List<ExactJsonValue>? get() = (this as? Arr)?.items
    val stringValue: String? get() = (this as? Str)?.value
    val numberLexeme: String? get() = (this as? Num)?.lexeme
    val boolValue: Boolean? get() = (this as? Bool)?.value
    val isNull: Boolean get() = this is Null

    /** Intero senza parte decimale né esponente (come `Int(raw)` di Swift, 64 bit). */
    val intValue: Long?
        get() {
            val raw = numberLexeme ?: return null
            if (raw.contains('.') || raw.contains('e') || raw.contains('E')) return null
            return raw.toLongOrNull()
        }

    val isNonEmptyCollection: Boolean
        get() = when (this) {
            is Arr -> items.isNotEmpty()
            is Obj -> fields.isNotEmpty()
            Null -> false
            else -> true
        }
}

/** Parser JSON a byte, profondità limitata, nessuna conversione numerica. Il file è input non fidato (§9). */
class ExactJsonParser private constructor(private val bytes: ByteArray, private val maxDepth: Int) {
    private var idx = 0

    companion object {
        fun parse(data: ByteArray, maxDepth: Int = ImportLimits.MAX_JSON_DEPTH): ExactJsonValue {
            val hasBom = data.size >= 3 && data[0] == 0xEF.toByte() && data[1] == 0xBB.toByte() && data[2] == 0xBF.toByte()
            val parser = ExactJsonParser(if (hasBom) data.copyOfRange(3, data.size) else data, maxDepth)
            parser.skipWhitespace()
            if (parser.idx >= parser.bytes.size) throw ImportReadError.EmptyFile
            val value = parser.parseValue(0)
            parser.skipWhitespace()
            if (parser.idx != parser.bytes.size) throw ImportReadError.MalformedJson
            return value
        }

        private fun decodeUtf8(bytes: ByteArray): String? = try {
            Charsets.UTF_8.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(bytes))
                .toString()
        } catch (_: CharacterCodingException) {
            null
        }
    }

    private fun byteAt(i: Int): Int = bytes[i].toInt() and 0xFF

    private fun skipWhitespace() {
        while (idx < bytes.size) {
            when (byteAt(idx)) {
                0x20, 0x09, 0x0A, 0x0D -> idx += 1
                else -> return
            }
        }
    }

    private fun parseValue(depth: Int): ExactJsonValue {
        if (depth > maxDepth) throw ImportReadError.MalformedJson
        skipWhitespace()
        if (idx >= bytes.size) throw ImportReadError.MalformedJson
        return when (byteAt(idx)) {
            0x7B -> parseObject(depth + 1)
            0x5B -> parseArray(depth + 1)
            0x22 -> ExactJsonValue.Str(parseString())
            0x74 -> { consumeLiteral("true"); ExactJsonValue.Bool(true) }
            0x66 -> { consumeLiteral("false"); ExactJsonValue.Bool(false) }
            0x6E -> { consumeLiteral("null"); ExactJsonValue.Null }
            0x2D, in 0x30..0x39 -> ExactJsonValue.Num(parseNumber())
            else -> throw ImportReadError.MalformedJson
        }
    }

    private fun parseObject(depth: Int): ExactJsonValue {
        idx += 1 // '{'
        skipWhitespace()
        val fields = LinkedHashMap<String, ExactJsonValue>()
        if (idx < bytes.size && byteAt(idx) == 0x7D) {
            idx += 1
            return ExactJsonValue.Obj(fields)
        }
        while (true) {
            skipWhitespace()
            if (idx >= bytes.size || byteAt(idx) != 0x22) throw ImportReadError.MalformedJson
            val key = parseString()
            skipWhitespace()
            if (idx >= bytes.size || byteAt(idx) != 0x3A) throw ImportReadError.MalformedJson
            idx += 1
            fields[key] = parseValue(depth) // chiave ripetuta: vale l'ultima (come iOS)
            skipWhitespace()
            if (idx >= bytes.size) throw ImportReadError.MalformedJson
            if (byteAt(idx) == 0x7D) {
                idx += 1
                return ExactJsonValue.Obj(fields)
            }
            if (byteAt(idx) != 0x2C) throw ImportReadError.MalformedJson
            idx += 1
        }
    }

    private fun parseArray(depth: Int): ExactJsonValue {
        idx += 1 // '['
        skipWhitespace()
        val items = ArrayList<ExactJsonValue>()
        if (idx < bytes.size && byteAt(idx) == 0x5D) {
            idx += 1
            return ExactJsonValue.Arr(items)
        }
        while (true) {
            items.add(parseValue(depth))
            skipWhitespace()
            if (idx >= bytes.size) throw ImportReadError.MalformedJson
            if (byteAt(idx) == 0x5D) {
                idx += 1
                return ExactJsonValue.Arr(items)
            }
            if (byteAt(idx) != 0x2C) throw ImportReadError.MalformedJson
            idx += 1
        }
    }

    private fun parseString(): String {
        idx += 1 // '"' di apertura
        val out = java.io.ByteArrayOutputStream()
        while (idx < bytes.size) {
            val b = byteAt(idx)
            if (b == 0x22) {
                idx += 1
                return decodeUtf8(out.toByteArray()) ?: throw ImportReadError.UnreadableEncoding
            }
            if (b < 0x20) throw ImportReadError.MalformedJson // controllo non escapato vietato da RFC 8259
            if (b == 0x5C) {
                idx += 1
                if (idx >= bytes.size) throw ImportReadError.MalformedJson
                val esc = byteAt(idx)
                idx += 1
                when (esc) {
                    0x22 -> out.write(0x22)
                    0x5C -> out.write(0x5C)
                    0x2F -> out.write(0x2F)
                    0x62 -> out.write(0x08)
                    0x66 -> out.write(0x0C)
                    0x6E -> out.write(0x0A)
                    0x72 -> out.write(0x0D)
                    0x74 -> out.write(0x09)
                    0x75 -> {
                        val codeUnit = parseHex4()
                        val scalar: Int = when (codeUnit) {
                            in 0xD800..0xDBFF -> {
                                if (idx + 1 >= bytes.size || byteAt(idx) != 0x5C || byteAt(idx + 1) != 0x75) {
                                    throw ImportReadError.MalformedJson
                                }
                                idx += 2
                                val low = parseHex4()
                                if (low !in 0xDC00..0xDFFF) throw ImportReadError.MalformedJson
                                0x10000 + ((codeUnit - 0xD800) shl 10) + (low - 0xDC00)
                            }
                            in 0xDC00..0xDFFF -> throw ImportReadError.MalformedJson
                            else -> codeUnit
                        }
                        out.write(String(Character.toChars(scalar)).toByteArray(Charsets.UTF_8))
                    }
                    else -> throw ImportReadError.MalformedJson
                }
            } else {
                out.write(b)
                idx += 1
            }
        }
        throw ImportReadError.MalformedJson
    }

    private fun parseHex4(): Int {
        if (idx + 4 > bytes.size) throw ImportReadError.MalformedJson
        var value = 0
        repeat(4) {
            val b = byteAt(idx)
            idx += 1
            val digit = when (b) {
                in 0x30..0x39 -> b - 0x30
                in 0x41..0x46 -> b - 0x41 + 10
                in 0x61..0x66 -> b - 0x61 + 10
                else -> throw ImportReadError.MalformedJson
            }
            value = (value shl 4) or digit
        }
        return value
    }

    private fun isDigit(i: Int): Boolean = i < bytes.size && byteAt(i) in 0x30..0x39

    private fun parseNumber(): String {
        val start = idx
        if (byteAt(idx) == 0x2D) {
            idx += 1
            if (idx >= bytes.size) throw ImportReadError.MalformedJson
        }
        when (byteAt(idx)) {
            0x30 -> idx += 1
            in 0x31..0x39 -> {
                idx += 1
                while (isDigit(idx)) idx += 1
            }
            else -> throw ImportReadError.MalformedJson
        }
        if (idx < bytes.size && byteAt(idx) == 0x2E) {
            idx += 1
            if (!isDigit(idx)) throw ImportReadError.MalformedJson
            while (isDigit(idx)) idx += 1
        }
        if (idx < bytes.size && (byteAt(idx) == 0x65 || byteAt(idx) == 0x45)) {
            idx += 1
            if (idx < bytes.size && (byteAt(idx) == 0x2B || byteAt(idx) == 0x2D)) idx += 1
            if (!isDigit(idx)) throw ImportReadError.MalformedJson
            while (isDigit(idx)) idx += 1
        }
        return String(bytes, start, idx - start, Charsets.US_ASCII)
    }

    private fun consumeLiteral(expected: String) {
        if (idx + expected.length > bytes.size) throw ImportReadError.MalformedJson
        for ((offset, c) in expected.withIndex()) {
            if (byteAt(idx + offset) != c.code) throw ImportReadError.MalformedJson
        }
        idx += expected.length
    }
}
