package com.bucktrail.android.domain

import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID

/**
 * Export CSV (§5.6): intestazione localizzata, tutti i campi tra virgolette, difesa dalle formule dei fogli di calcolo.
 * S-80o: con almeno uno split due colonne in coda (ruolo, quota personale), come iOS `SplitExport.csvValues`.
 */
object CsvExport {
    class Labels(
        val headers: List<String>, val expense: String, val income: String, val yes: String, val no: String,
        val splitHeaders: List<String> = emptyList(), val splitExpense: String = "", val reimbursement: String = "",
        val category: (String) -> String,
    )

    const val FILE_NAME = "transazioni.csv"
    private val dateFormat = DateTimeFormatter.ofPattern("dd/MM/yyyy")

    /** Racchiude tra `"` (raddoppiati all'interno); prefissa con `'` se inizia con `= + - @ TAB CR LF`. */
    fun escape(field: String): String {
        val s = if (field.isNotEmpty() && field[0] in "=+-@\t\r\n") "'$field" else field
        return "\"" + s.replace("\"", "\"\"") + "\""
    }

    /** Tutte le transazioni (anche pianificate e trasferimenti), dalla più recente; importo positivo con punto e 2 decimali. */
    fun build(
        transactions: List<TransactionData>, accountNames: Map<String, String>, zone: ZoneId, labels: Labels,
        splitIndex: SplitIndex = SplitIndex.EMPTY,
    ): String {
        val withSplits = !splitIndex.isEmpty
        val headers = if (withSplits) labels.headers + labels.splitHeaders else labels.headers
        val sb = StringBuilder(headers.joinToString(",") { escape(it) }).append('\n')
        for (t in transactions.sortedWith(compareByDescending<TransactionData> { it.date }.thenByDescending { it.createdAt })) {
            sb.append(
                listOf(
                    dateFormat.format(t.date.atZone(zone)), t.name, Amounts.fixedFractionString(t.amount),
                    if (t.type == Amounts.TYPE_EXPENSE) labels.expense else labels.income, labels.category(t.category),
                    t.accountId?.let { accountNames[it] }.orEmpty(), if (t.isDone) labels.yes else labels.no, t.recurringFrequency,
                ).let { if (withSplits) it + splitValues(t.id, splitIndex, labels) else it }.joinToString(",") { escape(it) },
            ).append('\n')
        }
        return sb.toString()
    }

    /** `[ruolo, quota]`: spesa divisa valida → `S`; rimborso valido → eccedenza (quanto conta come entrata); altro → vuoto. */
    fun splitValues(transactionId: String, index: SplitIndex, labels: Labels): List<String> {
        val id = runCatching { UUID.fromString(transactionId) }.getOrNull() ?: return listOf("", "")
        index.splitResultForExpense(id)?.takeIf { it.isValid }?.let { return listOf(labels.splitExpense, Amounts.fixedFractionString(it.countedExpense)) }
        index.reimbursementOutcome(id)?.let { return listOf(labels.reimbursement, Amounts.fixedFractionString(it.excess)) }
        return listOf("", "")
    }
}

/** Scrittore JSON con la stessa forma di `JSONEncoder([.prettyPrinted, .sortedKeys])`: indentazione 2, `"chiave" : valore`, chiavi ordinate. */
object PrettyJson {
    /** Numero già formattato (nessuna virgolette). */
    class Num(val text: String)

    fun write(value: Any?, indent: Int = 0): String = buildString { writeTo(this, value, indent) }

    /** Stesso testo di [write], scritto un pezzo alla volta su [out] (file grandi senza costruire tutta la stringa). */
    fun writeTo(out: Appendable, value: Any?, indent: Int = 0) {
        when (value) {
            null -> out.append("null")
            is Boolean -> out.append(value.toString())
            is Num -> out.append(value.text)
            is String -> appendQuoted(out, value)
            is Map<*, *> -> if (value.isEmpty()) {
                out.append("{\n").append("  ".repeat(indent)).append('}')
            } else {
                val pad = "  ".repeat(indent + 1)
                out.append("{\n")
                value.entries.sortedBy { it.key as String }.forEachIndexed { index, entry ->
                    if (index > 0) out.append(",\n")
                    out.append(pad)
                    appendQuoted(out, entry.key as String)
                    out.append(" : ")
                    writeTo(out, entry.value, indent + 1)
                }
                out.append('\n').append("  ".repeat(indent)).append('}')
            }
            is List<*> -> if (value.isEmpty()) {
                out.append("[\n").append("  ".repeat(indent)).append(']')
            } else {
                val pad = "  ".repeat(indent + 1)
                out.append("[\n")
                value.forEachIndexed { index, item ->
                    if (index > 0) out.append(",\n")
                    out.append(pad)
                    writeTo(out, item, indent + 1)
                }
                out.append('\n').append("  ".repeat(indent)).append(']')
            }
            else -> appendQuoted(out, value.toString())
        }
    }

    private fun appendQuoted(sb: Appendable, s: String) {
        sb.append('"')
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
        sb.append('"')
    }
}
