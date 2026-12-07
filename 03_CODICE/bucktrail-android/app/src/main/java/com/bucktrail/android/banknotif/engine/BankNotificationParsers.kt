package com.bucktrail.android.banknotif.engine

import java.math.BigDecimal
import java.math.RoundingMode
import java.security.MessageDigest
import java.text.Normalizer

object TextNormalizer {
    const val MAX_LENGTH = 2_000
    private val fullCardNumber = Regex("""\b(?:[0-9]{4}[ -][0-9]{6}[ -][0-9]{5}|[0-9]{4}(?:[ -][0-9]{4}){2,4}(?:[ -][0-9]{3})?|[0-9]{12,})\b""")

    fun normalizeWorkingText(title: String, subtitle: String, body: String): String {
        val raw = listOf(title, subtitle, body).filter { it.isNotEmpty() }.joinToString("\n")
        val truncated = if (raw.length > MAX_LENGTH) raw.substring(0, MAX_LENGTH) else raw
        val sb = StringBuilder(truncated.length)
        var lastWasSpace = false
        for (ch in truncated) {
            when {
                ch == '\r' -> continue
                ch == '\n' -> {
                    if (lastWasSpace && sb.isNotEmpty() && sb[sb.length - 1] == ' ') {
                        sb.setLength(sb.length - 1)
                    }
                    sb.append('\n')
                    lastWasSpace = false
                }
                ch in '\u200B'..'\u200F' || ch == '\u2060' || ch == '\uFEFF' -> continue
                ch.code < 0x20 && ch != '\t' -> continue
                ch == '\u00A0' || ch == '\u202F' || ch == '\u2009' || ch == '\t' || ch == ' ' -> {
                    if (!lastWasSpace) {
                        sb.append(' ')
                        lastWasSpace = true
                    }
                }
                else -> {
                    when {
                        ch == '\u066B' -> sb.append('.')
                        ch == '\u066C' -> sb.append(',')
                        ch == '\uFFE5' -> sb.append('¥')
                        ch in '\uFF01'..'\uFF5E' -> sb.append((ch.code - 0xFEE0).toChar())
                        ch.isDigit() -> sb.append(ch.digitToInt())
                        else -> sb.append(ch)
                    }
                    lastWasSpace = false
                }
            }
        }
        return fullCardNumber.replace(sb.toString().trim(), "[CARD]")
    }

    fun foldForMatch(text: String): String {
        val nfd = Normalizer.normalize(text, Normalizer.Form.NFD)
        val out = StringBuilder(nfd.length)
        for (ch in nfd) {
            val type = Character.getType(ch)
            if (type == Character.NON_SPACING_MARK.toInt()) continue
            out.append(ch.lowercaseChar())
        }
        return out.toString()
    }

    /** Maschera IBAN, PAN e sequenze di >= 6 cifre nel testo teach (§13.1). */
    fun maskForTeach(text: String): String {
        var masked = text.replace(Regex("""(?i)\b[A-Z]{2}\d{2}[A-Z0-9]{10,30}\b"""), "[IBAN]")
        masked = masked.replace(Regex("""(?i)\b((?:cvv|cvc|otp|pin)[ :#=\-]*)[0-9]{3,8}\b"""), "$1••••")
        masked = masked.replace(Regex("""\d{6,}"""), "••••")
        return masked.take(400)
    }
}

object NoiseFilter {
    private val codeKeywords = listOf(
        "codice di sicurezza", "codice di verifica", "codice dispositivo",
        "3d secure", "securecode", "one-time", "passcode", "password",
        "codice", "otp", "pin", "3ds", "verification code", "security code"
    )

    private val approvalOrLoginKeywords = listOf(
        "autorizza l'operazione", "conferma l'operazione", "approva",
        "tocca per verificare", "tap to verify", "conferma il pagamento",
        "nuovo dispositivo", "operazione sospetta", "paga con postepay",
        "nuovo accesso", "accesso al tuo conto", "login"
    )

    private val declinedKeywords = listOf(
        "rifiutat", "negat", "non autorizzat", "declined",
        "non andat", "fallit", "annullat"
    )

