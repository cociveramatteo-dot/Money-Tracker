package com.bucktrail.android.data

import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.PrettyJson
import com.bucktrail.android.domain.PrettyJson.Num
import com.bucktrail.android.domain.SplitParticipantCodec
import java.math.BigDecimal
import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * Export del profilo: build mantiene il formato precedente; buildV2 include tutti i dati esportabili.
 * S-80o/S-88: `splits` e `splitPayments` (stesso formato di iOS `SplitExport.swift`) solo se non vuoti → file identico
 * per chi non li usa; nel backup v2 `formatVersion` resta 2.
 */
object JsonExport {
    const val FILE_NAME = "i-miei-dati-bucktrail.json"

    private fun iso(millis: Long) = Instant.ofEpochMilli(millis).truncatedTo(ChronoUnit.SECONDS).toString()
    private fun money(cents: Long) = Num(Amounts.fromCents(cents).stripTrailingZeros().toPlainString())
    private fun id(raw: String) = raw.uppercase()

    fun build(
        accounts: List<AccountEntity>, transactions: List<TransactionEntity>, budgets: List<BudgetEntity>, goals: List<GoalEntity>,
        exportedAt: Instant, userEmail: String? = null,
        splits: List<SplitEntity> = emptyList(), splitPayments: List<SplitPaymentEntity> = emptyList(),
    ): String = serialize(
        accounts, transactions, budgets, goals, emptyList(), emptyList(), exportedAt, userEmail, null, includeV2 = false,
        splits, splitPayments,
    )

    fun buildV2(
        accounts: List<AccountEntity>,
        transactions: List<TransactionEntity>,
        budgets: List<BudgetEntity>,
        goals: List<GoalEntity>,
        categories: List<CategoryEntity>,
        recurringRules: List<RecurringRuleEntity>,
        exportedAt: Instant,
        userEmail: String?,
        currencyCode: String,
        splits: List<SplitEntity> = emptyList(),
        splitPayments: List<SplitPaymentEntity> = emptyList(),
    ): String = serialize(
        accounts, transactions, budgets, goals, categories, recurringRules, exportedAt, userEmail, currencyCode, includeV2 = true,
        splits, splitPayments,
    )

    /**
     * Stesso testo di [buildV2], scritto un pezzo alla volta su [out]: i movimenti vengono convertiti uno per volta,
     * così un backup di centinaia di migliaia di movimenti non deve stare tutto in memoria (S-71s2).
     */
    fun writeV2(
        out: Appendable,
        accounts: List<AccountEntity>,
        transactions: List<TransactionEntity>,
        budgets: List<BudgetEntity>,
        goals: List<GoalEntity>,
        categories: List<CategoryEntity>,
        recurringRules: List<RecurringRuleEntity>,
        exportedAt: Instant,
        userEmail: String?,
        currencyCode: String,
        splits: List<SplitEntity> = emptyList(),
        splitPayments: List<SplitPaymentEntity> = emptyList(),
    ) = serializeTo(
        out, accounts, transactions, budgets, goals, categories, recurringRules, exportedAt, userEmail, currencyCode, includeV2 = true,
        splits, splitPayments,
    )

    private fun serialize(
        accounts: List<AccountEntity>,
        transactions: List<TransactionEntity>,
        budgets: List<BudgetEntity>,
        goals: List<GoalEntity>,
        categories: List<CategoryEntity>,
        recurringRules: List<RecurringRuleEntity>,
        exportedAt: Instant,
        userEmail: String?,
        currencyCode: String?,
        includeV2: Boolean,
        splits: List<SplitEntity>,
        splitPayments: List<SplitPaymentEntity>,
    ): String {
        // Prima si conta la lunghezza, poi si scrive in un buffer della misura esatta: con molti movimenti
        // evita le copie del buffer che cresce (fino a 2-3 volte la memoria del testo finale).
        val counter = CharCounter()
        serializeTo(counter, accounts, transactions, budgets, goals, categories, recurringRules, exportedAt, userEmail, currencyCode, includeV2, splits, splitPayments)
        val out = StringBuilder(counter.count)
        serializeTo(out, accounts, transactions, budgets, goals, categories, recurringRules, exportedAt, userEmail, currencyCode, includeV2, splits, splitPayments)
        return out.toString()
    }

