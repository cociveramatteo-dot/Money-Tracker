import Foundation
import OSLog
import SwiftData

// MARK: - Localization Helpers (7 lingue: conto «Importato» e categoria «Altro»)

nonisolated enum ImportLocalization {
    static let fallbackAccountKey = "Importato"
    static let defaultCategoryKey = "Altro"

    static func fallbackAccountName(bundle: Bundle = .main) -> String {
        let localized = NSLocalizedString(
            fallbackAccountKey,
            tableName: nil,
            bundle: bundle,
            value: fallbackAccountKey,
            comment: "Default account name created when importing transactions into an empty app"
        )
        let trimmed = localized.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallbackAccountKey : trimmed
    }

    static func defaultCategoryDisplayName(bundle: Bundle = .main) -> String {
        let localized = NSLocalizedString(
            defaultCategoryKey,
            tableName: nil,
            bundle: bundle,
            value: defaultCategoryKey,
            comment: "Default fallback category name"
        )
        let trimmed = localized.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultCategoryKey : trimmed
    }

    static func defaultOptions(mode: ImportMode = .add, bundle: Bundle = .main) -> ImportOptions {
        ImportOptions(mode: mode, fallbackAccountName: fallbackAccountName(bundle: bundle))
    }
}

// MARK: - Public Result & Preview Types

nonisolated struct ImportApplyResult: Equatable, Sendable {
    let mode: ImportMode
    let counts: ImportAppliedCounts
    let backupFileName: String?
    let journal: ImportJournal?
    /// Numero di `save()` eseguiti su SwiftData (I9: 1 se ci sono modifiche, 0 se no-op).
    let saveCount: Int
}

nonisolated struct ImportUndoPreview: Equatable, Sendable {
    let journal: ImportJournal
    /// Caso 25: numero di movimenti importati che l'utente ha modificato dopo l'importazione.
    let modifiedImportedTransactionsCount: Int
    /// S-88: spese divise che l'Annulla di un «Aggiungi» rimuove (importate o fatte dopo su movimenti importati).
    var removedSplitsCount: Int = 0
    /// S-88c: incassi delle spese divise che lo stesso Annulla rimuove (anche quelli registrati dopo l'import).
    var removedSplitPaymentsCount: Int = 0
}

nonisolated struct ImportUndoResult: Equatable, Sendable {
    let undoneMode: ImportMode
    let counts: ImportAppliedCounts
    let saveCount: Int
    /// Copia di sicurezza automatica creata prima di annullare un «Sostituisci» (nil per «Aggiungi»).
    let backupFileName: String?

    init(
        undoneMode: ImportMode,
        counts: ImportAppliedCounts,
        saveCount: Int,
        backupFileName: String? = nil
    ) {
        self.undoneMode = undoneMode
        self.counts = counts
        self.saveCount = saveCount
        self.backupFileName = backupFileName
    }
}

// MARK: - Sync Coordination Protocol & Live Adapter (I10, casi 21–24)

@MainActor
protocol ImportSyncCoordinating: AnyObject {
    func checkEligibility() throws
    var isSyncInProgress: Bool { get }
    func pauseSync() throws
    func resumeSync()
    var dirtyTransactionIds: Set<UUID> { get }
    func prepareDirtyTransactionsBeforeApply(_ dirtyTransactionIds: Set<UUID>)
    func rollbackDirtyTransactions(_ dirtyTransactionIds: Set<UUID>)
    func recordPostApplySyncState(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    )
    func notifyLocalImportApplied(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    )
}

extension ImportSyncCoordinating {
    var dirtyTransactionIds: Set<UUID> { [] }
    func prepareDirtyTransactionsBeforeApply(_ dirtyTransactionIds: Set<UUID>) {}
    func rollbackDirtyTransactions(_ dirtyTransactionIds: Set<UUID>) {}

    func recordPostApplySyncState(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    ) {}
}

/// Adatta il `SyncService` esistente senza modificarne la logica interna (§10).
/// Usa il lucchetto esistente (`isMigrating`) e il coordinatore di lifecycle in
/// `MoneyTrackerApp` per mettere in pausa anche la sync in chiaro (foreground,
/// background, ritorno rete) e il ricalcolo ricorrenze durante l'applicazione atomica,
/// aggiornando `dirtyTransactionIds` prima del commit e `accountDeletions` per la sync.
@MainActor
final class LiveImportSyncCoordinator: ImportSyncCoordinating {
    private let syncService: SyncService
    private let lifecycleCoordinator: AppSyncLifecycleCoordinator
    private weak var mainContext: ModelContext?
    private weak var pausedLastContext: ModelContext?
    private var holdsPauseLock = false
    private var wasOfflineAtPause = false
    private var didReplaySyncOnLastResume = false

    init(
        syncService: SyncService = .shared,
        mainContext: ModelContext? = nil,
        lifecycleCoordinator: AppSyncLifecycleCoordinator = .shared
    ) {
        self.syncService = syncService
        self.mainContext = mainContext
        self.lifecycleCoordinator = lifecycleCoordinator
    }

    var isSyncInProgress: Bool {
        syncService.status == .syncing
            || syncService.e2eTask != nil
            || lifecycleCoordinator.isLifecycleSyncInProgress
    }

    func checkEligibility() throws {
        // Caso 22: Modalità demo vietata.
        if syncService.defaults.bool(forKey: SyncService.demoModeKey) {
            throw ImportApplyError.demoModeNotAllowed
        }
        if syncService.isUsingVolatileStore {
            throw ImportApplyError.volatileStoreNotAllowed
        }
        if syncService.closingAccount {
            throw ImportApplyError.accountClosing
        }
        // Caso 21: Protezione avanzata bloccata o in attivazione/disattivazione.
        if syncService.isMigrating && !holdsPauseLock {
            throw ImportApplyError.advancedProtectionTransitionInProgress
        }
        if syncService.e2eMigrationToResume != nil {
            throw ImportApplyError.advancedProtectionTransitionInProgress
        }
        if let userId = syncService.userId,
           E2EMigrator.marker(in: syncService.defaults, userId: userId) != nil {
            throw ImportApplyError.advancedProtectionTransitionInProgress
        }
        if syncService.e2eLockReason != nil {
            throw ImportApplyError.advancedProtectionLocked
        }
        if let protection = syncService.currentE2EProtection {
            switch protection {
            case .locked:
                throw ImportApplyError.advancedProtectionLocked
            case .pending:
                throw ImportApplyError.advancedProtectionTransitionInProgress
            case .off, .active:
                break
            }
        }
    }

    func pauseSync() throws {
        try checkEligibility()
        syncService.debounceTask?.cancel()
        syncService.debounceTask = nil
        syncService.retryTask?.cancel()
        syncService.retryTask = nil
        pausedLastContext = syncService.lastContext
        wasOfflineAtPause = (syncService.status == .offline)
        // Svuota lastContext durante la pausa così il ritorno rete (NWPathMonitor in
        // SyncService) non avvia pushResilient in chiaro finché l'import è in corso.
        syncService.lastContext = nil
        syncService.isMigrating = true
        holdsPauseLock = true
        didReplaySyncOnLastResume = false
    }

    var dirtyTransactionIds: Set<UUID> { syncService.dirtyTransactionIds }

    func prepareDirtyTransactionsBeforeApply(_ dirtyTransactionIds: Set<UUID>) {
        guard !dirtyTransactionIds.isEmpty else { return }
        guard !syncService.isUsingVolatileStore,
              !syncService.defaults.bool(forKey: SyncService.demoModeKey) else {
            return
        }
        var current = syncService.dirtyTransactionIds
        current.formUnion(dirtyTransactionIds)
        syncService.dirtyTransactionIds = current
    }

    func rollbackDirtyTransactions(_ dirtyTransactionIds: Set<UUID>) {
        guard !dirtyTransactionIds.isEmpty else { return }
        syncService.dirtyTransactionIds.subtract(dirtyTransactionIds)
    }

    func recordPostApplySyncState(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    ) {
        guard hasChanges else { return }
        guard !syncService.isUsingVolatileStore,
              !syncService.defaults.bool(forKey: SyncService.demoModeKey) else {
            return
        }

        if !dirtyTransactionIds.isEmpty {
            var current = syncService.dirtyTransactionIds
            current.formUnion(dirtyTransactionIds)
            syncService.dirtyTransactionIds = current
        }

        if let userId = syncService.userId,
           syncService.lastSyncedUser == userId,
           (!deletedAccountIds.isEmpty || !createdAccountIds.isEmpty) {
            let key = "syncService.accountDeletions." + userId.uuidString
            let existing = Set((syncService.defaults.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:)))
            let updated = existing.union(deletedAccountIds).subtracting(createdAccountIds)
            syncService.defaults.set(updated.map(\.uuidString), forKey: key)
        }

        syncService.hasPendingChanges = true
    }

    func resumeSync() {
        guard holdsPauseLock else { return }
        holdsPauseLock = false
        let restoredContext = syncService.lastContext ?? pausedLastContext ?? mainContext
        syncService.lastContext = restoredContext
        pausedLastContext = nil
        let networkReturnedWhilePaused = wasOfflineAtPause
            && syncService.status != .offline
            && syncService.hasPendingChanges
        wasOfflineAtPause = false
        syncService.isMigrating = false
        if networkReturnedWhilePaused {
            lifecycleCoordinator.markNetworkReturnDeferred()
        }
        didReplaySyncOnLastResume = lifecycleCoordinator.replayDeferredIfNeeded(
            syncService: syncService,
            fallbackContext: restoredContext
        )
    }

    func notifyLocalImportApplied(
        dirtyTransactionIds: Set<UUID>,
        deletedAccountIds: Set<UUID>,
        createdAccountIds: Set<UUID>,
        hasChanges: Bool
    ) {
        let replayedSync = didReplaySyncOnLastResume
        didReplaySyncOnLastResume = false

        guard hasChanges else { return }
        guard !syncService.isUsingVolatileStore,
              !syncService.defaults.bool(forKey: SyncService.demoModeKey) else {
            return
        }

        recordPostApplySyncState(
            dirtyTransactionIds: dirtyTransactionIds,
            deletedAccountIds: deletedAccountIds,
            createdAccountIds: createdAccountIds,
            hasChanges: hasChanges
        )

        guard !replayedSync else { return }
        let targetContext = mainContext ?? syncService.lastContext
        if let targetContext {
            if syncService.status == .offline {
                syncService.lastContext = targetContext
            } else {
                syncService.schedulePush(context: targetContext)
            }
        }
    }
}

