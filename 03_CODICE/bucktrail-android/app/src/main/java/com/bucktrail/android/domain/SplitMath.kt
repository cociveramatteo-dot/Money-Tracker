package com.bucktrail.android.domain

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.Instant
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID

// MARK: - Limits & Constants (progetto S-80 §3.1, §4, §13 — traduzione 1:1 di SplitSnapshots.swift / SplitMath.swift)

object SplitLimits {
    const val SUPPORTED_SCHEMA_VERSION: Int = 1
    const val CREDIT_DIRECTION: String = "credit"
    const val MODE_EQUAL: String = "equal"
    const val MODE_CUSTOM: String = "custom"
    const val PAYMENT_KIND_MONEY: String = "money"
    const val PAYMENT_KIND_OFFSET: String = "offset"

    const val MAX_PARTICIPANTS: Int = 50

    /** Limite lunghezza nome partecipante (§6.1, §13): fatto rispettare dal form UI;
     *  `SplitParticipantCodec` e `SplitMath` non rifiutano nomi più lunghi per tolleranza sync. */
    const val MAX_PARTICIPANT_NAME_LENGTH: Int = 40
    const val MAX_PARTICIPANTS_JSON_BYTES: Int = 64 * 1024
    val MAX_AMOUNT: BigDecimal = BigDecimal("1000000000")
}

// MARK: - Pure Value Snapshots (Zero Room, BigDecimal Only)

data class SplitTxSnapshot(
    val id: UUID,
    val amount: BigDecimal,
    val type: String, // "Uscita" | "Entrata"
    val date: Instant,
    val isDone: Boolean = true,
    val isTransfer: Boolean = false,
    val templateId: String = "",
    val recurringFrequency: String = "",
    val accountId: UUID? = null,
)

data class SplitParticipantSnapshot(
    val id: UUID,
    val name: String = "",
    val owed: BigDecimal? = null,
    val settledAt: Instant? = null,
    val order: Int,
)

data class SplitSnapshot(
    val id: UUID,
    val expenseTransactionId: UUID,
    val direction: String = SplitLimits.CREDIT_DIRECTION,
    val schemaVersion: Int = SplitLimits.SUPPORTED_SCHEMA_VERSION,
    val mode: String = SplitLimits.MODE_EQUAL,
    val includeMe: Boolean = true,
    val participantsJson: String,
    val archivedAt: Instant? = null,
    val ruleId: UUID? = null,
    val createdAt: Instant = Instant.EPOCH,
)

data class SplitPaymentSnapshot(
    val id: UUID,
    val splitId: UUID,
    val participantId: UUID? = null,
    val kind: String = SplitLimits.PAYMENT_KIND_MONEY,
    val amount: BigDecimal,
    val transactionId: UUID? = null,
    val date: Instant,
    val createdAt: Instant = Instant.EPOCH,
)

// MARK: - Participant JSON Codec (§3.1, §13 — BigDecimal as String, Tolerant Decode, Zero Double)

object SplitParticipantCodec {
    private val decimalPattern = Regex("^[+-]?(?:[0-9]+(?:\\.[0-9]+)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$")
    private val canonicalUuidPattern = Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")

    /** Codifica deterministica con chiavi ordinate alfabeticamente e `BigDecimal` come stringa (§3.1). */
    fun encode(participants: List<SplitParticipantSnapshot>): String {
        val arr = buildJsonArray {
            for (p in participants) {
                add(
                    buildJsonObject {
                        put("id", JsonPrimitive(p.id.toString()))
                        put("name", JsonPrimitive(p.name))
                        put("order", JsonPrimitive(p.order))
                        p.owed?.let { put("owed", JsonPrimitive(it.toPlainString())) }
                        p.settledAt?.let { put("settledAt", JsonPrimitive(DateTimeFormatter.ISO_INSTANT.format(it))) }
                    },
                )
            }
        }
        return arr.toString()
    }

