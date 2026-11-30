import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct JSONExportFile: Transferable {
    let jsonString: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            Data(file.jsonString.utf8)
        }
        .suggestedFileName { _ in "i-miei-dati-bucktrail.json" }
    }
}

nonisolated struct BackupExport: Codable, Equatable, Sendable {
    nonisolated struct AccountRecord: Codable, Equatable, Sendable {
        let id, name, type: String
        let initialBalance: Decimal
        let isArchived, isExcludedFromTotal: Bool
        let colorHex: String
        let sortOrder: Int
        let createdAt: Date
    }

    nonisolated struct CategoryRecord: Codable, Equatable, Sendable {
        let id, name, icon: String
        let isDefault: Bool
        let sortOrder: Int
        let createdAt: Date
    }

    nonisolated struct TransactionRecord: Codable, Equatable, Sendable {
        let id, name, type, category, categoryIcon, notes: String
        let amount: Decimal
        let date, createdAt: Date
        let isDone, isFixed, isTransfer: Bool
        let accountId, accountName: String?
        let transferGroupId, recurringFrequency, templateId: String
    }

    nonisolated struct RecurringRuleRecord: Codable, Equatable, Sendable {
        let id, name, type, category, categoryIcon, notes: String
        let amount: String
        let isFixed: Bool
        let accountId: String?
        let frequency: String
        let startDate: Date
        let endDate, materializedThrough: Date?
        let exceptionsJSON: String
        let createdAt: Date
    }

    nonisolated struct BudgetRecord: Codable, Equatable, Sendable {
        let id, category, categoryIcon: String
        let monthlyLimit: Decimal
        let month, year: Int
        let accountId, accountName: String?
        let createdAt: Date
    }

    nonisolated struct GoalRecord: Codable, Equatable, Sendable {
        let id, name, emoji: String
        let targetAmount, currentAmount: Decimal
        let deadline: Date?
        let isCompleted: Bool
        let createdAt: Date
    }

    let formatVersion: Int
    let app: String
    let platform: String
    let exportedAt: Date
    let userEmail: String?
    let currencyCode: String
    let accounts: [AccountRecord]
    let categories: [CategoryRecord]
    let transactions: [TransactionRecord]
    let recurringRules: [RecurringRuleRecord]
    let budgets: [BudgetRecord]
    let goals: [GoalRecord]
    /// S-88: spese divise (stesso formato di `SplitExport`, S-80o). Optional → chiavi omesse se non ci sono:
    /// un backup senza spese divise resta identico byte per byte; `formatVersion` resta 2.
    let splits: [SplitExport.SplitRecord]?
    let splitPayments: [SplitExport.PaymentRecord]?

    @MainActor
    init(
        accounts: [Account],
        categories: [Category],
        transactions: [Transaction],
        recurringRules: [RecurringRule],
        budgets: [Budget],
        goals: [Goal],
        splits: [Split] = [],
        splitPayments: [SplitPayment] = [],
        exportedAt: Date,
        userEmail: String?,
        currencyCode: String,
        platform: String = "ios"
    ) {
        formatVersion = 2
        app = "Bucktrail"
        self.platform = platform
        self.exportedAt = exportedAt
        self.userEmail = userEmail
        self.currencyCode = currencyCode
        let orderedAccounts = accounts.sorted {
            if $0.createdAt != $1.createdAt {
                return $0.createdAt < $1.createdAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        self.accounts = orderedAccounts.enumerated().map { index, account in
            AccountRecord(
                id: account.id.uuidString,
                name: account.name,
                type: account.type,
                initialBalance: account.initialBalance,
                isArchived: account.isArchived,
                isExcludedFromTotal: account.isExcludedFromTotal,
                colorHex: account.colorHex,
                sortOrder: index,
                createdAt: account.createdAt
            )
        }
        self.categories = categories.map {
            CategoryRecord(
                id: $0.id.uuidString,
                name: $0.name,
                icon: $0.icon,
                isDefault: $0.isDefault,
                sortOrder: $0.sortOrder,
                createdAt: $0.createdAt
            )
        }
        self.transactions = transactions.map {
            TransactionRecord(
                id: $0.id.uuidString,
                name: $0.name,
                type: $0.type,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                notes: $0.notes,
                amount: $0.amount,
                date: $0.date,
                createdAt: $0.createdAt,
                isDone: $0.isDone,
                isFixed: $0.isFixed,
                isTransfer: $0.isTransfer,
                accountId: $0.account?.id.uuidString,
                accountName: $0.account?.name,
                transferGroupId: $0.transferGroupId.uppercased(),
                recurringFrequency: $0.recurringFrequency,
                templateId: $0.templateId.uppercased()
            )
        }
        self.recurringRules = recurringRules.map {
            RecurringRuleRecord(
                id: $0.id.uuidString,
                name: $0.name,
                type: $0.type,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                notes: $0.notes,
                amount: NSDecimalNumber(decimal: $0.amount).stringValue,
                isFixed: $0.isFixed,
                accountId: $0.accountId?.uuidString,
                frequency: $0.frequency,
                startDate: $0.startDate,
                endDate: $0.endDate,
                materializedThrough: $0.materializedThrough,
                exceptionsJSON: $0.exceptionsJSON,
                createdAt: $0.createdAt
            )
        }
        self.budgets = budgets.map {
            BudgetRecord(
                id: $0.id.uuidString,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                monthlyLimit: $0.monthlyLimit,
                month: $0.month,
                year: $0.year,
                accountId: $0.account?.id.uuidString,
                accountName: $0.account?.name,
                createdAt: $0.createdAt
            )
        }
        self.goals = goals.map {
            GoalRecord(
                id: $0.id.uuidString,
                name: $0.name,
                emoji: $0.emoji,
                targetAmount: $0.targetAmount,
                currentAmount: $0.currentAmount,
                deadline: $0.deadline,
                isCompleted: $0.isCompleted,
                createdAt: $0.createdAt
            )
        }
        self.splits = SplitExport.splitRecords(splits.map(SplitSnapshotAdapter.snapshot(of:)))
        self.splitPayments = SplitExport.paymentRecords(splitPayments.map(SplitSnapshotAdapter.snapshot(of:)))
    }

    init(
        snapshot: ImportAppSnapshot,
        exportedAt: Date,
        platform: String = "ios"
    ) {
        formatVersion = 2
        app = "Bucktrail"
        self.platform = platform
        self.exportedAt = exportedAt
        self.userEmail = snapshot.userEmail
        self.currencyCode = snapshot.currencyCode
        let orderedAccounts = snapshot.accounts.sorted {
            if $0.createdAt != $1.createdAt {
                return $0.createdAt < $1.createdAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        let accountNamesById = Dictionary(
            orderedAccounts.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        self.accounts = orderedAccounts.enumerated().map { index, account in
            AccountRecord(
                id: account.id.uuidString,
                name: account.name,
                type: account.type,
                initialBalance: account.initialBalance,
                isArchived: account.isArchived,
                isExcludedFromTotal: account.isExcludedFromTotal,
                colorHex: account.colorHex,
                sortOrder: index,
                createdAt: account.createdAt
            )
        }
        self.categories = snapshot.categories.map {
            CategoryRecord(
                id: $0.id.uuidString,
                name: $0.name,
                icon: $0.icon,
                isDefault: $0.isDefault,
                sortOrder: $0.sortOrder,
                createdAt: $0.createdAt
            )
        }
        self.transactions = snapshot.transactions.map {
            TransactionRecord(
                id: $0.id.uuidString,
                name: $0.name,
                type: $0.type,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                notes: $0.notes,
                amount: $0.amount,
                date: $0.date,
                createdAt: $0.createdAt,
                isDone: $0.isDone,
                isFixed: $0.isFixed,
                isTransfer: $0.isTransfer,
                accountId: $0.accountId?.uuidString,
                accountName: $0.accountId.flatMap { accountNamesById[$0] } ?? $0.accountName,
                transferGroupId: $0.transferGroupId.uppercased(),
                recurringFrequency: $0.recurringFrequency,
                templateId: $0.templateId.uppercased()
            )
        }
        self.recurringRules = snapshot.recurringRules.map {
            RecurringRuleRecord(
                id: $0.id.uuidString,
                name: $0.name,
                type: $0.type,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                notes: $0.notes,
                amount: NSDecimalNumber(decimal: $0.amount).stringValue,
                isFixed: $0.isFixed,
                accountId: $0.accountId?.uuidString,
                frequency: $0.frequency,
                startDate: $0.startDate,
                endDate: $0.endDate,
                materializedThrough: $0.materializedThrough,
                exceptionsJSON: $0.exceptionsJSON,
                createdAt: $0.createdAt
            )
        }
        self.budgets = snapshot.budgets.map {
            BudgetRecord(
                id: $0.id.uuidString,
                category: $0.category,
                categoryIcon: $0.categoryIcon,
                monthlyLimit: $0.monthlyLimit,
                month: $0.month,
                year: $0.year,
                accountId: $0.accountId?.uuidString,
                accountName: $0.accountId.flatMap { accountNamesById[$0] } ?? $0.accountName,
                createdAt: $0.createdAt
            )
        }
        self.goals = snapshot.goals.map {
            GoalRecord(
                id: $0.id.uuidString,
                name: $0.name,
                emoji: $0.emoji,
                targetAmount: $0.targetAmount,
                currentAmount: $0.currentAmount,
                deadline: $0.deadline,
                isCompleted: $0.isCompleted,
                createdAt: $0.createdAt
            )
        }
        self.splits = SplitExport.splitRecords(snapshot.splits)
        self.splitPayments = SplitExport.paymentRecords(snapshot.splitPayments)
    }

    static func encodeData(_ backup: BackupExport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func encode(_ backup: BackupExport) throws -> String {
        let data = try encodeData(backup)
        guard let json = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return json
    }
}
