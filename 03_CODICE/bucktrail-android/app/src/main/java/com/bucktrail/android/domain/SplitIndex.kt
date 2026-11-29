package com.bucktrail.android.domain

import java.math.BigDecimal
import java.text.Normalizer
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale
import java.util.UUID

/** Riepilogo puro per persona dei crediti aperti (§6.6, casi 30–31). */
data class SplitPersonCreditItem(
    val splitId: UUID,
    val expenseTransactionId: UUID,
    val participantId: UUID,
    val participantOrder: Int,
    val remaining: BigDecimal,
)

data class SplitPersonSummary(
    /** Chiave univoca stabile: `"named:<norm>"` per nomi raggruppati, `"unnamed:<splitId>:<participantId>"` per senza nome. */
    val id: String,
    /** Nome mostrato (`""` se senza nome → la UI calcola «Persona N»). */
    val displayName: String,
    val isNamed: Boolean,
    val totalRemaining: BigDecimal,
    val items: List<SplitPersonCreditItem>,
)

/**
 * Punto unico per tutti i consumatori di spese divise (§4.5–§4.6, §8, caso 51, caso 52).
 * Traduzione 1:1 di `MoneyTracker/Splits/SplitIndex.swift` (zero Room, BigDecimal ovunque).
 */
class SplitIndex private constructor(
    val resultsBySplitId: Map<UUID, SplitResult>,
    val primarySplitIdByExpenseId: Map<UUID, UUID>,
    val allSplitIdsByExpenseId: Map<UUID, List<UUID>>,
    val reimbursementOutcomeByTxId: Map<UUID, SplitPaymentOutcome>,
    private val expensesById: Map<UUID, SplitTxSnapshot>,
) {
    // MARK: - Consumer API (§8)

    /**
     * Importo che conta in statistiche, budget e totali Movimenti/Fisse (§4.5, §8, Q1):
     * - uscita divisa valida → `S` (`countedExpense`);
     * - rimborso valido di uno split valido → `excess` (0 se nessuna eccedenza);
     * - tutto il resto (movimenti normali, split non validi/orfani) → `tx.amount`.
     */
    fun statsAmount(tx: SplitTxSnapshot): BigDecimal =
        statsAmount(tx.id, tx.amount)

    fun statsAmount(transactionId: UUID, originalAmount: BigDecimal): BigDecimal {
        val splitId = primarySplitIdByExpenseId[transactionId]
        if (splitId != null) {
            val result = resultsBySplitId[splitId]
            if (result != null && result.isValid) return result.countedExpense
        }
        val outcome = reimbursementOutcomeByTxId[transactionId]
        if (outcome != null) return outcome.excess
        return originalAmount
    }

    fun statsAmount(transactionId: String, originalAmount: BigDecimal): BigDecimal {
        val id = runCatching { UUID.fromString(transactionId) }.getOrNull() ?: return originalAmount
        return statsAmount(id, originalAmount)
    }

    fun isSplitExpense(transactionId: UUID): Boolean =
        primarySplitIdByExpenseId.containsKey(transactionId)

    fun isSplitExpense(transactionId: String): Boolean =
        runCatching { UUID.fromString(transactionId) }.getOrNull()?.let(::isSplitExpense) ?: false

    fun splitResultForExpense(transactionId: UUID): SplitResult? =
        primarySplitIdByExpenseId[transactionId]?.let { resultsBySplitId[it] }

    fun hasDuplicateSplits(expenseId: UUID): Boolean =
        (allSplitIdsByExpenseId[expenseId]?.size ?: 0) > 1

    fun isReimbursement(transactionId: UUID): Boolean =
        reimbursementOutcomeByTxId.containsKey(transactionId)

    fun reimbursementOutcome(transactionId: UUID): SplitPaymentOutcome? =
        reimbursementOutcomeByTxId[transactionId]

    fun result(splitId: UUID): SplitResult? =
        resultsBySplitId[splitId]

    /**
     * Crediti aperti inclusi nella previsione («a conti fatti», §4.6, A8, caso 22, caso 25):
     * somma `C` degli split validi, Aperti, il cui conto spesa è in `includedAccountIds`
     * e la cui spesa conta nella previsione del mese (`isDone` oppure pianificata nel mese di `projectionDay`).
     */
    fun openCredits(
        includedAccountIds: Set<UUID>,
        projectionDay: LocalDate,
        zone: ZoneId = ZoneId.systemDefault(),
    ): BigDecimal {
        val targetMonth = YearMonth.from(projectionDay)
        var total = BigDecimal.ZERO
        for (result in resultsBySplitId.values) {
            if (!result.isValid || result.status != SplitStatus.OPEN || result.openCredit.signum() <= 0) continue
            val expense = expensesById[result.expenseTransactionId] ?: continue
            val accountId = expense.accountId ?: continue
            if (accountId !in includedAccountIds) continue
            val countsInMonth = expense.isDone || YearMonth.from(expense.date.atZone(zone)) == targetMonth
            if (countsInMonth) {
                total = total.add(result.openCredit)
            }
        }
        return total
    }

    /**
     * Riepilogo per persona dei crediti aperti (§6.6, casi 30–31):
     * raggruppa per nome normalizzato (spazi/maiuscole/accenti ignorati); senza nome resta per spesa.
     */
    fun personSummaries(): List<SplitPersonSummary> {
        val namedDisplayByKey = LinkedHashMap<String, String>()
        val namedItemsByKey = LinkedHashMap<String, MutableList<SplitPersonCreditItem>>()
        val unnamedSummaries = ArrayList<SplitPersonSummary>()

        val openResults = resultsBySplitId.values
            .filter { it.isValid && it.status == SplitStatus.OPEN }
            .sortedWith(
                Comparator { lhs, rhs ->
                    val d1 = expensesById[lhs.expenseTransactionId]?.date ?: Instant.EPOCH
                    val d2 = expensesById[rhs.expenseTransactionId]?.date ?: Instant.EPOCH
                    val cmpDate = d2.compareTo(d1) // più recente prima
                    if (cmpDate != 0) cmpDate else lhs.splitId.toString().compareTo(rhs.splitId.toString())
                },
            )

        for (result in openResults) {
            for (p in result.participants) {
                if (p.remaining.signum() <= 0) continue
                val item = SplitPersonCreditItem(
                    splitId = result.splitId,
                    expenseTransactionId = result.expenseTransactionId,
                    participantId = p.id,
                    participantOrder = p.order,
                    remaining = p.remaining,
                )
                val trimmed = p.name.trim()
                if (trimmed.isEmpty()) {
                    unnamedSummaries.add(
                        SplitPersonSummary(
                            id = "unnamed:${result.splitId}:${p.id}",
                            displayName = "",
                            isNamed = false,
                            totalRemaining = p.remaining,
                            items = listOf(item),
                        ),
                    )
                } else {
                    val norm = normalizePersonName(trimmed)
                    if (!namedDisplayByKey.containsKey(norm)) {
                        namedDisplayByKey[norm] = trimmed
                    }
                    namedItemsByKey.getOrPut(norm) { ArrayList() }.add(item)
                }
            }
        }

        val namedSummaries = namedItemsByKey.map { (key, items) ->
            var total = BigDecimal.ZERO
            for (item in items) total = total.add(item.remaining)
            SplitPersonSummary(
                id = "named:$key",
                displayName = namedDisplayByKey[key] ?: key,
                isNamed = true,
                totalRemaining = total,
                items = items,
            )
        }.sortedWith(
            Comparator { lhs, rhs ->
                val cmpAmt = rhs.totalRemaining.compareTo(lhs.totalRemaining)
                if (cmpAmt != 0) cmpAmt else lhs.id.compareTo(rhs.id)
            },
        )

        return namedSummaries + unnamedSummaries
    }

    val isEmpty: Boolean get() = resultsBySplitId.isEmpty()

    companion object {
        // CoreFoundation's boundary for stripping all marks from a folded character cluster.
        private const val DIACRITIC_FOLD_LIMIT = 0x0510
        private val whitespace = Regex("\\s+")

        val EMPTY = SplitIndex(
            resultsBySplitId = emptyMap(),
            primarySplitIdByExpenseId = emptyMap(),
            allSplitIdsByExpenseId = emptyMap(),
            reimbursementOutcomeByTxId = emptyMap(),
            expensesById = emptyMap(),
        )

        fun build(
            splits: List<SplitSnapshot>,
            payments: List<SplitPaymentSnapshot>,
            transactions: List<SplitTxSnapshot>,
            currencyCode: String = "EUR",
        ): SplitIndex {
            if (splits.isEmpty()) return EMPTY
            return build(
                splits = splits,
                payments = payments,
                transactions = transactions,
                scale = SplitMath.fractionDigits(currencyCode),
            )
        }

        fun build(
            splits: List<SplitSnapshot>,
            payments: List<SplitPaymentSnapshot>,
            transactions: List<SplitTxSnapshot>,
            scale: Int,
        ): SplitIndex {
            if (splits.isEmpty()) return EMPTY

            // Deduplica movimenti per id in modo deterministico
            val txById = HashMap<UUID, SplitTxSnapshot>(transactions.size)
            for (tx in transactions) {
                txById[tx.id] = tx
            }

            // Ordine stabile degli split: (createdAt, id.toString()) — caso 51: vince lo split più vecchio
            val sortedSplits = deduplicateAndSortSplits(splits)

            // Raggruppa gli incassi per splitId in O(n)
            val paymentsBySplitId = HashMap<UUID, MutableList<SplitPaymentSnapshot>>()
            for (payment in payments) {
                paymentsBySplitId.getOrPut(payment.splitId) { ArrayList() }.add(payment)
            }

            val resultsBySplitId = LinkedHashMap<UUID, SplitResult>(sortedSplits.size)
            val primarySplitIdByExpenseId = HashMap<UUID, UUID>()
            val allSplitIdsByExpenseId = HashMap<UUID, MutableList<UUID>>()
            val reimbursementOutcomeByTxId = HashMap<UUID, SplitPaymentOutcome>()
            val claimedExpenseIds = HashSet<UUID>()
            // Insieme unico tra split diversi (S-80a1): un'entrata collegata a due split conta una sola volta
            val usedMoneyTransactionIds = HashSet<UUID>()

            for (split in sortedSplits) {
                allSplitIdsByExpenseId.getOrPut(split.expenseTransactionId) { ArrayList() }.add(split.id)
                val isDuplicate = !claimedExpenseIds.add(split.expenseTransactionId)
                val splitPayments = paymentsBySplitId[split.id] ?: emptyList()

                val result = SplitMath.evaluate(
                    split = split,
                    payments = splitPayments,
                    transactionsById = txById,
                    scale = scale,
                    isDuplicateForExpense = isDuplicate,
                    usedMoneyTransactionIds = usedMoneyTransactionIds,
                )
                resultsBySplitId[split.id] = result

                if (!isDuplicate) {
                    primarySplitIdByExpenseId[split.expenseTransactionId] = split.id
                }

                if (result.isValid) {
                    for (outcome in result.paymentOutcomes) {
                        if (outcome.kind == SplitLimits.PAYMENT_KIND_MONEY && outcome.isEffective) {
                            val txId = outcome.transactionId
                            if (txId != null && !reimbursementOutcomeByTxId.containsKey(txId)) {
                                reimbursementOutcomeByTxId[txId] = outcome
                            }
                        }
                    }
                }
            }

            return SplitIndex(
                resultsBySplitId = resultsBySplitId,
                primarySplitIdByExpenseId = primarySplitIdByExpenseId,
                allSplitIdsByExpenseId = allSplitIdsByExpenseId,
                reimbursementOutcomeByTxId = reimbursementOutcomeByTxId,
                expensesById = txById,
            )
        }

        fun normalizePersonName(raw: String): String {
            val collapsed = raw.trim().replace(whitespace, " ")
            val folded = buildString(collapsed.length) {
                var index = 0
                while (index < collapsed.length) {
                    val codePoint = collapsed.codePointAt(index)
                    val character = String(Character.toChars(codePoint))
                    index += character.length
                    val foldedCharacter = foldNameCharacter(character)
                    append(foldedCharacter)
                    if (codePoint == 0) continue

                    val stripMarks = foldedCharacter.codePointBefore(foldedCharacter.length) < DIACRITIC_FOLD_LIMIT
                    // For a higher, unchanged base Foundation only drops a leading mark below the limit.
                    var stripLeadingMark = foldedCharacter == character
                    while (index < collapsed.length) {
                        val mark = collapsed.codePointAt(index)
                        if (!isGraphemeExtend(mark)) break
                        if (!stripMarks && !(stripLeadingMark && mark < DIACRITIC_FOLD_LIMIT)) {
                            appendCodePoint(mark)
                        }
                        stripLeadingMark = false
                        index += Character.charCount(mark)
                    }
                }
            }
            // Swift string equality also identifies precomposed and decomposed spellings.
            return Normalizer.normalize(folded, Normalizer.Form.NFC)
        }

        private fun foldNameCharacter(character: String): String {
            val decomposed = Normalizer.normalize(character, Normalizer.Form.NFD)
            val first = decomposed.codePointAt(0)
            val base = if (first < DIACRITIC_FOLD_LIMIT) decomposed.substring(0, 1) else character
            // Fold per character to expand ligatures and avoid contextual final sigma.
            return when (base.codePointAt(0)) {
                // Foundation keeps dotless i and these Cyrillic variants distinct.
                0x0131, in 0x1C80..0x1C88 -> base
                0x1E9E -> "ss"
                else -> base.uppercase(Locale.ROOT).lowercase(Locale.ROOT)
            }
        }

        private fun isGraphemeExtend(codePoint: Int): Boolean {
            val search = graphemeExtendBoundaries.binarySearch(codePoint)
            val followingBoundary = if (search >= 0) search + 1 else -search - 1
            return followingBoundary % 2 == 1
        }

        // Inclusive starts and exclusive ends of Foundation's grapheme extenders.
        // On iOS 27.2 these are the scalars removed after "a" by SplitIndex's folding options.
        // Keep the same set on Android devices and JVMs with older Unicode tables.
        private val graphemeExtendBoundaries = intArrayOf(
            0x0300, 0x0370,  0x0483, 0x048A,  0x0591, 0x05BE,  0x05BF, 0x05C0,  0x05C1, 0x05C3,
            0x05C4, 0x05C6,  0x05C7, 0x05C8,  0x0610, 0x061B,  0x064B, 0x0660,  0x0670, 0x0671,
            0x06D6, 0x06DD,  0x06DF, 0x06E5,  0x06E7, 0x06E9,  0x06EA, 0x06EE,  0x0711, 0x0712,
            0x0730, 0x074B,  0x07A6, 0x07B1,  0x07EB, 0x07F4,  0x07FD, 0x07FE,  0x0816, 0x081A,
            0x081B, 0x0824,  0x0825, 0x0828,  0x0829, 0x082E,  0x0859, 0x085C,  0x0897, 0x08A0,
            0x08CA, 0x08E2,  0x08E3, 0x0903,  0x093A, 0x093B,  0x093C, 0x093D,  0x0941, 0x0949,
            0x094D, 0x094E,  0x0951, 0x0958,  0x0962, 0x0964,  0x0981, 0x0982,  0x09BC, 0x09BD,
            0x09BE, 0x09BF,  0x09C1, 0x09C5,  0x09CD, 0x09CE,  0x09D7, 0x09D8,  0x09E2, 0x09E4,
            0x09FE, 0x09FF,  0x0A01, 0x0A03,  0x0A3C, 0x0A3D,  0x0A41, 0x0A43,  0x0A47, 0x0A49,
            0x0A4B, 0x0A4E,  0x0A51, 0x0A52,  0x0A70, 0x0A72,  0x0A75, 0x0A76,  0x0A81, 0x0A83,
            0x0ABC, 0x0ABD,  0x0AC1, 0x0AC6,  0x0AC7, 0x0AC9,  0x0ACD, 0x0ACE,  0x0AE2, 0x0AE4,
            0x0AFA, 0x0B00,  0x0B01, 0x0B02,  0x0B3C, 0x0B3D,  0x0B3E, 0x0B40,  0x0B41, 0x0B45,
            0x0B4D, 0x0B4E,  0x0B55, 0x0B58,  0x0B62, 0x0B64,  0x0B82, 0x0B83,  0x0BBE, 0x0BBF,
            0x0BC0, 0x0BC1,  0x0BCD, 0x0BCE,  0x0BD7, 0x0BD8,  0x0C00, 0x0C01,  0x0C04, 0x0C05,
            0x0C3C, 0x0C3D,  0x0C3E, 0x0C41,  0x0C46, 0x0C49,  0x0C4A, 0x0C4E,  0x0C55, 0x0C57,
            0x0C62, 0x0C64,  0x0C81, 0x0C82,  0x0CBC, 0x0CBD,  0x0CBF, 0x0CC1,  0x0CC2, 0x0CC3,
            0x0CC6, 0x0CC9,  0x0CCA, 0x0CCE,  0x0CD5, 0x0CD7,  0x0CE2, 0x0CE4,  0x0D00, 0x0D02,
            0x0D3B, 0x0D3D,  0x0D3E, 0x0D3F,  0x0D41, 0x0D45,  0x0D4D, 0x0D4E,  0x0D57, 0x0D58,
            0x0D62, 0x0D64,  0x0D81, 0x0D82,  0x0DCA, 0x0DCB,  0x0DCF, 0x0DD0,  0x0DD2, 0x0DD5,
            0x0DD6, 0x0DD7,  0x0DDF, 0x0DE0,  0x0E31, 0x0E32,  0x0E34, 0x0E3B,  0x0E47, 0x0E4F,
            0x0EB1, 0x0EB2,  0x0EB4, 0x0EBD,  0x0EC8, 0x0ECF,  0x0F18, 0x0F1A,  0x0F35, 0x0F36,
            0x0F37, 0x0F38,  0x0F39, 0x0F3A,  0x0F71, 0x0F7F,  0x0F80, 0x0F85,  0x0F86, 0x0F88,
            0x0F8D, 0x0F98,  0x0F99, 0x0FBD,  0x0FC6, 0x0FC7,  0x102D, 0x1031,  0x1032, 0x1038,
            0x1039, 0x103B,  0x103D, 0x103F,  0x1058, 0x105A,  0x105E, 0x1061,  0x1071, 0x1075,
            0x1082, 0x1083,  0x1085, 0x1087,  0x108D, 0x108E,  0x109D, 0x109E,  0x135D, 0x1360,
            0x1712, 0x1716,  0x1732, 0x1735,  0x1752, 0x1754,  0x1772, 0x1774,  0x17B4, 0x17B6,
            0x17B7, 0x17BE,  0x17C6, 0x17C7,  0x17C9, 0x17D4,  0x17DD, 0x17DE,  0x180B, 0x180E,
            0x180F, 0x1810,  0x1885, 0x1887,  0x18A9, 0x18AA,  0x1920, 0x1923,  0x1927, 0x1929,
            0x1932, 0x1933,  0x1939, 0x193C,  0x1A17, 0x1A19,  0x1A1B, 0x1A1C,  0x1A56, 0x1A57,
            0x1A58, 0x1A5F,  0x1A60, 0x1A61,  0x1A62, 0x1A63,  0x1A65, 0x1A6D,  0x1A73, 0x1A7D,
            0x1A7F, 0x1A80,  0x1AB0, 0x1ADE,  0x1AE0, 0x1AEC,  0x1B00, 0x1B04,  0x1B34, 0x1B3E,
            0x1B42, 0x1B45,  0x1B6B, 0x1B74,  0x1B80, 0x1B82,  0x1BA2, 0x1BA6,  0x1BA8, 0x1BAE,
            0x1BE6, 0x1BE7,  0x1BE8, 0x1BEA,  0x1BED, 0x1BEE,  0x1BEF, 0x1BF4,  0x1C2C, 0x1C34,
            0x1C36, 0x1C38,  0x1CD0, 0x1CD3,  0x1CD4, 0x1CE1,  0x1CE2, 0x1CE9,  0x1CED, 0x1CEE,
            0x1CF4, 0x1CF5,  0x1CF8, 0x1CFA,  0x1DC0, 0x1E00,  0x200C, 0x200D,  0x20D0, 0x20F1,
            0x2CEF, 0x2CF2,  0x2D7F, 0x2D80,  0x2DE0, 0x2E00,  0x302A, 0x3030,  0x3099, 0x309B,
            0xA66F, 0xA673,  0xA674, 0xA67E,  0xA69E, 0xA6A0,  0xA6F0, 0xA6F2,  0xA802, 0xA803,
            0xA806, 0xA807,  0xA80B, 0xA80C,  0xA825, 0xA827,  0xA82C, 0xA82D,  0xA8C4, 0xA8C6,
            0xA8E0, 0xA8F2,  0xA8FF, 0xA900,  0xA926, 0xA92E,  0xA947, 0xA952,  0xA953, 0xA954,
            0xA980, 0xA983,  0xA9B3, 0xA9B4,  0xA9B6, 0xA9BA,  0xA9BC, 0xA9BE,  0xA9C0, 0xA9C1,
            0xA9E5, 0xA9E6,  0xAA29, 0xAA2F,  0xAA31, 0xAA33,  0xAA35, 0xAA37,  0xAA43, 0xAA44,
            0xAA4C, 0xAA4D,  0xAA7C, 0xAA7D,  0xAAB0, 0xAAB1,  0xAAB2, 0xAAB5,  0xAAB7, 0xAAB9,
            0xAABE, 0xAAC0,  0xAAC1, 0xAAC2,  0xAAEC, 0xAAEE,  0xAAF6, 0xAAF7,  0xABE5, 0xABE6,
            0xABE8, 0xABE9,  0xABED, 0xABEE,  0xFB1E, 0xFB1F,  0xFE00, 0xFE10,  0xFE20, 0xFE30,
            0xFF9E, 0xFFA0,  0x101FD, 0x101FE,  0x102E0, 0x102E1,  0x10376, 0x1037B,  0x10A01, 0x10A04,
            0x10A05, 0x10A07,  0x10A0C, 0x10A10,  0x10A38, 0x10A3B,  0x10A3F, 0x10A40,  0x10AE5, 0x10AE7,
            0x10D24, 0x10D28,  0x10D69, 0x10D6E,  0x10EAB, 0x10EAD,  0x10EFA, 0x10F00,  0x10F46, 0x10F51,
            0x10F82, 0x10F86,  0x11001, 0x11002,  0x11038, 0x11047,  0x11070, 0x11071,  0x11073, 0x11075,
            0x1107F, 0x11082,  0x110B3, 0x110B7,  0x110B9, 0x110BB,  0x110C2, 0x110C3,  0x11100, 0x11103,
            0x11127, 0x1112C,  0x1112D, 0x11135,  0x11173, 0x11174,  0x11180, 0x11182,  0x111B6, 0x111BF,
            0x111C0, 0x111C1,  0x111C9, 0x111CD,  0x111CF, 0x111D0,  0x1122F, 0x11232,  0x11234, 0x11238,
            0x1123E, 0x1123F,  0x11241, 0x11242,  0x112DF, 0x112E0,  0x112E3, 0x112EB,  0x11300, 0x11302,
            0x1133B, 0x1133D,  0x1133E, 0x1133F,  0x11340, 0x11341,  0x1134D, 0x1134E,  0x11357, 0x11358,
            0x11366, 0x1136D,  0x11370, 0x11375,  0x113B8, 0x113B9,  0x113BB, 0x113C1,  0x113C2, 0x113C3,
            0x113C5, 0x113C6,  0x113C7, 0x113CA,  0x113CE, 0x113D1,  0x113D2, 0x113D3,  0x113E1, 0x113E3,
            0x11438, 0x11440,  0x11442, 0x11445,  0x11446, 0x11447,  0x1145E, 0x1145F,  0x114B0, 0x114B1,
            0x114B3, 0x114B9,  0x114BA, 0x114BB,  0x114BD, 0x114BE,  0x114BF, 0x114C1,  0x114C2, 0x114C4,
            0x115AF, 0x115B0,  0x115B2, 0x115B6,  0x115BC, 0x115BE,  0x115BF, 0x115C1,  0x115DC, 0x115DE,
            0x11633, 0x1163B,  0x1163D, 0x1163E,  0x1163F, 0x11641,  0x116AB, 0x116AC,  0x116AD, 0x116AE,
            0x116B0, 0x116B8,  0x1171D, 0x1171E,  0x1171F, 0x11720,  0x11722, 0x11726,  0x11727, 0x1172C,
            0x1182F, 0x11838,  0x11839, 0x1183B,  0x11930, 0x11931,  0x1193B, 0x1193F,  0x11943, 0x11944,
            0x119D4, 0x119D8,  0x119DA, 0x119DC,  0x119E0, 0x119E1,  0x11A01, 0x11A0B,  0x11A33, 0x11A39,
            0x11A3B, 0x11A3F,  0x11A47, 0x11A48,  0x11A51, 0x11A57,  0x11A59, 0x11A5C,  0x11A8A, 0x11A97,
            0x11A98, 0x11A9A,  0x11B60, 0x11B61,  0x11B62, 0x11B65,  0x11B66, 0x11B67,  0x11C30, 0x11C37,
            0x11C38, 0x11C3E,  0x11C3F, 0x11C40,  0x11C92, 0x11CA8,  0x11CAA, 0x11CB1,  0x11CB2, 0x11CB4,
            0x11CB5, 0x11CB7,  0x11D31, 0x11D37,  0x11D3A, 0x11D3B,  0x11D3C, 0x11D3E,  0x11D3F, 0x11D46,
            0x11D47, 0x11D48,  0x11D90, 0x11D92,  0x11D95, 0x11D96,  0x11D97, 0x11D98,  0x11EF3, 0x11EF5,
            0x11F00, 0x11F02,  0x11F36, 0x11F3B,  0x11F40, 0x11F43,  0x11F5A, 0x11F5B,  0x13440, 0x13441,
            0x13447, 0x13456,  0x1611E, 0x1612A,  0x1612D, 0x16130,  0x16AF0, 0x16AF5,  0x16B30, 0x16B37,
            0x16F4F, 0x16F50,  0x16F8F, 0x16F93,  0x16FE4, 0x16FE5,  0x16FF0, 0x16FF2,  0x1BC9D, 0x1BC9F,
            0x1CF00, 0x1CF2E,  0x1CF30, 0x1CF47,  0x1D165, 0x1D16A,  0x1D16D, 0x1D173,  0x1D17B, 0x1D183,
            0x1D185, 0x1D18C,  0x1D1AA, 0x1D1AE,  0x1D242, 0x1D245,  0x1DA00, 0x1DA37,  0x1DA3B, 0x1DA6D,
            0x1DA75, 0x1DA76,  0x1DA84, 0x1DA85,  0x1DA9B, 0x1DAA0,  0x1DAA1, 0x1DAB0,  0x1E000, 0x1E007,
            0x1E008, 0x1E019,  0x1E01B, 0x1E022,  0x1E023, 0x1E025,  0x1E026, 0x1E02B,  0x1E08F, 0x1E090,
            0x1E130, 0x1E137,  0x1E2AE, 0x1E2AF,  0x1E2EC, 0x1E2F0,  0x1E4EC, 0x1E4F0,  0x1E5EE, 0x1E5F0,
            0x1E6E3, 0x1E6E4,  0x1E6E6, 0x1E6E7,  0x1E6EE, 0x1E6F0,  0x1E6F5, 0x1E6F6,  0x1E8D0, 0x1E8D7,
            0x1E944, 0x1E94B,  0x1F3FB, 0x1F400,  0xE0020, 0xE0080,  0xE0100, 0xE01F0,
        )

        private fun deduplicateAndSortSplits(splits: List<SplitSnapshot>): List<SplitSnapshot> {
            val sorted = splits.sortedWith(
                compareBy<SplitSnapshot>({ it.createdAt }, { it.id.toString() }),
            )
            val seen = HashSet<UUID>(sorted.size)
            val unique = ArrayList<SplitSnapshot>(sorted.size)
            for (s in sorted) {
                if (seen.add(s.id)) unique.add(s)
            }
            return unique
        }
    }
}