    /** Decodifica tollerante (§13): JSON rotto, > 64 KiB o > 50 partecipanti → `null` (nessun crash).
     *  Accetta `owed` come stringa (canonico) o numero JSON leggendo il lessema esatto senza passare da `Double`. */
    fun decode(json: String): List<SplitParticipantSnapshot>? {
        if (json.toByteArray(Charsets.UTF_8).size > SplitLimits.MAX_PARTICIPANTS_JSON_BYTES) return null
        val root = runCatching { Json.parseToJsonElement(json) }.getOrNull() as? JsonArray ?: return null
        if (root.size > SplitLimits.MAX_PARTICIPANTS) return null

        val result = ArrayList<SplitParticipantSnapshot>(root.size)
        for (el in root) {
            val obj = el as? JsonObject ?: return null

            val idPrim = obj["id"] as? JsonPrimitive ?: return null
            if (!idPrim.isString) return null
            val idRaw = idPrim.content.trim()
            if (!canonicalUuidPattern.matches(idRaw)) return null
            val id = runCatching { UUID.fromString(idRaw) }.getOrNull() ?: return null

            val name = when (val nameEl = obj["name"]) {
                null -> ""
                is JsonPrimitive -> if (nameEl.isString) nameEl.content else return null
                else -> return null
            }

            val orderPrim = obj["order"] as? JsonPrimitive ?: return null
            if (orderPrim.isString) return null
            val order = orderPrim.content.toIntOrNull() ?: return null

            val owed = when (val owedEl = obj["owed"]) {
                null, is JsonNull -> null
                is JsonPrimitive -> parseExactDecimal(owedEl) ?: return null
                else -> return null
            }

            val settledAt = when (val settledEl = obj["settledAt"]) {
                null, is JsonNull -> null
                is JsonPrimitive -> {
                    if (!settledEl.isString) return null
                    parseIsoInstant(settledEl.content) ?: return null
                }
                else -> return null
            }

            result.add(
                SplitParticipantSnapshot(
                    id = id,
                    name = name,
                    owed = owed,
                    settledAt = settledAt,
                    order = order,
                ),
            )
        }
        return result
    }

    private fun parseExactDecimal(prim: JsonPrimitive): BigDecimal? {
        if (prim is JsonNull) return null
        val raw = prim.content.trim()
        if (raw.isEmpty() || !decimalPattern.matches(raw)) return null
        return runCatching { BigDecimal(raw) }.getOrNull()
    }

    private fun parseIsoInstant(raw: String): Instant? =
        runCatching { Instant.parse(raw) }.getOrNull()
            ?: runCatching { OffsetDateTime.parse(raw).toInstant() }.getOrNull()
}

// MARK: - Output Types (§4)

enum class SplitStatus(val raw: String) {
    OPEN("open"),
    SETTLED("settled"),
    ARCHIVED("archived"),
}

enum class SplitInvalidReason(val raw: String) {
    UNSUPPORTED_FUTURE_VERSION("unsupportedFutureVersion"),
    MISSING_EXPENSE("missingExpense"),
    INELIGIBLE_EXPENSE("ineligibleExpense"),
    INVALID_EXPENSE_AMOUNT("invalidExpenseAmount"),
    INVALID_MODE("invalidMode"),
    MALFORMED_PARTICIPANTS("malformedParticipants"),
    TOO_FEW_PARTICIPANTS("tooFewParticipants"),
    DUPLICATE_PARTICIPANT_ID("duplicateParticipantId"),
    INVALID_PARTICIPANT_OWED("invalidParticipantOwed"),
    INVALID_OWED_SUM("invalidOwedSum"),
    DUPLICATE_SPLIT_FOR_EXPENSE("duplicateSplitForExpense"),
}

data class SplitParticipantResult(
    val id: UUID,
    val name: String,
    val order: Int,
    val owed: BigDecimal,
    val received: BigDecimal,
    val remaining: BigDecimal,
    val forgiven: BigDecimal,
    val excess: BigDecimal,
    val settledAt: Instant?,
) {
    val isSettled: Boolean get() = remaining.signum() == 0
}

data class SplitPaymentOutcome(
    val paymentId: UUID,
    val splitId: UUID,
    val participantId: UUID?,
    val transactionId: UUID?,
    val kind: String,
    val date: Instant,
    val createdAt: Instant,
    val effectiveAmount: BigDecimal,
    val applied: BigDecimal,
    val excess: BigDecimal,
    val isOtherPayment: Boolean,
) {
    val isEffective: Boolean get() = effectiveAmount.signum() > 0
}