// MARK: - Internal Store Execution Outcome

fileprivate nonisolated struct StoreMutationOutcome: Sendable {
    let counts: ImportAppliedCounts
    let saveCount: Int

    let createdAccountIds: [UUID]
    let createdCategoryIds: [UUID]
    let createdTransactionIds: [UUID]
    let createdRecurringRuleIds: [UUID]
    let createdBudgetIds: [UUID]
    let createdGoalIds: [UUID]

    let previousAccounts: [ImportJournal.AccountRecord]
    let previousCategories: [ImportJournal.CategoryRecord]
    let previousTransactions: [ImportJournal.TransactionRecord]
    let previousRecurringRules: [ImportJournal.RecurringRuleRecord]
    let previousBudgets: [ImportJournal.BudgetRecord]
    let previousGoals: [ImportJournal.GoalRecord]

    let importedTransactions: [ImportJournal.TransactionRecord]
    let dirtyTransactionIds: Set<UUID>
    let deletedAccountIds: Set<UUID>

    // S-88: spese divise per il diario dell'Annulla.
    var createdSplitIds: [UUID] = []
    var createdSplitPaymentIds: [UUID] = []
    var previousSplits: [ImportJournal.SplitRecord] = []
}

// MARK: - Dedicated @ModelActor for Atomic Persistence (I9, I12)

