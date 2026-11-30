package com.bucktrail.android.domain.importer

import java.math.BigDecimal
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/**
 * Pianificatore puro dell'import (I3–I6, I11–I13, §5, §8): riceve le istantanee del file e dell'app e restituisce
 * un [ImportPlan] per l'anteprima e per l'applicazione atomica. Nessuna dipendenza da Room.
 * Traduzione 1:1 di `ImportPlanner` iOS: il calendario iOS diventa il fuso [ZoneId] (giorno di calendario).
 */
object ImportPlanner {
    private data class TransactionDuplicateKey(
        val day: LocalDate,
        val type: String,
        val amount: BigDecimal,
        val normalizedName: String,
        val accountId: UUID?,
    )

    private data class BudgetDuplicateKey(val normalizedCategory: String, val month: Int, val year: Int, val accountId: UUID?)

    private data class GoalDuplicateKey(val normalizedName: String, val targetAmount: BigDecimal, val deadlineDay: LocalDate?)

    private data class RuleDuplicateKey(
        val normalizedName: String,
        val type: String,
        val amount: BigDecimal,
        val frequency: String,
        val startDay: LocalDate,
        val accountId: UUID?,
    )

    val fallbackAccountId: UUID = ImportDeterministicUuid.make("import-fallback-account", "Importato")
    const val DEFAULT_CATEGORY_KEY: String = "Altro"

    /** Importi del file ai centesimi (il lettore conserva la precisione esatta, Room salva in centesimi). */
    fun roundingAmountsToCents(file: ImportFile): ImportFile = file.copy(
        accounts = file.accounts.map { it.copy(initialBalance = ImportLimits.roundedToCents(it.initialBalance)) },
        transactions = file.transactions.map { it.copy(amount = ImportLimits.roundedToCents(it.amount)) },
        recurringRules = file.recurringRules.map { it.copy(amount = ImportLimits.roundedToCents(it.amount)) },
        budgets = file.budgets.map { it.copy(monthlyLimit = ImportLimits.roundedToCents(it.monthlyLimit)) },
        goals = file.goals.map {
            it.copy(
                targetAmount = ImportLimits.roundedToCents(it.targetAmount),
                currentAmount = ImportLimits.roundedToCents(it.currentAmount),
            )
        },
    )

    private fun day(instant: Instant, zone: ZoneId): LocalDate = instant.atZone(zone).toLocalDate()

    /** Come `Dictionary(_:uniquingKeysWith: { first, _ in first })`: a parità di chiave vale il primo. */
    private inline fun <T, K> List<T>.firstBy(key: (T) -> K): Map<K, T> {
        val out = HashMap<K, T>()
        for (item in this) out.putIfAbsent(key(item), item)
        return out
    }

    /** Stesso ordine di `sorted(by: { !$0.isArchived && $1.isArchived })`: prima i conti attivi, ordine stabile. */
    private fun activeFirst(accounts: List<ImportAccountSnapshot>) = accounts.sortedBy { it.isArchived }