data class SplitResult(
    val splitId: UUID,
    val expenseTransactionId: UUID,
    val isValid: Boolean,
    val invalidReason: SplitInvalidReason?,
    val status: SplitStatus,
    val expenseAmount: BigDecimal,
    val totalOwed: BigDecimal,
    val userShare: BigDecimal,
    val totalReceived: BigDecimal,
    val totalMoneyEffective: BigDecimal,
    val totalOffsetApplied: BigDecimal,
    val totalForgiven: BigDecimal,
    val totalExcess: BigDecimal,
    val openCredit: BigDecimal,
    val countedExpense: BigDecimal,
    val participants: List<SplitParticipantResult>,
    val paymentOutcomes: List<SplitPaymentOutcome>,
) {
    val hasExcess: Boolean get() = totalExcess.signum() > 0
    val isReadOnlyFuture: Boolean get() = invalidReason == SplitInvalidReason.UNSUPPORTED_FUTURE_VERSION
}

data class EqualSharesResult(
    val participantShares: List<BigDecimal>,
    val userShare: BigDecimal,
)

// MARK: - Pure SplitMath Engine (§4, BigDecimal Only, Zero Double)

object SplitMath {
    private val ZERO: BigDecimal = BigDecimal.ZERO

    /** Eccezioni ai due decimali di NumberFormatter (.currency, en_US_POSIX), rilevate su iOS 27.2. */
    fun fractionDigits(currencyCode: String): Int = when (currencyCode.uppercase(Locale.ROOT)) {
        "ADP", "AFN", "ALL", "BIF", "BYR", "CLP", "COP", "DJF", "ESP", "GNF",
        "HUF", "IDR", "IQD", "IRR", "ISK", "ITL", "JPY", "KMF", "KPW", "KRW",
        "LAK", "LBP", "LUF", "MGA", "MGF", "MMK", "MRO", "PKR", "PYG", "RSD",
        "RWF", "SLL", "SOS", "STD", "SYP", "TMM", "TRL", "UGX", "UYI", "VND",
        "VUV", "XAF", "XOF", "XPF", "YER", "ZMK", "ZWD" -> 0
        "BHD", "JOD", "KWD", "LYD", "OMR", "TND" -> 3
        "CLF", "UYW" -> 4
        else -> 2
    }

    /** Unità minima `u = 10^-cifre` della valuta (es. EUR → 0.01, JPY → 1). */
    fun minorUnit(currencyCode: String): BigDecimal = minorUnit(fractionDigits(currencyCode))

    fun minorUnit(scale: Int): BigDecimal =
        if (scale <= 0) BigDecimal.ONE else BigDecimal.ONE.scaleByPowerOfTen(-scale)

    /** Arrotondamento per difetto al multiplo di `u` (`floor_u`), puro su `BigDecimal`. */
    fun floorToUnit(value: BigDecimal, scale: Int): BigDecimal =
        value.setScale(scale, RoundingMode.DOWN)

    /** Calcola le quote dovute in parti uguali (regola A6, §4.1). */
    fun computeEqualShares(
        expenseAmount: BigDecimal,
        participantCount: Int,
        includeMe: Boolean,
        currencyCode: String = "EUR",
    ): EqualSharesResult = computeEqualShares(
        expenseAmount = expenseAmount,
        participantCount = participantCount,
        includeMe = includeMe,
        scale = fractionDigits(currencyCode),
    )

