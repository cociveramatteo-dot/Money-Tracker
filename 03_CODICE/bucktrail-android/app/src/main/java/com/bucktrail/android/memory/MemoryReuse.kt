package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.engine.ExistingTxForDedup
import com.bucktrail.android.banknotif.engine.MerchantNameCleaner
import com.bucktrail.android.banknotif.engine.MovementDirection
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitStatus
import java.math.BigDecimal
import kotlin.math.abs

internal object MemoryReuse {
    private val guidedPrefixes = listOf("spesa da ", "uscita da ", "entrata da ", "expense at ", "income from ")

    data class Credit(val splitId: String, val participantId: String, val name: String, val remaining: BigDecimal)

    fun counterparty(description: String): String? {
        val text = MemoryNode.normalizedKey(description)
        val party = guidedPrefixes.firstOrNull(text::startsWith)?.let(text::removePrefix) ?: text
        return MerchantNameCleaner.memoryKey(MerchantNameCleaner.clean(party))
    }

    fun category(
        graph: MemoryGraph, party: String, direction: String, catalog: List<CategoryEntity>, now: Long,
    ): CategoryEntity? {
        if (direction != "in" && direction != "out" || catalog.isEmpty()) return null
        val byKey = catalog.groupBy { it.name }.mapNotNull { (name, items) ->
            items.singleOrNull()?.let { name to it }
        }.toMap() + catalog.associateBy { it.id }
        return graph.suggestCategory(party, direction, byKey.keys, now).firstOrNull()?.key?.let(byKey::get)
    }

    fun account(
        graph: MemoryGraph, party: String, direction: String, activeAccountIds: Set<String>,
    ): String? {
        if (direction != "in" && direction != "out" || activeAccountIds.isEmpty()) return null
        return graph.suggestAccountFromHistory(party, direction, activeAccountIds)
    }

    fun recurringAmountCents(
        graph: MemoryGraph, party: String, direction: String, minCount: Int = 2,
    ): Long? {
        if (direction != "in" && direction != "out") return null
        return graph.suggestRecurringAmountFromHistory(party, direction, minCount)
    }

    fun recurringMatches(
        title: String, cents: Long, eventAt: Long, accountId: String?, candidates: List<ExistingTxForDedup>,
    ): String? {
        val key = MemoryNode.normalizedKey(title)
        if (key.isEmpty() || cents <= 0L) return null
        return candidates.singleOrNull {
            it.direction == MovementDirection.OUT && !it.isTransfer && it.amountCents == cents &&
                (accountId == null || accountId.equals(it.accountId, ignoreCase = true)) &&
                abs(it.dateEpochSeconds.toDouble() - eventAt.toDouble()) <= (if (it.isDone) 2 else 7) * 86_400 &&
                MemoryNode.normalizedKey(it.name) == key
        }?.id
    }

    fun recurringTransaction(
        draft: BankDraftItem, title: String?, accountId: String?, currency: String,
        transactions: List<TransactionEntity>, activeAccounts: Set<String>,
    ): TransactionEntity? {
        if (title == null || draft.kind != "directDebit" || draft.direction != "out" ||
            draft.txMatchDismissed || draft.possibleDuplicateOfId != null || draft.awaitsSettlement ||
            draft.preauthSuspect || draft.foreignAmount(currency) != null || draft.status != BankDraftStatus.PENDING
        ) return null
        val cents = draft.amountCents ?: return null
        val recurring = transactions.filter {
            (it.templateId.isNotEmpty() || it.recurringFrequency.isNotEmpty()) &&
                (it.accountId == null || it.accountId in activeAccounts)
        }
        val id = recurringMatches(title, cents, draft.eventAtEpochSeconds, accountId, recurring.map {
            ExistingTxForDedup(
                it.id, it.name, if (it.type == Amounts.TYPE_INCOME) MovementDirection.IN else MovementDirection.OUT,
                it.amountCents, it.accountId, it.date / 1000, it.isDone, it.isTransfer,
            )
        })
        return recurring.firstOrNull { it.id == id }
    }

    fun credit(personIds: Set<String>, amount: BigDecimal, candidates: List<Credit>): Credit? {
        val personId = personIds.singleOrNull() ?: return null
        if (amount.signum() <= 0) return null
        return candidates.singleOrNull {
            it.participantId.equals(personId, ignoreCase = true) && it.name.isNotBlank() && it.remaining >= amount
        }
    }

    fun refundCredit(draft: BankDraftItem, personIds: Set<String>, index: SplitIndex, currency: String): Credit? {
        if (personIds.size != 1 || draft.kind != "transferIn" || draft.direction != "in" ||
            draft.txMatchDismissed || draft.possibleDuplicateOfId != null || draft.awaitsSettlement ||
            draft.preauthSuspect || draft.foreignAmount(currency) != null || draft.status != BankDraftStatus.PENDING
        ) return null
        val cents = draft.amountCents ?: return null
        val credits = index.resultsBySplitId.values.asSequence().filter {
            it.isValid && it.status == SplitStatus.OPEN && !index.hasDuplicateSplits(it.expenseTransactionId)
        }.flatMap { result ->
            result.participants.asSequence().map {
                Credit(result.splitId.toString(), it.id.toString(), it.name, it.remaining)
            }
        }.toList()
        return credit(personIds, Amounts.fromCents(cents), credits)
    }
}
