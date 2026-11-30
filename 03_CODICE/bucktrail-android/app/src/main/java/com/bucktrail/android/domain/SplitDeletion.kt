package com.bucktrail.android.domain

import java.math.BigDecimal
import java.util.UUID

/**
 * Helper unico per l'ispezione e la pianificazione di tutti i percorsi di eliminazione che coinvolgono
 * spese divise o rimborsi (§8, A9, casi 12, 13, 16, 19, 20, 51 — traduzione 1:1 di `SplitDeletion.swift`).
 * Logica pura (zero Room), eseguita atomicamente tramite DAO.
 */
object SplitDeletion {

    enum class ExpenseDeletionChoice {
        KEEP_REIMBURSEMENTS,
        DELETE_REIMBURSEMENTS,
    }

    /** Dati minimi di un movimento per l'ispezione eliminazioni. */
    data class TxInfo(
        val id: UUID,
        val name: String,
        val accountId: UUID?,
        val snapshot: SplitTxSnapshot,
    )

    sealed interface TransactionDeletionPlan {
        /** Movimento normale (o trasferimento / ricorrenza): nessuna conferma split necessaria. */
        data object Standard : TransactionDeletionPlan

        /** Spesa divisa con almeno un rimborso in denaro collegato (A9, caso 12): richiede scelta utente. */
        data class SplitExpenseWithReimbursements(
            val expenseId: UUID,
            val splitIds: List<UUID>,
            val paymentIds: List<UUID>,
            val linkedReimbursementTxIds: List<UUID>,
        ) : TransactionDeletionPlan

        /** Spesa divisa senza rimborsi in denaro (0 incassi o solo compensazioni): eliminazione atomica diretta. */
        data class SplitExpenseWithoutMoneyReimbursements(
            val expenseId: UUID,
            val splitIds: List<UUID>,
            val paymentIds: List<UUID>,
        ) : TransactionDeletionPlan

        /** Movimento di entrata collegato a uno split attivo (caso 13): richiede conferma con nuovo residuo. */
        data class Reimbursement(
            val transactionId: UUID,
            val paymentIds: List<UUID>,
            val payerName: String,
            val expenseName: String,
            val creditAfterDeletion: BigDecimal,
        ) : TransactionDeletionPlan

        /** Movimento di entrata collegato solo a incassi orfani (split o spesa già spariti): eliminazione diretta. */
        data class OrphanReimbursement(
            val transactionId: UUID,
            val paymentIds: List<UUID>,
        ) : TransactionDeletionPlan
    }

    data class AccountDeletionImpact(
        val splitExpenseCount: Int,
        val reimbursementCount: Int,
    ) {
        val hasSplitImpact: Boolean get() = splitExpenseCount > 0 || reimbursementCount > 0
    }

    /** Piano di pulizia per eliminazione conto (casi 19 & 20). */
    data class AccountCleanupPlan(
        val deletePaymentIds: List<UUID>,
        val deleteSplitIds: List<UUID>,
    )

    /** Nome visualizzato di un partecipante (caso 31). */
    fun participantDisplayName(name: String, order: Int, placeholder: (Int) -> String): String {
        val trimmed = name.trim()
        return trimmed.ifEmpty { placeholder(order + 1) }
    }

