import Foundation

// MARK: - Limits & Constants (§5, §9)

nonisolated enum ImportLimits {
    static let maxFileBytes: Int = 50 * 1024 * 1024 // 50 MB
    static let maxTotalRows: Int = 50_000
    /// S-88c: tetto separato per le righe delle spese divise (divisioni + incassi insieme).
    static let maxSplitRows: Int = 50_000
    static let maxAmount: Decimal = 1_000_000_000
    static let maxNameLength: Int = 200
    static let maxNotesLength: Int = 2_000
    static let maxJSONDepth: Int = 64
    static let minYear: Int = 1970
    static let maxYear: Int = 2100
    static let currentFormatVersion: Int = 2
    static let transferRecompositionWindowSeconds: TimeInterval = 5.0
    /// S-71s4: gli importi si salvano a 2 decimali (come `Decimal.parseAmount` e Android in centesimi),
    /// quindi un importo positivo che arrotonda a 0,00 non è valido.
    static let minPositiveAmount = Decimal(sign: .plus, exponent: -3, significand: 5)

    /// Arrotonda ai centesimi (metà lontano da zero, come `parseAmount` e `RoundingMode.HALF_UP` su Android).
    static func roundedToCents(_ value: Decimal) -> Decimal {
        var source = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &source, 2, .plain)
        return rounded
    }

    /// 1970-01-01T00:00:00Z
    static let minDate: Date = Date(timeIntervalSince1970: 0)
    /// 2100-12-31T23:59:59Z
    static let maxDate: Date = Date(timeIntervalSince1970: 4_133_980_799)

    static let validAccountTypes: Set<String> = [
        "Contanti", "Carta", "Conto Bancario", "Risparmio", "Investimento"
    ]
    static let validTransactionTypes: Set<String> = ["Uscita", "Entrata"]
    static let validFrequencies: Set<String> = ["settimanale", "mensile", "annuale"]
}

// MARK: - Format, Errors, Warnings, Invalid Rows

nonisolated enum ImportFormat: String, Equatable, Sendable {
    case backupV2
    case legacyV1
    case csv
}

nonisolated enum ImportReadError: Error, Equatable, Sendable {
    case fileTooLarge(bytes: Int, limit: Int)
    case tooManyRows(rows: Int, limit: Int)
    case emptyFile
    case unreadableEncoding
    case malformedJSON
    case unsupportedFutureVersion(version: Int)
    case unrecognizedFormat
}

nonisolated enum ImportPlanError: Error, Equatable, Sendable {
    /// I2: CSV Bucktrail consente solo la modalità «Aggiungi».
    case replaceNotSupportedForCSV
}

nonisolated enum ImportWarning: Equatable, Hashable, Sendable {
    case legacyFormatIncomplete
    case unknownFutureFeaturesPresent(keys: [String])
    case attachmentsNotIncluded
    case differentAccount(fileEmail: String, currentEmail: String?)
    case differentCurrency(fileCurrency: String, currentCurrency: String)
    case ambiguousAccountName(name: String)
    case orphanTransferLeg(transactionId: UUID, name: String)
    /// S-88: spese divise del file non importate (spesa assente, già divisa nell'app, o collegata a un'altra spesa).
    case splitsSkipped(count: Int)
    /// S-88: incassi del file non importati (divisione o movimento di rimborso assenti).
    case splitPaymentsSkipped(count: Int)
    /// S-88: «Sostituisci» rimuove le spese divise dell'app che non sono nel file.
    case splitsWillBeRemoved(count: Int)
}

nonisolated struct ImportInvalidRow: Equatable, Hashable, Sendable {
    nonisolated enum EntityKind: String, Equatable, Hashable, Sendable {
        case account
        case category
        case transaction
        case recurringRule
        case budget
        case goal
        case split
        case splitPayment
    }

    nonisolated enum Reason: String, Error, Equatable, Hashable, Sendable {
        case invalidId
        case duplicateIdInFile
        case missingName
        case invalidAmount
        case invalidDate
        case invalidType
        case invalidAccountType
        case invalidFrequency
        case invalidMonthOrYear
        case invalidFields
    }

    let entity: EntityKind
    let index: Int
    let reason: Reason
}

// MARK: - Pure Value Snapshots (File & App)