    fun plan(
        file: ImportFile,
        app: ImportAppSnapshot,
        options: ImportOptions = ImportOptions(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): ImportPlan {
        // I2: il CSV Bucktrail consente solo «Aggiungi»
        if (file.format == ImportFormat.CSV && options.mode == ImportMode.REPLACE) throw ImportPlanError.ReplaceNotSupportedForCsv
        // S-71s4: l'app salva in centesimi; confronti e doppioni usano lo stesso valore che verrà salvato.
        return planRounded(roundingAmountsToCents(file), app, options, zone)
    }

    @Suppress("LongMethod", "CyclomaticComplexMethod")
    private fun planRounded(
        file: ImportFile,
        app: ImportAppSnapshot,
        options: ImportOptions,
        zone: ZoneId,
    ): ImportPlan {

        val mode = options.mode
        val add = mode == ImportMode.ADD
        val overwrite = mode == ImportMode.REPLACE || options.conflictResolution == ImportConflictResolution.USE_FILE
        val warnings = mutableListOf<ImportWarning>()
        val seenWarnings = HashSet<ImportWarning>()
        fun appendWarning(w: ImportWarning) {
            if (seenWarnings.add(w)) warnings += w
        }
        file.warnings.forEach(::appendWarning)

        // Avvisi sui metadati (casi 4 e 20)
        val fileEmail = file.userEmail
        val appEmail = app.userEmail
        if (!fileEmail.isNullOrEmpty() && !appEmail.isNullOrEmpty() && !fileEmail.equals(appEmail, ignoreCase = true)) {
            appendWarning(ImportWarning.DifferentAccount(fileEmail, appEmail))
        }
        val fileCurrency = file.currencyCode
        if (!fileCurrency.isNullOrEmpty() && !fileCurrency.equals(app.currencyCode, ignoreCase = true)) {
            appendWarning(ImportWarning.DifferentCurrency(fileCurrency, app.currencyCode))
        }

        var alreadyPresent = ImportEntityCounts()
        var possibleDuplicates = ImportEntityCounts()
        var conflictsKeptApp = ImportEntityCounts()

        // 1. Conti (§5.1, I3, I5, I6, casi 14–16)

        val appAccountsById = app.accounts.firstBy { it.id }
        val appAccountsByNormName = activeFirst(app.accounts).groupBy { ImportTextNormalizer.normalizeKey(it.name) }
        val fileAccountsByNormName = file.accounts.groupBy { ImportTextNormalizer.normalizeKey(it.name) }

        val fileAccountToTargetId = HashMap<UUID, UUID>()
        val accountMappings = mutableListOf<ImportAccountMapping>()
        val accountsToCreate = mutableListOf<ImportAccountSnapshot>()
        val accountsToUpdate = mutableListOf<ImportAccountSnapshot>()
        val targetedAppAccountIds = HashSet<UUID>()

        fun mapTo(fileAcc: ImportAccountSnapshot, targetId: UUID, createsNew: Boolean) {
            fileAccountToTargetId[fileAcc.id] = targetId
            accountMappings += ImportAccountMapping(fileAcc.id, fileAcc.name, targetId, createsNew)
        }

        for (fileAcc in file.accounts) {
            when (val override = options.accountMappingOverrides[fileAcc.id]) {
                is ImportAccountMappingTarget.Existing -> if (appAccountsById[override.accountId] != null) {
                    targetedAppAccountIds += override.accountId
                    mapTo(fileAcc, override.accountId, createsNew = false)
                    alreadyPresent = alreadyPresent.copy(accounts = alreadyPresent.accounts + 1)
                    continue
                } // altrimenti: id inesistente, si torna all'abbinamento automatico
                ImportAccountMappingTarget.CreateNew -> {
                    val newId = if (appAccountsById[fileAcc.id] == null) {
                        fileAcc.id
                    } else {
                        ImportDeterministicUuid.make("import-new-account", fileAcc.id.uuidString)
                    }
                    accountsToCreate += fileAcc.copy(id = newId, hasExplicitId = true)
                    mapTo(fileAcc, newId, createsNew = true)
                    continue
                }
                null -> Unit
            }

            val existing = if (fileAcc.hasExplicitId) appAccountsById[fileAcc.id] else null
            val nameMatches = if (add) appAccountsByNormName[ImportTextNormalizer.normalizeKey(fileAcc.name)] else null
            when {
                existing != null -> {
                    targetedAppAccountIds += existing.id
                    mapTo(fileAcc, existing.id, createsNew = false)
                    when {
                        accountsEqual(fileAcc, existing, file.format) ->
                            alreadyPresent = alreadyPresent.copy(accounts = alreadyPresent.accounts + 1)
                        overwrite -> accountsToUpdate += mergedAccount(fileAcc, existing, file.format)
                        else -> conflictsKeptApp = conflictsKeptApp.copy(accounts = conflictsKeptApp.accounts + 1)
                    }
                }
                !nameMatches.isNullOrEmpty() -> {
                    if (nameMatches.size > 1) appendWarning(ImportWarning.AmbiguousAccountName(fileAcc.name))
                    val firstMatch = nameMatches.first()
                    targetedAppAccountIds += firstMatch.id
                    mapTo(fileAcc, firstMatch.id, createsNew = false)
                    alreadyPresent = alreadyPresent.copy(accounts = alreadyPresent.accounts + 1)
                }
                else -> {
                    accountsToCreate += fileAcc
                    mapTo(fileAcc, fileAcc.id, createsNew = true)
                }
            }
        }

        val accountsToDelete = if (mode == ImportMode.REPLACE) {
            app.accounts.filter { it.id !in targetedAppAccountIds }.map { it.id }.toMutableList()
        } else {
            mutableListOf()
        }

        val deletedAccountIds = accountsToDelete.toSet()
        val survivingAppAccounts = app.accounts.filter { it.id !in deletedAccountIds }
        val updatedAccountById = accountsToUpdate.firstBy { it.id }
        val resultingAccounts = survivingAppAccounts.map { updatedAccountById[it.id] ?: it } + accountsToCreate
        val resultingAccountIds = resultingAccounts.map { it.id }.toSet()
        val survivingByNormName = activeFirst(survivingAppAccounts).groupBy { ImportTextNormalizer.normalizeKey(it.name) }

        var synthesizedFallbackAccount: ImportAccountSnapshot? = null

        fun resolveFallbackAccountId(): UUID {
            options.fallbackAccountId?.takeIf { it in resultingAccountIds }?.let { return it }
            resultingAccounts.firstOrNull { !it.isArchived }?.let { return it.id }
            resultingAccounts.firstOrNull()?.let { return it.id }
            synthesizedFallbackAccount?.let { return it.id }
            // S-71s4: «Sostituisci» con un file senza conti, quando l'app ha già il conto di ripiego di un import
            // precedente: si tiene quello invece di eliminarlo e ricrearlo con lo stesso id nello stesso piano.
            appAccountsById[fallbackAccountId]?.let { existing ->
                accountsToDelete.remove(fallbackAccountId)
                synthesizedFallbackAccount = existing
                return existing.id
            }
            val customName = options.fallbackAccountName?.trimSwift()
            val fallback = ImportAccountSnapshot(
                id = fallbackAccountId,
                hasExplicitId = true,
                name = if (customName.isNullOrEmpty()) "Importato" else customName,
                type = "Conto Bancario",
                initialBalance = BigDecimal.ZERO,
                colorHex = "000000",
                isArchived = false,
                isExcludedFromTotal = false,
                sortOrder = resultingAccounts.size,
                createdAt = file.exportedAt ?: ImportLimits.MIN_DATE,
            )
            synthesizedFallbackAccount = fallback
            accountsToCreate += fallback
            return fallback.id
        }

        fun resolveOptionalAccountId(accountId: UUID?, accountName: String?): UUID? {
            if (accountId != null) {
                fileAccountToTargetId[accountId]?.let { return it }
                if (accountId in resultingAccountIds) return accountId
            }
            if (!accountName.isNullOrEmpty()) {
                val norm = ImportTextNormalizer.normalizeKey(accountName)
                val fileMatches = fileAccountsByNormName[norm]
                if (!fileMatches.isNullOrEmpty()) {
                    if (fileMatches.size > 1) appendWarning(ImportWarning.AmbiguousAccountName(accountName))
                    fileAccountToTargetId[fileMatches.first().id]?.let { return it }
                }
                val appMatches = survivingByNormName[norm]
                if (!appMatches.isNullOrEmpty()) {
                    if (appMatches.size > 1) appendWarning(ImportWarning.AmbiguousAccountName(accountName))
                    return appMatches.first().id
                }
            }
            return null
        }

        // 2. Categorie (§5.2, §5.5, caso 17)

        val appCategoriesById = app.categories.firstBy { it.id }
        val appCategoriesByNormName = app.categories.firstBy { ImportTextNormalizer.normalizeKey(it.name) }

        // Elenco completo: categorie del file + categorie citate da movimenti, regole e budget
        val fileCategories = file.categories.toMutableList()
        val fileCategoryNormNames = file.categories.map { ImportTextNormalizer.normalizeKey(it.name) }.toMutableSet()
        val firstIconByCategoryNorm = HashMap<String, String>()
        for (tx in file.transactions) {
            val norm = ImportTextNormalizer.normalizeKey(tx.category)
            if (norm !in firstIconByCategoryNorm && tx.categoryIcon.isNotEmpty() && tx.categoryIcon != "circle.dotted") {
                firstIconByCategoryNorm[norm] = tx.categoryIcon
            }
        }

        fun registerReferencedCategory(rawName: String, fallbackIcon: String?) {
            val trimmed = rawName.trimSwift()
            if (trimmed.isEmpty() || trimmed == "Tutti") return
            val norm = ImportTextNormalizer.normalizeKey(trimmed)
            if (!fileCategoryNormNames.add(norm)) return
            val icon = firstIconByCategoryNorm[norm]
                ?: fallbackIcon?.takeIf { it.isNotEmpty() }
                ?: ImportDefaultCategories.icons[trimmed]
                ?: "circle.dotted"
            fileCategories += ImportCategorySnapshot(
                id = ImportDeterministicUuid.make("import-category", norm),
                hasExplicitId = false,
                name = trimmed,
                icon = icon,
                isDefault = ImportDefaultCategories.icons.containsKey(trimmed),
                sortOrder = fileCategories.size,
                createdAt = file.exportedAt ?: ImportLimits.MIN_DATE,
            )
        }

        file.transactions.forEach { registerReferencedCategory(it.category, it.categoryIcon) }
        file.recurringRules.forEach { registerReferencedCategory(it.category, it.categoryIcon) }
        for (budget in file.budgets) {
            for (part in budget.category.split(',')) registerReferencedCategory(part, budget.categoryIcon)
        }

        val categoriesToCreate = mutableListOf<ImportCategorySnapshot>()
        val categoriesToUpdate = mutableListOf<ImportCategorySnapshot>()
        val matchedAppCategoryIds = HashSet<UUID>()

        for (fileCat in fileCategories) {
            val norm = ImportTextNormalizer.normalizeKey(fileCat.name)
            val existing = if (fileCat.hasExplicitId) appCategoriesById[fileCat.id] else null
            val existingByName = appCategoriesByNormName[norm]
            when {
                existing != null -> {
                    matchedAppCategoryIds += existing.id
                    when {
                        categoriesEqual(fileCat, existing) ->
                            alreadyPresent = alreadyPresent.copy(categories = alreadyPresent.categories + 1)
                        overwrite -> categoriesToUpdate += fileCat
                        else -> conflictsKeptApp = conflictsKeptApp.copy(categories = conflictsKeptApp.categories + 1)
                    }
                }
                existingByName != null -> {
                    matchedAppCategoryIds += existingByName.id
                    if (mode == ImportMode.REPLACE && fileCat.hasExplicitId && !categoriesEqual(fileCat, existingByName)) {
                        categoriesToUpdate += fileCat.copy(
                            id = existingByName.id,
                            hasExplicitId = true,
                            isDefault = existingByName.isDefault || fileCat.isDefault,
                        )
                    } else {
                        alreadyPresent = alreadyPresent.copy(categories = alreadyPresent.categories + 1)
                    }
                }
                else -> categoriesToCreate += fileCat
            }
        }

        // §5.5: le categorie predefinite non si eliminano mai
        val categoriesToDelete = if (mode == ImportMode.REPLACE) {
            app.categories.filter { !it.isDefault && it.id !in matchedAppCategoryIds }.map { it.id }
        } else {
            emptyList()
        }

        // 3. Conto dei movimenti e ricomposizione dei trasferimenti (I13, caso 19)

        val resolvedTransactions = recomposeAndValidateTransfers(
            file.transactions.map { tx ->
                val resolved = resolveOptionalAccountId(tx.accountId, tx.accountName)
                val keepsMissingAccount = options.preservesMissingTransactionAccounts &&
                    tx.accountId == null && tx.accountName.isNullOrEmpty()
                tx.copy(accountId = if (keepsMissingAccount) resolved else resolved ?: resolveFallbackAccountId())
            },
            file.format,
            mode,
            app.transactions,
            zone,
        ) { tx -> appendWarning(ImportWarning.OrphanTransferLeg(tx.id, tx.name)) }

        // 4. Regole ricorrenti (I3, I4, I5, I6, I12, caso 18)

        val appRulesById = app.recurringRules.firstBy { it.id }
        fun ruleKey(r: ImportRecurringRuleSnapshot) = RuleDuplicateKey(
            ImportTextNormalizer.normalizeKey(r.name), r.type, r.amount.amountKey(), r.frequency, day(r.startDate, zone), r.accountId,
        )
        val appRuleDupCounts = HashMap<RuleDuplicateKey, Int>()
        for (r in app.recurringRules) appRuleDupCounts.merge(ruleKey(r), 1, Int::plus)

        val recurringRulesToCreate = mutableListOf<ImportRecurringRuleSnapshot>()
        val recurringRulesToUpdate = mutableListOf<ImportRecurringRuleSnapshot>()
        val matchedAppRuleIds = HashSet<UUID>()
        val skippedRuleIdsInAdd = HashSet<UUID>()

        for (rawRule in file.recurringRules) {
            val rule = rawRule.copy(accountId = resolveOptionalAccountId(rawRule.accountId, null))
            val existing = appRulesById[rule.id]
            if (existing != null) {
                matchedAppRuleIds += existing.id
                when {
                    rulesEqual(rule, existing) -> {
                        alreadyPresent = alreadyPresent.copy(recurringRules = alreadyPresent.recurringRules + 1)
                        if (add) skippedRuleIdsInAdd += rule.id
                    }
                    overwrite -> recurringRulesToUpdate += rule
                    else -> {
                        conflictsKeptApp = conflictsKeptApp.copy(recurringRules = conflictsKeptApp.recurringRules + 1)
                        if (add) skippedRuleIdsInAdd += rule.id
                    }
                }
            } else if (add) {
                val key = ruleKey(rule)
                val count = appRuleDupCounts[key] ?: 0
                if (count > 0) {
                    appRuleDupCounts[key] = count - 1
                    if (options.importPossibleDuplicates) {
                        recurringRulesToCreate += rule
                    } else {
                        possibleDuplicates = possibleDuplicates.copy(recurringRules = possibleDuplicates.recurringRules + 1)
                        skippedRuleIdsInAdd += rule.id
                    }
                } else {
                    recurringRulesToCreate += rule
                }
            } else {
                recurringRulesToCreate += rule
            }
        }

        val recurringRulesToDelete = if (mode == ImportMode.REPLACE) {
            app.recurringRules.filter { it.id !in matchedAppRuleIds }.map { it.id }
        } else {
            emptyList()
        }

        // 5. Movimenti (I3, I4, I5, I6, I12, caso 18)

        val appTxById = app.transactions.firstBy { it.id }
        fun txKey(tx: ImportTransactionSnapshot) = TransactionDuplicateKey(
            day(tx.date, zone), tx.type, tx.amount.amountKey(), ImportTextNormalizer.normalizeKey(tx.name), tx.accountId,
        )
        val appTxDupCounts = HashMap<TransactionDuplicateKey, Int>()
        for (tx in app.transactions) appTxDupCounts.merge(txKey(tx), 1, Int::plus)

        val transactionsToCreate = mutableListOf<ImportTransactionSnapshot>()
        val transactionsToUpdate = mutableListOf<ImportTransactionSnapshot>()
        val matchedAppTxIds = HashSet<UUID>()

        for (tx in resolvedTransactions) {
            // Caso 18: in «Aggiungi» con la stessa regola già presente si saltano anche le sue occorrenze
            val templateId = if (tx.templateId.isEmpty()) null else parseUuidOrNull(tx.templateId)
            if (add && templateId != null && templateId in skippedRuleIdsInAdd) {
                alreadyPresent = alreadyPresent.copy(transactions = alreadyPresent.transactions + 1)
                continue
            }

            val existing = if (tx.hasExplicitId) appTxById[tx.id] else null
            if (existing != null) {
                matchedAppTxIds += existing.id
                when {
                    transactionsEqual(tx, existing, file.format) ->
                        alreadyPresent = alreadyPresent.copy(transactions = alreadyPresent.transactions + 1)
                    overwrite -> transactionsToUpdate += mergedTransaction(tx, existing, file.format)
                    else -> conflictsKeptApp = conflictsKeptApp.copy(transactions = conflictsKeptApp.transactions + 1)
                }
            } else if (add) {
                // I4: doppione per contenuto (stesso giorno, tipo, importo, nome normalizzato, conto)
                val key = txKey(tx)
                val count = appTxDupCounts[key] ?: 0
                if (count > 0) {
                    appTxDupCounts[key] = count - 1
                    if (options.importPossibleDuplicates) {
                        transactionsToCreate += tx
                    } else {
                        possibleDuplicates = possibleDuplicates.copy(transactions = possibleDuplicates.transactions + 1)
                    }
                } else {
                    transactionsToCreate += tx
                }
            } else {
                transactionsToCreate += tx
            }
        }

        val transactionsToDelete = if (mode == ImportMode.REPLACE) {
            app.transactions.filter { it.id !in matchedAppTxIds }.map { it.id }
        } else {
            emptyList()
        }

        // 6. Budget (I3, I4, I5, I6, §5.3, caso 31)

        val appBudgetsById = app.budgets.firstBy { it.id }
        fun budgetKey(b: ImportBudgetSnapshot) =
            BudgetDuplicateKey(ImportTextNormalizer.normalizeKey(b.category), b.month, b.year, b.accountId)
        val existingBudgetKeys = app.budgets.map(::budgetKey).toMutableSet()

        val budgetsToCreate = mutableListOf<ImportBudgetSnapshot>()
        val budgetsToUpdate = mutableListOf<ImportBudgetSnapshot>()
        val matchedAppBudgetIds = HashSet<UUID>()

        for (rawBudget in file.budgets) {
            val budget = rawBudget.copy(accountId = resolveOptionalAccountId(rawBudget.accountId, rawBudget.accountName))
            val existing = appBudgetsById[budget.id]
            if (existing != null) {
                matchedAppBudgetIds += existing.id
                when {
                    budgetsEqual(budget, existing, file.format) ->
                        alreadyPresent = alreadyPresent.copy(budgets = alreadyPresent.budgets + 1)
                    overwrite -> budgetsToUpdate += mergedBudget(budget, existing, file.format)
                    else -> conflictsKeptApp = conflictsKeptApp.copy(budgets = conflictsKeptApp.budgets + 1)
                }
            } else if (add) {
                // §5.3, caso 31: budget doppione = stessa categoria + mese + anno + conto
                val key = budgetKey(budget)
                if (key in existingBudgetKeys) {
                    if (options.importPossibleDuplicates) {
                        budgetsToCreate += budget
                    } else {
                        possibleDuplicates = possibleDuplicates.copy(budgets = possibleDuplicates.budgets + 1)
                    }
                } else {
                    existingBudgetKeys += key
                    budgetsToCreate += budget
                }
            } else {
                budgetsToCreate += budget
            }
        }

        val budgetsToDelete = if (mode == ImportMode.REPLACE) {
            app.budgets.filter { it.id !in matchedAppBudgetIds }.map { it.id }
        } else {
            emptyList()
        }

        // 7. Obiettivi (I3, I4, I5, I6)

        val appGoalsById = app.goals.firstBy { it.id }
        fun goalKey(g: ImportGoalSnapshot) = GoalDuplicateKey(
            ImportTextNormalizer.normalizeKey(g.name), g.targetAmount.amountKey(), g.deadline?.let { day(it, zone) },
        )
        val appGoalDupCounts = HashMap<GoalDuplicateKey, Int>()
        for (g in app.goals) appGoalDupCounts.merge(goalKey(g), 1, Int::plus)

        val goalsToCreate = mutableListOf<ImportGoalSnapshot>()
        val goalsToUpdate = mutableListOf<ImportGoalSnapshot>()
        val matchedAppGoalIds = HashSet<UUID>()

        for (goal in file.goals) {
            val existing = appGoalsById[goal.id]
            if (existing != null) {
                matchedAppGoalIds += existing.id
                when {
                    goalsEqual(goal, existing, file.format) ->
                        alreadyPresent = alreadyPresent.copy(goals = alreadyPresent.goals + 1)
                    overwrite -> goalsToUpdate += mergedGoal(goal, existing, file.format)
                    else -> conflictsKeptApp = conflictsKeptApp.copy(goals = conflictsKeptApp.goals + 1)
                }
            } else if (add) {
                val key = goalKey(goal)
                val count = appGoalDupCounts[key] ?: 0
                if (count > 0) {
                    appGoalDupCounts[key] = count - 1
                    if (options.importPossibleDuplicates) {
                        goalsToCreate += goal
                    } else {
                        possibleDuplicates = possibleDuplicates.copy(goals = possibleDuplicates.goals + 1)
                    }
                } else {
                    goalsToCreate += goal
                }
            } else {
                goalsToCreate += goal
            }
        }

        val goalsToDelete = if (mode == ImportMode.REPLACE) {
            app.goals.filter { it.id !in matchedAppGoalIds }.map { it.id }
        } else {
            emptyList()
        }

        return ImportPlan(
            mode = mode,
            format = file.format,
            isAppEmpty = app.isEmpty,
            accountMappings = accountMappings,
            fallbackAccountId = synthesizedFallbackAccount?.id ?: options.fallbackAccountId,
            accountsToCreate = accountsToCreate,
            accountsToUpdate = accountsToUpdate,
            accountsToDelete = accountsToDelete,
            categoriesToCreate = categoriesToCreate,
            categoriesToUpdate = categoriesToUpdate,
            categoriesToDelete = categoriesToDelete,
            transactionsToCreate = transactionsToCreate,
            transactionsToUpdate = transactionsToUpdate,
            transactionsToDelete = transactionsToDelete,
            recurringRulesToCreate = recurringRulesToCreate,
            recurringRulesToUpdate = recurringRulesToUpdate,
            recurringRulesToDelete = recurringRulesToDelete,
            budgetsToCreate = budgetsToCreate,
            budgetsToUpdate = budgetsToUpdate,
            budgetsToDelete = budgetsToDelete,
            goalsToCreate = goalsToCreate,
            goalsToUpdate = goalsToUpdate,
            goalsToDelete = goalsToDelete,
            alreadyPresent = alreadyPresent,
            possibleDuplicates = possibleDuplicates,
            conflictsKeptApp = conflictsKeptApp,
            invalidRows = file.invalidRows,
            warnings = warnings,
        )
    }

    /** Applica un piano in memoria a un'istantanea (funzione pura per test e invarianti). */
    fun applying(plan: ImportPlan, app: ImportAppSnapshot): ImportAppSnapshot {
        fun <T> merge(current: List<T>, delete: List<UUID>, update: List<T>, create: List<T>, id: (T) -> UUID): List<T> {
            val toDelete = delete.toSet()
            val byId = update.firstBy(id)
            return current.filter { id(it) !in toDelete }.map { byId[id(it)] ?: it } + create
        }
        return ImportAppSnapshot(
            accounts = merge(app.accounts, plan.accountsToDelete, plan.accountsToUpdate, plan.accountsToCreate) { it.id },
            categories = merge(app.categories, plan.categoriesToDelete, plan.categoriesToUpdate, plan.categoriesToCreate) { it.id },
            transactions = merge(app.transactions, plan.transactionsToDelete, plan.transactionsToUpdate, plan.transactionsToCreate) { it.id },
            recurringRules = merge(app.recurringRules, plan.recurringRulesToDelete, plan.recurringRulesToUpdate, plan.recurringRulesToCreate) { it.id },
            budgets = merge(app.budgets, plan.budgetsToDelete, plan.budgetsToUpdate, plan.budgetsToCreate) { it.id },
            goals = merge(app.goals, plan.goalsToDelete, plan.goalsToUpdate, plan.goalsToCreate) { it.id },
            userEmail = app.userEmail,
            currencyCode = app.currencyCode,
        )
    }

    // Ricomposizione dei trasferimenti (I13 e caso 19)

    private fun recomposeAndValidateTransfers(
        transactions: List<ImportTransactionSnapshot>,
        format: ImportFormat,
        mode: ImportMode,
        appTransactions: List<ImportTransactionSnapshot>,
        zone: ZoneId,
        onOrphan: (ImportTransactionSnapshot) -> Unit,
    ): List<ImportTransactionSnapshot> {
        val result = transactions.toMutableList()

        // 1) v1 (I13): gambe di tipo opposto, stesso giorno, stesso importo, conti diversi, createdAt entro 5 secondi.
        if (format == ImportFormat.LEGACY_V1) {
            val transferIndices = result.indices
                .filter { result[it].isTransfer && result[it].transferGroupId.isEmpty() }
                .sortedWith(
                    compareBy<Int> { result[it].date }
                        .thenBy { result[it].createdAt }
                        .thenBy { result[it].id.uuidString },
                )
            val paired = HashSet<Int>()
            for (posA in transferIndices.indices) {
                val idxA = transferIndices[posA]
                if (idxA in paired) continue
                val a = result[idxA]
                val dayA = day(a.date, zone)
                var matchedIdxB: Int? = null
                for (posB in posA + 1 until transferIndices.size) {
                    val idxB = transferIndices[posB]
                    val b = result[idxB]
                    if (day(b.date, zone) != dayA) break
                    if (idxB in paired) continue
                    val accA = a.accountId
                    val accB = b.accountId
                    val withinWindow = Duration.between(a.createdAt, b.createdAt).abs() <=
                        ImportLimits.TRANSFER_RECOMPOSITION_WINDOW
                    if (a.type != b.type && a.amount.compareTo(b.amount) == 0 &&
                        accA != null && accB != null && accA != accB && withinWindow
                    ) {
                        matchedIdxB = idxB
                        break
                    }
                }
                if (matchedIdxB != null) {
                    val b = result[matchedIdxB]
                    val low = minOf(a.id.uuidString, b.id.uuidString)
                    val high = maxOf(a.id.uuidString, b.id.uuidString)
                    val groupId = ImportDeterministicUuid.make("v1-transfer-group", "$low|$high").uuidString
                    result[idxA] = a.copy(isTransfer = true, transferGroupId = groupId)
                    result[matchedIdxB] = b.copy(isTransfer = true, transferGroupId = groupId)
                    paired += idxA
                    paired += matchedIdxB
                } else {
                    // Gamba senza compagna: movimento singolo con avviso (I13, caso 19)
                    result[idxA] = a.copy(isTransfer = false, transferGroupId = "")
                    onOrphan(a)
                }
            }
        }

        // 2) v2 (caso 19): gamba senza compagna né nel file né nell'app che resta.
        if (format == ImportFormat.BACKUP_V2) {
            val membersByGroup = HashMap<String, MutableSet<UUID>>()
            for (tx in result) if (tx.isTransfer && tx.transferGroupId.isNotEmpty()) {
                membersByGroup.getOrPut(tx.transferGroupId) { HashSet() } += tx.id
            }
            if (mode == ImportMode.ADD) {
                for (tx in appTransactions) if (tx.isTransfer && tx.transferGroupId.isNotEmpty()) {
                    membersByGroup.getOrPut(tx.transferGroupId) { HashSet() } += tx.id
                }
            }
            for (idx in result.indices) {
                val tx = result[idx]
                if (!tx.isTransfer) continue
                val groupCount = if (tx.transferGroupId.isEmpty()) 1 else membersByGroup[tx.transferGroupId]?.size ?: 0
                if (groupCount < 2) {
                    result[idx] = tx.copy(isTransfer = false, transferGroupId = "")
                    onOrphan(tx)
                }
            }
        }
        return result
    }

    // Confronto del contenuto e fusione (I5). Importi con compareTo; date con tolleranza di 1 secondo.

    private fun sameAmount(a: BigDecimal, b: BigDecimal) = a.compareTo(b) == 0

    private fun withinOneSecond(a: Instant, b: Instant) = Duration.between(a, b).abs() < Duration.ofSeconds(1)

    private fun optionalDateEqual(a: Instant?, b: Instant?): Boolean = when {
        a == null && b == null -> true
        a != null && b != null -> withinOneSecond(a, b)
        else -> false
    }

    private fun accountsEqual(fileAcc: ImportAccountSnapshot, appAcc: ImportAccountSnapshot, format: ImportFormat): Boolean {
        val base = fileAcc.name == appAcc.name &&
            fileAcc.type == appAcc.type &&
            sameAmount(fileAcc.initialBalance, appAcc.initialBalance) &&
            fileAcc.isArchived == appAcc.isArchived &&
            fileAcc.isExcludedFromTotal == appAcc.isExcludedFromTotal
        return if (format == ImportFormat.BACKUP_V2) base && fileAcc.colorHex == appAcc.colorHex else base
    }

    /** v1 non ha il colore: nell'aggiornamento si tengono colore e ordine dell'app. */
    private fun mergedAccount(fileAcc: ImportAccountSnapshot, existing: ImportAccountSnapshot, format: ImportFormat) =
        if (format != ImportFormat.LEGACY_V1) fileAcc else fileAcc.copy(hasExplicitId = true, colorHex = existing.colorHex, sortOrder = existing.sortOrder)

    private fun categoriesEqual(a: ImportCategorySnapshot, b: ImportCategorySnapshot) =
        a.name == b.name && a.icon == b.icon && a.sortOrder == b.sortOrder

    private fun transactionsEqual(fileTx: ImportTransactionSnapshot, appTx: ImportTransactionSnapshot, format: ImportFormat): Boolean {
        val base = fileTx.name == appTx.name &&
            sameAmount(fileTx.amount, appTx.amount) &&
            fileTx.type == appTx.type &&
            fileTx.category == appTx.category &&
            withinOneSecond(fileTx.date, appTx.date) &&
            fileTx.isDone == appTx.isDone &&
            fileTx.isFixed == appTx.isFixed &&
            fileTx.isTransfer == appTx.isTransfer &&
            fileTx.notes == appTx.notes &&
            fileTx.accountId == appTx.accountId
        if (format != ImportFormat.BACKUP_V2) return base
        return base &&
            fileTx.categoryIcon == appTx.categoryIcon &&
            fileTx.transferGroupId == appTx.transferGroupId &&
            fileTx.recurringFrequency == appTx.recurringFrequency &&
            fileTx.templateId == appTx.templateId
    }

    private fun mergedTransaction(fileTx: ImportTransactionSnapshot, existing: ImportTransactionSnapshot, format: ImportFormat) =
        if (format != ImportFormat.LEGACY_V1) {
            fileTx
        } else {
            fileTx.copy(
                hasExplicitId = true,
                categoryIcon = existing.categoryIcon,
                transferGroupId = fileTx.transferGroupId.ifEmpty { existing.transferGroupId },
                recurringFrequency = existing.recurringFrequency,
                templateId = existing.templateId,
            )
        }

    private fun rulesEqual(a: ImportRecurringRuleSnapshot, b: ImportRecurringRuleSnapshot) =
        a.name == b.name &&
            a.type == b.type &&
            a.category == b.category &&
            a.categoryIcon == b.categoryIcon &&
            a.notes == b.notes &&
            sameAmount(a.amount, b.amount) &&
            a.isFixed == b.isFixed &&
            a.accountId == b.accountId &&
            a.frequency == b.frequency &&
            withinOneSecond(a.startDate, b.startDate) &&
            optionalDateEqual(a.endDate, b.endDate) &&
            a.exceptionsJSON == b.exceptionsJSON &&
            optionalDateEqual(a.materializedThrough, b.materializedThrough)

    private fun budgetsEqual(a: ImportBudgetSnapshot, b: ImportBudgetSnapshot, format: ImportFormat): Boolean {
        val base = a.category == b.category &&
            sameAmount(a.monthlyLimit, b.monthlyLimit) &&
            a.month == b.month &&
            a.year == b.year &&
            a.accountId == b.accountId
        return if (format == ImportFormat.BACKUP_V2) base && a.categoryIcon == b.categoryIcon else base
    }

    private fun mergedBudget(fileBudget: ImportBudgetSnapshot, existing: ImportBudgetSnapshot, format: ImportFormat) =
        if (format != ImportFormat.LEGACY_V1) fileBudget else fileBudget.copy(categoryIcon = existing.categoryIcon, createdAt = existing.createdAt)

    private fun goalsEqual(a: ImportGoalSnapshot, b: ImportGoalSnapshot, format: ImportFormat): Boolean {
        val base = a.name == b.name &&
            sameAmount(a.targetAmount, b.targetAmount) &&
            sameAmount(a.currentAmount, b.currentAmount) &&
            optionalDateEqual(a.deadline, b.deadline) &&
            a.isCompleted == b.isCompleted
        return if (format == ImportFormat.BACKUP_V2) base && a.emoji == b.emoji else base
    }

    private fun mergedGoal(fileGoal: ImportGoalSnapshot, existing: ImportGoalSnapshot, format: ImportFormat) =
        if (format != ImportFormat.LEGACY_V1) fileGoal else fileGoal.copy(emoji = existing.emoji, createdAt = existing.createdAt)
}
