package com.bucktrail.android.ui

import com.bucktrail.android.banknotif.BankTransferDraft
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.domain.Amounts
import java.time.Instant
import java.time.ZoneId

/** One row for the existing ledger debit and credit of an internal transfer. */
data class TransferPresentation(val debit: TransactionEntity?, val credit: TransactionEntity?) {
    val customTitle: String?
        get() {
            if (debit != null && credit != null && debit.name == credit.name) {
                val title = debit.name.trim()
                return title.takeUnless { it.isEmpty() || it == DEFAULT_STORED_TITLE }
            }
            return debit?.name?.let(::customTitle) ?: credit?.name?.let(::customTitle)
        }

    fun route(accounts: Map<String, AccountEntity>): String =
        "${accounts[debit?.accountId]?.name ?: "—"} → ${accounts[credit?.accountId]?.name ?: "—"}"

    class Index(transactions: List<TransactionEntity>, zone: ZoneId = ZoneId.systemDefault()) {
        private val pairs: Map<String, TransferPresentation> = buildMap {
            val groups = transactions.filter { it.isTransfer && it.transferGroupId.isNotEmpty() }
                .groupBy { it.transferGroupId.lowercase() }
            for (group in groups.values) {
                if (group.size != 2) continue
                val debit = group.firstOrNull { it.type == Amounts.TYPE_EXPENSE } ?: continue
                val credit = group.firstOrNull { it.type == Amounts.TYPE_INCOME } ?: continue
                if (debit.id == credit.id || debit.amountCents != credit.amountCents || debit.isDone != credit.isDone) continue
                val debitDay = Instant.ofEpochMilli(debit.date).atZone(zone).toLocalDate()
                val creditDay = Instant.ofEpochMilli(credit.date).atZone(zone).toLocalDate()
                if (debitDay != creditDay &&
                    (!debit.id.equals(BankTransferDraft.legId(debit.transferGroupId, credit = false), ignoreCase = true) ||
                        !credit.id.equals(BankTransferDraft.legId(debit.transferGroupId, credit = true), ignoreCase = true))
                ) continue
                val transfer = TransferPresentation(debit, credit)
                put(debit.id, transfer)
                put(credit.id, transfer)
            }
        }

        fun presentationFor(transaction: TransactionEntity): TransferPresentation? {
            if (!transaction.isTransfer) return null
            return pairs[transaction.id] ?: TransferPresentation(
                debit = transaction.takeIf { it.type == Amounts.TYPE_EXPENSE },
                credit = transaction.takeIf { it.type == Amounts.TYPE_INCOME },
            )
        }

        fun oneRowPerTransfer(transactions: List<TransactionEntity>): List<TransactionEntity> {
            val seen = HashSet<String>()
            return transactions.mapNotNull { transaction ->
                val debit = pairs[transaction.id]?.debit ?: return@mapNotNull transaction
                debit.takeIf { seen.add(it.id) }
            }
        }
    }

    companion object {
        const val DEFAULT_STORED_TITLE = "Trasferimento"

        fun customTitle(storedTitle: String): String? {
            val title = storedTitle.trim()
            return title.takeUnless {
                it.isEmpty() || it == DEFAULT_STORED_TITLE ||
                    it.startsWith(TransactionOps.TRANSFER_OUT_PREFIX) || it.startsWith(TransactionOps.TRANSFER_IN_PREFIX)
            }
        }
    }
}
