package com.bucktrail.android.banknotif.engine

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put

/** In memoria finiscono solo ancore e ruoli, senza valori osservati o testo della notifica. */
data class BankLearnedFormat(
    val before: String,
    val after: String,
    val alias: String,
    val currency: String,
    val direction: String,
    val kind: String,
) {
    companion object {
        private val token = Regex("""(?<![\p{L}\p{N}.,])([a-z]{0,3})([0-9]+(?:[.,][0-9]+)*)([a-z]{0,3})(?![\p{L}\p{N}.,])""")
        private val words = Regex("""[\p{L}]+(?: +[\p{L}]+){0,2} *$""")
        private val nextWord = Regex("""^ +([\p{L}]+)\b""")

        fun fromJson(raw: JsonObject): BankLearnedFormat? {
            val before = raw.text("before") ?: return null
            val after = raw.text("after") ?: return null
            val alias = raw.text("alias") ?: return null
            val currency = raw.text("currency") ?: return null
            val direction = raw.text("direction") ?: return null
            val kind = raw.text("kind") ?: return null
            return BankLearnedFormat(before, after, alias, currency, direction, kind)
        }

        fun learn(text: String, cents: Long, currency: String, direction: MovementDirection, kind: MovementKind): BankLearnedFormat? {
            if (direction == MovementDirection.UNKNOWN || !currency.matches(Regex("[A-Z]{3}"))) return null
            val folded = TextNormalizer.foldForMatch(text)
            return token.findAll(folded).mapNotNull { match ->
                val (prefixAlias, number, suffixAlias) = match.destructured
                if (prefixAlias.isNotEmpty() && suffixAlias.isNotEmpty()) return@mapNotNull null
                val amount = (AmountParser.extract("$number $currency") as? AmountExtractionResult.Found)?.amount
                if (amount?.cents != cents) return@mapNotNull null
                val prefix = folded.substring(0, match.range.first)
                val suffix = folded.substring(match.range.last + 1)
                val before = words.find(prefix)?.value?.trim() ?: return@mapNotNull null
                val after = when {
                    suffix.isEmpty() || suffix.startsWith('\n') -> "<eol>"
                    else -> nextWord.find(suffix)?.groupValues?.get(1) ?: return@mapNotNull null
                }
                if (before.length > 40 || after.length > 40) return@mapNotNull null
                val alias = if (suffixAlias.isEmpty()) prefixAlias else ":$suffixAlias"
                val candidate = BankLearnedFormat(before, after, alias, currency, direction.wireName, kind.wireName)
                candidate.takeIf { it.amount(text)?.cents == cents }
            }.singleOrNull()
        }
    }

    fun toJson(): JsonObject = buildJsonObject {
        put("before", before)
        put("after", after)
        put("alias", alias)
        put("currency", currency)
        put("direction", direction)
        put("kind", kind)
    }

    /** Riusa i controlli del parser, compresi saldo, valuta, importi concorrenti e precisione. */
    fun amount(text: String): ParsedAmount? {
        val folded = TextNormalizer.foldForMatch(text)
        val suffixAlias = alias.startsWith(":")
        val marker = Regex.escape(alias.removePrefix(":"))
        val number = """([0-9]+(?:[.,][0-9]+)*)(?![0-9.,])"""
        val value = if (suffixAlias) number + marker else marker + number
        val right = if (after == "<eol>") """(?=\n|$)""" else "(?= +" + Regex.escape(after) + """\b)"""
        val pattern = """(?<![\p{L}\p{N}])""" + Regex.escape(before) + " +(" + value + ")" + right
        val match = Regex(pattern).findAll(folded).singleOrNull() ?: return null
        val canonicalAmount = "${match.groupValues[2]} $currency"
        val canonical = folded.replaceRange(requireNotNull(match.groups[1]).range, canonicalAmount)
        val amount = (AmountParser.extract(canonical) as? AmountExtractionResult.Found)?.amount ?: return null
        val expected = (AmountParser.extract(canonicalAmount) as? AmountExtractionResult.Found)?.amount
        return amount.takeIf { it == expected }
    }
}

data class BankFormatCandidate(
    val id: Long,
    val titleKey: String,
    val spec: BankLearnedFormat,
    val consolidated: Boolean,
    val amountDisabled: Boolean,
)

data class BankFormatConfirmation(val cents: Long, val currency: String, val direction: String)

data class BankFormatFeedback(
    val templateId: Long?,
    val titleKey: String,
    val spec: BankLearnedFormat?,
    val correctedAmount: Boolean,
    val amountApplied: Boolean,
) {
    fun toJson(): JsonObject = buildJsonObject {
        templateId?.let { put("templateId", it) }
        put("titleKey", titleKey)
        spec?.let { put("spec", it.toJson()) }
        put("correctedAmount", correctedAmount)
        put("amountApplied", amountApplied)
    }

    companion object {
        fun fromJson(raw: JsonObject): BankFormatFeedback? {
            val titleKey = raw.text("titleKey") ?: return null
            return BankFormatFeedback(
                (raw["templateId"] as? JsonPrimitive)?.longOrNull,
                titleKey,
                (raw["spec"] as? JsonObject)?.let(BankLearnedFormat::fromJson),
                (raw["correctedAmount"] as? JsonPrimitive)?.booleanOrNull == true,
                (raw["amountApplied"] as? JsonPrimitive)?.booleanOrNull == true,
            )
        }
    }
}

private fun JsonObject.text(name: String): String? =
    (get(name) as? JsonPrimitive)?.takeIf { it.isString }?.content
