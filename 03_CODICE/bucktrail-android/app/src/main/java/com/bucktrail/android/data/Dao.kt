package com.bucktrail.android.data

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Update
import androidx.room.Upsert
import com.bucktrail.android.domain.CategoryEditing
import kotlinx.coroutines.flow.Flow

@Dao
interface BucktrailDao {
    // Conti
    @Query("SELECT * FROM accounts ORDER BY name COLLATE NOCASE, id")
    fun observeAccounts(): Flow<List<AccountEntity>>
    /** Mai `REPLACE`: cancellerebbe il conto e, per il cascade, tutti i suoi movimenti e budget. */
    @Upsert suspend fun upsert(account: AccountEntity)
    @Upsert suspend fun upsertAccounts(accounts: List<AccountEntity>)
    @Delete suspend fun delete(account: AccountEntity)

    @Query("SELECT * FROM accounts ORDER BY createdAt, id") suspend fun accounts(): List<AccountEntity>

    // R-14: Configurazione ordinamento conti (Room v5)
    @Upsert suspend fun upsertAccountOrderConfig(config: AccountOrderConfigEntity)
    @Query("SELECT * FROM account_order_configs WHERE `key` = :key LIMIT 1")
    suspend fun accountOrderConfig(key: String): AccountOrderConfigEntity?

    // Movimenti
    @Query("SELECT * FROM transactions ORDER BY date(date / 1000, 'unixepoch', 'localtime') DESC, createdAt DESC, id")
    suspend fun transactions(): List<TransactionEntity>
    @Query("SELECT * FROM transactions ORDER BY date(date / 1000, 'unixepoch', 'localtime') DESC, createdAt DESC, id")
    fun observeTransactions(): Flow<List<TransactionEntity>>
    @Query("SELECT * FROM transactions WHERE templateId = :templateId COLLATE NOCASE")
    suspend fun transactionsOfTemplate(templateId: String): List<TransactionEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsert(transaction: TransactionEntity)
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsertTransactions(transactions: List<TransactionEntity>)
    @Query("SELECT * FROM transactions WHERE id = :id LIMIT 1")
    suspend fun transaction(id: String): TransactionEntity?

    @Query("SELECT * FROM transactions WHERE transferGroupId = :groupId COLLATE NOCASE")
    suspend fun transferGroup(groupId: String): List<TransactionEntity>

    @Query("UPDATE transactions SET isDone = :done WHERE id IN (:ids)")
    suspend fun patchTransactionDone(ids: List<String>, done: Boolean)

    /** Valida la coppia e aggiorna solo lo stato, senza riscrivere altre modifiche concorrenti. */
    @Transaction
    suspend fun setTransactionDone(id: String, done: Boolean) {
        val current = transaction(id) ?: return
        if (!current.isTransfer) {
            patchTransactionDone(listOf(id), done)
            return
        }
        if (current.transferGroupId.isEmpty()) return
        val twin = TransactionOps.twinsOf(current, transferGroup(current.transferGroupId)).singleOrNull() ?: return
        patchTransactionDone(listOf(id, twin.id), done)
    }
    /** La modifica dell’editor non ricrea una gamba rimossa o scollegata mentre era aperto. */
    @Transaction
    suspend fun updateExistingTransfer(debit: TransactionEntity, credit: TransactionEntity): Boolean {
        val current = transaction(debit.id) ?: return false
        if (!current.isTransfer || current.transferGroupId.isEmpty()) return false
        val group = transferGroup(current.transferGroupId)
        val twin = TransactionOps.twinsOf(current, group).singleOrNull() ?: return false
        if (twin.id != credit.id || !current.transferGroupId.equals(debit.transferGroupId, ignoreCase = true)) return false
        upsertTransactions(listOf(debit, credit))
        return true
    }

    @Query("UPDATE transactions SET date = :date WHERE id = :id AND isDone = 0")
    suspend fun reschedulePlannedTransaction(id: String, date: Long)
    @Delete suspend fun delete(transaction: TransactionEntity)
    @Query("DELETE FROM transactions WHERE id IN (:ids)") suspend fun deleteTransactions(ids: List<String>)

