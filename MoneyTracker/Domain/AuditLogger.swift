import Foundation
import SwiftData
import OSLog

// MARK: - AuditLogger (PROP-02 + R-06)
//
// Registro immutabile e append-only di ogni creazione/modifica/cancellazione/ripristino
// ai dati finanziari. Osserva la notifica di salvataggio di SwiftData e mantiene in memoria
// uno snapshot dello stato noto per poter salvare i valori precedenti su `updated` e `deleted`,
// abilitando un «Ripristina» sicuro (R-06) senza mai perdere dati né alterare i calcoli.
//
// Ogni evento è una riga scritta in coda a un file locale (JSON Lines), mai riscritta né
// modificata: protetto con la stessa crittografia a riposo del database principale,
// cancellato insieme ai dati locali al logout/cambio utente e all'eliminazione dell'account.
@MainActor
final class AuditLogger {
    static let shared = AuditLogger()

    struct TransactionSnapshot: Codable, Equatable {
        let id: UUID
        let name: String
        let amount: String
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
    }

    struct AccountSnapshot: Codable, Equatable {
        let id: UUID
        let name: String
        let type: String
        let initialBalance: String
        let colorHex: String
        let isArchived: Bool
        let isExcludedFromTotal: Bool
    }

    struct BudgetSnapshot: Codable, Equatable {
        let id: UUID
        let category: String
        let categoryIcon: String
        let monthlyLimit: String
        let month: Int
        let year: Int
        let accountId: UUID?
    }

    struct GoalSnapshot: Codable, Equatable {
        let id: UUID
        let name: String
        let emoji: String
        let targetAmount: String
        let currentAmount: String
        let deadline: Date?
        let isCompleted: Bool
    }

    enum RestoreSnapshot: Codable, Equatable {
        case transaction(TransactionSnapshot)
        case account(AccountSnapshot)
        case budget(BudgetSnapshot)
        case goal(GoalSnapshot)

        var entityType: String {
            switch self {
            case .transaction: return "Transaction"
            case .account:     return "Account"
            case .budget:      return "Budget"
            case .goal:        return "Goal"
            }
        }

        var entityUUID: UUID {
            switch self {
            case .transaction(let s): return s.id
            case .account(let s):     return s.id
            case .budget(let s):      return s.id
            case .goal(let s):        return s.id
            }
        }

        var entityKey: String { "\(entityType):\(entityUUID.uuidString)" }

        var summary: String {
            switch self {
            case .transaction(let t): return "\(t.name) — \(t.amount) (\(t.type))"
            case .account(let a):     return "\(a.name) — saldo iniziale \(a.initialBalance)"
            case .budget(let b):      return "\(b.category) — \(b.monthlyLimit)/mese"
            case .goal(let g):        return "\(g.name) — obiettivo \(g.targetAmount)"
            }
        }

        /// Scelta prudente (R-06): i trasferimenti sono coppie di 2 leg (`transferGroupId`);
        /// ripristinare un singolo leg potrebbe lasciare un trasferimento sbilanciato.
        var isSafelyRestorable: Bool {
            switch self {
            case .transaction(let t): return !t.isTransfer
            case .account, .budget, .goal: return true
            }
        }
    }

    struct Entry: Codable, Identifiable, Equatable {
        let id: UUID
        let timestamp: Date
        let entityType: String   // "Transaction" | "Account" | "Budget" | "Goal"
        let action: String       // "created" | "updated" | "deleted" | "restored"
        let summary: String
        let restoreSnapshot: RestoreSnapshot?

        init(
            id: UUID = UUID(),
            timestamp: Date = Date(),
            entityType: String,
            action: String,
            summary: String,
            restoreSnapshot: RestoreSnapshot? = nil
        ) {
            self.id = id
            self.timestamp = timestamp
            self.entityType = entityType
            self.action = action
            self.summary = summary
            self.restoreSnapshot = restoreSnapshot
        }

        var isRestorable: Bool {
            guard action == "updated" || action == "deleted",
                  let snap = restoreSnapshot else { return false }
            return snap.isSafelyRestorable
        }
    }