nonisolated struct ImportAccountSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let hasExplicitId: Bool
    let name: String
    let type: String
    var initialBalance: Decimal
    let colorHex: String
    let isArchived: Bool
    let isExcludedFromTotal: Bool
    let sortOrder: Int
    let createdAt: Date

    init(
        id: UUID,
        hasExplicitId: Bool = true,
        name: String,
        type: String,
        initialBalance: Decimal,
        colorHex: String = "000000",
        isArchived: Bool = false,
        isExcludedFromTotal: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date
    ) {
        self.id = id
        self.hasExplicitId = hasExplicitId
        self.name = name
        self.type = type
        self.initialBalance = initialBalance
        self.colorHex = colorHex
        self.isArchived = isArchived
        self.isExcludedFromTotal = isExcludedFromTotal
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

nonisolated struct ImportCategorySnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let hasExplicitId: Bool
    let name: String
    let icon: String
    let isDefault: Bool
    let sortOrder: Int
    let createdAt: Date

    init(
        id: UUID,
        hasExplicitId: Bool = true,
        name: String,
        icon: String,
        isDefault: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date
    ) {
        self.id = id
        self.hasExplicitId = hasExplicitId
        self.name = name
        self.icon = icon
        self.isDefault = isDefault
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

nonisolated struct ImportTransactionSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let hasExplicitId: Bool
    let name: String
    var amount: Decimal
    let type: String
    let category: String
    let categoryIcon: String
    let date: Date
    let isDone: Bool
    let isFixed: Bool
    let isTransfer: Bool
    let transferGroupId: String
    let notes: String
    let recurringFrequency: String
    let templateId: String
    let accountId: UUID?
    let accountName: String?
    let createdAt: Date

    init(
        id: UUID,
        hasExplicitId: Bool = true,
        name: String,
        amount: Decimal,
        type: String,
        category: String = "Altro",
        categoryIcon: String = "circle.dotted",
        date: Date,
        isDone: Bool = true,
        isFixed: Bool = false,
        isTransfer: Bool = false,
        transferGroupId: String = "",
        notes: String = "",
        recurringFrequency: String = "",
        templateId: String = "",
        accountId: UUID? = nil,
        accountName: String? = nil,
        createdAt: Date
    ) {
        self.id = id
        self.hasExplicitId = hasExplicitId
        self.name = name
        self.amount = amount
        self.type = type
        self.category = category
        self.categoryIcon = categoryIcon
        self.date = date
        self.isDone = isDone
        self.isFixed = isFixed
        self.isTransfer = isTransfer
        self.transferGroupId = transferGroupId
        self.notes = notes
        self.recurringFrequency = recurringFrequency
        self.templateId = templateId
        self.accountId = accountId
        self.accountName = accountName
        self.createdAt = createdAt
    }
}

nonisolated struct ImportRecurringRuleSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let type: String
    let category: String
    let categoryIcon: String
    let notes: String
    var amount: Decimal
    let isFixed: Bool
    let accountId: UUID?
    let frequency: String
    let startDate: Date
    let endDate: Date?
    let exceptionsJSON: String
    let materializedThrough: Date?
    let createdAt: Date
}

nonisolated struct ImportBudgetSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let category: String
    let categoryIcon: String
    var monthlyLimit: Decimal
    let month: Int
    let year: Int
    let accountId: UUID?
    let accountName: String?
    let createdAt: Date
}

nonisolated struct ImportGoalSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let emoji: String
    var targetAmount: Decimal
    var currentAmount: Decimal
    let deadline: Date?
    let isCompleted: Bool
    let createdAt: Date
}

// MARK: - Parsed Import File & App Snapshot

nonisolated struct ImportFile: Equatable, Sendable {
    let format: ImportFormat
    let formatVersion: Int?
    let platform: String?
    let exportedAt: Date?
    let userEmail: String?
    let currencyCode: String?
    var accounts: [ImportAccountSnapshot]
    let categories: [ImportCategorySnapshot]
    var transactions: [ImportTransactionSnapshot]
    var recurringRules: [ImportRecurringRuleSnapshot]
    var budgets: [ImportBudgetSnapshot]
    var goals: [ImportGoalSnapshot]
    let invalidRows: [ImportInvalidRow]
    let warnings: [ImportWarning]
    /// S-88: spese divise e incassi del backup v2 (vuoti se il file non ha le chiavi `splits`/`splitPayments`).
    var splits: [SplitSnapshot] = []
    var splitPayments: [SplitPaymentSnapshot] = []
}