    /** Il gruppo può cambiare mentre la conferma di eliminazione è aperta. */
    @Transaction
    suspend fun deleteConfirmedTransfer(id: String, expectedTwinId: String): List<TransactionEntity> {
        val current = transaction(id) ?: return emptyList()
        if (!current.isTransfer || current.transferGroupId.isEmpty()) return emptyList()
        val twin = TransactionOps.twinsOf(current, transferGroup(current.transferGroupId)).singleOrNull()
            ?: return emptyList()
        if (twin.id != expectedTwinId) return emptyList()
        deleteTransactions(listOf(id, twin.id))
        return listOf(current, twin)
    }
    @Query("UPDATE transactions SET category = :newName WHERE category = :oldName") suspend fun renameTransactionCategory(oldName: String, newName: String)

    /** Salva il conto e, se serve, la «Rettifica saldo» nella stessa transazione. */
    @Transaction
    suspend fun saveAccountWithAdjustment(account: AccountEntity, adjustment: TransactionEntity?) {
        upsert(account)
        adjustment?.let { upsert(it) }
    }

    // Budget, obiettivi
    @Query("SELECT * FROM budgets") suspend fun budgets(): List<BudgetEntity>
    @Query("SELECT * FROM goals") suspend fun goals(): List<GoalEntity>
    @Query("SELECT * FROM budgets ORDER BY createdAt, id") fun observeBudgets(): Flow<List<BudgetEntity>>
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsert(budget: BudgetEntity)
    @Delete suspend fun delete(budget: BudgetEntity)
    @Query("SELECT * FROM goals ORDER BY createdAt, id") fun observeGoals(): Flow<List<GoalEntity>>
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsert(goal: GoalEntity)
    @Delete suspend fun delete(goal: GoalEntity)

    // Categorie
    @Query("SELECT * FROM categories ORDER BY sortOrder, name COLLATE NOCASE") fun observeCategories(): Flow<List<CategoryEntity>>
    @Query("SELECT * FROM categories") suspend fun categories(): List<CategoryEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsert(category: CategoryEntity)
    @Update suspend fun update(category: CategoryEntity)
    @Delete suspend fun delete(category: CategoryEntity)

    /** Rinomina (§4.8): riscrive `category` in transazioni e budget (nomi ordinati e ri-uniti), poi aggiorna la categoria. */
    @Transaction
    suspend fun renameCategory(cat: CategoryEntity, newName: String, newIcon: String) {
        if (newName != cat.name) {
            renameTransactionCategory(cat.name, newName)
            for (b in budgets()) {
                val renamed = CategoryEditing.renameInBudget(b.category, cat.name, newName)
                if (renamed != b.category) upsert(b.copy(category = renamed))
            }
        }
        update(cat.copy(name = newName, icon = newIcon))
    }

    // Ricorrenze
    @Query("SELECT * FROM recurring_rules ORDER BY createdAt, id") fun observeRules(): Flow<List<RecurringRuleEntity>>
    @Query("SELECT * FROM recurring_rules") suspend fun rules(): List<RecurringRuleEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun upsert(rule: RecurringRuleEntity)
    @Delete suspend fun delete(rule: RecurringRuleEntity)

    @Query("DELETE FROM recurring_rules WHERE id = :id") suspend fun deleteRuleById(id: String)

    /** Applica in un'unica transazione le modifiche di editor/materializzazione ricorrenze (o niente, se fallisce). */
    @Transaction
    suspend fun applyRecurring(c: RecurringOps.Changes) {
        c.deleteTransactionIds.chunked(500).forEach { deleteTransactions(it) }
        c.upsertRules.forEach { upsert(it) }
        if (c.upsertTransactions.isNotEmpty()) upsertTransactions(c.upsertTransactions)
        c.deleteRuleId?.let { deleteRuleById(it) }
    }

    /** Salvataggio di una copia di serie modificata + riallineamento di tutta la serie, in un'unica transazione. */
    @Transaction
    suspend fun saveSeriesEdit(copy: TransactionEntity, c: RecurringOps.Changes) {
        upsert(copy)
        applyRecurring(c)
    }

