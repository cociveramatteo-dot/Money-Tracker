package com.bucktrail.android.ui.splits

import android.content.res.Resources
import com.bucktrail.android.R
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitStatus
import java.math.BigDecimal
import java.math.MathContext
import java.util.UUID

/**
 * Presentazione opzionale per spese divise e rimborsi in `MovementRow` (progetto S-80 §6.2, mockup 04–05).
 * Quando `null`, `MovementRow` rimane identico a prima.
 */
data class SplitRowPresentation(
    val role: Role,
    /** Parte evidenziata in `ink` aggiunta dopo `meta` (es. «tua quota 26,68 €»). */
    val highlightedMetadata: String?,
    val barAccessibilityLabel: String?,
) {
    sealed interface Role {
        data class Open(
            val receivedFraction: Double,
            val receivedLabel: String,
            val remainingLabel: String,
            val hasDuplicate: Boolean,
        ) : Role

        data class Settled(
            val summaryLabel: String,
            val hasDuplicate: Boolean,
        ) : Role

        data class Archived(val hasDuplicate: Boolean) : Role
        data object ReadOnlyFuture : Role
        data object Invalid : Role
        data object Reimbursement : Role
    }

    companion object {
        fun make(
            transactionId: String,
            splitIndex: SplitIndex,
            res: Resources,
            money: (BigDecimal) -> String,
        ): SplitRowPresentation? {
            if (splitIndex.isEmpty) return null
            val txUuid = runCatching { UUID.fromString(transactionId) }.getOrNull() ?: return null

            val result = splitIndex.splitResultForExpense(txUuid)
            if (result != null) {
                val hasDuplicate = splitIndex.hasDuplicateSplits(txUuid)
                if (result.isReadOnlyFuture) {
                    return SplitRowPresentation(
                        role = Role.ReadOnlyFuture,
                        highlightedMetadata = null,
                        barAccessibilityLabel = res.getString(R.string.split_future_readonly_title),
                    )
                }
                if (!result.isValid) {
                    return SplitRowPresentation(
                        role = Role.Invalid,
                        highlightedMetadata = null,
                        barAccessibilityLabel = res.getString(R.string.split_needs_fixing),
                    )
                }
                val shareText = res.getString(R.string.split_row_your_share, money(result.countedExpense))
                val barA11y = res.getString(
                    R.string.split_received_of,
                    money(result.totalReceived),
                    money(result.totalOwed),
                )
                return when (result.status) {
                    SplitStatus.OPEN -> {
                        val frac = if (result.totalOwed.signum() > 0) {
                            result.totalReceived.divide(result.totalOwed, MathContext.DECIMAL64).toDouble()
                        } else 0.0
                        SplitRowPresentation(
                            role = Role.Open(
                                receivedFraction = frac,
                                receivedLabel = barA11y,
                                remainingLabel = money(result.openCredit),
                                hasDuplicate = hasDuplicate,
                            ),
                            highlightedMetadata = shareText,
                            barAccessibilityLabel = barA11y,
                        )
                    }
                    SplitStatus.SETTLED -> {
                        val settledLabel = res.getString(R.string.split_settled)
                        val summary = if (result.totalReceived.signum() > 0) {
                            "$settledLabel · ${money(result.totalReceived)}"
                        } else settledLabel
                        SplitRowPresentation(
                            role = Role.Settled(summaryLabel = summary, hasDuplicate = hasDuplicate),
                            highlightedMetadata = shareText,
                            barAccessibilityLabel = barA11y,
                        )
                    }
                    SplitStatus.ARCHIVED -> SplitRowPresentation(
                        role = Role.Archived(hasDuplicate = hasDuplicate),
                        highlightedMetadata = shareText,
                        barAccessibilityLabel = res.getString(R.string.split_archived),
                    )
                }
            }

            if (splitIndex.isReimbursement(txUuid)) {
                return SplitRowPresentation(
                    role = Role.Reimbursement,
                    highlightedMetadata = null,
                    barAccessibilityLabel = null,
                )
            }

            return null
        }
    }
}