    /** Ispeziona l'impatto dell'eliminazione di `transactionId` rispetto a `splits` e `payments`. */
    fun inspectTransactionDeletion(
        transactionId: UUID,
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
        transactions: List<TxInfo>,
        currencyCode: String = "EUR",
        personPlaceholder: (Int) -> String,
        otherPaymentsLabel: String,
    ): TransactionDeletionPlan {
        val matchingSplits = splits.filter { it.expenseTransactionId == transactionId }
        if (matchingSplits.isNotEmpty()) {
            val splitIds = matchingSplits.map { it.id }.toSet()
            val matchingPayments = payments.filter { it.splitId in splitIds }
            val linkedIds = linkedMoneyReimbursementIds(
                matchingPayments = matchingPayments,
                excludingSplitIds = splitIds,
                allPayments = payments,
                existingTxIds = transactions.map { it.id }.toSet(),
            )
            return if (linkedIds.isNotEmpty()) {
                TransactionDeletionPlan.SplitExpenseWithReimbursements(
                    expenseId = transactionId,
                    splitIds = matchingSplits.map { it.id },
                    paymentIds = matchingPayments.map { it.id },
                    linkedReimbursementTxIds = linkedIds,
                )
            } else {
                TransactionDeletionPlan.SplitExpenseWithoutMoneyReimbursements(
                    expenseId = transactionId,
                    splitIds = matchingSplits.map { it.id },
                    paymentIds = matchingPayments.map { it.id },
                )
            }
        }

        val reimbursementPayments = payments.filter {
            it.kind == SplitLimits.PAYMENT_KIND_MONEY && it.transactionId == transactionId
        }
        if (reimbursementPayments.isNotEmpty()) {
            val txById = transactions.associateBy { it.id }
            val splitsById = splits.associateBy { it.id }
            val txSnapshots = transactions.map { it.snapshot }
            val currentIndex = SplitIndex.build(splits, payments, txSnapshots, currencyCode)

            val preferredSplit = currentIndex.reimbursementOutcome(transactionId)
                ?.let { splitsById[it.splitId] }
                ?.takeIf { txById.containsKey(it.expenseTransactionId) }
                ?: reimbursementPayments
                    .mapNotNull { splitsById[it.splitId] }
                    .firstOrNull { txById.containsKey(it.expenseTransactionId) }

            if (preferredSplit != null) {
                val expense = txById[preferredSplit.expenseTransactionId]
                if (expense != null) {
                    val matchingPayment = reimbursementPayments.firstOrNull { it.splitId == preferredSplit.id }
                        ?: reimbursementPayments.first()
                    val decoded = SplitParticipantCodec.decode(preferredSplit.participantsJson)
                    val participant = matchingPayment.participantId?.let { pid -> decoded?.firstOrNull { it.id == pid } }
                    val payerName = if (participant != null) {
                        participantDisplayName(participant.name, participant.order, personPlaceholder)
                    } else {
                        otherPaymentsLabel
                    }

                    // Simula il credito risultante con SplitMath senza questo rimborso (caso 13, 100% esatto).
                    val remainingPayments = payments.filter { it.transactionId != transactionId }
                    val remainingSnapshots = txSnapshots.filter { it.id != transactionId }
                    val simulatedIndex = SplitIndex.build(splits, remainingPayments, remainingSnapshots, currencyCode)
                    val newCredit = simulatedIndex.result(preferredSplit.id)?.openCredit ?: BigDecimal.ZERO

                    return TransactionDeletionPlan.Reimbursement(
                        transactionId = transactionId,
                        paymentIds = reimbursementPayments.map { it.id },
                        payerName = payerName,
                        expenseName = expense.name,
                        creditAfterDeletion = newCredit,
                    )
                }
            }

            return TransactionDeletionPlan.OrphanReimbursement(
                transactionId = transactionId,
                paymentIds = reimbursementPayments.map { it.id },
            )
        }

        return TransactionDeletionPlan.Standard
    }