    // Spese divise e incassi (§3.2)
    @Query("SELECT * FROM splits ORDER BY createdAt, id") fun observeSplits(): Flow<List<SplitEntity>>
    @Query("SELECT * FROM splits ORDER BY createdAt, id") suspend fun splits(): List<SplitEntity>
    @Upsert suspend fun upsert(split: SplitEntity)
    @Upsert suspend fun upsertSplits(splits: List<SplitEntity>)
    @Delete suspend fun delete(split: SplitEntity)
    @Query("DELETE FROM splits WHERE id = :id") suspend fun deleteSplitById(id: String)
    @Query("DELETE FROM splits WHERE id IN (:ids)") suspend fun deleteSplits(ids: List<String>)

    @Query("SELECT * FROM split_payments ORDER BY date, createdAt, id") fun observeSplitPayments(): Flow<List<SplitPaymentEntity>>
    @Query("SELECT * FROM split_payments ORDER BY date, createdAt, id") suspend fun splitPayments(): List<SplitPaymentEntity>
    @Upsert suspend fun upsert(payment: SplitPaymentEntity)
    @Upsert suspend fun upsertSplitPayments(payments: List<SplitPaymentEntity>)
    @Delete suspend fun delete(payment: SplitPaymentEntity)
    @Query("DELETE FROM split_payments WHERE id = :id") suspend fun deleteSplitPaymentById(id: String)
    @Query("DELETE FROM split_payments WHERE id IN (:ids)") suspend fun deleteSplitPayments(ids: List<String>)

    /** Salvataggio atomico spesa + split (§6.1): aggiorna/crea la spesa e gestisce creazione/modifica/rimozione divisione. */
    @Transaction
    suspend fun saveExpenseWithSplit(
        transaction: TransactionEntity,
        upsertSplit: SplitEntity? = null,
        deletePaymentIds: List<String> = emptyList(),
        deleteSplitIds: List<String> = emptyList(),
        deleteTransactionIds: List<String> = emptyList(),
    ) {
        if (deletePaymentIds.isNotEmpty()) deletePaymentIds.chunked(500).forEach { deleteSplitPayments(it) }
        if (deleteSplitIds.isNotEmpty()) deleteSplitIds.chunked(500).forEach { deleteSplits(it) }
        if (deleteTransactionIds.isNotEmpty()) deleteTransactionIds.chunked(500).forEach { deleteTransactions(it) }
        upsert(transaction)
        if (upsertSplit != null) upsert(upsertSplit)
    }

    /** Salvataggio atomico incasso (§6.5): movimento di entrata (se money) + SplitPayment nella stessa transazione Room. */
    @Transaction
    suspend fun saveReimbursementPayment(
        reimbursementTransaction: TransactionEntity?,
        payment: SplitPaymentEntity,
    ) {
        if (reimbursementTransaction != null) upsert(reimbursementTransaction)
        upsert(payment)
    }

    /** Eliminazione atomica di movimenti, split e incassi (A9, casi 12, 13, 16, 51). */
    @Transaction
    suspend fun deleteSplitBundle(
        deletePaymentIds: List<String> = emptyList(),
        deleteSplitIds: List<String> = emptyList(),
        deleteTransactionIds: List<String> = emptyList(),
    ) {
        if (deletePaymentIds.isNotEmpty()) deletePaymentIds.chunked(500).forEach { deleteSplitPayments(it) }
        if (deleteSplitIds.isNotEmpty()) deleteSplitIds.chunked(500).forEach { deleteSplits(it) }
        if (deleteTransactionIds.isNotEmpty()) deleteTransactionIds.chunked(500).forEach { deleteTransactions(it) }
    }

    /** Eliminazione conto con pulizia atomica di split e incassi collegati (casi 19 & 20). */
    @Transaction
    suspend fun deleteAccountWithSplitCleanup(
        account: AccountEntity,
        deletePaymentIds: List<String>,
        deleteSplitIds: List<String>,
    ) {
        if (deletePaymentIds.isNotEmpty()) deletePaymentIds.chunked(500).forEach { deleteSplitPayments(it) }
        if (deleteSplitIds.isNotEmpty()) deleteSplitIds.chunked(500).forEach { deleteSplits(it) }
        delete(account)
    }

    /** Pulizia al logout (`clearLocalData`): tutto tranne le categorie. */
    @Transaction
    suspend fun clearLocalData() {
        deleteAllSplitPayments(); deleteAllSplits()
        deleteAllTransactions(); deleteAllRules(); deleteAllBudgets(); deleteAllGoals(); deleteAllAccounts()
    }