    enum RestoreError: LocalizedError, Equatable {
        case notRestorable
        case alreadyExists
        case itemMissing
        case missingAccount
        case invalidAmount

        var errorDescription: String? {
            switch self {
            case .notRestorable:
                return NSLocalizedString("Questa voce non può essere ripristinata.", comment: "Audit restore not restorable")
            case .alreadyExists:
                return NSLocalizedString("Questo elemento è già presente.", comment: "Audit restore already exists")
            case .itemMissing:
                return NSLocalizedString("L'elemento non esiste più. Ripristina prima la sua eliminazione.", comment: "Audit restore target missing")
            case .missingAccount:
                return NSLocalizedString("Il conto associato non esiste più.", comment: "Audit restore account missing")
            case .invalidAmount:
                return NSLocalizedString("Questa voce non può essere ripristinata.", comment: "Audit restore invalid amount")
            }
        }
    }

    private let customFileURL: URL?
    private var lastKnown: [String: RestoreSnapshot] = [:]
    private var pidToKey: [PersistentIdentifier: String] = [:]
    private var isRestoring = false

    init(fileURL: URL? = nil) {
        self.customFileURL = fileURL
    }

    private lazy var fileURL: URL = {
        if let customFileURL { return customFileURL }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("audit-log.jsonl")
    }()

    /// Popola la mappa in memoria degli stati correnti così le successive modifiche e
    /// cancellazioni hanno sempre lo snapshot precedente disponibile per «Ripristina».
    func seed(context: ModelContext) {
        lastKnown.removeAll()
        pidToKey.removeAll()
        if let txs = try? context.fetch(FetchDescriptor<Transaction>()) {
            for t in txs {
                let s = Self.snapshot(of: t)
                lastKnown[s.entityKey] = s
                pidToKey[t.persistentModelID] = s.entityKey
            }
        }
        if let accs = try? context.fetch(FetchDescriptor<Account>()) {
            for a in accs {
                let s = Self.snapshot(of: a)
                lastKnown[s.entityKey] = s
                pidToKey[a.persistentModelID] = s.entityKey
            }
        }
        if let budgets = try? context.fetch(FetchDescriptor<Budget>()) {
            for b in budgets {
                let s = Self.snapshot(of: b)
                lastKnown[s.entityKey] = s
                pidToKey[b.persistentModelID] = s.entityKey
            }
        }
        if let goals = try? context.fetch(FetchDescriptor<Goal>()) {
            for g in goals {
                let s = Self.snapshot(of: g)
                lastKnown[s.entityKey] = s
                pidToKey[g.persistentModelID] = s.entityKey
            }
        }
    }

    /// Estrae dalla notifica di salvataggio cosa è cambiato e ne scrive una riga.
    func record(from notification: Notification, context: ModelContext) {
        let inserted = (notification.userInfo?[ModelContext.NotificationKey.insertedIdentifiers.rawValue] as? [PersistentIdentifier]) ?? []
        let updated  = (notification.userInfo?[ModelContext.NotificationKey.updatedIdentifiers.rawValue]  as? [PersistentIdentifier]) ?? []
        let deleted  = (notification.userInfo?[ModelContext.NotificationKey.deletedIdentifiers.rawValue]  as? [PersistentIdentifier]) ?? []

        if isRestoring {
            // Il salvataggio arriva da `restore(_:in:)`: aggiorniamo gli snapshot in memoria
            // ma non emettiamo una voce doppia (l'evento `"restored"` viene scritto da `restore`).
            for pid in inserted + updated {
                if let snap = snapshot(for: pid, context: context) {
                    lastKnown[snap.entityKey] = snap
                    pidToKey[pid] = snap.entityKey
                }
            }
            for pid in deleted {
                if let key = pidToKey.removeValue(forKey: pid) {
                    lastKnown.removeValue(forKey: key)
                }
            }
            return
        }

        for pid in inserted { appendCreated(pid, context: context) }
        for pid in updated  { appendUpdated(pid, context: context) }
        for pid in deleted  { appendDeleted(pid, context: context) }
    }

