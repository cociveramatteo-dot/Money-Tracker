package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

/** Stato puro del partecipante nel form di modifica spese divise (traduzione 1:1 di `SplitEditorParticipant`). */
data class SplitEditorParticipant(
    val id: UUID = UUID.randomUUID(),
    val name: String = "",
    val owedText: String = "",
    val settledAt: Instant? = null,
)

/** Errore di validazione bloccante del form divisione (§6.1, S-80i1). */
enum class SplitValidationError {
    MISSING_EXPENSE,
    MIN_PEOPLE,
    INVALID_QUOTE,
    SUM_EXCEEDS,
}

/** Dettaglio di un messaggio di validazione specifico (su chi e di quanto, S-80i1). */
sealed interface SplitValidationDetail {
    data object MissingExpense : SplitValidationDetail
    data object MinPeople : SplitValidationDetail
    data class SumExceeds(val excess: BigDecimal, val requestedOwed: BigDecimal, val expenseAmount: BigDecimal) : SplitValidationDetail
    data class InvalidQuoteForPerson(val index: Int, val rawName: String) : SplitValidationDetail
    data object GenericInvalidQuote : SplitValidationDetail
}

/** Valutazione pura di una bozza di divisione (zero Android, 100% testabile su JVM). */
data class SplitEditorEvaluation(
    val result: SplitResult,
    val validationError: SplitValidationError?,
    val secondaryValidationError: SplitValidationError?,
    val requestedOwed: BigDecimal,
    val requestedUserShare: BigDecimal,
    val received: BigDecimal,
    val receivedByParticipant: Map<UUID, BigDecimal>,
    val validationDetails: List<SplitValidationDetail>,
)