    /**
     * Indice leggero calcolato una volta per render in O(S + P + T) per verificare conferme eliminazione
     * e destinazione dettaglio senza ricostruire `SplitIndex` su ogni riga (caso 52).
     */
    class RowLookup(
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
        transactionIds: Set<UUID>,
    ) {
        private val txIds: Set<UUID> = transactionIds
        private val splitsById: Map<UUID, SplitSnapshot> = splits.associateBy { it.id }
        private val confirmationRequiredTxIds: Set<UUID>

        init {
            if (splits.isEmpty() && payments.isEmpty()) {
                confirmationRequiredTxIds = emptySet()
            } else {
                val splitIdsByExpenseId = HashMap<UUID, MutableSet<UUID>>()
                for (s in splits) {
                    splitIdsByExpenseId.getOrPut(s.expenseTransactionId) { HashSet() }.add(s.id)
                }

                val moneySplitIdsByTxId = HashMap<UUID, MutableSet<UUID>>()
                val moneyTxIdsBySplitId = HashMap<UUID, MutableList<UUID>>()
                for (p in payments) {
                    if (p.kind != SplitLimits.PAYMENT_KIND_MONEY) continue
                    val txId = p.transactionId ?: continue
                    moneySplitIdsByTxId.getOrPut(txId) { HashSet() }.add(p.splitId)
                    moneyTxIdsBySplitId.getOrPut(p.splitId) { ArrayList() }.add(txId)
                }

                val required = HashSet<UUID>()

                // 1. Spese divise con almeno un rimborso in denaro reale non condiviso con altri split (A9, caso 12).
                for ((expenseId, ownSplitIds) in splitIdsByExpenseId) {
                    var hasExclusive = false
                    outer@ for (splitId in ownSplitIds) {
                        for (txId in moneyTxIdsBySplitId[splitId].orEmpty()) {
                            if (txId !in txIds) continue
                            val referencing = moneySplitIdsByTxId[txId].orEmpty()
                            if (ownSplitIds.containsAll(referencing)) {
                                hasExclusive = true
                                break@outer
                            }
                        }
                    }
                    if (hasExclusive) required.add(expenseId)
                }

                // 2. Rimborsi collegati ad almeno uno split la cui spesa esiste ancora (caso 13).
                for ((reimbTxId, referencingSplitIds) in moneySplitIdsByTxId) {
                    if (reimbTxId in splitIdsByExpenseId) continue
                    val hasLiveSplit = referencingSplitIds.any { splitId ->
                        val split = splitsById[splitId] ?: return@any false
                        split.expenseTransactionId in txIds
                    }
                    if (hasLiveSplit) required.add(reimbTxId)
                }

                confirmationRequiredTxIds = required
            }
        }

        fun requiresConfirmation(transactionId: UUID): Boolean = transactionId in confirmationRequiredTxIds

        fun requiresConfirmation(transactionId: String): Boolean =
            runCatching { UUID.fromString(transactionId) }.getOrNull()?.let(::requiresConfirmation) ?: false

        fun detailTarget(transactionId: UUID, splitIndex: SplitIndex): UUID? {
            splitIndex.primarySplitIdByExpenseId[transactionId]?.let { return it }
            val outcome = splitIndex.reimbursementOutcome(transactionId) ?: return null
            val split = splitsById[outcome.splitId] ?: return null
            return if (split.expenseTransactionId in txIds) outcome.splitId else null
        }

        fun detailTarget(transactionId: String, splitIndex: SplitIndex): UUID? =
            runCatching { UUID.fromString(transactionId) }.getOrNull()?.let { detailTarget(it, splitIndex) }

        companion object {
            val EMPTY = RowLookup(emptyList(), emptyList(), emptySet())
        }
    }

    /** Rimozione della divisione (senza eliminare la spesa): restituisce ID di pagamenti, split e (se scelto) movimenti rimborso da eliminare. */
    fun planRemoveSplits(
        expenseId: UUID,
        choice: ExpenseDeletionChoice,
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
        existingTxIds: Set<UUID>,
    ): Triple<List<UUID>, List<UUID>, List<UUID>> {
        val matchingSplits = splits.filter { it.expenseTransactionId == expenseId }
        val splitIds = matchingSplits.map { it.id }.toSet()
        val matchingPayments = payments.filter { it.splitId in splitIds }
        val deleteTxIds = if (choice == ExpenseDeletionChoice.DELETE_REIMBURSEMENTS) {
            linkedMoneyReimbursementIds(matchingPayments, splitIds, payments, existingTxIds)
        } else {
            emptyList()
        }
        return Triple(matchingPayments.map { it.id }, matchingSplits.map { it.id }, deleteTxIds)
    }