    fun computeEqualShares(
        expenseAmount: BigDecimal,
        participantCount: Int,
        includeMe: Boolean,
        scale: Int,
    ): EqualSharesResult {
        val totalParts = participantCount + if (includeMe) 1 else 0
        if (participantCount < 1 || totalParts < 2 || expenseAmount.signum() <= 0) {
            return EqualSharesResult(emptyList(), expenseAmount)
        }
        val n = BigDecimal.valueOf(totalParts.toLong())
        val q = expenseAmount.divide(n, scale, RoundingMode.DOWN)
        val remainder = expenseAmount.subtract(q.multiply(n))

        return if (includeMe) {
            val shares = List(participantCount) { q }
            val userShare = q.add(remainder)
            EqualSharesResult(shares, userShare)
        } else {
            // Regola A6 con utente escluso (!includeMe):
            // le unità intere di resto vanno ai primi `extraCount` partecipanti in `order`.
            // Se `expenseAmount` non è un multiplo esatto di `u` (es. cambio valuta o dato da sync),
            // la frazione sotto l'unità minima (`< u`) resta su `userShare` (M = A - Σ owed_p),
            // così ogni quota partecipante è un multiplo esatto di `u` e Σ owed_p + M == A resta esatto.
            val u = minorUnit(scale)
            val extraUnits = remainder.divide(u, 0, RoundingMode.DOWN)
            val extraCount = extraUnits.toInt().coerceIn(0, participantCount)
            val shares = ArrayList<BigDecimal>(participantCount)
            var totalOwed = ZERO
            val qPlusU = q.add(u)
            for (idx in 0 until participantCount) {
                val share = if (idx < extraCount) qPlusU else q
                shares.add(share)
                totalOwed = totalOwed.add(share)
            }
            EqualSharesResult(shares, expenseAmount.subtract(totalOwed))
        }
    }

    /** Valuta un singolo split dato il dizionario dei movimenti e gli incassi collegati (§4.1–§4.5). */
    fun evaluate(
        split: SplitSnapshot,
        payments: List<SplitPaymentSnapshot>,
        transactionsById: Map<UUID, SplitTxSnapshot>,
        currencyCode: String = "EUR",
        isDuplicateForExpense: Boolean = false,
    ): SplitResult = evaluate(
        split = split,
        payments = payments,
        transactionsById = transactionsById,
        scale = fractionDigits(currencyCode),
        isDuplicateForExpense = isDuplicateForExpense,
        usedMoneyTransactionIds = mutableSetOf(),
    )