    /** Conta i caratteri scritti senza conservarli. */
    private class CharCounter : Appendable {
        var count = 0
            private set

        override fun append(csq: CharSequence?): Appendable = apply { count = Math.addExact(count, (csq ?: "null").length) }
        override fun append(csq: CharSequence?, start: Int, end: Int): Appendable = apply { count = Math.addExact(count, end - start) }
        override fun append(c: Char): Appendable = apply { count = Math.addExact(count, 1) }
    }

    /** Lista di sola lettura che converte ogni elemento solo quando viene letto (nessuna copia di tutta la lista). */
    private fun <T, R> List<T>.lazyMap(transform: (T) -> R): List<R> = object : AbstractList<R>() {
        override val size: Int get() = this@lazyMap.size
        override fun get(index: Int): R = transform(this@lazyMap[index])
    }

    private fun serializeTo(
        out: Appendable,
        accounts: List<AccountEntity>,
        transactions: List<TransactionEntity>,
        budgets: List<BudgetEntity>,
        goals: List<GoalEntity>,
        categories: List<CategoryEntity>,
        recurringRules: List<RecurringRuleEntity>,
        exportedAt: Instant,
        userEmail: String?,
        currencyCode: String?,
        includeV2: Boolean,
        splits: List<SplitEntity>,
        splitPayments: List<SplitPaymentEntity>,
    ) {
        val orderedAccounts = if (includeV2) {
            accounts.sortedWith(compareBy<AccountEntity> { it.createdAt }.thenBy { it.id })
        } else {
            accounts
        }
        val names = orderedAccounts.associate { it.id to it.name }
        fun Map<String, Any?>.dropNull() = filterValues { it != null }
        val root = mutableMapOf<String, Any?>(
            "exportedAt" to exportedAt.truncatedTo(ChronoUnit.SECONDS).toString(),
            "userEmail" to userEmail,
            "accounts" to orderedAccounts.mapIndexed { index, account ->
                val fields = mutableMapOf<String, Any?>(
                    "id" to id(account.id), "name" to account.name, "type" to account.type,
                    "initialBalance" to money(account.initialBalanceCents), "isArchived" to account.isArchived,
                    "isExcludedFromTotal" to account.isExcludedFromTotal, "createdAt" to iso(account.createdAt),
                )
                if (includeV2) {
                    fields["colorHex"] = account.colorHex
                    fields["sortOrder"] = Num("$index")
                }
                fields.dropNull()
            },
            "transactions" to transactions.lazyMap { transaction ->
                val fields = mutableMapOf<String, Any?>(
                    "id" to id(transaction.id), "name" to transaction.name, "type" to transaction.type,
                    "category" to transaction.category, "notes" to transaction.notes,
                    "amount" to money(transaction.amountCents), "date" to iso(transaction.date),
                    "createdAt" to iso(transaction.createdAt), "isDone" to transaction.isDone,
                    "isFixed" to transaction.isFixed, "isTransfer" to transaction.isTransfer,
                    "accountName" to transaction.accountId?.let { accountId -> names[accountId] },
                )
                if (includeV2) {
                    fields["accountId"] = transaction.accountId?.let(::id)
                    fields["categoryIcon"] = transaction.categoryIcon
                    fields["transferGroupId"] = transaction.transferGroupId.uppercase()
                    fields["recurringFrequency"] = transaction.recurringFrequency
                    fields["templateId"] = transaction.templateId.uppercase()
                }
                fields.dropNull()
            },
            "budgets" to budgets.map { budget ->
                val fields = mutableMapOf<String, Any?>(
                    "id" to id(budget.id), "category" to budget.category,
                    "monthlyLimit" to money(budget.monthlyLimitCents), "month" to Num("${budget.month}"),
                    "year" to Num("${budget.year}"), "accountName" to budget.accountId?.let { accountId -> names[accountId] },
                )
                if (includeV2) {
                    fields["accountId"] = budget.accountId?.let(::id)
                    fields["categoryIcon"] = budget.categoryIcon
                    fields["createdAt"] = iso(budget.createdAt)
                }
                fields.dropNull()
            },
            "goals" to goals.map { goal ->
                val fields = mutableMapOf<String, Any?>(
                    "id" to id(goal.id), "name" to goal.name, "targetAmount" to money(goal.targetCents),
                    "currentAmount" to money(goal.currentCents), "deadline" to goal.deadline?.let(::iso),
                    "isCompleted" to goal.isCompleted,
                )
                if (includeV2) {
                    fields["emoji"] = goal.emoji
                    fields["createdAt"] = iso(goal.createdAt)
                }
                fields.dropNull()
            },
            "splits" to splits.takeIf { it.isNotEmpty() }
                ?.sortedWith(compareBy<SplitEntity> { it.createdAt }.thenBy { id(it.id) })
                ?.map { split(it).dropNull() },
            "splitPayments" to splitPayments.takeIf { it.isNotEmpty() }
                ?.sortedWith(compareBy<SplitPaymentEntity> { it.date }.thenBy { it.createdAt }.thenBy { id(it.id) })
                ?.map {
                    mapOf("id" to id(it.id), "splitId" to id(it.splitId), "participantId" to it.participantId?.let(::id), "kind" to it.kind,
                        "amount" to decimal(it.amount), "transactionId" to it.transactionId?.let(::id), "date" to iso(it.date),
                        "createdAt" to iso(it.createdAt)).dropNull()
                },
        )
        if (includeV2) {
            root["formatVersion"] = Num("2")
            root["app"] = "Bucktrail"
            root["platform"] = "android"
            root["currencyCode"] = currencyCode
            root["categories"] = categories.map { category ->
                mapOf(
                    "id" to id(category.id), "name" to category.name, "icon" to category.icon,
                    "isDefault" to category.isDefault, "sortOrder" to Num("${category.sortOrder}"), "createdAt" to iso(category.createdAt),
                )
            }
            root["recurringRules"] = recurringRules.map { rule ->
                mapOf(
                    "id" to id(rule.id), "name" to rule.name, "type" to rule.type, "category" to rule.category,
                    "categoryIcon" to rule.categoryIcon, "notes" to rule.notes,
                    "amount" to Amounts.fromCents(rule.amountCents).stripTrailingZeros().toPlainString(),
                    "isFixed" to rule.isFixed, "accountId" to rule.accountId?.let(::id), "frequency" to rule.frequency,
                    "startDate" to iso(rule.startDate), "endDate" to rule.endDate?.let(::iso),
                    "exceptionsJSON" to rule.exceptionsJson, "materializedThrough" to rule.materializedThrough?.let(::iso),
                    "createdAt" to iso(rule.createdAt),
                ).dropNull()
            }
        }
        PrettyJson.writeTo(out, root.dropNull())
    }

