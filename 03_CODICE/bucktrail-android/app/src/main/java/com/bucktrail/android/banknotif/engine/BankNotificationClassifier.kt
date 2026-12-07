package com.bucktrail.android.banknotif.engine

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** S-83f1 · Classe del messaggio (§25.1). Stessi nomi di iOS (`BankMessageClass`). */
enum class MessageClass(val wireName: String) {
    SECURITY("security"), DECLINED("declined"), REQUEST("request"), REMINDER("reminder"), BALANCE("balance"),
    DOCUMENT("document"), MARKETING("marketing"), STATUS("status"), MOVEMENT("movement"), INTERNAL("internal"),
    UNKNOWN("unknown"), NOISE("noise"), LEARNED_IGNORE("learnedIgnore")
}

/** Ruolo della controparte (§26.3). */
enum class CounterpartyRole(val wireName: String) { MERCHANT("merchant"), PAYEE("payee"), PAYER("payer") }

/** Lessico condiviso iOS/Android (`bank-lexicon-v1.json`, §25.3). Termini già piegati per il confronto. */
class BankLexicon private constructor(
    val terms: Map<String, List<String>>,
    val movementKinds: List<MovementTerm>,
) {
    data class MovementTerm(val term: String, val kind: MovementKind, val incoming: Boolean)

    fun contains(name: String, folded: String): Boolean = terms[name].orEmpty().any { folded.contains(it) }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }
        val EMPTY = BankLexicon(emptyMap(), emptyList())

        /** Installato dalla cassetta all'avvio (asset dell'app); se manca restano le regole scritte nel motore. */
        @Volatile
        var shared: BankLexicon = BankLexicon::class.java.getResourceAsStream("/bank-lexicon-v1.json")
            ?.bufferedReader(Charsets.UTF_8)?.use { parseJson(it.readText()) } ?: EMPTY

        fun parseJson(raw: String): BankLexicon {
            val classes = json.parseToJsonElement(raw).jsonObject["classes"]?.jsonObject ?: return EMPTY
            val terms = classes.mapValues { (_, entries) ->
                entries.jsonArray.mapNotNull { el ->
                    el.jsonObject["t"]?.jsonPrimitive?.content?.let(TextNormalizer::foldForMatch)
                }
            }
            fun kinds(name: String, incoming: Boolean) = classes[name]?.jsonArray.orEmpty().mapNotNull { el ->
                val o = el.jsonObject
                val raw = o["k"]?.jsonPrimitive?.content
                val term = o["t"]?.jsonPrimitive?.content ?: return@mapNotNull null
                MovementTerm(
                    TextNormalizer.foldForMatch(term),
                    MovementKind.entries.firstOrNull { it.wireName == raw } ?: MovementKind.UNKNOWN,
                    incoming,
                )
            }
            return BankLexicon(terms, kinds("movementIn", true) + kinds("movementOut", false))
        }
    }
}

/** Strato 1 (§25.2): il primo passo che decide vince. */
object BankNotificationClassifier {
    fun isSecurity(folded: String, lexicon: BankLexicon): Boolean =
        NoiseFilter.isSecurity(folded) || lexicon.contains("security", folded)

    fun titleKey(envelope: NotificationEnvelope): String =
        skeleton(TextNormalizer.normalizeWorkingText(envelope.title, "", ""), null)