nonisolated struct ImportAppSnapshot: Equatable, Sendable {
    let accounts: [ImportAccountSnapshot]
    let categories: [ImportCategorySnapshot]
    let transactions: [ImportTransactionSnapshot]
    let recurringRules: [ImportRecurringRuleSnapshot]
    let budgets: [ImportBudgetSnapshot]
    let goals: [ImportGoalSnapshot]
    /// S-88: spese divise e incassi (vuoti se il contenitore non le supporta); finiscono nel backup automatico v2.
    let splits: [SplitSnapshot]
    let splitPayments: [SplitPaymentSnapshot]
    let userEmail: String?
    let currencyCode: String
    /// S-88: false se il contenitore non registra `Split`/`SplitPayment` (le divisioni del file si saltano).
    let supportsSplits: Bool

    init(
        accounts: [ImportAccountSnapshot] = [],
        categories: [ImportCategorySnapshot] = [],
        transactions: [ImportTransactionSnapshot] = [],
        recurringRules: [ImportRecurringRuleSnapshot] = [],
        budgets: [ImportBudgetSnapshot] = [],
        goals: [ImportGoalSnapshot] = [],
        splits: [SplitSnapshot] = [],
        splitPayments: [SplitPaymentSnapshot] = [],
        userEmail: String? = nil,
        currencyCode: String = "EUR",
        supportsSplits: Bool = true
    ) {
        self.accounts = accounts
        self.categories = categories
        self.transactions = transactions
        self.recurringRules = recurringRules
        self.budgets = budgets
        self.goals = goals
        self.splits = splits
        self.splitPayments = splitPayments
        self.userEmail = userEmail
        self.currencyCode = currencyCode
        self.supportsSplits = supportsSplits
    }

    var isEmpty: Bool {
        accounts.isEmpty && transactions.isEmpty && recurringRules.isEmpty && budgets.isEmpty && goals.isEmpty
    }
}

// MARK: - Planner Options & Plan Output

nonisolated enum ImportMode: String, Codable, Equatable, Sendable {
    case add
    case replace
}

nonisolated enum ImportConflictResolution: String, Equatable, Sendable {
    case keepApp
    case useFile
}

nonisolated enum ImportAccountMappingTarget: Equatable, Hashable, Sendable {
    case existing(UUID)
    case createNew
}

nonisolated struct ImportOptions: Equatable, Sendable {
    var mode: ImportMode
    var conflictResolution: ImportConflictResolution
    var importPossibleDuplicates: Bool
    var accountMappingOverrides: [UUID: ImportAccountMappingTarget]
    var fallbackAccountId: UUID?
    var fallbackAccountName: String?
    /// Solo per l'Annulla di un Sostituisci (I8): i movimenti senza conto nel backup restano senza conto
    /// invece di finire sul conto di ripiego, così il ripristino è esatto. L'import normale lo lascia `false`.
    var preservesMissingTransactionAccounts: Bool

    init(
        mode: ImportMode = .add,
        conflictResolution: ImportConflictResolution = .keepApp,
        importPossibleDuplicates: Bool = false,
        accountMappingOverrides: [UUID: ImportAccountMappingTarget] = [:],
        fallbackAccountId: UUID? = nil,
        fallbackAccountName: String? = nil,
        preservesMissingTransactionAccounts: Bool = false
    ) {
        self.mode = mode
        self.conflictResolution = conflictResolution
        self.importPossibleDuplicates = importPossibleDuplicates
        self.accountMappingOverrides = accountMappingOverrides
        self.fallbackAccountId = fallbackAccountId
        self.fallbackAccountName = fallbackAccountName
        self.preservesMissingTransactionAccounts = preservesMissingTransactionAccounts
    }
}

nonisolated struct ImportAccountMapping: Equatable, Sendable {
    let fileAccountId: UUID
    let fileAccountName: String
    let targetAccountId: UUID
    let createsNewAccount: Bool
}