    /** Sostituisce i dati con quelli dimostrativi in un'unica transazione (le categorie restano). */
    @Transaction
    suspend fun replaceWithDemo(d: DemoData.Result) {
        clearLocalData()
        d.accounts.forEach { upsert(it) }
        d.rules.forEach { upsert(it) }
        upsertTransactions(d.transactions)
        d.budgets.forEach { upsert(it) }
        d.goals.forEach { upsert(it) }
        // S-80o: vetrina spese divise (rimborsi, split, incassi), dopo i movimenti come nel pull.
        upsertTransactions(d.splitTransactions)
        upsertSplits(d.splits)
        upsertSplitPayments(d.splitPayments)
    }

    @Upsert suspend fun upsertBudgets(budgets: List<BudgetEntity>)
    @Upsert suspend fun upsertGoals(goals: List<GoalEntity>)
    @Upsert suspend fun upsertRules(rules: List<RecurringRuleEntity>)
    @Upsert suspend fun upsertCategories(categories: List<CategoryEntity>)
    @Query("DELETE FROM accounts WHERE id IN (:ids)") suspend fun deleteAccounts(ids: List<String>)
    @Query("DELETE FROM budgets WHERE id IN (:ids)") suspend fun deleteBudgets(ids: List<String>)
    @Query("DELETE FROM goals WHERE id IN (:ids)") suspend fun deleteGoals(ids: List<String>)
    @Query("DELETE FROM recurring_rules WHERE id IN (:ids)") suspend fun deleteRules(ids: List<String>)
    @Query("DELETE FROM categories WHERE id IN (:ids)") suspend fun deleteCategories(ids: List<String>)
    @Query("UPDATE transactions SET accountId = NULL WHERE accountId IN (:accountIds)") suspend fun unlinkTransactionsFromAccounts(accountIds: List<String>)
    @Query("UPDATE budgets SET accountId = NULL WHERE accountId IN (:accountIds)") suspend fun unlinkBudgetsFromAccounts(accountIds: List<String>)

    /** Pull Supabase: tutte le modifiche remote in un'unica transazione (o niente). Prima i conti, poi i figli; le cancellazioni dei conti fanno cascade. */
    @Transaction
    suspend fun applySyncPlan(p: com.bucktrail.android.sync.SyncPlan) {
        if (p.accounts.isNotEmpty()) p.accounts.chunked(500).forEach { upsertAccounts(it) }
        p.deleteTransactionIds.chunked(500).forEach { deleteTransactions(it) }
        p.deleteBudgetIds.chunked(500).forEach { deleteBudgets(it) }
        p.deleteGoalIds.chunked(500).forEach { deleteGoals(it) }
        p.deleteRuleIds.chunked(500).forEach { deleteRules(it) }
        p.deleteAccountIds.chunked(500).forEach { deleteAccounts(it) }
        p.rules.chunked(500).forEach { upsertRules(it) }
        p.transactions.chunked(500).forEach { upsertTransactions(it) }
        p.budgets.chunked(500).forEach { upsertBudgets(it) }
        p.goals.chunked(500).forEach { upsertGoals(it) }
        // S-80f: spese divise dopo i movimenti. Nessuna FK: orfani ammessi (A10).
        p.deleteSplitPaymentIds.chunked(500).forEach { deleteSplitPayments(it) }
        p.deleteSplitIds.chunked(500).forEach { deleteSplits(it) }
        p.splits.chunked(500).forEach { upsertSplits(it) }
        p.splitPayments.chunked(500).forEach { upsertSplitPayments(it) }
    }

    @Query("DELETE FROM split_payments") suspend fun deleteAllSplitPayments()
    @Query("DELETE FROM splits") suspend fun deleteAllSplits()
    @Query("DELETE FROM transactions") suspend fun deleteAllTransactions()
    @Query("DELETE FROM recurring_rules") suspend fun deleteAllRules()
    @Query("DELETE FROM budgets") suspend fun deleteAllBudgets()
    @Query("DELETE FROM goals") suspend fun deleteAllGoals()
    @Query("DELETE FROM accounts") suspend fun deleteAllAccounts()
}