    private val refundKeywords = listOf("storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit")

    private val reminderOrPromoKeywords = listOf(
        "promemoria", "ti ricordiamo", "verra addebitat", "sara addebitat",
        "in scadenza", "scade", "riepilogo", "estratto conto disponibile",
        "iocontrollo", "offerta", "promo", "scopri", "pagopa"
    )

    val movementKeywords = listOf(
        "ricevuto un bonifico", "bonifico ricevuto", "bonifico in entrata",
        "accredito", "accreditat", "a tuo favore", "received", "credited", "money in",
        "stipendio", "pensione", "hai ricevuto", "ti ha inviato", "ricarica ricevuta", "ricarica di", "ricarica completata", "ricarica conto", "top-up of", "top up of", "topped up", "added money", "sent you",
        "storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit",
        "ordine di bonifico", "bonifico disposto", "disposto", "bonifico inviato",
        "hai inviato", "you sent", "transfer sent", "bonifico",
        "prelievo", "prelevat", "atm", "bancomat", "withdrawal", "cash withdrawal",
        "addebito diretto", "sdd", "domiciliazione", "direct debit",
        "pagamento", "pagato", "acquisto", "autorizzat", "utilizzo carta",
        "speso", "spesa di", "addebit", "you spent", "you paid",
        "payment", "purchase", "card transaction", "movimento", "importo"
    )

    private val isolatedCodeDigits = Regex("""(?<![0-9€$£.,])\b\d{4,8}\b(?![.,]\d|\s?(?:€|eur|euro|\$|usd|£|gbp|chf))""")

    fun containsAuthenticationCode(foldedText: String): Boolean {
        val securityText = foldedText.replace(Regex("""\bcodice (?:dell['’])?operazione\b"""), "")
        return codeKeywords.any { securityText.contains(it) } && isolatedCodeDigits.containsMatchIn(foldedText)
    }

    /** Sicurezza (§25.1 `security`): codici, approvazioni, accessi. Vince su tutto, anche con un importo. */
    fun isSecurity(foldedText: String): Boolean {
        if (containsAuthenticationCode(foldedText)) return true
        if (approvalOrLoginKeywords.any { foldedText.contains(it) }) return true
        if (foldedText.contains("richiesta di autorizzazione") &&
            (foldedText.contains("conferma") || foldedText.contains("approva") || foldedText.contains("tocca"))
        ) {
            return true
        }
        return verifyWord.containsMatchIn(foldedText) && !foldedText.contains("verified")
    }

    /** Operazione rifiutata (§25.1 `declined`), salvo storni e rimborsi. */
    fun isDeclined(foldedText: String): Boolean =
        declinedKeywords.any { foldedText.contains(it) } && refundKeywords.none { foldedText.contains(it) }

    private val verifyWord = Regex("""\bverify\b""")

    fun shouldDrop(foldedText: String): Boolean {
        if (foldedText.isBlank()) return true
        if (isSecurity(foldedText) || isDeclined(foldedText)) return true
        // 4. Promemoria / futuro / riepilogo / promo / PagoPA
        if (reminderOrPromoKeywords.any { foldedText.contains(it) }) {
            return true
        }
        if (foldedText.contains("cashback") && movementKeywords.none { foldedText.contains(it) }) {
            return true
        }
        // 5. Nessuna cifra ASCII e nessuna parola di movimento -> drop silenzioso
        val hasAsciiDigit = foldedText.any { it in '0'..'9' }
        val hasMovementWord = movementKeywords.any { foldedText.contains(it) }
        if (!hasAsciiDigit && !hasMovementWord) {
            return true
        }
        return false
    }
}

sealed interface AmountExtractionResult {
    data class Found(val amount: ParsedAmount) : AmountExtractionResult
    data object None : AmountExtractionResult
    data object Ambiguous : AmountExtractionResult
    data object InvalidValue : AmountExtractionResult
}

/**
 * Estrazione importi rigorosamente con `BigDecimal` (mai `Double`, §7.2).
 */
