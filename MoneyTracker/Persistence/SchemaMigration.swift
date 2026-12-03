import Foundation
import SwiftData

// MARK: - Schema versioning (Double → Decimal migration)
//
// L'app è sempre stata distribuita con importi monetari in `Double` (nessuno
// schema versionato prima d'ora). Per convertire in modo lossless gli store già
// installati sui dispositivi degli utenti, SwiftData ha bisogno di due cose:
//   1. Uno snapshot congelato della forma con cui il DB esiste oggi su disco (SchemaV1).
//   2. Un piano di migrazione custom che sappia trasformare quei valori Double nei
//      Decimal della SchemaV2 (i modelli live in Models.swift).
//
// SchemaV1 NON va mai modificato: è un fossile, serve solo a far riconoscere a
// SwiftData lo store esistente e a poterne leggere i vecchi valori Double durante
// la migrazione. `Category` non cambia tra le due versioni (nessun campo monetario)
// quindi è condivisa: non serve una copia in SchemaV1.

enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Account.self, Transaction.self, Budget.self, Goal.self, Category.self]
    }

    @Model
    final class Account {
        var id: UUID
        var name: String
        var type: String
        var initialBalance: Double
        var colorHex: String
        var createdAt: Date
        var isArchived: Bool
        var isExcludedFromTotal: Bool

        @Relationship(deleteRule: .cascade, inverse: \Transaction.account)
        var transactions: [Transaction]

        @Relationship(deleteRule: .cascade, inverse: \Budget.account)
        var budgets: [Budget]

        init(name: String, type: String, initialBalance: Double, colorHex: String,
             isArchived: Bool, isExcludedFromTotal: Bool) {
            self.id                  = UUID()
            self.name                = name
            self.type                = type
            self.initialBalance      = initialBalance
            self.colorHex            = colorHex
            self.createdAt           = Date()
            self.isArchived          = isArchived
            self.isExcludedFromTotal = isExcludedFromTotal
            self.transactions        = []
            self.budgets             = []
        }
    }

    @Model
    final class Transaction {
        var id: UUID
        var name: String
        var amount: Double
        var type: String
        var category: String
        var categoryIcon: String
        var date: Date
        var isDone: Bool
        var isFixed: Bool
        var isTransfer: Bool
        var transferGroupId: String
        var notes: String
        var recurringFrequency: String
        var templateId: String
        var createdAt: Date

        var account: Account?

        init(name: String, amount: Double, type: String, category: String, categoryIcon: String,
             date: Date, isDone: Bool, isFixed: Bool, isTransfer: Bool, transferGroupId: String,
             notes: String, recurringFrequency: String, templateId: String, account: Account?) {
            self.id                 = UUID()
            self.name               = name
            self.amount             = amount
            self.type               = type
            self.category           = category
            self.categoryIcon       = categoryIcon
            self.date               = date
            self.isDone             = isDone
            self.isFixed            = isFixed
            self.isTransfer         = isTransfer
            self.transferGroupId    = transferGroupId
            self.notes              = notes
            self.recurringFrequency = recurringFrequency
            self.templateId         = templateId
            self.createdAt          = Date()
            self.account            = account
        }
    }

    @Model
    final class Budget {
        var id: UUID
        var category: String
        var categoryIcon: String
        var monthlyLimit: Double
        var month: Int
        var year: Int
        var createdAt: Date

        @Relationship(deleteRule: .nullify)
        var account: Account?

        init(category: String, categoryIcon: String, monthlyLimit: Double, month: Int, year: Int, account: Account?) {
            self.id           = UUID()
            self.category     = category
            self.categoryIcon = categoryIcon
            self.monthlyLimit = monthlyLimit
            self.month        = month
            self.year         = year
            self.createdAt    = Date()
            self.account      = account
        }
    }

    @Model
    final class Goal {
        var id: UUID
        var name: String
        var emoji: String
        var targetAmount: Double
        var currentAmount: Double
        var deadline: Date?
        var isCompleted: Bool
        var createdAt: Date

        init(name: String, targetAmount: Double, currentAmount: Double, emoji: String, deadline: Date?) {
            self.id            = UUID()
            self.name          = name
            self.emoji         = emoji
            self.targetAmount  = targetAmount
            self.currentAmount = currentAmount
            self.deadline      = deadline
            self.isCompleted   = false
            self.createdAt     = Date()
        }
    }
}

// MARK: - Schema V2 (importi in Decimal)
//
// Nessun tipo da ridichiarare: SchemaV2 punta semplicemente ai modelli live
// definiti in Models.swift (Account/Transaction/Budget/Goal/Category con Decimal).

enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Account.self, Transaction.self, Budget.self, Goal.self, Category.self]
    }
}

