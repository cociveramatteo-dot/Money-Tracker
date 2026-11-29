package com.bucktrail.android.data

import com.bucktrail.android.domain.AccountData
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.TransactionData
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.combine

/** Istantanea reattiva dei dati per le schermate (query Room osservate, nessuna cache manuale). */
data class LedgerState(
    val accounts: List<AccountEntity> = emptyList(),
    val transactions: List<TransactionEntity> = emptyList(),
    val categories: List<CategoryEntity> = emptyList(),
    val budgets: List<BudgetEntity> = emptyList(),
    val goals: List<GoalEntity> = emptyList(),
    val rules: List<RecurringRuleEntity> = emptyList(),
    /** Vero se i dati vengono dal database demo; `generation` cambia a ogni cambio di database. */
    val demo: Boolean = false,
    val generation: Int = 0,
    val splits: List<SplitEntity> = emptyList(),
    val splitPayments: List<SplitPaymentEntity> = emptyList(),
) {
    val accountData: List<AccountData> by lazy { accounts.map { it.toData() } }
    val transactionData: List<TransactionData> by lazy { transactions.map { it.toData() } }

    fun splitIndex(currencyCode: String = "EUR"): SplitIndex = SplitIndex.build(
        splits = splits.mapNotNull { it.toSnapshot() },
        payments = splitPayments.mapNotNull { it.toSnapshot() },
        transactions = transactions.mapNotNull { it.toSplitTxSnapshot() },
        currencyCode = currencyCode,
    )
}

class Repository(initial: BucktrailDao, demo: Boolean = false) {
    private data class Source(val dao: BucktrailDao, val demo: Boolean, val generation: Int)
    private val source = MutableStateFlow(Source(initial, demo, 0))

    /** Database attivo: quello reale o, in modalità demo, quello separato (§4.12). */
    val dao: BucktrailDao get() = source.value.dao
    val isDemo: Boolean get() = source.value.demo

    @OptIn(ExperimentalCoroutinesApi::class)
    val state: Flow<LedgerState> = source.flatMapLatest { s ->
        combine(
            s.dao.observeAccounts(), s.dao.observeTransactions(), s.dao.observeCategories(),
            s.dao.observeBudgets(), s.dao.observeGoals(), s.dao.observeRules(),
            s.dao.observeSplits(), s.dao.observeSplitPayments(),
        ) { values ->
            @Suppress("UNCHECKED_CAST")
            LedgerState(
                accounts = values[0] as List<AccountEntity>,
                transactions = values[1] as List<TransactionEntity>,
                categories = values[2] as List<CategoryEntity>,
                budgets = values[3] as List<BudgetEntity>,
                goals = values[4] as List<GoalEntity>,
                rules = values[5] as List<RecurringRuleEntity>,
                demo = s.demo,
                generation = s.generation,
                splits = values[6] as List<SplitEntity>,
                splitPayments = values[7] as List<SplitPaymentEntity>,
            )
        }
    }

    fun switchTo(dao: BucktrailDao, demo: Boolean) { source.update { Source(dao, demo, it.generation + 1) } }

    suspend fun seed() = dao.seedDefaultCategories()

    /** Lettura puntuale dopo un salvataggio (per le notifiche, prima che i flussi si aggiornino). */
    suspend fun snapshot(): LedgerState = dao.let {
        LedgerState(
            accounts = it.accounts(),
            transactions = it.transactions(),
            categories = it.categories(),
            budgets = it.budgets(),
            goals = it.goals(),
            rules = it.rules(),
            demo = isDemo,
            splits = it.splits(),
            splitPayments = it.splitPayments(),
        )
    }
}
