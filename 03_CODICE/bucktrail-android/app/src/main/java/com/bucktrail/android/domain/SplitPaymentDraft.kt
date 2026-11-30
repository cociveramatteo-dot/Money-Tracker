package com.bucktrail.android.domain

import java.math.BigDecimal
import java.time.LocalDate
import java.util.UUID

/** Stato e calcoli puri del foglio «Registra incasso» (§6.5, A5, A12, A13 — testabile su JVM). */
object SplitPaymentLogic {
    data class ValidationState(
        val parsedAmount: BigDecimal?,
        val excessAmount: BigDecimal,
        val offsetExceedsRemaining: Boolean,
        val isSaveDisabled: Boolean,
    )

    fun parsePositiveAmount(raw: String): BigDecimal? {
        val value = Amounts.parse(raw) ?: return null
        return if (value.signum() > 0 && value.compareTo(SplitLimits.MAX_AMOUNT) <= 0) value else null
    }

    fun evaluate(
        amountText: String,
        participantRemaining: BigDecimal?,
        hasSelectedParticipant: Boolean,
        hasSelectedAccount: Boolean,
        isOffset: Boolean,
    ): ValidationState {
        val parsed = parsePositiveAmount(amountText)
        val remaining = participantRemaining ?: BigDecimal.ZERO
        val excess = if (!isOffset && parsed != null && hasSelectedParticipant) {
            parsed.subtract(remaining).max(BigDecimal.ZERO)
        } else {
            BigDecimal.ZERO
        }
        val offsetExceeds = isOffset && parsed != null && hasSelectedParticipant && parsed.compareTo(remaining) > 0
        val disabled = parsed == null || !hasSelectedParticipant || offsetExceeds || (!isOffset && !hasSelectedAccount)
        return ValidationState(
            parsedAmount = parsed,
            excessAmount = excess,
            offsetExceedsRemaining = offsetExceeds,
            isSaveDisabled = disabled,
        )
    }

    /** A12: la data di incasso non può mai essere nel futuro. */
    fun clampPaymentDate(selected: LocalDate, today: LocalDate): LocalDate =
        if (selected.isAfter(today)) today else selected

    /** Seleziona il partecipante predefinito: initialParticipantId se presente, altrimenti il primo con residuo > 0, altrimenti il primo. */
    fun defaultParticipantId(
        participants: List<SplitParticipantResult>,
        initialParticipantId: UUID?,
    ): UUID? {
        if (initialParticipantId != null) {
            participants.firstOrNull { it.id == initialParticipantId }?.let { return it.id }
        }
        return participants.firstOrNull { it.remaining.signum() > 0 }?.id ?: participants.firstOrNull()?.id
    }
}