    /** Importo decimale esatto come numero JSON (come `Decimal` su iOS); un valore illeggibile resta testo, senza perdita. */
    private fun decimal(raw: String): Any = raw.trim().toBigDecimalOrNull()?.let { Num(plain(it)) } ?: raw
    private fun plain(v: BigDecimal) = if (v.signum() == 0) "0" else v.stripTrailingZeros().toPlainString()

    /** Partecipanti leggibili ordinati per `(order, id)`; JSON rotto (split «Da sistemare») → copia esatta in `participantsJSON`. */
    private fun split(s: SplitEntity): Map<String, Any?> {
        val decoded = SplitParticipantCodec.decode(s.participantsJson)
        return mapOf(
            "id" to id(s.id), "expenseTransactionId" to id(s.expenseTransactionId), "direction" to s.direction,
            "schemaVersion" to Num("${s.schemaVersion}"), "mode" to s.mode, "includeMe" to s.includeMe,
            "participants" to decoded?.sortedWith(compareBy({ it.order }, { it.id.toString().uppercase() }))?.map { p ->
                mapOf("id" to p.id.toString().uppercase(), "name" to p.name, "order" to Num("${p.order}"),
                    "owed" to p.owed?.let { Num(plain(it)) }, "settledAt" to p.settledAt?.let { iso(it.toEpochMilli()) })
                    .filterValues { it != null }
            },
            "participantsJSON" to if (decoded == null) s.participantsJson else null,
            "archivedAt" to s.archivedAt?.let(::iso), "ruleId" to s.ruleId?.let(::id), "createdAt" to iso(s.createdAt),
        )
    }
}