    /** Eliminazione singolo incasso dal dettaglio credito (§6.4): se money e non referenziato altrove, elimina anche il movimento. */
    fun planDeletePayment(
        payment: SplitPaymentSnapshot,
        allPayments: List<SplitPaymentSnapshot>,
        existingTxIds: Set<UUID>,
    ): Pair<List<UUID>, List<UUID>> {
        val deleteTxIds = if (payment.kind == SplitLimits.PAYMENT_KIND_MONEY && payment.transactionId != null) {
            val txId = payment.transactionId
            val referencedElsewhere = allPayments.any { it.id != payment.id && it.transactionId == txId }
            if (!referencedElsewhere && txId in existingTxIds) listOf(txId) else emptyList()
        } else {
            emptyList()
        }
        return listOf(payment.id) to deleteTxIds
    }

    /** Eliminazione split duplicati su una stessa spesa (caso 51), conservando lo split vincente `keepingSplitId`. */
    fun planDeleteDuplicateSplits(
        expenseId: UUID,
        keepingSplitId: UUID,
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
    ): Pair<List<UUID>, List<UUID>> {
        val duplicates = splits.filter { it.expenseTransactionId == expenseId && it.id != keepingSplitId }
        if (duplicates.isEmpty()) return emptyList<UUID>() to emptyList()
        val dupIds = duplicates.map { it.id }.toSet()
        val dupPayments = payments.filter { it.splitId in dupIds }
        return dupPayments.map { it.id } to duplicates.map { it.id }
    }

    /** Conta spese divise e rimborsi contenuti nel conto per l'avviso di conferma eliminazione conto (casi 19 & 20). */
    fun accountDeletionImpact(
        accountTransactionIds: Set<UUID>,
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
    ): AccountDeletionImpact {
        if (accountTransactionIds.isEmpty()) return AccountDeletionImpact(0, 0)
        val splitExpenseIds = splits.asSequence()
            .map { it.expenseTransactionId }
            .filter { it in accountTransactionIds }
            .toSet()
        val reimbursementTxIds = payments.asSequence()
            .filter { it.kind == SplitLimits.PAYMENT_KIND_MONEY }
            .mapNotNull { it.transactionId }
            .filter { it in accountTransactionIds }
            .toSet()
        return AccountDeletionImpact(splitExpenseIds.size, reimbursementTxIds.size)
    }

    /** Pulisce split e incassi legati al conto in eliminazione (casi 19 & 20), lasciando i rimborsi su ALTRI conti come entrate normali. */
    fun planAccountDeletionCleanup(
        accountTransactionIds: Set<UUID>,
        splits: List<SplitSnapshot>,
        payments: List<SplitPaymentSnapshot>,
    ): AccountCleanupPlan {
        if (accountTransactionIds.isEmpty()) return AccountCleanupPlan(emptyList(), emptyList())
        val affectedSplits = splits.filter { it.expenseTransactionId in accountTransactionIds }
        val affectedSplitIds = affectedSplits.map { it.id }.toSet()
        val affectedPayments = payments.filter { payment ->
            payment.splitId in affectedSplitIds ||
                (payment.transactionId != null && payment.transactionId in accountTransactionIds)
        }
        return AccountCleanupPlan(
            deletePaymentIds = affectedPayments.map { it.id },
            deleteSplitIds = affectedSplits.map { it.id },
        )
    }

    private fun linkedMoneyReimbursementIds(
        matchingPayments: List<SplitPaymentSnapshot>,
        excludingSplitIds: Set<UUID>,
        allPayments: List<SplitPaymentSnapshot>,
        existingTxIds: Set<UUID>,
    ): List<UUID> {
        val seen = HashSet<UUID>()
        val result = ArrayList<UUID>()
        for (payment in matchingPayments) {
            if (payment.kind != SplitLimits.PAYMENT_KIND_MONEY) continue
            val txId = payment.transactionId ?: continue
            if (!seen.add(txId) || txId !in existingTxIds) continue
            val referencedElsewhere = allPayments.any {
                it.splitId !in excludingSplitIds && it.transactionId == txId
            }
            if (!referencedElsewhere) result.add(txId)
        }
        return result
    }
}
