package com.bucktrail.android.data

import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.PrettyJson
import com.bucktrail.android.domain.PrettyJson.Num
import java.time.Instant
import java.time.temporal.ChronoUnit

/** Export del profilo: build mantiene il formato precedente; buildV2 include tutti i dati esportabili. */
object JsonExport {
    const val FILE_NAME = "i-miei-dati-moneytracker.json"

    private fun iso(millis: Long) = Instant.ofEpochMilli(millis).truncatedTo(ChronoUnit.SECONDS).toString()
    private fun money(cents: Long) = Num(Amounts.fromCents(cents).stripTrailingZeros().toPlainString())
    private fun id(raw: String) = raw.uppercase()

    fun build(
        accounts: List<AccountEntity>, transactions: List<TransactionEntity>, budgets: List<BudgetEntity>, goals: List<GoalEntity>,
        exportedAt: Instant, userEmail: String? = null,
    ): String = serialize(
        accounts, transactions, budgets, goals, emptyList(), emptyList(), exportedAt, userEmail, null, includeV2 = false,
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
    ): String = serialize(
        accounts, transactions, budgets, goals, categories, recurringRules, exportedAt, userEmail, currencyCode, includeV2 = true,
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
    ): String {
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
            "transactions" to transactions.map { transaction ->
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
        return PrettyJson.write(root.dropNull())
    }
}