object AmountParser {
    private val maxAmount = BigDecimal("1000000000.00")
    private val isoCurrencies = setOf(
        "EUR", "USD", "GBP", "CHF", "JPY", "KRW", "CAD", "AUD", "PLN",
        "SEK", "NOK", "DKK", "CZK", "HUF", "RON", "BRL", "MXN", "INR", "CNY",
        "NZD", "HKD", "SGD", "EGP", "RUB", "AED", "SAR", "TRY", "ZAR", "HRK", "GEL"
    )
    private val excludedPrecedingWords = listOf(
        "saldo", "disponibil", "residuo", "plafond", "limite", "soglia",
        "balance", "available", "cashback", "commissione", "massimale"
    )

    private val numPattern = """(?:[+\-\u2212][ \t]*)?(?:[0-9]{1,3}(?:[ \t'’][0-9]{3})+|[0-9]+)(?:[.,][0-9]+)*"""
    private val currencyPattern = """(?:USD|CAD|AUD|NZD|HKD|SGD|MXN|BRL)[ \t]*\$|(?:JPY|CNY)[ \t]*¥|(?:GBP|EGP)[ \t]*£|US\$|CA\$|AU\$|A\$|NZ\$|HK\$|SG\$|MX\$|R\$|Fr\.|€|\$|£|¥|₣|円|元|₹|₽|euro|""" +
        isoCurrencies.sorted().joinToString("|")
    private val prefixRegex = Regex(
        """(?<![A-Za-z0-9.,])($currencyPattern)[ \t]*($numPattern)(?![0-9A-Za-z.,])""", RegexOption.IGNORE_CASE,
    )
    private val suffixRegex = Regex(
        """(?<![A-Za-z0-9.,])($numPattern)[ \t]*($currencyPattern)(?![0-9A-Za-z])""", RegexOption.IGNORE_CASE,
    )

    private data class RawCandidate(val fullRange: IntRange, val numberRange: IntRange, val currency: String)

    private val ambiguousSymbols = mapOf(
        "$" to setOf("USD", "CAD", "AUD", "NZD", "HKD", "SGD", "MXN"),
        "¥" to setOf("JPY", "CNY"),
        "£" to setOf("GBP", "EGP"),
    )

    private fun mapCurrency(raw: String): String {
        val normalized = raw.uppercase().filterNot(Char::isWhitespace)
        if (normalized.length == 4 && normalized.last().toString() in ambiguousSymbols) {
            return normalized.dropLast(1)
        }
        return when (normalized) {
            "€", "EURO" -> "EUR"
            "US$" -> "USD"
            "CA$" -> "CAD"
            "AU$", "A$" -> "AUD"
            "NZ$" -> "NZD"
            "HK$" -> "HKD"
            "SG$" -> "SGD"
            "MX$" -> "MXN"
            "R$" -> "BRL"
            "FR.", "₣" -> "CHF"
            "円" -> "JPY"
            "元" -> "CNY"
            "₹" -> "INR"
            "₽" -> "RUB"
            else -> normalized
        }
    }