/** Bozza immutabile dell'editor spese divise (traduzione 1:1 di `SplitEditorDraft` in `SplitEditor.swift`). */
data class SplitEditorDraft(
    val id: UUID = UUID.randomUUID(),
    val mode: String = SplitLimits.MODE_EQUAL,
    val includeMe: Boolean = true,
    val quotaText: String = "",
    val participants: List<SplitEditorParticipant> = listOf(SplitEditorParticipant(), SplitEditorParticipant()),
    val couldNotLoadExistingParticipants: Boolean = false,
) {
    val totalPeople: Int get() = participants.size + if (includeMe) 1 else 0
    val minimumPeople: Int get() = if (includeMe) 2 else 1

    fun hasDuplicateNames(): Boolean {
        val names = participants.asSequence()
            .map { it.name.trim() }
            .filter { it.isNotEmpty() }
            .map { SplitIndex.normalizePersonName(it) }
            .toList()
        return names.toSet().size != names.size
    }

    fun isDuplicateName(participant: SplitEditorParticipant): Boolean {
        val norm = SplitIndex.normalizePersonName(participant.name)
        if (norm.isEmpty()) return false
        return participants.count { SplitIndex.normalizePersonName(it.name) == norm } > 1
    }

    fun isInvalidOwed(raw: String): Boolean {
        val value = Amounts.parse(raw) ?: return mode == SplitLimits.MODE_CUSTOM
        return value.signum() < 0 || value.compareTo(SplitLimits.MAX_AMOUNT) > 0
    }

    fun availableRecentNames(recentNames: List<String>, maxCount: Int = 3): List<String> {
        val entered = participants.asSequence()
            .map { SplitIndex.normalizePersonName(it.name) }
            .filter { it.isNotEmpty() }
            .toSet()
        return recentNames
            .filter { SplitIndex.normalizePersonName(it) !in entered }
            .take(maxCount)
    }

    fun toParticipantsForSave(): List<SplitParticipantSnapshot> =
        participants.mapIndexed { index, p ->
            SplitParticipantSnapshot(
                id = p.id,
                name = p.name.trim().take(SplitLimits.MAX_PARTICIPANT_NAME_LENGTH),
                owed = if (mode == SplitLimits.MODE_CUSTOM) Amounts.parse(p.owedText) else null,
                settledAt = p.settledAt,
                order = index,
            )
        }

    fun evaluate(
        amount: BigDecimal?,
        expenseId: UUID,
        expenseDate: Instant,
        isDone: Boolean,
        templateId: String = "",
        recurringFrequency: String = "",
        existingSplit: SplitSnapshot? = null,
        payments: List<SplitPaymentSnapshot> = emptyList(),
        transactions: List<SplitTxSnapshot> = emptyList(),
        currencyCode: String = "EUR",
    ): SplitEditorEvaluation {
        val expenseAmount = amount ?: BigDecimal.ZERO
        val splitId = existingSplit?.id ?: id
        val participantSnapshots = participants.mapIndexed { index, p ->
            SplitParticipantSnapshot(
                id = p.id,
                name = p.name,
                owed = if (mode == SplitLimits.MODE_CUSTOM) Amounts.parse(p.owedText) else null,
                settledAt = p.settledAt,
                order = index,
            )
        }
        val equalShares = SplitMath.computeEqualShares(
            expenseAmount = expenseAmount,
            participantCount = participants.size,
            includeMe = includeMe,
            currencyCode = currencyCode,
        ).participantShares

        val requestedOwed = if (mode == SplitLimits.MODE_EQUAL) {
            equalShares.fold(BigDecimal.ZERO, BigDecimal::add)
        } else {
            participants.fold(BigDecimal.ZERO) { total, p ->
                total.add(Amounts.parse(p.owedText) ?: BigDecimal.ZERO)
            }
        }

        val splitSnap = SplitSnapshot(
            id = splitId,
            expenseTransactionId = expenseId,
            mode = mode,
            includeMe = includeMe,
            participantsJson = SplitParticipantCodec.encode(participantSnapshots),
            createdAt = existingSplit?.createdAt ?: Instant.now(),
        )
        val expenseSnap = SplitTxSnapshot(
            id = expenseId,
            amount = expenseAmount,
            type = Amounts.TYPE_EXPENSE,
            date = expenseDate,
            isDone = isDone,
            templateId = templateId,
            recurringFrequency = recurringFrequency,
        )
        val paymentTxIds = payments.mapNotNull { it.transactionId }.toSet()
        val txMap = HashMap<UUID, SplitTxSnapshot>()
        for (tx in transactions) {
            if (tx.id in paymentTxIds && !txMap.containsKey(tx.id)) {
                txMap[tx.id] = tx
            }
        }
        txMap[expenseId] = expenseSnap

        val result = SplitMath.evaluate(
            split = splitSnap,
            payments = payments,
            transactionsById = txMap,
            scale = SplitMath.fractionDigits(currencyCode),
            usedMoneyTransactionIds = mutableSetOf(),
        )

        val existingResult = existingSplit?.let {
            SplitIndex.build(listOf(it), payments, transactions, currencyCode).result(splitId)
        }
        val participantReceived = existingResult?.participants
            ?.associate { it.id to it.received }
            .orEmpty()

        val invalidParticipants: List<Pair<Int, SplitEditorParticipant>> =
            if (mode == SplitLimits.MODE_CUSTOM) {
                participants.mapIndexedNotNull { idx, p ->
                    val owed = Amounts.parse(p.owedText)
                    if (owed == null || owed.signum() < 0 || owed.compareTo(SplitLimits.MAX_AMOUNT) > 0) idx to p
                    else null
                }
            } else {
                emptyList()
            }

        val invalidCustomQuote = invalidParticipants.isNotEmpty()
        val sumExceeded = expenseAmount.signum() > 0 && requestedOwed.compareTo(expenseAmount) > 0

        val validationError: SplitValidationError?
        val secondaryValidationError: SplitValidationError?
        when {
            couldNotLoadExistingParticipants -> {
                validationError = SplitValidationError.INVALID_QUOTE
                secondaryValidationError = null
            }
            amount == null || expenseAmount.signum() <= 0 || expenseAmount.compareTo(SplitLimits.MAX_AMOUNT) > 0 -> {
                validationError = SplitValidationError.MISSING_EXPENSE
                secondaryValidationError = null
            }
            totalPeople < 2 -> {
                validationError = SplitValidationError.MIN_PEOPLE
                secondaryValidationError = null
            }
            invalidCustomQuote -> {
                validationError = SplitValidationError.INVALID_QUOTE
                secondaryValidationError = if (sumExceeded) SplitValidationError.SUM_EXCEEDS else null
            }
            sumExceeded -> {
                validationError = SplitValidationError.SUM_EXCEEDS
                secondaryValidationError = null
            }
            !result.isValid -> {
                validationError = SplitValidationError.INVALID_QUOTE
                secondaryValidationError = null
            }
            else -> {
                validationError = null
                secondaryValidationError = null
            }
        }

        val details = ArrayList<SplitValidationDetail>()
        when {
            couldNotLoadExistingParticipants -> details.add(SplitValidationDetail.GenericInvalidQuote)
            amount == null || expenseAmount.signum() <= 0 || expenseAmount.compareTo(SplitLimits.MAX_AMOUNT) > 0 ->
                details.add(SplitValidationDetail.MissingExpense)
            totalPeople < 2 -> details.add(SplitValidationDetail.MinPeople)
            else -> {
                if (sumExceeded) {
                    details.add(
                        SplitValidationDetail.SumExceeds(
                            excess = requestedOwed.subtract(expenseAmount),
                            requestedOwed = requestedOwed,
                            expenseAmount = expenseAmount,
                        ),
                    )
                }
                for ((idx, p) in invalidParticipants) {
                    details.add(SplitValidationDetail.InvalidQuoteForPerson(idx, p.name.trim()))
                }
                if (!result.isValid && details.isEmpty()) {
                    details.add(SplitValidationDetail.GenericInvalidQuote)
                }
            }
        }

        val requestedUserShare = expenseAmount.subtract(requestedOwed).max(BigDecimal.ZERO)

        return SplitEditorEvaluation(
            result = result,
            validationError = validationError,
            secondaryValidationError = secondaryValidationError,
            requestedOwed = requestedOwed,
            requestedUserShare = requestedUserShare,
            received = existingResult?.totalReceived ?: BigDecimal.ZERO,
            receivedByParticipant = participantReceived,
            validationDetails = details,
        )
    }

    companion object {
        fun load(split: SplitSnapshot): SplitEditorDraft? {
            val decoded = SplitParticipantCodec.decode(split.participantsJson) ?: return null
            val sorted = decoded.sortedWith(compareBy<SplitParticipantSnapshot> { it.order }.thenBy { it.id.toString() })
            return SplitEditorDraft(
                id = split.id,
                mode = split.mode,
                includeMe = split.includeMe,
                quotaText = "",
                participants = sorted.map { p ->
                    SplitEditorParticipant(
                        id = p.id,
                        name = p.name,
                        owedText = p.owed?.let { Amounts.editableString(it) } ?: "",
                        settledAt = p.settledAt,
                    )
                },
            )
        }

        /** Nomi partecipanti usati di recente, ordinati dallo split più recente, deduplicati per nome normalizzato. */
        fun recentParticipantNames(splits: List<SplitSnapshot>, limit: Int = 8): List<String> {
            val seen = HashSet<String>()
            val result = ArrayList<String>()
            val orderedSplits = splits.sortedWith(
                Comparator { lhs, rhs ->
                    val cmp = rhs.createdAt.compareTo(lhs.createdAt)
                    if (cmp != 0) cmp else lhs.id.toString().compareTo(rhs.id.toString())
                },
            )
            for (split in orderedSplits) {
                val decoded = SplitParticipantCodec.decode(split.participantsJson) ?: continue
                for (p in decoded.sortedBy { it.order }) {
                    val trimmed = p.name.trim()
                    if (trimmed.isEmpty()) continue
                    if (seen.add(SplitIndex.normalizePersonName(trimmed))) {
                        result.add(trimmed)
                        if (result.size >= limit) return result
                    }
                }
            }
            return result
        }
    }
}