    fun evaluate(
        split: SplitSnapshot,
        payments: List<SplitPaymentSnapshot>,
        transactionsById: Map<UUID, SplitTxSnapshot>,
        scale: Int,
        isDuplicateForExpense: Boolean = false,
        usedMoneyTransactionIds: MutableSet<UUID> = mutableSetOf(),
    ): SplitResult {
        // A14: compatibilità in avanti (schemaVersion > 1 o direction sconosciuta → sola lettura, ignorato)
        if (split.schemaVersion > SplitLimits.SUPPORTED_SCHEMA_VERSION ||
            split.schemaVersion < 1 ||
            split.direction != SplitLimits.CREDIT_DIRECTION
        ) {
            return invalidResult(split, SplitInvalidReason.UNSUPPORTED_FUTURE_VERSION)
        }

        // Caso 51: secondo split sulla stessa spesa
        if (isDuplicateForExpense) {
            return invalidResult(split, SplitInvalidReason.DUPLICATE_SPLIT_FOR_EXPENSE)
        }

        // §4.2: spesa esistente ed eleggibile (A11)
        val expense = transactionsById[split.expenseTransactionId]
            ?: return invalidResult(split, SplitInvalidReason.MISSING_EXPENSE)

        if (expense.type != Amounts.TYPE_EXPENSE ||
            expense.isTransfer ||
            expense.templateId.isNotEmpty() ||
            expense.recurringFrequency.isNotEmpty()
        ) {
            return invalidResult(split, SplitInvalidReason.INELIGIBLE_EXPENSE, expense.amount)
        }

        val totalAmount = expense.amount
        if (totalAmount.signum() <= 0 || totalAmount.compareTo(SplitLimits.MAX_AMOUNT) > 0) {
            return invalidResult(split, SplitInvalidReason.INVALID_EXPENSE_AMOUNT, totalAmount)
        }

        if (split.mode != SplitLimits.MODE_EQUAL && split.mode != SplitLimits.MODE_CUSTOM) {
            return invalidResult(split, SplitInvalidReason.INVALID_MODE, totalAmount)
        }

        // Decodifica tollerante dei partecipanti (§13)
        val decodedParticipants = SplitParticipantCodec.decode(split.participantsJson)
            ?: return invalidResult(split, SplitInvalidReason.MALFORMED_PARTICIPANTS, totalAmount)

        // Spareggio UUID sempre tramite toString() (mai UUID.compareTo)
        val sortedParticipants = decodedParticipants.sortedWith(
            compareBy<SplitParticipantSnapshot> { it.order }.thenBy { it.id.toString() },
        )

        val totalParts = sortedParticipants.size + if (split.includeMe) 1 else 0
        if (sortedParticipants.isEmpty() ||
            sortedParticipants.size > SplitLimits.MAX_PARTICIPANTS ||
            totalParts < 2
        ) {
            return invalidResult(split, SplitInvalidReason.TOO_FEW_PARTICIPANTS, totalAmount)
        }

        val seenParticipantIds = HashSet<UUID>(sortedParticipants.size)
        for (p in sortedParticipants) {
            if (!seenParticipantIds.add(p.id)) {
                return invalidResult(split, SplitInvalidReason.DUPLICATE_PARTICIPANT_ID, totalAmount)
            }
        }

        // §4.1: calcolo del dovuto O e della quota utente M
        val owedByIndex: List<BigDecimal> = if (split.mode == SplitLimits.MODE_EQUAL) {
            computeEqualShares(
                expenseAmount = totalAmount,
                participantCount = sortedParticipants.size,
                includeMe = split.includeMe,
                scale = scale,
            ).participantShares
        } else {
            val custom = ArrayList<BigDecimal>(sortedParticipants.size)
            for (p in sortedParticipants) {
                val owed = p.owed
                if (owed == null || owed.signum() < 0 || owed.compareTo(SplitLimits.MAX_AMOUNT) > 0) {
                    return invalidResult(split, SplitInvalidReason.INVALID_PARTICIPANT_OWED, totalAmount)
                }
                custom.add(owed)
            }
            custom
        }

        var totalOwed = ZERO
        for (o in owedByIndex) totalOwed = totalOwed.add(o)
        if (totalOwed.signum() <= 0 || totalOwed.compareTo(totalAmount) > 0) {
            return invalidResult(split, SplitInvalidReason.INVALID_OWED_SUM, totalAmount)
        }
        val userShare = totalAmount.subtract(totalOwed)

        // §4.3: ordinamento stabile degli incassi (date, createdAt, id.toString()) + dedup per id (I8)
        val sortedPayments = deduplicateAndSortPayments(payments.filter { it.splitId == split.id })
        val participantIndexById = HashMap<UUID, Int>(sortedParticipants.size)
        sortedParticipants.forEachIndexed { idx, p -> participantIndexById[p.id] = idx }

        val receivedByIndex = Array(sortedParticipants.size) { ZERO }
        val excessByIndex = Array(sortedParticipants.size) { ZERO }

        var totalMoneyEffective = ZERO
        var totalOffsetApplied = ZERO
        var totalExcess = ZERO

        val targetedPayments = ArrayList<Pair<SplitPaymentSnapshot, Int>>()
        val otherPayments = ArrayList<SplitPaymentSnapshot>()
        for (payment in sortedPayments) {
            val pid = payment.participantId
            val pIdx = if (pid != null) participantIndexById[pid] else null
            if (pIdx != null) {
                targetedPayments.add(payment to pIdx)
            } else {
                otherPayments.add(payment)
            }
        }

        val outcomeByPaymentId = HashMap<UUID, SplitPaymentOutcome>(sortedPayments.size)

        // Fase 1: incassi intestati a una persona specifica (in ordine stabile)
        for ((payment, pIdx) in targetedPayments) {
            val eff = effectiveAmount(payment, transactionsById, usedMoneyTransactionIds)
            if (eff.signum() <= 0) {
                outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                    paymentId = payment.id,
                    splitId = split.id,
                    participantId = payment.participantId,
                    transactionId = payment.transactionId,
                    kind = payment.kind,
                    date = payment.date,
                    createdAt = payment.createdAt,
                    effectiveAmount = ZERO,
                    applied = ZERO,
                    excess = ZERO,
                    isOtherPayment = false,
                )
                continue
            }

            val room = owedByIndex[pIdx].subtract(receivedByIndex[pIdx]).max(ZERO)
            val applied = eff.min(room)
            receivedByIndex[pIdx] = receivedByIndex[pIdx].add(applied)

            val excess: BigDecimal
            if (payment.kind == SplitLimits.PAYMENT_KIND_MONEY) {
                totalMoneyEffective = totalMoneyEffective.add(eff)
                excess = eff.subtract(applied)
                excessByIndex[pIdx] = excessByIndex[pIdx].add(excess)
                totalExcess = totalExcess.add(excess)
            } else {
                // Compensazioni: mai eccedenza (§4.3)
                totalOffsetApplied = totalOffsetApplied.add(applied)
                excess = ZERO
            }

            outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                paymentId = payment.id,
                splitId = split.id,
                participantId = payment.participantId,
                transactionId = payment.transactionId,
                kind = payment.kind,
                date = payment.date,
                createdAt = payment.createdAt,
                effectiveAmount = eff,
                applied = applied,
                excess = excess,
                isOtherPayment = false,
            )
        }

        // Fase 2: «Altri incassi» (participantId null o sconosciuto, §4.3, caso 33)
        // Applicati al residuo delle persone NON saldate a mano, in ordine di `order`.
        for (payment in otherPayments) {
            val eff = effectiveAmount(payment, transactionsById, usedMoneyTransactionIds)
            if (eff.signum() <= 0) {
                outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                    paymentId = payment.id,
                    splitId = split.id,
                    participantId = payment.participantId,
                    transactionId = payment.transactionId,
                    kind = payment.kind,
                    date = payment.date,
                    createdAt = payment.createdAt,
                    effectiveAmount = ZERO,
                    applied = ZERO,
                    excess = ZERO,
                    isOtherPayment = true,
                )
                continue
            }

            var remainingToApply = eff
            var appliedTotal = ZERO
            for (idx in sortedParticipants.indices) {
                if (remainingToApply.signum() <= 0) break
                if (sortedParticipants[idx].settledAt != null) continue
                val room = owedByIndex[idx].subtract(receivedByIndex[idx]).max(ZERO)
                if (room.signum() <= 0) continue
                val take = remainingToApply.min(room)
                receivedByIndex[idx] = receivedByIndex[idx].add(take)
                appliedTotal = appliedTotal.add(take)
                remainingToApply = remainingToApply.subtract(take)
            }

            val excess: BigDecimal
            if (payment.kind == SplitLimits.PAYMENT_KIND_MONEY) {
                totalMoneyEffective = totalMoneyEffective.add(eff)
                excess = eff.subtract(appliedTotal)
                totalExcess = totalExcess.add(excess)
            } else {
                totalOffsetApplied = totalOffsetApplied.add(appliedTotal)
                excess = ZERO
            }

            outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                paymentId = payment.id,
                splitId = split.id,
                participantId = payment.participantId,
                transactionId = payment.transactionId,
                kind = payment.kind,
                date = payment.date,
                createdAt = payment.createdAt,
                effectiveAmount = eff,
                applied = appliedTotal,
                excess = excess,
                isOtherPayment = true,
            )
        }

        // §4.4: risultati per persona, stato, credito aperto C, spesa contata S
        val participantResults = ArrayList<SplitParticipantResult>(sortedParticipants.size)
        var totalReceived = ZERO
        var totalForgiven = ZERO
        var sumRemaining = ZERO

        for (idx in sortedParticipants.indices) {
            val p = sortedParticipants[idx]
            val owed = owedByIndex[idx]
            val received = receivedByIndex[idx]
            val remaining: BigDecimal
            val forgiven: BigDecimal
            if (p.settledAt != null) {
                remaining = ZERO
                forgiven = owed.subtract(received)
            } else {
                remaining = owed.subtract(received)
                forgiven = ZERO
            }
            totalReceived = totalReceived.add(received)
            totalForgiven = totalForgiven.add(forgiven)
            sumRemaining = sumRemaining.add(remaining)

            participantResults.add(
                SplitParticipantResult(
                    id = p.id,
                    name = p.name,
                    order = p.order,
                    owed = owed,
                    received = received,
                    remaining = remaining,
                    forgiven = forgiven,
                    excess = excessByIndex[idx],
                    settledAt = p.settledAt,
                ),
            )
        }

        val status: SplitStatus
        val openCredit: BigDecimal
        when {
            split.archivedAt != null -> {
                status = SplitStatus.ARCHIVED
                openCredit = ZERO
            }
            sumRemaining.signum() == 0 -> {
                status = SplitStatus.SETTLED
                openCredit = ZERO
            }
            else -> {
                status = SplitStatus.OPEN
                openCredit = sumRemaining
            }
        }

        // §4.5: S = A - ΣR - C in ogni stato
        val countedExpense = totalAmount.subtract(totalReceived).subtract(openCredit)
        val orderedOutcomes = sortedPayments.mapNotNull { outcomeByPaymentId[it.id] }

        return SplitResult(
            splitId = split.id,
            expenseTransactionId = split.expenseTransactionId,
            isValid = true,
            invalidReason = null,
            status = status,
            expenseAmount = totalAmount,
            totalOwed = totalOwed,
            userShare = userShare,
            totalReceived = totalReceived,
            totalMoneyEffective = totalMoneyEffective,
            totalOffsetApplied = totalOffsetApplied,
            totalForgiven = totalForgiven,
            totalExcess = totalExcess,
            openCredit = openCredit,
            countedExpense = countedExpense,
            participants = participantResults,
            paymentOutcomes = orderedOutcomes,
        )
    }

    // MARK: - Internal Helpers

    private fun deduplicateAndSortPayments(payments: List<SplitPaymentSnapshot>): List<SplitPaymentSnapshot> {
        val sorted = payments.sortedWith(
            compareBy<SplitPaymentSnapshot>({ it.date }, { it.createdAt }, { it.id.toString() }),
        )
        val seen = HashSet<UUID>(sorted.size)
        val unique = ArrayList<SplitPaymentSnapshot>(sorted.size)
        for (p in sorted) {
            if (seen.add(p.id)) unique.add(p)
        }
        return unique
    }

    private fun effectiveAmount(
        payment: SplitPaymentSnapshot,
        transactionsById: Map<UUID, SplitTxSnapshot>,
        usedMoneyTransactionIds: MutableSet<UUID>,
    ): BigDecimal = when (payment.kind) {
        SplitLimits.PAYMENT_KIND_OFFSET -> {
            if (payment.amount.signum() > 0 && payment.amount.compareTo(SplitLimits.MAX_AMOUNT) <= 0) {
                payment.amount
            } else {
                ZERO
            }
        }
        SplitLimits.PAYMENT_KIND_MONEY -> {
            val txId = payment.transactionId
            val tx = if (txId != null) transactionsById[txId] else null
            if (txId == null ||
                tx == null ||
                tx.type != Amounts.TYPE_INCOME ||
                !tx.isDone ||
                tx.isTransfer ||
                tx.amount.signum() <= 0 ||
                tx.amount.compareTo(SplitLimits.MAX_AMOUNT) > 0
            ) {
                ZERO
            } else if (!usedMoneyTransactionIds.add(txId)) {
                ZERO
            } else {
                tx.amount
            }
        }
        else -> ZERO
    }

    private fun invalidResult(
        split: SplitSnapshot,
        reason: SplitInvalidReason,
        expenseAmount: BigDecimal = ZERO,
    ): SplitResult = SplitResult(
        splitId = split.id,
        expenseTransactionId = split.expenseTransactionId,
        isValid = false,
        invalidReason = reason,
        status = if (split.archivedAt != null) SplitStatus.ARCHIVED else SplitStatus.OPEN,
        expenseAmount = expenseAmount,
        totalOwed = ZERO,
        userShare = expenseAmount,
        totalReceived = ZERO,
        totalMoneyEffective = ZERO,
        totalOffsetApplied = ZERO,
        totalForgiven = ZERO,
        totalExcess = ZERO,
        openCredit = ZERO,
        countedExpense = expenseAmount,
        participants = emptyList(),
        paymentOutcomes = emptyList(),
    )
}