    fun extract(normalizedText: String, afterAnchor: String? = null, feeIsMovement: Boolean = false): AmountExtractionResult {
        val searchText = if (!afterAnchor.isNullOrBlank()) {
            val folded = TextNormalizer.foldForMatch(normalizedText)
            val idx = folded.indexOf(TextNormalizer.foldForMatch(afterAnchor))
            if (idx >= 0) normalizedText.substring(minOf(idx + afterAnchor.length, normalizedText.length)) else normalizedText
        } else normalizedText

        val prefixes = prefixRegex.findAll(searchText).map {
            RawCandidate(it.range, requireNotNull(it.groups[2]).range, mapCurrency(it.groupValues[1]))
        }
        val suffixes = suffixRegex.findAll(searchText).map {
            RawCandidate(it.range, requireNotNull(it.groups[1]).range, mapCurrency(it.groupValues[2]))
        }
        val rawCandidates = (prefixes + suffixes).toList()

        val parsed = mutableListOf<ParsedAmount>()
        val settled = mutableListOf<ParsedAmount>()
        var sawInvalidValue = false
        val groups = rawCandidates.groupBy { it.numberRange }.entries.sortedBy { it.key.first }
        for ((numberRange, group) in groups) {
            val role = amountRole(searchText, group.minOf { it.fullRange.first }, feeIsMovement)
            if (role == AmountRole.AUXILIARY) continue
            val compatible = group.map { ambiguousSymbols[it.currency] ?: setOf(it.currency) }
                .reduce { first, second -> first intersect second }
            val overlapsAnotherAmount = group.any { candidate ->
                rawCandidates.any { other ->
                    other.numberRange != numberRange && other.fullRange.first <= candidate.fullRange.last &&
                        candidate.fullRange.first <= other.fullRange.last
                }
            }
            val currency = compatible.singleOrNull()
            if (overlapsAnotherAmount || currency == null) {
                return AmountExtractionResult.Ambiguous
            }
            when (val result = parseNumber(searchText.substring(numberRange), currency)) {
                is NumberParseOutcome.Ok -> {
                    parsed.add(result.amount)
                    if (role == AmountRole.SETTLED) settled.add(result.amount)
                }
                NumberParseOutcome.OutOfRangeOrZero -> sawInvalidValue = true
                NumberParseOutcome.Malformed -> Unit
            }
        }

        if (parsed.isEmpty()) {
            return if (sawInvalidValue) AmountExtractionResult.InvalidValue else AmountExtractionResult.None
        }

        // An explicitly settled value can disambiguate a foreign original, not another charge in the same currency.
        val settledCurrencies = settled.map { it.currency }.toSet()
        val candidates = if (settledCurrencies.size == 1) {
            parsed.filter { it.currency in settledCurrencies }
        } else parsed
        val distinct = candidates.map { it.cents to it.currency }.distinct()
        val signs = candidates.map { it.explicitSign }.filter { it != 0 }.distinct()
        if (distinct.size != 1 || signs.size > 1) return AmountExtractionResult.Ambiguous
        return AmountExtractionResult.Found(candidates.firstOrNull { it.explicitSign != 0 } ?: candidates.first())
    }

    private enum class AmountRole { AUXILIARY, SETTLED, UNSPECIFIED }

    private val roleBoundary = Regex("""[\n;|!?]|\.\s""")
    private val roleLabel = Regex(
        """\b(?:importo (?:addebitato|contabilizzato|definitivo)|addebito|addebitat[oi]|pagamento|pagat[oi]|accredito|accreditat[oi]|bonifico|prelievo|rimborso|charged|debited|posted amount|that used|belastet|payment|paid|refund|saldo|disponibil\w*|residuo|plafond|limite|soglia|balance|available|cashback|commissione|massimale|fee)\b"""
    )

    private fun amountRole(text: String, offset: Int, feeIsMovement: Boolean): AmountRole {
        val prefix = TextNormalizer.foldForMatch(text.substring(maxOf(0, offset - 45), offset))
        val boundary = roleBoundary.findAll(prefix).lastOrNull()?.range?.last?.plus(1) ?: 0
        val label = roleLabel.findAll(prefix, boundary).lastOrNull()?.value ?: return AmountRole.UNSPECIFIED
        if (feeIsMovement && (label == "fee" || label == "commissione")) return AmountRole.UNSPECIFIED
        if (label == "fee" || excludedPrecedingWords.any { label.startsWith(it) }) return AmountRole.AUXILIARY
        if (label in setOf("importo addebitato", "importo contabilizzato", "importo definitivo", "addebitato", "addebitati",
                "charged", "debited", "posted amount", "that used", "belastet")) return AmountRole.SETTLED
        return AmountRole.UNSPECIFIED
    }

    private sealed interface NumberParseOutcome {
        data class Ok(val amount: ParsedAmount) : NumberParseOutcome
        data object OutOfRangeOrZero : NumberParseOutcome
        data object Malformed : NumberParseOutcome
    }