@ModelActor
actor ImportStoreActor {
    private static let defaultCategoryNormalizedNames: Set<String> = Set(
        Category.defaults.map { ImportTextNormalizer.normalizeKey($0.name) }
    )

    func makeAppSnapshot(userEmail: String?, currencyCode: String) throws -> ImportAppSnapshot {
        let accounts = try modelContext.fetch(FetchDescriptor<Account>())
        let categories = try modelContext.fetch(FetchDescriptor<Category>())
        let transactions = try modelContext.fetch(FetchDescriptor<Transaction>())
        let rules = try modelContext.fetch(FetchDescriptor<RecurringRule>())
        let budgets = try modelContext.fetch(FetchDescriptor<Budget>())
        let goals = try modelContext.fetch(FetchDescriptor<Goal>())
        // S-88: le spese divise entrano nel backup automatico; un contenitore senza split (test, archivio vecchio) non le ha.
        let hasSplits = Self.supportsSplitModels(modelContext)
        let splits = hasSplits ? try modelContext.fetch(FetchDescriptor<Split>()) : []
        let splitPayments = hasSplits ? try modelContext.fetch(FetchDescriptor<SplitPayment>()) : []

        let orderedAccounts = accounts.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }

        return ImportAppSnapshot(
            accounts: orderedAccounts.enumerated().map { index, acc in
                Self.accountSnapshot(acc, sortOrder: index)
            },
            categories: categories.map(Self.categorySnapshot),
            transactions: transactions.map(Self.transactionSnapshot),
            recurringRules: rules.map(Self.ruleSnapshot),
            budgets: budgets.map(Self.budgetSnapshot),
            goals: goals.map(Self.goalSnapshot),
            splits: splits.map(Self.splitSnapshot),
            splitPayments: splitPayments.map(Self.splitPaymentSnapshot),
            userEmail: userEmail,
            currencyCode: currencyCode,
            supportsSplits: hasSplits
        )
    }

    /// S-88: spese divise che l'Annulla di un «Aggiungi» toglierebbe (create dall'import o poste su movimenti importati).
    /// S-88c: anche gli incassi tolti (importati o registrati dopo e tolti dalla cascata I-S1).
    func countSplitsRemovedByUndo(_ journal: ImportJournal) throws -> (splits: Int, payments: Int) {
        guard Self.supportsSplitModels(modelContext) else { return (0, 0) }
        let createdSplitIds = Set(journal.createdSplitIds ?? [])
        let createdPaymentIds = Set(journal.createdSplitPaymentIds ?? [])
        let createdTxIds = Set(journal.createdTransactionIds)
        guard !createdSplitIds.isEmpty || !createdPaymentIds.isEmpty || !createdTxIds.isEmpty else { return (0, 0) }
        let splits = try modelContext.fetch(FetchDescriptor<Split>()).map(Self.splitSnapshot)
        let payments = try modelContext.fetch(FetchDescriptor<SplitPayment>()).map(Self.splitPaymentSnapshot)
        let removedSplits = splits.filter {
            createdSplitIds.contains($0.id) || createdTxIds.contains($0.expenseTransactionId)
        }.count
        let cascade = ImportPlanner.cascadeDeletions(
            splits: splits,
            payments: payments,
            deletedTransactionIds: createdTxIds,
            deletedSplitIds: createdSplitIds
        )
        let removedPayments = payments.filter {
            createdPaymentIds.contains($0.id) || cascade.paymentIds.contains($0.id)
        }.count
        return (removedSplits, removedPayments)
    }

    func countModifiedTransactions(comparedTo records: [ImportJournal.TransactionRecord]) throws -> Int {
        guard !records.isEmpty else { return 0 }
        let currentTransactions = try modelContext.fetch(FetchDescriptor<Transaction>())
        let currentById = Dictionary(
            currentTransactions.map { ($0.id, Self.transactionSnapshot($0)) },
            uniquingKeysWith: { first, _ in first }
        )
        var modified = 0
        for record in records {
            guard let current = currentById[record.id] else { continue }
            if !record.matchesCurrent(current) {
                modified += 1
            }
        }
        return modified
    }

    /// Applica `plan` in un singolo `modelContext.save()` atomico (I9).
    /// Non rimaterializza mai `RecurringRule` (I12) e non elimina mai le categorie predefinite.
    fileprivate func applyPlan(
        _ plan: ImportPlan,
        localizedFallbackAccountName: String,
        beforeSaveHook: (@Sendable () throws -> Void)? = nil
    ) throws -> StoreMutationOutcome {
        modelContext.autosaveEnabled = false

        do {
            let existingAccounts = try modelContext.fetch(FetchDescriptor<Account>())
            let existingCategories = try modelContext.fetch(FetchDescriptor<Category>())
            let existingRules = try modelContext.fetch(FetchDescriptor<RecurringRule>())
            let existingTransactions = try modelContext.fetch(FetchDescriptor<Transaction>())
            let existingBudgets = try modelContext.fetch(FetchDescriptor<Budget>())
            let existingGoals = try modelContext.fetch(FetchDescriptor<Goal>())

            var accountsById = Dictionary(existingAccounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var categoriesById = Dictionary(existingCategories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var categoriesByNormName = Dictionary(
                existingCategories.map { (ImportTextNormalizer.normalizeKey($0.name), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            var rulesById = Dictionary(existingRules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var transactionsById = Dictionary(existingTransactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var budgetsById = Dictionary(existingBudgets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var goalsById = Dictionary(existingGoals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            var counts = ImportAppliedCounts.zero
            var createdAccountIds: [UUID] = []
            var createdCategoryIds: [UUID] = []
            var createdTransactionIds: [UUID] = []
            var createdRecurringRuleIds: [UUID] = []
            var createdBudgetIds: [UUID] = []
            var createdGoalIds: [UUID] = []

            var previousAccounts: [ImportJournal.AccountRecord] = []
            var previousCategories: [ImportJournal.CategoryRecord] = []
            var previousTransactions: [ImportJournal.TransactionRecord] = []
            var previousRecurringRules: [ImportJournal.RecurringRuleRecord] = []
            var previousBudgets: [ImportJournal.BudgetRecord] = []
            var previousGoals: [ImportJournal.GoalRecord] = []

            var importedTransactions: [ImportJournal.TransactionRecord] = []
            var dirtyTransactionIds: Set<UUID> = []
            var deletedAccountIds: Set<UUID> = []

            // 0. S-88: prima si cancellano incassi e spese divise (solo UUID, nessuna relazione).
            var splitMutation = SplitMutationResult()
            if Self.supportsSplitModels(modelContext) {
                splitMutation = try applySplitDeletions(plan, counts: &counts)
            }

            // 1. Accounts: create & update
            for rawSnap in plan.accountsToCreate {
                let snap = Self.localizedAccountSnapshot(
                    rawSnap,
                    localizedFallbackAccountName: localizedFallbackAccountName
                )
                if let existing = accountsById[snap.id] {
                    previousAccounts.append(ImportJournal.AccountRecord(Self.accountSnapshot(existing, sortOrder: snap.sortOrder)))
                    Self.updateAccount(existing, from: snap)
                    counts.updated.accounts += 1
                } else {
                    let created = Self.makeAccount(from: snap)
                    modelContext.insert(created)
                    accountsById[created.id] = created
                    createdAccountIds.append(created.id)
                    counts.created.accounts += 1
                }
            }
            for snap in plan.accountsToUpdate {
                if let existing = accountsById[snap.id] {
                    previousAccounts.append(ImportJournal.AccountRecord(Self.accountSnapshot(existing, sortOrder: snap.sortOrder)))
                    Self.updateAccount(existing, from: snap)
                    counts.updated.accounts += 1
                } else {
                    let created = Self.makeAccount(from: snap)
                    modelContext.insert(created)
                    accountsById[created.id] = created
                    createdAccountIds.append(created.id)
                    counts.created.accounts += 1
                }
            }

            // 2. Categories: create & update (default categories keep isDefault = true)
            for snap in plan.categoriesToCreate {
                let norm = ImportTextNormalizer.normalizeKey(snap.name)
                if let existing = categoriesById[snap.id] ?? categoriesByNormName[norm] {
                    previousCategories.append(ImportJournal.CategoryRecord(Self.categorySnapshot(existing)))
                    Self.updateCategory(existing, from: snap)
                    counts.updated.categories += 1
                } else {
                    let created = Self.makeCategory(from: snap)
                    modelContext.insert(created)
                    categoriesById[created.id] = created
                    categoriesByNormName[norm] = created
                    createdCategoryIds.append(created.id)
                    counts.created.categories += 1
                }
            }
            for snap in plan.categoriesToUpdate {
                let norm = ImportTextNormalizer.normalizeKey(snap.name)
                if let existing = categoriesById[snap.id] ?? categoriesByNormName[norm] {
                    previousCategories.append(ImportJournal.CategoryRecord(Self.categorySnapshot(existing)))
                    Self.updateCategory(existing, from: snap)
                    counts.updated.categories += 1
                } else {
                    let created = Self.makeCategory(from: snap)
                    modelContext.insert(created)
                    categoriesById[created.id] = created
                    categoriesByNormName[norm] = created
                    createdCategoryIds.append(created.id)
                    counts.created.categories += 1
                }
            }

            // Assicura che la categoria predefinita "Altro" esista se referenziata (es. su DB completamente vuoto).
            let altroNorm = ImportTextNormalizer.normalizeKey(ImportLocalization.defaultCategoryKey)
            let referencesAltro = plan.transactionsToCreate.contains { ImportTextNormalizer.normalizeKey($0.category) == altroNorm }
                || plan.transactionsToUpdate.contains { ImportTextNormalizer.normalizeKey($0.category) == altroNorm }
                || plan.recurringRulesToCreate.contains { ImportTextNormalizer.normalizeKey($0.category) == altroNorm }
                || plan.recurringRulesToUpdate.contains { ImportTextNormalizer.normalizeKey($0.category) == altroNorm }
            if referencesAltro && categoriesByNormName[altroNorm] == nil {
                let altroId = ImportDeterministicUUID.make(namespace: "import-category", seed: altroNorm)
                let altroCat = Category(name: ImportLocalization.defaultCategoryKey, icon: "tray.fill", isDefault: true, sortOrder: 13)
                altroCat.id = altroId
                modelContext.insert(altroCat)
                categoriesById[altroCat.id] = altroCat
                categoriesByNormName[altroNorm] = altroCat
                createdCategoryIds.append(altroCat.id)
                counts.created.categories += 1
            }

            // 3. RecurringRules: create & update — I12: rispetta materializedThrough senza rimaterializzare
            for snap in plan.recurringRulesToCreate {
                if let existing = rulesById[snap.id] {
                    previousRecurringRules.append(ImportJournal.RecurringRuleRecord(Self.ruleSnapshot(existing)))
                    Self.updateRule(existing, from: snap)
                    counts.updated.recurringRules += 1
                } else {
                    let created = Self.makeRule(from: snap)
                    modelContext.insert(created)
                    rulesById[created.id] = created
                    createdRecurringRuleIds.append(created.id)
                    counts.created.recurringRules += 1
                }
            }
            for snap in plan.recurringRulesToUpdate {
                if let existing = rulesById[snap.id] {
                    previousRecurringRules.append(ImportJournal.RecurringRuleRecord(Self.ruleSnapshot(existing)))
                    Self.updateRule(existing, from: snap)
                    counts.updated.recurringRules += 1
                } else {
                    let created = Self.makeRule(from: snap)
                    modelContext.insert(created)
                    rulesById[created.id] = created
                    createdRecurringRuleIds.append(created.id)
                    counts.created.recurringRules += 1
                }
            }

            // 4. Transactions: create & update (link accounts prima delle eliminazioni per sicurezza cascade).
            // S-71s1: il collegamento al conto si fa in blocco (un'assegnazione per conto) dopo il ciclo,
            // perché il setter `Transaction.account` aggiorna l'inversa a ogni chiamata (costo quadratico).
            var accountLinks = TransactionAccountLinker()
            var importedTransactionObjects: [Transaction] = []
            for snap in plan.transactionsToCreate + plan.transactionsToUpdate {
                let targetAccount = snap.accountId.flatMap { accountsById[$0] }
                if let existing = transactionsById[snap.id] {
                    previousTransactions.append(ImportJournal.TransactionRecord(Self.transactionSnapshot(existing)))
                    Self.updateTransaction(existing, from: snap, account: targetAccount, linker: &accountLinks)
                    importedTransactionObjects.append(existing)
                    dirtyTransactionIds.insert(existing.id)
                    counts.updated.transactions += 1
                } else {
                    let created = Self.makeTransaction(from: snap)
                    modelContext.insert(created)
                    accountLinks.link(created, to: targetAccount)
                    transactionsById[created.id] = created
                    createdTransactionIds.append(created.id)
                    importedTransactionObjects.append(created)
                    dirtyTransactionIds.insert(created.id)
                    counts.created.transactions += 1
                }
            }
            accountLinks.commit()
            // Il diario registra lo stato finale (conto compreso), quindi si legge dopo il collegamento.
            importedTransactions = importedTransactionObjects.map {
                ImportJournal.TransactionRecord(Self.transactionSnapshot($0))
            }

            // 4b. S-88: spese divise create/aggiornate, poi incassi creati (mai aggiornati).
            if Self.supportsSplitModels(modelContext) {
                applySplitWrites(plan, into: &splitMutation, counts: &counts)
            }

            // 5. Budgets: create & update
            for snap in plan.budgetsToCreate {
                let targetAccount = snap.accountId.flatMap { accountsById[$0] }
                if let existing = budgetsById[snap.id] {
                    previousBudgets.append(ImportJournal.BudgetRecord(Self.budgetSnapshot(existing)))
                    Self.updateBudget(existing, from: snap, account: targetAccount)
                    counts.updated.budgets += 1
                } else {
                    let created = Self.makeBudget(from: snap, account: targetAccount)
                    modelContext.insert(created)
                    budgetsById[created.id] = created
                    createdBudgetIds.append(created.id)
                    counts.created.budgets += 1
                }
            }
            for snap in plan.budgetsToUpdate {
                let targetAccount = snap.accountId.flatMap { accountsById[$0] }
                if let existing = budgetsById[snap.id] {
                    previousBudgets.append(ImportJournal.BudgetRecord(Self.budgetSnapshot(existing)))
                    Self.updateBudget(existing, from: snap, account: targetAccount)
                    counts.updated.budgets += 1
                } else {
                    let created = Self.makeBudget(from: snap, account: targetAccount)
                    modelContext.insert(created)
                    budgetsById[created.id] = created
                    createdBudgetIds.append(created.id)
                    counts.created.budgets += 1
                }
            }

            // 6. Goals: create & update
            for snap in plan.goalsToCreate {
                if let existing = goalsById[snap.id] {
                    previousGoals.append(ImportJournal.GoalRecord(Self.goalSnapshot(existing)))
                    Self.updateGoal(existing, from: snap)
                    counts.updated.goals += 1
                } else {
                    let created = Self.makeGoal(from: snap)
                    modelContext.insert(created)
                    goalsById[created.id] = created
                    createdGoalIds.append(created.id)
                    counts.created.goals += 1
                }
            }
            for snap in plan.goalsToUpdate {
                if let existing = goalsById[snap.id] {
                    previousGoals.append(ImportJournal.GoalRecord(Self.goalSnapshot(existing)))
                    Self.updateGoal(existing, from: snap)
                    counts.updated.goals += 1
                } else {
                    let created = Self.makeGoal(from: snap)
                    modelContext.insert(created)
                    goalsById[created.id] = created
                    createdGoalIds.append(created.id)
                    counts.created.goals += 1
                }
            }

            // 7. Deletes in safe leaf-to-parent order
            let deletedTxIdSet = Set(plan.transactionsToDelete)
            let transactionsToDelete = deletedTxIdSet.compactMap { transactionsById.removeValue(forKey: $0) }
            TransactionAccountLinker.unlink(transactionsToDelete)
            for existing in transactionsToDelete {
                modelContext.delete(existing)
                counts.deleted.transactions += 1
            }

            let deletedBudgetIdSet = Set(plan.budgetsToDelete)
            for id in deletedBudgetIdSet {
                if let existing = budgetsById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.budgets += 1
                }
            }

            for id in Set(plan.goalsToDelete) {
                if let existing = goalsById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.goals += 1
                }
            }

            for id in Set(plan.recurringRulesToDelete) {
                if let existing = rulesById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.recurringRules += 1
                }
            }

            // Regola collaudo: MAI eliminare le categorie predefinite, anche se compaiono in categoriesToDelete.
            for id in Set(plan.categoriesToDelete) {
                guard let existing = categoriesById[id] else { continue }
                let normName = ImportTextNormalizer.normalizeKey(existing.name)
                guard !existing.isDefault, !Self.defaultCategoryNormalizedNames.contains(normName) else {
                    continue
                }
                categoriesById.removeValue(forKey: id)
                modelContext.delete(existing)
                counts.deleted.categories += 1
            }

            let targetDeletedAccountIds = Set(plan.accountsToDelete)
            if !targetDeletedAccountIds.isEmpty {
                // Scollega eventuali movimenti o budget sopravvissuti prima di eliminare il conto
                // per impedire al deleteRule: .cascade su Account di eliminarli.
                TransactionAccountLinker.unlink(transactionsById.values.filter {
                    guard let accId = $0.account?.id else { return false }
                    return targetDeletedAccountIds.contains(accId)
                })
                for budget in budgetsById.values {
                    if let accId = budget.account?.id, targetDeletedAccountIds.contains(accId) {
                        budget.account = nil
                    }
                }
                for id in targetDeletedAccountIds {
                    if let existing = accountsById.removeValue(forKey: id) {
                        modelContext.delete(existing)
                        deletedAccountIds.insert(id)
                        counts.deleted.accounts += 1
                    }
                }
            }

            try beforeSaveHook?()

            // I9: Un solo save() per tutto il piano.
            let saveCount: Int
            if modelContext.hasChanges {
                try modelContext.save()
                saveCount = 1
                AccountBalanceCache.shared.invalidateAll()
            } else {
                saveCount = 0
            }

            return StoreMutationOutcome(
                counts: counts,
                saveCount: saveCount,
                createdAccountIds: createdAccountIds,
                createdCategoryIds: createdCategoryIds,
                createdTransactionIds: createdTransactionIds,
                createdRecurringRuleIds: createdRecurringRuleIds,
                createdBudgetIds: createdBudgetIds,
                createdGoalIds: createdGoalIds,
                previousAccounts: previousAccounts,
                previousCategories: previousCategories,
                previousTransactions: previousTransactions,
                previousRecurringRules: previousRecurringRules,
                previousBudgets: previousBudgets,
                previousGoals: previousGoals,
                importedTransactions: importedTransactions,
                dirtyTransactionIds: dirtyTransactionIds,
                deletedAccountIds: deletedAccountIds,
                createdSplitIds: splitMutation.createdSplitIds,
                createdSplitPaymentIds: splitMutation.createdPaymentIds,
                previousSplits: splitMutation.previousSplits
            )
        } catch {
            modelContext.rollback()
            throw ImportApplyError.persistenceFailed
        }
    }

    // MARK: Spese divise (S-88)

    private struct SplitMutationResult {
        var splitsById: [UUID: Split] = [:]
        var paymentsById: [UUID: SplitPayment] = [:]
        var createdSplitIds: [UUID] = []
        var createdPaymentIds: [UUID] = []
        var previousSplits: [ImportJournal.SplitRecord] = []
    }

    private func applySplitDeletions(_ plan: ImportPlan, counts: inout ImportAppliedCounts) throws -> SplitMutationResult {
        var result = SplitMutationResult()
        // Piano senza divisioni né incassi: niente letture (come `planSplitWrites` su Android).
        guard !plan.splitsToCreate.isEmpty || !plan.splitsToUpdate.isEmpty || !plan.splitsToDelete.isEmpty
            || !plan.splitPaymentsToCreate.isEmpty || !plan.splitPaymentsToDelete.isEmpty else {
            return result
        }
        result.splitsById = Dictionary(
            try modelContext.fetch(FetchDescriptor<Split>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        result.paymentsById = Dictionary(
            try modelContext.fetch(FetchDescriptor<SplitPayment>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for id in Set(plan.splitPaymentsToDelete) {
            if let existing = result.paymentsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                counts.deleted.splitPayments += 1
            }
        }
        for id in Set(plan.splitsToDelete) {
            if let existing = result.splitsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                counts.deleted.splits += 1
            }
        }
        return result
    }

    private func applySplitWrites(
        _ plan: ImportPlan,
        into result: inout SplitMutationResult,
        counts: inout ImportAppliedCounts
    ) {
        for snap in plan.splitsToCreate + plan.splitsToUpdate {
            if let existing = result.splitsById[snap.id] {
                result.previousSplits.append(ImportJournal.SplitRecord(Self.splitSnapshot(existing)))
                Self.updateSplit(existing, from: snap)
                counts.updated.splits += 1
            } else {
                let created = Self.makeSplit(from: snap)
                modelContext.insert(created)
                result.splitsById[created.id] = created
                result.createdSplitIds.append(created.id)
                counts.created.splits += 1
            }
        }
        for snap in plan.splitPaymentsToCreate where result.paymentsById[snap.id] == nil {
            let created = Self.makePayment(from: snap)
            modelContext.insert(created)
            result.paymentsById[created.id] = created
            result.createdPaymentIds.append(created.id)
            counts.created.splitPayments += 1
        }
    }

    /// Annulla di «Aggiungi»: via incassi e divisioni create, ripristino di quelle aggiornate, poi cascata I-S1
    /// sui movimenti creati dall'import che l'Annulla cancella.
    private func undoSplits(
        _ journal: ImportJournal,
        deletedTransactionIds: Set<UUID>,
        counts: inout ImportAppliedCounts
    ) throws {
        var splitsById = Dictionary(
            try modelContext.fetch(FetchDescriptor<Split>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var paymentsById = Dictionary(
            try modelContext.fetch(FetchDescriptor<SplitPayment>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var deletedSplitIds: Set<UUID> = []
        for id in Set(journal.createdSplitPaymentIds ?? []) {
            if let existing = paymentsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                counts.deleted.splitPayments += 1
            }
        }
        for id in Set(journal.createdSplitIds ?? []) {
            if let existing = splitsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                deletedSplitIds.insert(id)
                counts.deleted.splits += 1
            }
        }
        for record in journal.previousSplits ?? [] {
            let snap = record.snapshot
            if let existing = splitsById[snap.id] {
                Self.updateSplit(existing, from: snap)
                counts.updated.splits += 1
            } else {
                let recreated = Self.makeSplit(from: snap)
                modelContext.insert(recreated)
                splitsById[recreated.id] = recreated
                counts.created.splits += 1
            }
        }
        let cascade = ImportPlanner.cascadeDeletions(
            splits: splitsById.values.map(Self.splitSnapshot),
            payments: paymentsById.values.map(Self.splitPaymentSnapshot),
            deletedTransactionIds: deletedTransactionIds,
            deletedSplitIds: deletedSplitIds
        )
        for id in cascade.paymentIds {
            if let existing = paymentsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                counts.deleted.splitPayments += 1
            }
        }
        for id in cascade.splitIds {
            if let existing = splitsById.removeValue(forKey: id) {
                modelContext.delete(existing)
                counts.deleted.splits += 1
            }
        }
    }

    /// I8: Annulla di un import in modalità «Aggiungi» in un solo `save()` atomico.
    fileprivate func undoAddJournal(
        _ journal: ImportJournal,
        beforeSaveHook: (@Sendable () throws -> Void)? = nil
    ) throws -> StoreMutationOutcome {
        modelContext.autosaveEnabled = false

        do {
            let existingAccounts = try modelContext.fetch(FetchDescriptor<Account>())
            let existingCategories = try modelContext.fetch(FetchDescriptor<Category>())
            let existingRules = try modelContext.fetch(FetchDescriptor<RecurringRule>())
            let existingTransactions = try modelContext.fetch(FetchDescriptor<Transaction>())
            let existingBudgets = try modelContext.fetch(FetchDescriptor<Budget>())
            let existingGoals = try modelContext.fetch(FetchDescriptor<Goal>())

            var accountsById = Dictionary(existingAccounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var categoriesById = Dictionary(existingCategories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var rulesById = Dictionary(existingRules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var transactionsById = Dictionary(existingTransactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var budgetsById = Dictionary(existingBudgets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var goalsById = Dictionary(existingGoals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            var counts = ImportAppliedCounts.zero
            var restoredAccountIds: [UUID] = []
            var dirtyTransactionIds: Set<UUID> = []
            var deletedAccountIds: Set<UUID> = []

            // 1. Ripristina le versioni precedenti di tutti gli oggetti aggiornati dall'import
            for record in journal.previousAccounts {
                let snap = record.snapshot
                if let existing = accountsById[snap.id] {
                    Self.updateAccount(existing, from: snap)
                    counts.updated.accounts += 1
                } else {
                    let recreated = Self.makeAccount(from: snap)
                    modelContext.insert(recreated)
                    accountsById[recreated.id] = recreated
                    restoredAccountIds.append(recreated.id)
                    counts.created.accounts += 1
                }
            }

            for record in journal.previousCategories {
                let snap = record.snapshot
                if let existing = categoriesById[snap.id] {
                    Self.updateCategory(existing, from: snap)
                    counts.updated.categories += 1
                } else {
                    let recreated = Self.makeCategory(from: snap)
                    modelContext.insert(recreated)
                    categoriesById[recreated.id] = recreated
                    counts.created.categories += 1
                }
            }

            for record in journal.previousRecurringRules {
                let snap = record.snapshot
                if let existing = rulesById[snap.id] {
                    Self.updateRule(existing, from: snap)
                    counts.updated.recurringRules += 1
                } else {
                    let recreated = Self.makeRule(from: snap)
                    modelContext.insert(recreated)
                    rulesById[recreated.id] = recreated
                    counts.created.recurringRules += 1
                }
            }

            var accountLinks = TransactionAccountLinker()
            for record in journal.previousTransactions {
                let snap = record.snapshot
                let targetAccount = snap.accountId.flatMap { accountsById[$0] }
                if let existing = transactionsById[snap.id] {
                    Self.updateTransaction(existing, from: snap, account: targetAccount, linker: &accountLinks)
                    dirtyTransactionIds.insert(existing.id)
                    counts.updated.transactions += 1
                } else {
                    let recreated = Self.makeTransaction(from: snap)
                    modelContext.insert(recreated)
                    accountLinks.link(recreated, to: targetAccount)
                    transactionsById[recreated.id] = recreated
                    dirtyTransactionIds.insert(recreated.id)
                    counts.created.transactions += 1
                }
            }
            accountLinks.commit()

            for record in journal.previousBudgets {
                let snap = record.snapshot
                let targetAccount = snap.accountId.flatMap { accountsById[$0] }
                if let existing = budgetsById[snap.id] {
                    Self.updateBudget(existing, from: snap, account: targetAccount)
                    counts.updated.budgets += 1
                } else {
                    let recreated = Self.makeBudget(from: snap, account: targetAccount)
                    modelContext.insert(recreated)
                    budgetsById[recreated.id] = recreated
                    counts.created.budgets += 1
                }
            }

            for record in journal.previousGoals {
                let snap = record.snapshot
                if let existing = goalsById[snap.id] {
                    Self.updateGoal(existing, from: snap)
                    counts.updated.goals += 1
                } else {
                    let recreated = Self.makeGoal(from: snap)
                    modelContext.insert(recreated)
                    goalsById[recreated.id] = recreated
                    counts.created.goals += 1
                }
            }

            // 2. Elimina tutti gli oggetti creati dall'import in ordine foglia → genitore
            let transactionsToDelete = Set(journal.createdTransactionIds).compactMap { transactionsById.removeValue(forKey: $0) }
            let deletedTransactionIds = Set(transactionsToDelete.map(\.id))
            TransactionAccountLinker.unlink(transactionsToDelete)
            for existing in transactionsToDelete {
                modelContext.delete(existing)
                counts.deleted.transactions += 1
            }

            // S-88: spese divise e incassi (diari vecchi senza questi campi: resta solo la cascata).
            if Self.supportsSplitModels(modelContext) {
                try undoSplits(journal, deletedTransactionIds: deletedTransactionIds, counts: &counts)
            }

            for id in Set(journal.createdBudgetIds) {
                if let existing = budgetsById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.budgets += 1
                }
            }

            for id in Set(journal.createdGoalIds) {
                if let existing = goalsById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.goals += 1
                }
            }

            for id in Set(journal.createdRecurringRuleIds) {
                if let existing = rulesById.removeValue(forKey: id) {
                    modelContext.delete(existing)
                    counts.deleted.recurringRules += 1
                }
            }

            for id in Set(journal.createdCategoryIds) {
                guard let existing = categoriesById[id] else { continue }
                let normName = ImportTextNormalizer.normalizeKey(existing.name)
                guard !existing.isDefault, !Self.defaultCategoryNormalizedNames.contains(normName) else {
                    continue
                }
                categoriesById.removeValue(forKey: id)
                modelContext.delete(existing)
                counts.deleted.categories += 1
            }

            let createdAccIdSet = Set(journal.createdAccountIds)
            if !createdAccIdSet.isEmpty {
                TransactionAccountLinker.unlink(transactionsById.values.filter {
                    guard let accId = $0.account?.id else { return false }
                    return createdAccIdSet.contains(accId)
                })
                for budget in budgetsById.values {
                    if let accId = budget.account?.id, createdAccIdSet.contains(accId) {
                        budget.account = nil
                    }
                }
                for id in createdAccIdSet {
                    if let existing = accountsById.removeValue(forKey: id) {
                        modelContext.delete(existing)
                        deletedAccountIds.insert(id)
                        counts.deleted.accounts += 1
                    }
                }
            }

            try beforeSaveHook?()

            let saveCount: Int
            if modelContext.hasChanges {
                try modelContext.save()
                saveCount = 1
                AccountBalanceCache.shared.invalidateAll()
            } else {
                saveCount = 0
            }

            return StoreMutationOutcome(
                counts: counts,
                saveCount: saveCount,
                createdAccountIds: restoredAccountIds,
                createdCategoryIds: [],
                createdTransactionIds: [],
                createdRecurringRuleIds: [],
                createdBudgetIds: [],
                createdGoalIds: [],
                previousAccounts: [],
                previousCategories: [],
                previousTransactions: [],
                previousRecurringRules: [],
                previousBudgets: [],
                previousGoals: [],
                importedTransactions: [],
                dirtyTransactionIds: dirtyTransactionIds,
                deletedAccountIds: deletedAccountIds
            )
        } catch {
            modelContext.rollback()
            throw ImportApplyError.persistenceFailed
        }
    }

    // MARK: Model ↔ Snapshot Mapping Helpers

    private static func localizedAccountSnapshot(
        _ snap: ImportAccountSnapshot,
        localizedFallbackAccountName: String
    ) -> ImportAccountSnapshot {
        guard snap.id == ImportPlanner.fallbackAccountId,
              snap.name == ImportLocalization.fallbackAccountKey else {
            return snap
        }
        return ImportAccountSnapshot(
            id: snap.id,
            hasExplicitId: snap.hasExplicitId,
            name: localizedFallbackAccountName,
            type: snap.type,
            initialBalance: snap.initialBalance,
            colorHex: snap.colorHex,
            isArchived: snap.isArchived,
            isExcludedFromTotal: snap.isExcludedFromTotal,
            sortOrder: snap.sortOrder,
            createdAt: snap.createdAt
        )
    }

    private static let splitEntityNames = Set(Schema([Split.self, SplitPayment.self]).entities.map(\.name))

    /// Come `ModelContext.supportsSplits` (Sync/), ma utilizzabile fuori dal main actor.
    private static func supportsSplitModels(_ context: ModelContext) -> Bool {
        let names = Set(context.container.schema.entities.map(\.name))
        return splitEntityNames.isSubset(of: names)
    }

    /// Stessi campi di `SplitSnapshotAdapter.snapshot(of:)` (isolato sul main actor), letti dentro l'attore.
    private static func splitSnapshot(_ split: Split) -> SplitSnapshot {
        SplitSnapshot(
            id: split.id,
            expenseTransactionId: split.expenseTransactionId,
            direction: split.direction,
            schemaVersion: split.schemaVersion,
            mode: split.mode,
            includeMe: split.includeMe,
            participantsJSON: split.participantsJSON,
            archivedAt: split.archivedAt,
            ruleId: split.ruleId,
            createdAt: split.createdAt
        )
    }

    private static func splitPaymentSnapshot(_ payment: SplitPayment) -> SplitPaymentSnapshot {
        SplitPaymentSnapshot(
            id: payment.id,
            splitId: payment.splitId,
            participantId: payment.participantId,
            kind: payment.kind,
            amount: payment.amount,
            transactionId: payment.transactionId,
            date: payment.date,
            createdAt: payment.createdAt
        )
    }

    /// Idratazione import con il JSON già codificato dal lettore (`SplitParticipantCodec.encode`) o grezzo.
    private static func makeSplit(from snap: SplitSnapshot) -> Split {
        Split(
            id: snap.id,
            expenseTransactionId: snap.expenseTransactionId,
            direction: snap.direction,
            schemaVersion: snap.schemaVersion,
            mode: snap.mode,
            includeMe: snap.includeMe,
            rawParticipantsJSON: snap.participantsJSON,
            archivedAt: snap.archivedAt,
            ruleId: snap.ruleId,
            createdAt: snap.createdAt
        )
    }

    private static func updateSplit(_ split: Split, from snap: SplitSnapshot) {
        if split.expenseTransactionId != snap.expenseTransactionId { split.expenseTransactionId = snap.expenseTransactionId }
        if split.direction != snap.direction { split.direction = snap.direction }
        if split.schemaVersion != snap.schemaVersion { split.schemaVersion = snap.schemaVersion }
        if split.mode != snap.mode { split.mode = snap.mode }
        if split.includeMe != snap.includeMe { split.includeMe = snap.includeMe }
        if split.participantsJSON != snap.participantsJSON { split.participantsJSON = snap.participantsJSON }
        if split.archivedAt != snap.archivedAt { split.archivedAt = snap.archivedAt }
        if split.ruleId != snap.ruleId { split.ruleId = snap.ruleId }
        if split.createdAt != snap.createdAt { split.createdAt = snap.createdAt }
    }

    private static func makePayment(from snap: SplitPaymentSnapshot) -> SplitPayment {
        SplitPayment(
            id: snap.id,
            splitId: snap.splitId,
            participantId: snap.participantId,
            kind: snap.kind,
            amount: snap.amount,
            transactionId: snap.transactionId,
            date: snap.date,
            createdAt: snap.createdAt
        )
    }

    private static func accountSnapshot(_ acc: Account, sortOrder: Int) -> ImportAccountSnapshot {
        ImportAccountSnapshot(
            id: acc.id,
            hasExplicitId: true,
            name: acc.name,
            type: acc.type,
            initialBalance: acc.initialBalance,
            colorHex: acc.colorHex,
            isArchived: acc.isArchived,
            isExcludedFromTotal: acc.isExcludedFromTotal,
            sortOrder: sortOrder,
            createdAt: acc.createdAt
        )
    }

    private static func categorySnapshot(_ cat: Category) -> ImportCategorySnapshot {
        ImportCategorySnapshot(
            id: cat.id,
            hasExplicitId: true,
            name: cat.name,
            icon: cat.icon,
            isDefault: cat.isDefault,
            sortOrder: cat.sortOrder,
            createdAt: cat.createdAt
        )
    }

    private static func transactionSnapshot(_ tx: Transaction) -> ImportTransactionSnapshot {
        ImportTransactionSnapshot(
            id: tx.id,
            hasExplicitId: true,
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
            accountId: tx.account?.id,
            accountName: tx.account?.name,
            createdAt: tx.createdAt
        )
    }

    private static func ruleSnapshot(_ rule: RecurringRule) -> ImportRecurringRuleSnapshot {
        ImportRecurringRuleSnapshot(
            id: rule.id,
            name: rule.name,
            type: rule.type,
            category: rule.category,
            categoryIcon: rule.categoryIcon,
            notes: rule.notes,
            amount: rule.amount,
            isFixed: rule.isFixed,
            accountId: rule.accountId,
            frequency: rule.frequency,
            startDate: rule.startDate,
            endDate: rule.endDate,
            exceptionsJSON: rule.exceptionsJSON,
            materializedThrough: rule.materializedThrough,
            createdAt: rule.createdAt
        )
    }

    private static func budgetSnapshot(_ budget: Budget) -> ImportBudgetSnapshot {
        ImportBudgetSnapshot(
            id: budget.id,
            category: budget.category,
            categoryIcon: budget.categoryIcon,
            monthlyLimit: budget.monthlyLimit,
            month: budget.month,
            year: budget.year,
            accountId: budget.account?.id,
            accountName: budget.account?.name,
            createdAt: budget.createdAt
        )
    }

    private static func goalSnapshot(_ goal: Goal) -> ImportGoalSnapshot {
        ImportGoalSnapshot(
            id: goal.id,
            name: goal.name,
            emoji: goal.emoji,
            targetAmount: goal.targetAmount,
            currentAmount: goal.currentAmount,
            deadline: goal.deadline,
            isCompleted: goal.isCompleted,
            createdAt: goal.createdAt
        )
    }

    private static func makeAccount(from snap: ImportAccountSnapshot) -> Account {
        let acc = Account(
            name: snap.name,
            type: AccountType(rawValue: snap.type) ?? .conto,
            initialBalance: snap.initialBalance,
            colorHex: snap.colorHex,
            isExcludedFromTotal: snap.isExcludedFromTotal
        )
        acc.id = snap.id
        acc.type = snap.type
        acc.isArchived = snap.isArchived
        acc.createdAt = snap.createdAt
        return acc
    }

    private static func updateAccount(_ acc: Account, from snap: ImportAccountSnapshot) {
        if acc.name != snap.name { acc.name = snap.name }
        if acc.type != snap.type { acc.type = snap.type }
        if acc.initialBalance != snap.initialBalance { acc.initialBalance = snap.initialBalance }
        if acc.colorHex != snap.colorHex { acc.colorHex = snap.colorHex }
        if acc.isArchived != snap.isArchived { acc.isArchived = snap.isArchived }
        if acc.isExcludedFromTotal != snap.isExcludedFromTotal { acc.isExcludedFromTotal = snap.isExcludedFromTotal }
        if acc.createdAt != snap.createdAt { acc.createdAt = snap.createdAt }
    }

    private static func makeCategory(from snap: ImportCategorySnapshot) -> Category {
        let isDefault = snap.isDefault
            || defaultCategoryNormalizedNames.contains(ImportTextNormalizer.normalizeKey(snap.name))
        let cat = Category(
            name: snap.name,
            icon: snap.icon,
            isDefault: isDefault,
            sortOrder: snap.sortOrder
        )
        cat.id = snap.id
        cat.createdAt = snap.createdAt
        return cat
    }

    private static func updateCategory(_ cat: Category, from snap: ImportCategorySnapshot) {
        if cat.name != snap.name { cat.name = snap.name }
        if cat.icon != snap.icon { cat.icon = snap.icon }
        if cat.sortOrder != snap.sortOrder { cat.sortOrder = snap.sortOrder }
        // Non revocare mai isDefault su una categoria predefinita.
        if snap.isDefault || defaultCategoryNormalizedNames.contains(ImportTextNormalizer.normalizeKey(cat.name)) {
            if !cat.isDefault { cat.isDefault = true }
        }
    }

    private static func makeRule(from snap: ImportRecurringRuleSnapshot) -> RecurringRule {
        let rule = RecurringRule(
            id: snap.id,
            name: snap.name,
            amount: snap.amount,
            type: snap.type,
            category: snap.category,
            categoryIcon: snap.categoryIcon,
            notes: snap.notes,
            isFixed: snap.isFixed,
            accountId: snap.accountId,
            frequency: snap.frequency,
            startDate: snap.startDate,
            endDate: snap.endDate,
            exceptionsJSON: snap.exceptionsJSON,
            materializedThrough: snap.materializedThrough,
            createdAt: snap.createdAt
        )
        // Conserva i timestamp esatti del file (RecurringRule.init normalizza a mezzogiorno locale)
        // e rispetta materializedThrough senza rimaterializzare (I12).
        rule.startDate = snap.startDate
        rule.endDate = snap.endDate
        rule.materializedThrough = snap.materializedThrough
        rule.createdAt = snap.createdAt
        return rule
    }

    private static func updateRule(_ rule: RecurringRule, from snap: ImportRecurringRuleSnapshot) {
        if rule.name != snap.name { rule.name = snap.name }
        if rule.type != snap.type { rule.type = snap.type }
        if rule.category != snap.category { rule.category = snap.category }
        if rule.categoryIcon != snap.categoryIcon { rule.categoryIcon = snap.categoryIcon }
        if rule.notes != snap.notes { rule.notes = snap.notes }
        if rule.amount != snap.amount { rule.amount = snap.amount }
        if rule.isFixed != snap.isFixed { rule.isFixed = snap.isFixed }
        if rule.accountId != snap.accountId { rule.accountId = snap.accountId }
        if rule.frequency != snap.frequency { rule.frequency = snap.frequency }
        if rule.startDate != snap.startDate { rule.startDate = snap.startDate }
        if rule.endDate != snap.endDate { rule.endDate = snap.endDate }
        if rule.exceptionsJSON != snap.exceptionsJSON { rule.exceptionsJSON = snap.exceptionsJSON }
        if rule.materializedThrough != snap.materializedThrough { rule.materializedThrough = snap.materializedThrough }
        if rule.createdAt != snap.createdAt { rule.createdAt = snap.createdAt }
    }

    /// Crea il movimento senza conto: il collegamento lo fa `TransactionAccountLinker` in blocco (S-71s1).
    private static func makeTransaction(from snap: ImportTransactionSnapshot) -> Transaction {
        let tx = Transaction(
            name: snap.name,
            amount: snap.amount,
            type: TransactionType(rawValue: snap.type) ?? .uscita,
            category: snap.category,
            categoryIcon: snap.categoryIcon,
            date: snap.date,
            isDone: snap.isDone,
            isFixed: snap.isFixed,
            isTransfer: snap.isTransfer,
            transferGroupId: snap.transferGroupId,
            notes: snap.notes,
            recurringFrequency: snap.recurringFrequency,
            templateId: snap.templateId,
            account: nil
        )
        tx.id = snap.id
        tx.type = snap.type
        tx.createdAt = snap.createdAt
        return tx
    }

    private static func updateTransaction(
        _ tx: Transaction,
        from snap: ImportTransactionSnapshot,
        account: Account?,
        linker: inout TransactionAccountLinker
    ) {
        if tx.name != snap.name { tx.name = snap.name }
        if tx.amount != snap.amount { tx.amount = snap.amount }
        if tx.type != snap.type { tx.type = snap.type }
        if tx.category != snap.category { tx.category = snap.category }
        if tx.categoryIcon != snap.categoryIcon { tx.categoryIcon = snap.categoryIcon }
        if tx.date != snap.date { tx.date = snap.date }
        if tx.isDone != snap.isDone { tx.isDone = snap.isDone }
        if tx.isFixed != snap.isFixed { tx.isFixed = snap.isFixed }
        if tx.isTransfer != snap.isTransfer { tx.isTransfer = snap.isTransfer }
        if tx.transferGroupId != snap.transferGroupId { tx.transferGroupId = snap.transferGroupId }
        if tx.notes != snap.notes { tx.notes = snap.notes }
        if tx.recurringFrequency != snap.recurringFrequency { tx.recurringFrequency = snap.recurringFrequency }
        if tx.templateId != snap.templateId { tx.templateId = snap.templateId }
        if tx.account?.id != account?.id { linker.link(tx, to: account) }
        if tx.createdAt != snap.createdAt { tx.createdAt = snap.createdAt }
    }

    private static func makeBudget(from snap: ImportBudgetSnapshot, account: Account?) -> Budget {
        let budget = Budget(
            category: snap.category,
            categoryIcon: snap.categoryIcon,
            monthlyLimit: snap.monthlyLimit,
            month: snap.month,
            year: snap.year,
            account: account
        )
        budget.id = snap.id
        budget.createdAt = snap.createdAt
        return budget
    }

    private static func updateBudget(_ budget: Budget, from snap: ImportBudgetSnapshot, account: Account?) {
        if budget.category != snap.category { budget.category = snap.category }
        if budget.categoryIcon != snap.categoryIcon { budget.categoryIcon = snap.categoryIcon }
        if budget.monthlyLimit != snap.monthlyLimit { budget.monthlyLimit = snap.monthlyLimit }
        if budget.month != snap.month { budget.month = snap.month }
        if budget.year != snap.year { budget.year = snap.year }
        if budget.account?.id != account?.id { budget.account = account }
        if budget.createdAt != snap.createdAt { budget.createdAt = snap.createdAt }
    }

    private static func makeGoal(from snap: ImportGoalSnapshot) -> Goal {
        let goal = Goal(
            name: snap.name,
            targetAmount: snap.targetAmount,
            currentAmount: snap.currentAmount,
            emoji: snap.emoji,
            deadline: snap.deadline
        )
        goal.id = snap.id
        goal.isCompleted = snap.isCompleted
        goal.createdAt = snap.createdAt
        return goal
    }

    private static func updateGoal(_ goal: Goal, from snap: ImportGoalSnapshot) {
        if goal.name != snap.name { goal.name = snap.name }
        if goal.emoji != snap.emoji { goal.emoji = snap.emoji }
        if goal.targetAmount != snap.targetAmount { goal.targetAmount = snap.targetAmount }
        if goal.currentAmount != snap.currentAmount { goal.currentAmount = snap.currentAmount }
        if goal.deadline != snap.deadline { goal.deadline = snap.deadline }
        if goal.isCompleted != snap.isCompleted { goal.isCompleted = snap.isCompleted }
        if goal.createdAt != snap.createdAt { goal.createdAt = snap.createdAt }
    }
}

// MARK: - ImportApplier Orchestrator (I6–I10, I12, §5 «Applica», casi 21–28)

@MainActor
final class ImportApplier {
    private let storeActor: ImportStoreActor
    private let storage: ImportBackupStorage
    private let syncCoordinator: any ImportSyncCoordinating
    private let localizationBundle: Bundle
    private let syncWaitTimeout: TimeInterval
    private let syncPollInterval: Duration
    private let beforeSaveHook: (@Sendable () throws -> Void)?
    /// Solo per i test: simula un errore nella scrittura del diario dopo il salvataggio.
    private let journalWriteHook: (@Sendable () throws -> Void)?
    private var isOperating = false
    /// Cintura sola lettura (prova scaduta). Iniettabile nei test senza toccare lo stato globale.
    private let canWrite: @MainActor () -> Bool

    init(
        modelContainer: ModelContainer,
        storage: ImportBackupStorage = ImportBackupStorage(),
        syncCoordinator: (any ImportSyncCoordinating)? = nil,
        localizationBundle: Bundle = .main,
        syncWaitTimeout: TimeInterval = 30.0,
        syncPollInterval: Duration = .milliseconds(50),
        beforeSaveHook: (@Sendable () throws -> Void)? = nil,
        journalWriteHook: (@Sendable () throws -> Void)? = nil,
        canWrite: @escaping @MainActor () -> Bool = { FullAccessGate.allowWrite() }
    ) {
        self.canWrite = canWrite
        self.storeActor = ImportStoreActor(modelContainer: modelContainer)
        self.storage = storage
        self.syncCoordinator = syncCoordinator ?? LiveImportSyncCoordinator(
            syncService: .shared,
            mainContext: modelContainer.mainContext
        )
        self.localizationBundle = localizationBundle
        self.syncWaitTimeout = syncWaitTimeout
        self.syncPollInterval = syncPollInterval
        self.beforeSaveHook = beforeSaveHook
        self.journalWriteHook = journalWriteHook
    }

    // MARK: Snapshot & Eligibility

    func snapshotApp(userEmail: String?, currencyCode: String) async throws -> ImportAppSnapshot {
        try await storeActor.makeAppSnapshot(userEmail: userEmail, currencyCode: currencyCode)
    }

    func checkEligibility() throws {
        try syncCoordinator.checkEligibility()
    }

    /// Solo per i test: legge e decodifica il diario completo sul main thread.
    /// Nell'app usare `activeJournalHeader(now:)` o `inspectUndo(now:)`, che lavorano fuori dal main thread (S-71s4b).
    @available(*, deprecated, message: "Solo per i test: nell'app usare activeJournalHeader(now:) o inspectUndo(now:)")
    func activeJournal(now: Date = Date()) -> ImportJournal? {
        storage.loadActiveJournal(now: now)
    }

    /// S-71s4: data e modalità dell'ultimo import (riga «Annulla ultima importazione»), letti fuori dal main thread
    /// da un'intestazione leggera invece che dal diario completo.
    func activeJournalHeader(now: Date = Date()) async -> ImportJournalHeader? {
        let storage = storage
        return await Task.detached(priority: .userInitiated) {
            storage.loadActiveJournalHeader(now: now)
        }.value
    }

    /// Caso 25: controlla se l'annullamento è disponibile e quanti movimenti importati sono stati modificati.
    func inspectUndo(now: Date = Date()) async throws -> ImportUndoPreview? {
        guard let journal = await loadActiveJournalOffMainActor(now: now) else {
            return nil
        }
        let modifiedCount = try await storeActor.countModifiedTransactions(
            comparedTo: journal.importedTransactions
        )
        let removed = journal.mode == .add ? try await storeActor.countSplitsRemovedByUndo(journal) : (splits: 0, payments: 0)
        return ImportUndoPreview(
            journal: journal,
            modifiedImportedTransactionsCount: modifiedCount,
            removedSplitsCount: removed.splits,
            removedSplitPaymentsCount: removed.payments
        )
    }

    // MARK: Apply (I6–I10, I12, §5, casi 21–24, 27–28)

    func apply(
        plan: ImportPlan,
        userEmail: String?,
        currencyCode: String,
        now: Date = Date()
    ) async throws -> ImportApplyResult {
        guard !isOperating else { throw ImportApplyError.operationAlreadyInProgress }
        isOperating = true
        defer { isOperating = false }

        guard canWrite() else { throw ImportApplyError.readOnlyAccess }
        try syncCoordinator.checkEligibility()

        // Caso 2/3: nessuna modifica da applicare → nessun backup, nessun save, nessun traffico di sync.
        guard plan.hasAnyChanges else {
            Logger.persistence.info("ImportApplier: no-op apply skipped (mode=\(plan.mode.rawValue, privacy: .public), created=0, updated=0, deleted=0)")
            return ImportApplyResult(
                mode: plan.mode,
                counts: .zero,
                backupFileName: nil,
                journal: nil,
                saveCount: 0
            )
        }

        try await waitForSyncToFinishIfNeeded()
        try syncCoordinator.pauseSync()
        defer { syncCoordinator.resumeSync() }

        // I7 & caso 27: backup automatico v2 prima di toccare il database locale (fuori dal main actor).
        let preSnapshot = try await storeActor.makeAppSnapshot(
            userEmail: userEmail,
            currencyCode: currencyCode
        )
        let backupFileName = try await Self.writeAutomaticBackupOffMainActor(
            snapshot: preSnapshot,
            storage: storage,
            now: now
        )

        // Marca i movimenti da creare/aggiornare come dirty PRIMA del commit SwiftData,
        // così sopravvivono anche a un crash tra save() e la chiusura del turno di import.
        let addedDirtyIds = prepareDirtyTransactions(for: plan)

        // S-71s4: il diario precedente si mette da parte finché il salvataggio non è riuscito (crash a metà).
        await Self.onStorageOffMainActor(storage) { $0.parkJournal() }

        // I9 & I12: applicazione atomica in un singolo save().
        let localizedFallbackName = ImportLocalization.fallbackAccountName(bundle: localizationBundle)
        let outcome: StoreMutationOutcome
        do {
            outcome = try await storeActor.applyPlan(
                plan,
                localizedFallbackAccountName: localizedFallbackName,
                beforeSaveHook: beforeSaveHook
            )
        } catch {
            // Caso 28 / rollback: il DB non è cambiato, rimuove la copia inutilizzata e il diario torna com'era.
            syncCoordinator.rollbackDirtyTransactions(addedDirtyIds)
            await Self.removeBackupOffMainActor(storage: storage, named: backupFileName)
            await Self.onStorageOffMainActor(storage) { $0.restoreParkedJournal() }
            Logger.persistence.error("ImportApplier: atomic apply rolled back (mode=\(plan.mode.rawValue, privacy: .public))")
            throw error
        }
        await Self.onStorageOffMainActor(storage) { $0.discardParkedJournal() }

        // Invalida la cache saldi anche sul main actor dopo l'await, coprendo eventuali letture
        // concorrenti avvenute tra il save() in background e il merge sul mainContext.
        AccountBalanceCache.shared.invalidateAll()

        // Caso 28: diario scritto SOLO dopo che il salvataggio atomico è riuscito.
        let journal = ImportJournal(
            version: 1,
            id: UUID(),
            mode: plan.mode,
            appliedAt: now,
            expiresAt: now.addingTimeInterval(ImportStorageConstants.undoRetentionInterval),
            backupFileName: backupFileName,
            counts: outcome.counts,
            createdAccountIds: outcome.createdAccountIds,
            createdCategoryIds: outcome.createdCategoryIds,
            createdTransactionIds: outcome.createdTransactionIds,
            createdRecurringRuleIds: outcome.createdRecurringRuleIds,
            createdBudgetIds: outcome.createdBudgetIds,
            createdGoalIds: outcome.createdGoalIds,
            previousAccounts: outcome.previousAccounts,
            previousCategories: outcome.previousCategories,
            previousTransactions: outcome.previousTransactions,
            previousRecurringRules: outcome.previousRecurringRules,
            previousBudgets: outcome.previousBudgets,
            previousGoals: outcome.previousGoals,
            importedTransactions: outcome.importedTransactions,
            createdSplitIds: outcome.createdSplitIds,
            createdSplitPaymentIds: outcome.createdSplitPaymentIds,
            previousSplits: outcome.previousSplits
        )

        var savedJournal: ImportJournal? = nil
        do {
            try await Self.writeJournalOffMainActor(journal, storage: storage, hook: journalWriteHook)
            savedJournal = journal
        } catch {
            // Il DB è già salvato: non fallire l'import per un errore secondario sul diario,
            // ma segnala solo il codice errore senza dati utente.
            Logger.persistence.error("ImportApplier: journal write failed after commit, undo unavailable")
            // Il diario dell'import precedente non descrive più lo stato attuale: annullarlo ora sarebbe sbagliato
            // (come su Android). Il banner avvisa che questa importazione non si può annullare.
            await clearJournalOffMainActor()
        }

        await Self.pruneBackupsOffMainActor(storage: storage, now: now, keeping: backupFileName)

        // Registra stato sync post-commit prima di rilasciare il lucchetto così un eventuale
        // replay di syncOnForeground vede subito dirtyTransactionIds, accountDeletions e hasPendingChanges.
        let createdAccountIdSet = Set(outcome.createdAccountIds)
        syncCoordinator.recordPostApplySyncState(
            dirtyTransactionIds: outcome.dirtyTransactionIds,
            deletedAccountIds: outcome.deletedAccountIds,
            createdAccountIds: createdAccountIdSet,
            hasChanges: outcome.counts.hasAnyChanges
        )
        syncCoordinator.resumeSync()
        syncCoordinator.notifyLocalImportApplied(
            dirtyTransactionIds: outcome.dirtyTransactionIds,
            deletedAccountIds: outcome.deletedAccountIds,
            createdAccountIds: createdAccountIdSet,
            hasChanges: outcome.counts.hasAnyChanges
        )

        Logger.persistence.info(
            "ImportApplier: apply succeeded (mode=\(plan.mode.rawValue, privacy: .public), created=\(outcome.counts.created.total), updated=\(outcome.counts.updated.total), deleted=\(outcome.counts.deleted.total), saves=\(outcome.saveCount))"
        )

        return ImportApplyResult(
            mode: plan.mode,
            counts: outcome.counts,
            backupFileName: backupFileName,
            journal: savedJournal,
            saveCount: outcome.saveCount
        )
    }

    // MARK: Undo (I8, Q1, casi 25–26)

    func undoLastImport(
        userEmail: String? = nil,
        currencyCode: String = "EUR",
        now: Date = Date()
    ) async throws -> ImportUndoResult {
        guard !isOperating else { throw ImportApplyError.operationAlreadyInProgress }
        isOperating = true
        defer { isOperating = false }

        guard canWrite() else { throw ImportApplyError.readOnlyAccess }
        try syncCoordinator.checkEligibility()

        guard let journal = await loadJournalOffMainActor() else {
            throw ImportApplyError.noUndoAvailable
        }
        if journal.isExpired(at: now) {
            await clearJournalOffMainActor()
            throw ImportApplyError.undoExpired
        }

        try await waitForSyncToFinishIfNeeded()
        try syncCoordinator.pauseSync()
        defer { syncCoordinator.resumeSync() }

        let outcome: StoreMutationOutcome
        var preUndoBackupFileName: String? = nil
        switch journal.mode {
        case .add:
            let addedDirtyIds = prepareDirtyTransactions(Set(journal.previousTransactions.map(\.id)))
            do {
                outcome = try await storeActor.undoAddJournal(
                    journal,
                    beforeSaveHook: beforeSaveHook
                )
            } catch {
                syncCoordinator.rollbackDirtyTransactions(addedDirtyIds)
                throw error
            }

        case .replace:
            // Caso 26 & I8: reimporta il backup automatico in modalità Sostituisci con lo stesso motore.
            // S-71s4b: lettura del file e decodifica fuori dal main thread.
            let backupFile = try await Self.readBackupOffMainActor(
                named: journal.backupFileName,
                storage: storage
            )
            let currentSnapshot = try await storeActor.makeAppSnapshot(
                userEmail: userEmail,
                currencyCode: currencyCode
            )
            let restoreOptions = ImportOptions(
                mode: .replace,
                conflictResolution: .useFile,
                importPossibleDuplicates: true,
                fallbackAccountName: ImportLocalization.fallbackAccountName(bundle: localizationBundle),
                preservesMissingTransactionAccounts: true
            )
            let restorePlan: ImportPlan
            do {
                restorePlan = try await Task.detached(priority: .userInitiated) {
                    try ImportPlanner.plan(
                        file: backupFile,
                        app: currentSnapshot,
                        options: restoreOptions
                    )
                }.value
            } catch {
                Logger.persistence.error("ImportApplier: piano di ripristino non costruibile: \(String(describing: error), privacy: .public)")
                throw ImportApplyError.backupMissing
            }

            // Backup automatico dello stato corrente PRIMA di annullare un Sostituisci,
            // per salvaguardare eventuali movimenti o modifiche creati dopo l'importazione.
            let safetyBackupName = try await Self.writeAutomaticBackupOffMainActor(
                snapshot: currentSnapshot,
                storage: storage,
                now: now
            )
            preUndoBackupFileName = safetyBackupName

            let addedDirtyIds = prepareDirtyTransactions(for: restorePlan)

            do {
                outcome = try await storeActor.applyPlan(
                    restorePlan,
                    localizedFallbackAccountName: ImportLocalization.fallbackAccountName(bundle: localizationBundle),
                    beforeSaveHook: beforeSaveHook
                )
            } catch {
                syncCoordinator.rollbackDirtyTransactions(addedDirtyIds)
                await Self.removeBackupOffMainActor(storage: storage, named: safetyBackupName)
                throw error
            }
        }

        // Invalida la cache saldi anche sul main actor dopo l'await dell'Annulla.
        AccountBalanceCache.shared.invalidateAll()

        await clearJournalOffMainActor()
        if let preUndoBackupFileName {
            await Self.pruneBackupsOffMainActor(storage: storage, now: now, keeping: preUndoBackupFileName)
        }

        let createdAccountIdSet = Set(outcome.createdAccountIds)
        syncCoordinator.recordPostApplySyncState(
            dirtyTransactionIds: outcome.dirtyTransactionIds,
            deletedAccountIds: outcome.deletedAccountIds,
            createdAccountIds: createdAccountIdSet,
            hasChanges: outcome.counts.hasAnyChanges
        )
        syncCoordinator.resumeSync()
        syncCoordinator.notifyLocalImportApplied(
            dirtyTransactionIds: outcome.dirtyTransactionIds,
            deletedAccountIds: outcome.deletedAccountIds,
            createdAccountIds: createdAccountIdSet,
            hasChanges: outcome.counts.hasAnyChanges
        )

        Logger.persistence.info(
            "ImportApplier: undo succeeded (undoneMode=\(journal.mode.rawValue, privacy: .public), created=\(outcome.counts.created.total), updated=\(outcome.counts.updated.total), deleted=\(outcome.counts.deleted.total), saves=\(outcome.saveCount))"
        )

        return ImportUndoResult(
            undoneMode: journal.mode,
            counts: outcome.counts,
            saveCount: outcome.saveCount,
            backupFileName: preUndoBackupFileName
        )
    }

    // MARK: Private Helpers

    private func prepareDirtyTransactions(for plan: ImportPlan) -> Set<UUID> {
        prepareDirtyTransactions(Self.plannedDirtyTransactionIds(for: plan))
    }

    /// Marca gli id come dirty e restituisce solo quelli aggiunti ora (da togliere se il save fallisce).
    private func prepareDirtyTransactions(_ plannedIds: Set<UUID>) -> Set<UUID> {
        let previouslyDirtyIds = syncCoordinator.dirtyTransactionIds
        syncCoordinator.prepareDirtyTransactionsBeforeApply(plannedIds)
        return syncCoordinator.dirtyTransactionIds.subtracting(previouslyDirtyIds)
    }

    private static func plannedDirtyTransactionIds(for plan: ImportPlan) -> Set<UUID> {
        var ids = Set<UUID>()
        ids.reserveCapacity(plan.transactionsToCreate.count + plan.transactionsToUpdate.count)
        for snap in plan.transactionsToCreate { ids.insert(snap.id) }
        for snap in plan.transactionsToUpdate { ids.insert(snap.id) }
        return ids
    }

    // S-71s4: il diario con molti movimenti pesa decine di MB, quindi codifica e decodifica non stanno sul main thread.

    private static func writeJournalOffMainActor(
        _ journal: ImportJournal,
        storage: ImportBackupStorage,
        hook: (@Sendable () throws -> Void)?
    ) async throws {
        try await Task.detached(priority: .userInitiated) {
            try hook?()
            try storage.writeJournal(journal)
        }.value
    }

    /// Elenco e cancellazione dei backup vecchi: lavoro su file, fuori dal main thread.
    private static func pruneBackupsOffMainActor(storage: ImportBackupStorage, now: Date, keeping fileName: String) async {
        await Task.detached(priority: .utility) {
            storage.pruneBackups(now: now, keeping: fileName)
        }.value
    }

    /// Piccole operazioni sui file del diario, fuori dal main thread (prendono `journalLock`).
    private static func onStorageOffMainActor(
        _ storage: ImportBackupStorage,
        _ work: @escaping @Sendable (ImportBackupStorage) -> Void
    ) async {
        await Task.detached(priority: .userInitiated) {
            work(storage)
        }.value
    }

    private static func removeBackupOffMainActor(storage: ImportBackupStorage, named fileName: String) async {
        await Task.detached(priority: .userInitiated) {
            storage.removeBackup(named: fileName)
        }.value
    }

    private func loadJournalOffMainActor() async -> ImportJournal? {
        let storage = storage
        return await Task.detached(priority: .userInitiated) {
            storage.loadJournal()
        }.value
    }

    private func loadActiveJournalOffMainActor(now: Date) async -> ImportJournal? {
        let storage = storage
        return await Task.detached(priority: .userInitiated) {
            storage.loadActiveJournal(now: now)
        }.value
    }

    /// S-71s4b: `clearJournal()` prende `journalLock`, che una lettura in background può tenere a lungo.
    private func clearJournalOffMainActor() async {
        let storage = storage
        await Task.detached(priority: .userInitiated) {
            storage.clearJournal()
        }.value
    }

    /// S-71s4b: legge e decodifica il backup automatico fuori dal main thread.
    /// Qualunque errore di lettura o di formato diventa `backupMissing`, come prima.
    private static func readBackupOffMainActor(
        named fileName: String,
        storage: ImportBackupStorage
    ) async throws -> ImportFile {
        try await Task.detached(priority: .userInitiated) {
            let data = try storage.readBackupData(named: fileName)
            do {
                return try ImportReader.read(data: data, maxBytes: .max, enforceRowLimits: false)
            } catch {
                Logger.persistence.error("ImportApplier: backup automatico non leggibile: \(String(describing: error), privacy: .public)")
                throw ImportApplyError.backupMissing
            }
        }.value
    }

    private static func writeAutomaticBackupOffMainActor(
        snapshot: ImportAppSnapshot,
        storage: ImportBackupStorage,
        now: Date
    ) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let backupData: Data
            do {
                let export = BackupExport(snapshot: snapshot, exportedAt: now)
                backupData = try BackupExport.encodeData(export)
            } catch {
                throw ImportApplyError.backupWriteFailed
            }
            return try storage.writeAutomaticBackup(data: backupData, now: now)
        }.value
    }

    // MARK: Private Sync Wait Helper (Case 24)

    private func waitForSyncToFinishIfNeeded() async throws {
        guard syncCoordinator.isSyncInProgress else { return }
        let deadline = Date().addingTimeInterval(syncWaitTimeout)
        while syncCoordinator.isSyncInProgress {
            if Date() >= deadline {
                Logger.persistence.warning("ImportApplier: timed out waiting for active sync")
                throw ImportApplyError.syncInProgressTimeout
            }
            try await Task.sleep(for: syncPollInterval)
        }
        // Ricontrolla l'idoneità dopo il termine della sync (es. E2E bloccata durante la sync).
        try syncCoordinator.checkEligibility()
    }
}