    /// Ripristina in modo sicuro una voce `updated` (ai valori precedenti) o `deleted` (ricrea l'elemento),
    /// registrando l'operazione stessa nella cronologia come evento `"restored"`.
    func restore(_ entry: Entry, in context: ModelContext) throws {
        guard entry.isRestorable, let snap = entry.restoreSnapshot else {
            throw RestoreError.notRestorable
        }

        isRestoring = true
        defer { isRestoring = false }

        switch snap {
        case .transaction(let s):
            guard let amount = Decimal.parseAmount(s.amount) else { throw RestoreError.invalidAmount }
            let account = try resolveAccount(id: s.accountId, in: context)
            let targetId = s.id
            let existing = (try? context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == targetId })))?.first

            if entry.action == "updated" {
                guard let tx = existing else { throw RestoreError.itemMissing }
                tx.name = s.name
                tx.amount = amount
                tx.type = s.type
                tx.category = s.category
                tx.categoryIcon = s.categoryIcon
                tx.date = s.date
                tx.isDone = s.isDone
                tx.isFixed = s.isFixed
                tx.isTransfer = s.isTransfer
                tx.transferGroupId = s.transferGroupId
                tx.notes = s.notes
                tx.recurringFrequency = s.recurringFrequency
                tx.templateId = s.templateId
                tx.account = account
            } else {
                guard existing == nil else { throw RestoreError.alreadyExists }
                let tx = Transaction(
                    name: s.name,
                    amount: amount,
                    type: TransactionType(rawValue: s.type) ?? .uscita,
                    category: s.category,
                    categoryIcon: s.categoryIcon,
                    date: s.date,
                    isDone: s.isDone,
                    isFixed: s.isFixed,
                    isTransfer: s.isTransfer,
                    transferGroupId: s.transferGroupId,
                    notes: s.notes,
                    recurringFrequency: s.recurringFrequency,
                    templateId: s.templateId,
                    account: account
                )
                tx.id = s.id
                context.insert(tx)
            }

        case .account(let s):
            guard let initial = Decimal.parseAmount(s.initialBalance) else { throw RestoreError.invalidAmount }
            let targetId = s.id
            let existing = (try? context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.id == targetId })))?.first

            if entry.action == "updated" {
                guard let acc = existing else { throw RestoreError.itemMissing }
                acc.name = s.name
                acc.type = s.type
                acc.initialBalance = initial
                acc.colorHex = s.colorHex
                acc.isArchived = s.isArchived
                acc.isExcludedFromTotal = s.isExcludedFromTotal
            } else {
                guard existing == nil else { throw RestoreError.alreadyExists }
                let acc = Account(
                    name: s.name,
                    type: AccountType(rawValue: s.type) ?? .conto,
                    initialBalance: initial,
                    colorHex: s.colorHex,
                    isExcludedFromTotal: s.isExcludedFromTotal
                )
                acc.id = s.id
                acc.isArchived = s.isArchived
                context.insert(acc)
            }

        case .budget(let s):
            guard let limit = Decimal.parseAmount(s.monthlyLimit) else { throw RestoreError.invalidAmount }
            let account = try resolveAccount(id: s.accountId, in: context)
            let targetId = s.id
            let existing = (try? context.fetch(FetchDescriptor<Budget>(predicate: #Predicate { $0.id == targetId })))?.first

            if entry.action == "updated" {
                guard let b = existing else { throw RestoreError.itemMissing }
                b.category = s.category
                b.categoryIcon = s.categoryIcon
                b.monthlyLimit = limit
                b.month = s.month
                b.year = s.year
                b.account = account
            } else {
                guard existing == nil else { throw RestoreError.alreadyExists }
                let b = Budget(
                    category: s.category,
                    categoryIcon: s.categoryIcon,
                    monthlyLimit: limit,
                    month: s.month,
                    year: s.year,
                    account: account
                )
                b.id = s.id
                context.insert(b)
            }

        case .goal(let s):
            guard let target = Decimal.parseAmount(s.targetAmount),
                  let current = Decimal.parseAmount(s.currentAmount) else { throw RestoreError.invalidAmount }
            let targetId = s.id
            let existing = (try? context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == targetId })))?.first

            if entry.action == "updated" {
                guard let g = existing else { throw RestoreError.itemMissing }
                g.name = s.name
                g.emoji = s.emoji
                g.targetAmount = target
                g.currentAmount = current
                g.deadline = s.deadline
                g.isCompleted = s.isCompleted
            } else {
                guard existing == nil else { throw RestoreError.alreadyExists }
                let g = Goal(
                    name: s.name,
                    targetAmount: target,
                    currentAmount: current,
                    emoji: s.emoji,
                    deadline: s.deadline
                )
                g.id = s.id
                g.isCompleted = s.isCompleted
                context.insert(g)
            }
        }

        try context.save()
        seed(context: context)
        append(Entry(
            id: UUID(),
            timestamp: Date(),
            entityType: entry.entityType,
            action: "restored",
            summary: snap.summary,
            restoreSnapshot: nil
        ))
    }

    private func resolveAccount(id: UUID?, in context: ModelContext) throws -> Account? {
        guard let id else { return nil }
        let acc = (try? context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.id == id })))?.first
        guard let acc else { throw RestoreError.missingAccount }
        return acc
    }

    // MARK: - Recording helpers

    private func appendCreated(_ pid: PersistentIdentifier, context: ModelContext) {
        guard let snap = snapshot(for: pid, context: context) else { return }
        lastKnown[snap.entityKey] = snap
        pidToKey[pid] = snap.entityKey
        append(Entry(
            id: UUID(),
            timestamp: Date(),
            entityType: pid.entityName,
            action: "created",
            summary: snap.summary,
            restoreSnapshot: nil
        ))
    }

    private func appendUpdated(_ pid: PersistentIdentifier, context: ModelContext) {
        guard let snap = snapshot(for: pid, context: context) else { return }
        let previous = lastKnown[snap.entityKey]
        lastKnown[snap.entityKey] = snap
        pidToKey[pid] = snap.entityKey
        let restorable: RestoreSnapshot? = (previous != nil && previous != snap && previous!.isSafelyRestorable) ? previous : nil
        append(Entry(
            id: UUID(),
            timestamp: Date(),
            entityType: pid.entityName,
            action: "updated",
            summary: snap.summary,
            restoreSnapshot: restorable
        ))
    }

    private func appendDeleted(_ pid: PersistentIdentifier, context: ModelContext) {
        let known: Set<String> = ["Account", "Transaction", "Budget", "Goal"]
        guard known.contains(pid.entityName) else { return }

        var snap: RestoreSnapshot?
        if let key = pidToKey.removeValue(forKey: pid) {
            snap = lastKnown.removeValue(forKey: key)
        } else {
            // Fallback: se il pid non era mappato (es. oggetto creato prima di seed), trova l'ID
            // presente in `lastKnown` per questo entityType ma scomparso dal context.
            snap = popMissingSnapshot(entityType: pid.entityName, context: context)
        }

        let restorable: RestoreSnapshot? = (snap?.isSafelyRestorable == true) ? snap : nil
        append(Entry(
            id: UUID(),
            timestamp: Date(),
            entityType: pid.entityName,
            action: "deleted",
            summary: snap?.summary ?? "—",
            restoreSnapshot: restorable
        ))
    }

    private func popMissingSnapshot(entityType: String, context: ModelContext) -> RestoreSnapshot? {
        let prefix = "\(entityType):"
        let candidates = lastKnown.keys.filter { $0.hasPrefix(prefix) }
        guard !candidates.isEmpty else { return nil }
        let existingKeys: Set<String>
        switch entityType {
        case "Transaction":
            existingKeys = Set(((try? context.fetch(FetchDescriptor<Transaction>())) ?? []).map { "\(prefix)\($0.id.uuidString)" })
        case "Account":
            existingKeys = Set(((try? context.fetch(FetchDescriptor<Account>())) ?? []).map { "\(prefix)\($0.id.uuidString)" })
        case "Budget":
            existingKeys = Set(((try? context.fetch(FetchDescriptor<Budget>())) ?? []).map { "\(prefix)\($0.id.uuidString)" })
        case "Goal":
            existingKeys = Set(((try? context.fetch(FetchDescriptor<Goal>())) ?? []).map { "\(prefix)\($0.id.uuidString)" })
        default:
            return nil
        }
        guard let missingKey = candidates.first(where: { !existingKeys.contains($0) }) else { return nil }
        return lastKnown.removeValue(forKey: missingKey)
    }

    private func snapshot(for pid: PersistentIdentifier, context: ModelContext) -> RestoreSnapshot? {
        switch pid.entityName {
        case "Transaction":
            guard let t = context.model(for: pid) as? Transaction else { return nil }
            return Self.snapshot(of: t)
        case "Account":
            guard let a = context.model(for: pid) as? Account else { return nil }
            return Self.snapshot(of: a)
        case "Budget":
            guard let b = context.model(for: pid) as? Budget else { return nil }
            return Self.snapshot(of: b)
        case "Goal":
            guard let g = context.model(for: pid) as? Goal else { return nil }
            return Self.snapshot(of: g)
        default:
            return nil
        }
    }

    static func snapshot(of t: Transaction) -> RestoreSnapshot {
        .transaction(TransactionSnapshot(
            id: t.id,
            name: t.name,
            amount: t.amount.fixedFractionString,
            type: t.type,
            category: t.category,
            categoryIcon: t.categoryIcon,
            date: t.date,
            isDone: t.isDone,
            isFixed: t.isFixed,
            isTransfer: t.isTransfer,
            transferGroupId: t.transferGroupId,
            notes: t.notes,
            recurringFrequency: t.recurringFrequency,
            templateId: t.templateId,
            accountId: t.account?.id
        ))
    }

    static func snapshot(of a: Account) -> RestoreSnapshot {
        .account(AccountSnapshot(
            id: a.id,
            name: a.name,
            type: a.type,
            initialBalance: a.initialBalance.fixedFractionString,
            colorHex: a.colorHex,
            isArchived: a.isArchived,
            isExcludedFromTotal: a.isExcludedFromTotal
        ))
    }

    static func snapshot(of b: Budget) -> RestoreSnapshot {
        .budget(BudgetSnapshot(
            id: b.id,
            category: b.category,
            categoryIcon: b.categoryIcon,
            monthlyLimit: b.monthlyLimit.fixedFractionString,
            month: b.month,
            year: b.year,
            accountId: b.account?.id
        ))
    }

    static func snapshot(of g: Goal) -> RestoreSnapshot {
        .goal(GoalSnapshot(
            id: g.id,
            name: g.name,
            emoji: g.emoji,
            targetAmount: g.targetAmount.fixedFractionString,
            currentAmount: g.currentAmount.fixedFractionString,
            deadline: g.deadline,
            isCompleted: g.isCompleted
        ))
    }

    /// Scrittura in coda, mai una riscrittura del file — questo È la proprietà "append-only".
    func append(_ entry: Entry) {
        guard let data = try? JSONEncoder().encode(entry) else { return }
        var line = data
        line.append(0x0A)   // newline: un evento per riga (JSON Lines)

        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: fileURL)
        }
        // Stessa protezione crittografica a riposo del database principale.
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: fileURL.path
        )
    }

    /// Tutte le voci, più recenti prima — per la UI (AuditLogView).
    func readAll() -> [Entry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        return data.split(separator: 0x0A)
            .compactMap { try? decoder.decode(Entry.self, from: Data($0)) }
            .reversed()
    }

    /// Cancella l'intero registro. Chiamato al logout/cambio utente (SyncService.clearLocalData)
    /// e dopo l'eliminazione account (diritto all'oblio).
    func clearAll() {
        lastKnown.removeAll()
        pidToKey.removeAll()
        try? FileManager.default.removeItem(at: fileURL)
    }
}