// MARK: - Schema V3 (additive only: no conversion of legacy recurrences)

enum SchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Account.self, Transaction.self, Budget.self, Goal.self, Category.self, RecurringRule.self]
    }
}

// MARK: - Schema V4 (additive only: Split + SplitPayment)

enum SchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Account.self, Transaction.self, Budget.self, Goal.self, Category.self,
            RecurringRule.self, Split.self, SplitPayment.self
        ]
    }
}

// MARK: - Schema V5 (R-14: AccountOrderConfig + separazione Risparmi/Investimenti)

enum SchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Account.self, Transaction.self, Budget.self, Goal.self, Category.self,
            RecurringRule.self, Split.self, SplitPayment.self, AccountOrderConfig.self
        ]
    }
}

// MARK: - Migration plan

enum MoneyTrackerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self]
    }

    static var stages: [MigrationStage] {
        [migrateV1toV2, migrateV2toV3, migrateV3toV4, migrateV4toV5]
    }

    private static let migrateV2toV3 = MigrationStage.lightweight(
        fromVersion: SchemaV2.self, toVersion: SchemaV3.self
    )

    private static let migrateV3toV4 = MigrationStage.lightweight(
        fromVersion: SchemaV3.self, toVersion: SchemaV4.self
    )

    /// R-14: Migrazione V4→V5 additiva (`AccountOrderConfig`) lightweight come V2→V3 e V3→V4,
    /// così gli store V1/V2/V3/V4 migrano senza interferenze fino alla versione richiesta.
    /// La normalizzazione prudente di eventuali `Account.type` legacy ("Risparmio e investimenti" -> "Risparmio")
    /// è idempotente e viene eseguita da `normalizeLegacyAccountTypes(in:)`.
    private static let migrateV4toV5 = MigrationStage.lightweight(
        fromVersion: SchemaV4.self, toVersion: SchemaV5.self
    )

    @MainActor
    static func normalizeLegacyAccountTypes(in context: ModelContext) {
        guard let accounts = try? context.fetch(FetchDescriptor<Account>()) else { return }
        var mutated = false
        for acc in accounts {
            let normalized = AccountCategoryGroup.normalizeLegacyAccountType(acc.type)
            if normalized != acc.type {
                acc.type = normalized
                mutated = true
            }
        }
        if mutated {
            context.safeSave()
        }
    }

    // Buffer temporaneo: `willMigrate` legge i Double dalla SchemaV1 (prima che la
    // colonna cambi tipo) e li tiene da parte per `didMigrate`, che li riscrive come
    // Decimal sui modelli live una volta completata la migrazione strutturale.
    // Conversione via stringa (decimalFromLegacyDouble) — non "inventa" precisione che
    // i vecchi valori Double non avevano già, ma da qui in avanti non se ne perde altra.
    // `willMigrate`/`didMigrate` sono closure `throws`: qui si lascia propagare ogni
    // errore di fetch/save invece di inghiottirlo con `try?` — un fallimento silenzioso
    // in questo punto significherebbe scrivere importi a zero/default per tutti gli
    // utenti in migrazione, senza che nessuno se ne accorga. Se la migrazione fallisce,
    // `ModelContainer(...)` in MoneyTrackerApp.init() lo intercetta già e ripiega su uno
    // store in-memory invece di corrompere silenziosamente lo store su disco.
    private static let migrateV1toV2 = MigrationStage.custom(
        fromVersion: SchemaV1.self,
        toVersion: SchemaV2.self,
        willMigrate: { context in
            let accounts = try context.fetch(FetchDescriptor<SchemaV1.Account>())
            for a in accounts {
                DecimalMigrationBuffer.shared.stashAccountInitialBalance(id: a.id, value: a.initialBalance)
            }
            let transactions = try context.fetch(FetchDescriptor<SchemaV1.Transaction>())
            for t in transactions {
                DecimalMigrationBuffer.shared.stashTransactionAmount(id: t.id, value: t.amount)
            }
            let budgets = try context.fetch(FetchDescriptor<SchemaV1.Budget>())
            for b in budgets {
                DecimalMigrationBuffer.shared.stashBudgetMonthlyLimit(id: b.id, value: b.monthlyLimit)
            }
            let goals = try context.fetch(FetchDescriptor<SchemaV1.Goal>())
            for g in goals {
                DecimalMigrationBuffer.shared.stashGoalAmounts(id: g.id, target: g.targetAmount, current: g.currentAmount)
            }
            try context.save()
        },
        didMigrate: { context in
            let accounts = try context.fetch(FetchDescriptor<Account>())
            for a in accounts {
                if let old = DecimalMigrationBuffer.shared.accountInitialBalance(id: a.id) {
                    a.initialBalance = decimalFromLegacyDouble(old)
                }
            }
            let transactions = try context.fetch(FetchDescriptor<Transaction>())
            for t in transactions {
                if let old = DecimalMigrationBuffer.shared.transactionAmount(id: t.id) {
                    t.amount = decimalFromLegacyDouble(old)
                }
            }
            let budgets = try context.fetch(FetchDescriptor<Budget>())
            for b in budgets {
                if let old = DecimalMigrationBuffer.shared.budgetMonthlyLimit(id: b.id) {
                    b.monthlyLimit = decimalFromLegacyDouble(old)
                }
            }
            let goals = try context.fetch(FetchDescriptor<Goal>())
            for g in goals {
                if let old = DecimalMigrationBuffer.shared.goalAmounts(id: g.id) {
                    g.targetAmount  = decimalFromLegacyDouble(old.target)
                    g.currentAmount = decimalFromLegacyDouble(old.current)
                }
            }
            try context.save()
            DecimalMigrationBuffer.shared.clear()
        }
    )
}