    fun classify(
        folded: String,
        hasAmount: Boolean,
        hasMovementWord: Boolean,
        learnedIgnore: Boolean,
        lexicon: BankLexicon,
    ): MessageClass {
        if (folded.isBlank()) return MessageClass.NOISE
        if (isSecurity(folded, lexicon)) return MessageClass.SECURITY
        if (NoiseFilter.isDeclined(folded) || lexicon.contains("declined", folded)) return MessageClass.DECLINED
        if (lexicon.contains("request", folded)) return MessageClass.REQUEST
        if (learnedIgnore) return MessageClass.LEARNED_IGNORE
        if (lexicon.contains("document", folded)) return if (hasAmount) MessageClass.UNKNOWN else MessageClass.DOCUMENT
        if (lexicon.contains("reminder", folded)) return MessageClass.REMINDER
        if (lexicon.contains("balanceStrong", folded)) return MessageClass.BALANCE
        if (lexicon.contains("marketingStrong", folded)) return MessageClass.MARKETING
        if (lexicon.contains("status", folded)) {
            return if (hasAmount || hasMovementWord) MessageClass.STATUS else MessageClass.NOISE
        }
        if (hasAmount && hasMovementWord) return MessageClass.MOVEMENT
        if (lexicon.contains("balanceWeak", folded) && !hasMovementWord) return MessageClass.BALANCE
        if (lexicon.contains("marketingWeak", folded)) return MessageClass.MARKETING
        if (lexicon.contains("internal", folded)) return MessageClass.INTERNAL
        if (hasAmount) return MessageClass.UNKNOWN
        if (hasMovementWord) return MessageClass.MOVEMENT
        return if (folded.any { it in '0'..'9' }) MessageClass.UNKNOWN else MessageClass.NOISE
    }

    // «Ignora messaggi come questo» (§25.4)

    /** Segnatura completa `fonte|scheletro(titolo)|scheletro(prime 8 parole del corpo)`. */
    fun ignoreSignature(envelope: NotificationEnvelope): String? {
        val source = TextNormalizer.foldForMatch(envelope.sourceId).trim()
        if (source.isEmpty()) return null
        val title = titleKey(envelope)
        val body = skeleton(TextNormalizer.normalizeWorkingText("", envelope.subtitle, envelope.body), 8)
        if (title.isEmpty() && body.isEmpty()) return null
        return "$source|$title|$body"
    }

    /** Ogni parola con cifre → `#`, ogni parola in MAIUSCOLO di almeno 3 lettere → `@`, il resto piegato. */
    fun skeleton(normalized: String, maxWords: Int?): String {
        var words = normalized.split(Regex("""\s+""")).filter { it.isNotEmpty() }
        if (maxWords != null) words = words.take(maxWords)
        return words.joinToString(" ") { word ->
            val letters = word.filter(Char::isLetter)
            when {
                word.any(Char::isDigit) -> "#"
                letters.length >= 3 && letters.all(Char::isUpperCase) -> "@"
                else -> TextNormalizer.foldForMatch(word)
            }
        }
    }

    // Titolo breve (§26.3)

    private val companyForms = setOf(
        "spa", "s.p.a.", "s.p.a", "srl", "s.r.l.", "s.r.l", "snc", "sas", "ltd", "llc", "inc", "gmbh", "ag", "sa", "sl",
        "bv", "plc", "sarl",
    )
    private val addressWords = setOf(
        "via", "viale", "piazza", "piazzale", "corso", "largo", "strada", "str", "street", "st.", "avenue", "ave",
        "road", "rd",
    )
    private val countryCodes = setOf("it", "ita", "lu", "ie", "nl", "de", "fr", "gb", "us", "es", "ch", "at", "be")

    /** Al massimo 3 parole significative del nome grezzo: si ferma a forme societarie, indirizzi e codici numerici. */
    fun shortTitle(raw: String?, cleaned: String): String {
        if (raw == null) return cleaned
        val kept = mutableListOf<String>()
        for (word in raw.split(Regex("""\s+""")).filter { it.isNotEmpty() }) {
            val folded = TextNormalizer.foldForMatch(word).trim(',', ';', ':')
            if (folded in companyForms || folded in addressWords) break
            if (word.any(Char::isDigit)) break
            kept.add(word)
            if (kept.size == 3) break
        }
        while (kept.size > 1 && TextNormalizer.foldForMatch(kept.last()) in countryCodes) kept.removeAt(kept.lastIndex)
        val title = MerchantNameCleaner.clean(kept.joinToString(" "))
        return title.ifEmpty { cleaned }
    }
}
