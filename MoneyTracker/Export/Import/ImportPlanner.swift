import Foundation

/// Motore di pianificazione puro per l'importazione (I3–I6, I11–I13, §5, §8).
/// Nessuna dipendenza da SwiftData: riceve istantanee del file e dell'app e restituisce un `ImportPlan`
/// usato sia per l'anteprima sia per l'applicazione atomica.
nonisolated enum ImportPlanner {
    private struct DayKey: Hashable, Sendable {
        let year: Int
        let month: Int
        let day: Int

        init(_ date: Date, calendar: Calendar) {
            let comps = calendar.dateComponents([.year, .month, .day], from: date)
            self.year = comps.year ?? 0
            self.month = comps.month ?? 0
            self.day = comps.day ?? 0
        }
    }

    private struct TransactionDuplicateKey: Hashable, Sendable {
        let day: DayKey
        let type: String
        let amount: Decimal
        let normalizedName: String
        let accountId: UUID?
    }

    private struct BudgetDuplicateKey: Hashable, Sendable {
        let normalizedCategory: String
        let month: Int
        let year: Int
        let accountId: UUID?
    }

    private struct GoalDuplicateKey: Hashable, Sendable {
        let normalizedName: String
        let targetAmount: Decimal
        let deadlineDay: DayKey?
    }

    private struct RuleDuplicateKey: Hashable, Sendable {
        let normalizedName: String
        let type: String
        let amount: Decimal
        let frequency: String
        let startDay: DayKey
        let accountId: UUID?
    }

    // MARK: - Public Constants & API

    static let fallbackAccountId: UUID = ImportDeterministicUUID.make(
        namespace: "import-fallback-account",
        seed: "Importato"
    )
    static let defaultCategoryKey: String = "Altro"

    static func plan(
        file: ImportFile,
        app: ImportAppSnapshot,
        options: ImportOptions = ImportOptions(),
        calendar: Calendar = .current
    ) throws -> ImportPlan {
        // I2: CSV Bucktrail consente solo la modalità «Aggiungi»
        if file.format == .csv && options.mode == .replace {
            throw ImportPlanError.replaceNotSupportedForCSV
        }
        // S-71s4: l'app salva gli importi a 2 decimali; confronti, doppioni e salvataggio usano lo stesso valore.
        let file = roundingAmountsToCents(file)

        let mode = options.mode
        var warnings: [ImportWarning] = []
        var seenWarnings: Set<ImportWarning> = []
        func appendWarning(_ w: ImportWarning) {
            if seenWarnings.insert(w).inserted {
                warnings.append(w)
            }
        }
        for w in file.warnings { appendWarning(w) }

        // Metadata warnings (cases 4 & 20)
        if let fileEmail = file.userEmail, !fileEmail.isEmpty,
           let appEmail = app.userEmail, !appEmail.isEmpty,
           fileEmail.caseInsensitiveCompare(appEmail) != .orderedSame {
            appendWarning(.differentAccount(fileEmail: fileEmail, currentEmail: appEmail))
        }
        if let fileCurrency = file.currencyCode, !fileCurrency.isEmpty,
           fileCurrency.caseInsensitiveCompare(app.currencyCode) != .orderedSame {
            appendWarning(.differentCurrency(fileCurrency: fileCurrency, currentCurrency: app.currencyCode))
        }

        var alreadyPresent = ImportEntityCounts()
        var possibleDuplicates = ImportEntityCounts()
        var conflictsKeptApp = ImportEntityCounts()

        // MARK: 1. Accounts (§5.1, I3, I5, I6, cases 14–16)

        let appAccountsById = Dictionary(app.accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var appAccountsByNormName: [String: [ImportAccountSnapshot]] = [:]
        // Prefer non-archived accounts first when matching by name
        for acc in app.accounts.sorted(by: { (!$0.isArchived && $1.isArchived) }) {
            let key = ImportTextNormalizer.normalizeKey(acc.name)
            appAccountsByNormName[key, default: []].append(acc)
        }

        var fileAccountsByNormName: [String: [ImportAccountSnapshot]] = [:]
        for acc in file.accounts {
            let key = ImportTextNormalizer.normalizeKey(acc.name)
            fileAccountsByNormName[key, default: []].append(acc)
        }

        var fileAccountToTargetId: [UUID: UUID] = [:]
        var accountMappings: [ImportAccountMapping] = []
        var accountsToCreate: [ImportAccountSnapshot] = []
        var accountsToUpdate: [ImportAccountSnapshot] = []
        var targetedAppAccountIds: Set<UUID> = []

        for fileAcc in file.accounts {
            if let override = options.accountMappingOverrides[fileAcc.id] {
                switch override {
                case .existing(let targetId) where appAccountsById[targetId] != nil:
                    fileAccountToTargetId[fileAcc.id] = targetId
                    targetedAppAccountIds.insert(targetId)
                    accountMappings.append(ImportAccountMapping(
                        fileAccountId: fileAcc.id,
                        fileAccountName: fileAcc.name,
                        targetAccountId: targetId,
                        createsNewAccount: false
                    ))
                    alreadyPresent.accounts += 1
                    continue
                case .createNew:
                    let newId = appAccountsById[fileAcc.id] == nil
                        ? fileAcc.id
                        : ImportDeterministicUUID.make(namespace: "import-new-account", seed: fileAcc.id.uuidString)
                    let created = ImportAccountSnapshot(
                        id: newId,
                        hasExplicitId: true,
                        name: fileAcc.name,
                        type: fileAcc.type,
                        initialBalance: fileAcc.initialBalance,
                        colorHex: fileAcc.colorHex,
                        isArchived: fileAcc.isArchived,
                        isExcludedFromTotal: fileAcc.isExcludedFromTotal,
                        sortOrder: fileAcc.sortOrder,
                        createdAt: fileAcc.createdAt
                    )
                    accountsToCreate.append(created)
                    fileAccountToTargetId[fileAcc.id] = newId
                    accountMappings.append(ImportAccountMapping(
                        fileAccountId: fileAcc.id,
                        fileAccountName: fileAcc.name,
                        targetAccountId: newId,
                        createsNewAccount: true
                    ))
                    continue
                case .existing:
                    break // Fallback to automatic matching if overridden ID does not exist
                }
            }

            if fileAcc.hasExplicitId, let existing = appAccountsById[fileAcc.id] {
                fileAccountToTargetId[fileAcc.id] = existing.id
                targetedAppAccountIds.insert(existing.id)
                accountMappings.append(ImportAccountMapping(
                    fileAccountId: fileAcc.id,
                    fileAccountName: fileAcc.name,
                    targetAccountId: existing.id,
                    createsNewAccount: false
                ))
                if accountsEqual(fileAcc, existing, format: file.format) {
                    alreadyPresent.accounts += 1
                } else if mode == .replace || options.conflictResolution == .useFile {
                    accountsToUpdate.append(mergedAccount(fileAcc, existing: existing, format: file.format))
                } else {
                    conflictsKeptApp.accounts += 1
                }
            } else if mode == .add,
                      let matches = appAccountsByNormName[ImportTextNormalizer.normalizeKey(fileAcc.name)],
                      let firstMatch = matches.first {
                if matches.count > 1 {
                    appendWarning(.ambiguousAccountName(name: fileAcc.name))
                }
                fileAccountToTargetId[fileAcc.id] = firstMatch.id
                targetedAppAccountIds.insert(firstMatch.id)
                accountMappings.append(ImportAccountMapping(
                    fileAccountId: fileAcc.id,
                    fileAccountName: fileAcc.name,
                    targetAccountId: firstMatch.id,
                    createsNewAccount: false
                ))
                alreadyPresent.accounts += 1
            } else {
                accountsToCreate.append(fileAcc)
                fileAccountToTargetId[fileAcc.id] = fileAcc.id
                accountMappings.append(ImportAccountMapping(
                    fileAccountId: fileAcc.id,
                    fileAccountName: fileAcc.name,
                    targetAccountId: fileAcc.id,
                    createsNewAccount: true
                ))
            }
        }

        var accountsToDelete: [UUID]
        if mode == .replace {
            accountsToDelete = app.accounts
                .filter { !targetedAppAccountIds.contains($0.id) }
                .map(\.id)
        } else {
            accountsToDelete = []
        }

        let deletedAccountIds = Set(accountsToDelete)
        let survivingAppAccounts = app.accounts.filter { !deletedAccountIds.contains($0.id) }
        let updatedAccountById = Dictionary(accountsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let resultingAccounts: [ImportAccountSnapshot] = survivingAppAccounts.map { updatedAccountById[$0.id] ?? $0 } + accountsToCreate
        let resultingAccountIds = Set(resultingAccounts.map(\.id))

        var survivingByNormName: [String: [ImportAccountSnapshot]] = [:]
        for acc in survivingAppAccounts.sorted(by: { (!$0.isArchived && $1.isArchived) }) {
            survivingByNormName[ImportTextNormalizer.normalizeKey(acc.name), default: []].append(acc)
        }

        var synthesizedFallbackAccount: ImportAccountSnapshot? = nil

        func resolveFallbackAccountId() -> UUID {
            if let explicit = options.fallbackAccountId, resultingAccountIds.contains(explicit) {
                return explicit
            }
            if let firstActive = resultingAccounts.first(where: { !$0.isArchived }) {
                return firstActive.id
            }
            if let firstAny = resultingAccounts.first {
                return firstAny.id
            }
            if let existingFallback = synthesizedFallbackAccount {
                return existingFallback.id
            }
            let fallbackId = Self.fallbackAccountId
            // S-71s4: «Sostituisci» con un file senza conti, quando l'app ha già il conto di ripiego di un import
            // precedente: si tiene quello invece di eliminarlo e ricrearlo con lo stesso id nello stesso piano.
            if let existingFallback = appAccountsById[fallbackId] {
                accountsToDelete.removeAll { $0 == fallbackId }
                synthesizedFallbackAccount = existingFallback
                return existingFallback.id
            }
            let resolvedFallbackName: String
            if let custom = options.fallbackAccountName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !custom.isEmpty {
                resolvedFallbackName = custom
            } else {
                resolvedFallbackName = "Importato"
            }
            let fallback = ImportAccountSnapshot(
                id: fallbackId,
                hasExplicitId: true,
                name: resolvedFallbackName,
                type: "Conto Bancario",
                initialBalance: 0,
                colorHex: "000000",
                isArchived: false,
                isExcludedFromTotal: false,
                sortOrder: resultingAccounts.count,
                createdAt: file.exportedAt ?? ImportLimits.minDate
            )
            synthesizedFallbackAccount = fallback
            accountsToCreate.append(fallback)
            return fallback.id
        }

        func resolveOptionalAccountId(accountId: UUID?, accountName: String?) -> UUID? {
            if let rawId = accountId {
                if let mapped = fileAccountToTargetId[rawId] {
                    return mapped
                }
                if resultingAccountIds.contains(rawId) {
                    return rawId
                }
            }
            if let rawName = accountName, !rawName.isEmpty {
                let norm = ImportTextNormalizer.normalizeKey(rawName)
                if let fileMatches = fileAccountsByNormName[norm], let first = fileMatches.first {
                    if fileMatches.count > 1 {
                        appendWarning(.ambiguousAccountName(name: rawName))
                    }
                    if let mapped = fileAccountToTargetId[first.id] {
                        return mapped
                    }
                }
                if let appMatches = survivingByNormName[norm], let first = appMatches.first {
                    if appMatches.count > 1 {
                        appendWarning(.ambiguousAccountName(name: rawName))
                    }
                    return first.id
                }
            }
            return nil
        }

        // MARK: 2. Categories (§5.2, §5.5, case 17)

        let appCategoriesById = Dictionary(app.categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let appCategoriesByNormName = Dictionary(
            app.categories.map { (ImportTextNormalizer.normalizeKey($0.name), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // Build complete category list from file.categories + referenced categories in transactions/rules/budgets
        var fileCategories: [ImportCategorySnapshot] = file.categories
        var fileCategoryNormNames = Set(file.categories.map { ImportTextNormalizer.normalizeKey($0.name) })
        var firstIconByCategoryNorm: [String: String] = [:]
        for tx in file.transactions {
            let norm = ImportTextNormalizer.normalizeKey(tx.category)
            if firstIconByCategoryNorm[norm] == nil && !tx.categoryIcon.isEmpty && tx.categoryIcon != "circle.dotted" {
                firstIconByCategoryNorm[norm] = tx.categoryIcon
            }
        }

        func registerReferencedCategory(_ rawName: String, fallbackIcon: String?) {
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "Tutti" else { return }
            let norm = ImportTextNormalizer.normalizeKey(trimmed)
            guard fileCategoryNormNames.insert(norm).inserted else { return }
            let icon = firstIconByCategoryNorm[norm]
                ?? (fallbackIcon?.isEmpty == false ? fallbackIcon : nil)
                ?? ImportReader.defaultCategoryIcons[trimmed]
                ?? "circle.dotted"
            let syntheticId = ImportDeterministicUUID.make(namespace: "import-category", seed: norm)
            fileCategories.append(ImportCategorySnapshot(
                id: syntheticId,
                hasExplicitId: false,
                name: trimmed,
                icon: icon,
                isDefault: ImportReader.defaultCategoryIcons[trimmed] != nil,
                sortOrder: fileCategories.count,
                createdAt: file.exportedAt ?? ImportLimits.minDate
            ))
        }

        for tx in file.transactions {
            registerReferencedCategory(tx.category, fallbackIcon: tx.categoryIcon)
        }
        for rule in file.recurringRules {
            registerReferencedCategory(rule.category, fallbackIcon: rule.categoryIcon)
        }
        for budget in file.budgets {
            for part in budget.category.split(separator: ",") {
                registerReferencedCategory(String(part), fallbackIcon: budget.categoryIcon)
            }
        }

        var categoriesToCreate: [ImportCategorySnapshot] = []
        var categoriesToUpdate: [ImportCategorySnapshot] = []
        var matchedAppCategoryIds: Set<UUID> = []

        for fileCat in fileCategories {
            let norm = ImportTextNormalizer.normalizeKey(fileCat.name)
            if fileCat.hasExplicitId, let existing = appCategoriesById[fileCat.id] {
                matchedAppCategoryIds.insert(existing.id)
                if categoriesEqual(fileCat, existing) {
                    alreadyPresent.categories += 1
                } else if mode == .replace || options.conflictResolution == .useFile {
                    categoriesToUpdate.append(fileCat)
                } else {
                    conflictsKeptApp.categories += 1
                }
            } else if let existingByName = appCategoriesByNormName[norm] {
                matchedAppCategoryIds.insert(existingByName.id)
                if mode == .replace && fileCat.hasExplicitId && !categoriesEqual(fileCat, existingByName) {
                    categoriesToUpdate.append(ImportCategorySnapshot(
                        id: existingByName.id,
                        hasExplicitId: true,
                        name: fileCat.name,
                        icon: fileCat.icon,
                        isDefault: existingByName.isDefault || fileCat.isDefault,
                        sortOrder: fileCat.sortOrder,
                        createdAt: fileCat.createdAt
                    ))
                } else {
                    alreadyPresent.categories += 1
                }
            } else {
                categoriesToCreate.append(fileCat)
            }
        }

        let categoriesToDelete: [UUID]
        if mode == .replace {
            // §5.5: Le categorie predefinite non si eliminano mai
            categoriesToDelete = app.categories
                .filter { !$0.isDefault && !matchedAppCategoryIds.contains($0.id) }
                .map(\.id)
        } else {
            categoriesToDelete = []
        }

        // MARK: 3. Resolve transaction accounts & Transfer Recomposition (I13, case 19)

        var resolvedTransactions: [ImportTransactionSnapshot] = file.transactions.map { tx in
            let resolvedAccount = resolveOptionalAccountId(accountId: tx.accountId, accountName: tx.accountName)
            let keepsMissingAccount = options.preservesMissingTransactionAccounts
                && tx.accountId == nil
                && (tx.accountName?.isEmpty ?? true)
            let targetAccount = keepsMissingAccount ? resolvedAccount : (resolvedAccount ?? resolveFallbackAccountId())
            return ImportTransactionSnapshot(
                id: tx.id,
                hasExplicitId: tx.hasExplicitId,
                name: tx.name,
                amount: tx.amount,
                type: tx.type,
                category: tx.category,
                categoryIcon: tx.categoryIcon,
                date: tx.date,
                isDone: tx.isDone,
                isFixed: tx.isFixed,
                isTransfer: tx.isTransfer,
                transferGroupId: tx.transferGroupId,
                notes: tx.notes,
                recurringFrequency: tx.recurringFrequency,
                templateId: tx.templateId,
                accountId: targetAccount,
                accountName: tx.accountName,
                createdAt: tx.createdAt
            )
        }

        resolvedTransactions = recomposeAndValidateTransfers(
            resolvedTransactions,
            format: file.format,
            mode: mode,
            appTransactions: app.transactions,
            calendar: calendar,
            onOrphan: { tx in appendWarning(.orphanTransferLeg(transactionId: tx.id, name: tx.name)) }
        )

        // MARK: 4. Recurring Rules (I3, I4, I5, I6, I12, case 18)

        let appRulesById = Dictionary(app.recurringRules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var appRuleDupCounts: [RuleDuplicateKey: Int] = [:]
        for r in app.recurringRules {
            let key = RuleDuplicateKey(
                normalizedName: ImportTextNormalizer.normalizeKey(r.name),
                type: r.type,
                amount: r.amount,
                frequency: r.frequency,
                startDay: DayKey(r.startDate, calendar: calendar),
                accountId: r.accountId
            )
            appRuleDupCounts[key, default: 0] += 1
        }

        var recurringRulesToCreate: [ImportRecurringRuleSnapshot] = []
        var recurringRulesToUpdate: [ImportRecurringRuleSnapshot] = []
        var matchedAppRuleIds: Set<UUID> = []
        var skippedRuleIdsInAdd: Set<UUID> = []

        for rawRule in file.recurringRules {
            let resolvedAccId = resolveOptionalAccountId(accountId: rawRule.accountId, accountName: nil)
            let rule = ImportRecurringRuleSnapshot(
                id: rawRule.id,
                name: rawRule.name,
                type: rawRule.type,
                category: rawRule.category,
                categoryIcon: rawRule.categoryIcon,
                notes: rawRule.notes,
                amount: rawRule.amount,
                isFixed: rawRule.isFixed,
                accountId: resolvedAccId,
                frequency: rawRule.frequency,
                startDate: rawRule.startDate,
                endDate: rawRule.endDate,
                exceptionsJSON: rawRule.exceptionsJSON,
                materializedThrough: rawRule.materializedThrough,
                createdAt: rawRule.createdAt
            )

            if let existing = appRulesById[rule.id] {
                matchedAppRuleIds.insert(existing.id)
                if rulesEqual(rule, existing) {
                    alreadyPresent.recurringRules += 1
                    if mode == .add { skippedRuleIdsInAdd.insert(rule.id) }
                } else if mode == .replace || options.conflictResolution == .useFile {
                    recurringRulesToUpdate.append(rule)
                } else {
                    conflictsKeptApp.recurringRules += 1
                    if mode == .add { skippedRuleIdsInAdd.insert(rule.id) }
                }
            } else if mode == .add {
                let dupKey = RuleDuplicateKey(
                    normalizedName: ImportTextNormalizer.normalizeKey(rule.name),
                    type: rule.type,
                    amount: rule.amount,
                    frequency: rule.frequency,
                    startDay: DayKey(rule.startDate, calendar: calendar),
                    accountId: rule.accountId
                )
                if let count = appRuleDupCounts[dupKey], count > 0 {
                    appRuleDupCounts[dupKey] = count - 1
                    if options.importPossibleDuplicates {
                        recurringRulesToCreate.append(rule)
                    } else {
                        possibleDuplicates.recurringRules += 1
                        skippedRuleIdsInAdd.insert(rule.id)
                    }
                } else {
                    recurringRulesToCreate.append(rule)
                }
            } else {
                recurringRulesToCreate.append(rule)
            }
        }

        let recurringRulesToDelete: [UUID]
        if mode == .replace {
            recurringRulesToDelete = app.recurringRules
                .filter { !matchedAppRuleIds.contains($0.id) }
                .map(\.id)
        } else {
            recurringRulesToDelete = []
        }

        // MARK: 5. Transactions (I3, I4, I5, I6, I12, case 18)

        let appTxById = Dictionary(app.transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var appTxDupCounts: [TransactionDuplicateKey: Int] = [:]
        for tx in app.transactions {
            let key = TransactionDuplicateKey(
                day: DayKey(tx.date, calendar: calendar),
                type: tx.type,
                amount: tx.amount,
                normalizedName: ImportTextNormalizer.normalizeKey(tx.name),
                accountId: tx.accountId
            )
            appTxDupCounts[key, default: 0] += 1
        }

        var transactionsToCreate: [ImportTransactionSnapshot] = []
        var transactionsToUpdate: [ImportTransactionSnapshot] = []
        var matchedAppTxIds: Set<UUID> = []

        for tx in resolvedTransactions {
            // Case 18: In «Aggiungi» con stessa regola già presente, salta anche le sue occorrenze
            if mode == .add,
               !tx.templateId.isEmpty,
               let tplId = UUID(uuidString: tx.templateId),
               skippedRuleIdsInAdd.contains(tplId) {
                alreadyPresent.transactions += 1
                continue
            }

            if tx.hasExplicitId, let existing = appTxById[tx.id] {
                matchedAppTxIds.insert(existing.id)
                if transactionsEqual(tx, existing, format: file.format) {
                    alreadyPresent.transactions += 1
                } else if mode == .replace || options.conflictResolution == .useFile {
                    transactionsToUpdate.append(mergedTransaction(tx, existing: existing, format: file.format))
                } else {
                    conflictsKeptApp.transactions += 1
                }
            } else if mode == .add {
                // I4: doppione per contenuto (stessa data di calendario, tipo, importo, nome normalizzato, conto)
                let dupKey = TransactionDuplicateKey(
                    day: DayKey(tx.date, calendar: calendar),
                    type: tx.type,
                    amount: tx.amount,
                    normalizedName: ImportTextNormalizer.normalizeKey(tx.name),
                    accountId: tx.accountId
                )
                if let count = appTxDupCounts[dupKey], count > 0 {
                    appTxDupCounts[dupKey] = count - 1
                    if options.importPossibleDuplicates {
                        transactionsToCreate.append(tx)
                    } else {
                        possibleDuplicates.transactions += 1
                    }
                } else {
                    transactionsToCreate.append(tx)
                }
            } else {
                transactionsToCreate.append(tx)
            }
        }

        let transactionsToDelete: [UUID]
        if mode == .replace {
            transactionsToDelete = app.transactions
                .filter { !matchedAppTxIds.contains($0.id) }
                .map(\.id)
        } else {
            transactionsToDelete = []
        }

        // MARK: 6. Budgets (I3, I4, I5, I6, §5.3, case 31)

        let appBudgetsById = Dictionary(app.budgets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var existingBudgetKeys: Set<BudgetDuplicateKey> = Set(app.budgets.map {
            BudgetDuplicateKey(
                normalizedCategory: ImportTextNormalizer.normalizeKey($0.category),
                month: $0.month,
                year: $0.year,
                accountId: $0.accountId
            )
        })

        var budgetsToCreate: [ImportBudgetSnapshot] = []
        var budgetsToUpdate: [ImportBudgetSnapshot] = []
        var matchedAppBudgetIds: Set<UUID> = []

        for rawBudget in file.budgets {
            let resolvedAccId = resolveOptionalAccountId(accountId: rawBudget.accountId, accountName: rawBudget.accountName)
            let budget = ImportBudgetSnapshot(
                id: rawBudget.id,
                category: rawBudget.category,
                categoryIcon: rawBudget.categoryIcon,
                monthlyLimit: rawBudget.monthlyLimit,
                month: rawBudget.month,
                year: rawBudget.year,
                accountId: resolvedAccId,
                accountName: rawBudget.accountName,
                createdAt: rawBudget.createdAt
            )

            if let existing = appBudgetsById[budget.id] {
                matchedAppBudgetIds.insert(existing.id)
                if budgetsEqual(budget, existing, format: file.format) {
                    alreadyPresent.budgets += 1
                } else if mode == .replace || options.conflictResolution == .useFile {
                    budgetsToUpdate.append(mergedBudget(budget, existing: existing, format: file.format))
                } else {
                    conflictsKeptApp.budgets += 1
                }
            } else if mode == .add {
                // §5.3, case 31: budget doppione = stessa categoria + mese + anno + conto
                let dupKey = BudgetDuplicateKey(
                    normalizedCategory: ImportTextNormalizer.normalizeKey(budget.category),
                    month: budget.month,
                    year: budget.year,
                    accountId: budget.accountId
                )
                if existingBudgetKeys.contains(dupKey) {
                    if options.importPossibleDuplicates {
                        budgetsToCreate.append(budget)
                    } else {
                        possibleDuplicates.budgets += 1
                    }
                } else {
                    existingBudgetKeys.insert(dupKey)
                    budgetsToCreate.append(budget)
                }
            } else {
                budgetsToCreate.append(budget)
            }
        }

        let budgetsToDelete: [UUID]
        if mode == .replace {
            budgetsToDelete = app.budgets
                .filter { !matchedAppBudgetIds.contains($0.id) }
                .map(\.id)
        } else {
            budgetsToDelete = []
        }

        // MARK: 7. Goals (I3, I4, I5, I6)

        let appGoalsById = Dictionary(app.goals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var appGoalDupCounts: [GoalDuplicateKey: Int] = [:]
        for g in app.goals {
            let key = GoalDuplicateKey(
                normalizedName: ImportTextNormalizer.normalizeKey(g.name),
                targetAmount: g.targetAmount,
                deadlineDay: g.deadline.map { DayKey($0, calendar: calendar) }
            )
            appGoalDupCounts[key, default: 0] += 1
        }

        var goalsToCreate: [ImportGoalSnapshot] = []
        var goalsToUpdate: [ImportGoalSnapshot] = []
        var matchedAppGoalIds: Set<UUID> = []

        for goal in file.goals {
            if let existing = appGoalsById[goal.id] {
                matchedAppGoalIds.insert(existing.id)
                if goalsEqual(goal, existing, format: file.format) {
                    alreadyPresent.goals += 1
                } else if mode == .replace || options.conflictResolution == .useFile {
                    goalsToUpdate.append(mergedGoal(goal, existing: existing, format: file.format))
                } else {
                    conflictsKeptApp.goals += 1
                }
            } else if mode == .add {
                let dupKey = GoalDuplicateKey(
                    normalizedName: ImportTextNormalizer.normalizeKey(goal.name),
                    targetAmount: goal.targetAmount,
                    deadlineDay: goal.deadline.map { DayKey($0, calendar: calendar) }
                )
                if let count = appGoalDupCounts[dupKey], count > 0 {
                    appGoalDupCounts[dupKey] = count - 1
                    if options.importPossibleDuplicates {
                        goalsToCreate.append(goal)
                    } else {
                        possibleDuplicates.goals += 1
                    }
                } else {
                    goalsToCreate.append(goal)
                }
            } else {
                goalsToCreate.append(goal)
            }
        }

        let goalsToDelete: [UUID]
        if mode == .replace {
            goalsToDelete = app.goals
                .filter { !matchedAppGoalIds.contains($0.id) }
                .map(\.id)
        } else {
            goalsToDelete = []
        }

        // MARK: 8. Spese divise e incassi (S-88, D4): sullo stato dei movimenti che risulta dal piano

        var splitPlan = SplitPlan()
        if app.supportsSplits {
            let deletedTxIds = Set(transactionsToDelete)
            var resultingTxIds = Set(app.transactions.map(\.id)).subtracting(deletedTxIds)
            for tx in transactionsToCreate { resultingTxIds.insert(tx.id) }
            splitPlan = planSplits(
                fileSplits: file.splits,
                filePayments: file.splitPayments,
                appSplits: app.splits,
                appPayments: app.splitPayments,
                resultingTransactionIds: resultingTxIds,
                deletedTransactionIds: deletedTxIds,
                mode: mode,
                conflictResolution: options.conflictResolution
            )
            alreadyPresent.splits += splitPlan.alreadyPresentSplits
            alreadyPresent.splitPayments += splitPlan.alreadyPresentPayments
            conflictsKeptApp.splits += splitPlan.conflictsKeptSplits
            if splitPlan.skippedSplits > 0 { appendWarning(.splitsSkipped(count: splitPlan.skippedSplits)) }
            if splitPlan.skippedPayments > 0 { appendWarning(.splitPaymentsSkipped(count: splitPlan.skippedPayments)) }
            if mode == .replace, !splitPlan.splitsToDelete.isEmpty {
                appendWarning(.splitsWillBeRemoved(count: splitPlan.splitsToDelete.count))
            }
        } else if !file.splits.isEmpty || !file.splitPayments.isEmpty {
            // D6: contenitore senza spese divise (test, archivio vecchio) → divisioni del file saltate, nessun crash.
            appendWarning(.unknownFutureFeaturesPresent(keys: ["splitPayments", "splits"]))
        }

        return ImportPlan(
            mode: mode,
            format: file.format,
            isAppEmpty: app.isEmpty,
            accountMappings: accountMappings,
            fallbackAccountId: synthesizedFallbackAccount?.id ?? options.fallbackAccountId,
            accountsToCreate: accountsToCreate,
            accountsToUpdate: accountsToUpdate,
            accountsToDelete: accountsToDelete,
            categoriesToCreate: categoriesToCreate,
            categoriesToUpdate: categoriesToUpdate,
            categoriesToDelete: categoriesToDelete,
            transactionsToCreate: transactionsToCreate,
            transactionsToUpdate: transactionsToUpdate,
            transactionsToDelete: transactionsToDelete,
            recurringRulesToCreate: recurringRulesToCreate,
            recurringRulesToUpdate: recurringRulesToUpdate,
            recurringRulesToDelete: recurringRulesToDelete,
            budgetsToCreate: budgetsToCreate,
            budgetsToUpdate: budgetsToUpdate,
            budgetsToDelete: budgetsToDelete,
            goalsToCreate: goalsToCreate,
            goalsToUpdate: goalsToUpdate,
            goalsToDelete: goalsToDelete,
            alreadyPresent: alreadyPresent,
            possibleDuplicates: possibleDuplicates,
            conflictsKeptApp: conflictsKeptApp,
            invalidRows: file.invalidRows,
            warnings: warnings,
            splitsToCreate: splitPlan.splitsToCreate,
            splitsToUpdate: splitPlan.splitsToUpdate,
            splitsToDelete: splitPlan.splitsToDelete,
            splitPaymentsToCreate: splitPlan.paymentsToCreate,
            splitPaymentsToDelete: splitPlan.paymentsToDelete
        )
    }

    // MARK: - Spese divise (S-88, D4–D5): pianificazione pura e cascata I-S1

    struct SplitPlan: Equatable, Sendable {
        var splitsToCreate: [SplitSnapshot] = []
        var splitsToUpdate: [SplitSnapshot] = []
        var splitsToDelete: [UUID] = []
        var paymentsToCreate: [SplitPaymentSnapshot] = []
        var paymentsToDelete: [UUID] = []
        var alreadyPresentSplits = 0
        var alreadyPresentPayments = 0
        var conflictsKeptSplits = 0
        var skippedSplits = 0
        var skippedPayments = 0
    }

    /// «Aggiungi»: mai spostare una divisione su un'altra spesa, mai una seconda divisione sulla stessa spesa,
    /// niente orfani. «Sostituisci»: il file è la verità. Gli incassi non si modificano mai (solo creati/cancellati).
    /// Alla fine la cascata I-S1 toglie divisioni e incassi rimasti senza la spesa o il rimborso cancellati qui.
    static func planSplits(
        fileSplits: [SplitSnapshot],
        filePayments: [SplitPaymentSnapshot],
        appSplits: [SplitSnapshot],
        appPayments: [SplitPaymentSnapshot],
        resultingTransactionIds: Set<UUID>,
        deletedTransactionIds: Set<UUID>,
        mode: ImportMode,
        conflictResolution: ImportConflictResolution
    ) -> SplitPlan {
        var out = SplitPlan()
        let appSplitById = Dictionary(appSplits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let appPaymentIds = Set(appPayments.map(\.id))
        // Spese già occupate da una divisione: in «Aggiungi» quelle dell'app, in «Sostituisci» solo quelle del file
        // già accettate (mai due divisioni sulla stessa spesa).
        var claimedExpenseIds: Set<UUID> = mode == .add ? Set(appSplits.map(\.expenseTransactionId)) : []
        var acceptedFileSplitIds: Set<UUID> = []
        var skippedFileSplitIds: Set<UUID> = []
        // S-88c: divisioni in conflitto tenute nella versione dell'app: i loro incassi del file si scartano.
        var keptAppSplitIds: Set<UUID> = []

        for split in fileSplits {
            if let existing = appSplitById[split.id] {
                if mode == .add && existing.expenseTransactionId != split.expenseTransactionId {
                    skippedFileSplitIds.insert(split.id)
                    out.skippedSplits += 1
                    continue
                }
                if mode == .replace && (!resultingTransactionIds.contains(split.expenseTransactionId)
                    || claimedExpenseIds.contains(split.expenseTransactionId)) {
                    skippedFileSplitIds.insert(split.id)
                    out.skippedSplits += 1
                    continue
                }
                claimedExpenseIds.insert(split.expenseTransactionId)
                acceptedFileSplitIds.insert(split.id)
                if splitsEqual(split, existing, includingIdentity: mode == .replace) {
                    out.alreadyPresentSplits += 1
                } else if mode == .replace {
                    out.splitsToUpdate.append(split)
                } else if conflictResolution == .useFile {
                    out.splitsToUpdate.append(withMutableFields(of: split, on: existing))
                } else {
                    keptAppSplitIds.insert(split.id)
                    out.conflictsKeptSplits += 1
                }
            } else {
                guard resultingTransactionIds.contains(split.expenseTransactionId),
                      !claimedExpenseIds.contains(split.expenseTransactionId) else {
                    skippedFileSplitIds.insert(split.id)
                    out.skippedSplits += 1
                    continue
                }
                claimedExpenseIds.insert(split.expenseTransactionId)
                acceptedFileSplitIds.insert(split.id)
                out.splitsToCreate.append(split)
            }
        }

        if mode == .replace {
            out.splitsToDelete = appSplits.filter { !acceptedFileSplitIds.contains($0.id) }.map(\.id)
        }
        let deletedSplitIdSet = Set(out.splitsToDelete)
        let resultingSplitIds = Set(appSplits.map(\.id)).subtracting(deletedSplitIdSet)
            .union(out.splitsToCreate.map(\.id))

        var acceptedFilePaymentIds: Set<UUID> = []
        for payment in filePayments {
            let exists = appPaymentIds.contains(payment.id)
            if mode == .add && exists {
                out.alreadyPresentPayments += 1 // immutabile: mai aggiornato, anche con «usa il file»
                continue
            }
            let hasSplit = resultingSplitIds.contains(payment.splitId) && !skippedFileSplitIds.contains(payment.splitId)
                && !keptAppSplitIds.contains(payment.splitId)
            let hasRefund = payment.kind != SplitLimits.paymentKindMoney
                || payment.transactionId.map { resultingTransactionIds.contains($0) } == true
            guard hasSplit, hasRefund else {
                out.skippedPayments += 1
                continue
            }
            acceptedFilePaymentIds.insert(payment.id)
            if exists {
                out.alreadyPresentPayments += 1 // «Sostituisci»: si tiene l'incasso locale (immutabile)
            } else {
                out.paymentsToCreate.append(payment)
            }
        }
        if mode == .replace {
            out.paymentsToDelete = appPayments.filter { !acceptedFilePaymentIds.contains($0.id) }.map(\.id)
        }

        // Cascata I-S1: solo ciò che questa operazione lascia senza spesa o rimborso. Gli orfani già presenti
        // nell'app (riga arrivata dalla sync prima della sua spesa, caso 37) non si toccano.
        // Le divisioni aggiornate entrano con la spesa nuova: altrimenti la spesa vecchia cancellata le trascinerebbe via.
        let deletedPaymentIdSet = Set(out.paymentsToDelete)
        let updatedSplitById = Dictionary(out.splitsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let cascade = cascadeDeletions(
            splits: appSplits.filter { !deletedSplitIdSet.contains($0.id) }.map { updatedSplitById[$0.id] ?? $0 }
                + out.splitsToCreate,
            payments: appPayments.filter { !deletedPaymentIdSet.contains($0.id) } + out.paymentsToCreate,
            deletedTransactionIds: deletedTransactionIds,
            deletedSplitIds: deletedSplitIdSet
        )
        if !cascade.splitIds.isEmpty {
            let createdCascade = Set(out.splitsToCreate.map(\.id)).intersection(cascade.splitIds)
            out.splitsToCreate.removeAll { cascade.splitIds.contains($0.id) }
            out.splitsToUpdate.removeAll { cascade.splitIds.contains($0.id) }
            out.splitsToDelete += cascade.splitIds.subtracting(createdCascade).sorted { $0.uuidString < $1.uuidString }
        }
        if !cascade.paymentIds.isEmpty {
            let createdCascade = Set(out.paymentsToCreate.map(\.id)).intersection(cascade.paymentIds)
            out.paymentsToCreate.removeAll { cascade.paymentIds.contains($0.id) }
            out.paymentsToDelete += cascade.paymentIds.subtracting(createdCascade).sorted { $0.uuidString < $1.uuidString }
        }
        return out
    }

    /// Cascata I-S1 (funzione pura, usata anche dagli Annulla): divisioni la cui spesa è stata cancellata,
    /// con tutti i loro incassi; incassi della divisione cancellata o «money» il cui rimborso è stato cancellato.
    static func cascadeDeletions(
        splits: [SplitSnapshot],
        payments: [SplitPaymentSnapshot],
        deletedTransactionIds: Set<UUID>,
        deletedSplitIds: Set<UUID>
    ) -> (splitIds: Set<UUID>, paymentIds: Set<UUID>) {
        let splitIds = Set(splits.filter { deletedTransactionIds.contains($0.expenseTransactionId) }.map(\.id))
        let goneSplits = splitIds.union(deletedSplitIds)
        let paymentIds = Set(payments.filter { payment in
            goneSplits.contains(payment.splitId)
                || (payment.kind == SplitLimits.paymentKindMoney
                    && payment.transactionId.map { deletedTransactionIds.contains($0) } == true)
        }.map(\.id))
        return (splitIds, paymentIds)
    }

    /// Partecipanti confrontati per contenuto (stesso significato anche se il testo JSON è scritto da un'altra
    /// piattaforma); JSON illeggibile confrontato come testo.
    private static func participantsEqual(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard let pa = SplitParticipantCodec.decode(a), let pb = SplitParticipantCodec.decode(b) else { return false }
        let order: (SplitParticipantSnapshot, SplitParticipantSnapshot) -> Bool = {
            ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString)
        }
        return pa.sorted(by: order) == pb.sorted(by: order)
    }

    private static func splitsEqual(_ file: SplitSnapshot, _ app: SplitSnapshot, includingIdentity: Bool) -> Bool {
        let mutable = file.mode == app.mode
            && file.includeMe == app.includeMe
            && optionalDateEqual(file.archivedAt, app.archivedAt)
            && participantsEqual(file.participantsJSON, app.participantsJSON)
        guard includingIdentity else { return mutable }
        return mutable
            && file.expenseTransactionId == app.expenseTransactionId
            && file.direction == app.direction
            && file.schemaVersion == app.schemaVersion
            && file.ruleId == app.ruleId
            && abs(file.createdAt.timeIntervalSince(app.createdAt)) < 1.0
    }

    /// «Aggiungi» con «usa il file»: cambiano solo modo, «includi me», partecipanti e archiviazione.
    private static func withMutableFields(of file: SplitSnapshot, on app: SplitSnapshot) -> SplitSnapshot {
        SplitSnapshot(
            id: app.id,
            expenseTransactionId: app.expenseTransactionId,
            direction: app.direction,
            schemaVersion: app.schemaVersion,
            mode: file.mode,
            includeMe: file.includeMe,
            participantsJSON: file.participantsJSON,
            archivedAt: file.archivedAt,
            ruleId: app.ruleId,
            createdAt: app.createdAt
        )
    }

    /// Applica un `ImportPlan` in memoria a un `ImportAppSnapshot` (funzione pura utile per test e invarianti).
    static func applying(_ plan: ImportPlan, to app: ImportAppSnapshot) -> ImportAppSnapshot {
        let accDelete = Set(plan.accountsToDelete)
        let accUpdate = Dictionary(plan.accountsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let accounts = app.accounts.filter { !accDelete.contains($0.id) }.map { accUpdate[$0.id] ?? $0 } + plan.accountsToCreate

        let catDelete = Set(plan.categoriesToDelete)
        let catUpdate = Dictionary(plan.categoriesToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let categories = app.categories.filter { !catDelete.contains($0.id) }.map { catUpdate[$0.id] ?? $0 } + plan.categoriesToCreate

        let txDelete = Set(plan.transactionsToDelete)
        let txUpdate = Dictionary(plan.transactionsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let transactions = app.transactions.filter { !txDelete.contains($0.id) }.map { txUpdate[$0.id] ?? $0 } + plan.transactionsToCreate

        let ruleDelete = Set(plan.recurringRulesToDelete)
        let ruleUpdate = Dictionary(plan.recurringRulesToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rules = app.recurringRules.filter { !ruleDelete.contains($0.id) }.map { ruleUpdate[$0.id] ?? $0 } + plan.recurringRulesToCreate

        let budDelete = Set(plan.budgetsToDelete)
        let budUpdate = Dictionary(plan.budgetsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let budgets = app.budgets.filter { !budDelete.contains($0.id) }.map { budUpdate[$0.id] ?? $0 } + plan.budgetsToCreate

        let goalDelete = Set(plan.goalsToDelete)
        let goalUpdate = Dictionary(plan.goalsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let goals = app.goals.filter { !goalDelete.contains($0.id) }.map { goalUpdate[$0.id] ?? $0 } + plan.goalsToCreate

        let splitDelete = Set(plan.splitsToDelete)
        let splitUpdate = Dictionary(plan.splitsToUpdate.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let splits = app.splits.filter { !splitDelete.contains($0.id) }.map { splitUpdate[$0.id] ?? $0 } + plan.splitsToCreate

        let paymentDelete = Set(plan.splitPaymentsToDelete)
        let payments = app.splitPayments.filter { !paymentDelete.contains($0.id) } + plan.splitPaymentsToCreate

        return ImportAppSnapshot(
            accounts: accounts,
            categories: categories,
            transactions: transactions,
            recurringRules: rules,
            budgets: budgets,
            goals: goals,
            splits: splits,
            splitPayments: payments,
            userEmail: app.userEmail,
            currencyCode: app.currencyCode,
            supportsSplits: app.supportsSplits
        )
    }

    /// Importi del file ai centesimi (il lettore conserva la precisione esatta, l'app no).
    static func roundingAmountsToCents(_ file: ImportFile) -> ImportFile {
        var rounded = file
        rounded.accounts = file.accounts.map { var a = $0; a.initialBalance = ImportLimits.roundedToCents(a.initialBalance); return a }
        rounded.transactions = file.transactions.map { var t = $0; t.amount = ImportLimits.roundedToCents(t.amount); return t }
        rounded.recurringRules = file.recurringRules.map { var r = $0; r.amount = ImportLimits.roundedToCents(r.amount); return r }
        rounded.budgets = file.budgets.map { var b = $0; b.monthlyLimit = ImportLimits.roundedToCents(b.monthlyLimit); return b }
        rounded.goals = file.goals.map { goal in
            var g = goal
            g.targetAmount = ImportLimits.roundedToCents(g.targetAmount)
            g.currentAmount = ImportLimits.roundedToCents(g.currentAmount)
            return g
        }
        return rounded
    }

    // MARK: - Transfer Recomposition (I13 & Case 19)

    private static func recomposeAndValidateTransfers(
        _ transactions: [ImportTransactionSnapshot],
        format: ImportFormat,
        mode: ImportMode,
        appTransactions: [ImportTransactionSnapshot],
        calendar: Calendar,
        onOrphan: (ImportTransactionSnapshot) -> Void
    ) -> [ImportTransactionSnapshot] {
        var result = transactions

        // 1) V1 transfer recomposition (I13): match opposite-type legs on same day, same amount,
        // different accounts, createdAt within 5 seconds.
        if format == .legacyV1 {
            let transferIndices = result.indices.filter { result[$0].isTransfer && result[$0].transferGroupId.isEmpty }
                .sorted { lhs, rhs in
                    let a = result[lhs], b = result[rhs]
                    if a.date != b.date { return a.date < b.date }
                    if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
                    return a.id.uuidString < b.id.uuidString
                }

            var pairedIndices: Set<Int> = []
            for posA in 0..<transferIndices.count {
                let idxA = transferIndices[posA]
                if pairedIndices.contains(idxA) { continue }
                let a = result[idxA]
                let dayA = DayKey(a.date, calendar: calendar)

                var matchedIdxB: Int? = nil
                for posB in (posA + 1)..<transferIndices.count {
                    let idxB = transferIndices[posB]
                    let b = result[idxB]
                    if DayKey(b.date, calendar: calendar) != dayA { break }
                    if pairedIndices.contains(idxB) { continue }
                    guard a.type != b.type,
                          a.amount == b.amount,
                          let accA = a.accountId, let accB = b.accountId, accA != accB,
                          abs(a.createdAt.timeIntervalSince(b.createdAt)) <= ImportLimits.transferRecompositionWindowSeconds else {
                        continue
                    }
                    matchedIdxB = idxB
                    break
                }

                if let idxB = matchedIdxB {
                    let b = result[idxB]
                    let idLow = min(a.id.uuidString, b.id.uuidString)
                    let idHigh = max(a.id.uuidString, b.id.uuidString)
                    let groupId = ImportDeterministicUUID.make(
                        namespace: "v1-transfer-group",
                        seed: "\(idLow)|\(idHigh)"
                    ).uuidString
                    result[idxA] = withTransfer(a, isTransfer: true, transferGroupId: groupId)
                    result[idxB] = withTransfer(b, isTransfer: true, transferGroupId: groupId)
                    pairedIndices.insert(idxA)
                    pairedIndices.insert(idxB)
                } else {
                    // Unmatched leg enters as single movement with warning (I13 / case 19)
                    result[idxA] = withTransfer(a, isTransfer: false, transferGroupId: "")
                    onOrphan(a)
                }
            }
        }

        // 2) V2 orphan transfer leg check (case 19): a transfer leg with no partner in file or surviving app
        if format == .backupV2 {
            var countsByGroup: [String: Set<UUID>] = [:]
            for tx in result where tx.isTransfer && !tx.transferGroupId.isEmpty {
                countsByGroup[tx.transferGroupId, default: []].insert(tx.id)
            }
            if mode == .add {
                for tx in appTransactions where tx.isTransfer && !tx.transferGroupId.isEmpty {
                    countsByGroup[tx.transferGroupId, default: []].insert(tx.id)
                }
            }
            for idx in result.indices where result[idx].isTransfer {
                let tx = result[idx]
                let groupCount = tx.transferGroupId.isEmpty ? 1 : (countsByGroup[tx.transferGroupId]?.count ?? 0)
                if groupCount < 2 {
                    result[idx] = withTransfer(tx, isTransfer: false, transferGroupId: "")
                    onOrphan(tx)
                }
            }
        }

        return result
    }

    private static func withTransfer(
        _ tx: ImportTransactionSnapshot,
        isTransfer: Bool,
        transferGroupId: String
    ) -> ImportTransactionSnapshot {
        ImportTransactionSnapshot(
            id: tx.id,
            hasExplicitId: tx.hasExplicitId,
            name: tx.name,
            amount: tx.amount,
            type: tx.type,
            category: tx.category,
            categoryIcon: tx.categoryIcon,
            date: tx.date,
            isDone: tx.isDone,
            isFixed: tx.isFixed,
            isTransfer: isTransfer,
            transferGroupId: transferGroupId,
            notes: tx.notes,
            recurringFrequency: tx.recurringFrequency,
            templateId: tx.templateId,
            accountId: tx.accountId,
            accountName: tx.accountName,
            createdAt: tx.createdAt
        )
    }

    // MARK: - Content Comparison & Merging Helpers (I5)

    private static func accountsEqual(_ fileAcc: ImportAccountSnapshot, _ appAcc: ImportAccountSnapshot, format: ImportFormat) -> Bool {
        let base = fileAcc.name == appAcc.name
            && fileAcc.type == appAcc.type
            && fileAcc.initialBalance == appAcc.initialBalance
            && fileAcc.isArchived == appAcc.isArchived
            && fileAcc.isExcludedFromTotal == appAcc.isExcludedFromTotal
        if format == .backupV2 {
            return base && fileAcc.colorHex == appAcc.colorHex
        }
        return base
    }

    private static func mergedAccount(_ fileAcc: ImportAccountSnapshot, existing: ImportAccountSnapshot, format: ImportFormat) -> ImportAccountSnapshot {
        guard format == .legacyV1 else { return fileAcc }
        // V1 lacks colorHex: preserve existing colorHex on update
        return ImportAccountSnapshot(
            id: fileAcc.id,
            hasExplicitId: true,
            name: fileAcc.name,
            type: fileAcc.type,
            initialBalance: fileAcc.initialBalance,
            colorHex: existing.colorHex,
            isArchived: fileAcc.isArchived,
            isExcludedFromTotal: fileAcc.isExcludedFromTotal,
            sortOrder: existing.sortOrder,
            createdAt: fileAcc.createdAt
        )
    }

    private static func categoriesEqual(_ a: ImportCategorySnapshot, _ b: ImportCategorySnapshot) -> Bool {
        a.name == b.name && a.icon == b.icon && a.sortOrder == b.sortOrder
    }

    private static func transactionsEqual(_ fileTx: ImportTransactionSnapshot, _ appTx: ImportTransactionSnapshot, format: ImportFormat) -> Bool {
        let base = fileTx.name == appTx.name
            && fileTx.amount == appTx.amount
            && fileTx.type == appTx.type
            && fileTx.category == appTx.category
            && abs(fileTx.date.timeIntervalSince(appTx.date)) < 1.0
            && fileTx.isDone == appTx.isDone
            && fileTx.isFixed == appTx.isFixed
            && fileTx.isTransfer == appTx.isTransfer
            && fileTx.notes == appTx.notes
            && fileTx.accountId == appTx.accountId
        if format == .backupV2 {
            return base
                && fileTx.categoryIcon == appTx.categoryIcon
                && fileTx.transferGroupId == appTx.transferGroupId
                && fileTx.recurringFrequency == appTx.recurringFrequency
                && fileTx.templateId == appTx.templateId
        }
        return base
    }

    private static func mergedTransaction(_ fileTx: ImportTransactionSnapshot, existing: ImportTransactionSnapshot, format: ImportFormat) -> ImportTransactionSnapshot {
        guard format == .legacyV1 else { return fileTx }
        return ImportTransactionSnapshot(
            id: fileTx.id,
            hasExplicitId: true,
            name: fileTx.name,
            amount: fileTx.amount,
            type: fileTx.type,
            category: fileTx.category,
            categoryIcon: existing.categoryIcon,
            date: fileTx.date,
            isDone: fileTx.isDone,
            isFixed: fileTx.isFixed,
            isTransfer: fileTx.isTransfer,
            transferGroupId: fileTx.transferGroupId.isEmpty ? existing.transferGroupId : fileTx.transferGroupId,
            notes: fileTx.notes,
            recurringFrequency: existing.recurringFrequency,
            templateId: existing.templateId,
            accountId: fileTx.accountId,
            accountName: fileTx.accountName,
            createdAt: fileTx.createdAt
        )
    }

    private static func rulesEqual(_ a: ImportRecurringRuleSnapshot, _ b: ImportRecurringRuleSnapshot) -> Bool {
        a.name == b.name
            && a.type == b.type
            && a.category == b.category
            && a.categoryIcon == b.categoryIcon
            && a.notes == b.notes
            && a.amount == b.amount
            && a.isFixed == b.isFixed
            && a.accountId == b.accountId
            && a.frequency == b.frequency
            && abs(a.startDate.timeIntervalSince(b.startDate)) < 1.0
            && optionalDateEqual(a.endDate, b.endDate)
            && a.exceptionsJSON == b.exceptionsJSON
            && optionalDateEqual(a.materializedThrough, b.materializedThrough)
    }

    private static func budgetsEqual(_ a: ImportBudgetSnapshot, _ b: ImportBudgetSnapshot, format: ImportFormat) -> Bool {
        let base = a.category == b.category
            && a.monthlyLimit == b.monthlyLimit
            && a.month == b.month
            && a.year == b.year
            && a.accountId == b.accountId
        if format == .backupV2 {
            return base && a.categoryIcon == b.categoryIcon
        }
        return base
    }

    private static func mergedBudget(_ fileBudget: ImportBudgetSnapshot, existing: ImportBudgetSnapshot, format: ImportFormat) -> ImportBudgetSnapshot {
        guard format == .legacyV1 else { return fileBudget }
        return ImportBudgetSnapshot(
            id: fileBudget.id,
            category: fileBudget.category,
            categoryIcon: existing.categoryIcon,
            monthlyLimit: fileBudget.monthlyLimit,
            month: fileBudget.month,
            year: fileBudget.year,
            accountId: fileBudget.accountId,
            accountName: fileBudget.accountName,
            createdAt: existing.createdAt
        )
    }

    private static func goalsEqual(_ a: ImportGoalSnapshot, _ b: ImportGoalSnapshot, format: ImportFormat) -> Bool {
        let base = a.name == b.name
            && a.targetAmount == b.targetAmount
            && a.currentAmount == b.currentAmount
            && optionalDateEqual(a.deadline, b.deadline)
            && a.isCompleted == b.isCompleted
        if format == .backupV2 {
            return base && a.emoji == b.emoji
        }
        return base
    }

    private static func mergedGoal(_ fileGoal: ImportGoalSnapshot, existing: ImportGoalSnapshot, format: ImportFormat) -> ImportGoalSnapshot {
        guard format == .legacyV1 else { return fileGoal }
        return ImportGoalSnapshot(
            id: fileGoal.id,
            name: fileGoal.name,
            emoji: existing.emoji,
            targetAmount: fileGoal.targetAmount,
            currentAmount: fileGoal.currentAmount,
            deadline: fileGoal.deadline,
            isCompleted: fileGoal.isCompleted,
            createdAt: existing.createdAt
        )
    }

    private static func optionalDateEqual(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (d1?, d2?): return abs(d1.timeIntervalSince(d2)) < 1.0
        default: return false
        }
    }
}