/// Converte un Double legacy (SchemaV1) in Decimal passando per la sua rappresentazione
/// testuale più breve, invece del costruttore diretto `Decimal(Double)` — che congela
/// l'espansione binaria del Double nel nuovo campo (es. 19.99 diventa
/// 19.98999999999999488, per sempre). Passare per `String(value)` (che usa già la
/// rappresentazione decimale più corta round-trip) restituisce l'importo "pulito" che
/// l'utente aveva effettivamente inserito. Fallback al costruttore diretto solo per
/// valori non finiti (NaN/inf), che non dovrebbero mai comparire in un importo ma non
/// devono far fallire la migrazione.
/// nonisolated: chiamata da willMigrate/didMigrate, che girano fuori dal main actor
/// (vedi nota su DecimalMigrationBuffer) — senza questo, SWIFT_DEFAULT_ACTOR_ISOLATION
/// = MainActor la renderebbe implicitamente @MainActor e non chiamabile da lì.
private nonisolated func decimalFromLegacyDouble(_ value: Double) -> Decimal {
    Decimal(string: String(value)) ?? Decimal(value)
}

/// Buffer thread-safe usato solo durante la migrazione V1→V2: vive per la durata della
/// singola custom stage, non è mai esposto fuori da SchemaMigration.swift.
/// nonisolated: richiamato dalle closure willMigrate/didMigrate di MigrationStage, che
/// girano fuori dal main actor — con SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor questo
/// tipo sarebbe altrimenti implicitamente @MainActor.
private nonisolated final class DecimalMigrationBuffer: @unchecked Sendable {
    nonisolated static let shared = DecimalMigrationBuffer()
    private nonisolated init() {}

    private let lock = NSLock()
    private var accountInitialBalances: [UUID: Double] = [:]
    private var transactionAmounts:     [UUID: Double] = [:]
    private var budgetMonthlyLimits:    [UUID: Double] = [:]
    private var goalAmountPairs:        [UUID: (target: Double, current: Double)] = [:]

    nonisolated func stashAccountInitialBalance(id: UUID, value: Double) {
        lock.lock(); accountInitialBalances[id] = value; lock.unlock()
    }
    nonisolated func stashTransactionAmount(id: UUID, value: Double) {
        lock.lock(); transactionAmounts[id] = value; lock.unlock()
    }
    nonisolated func stashBudgetMonthlyLimit(id: UUID, value: Double) {
        lock.lock(); budgetMonthlyLimits[id] = value; lock.unlock()
    }
    nonisolated func stashGoalAmounts(id: UUID, target: Double, current: Double) {
        lock.lock(); goalAmountPairs[id] = (target, current); lock.unlock()
    }

    nonisolated func accountInitialBalance(id: UUID) -> Double? {
        lock.lock(); defer { lock.unlock() }; return accountInitialBalances[id]
    }
    nonisolated func transactionAmount(id: UUID) -> Double? {
        lock.lock(); defer { lock.unlock() }; return transactionAmounts[id]
    }
    nonisolated func budgetMonthlyLimit(id: UUID) -> Double? {
        lock.lock(); defer { lock.unlock() }; return budgetMonthlyLimits[id]
    }
    nonisolated func goalAmounts(id: UUID) -> (target: Double, current: Double)? {
        lock.lock(); defer { lock.unlock() }; return goalAmountPairs[id]
    }

    nonisolated func clear() {
        lock.lock()
        accountInitialBalances.removeAll()
        transactionAmounts.removeAll()
        budgetMonthlyLimits.removeAll()
        goalAmountPairs.removeAll()
        lock.unlock()
    }
}