    private fun parseNumber(raw: String, currency: String): NumberParseOutcome {
        var s = raw.trim()
        var sign = 0
        if (s.startsWith("+")) {
            sign = 1
            s = s.substring(1).trim()
        } else if (s.startsWith("-") || s.startsWith("\u2212")) {
            sign = -1
            s = s.substring(1).trim()
        }

        // Remove spaces/apostrophes ONLY if they separate groups of 3 digits
        if (s.contains(' ') || s.contains('\'') || s.contains('’')) {
            val intAndDec = s.split(',', '.')
            val intPart = intAndDec[0]
            val groups = intPart.split(' ', '\'', '’')
            if (groups.size < 2 || groups.first().length !in 1..3 || groups.drop(1).any { it.length != 3 || !it.all(Char::isDigit) }) {
                return NumberParseOutcome.Malformed
            }
            s = s.replace(" ", "").replace("'", "").replace("’", "")
        }

        val hasDot = s.contains('.')
        val hasComma = s.contains(',')

        val normalizedDecimalStr: String = when {
            hasDot && hasComma -> {
                val lastDot = s.lastIndexOf('.')
                val lastComma = s.lastIndexOf(',')
                val decSep = if (lastDot > lastComma) '.' else ','
                val thouSep = if (decSep == '.') ',' else '.'
                val decPos = maxOf(lastDot, lastComma)
                val intPart = s.substring(0, decPos)
                val fracPart = s.substring(decPos + 1)
                if (fracPart.contains(thouSep) || fracPart.isEmpty() || !fracPart.all(Char::isDigit)) {
                    return NumberParseOutcome.Malformed
                }
                if (fracPart.length > 2) return NumberParseOutcome.OutOfRangeOrZero
                val groups = intPart.split(thouSep)
                if (groups.first().length !in 1..3 || groups.drop(1).any { it.length != 3 || !it.all(Char::isDigit) }) {
                    return NumberParseOutcome.Malformed
                }
                groups.joinToString("") + "." + fracPart
            }
            hasDot || hasComma -> {
                val sep = if (hasDot) '.' else ','
                val parts = s.split(sep)
                if (parts.any { it.isEmpty() || !it.all(Char::isDigit) }) {
                    return NumberParseOutcome.Malformed
                }
                if (parts.size == 2) {
                    val frac = parts[1]
                    when {
                        frac.length in 1..2 -> "${parts[0]}.${frac}"
                        frac.length == 3 -> {
                            if (parts[0].length !in 1..3) return NumberParseOutcome.Malformed
                            parts[0] + parts[1]
                        }
                        else -> return NumberParseOutcome.Malformed
                    }
                } else {
                    // Multiple separators -> thousands groups of 3
                    if (parts.first().length !in 1..3 || parts.drop(1).any { it.length != 3 }) {
                        return NumberParseOutcome.Malformed
                    }
                    parts.joinToString("")
                }
            }
            else -> {
                if (s.isEmpty() || !s.all(Char::isDigit)) return NumberParseOutcome.Malformed
                s
            }
        }

        val bd = runCatching { BigDecimal(normalizedDecimalStr) }.getOrNull() ?: return NumberParseOutcome.Malformed
        if (bd.scale() > 2) return NumberParseOutcome.OutOfRangeOrZero
        val scaled = bd.setScale(2, RoundingMode.UNNECESSARY)
        if (scaled <= BigDecimal.ZERO || scaled > maxAmount) return NumberParseOutcome.OutOfRangeOrZero
        val cents = scaled.movePointRight(2).longValueExact()
        return NumberParseOutcome.Ok(ParsedAmount(scaled, cents, currency, sign))
    }
}

object MerchantNameCleaner {
    private val leadingPrefixes = listOf(
        Regex("""^(?:pos|pagobancomat|bancomat|carta|card|acquisto|pagamento)\s+""", RegexOption.IGNORE_CASE),
        Regex("""^(?:sumup|paypal|sq|zettle|crv|izettle|nexi)\s*[\*_]\s*""", RegexOption.IGNORE_CASE)
    )
    private val trailingCountry = Regex("""\s+(?:IT|LU|IE|NL|DE|FR|GB|US|ES|CH|AT|BE)\s*$""")