nonisolated struct ImportEntityCounts: Codable, Equatable, Sendable {
    var accounts: Int = 0
    var categories: Int = 0
    var transactions: Int = 0
    var recurringRules: Int = 0
    var budgets: Int = 0
    var goals: Int = 0
    /// S-88: spese divise e incassi (assenti nei diari scritti prima: si leggono come 0).
    var splits: Int = 0
    var splitPayments: Int = 0

    init(
        accounts: Int = 0,
        categories: Int = 0,
        transactions: Int = 0,
        recurringRules: Int = 0,
        budgets: Int = 0,
        goals: Int = 0,
        splits: Int = 0,
        splitPayments: Int = 0
    ) {
        self.accounts = accounts
        self.categories = categories
        self.transactions = transactions
        self.recurringRules = recurringRules
        self.budgets = budgets
        self.goals = goals
        self.splits = splits
        self.splitPayments = splitPayments
    }

    private enum CodingKeys: String, CodingKey {
        case accounts, categories, transactions, recurringRules, budgets, goals, splits, splitPayments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accounts = try c.decode(Int.self, forKey: .accounts)
        categories = try c.decode(Int.self, forKey: .categories)
        transactions = try c.decode(Int.self, forKey: .transactions)
        recurringRules = try c.decode(Int.self, forKey: .recurringRules)
        budgets = try c.decode(Int.self, forKey: .budgets)
        goals = try c.decode(Int.self, forKey: .goals)
        splits = try c.decodeIfPresent(Int.self, forKey: .splits) ?? 0
        splitPayments = try c.decodeIfPresent(Int.self, forKey: .splitPayments) ?? 0
    }

    var total: Int {
        accounts + categories + transactions + recurringRules + budgets + goals + splits + splitPayments
    }
}

nonisolated struct ImportPlan: Equatable, Sendable {
    let mode: ImportMode
    let format: ImportFormat
    let isAppEmpty: Bool

    let accountMappings: [ImportAccountMapping]
    let fallbackAccountId: UUID?

    let accountsToCreate: [ImportAccountSnapshot]
    let accountsToUpdate: [ImportAccountSnapshot]
    let accountsToDelete: [UUID]

    let categoriesToCreate: [ImportCategorySnapshot]
    let categoriesToUpdate: [ImportCategorySnapshot]
    let categoriesToDelete: [UUID]

    let transactionsToCreate: [ImportTransactionSnapshot]
    let transactionsToUpdate: [ImportTransactionSnapshot]
    let transactionsToDelete: [UUID]

    let recurringRulesToCreate: [ImportRecurringRuleSnapshot]
    let recurringRulesToUpdate: [ImportRecurringRuleSnapshot]
    let recurringRulesToDelete: [UUID]

    let budgetsToCreate: [ImportBudgetSnapshot]
    let budgetsToUpdate: [ImportBudgetSnapshot]
    let budgetsToDelete: [UUID]

    let goalsToCreate: [ImportGoalSnapshot]
    let goalsToUpdate: [ImportGoalSnapshot]
    let goalsToDelete: [UUID]

    let alreadyPresent: ImportEntityCounts
    let possibleDuplicates: ImportEntityCounts
    let conflictsKeptApp: ImportEntityCounts

    let invalidRows: [ImportInvalidRow]
    let warnings: [ImportWarning]

    // S-88: spese divise e incassi. Gli incassi non si aggiornano mai (immutabili): solo creati o eliminati.
    var splitsToCreate: [SplitSnapshot] = []
    var splitsToUpdate: [SplitSnapshot] = []
    var splitsToDelete: [UUID] = []
    var splitPaymentsToCreate: [SplitPaymentSnapshot] = []
    var splitPaymentsToDelete: [UUID] = []

    var totalToCreate: Int {
        accountsToCreate.count + categoriesToCreate.count + transactionsToCreate.count
            + recurringRulesToCreate.count + budgetsToCreate.count + goalsToCreate.count
            + splitsToCreate.count + splitPaymentsToCreate.count
    }

    var totalToUpdate: Int {
        accountsToUpdate.count + categoriesToUpdate.count + transactionsToUpdate.count
            + recurringRulesToUpdate.count + budgetsToUpdate.count + goalsToUpdate.count
            + splitsToUpdate.count
    }

    var totalToDelete: Int {
        accountsToDelete.count + categoriesToDelete.count + transactionsToDelete.count
            + recurringRulesToDelete.count + budgetsToDelete.count + goalsToDelete.count
            + splitsToDelete.count + splitPaymentsToDelete.count
    }

    var hasAnyChanges: Bool {
        totalToCreate > 0 || totalToUpdate > 0 || totalToDelete > 0
    }
}