    fun clean(raw: String): String {
        var s = raw.trim()
        s = s.replace(Regex("""<[^>]*>"""), " ")
        for (rx in leadingPrefixes) {
            s = s.replace(rx, "")
        }
        // Strip masked cards (***1234, ••1234), long numeric codes (>= 6 digits), *123456
        s = s.replace(Regex("""(?:\*{2,}|•{2,})\d{3,4}"""), " ")
        s = s.replace(Regex("""\*\d{4,}"""), " ")
        s = s.replace(Regex("""\b\d{6,}\b"""), " ")
        // Strip inline dates/times
        s = s.replace(Regex("""\b\d{1,2}[/.]\d{1,2}(?:[/.]\d{2,4})?\b"""), " ")
        s = s.replace(Regex("""\b\d{1,2}[:.]\d{2}\b"""), " ")
        s = s.replace(trailingCountry, "")
        s = s.replace(Regex("""\s+"""), " ").trim(' ', '.', ',', '-', ':', ';')

        // Title-case if ALL CAPS (ignoring non-letters)
        val letters = s.filter { it.isLetter() }
        if (letters.isNotEmpty() && letters.all { it.isUpperCase() }) {
            s = s.lowercase().split(' ').joinToString(" ") { word ->
                word.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
            }
        }
        return s.take(60).trim()
    }

    fun memoryKey(cleanedMerchant: String): String? {
        val folded = TextNormalizer.foldForMatch(cleanedMerchant).replace(Regex("""\s+"""), " ").trim()
        return folded.takeIf { it.length >= 2 }
    }
}

object Fingerprint {
    private val operationReference = Regex(
        """\b(?:id operazione|riferimento operazione|transaction id)(?:[ \t]*[:#][ \t]*|[ \t]+)([a-z0-9][a-z0-9-]{7,39})(?![a-z0-9-])"""
    )

    fun operationHash(folded: String, envelope: NotificationEnvelope): String? {
        val references = operationReference.findAll(folded).map { it.groupValues[1] }
            .filter { ref -> ref.any(Char::isDigit) }.toSet()
        val reference = references.singleOrNull() ?: return null
        return hash(listOf(envelope.channel.wireName, envelope.sourceId, reference))
    }

    fun deliveryHash(envelope: NotificationEnvelope): String? {
        val identity = envelope.deliveryIdentity?.takeIf { it.isNotEmpty() } ?: return null
        return hash(listOf(envelope.channel.wireName, envelope.sourceId, identity,
            envelope.title, envelope.subtitle, envelope.body))
    }

    private fun hash(fields: List<String>): String {
        val payload = fields.joinToString("") { "${it.toByteArray(Charsets.UTF_8).size}:$it" }
        val digest = MessageDigest.getInstance("SHA-256").digest(payload.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun compute(
        channel: NotificationChannel,
        sourceId: String,
        direction: MovementDirection,
        amountCents: Long,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        eventAtEpochSeconds: Long
    ): String {
        val bucket = eventAtEpochSeconds / 600L
        return computeWithBucket(channel, sourceId, direction, amountCents, currency, last4, normalizedMerchant, bucket)
    }

    fun computeWithBucket(
        channel: NotificationChannel,
        sourceId: String,
        direction: MovementDirection,
        amountCents: Long,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        bucket: Long
    ): String {
        val canonical = listOf(
            channel.wireName,
            sourceId.lowercase(),
            direction.wireName,
            amountCents.toString(),
            currency.uppercase(),
            last4.orEmpty(),
            normalizedMerchant,
            bucket.toString()
        ).joinToString("|")
        val digest = MessageDigest.getInstance("SHA-256").digest(canonical.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun matchesRecent(
        existingFingerprint: String,
        channel: NotificationChannel,
        sourceId: String,
        direction: MovementDirection,
        amountCents: Long,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        eventAtEpochSeconds: Long
    ): Boolean {
        val bucket = eventAtEpochSeconds / 600L
        val cur = computeWithBucket(channel, sourceId, direction, amountCents, currency, last4, normalizedMerchant, bucket)
        if (existingFingerprint == cur) return true
        val prev = computeWithBucket(channel, sourceId, direction, amountCents, currency, last4, normalizedMerchant, bucket - 1L)
        return existingFingerprint == prev
    }
}
