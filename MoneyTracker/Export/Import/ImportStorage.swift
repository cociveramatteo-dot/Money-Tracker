import Foundation
import OSLog

// MARK: - Storage Constants (I7, I8, Q1, Q4, §5, §9)

nonisolated enum ImportStorageConstants {
    /// Q1: Annulla disponibile per 7 giorni.
    static let undoRetentionDays: Int = 7
    static let undoRetentionInterval: TimeInterval = TimeInterval(undoRetentionDays) * 86_400

    /// I7: Tenuti gli ultimi 3 backup automatici, cancellati dopo 30 giorni.
    static let maxRetainedBackups: Int = 3
    static let backupRetentionDays: Int = 30
    static let backupRetentionInterval: TimeInterval = TimeInterval(backupRetentionDays) * 86_400

    /// Margine minimo su disco per scrivere la copia di sicurezza atomica (caso 27).
    static let minimumBackupHeadroomBytes: Int64 = 1_048_576
    static let minimumRequiredFreeBytes: Int64 = 2 * 1_048_576

    /// Q4 & §5: Solo nella memoria privata dell'app (`Application Support/import/`).
    static var defaultBaseDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "import", directoryHint: .isDirectory)
    }
}

// MARK: - Apply & Undo Errors (I7–I10, casi 21–28)

nonisolated enum ImportApplyError: Error, Equatable, Sendable {
    /// Caso 22: import non disponibile in modalità demo.
    case demoModeNotAllowed
    /// Prova scaduta (sola lettura): niente scritture, nemmeno da import.
    case readOnlyAccess
    /// Store effimero in-memory di emergenza.
    case volatileStoreNotAllowed
    /// Caso 21: Protezione avanzata bloccata (serve sblocco / chiave).
    case advancedProtectionLocked
    /// Caso 21: Protezione avanzata in attivazione o disattivazione.
    case advancedProtectionTransitionInProgress
    /// Chiusura/eliminazione account in corso.
    case accountClosing
    /// Caso 24: sync in corso oltre il limite di attesa (30 s) → «Riprova tra poco».
    case syncInProgressTimeout
    /// Un'altra operazione di import o annullamento è già in corso.
    case operationAlreadyInProgress
    /// Caso 27: spazio disco insufficiente per il backup automatico.
    case insufficientDiskSpace
    /// Impossibile scrivere la copia di sicurezza automatica.
    case backupWriteFailed
    /// Copia di sicurezza mancante o non leggibile durante Annulla di «Sostituisci».
    case backupMissing
    /// Salvataggio atomico SwiftData fallito (rollback eseguito, nulla è cambiato).
    case persistenceFailed
    /// Nessuna importazione recente da annullare.
    case noUndoAvailable
    /// Finestra di 7 giorni per Annulla scaduta (Q1).
    case undoExpired
}

// MARK: - Applied Counts & Decimal String Codec

nonisolated struct ImportAppliedCounts: Codable, Equatable, Sendable {
    var created: ImportEntityCounts
    var updated: ImportEntityCounts
    var deleted: ImportEntityCounts

    static let zero = ImportAppliedCounts(
        created: ImportEntityCounts(),
        updated: ImportEntityCounts(),
        deleted: ImportEntityCounts()
    )

    var hasAnyChanges: Bool {
        created.total > 0 || updated.total > 0 || deleted.total > 0
    }
}

/// Serializza `Decimal` sempre come stringa decimale POSIX senza passare mai da `Double` (§9).
nonisolated struct ImportDecimalString: Codable, Equatable, Hashable, Sendable {
    let value: Decimal

    init(_ value: Decimal) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let parsed = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")),
              !parsed.isNaN else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid decimal string"
            )
        }
        self.value = parsed
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(NSDecimalNumber(decimal: value).stringValue)
    }
}

// MARK: - Import Journal (I8, Q1, caso 25, caso 28)

nonisolated struct ImportJournal: Codable, Equatable, Sendable {
    nonisolated struct AccountRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let type: String
        let initialBalance: ImportDecimalString
        let colorHex: String
        let isArchived: Bool
        let isExcludedFromTotal: Bool
        let sortOrder: Int
        let createdAt: Date

        init(_ snapshot: ImportAccountSnapshot) {
            id = snapshot.id
            name = snapshot.name
            type = snapshot.type
            initialBalance = ImportDecimalString(snapshot.initialBalance)
            colorHex = snapshot.colorHex
            isArchived = snapshot.isArchived
            isExcludedFromTotal = snapshot.isExcludedFromTotal
            sortOrder = snapshot.sortOrder
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportAccountSnapshot {
            ImportAccountSnapshot(
                id: id,
                hasExplicitId: true,
                name: name,
                type: type,
                initialBalance: initialBalance.value,
                colorHex: colorHex,
                isArchived: isArchived,
                isExcludedFromTotal: isExcludedFromTotal,
                sortOrder: sortOrder,
                createdAt: createdAt
            )
        }
    }

    nonisolated struct CategoryRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let icon: String
        let isDefault: Bool
        let sortOrder: Int
        let createdAt: Date

        init(_ snapshot: ImportCategorySnapshot) {
            id = snapshot.id
            name = snapshot.name
            icon = snapshot.icon
            isDefault = snapshot.isDefault
            sortOrder = snapshot.sortOrder
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportCategorySnapshot {
            ImportCategorySnapshot(
                id: id,
                hasExplicitId: true,
                name: name,
                icon: icon,
                isDefault: isDefault,
                sortOrder: sortOrder,
                createdAt: createdAt
            )
        }
    }

    nonisolated struct TransactionRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let amount: ImportDecimalString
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
        let createdAt: Date

        init(_ snapshot: ImportTransactionSnapshot) {
            id = snapshot.id
            name = snapshot.name
            amount = ImportDecimalString(snapshot.amount)
            type = snapshot.type
            category = snapshot.category
            categoryIcon = snapshot.categoryIcon
            date = snapshot.date
            isDone = snapshot.isDone
            isFixed = snapshot.isFixed
            isTransfer = snapshot.isTransfer
            transferGroupId = snapshot.transferGroupId
            notes = snapshot.notes
            recurringFrequency = snapshot.recurringFrequency
            templateId = snapshot.templateId
            accountId = snapshot.accountId
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportTransactionSnapshot {
            ImportTransactionSnapshot(
                id: id,
                hasExplicitId: true,
                name: name,
                amount: amount.value,
                type: type,
                category: category,
                categoryIcon: categoryIcon,
                date: date,
                isDone: isDone,
                isFixed: isFixed,
                isTransfer: isTransfer,
                transferGroupId: transferGroupId,
                notes: notes,
                recurringFrequency: recurringFrequency,
                templateId: templateId,
                accountId: accountId,
                accountName: nil,
                createdAt: createdAt
            )
        }

        /// Confronto usato per il caso 25 (rileva se l'utente ha modificato un movimento importato).
        func matchesCurrent(_ current: ImportTransactionSnapshot) -> Bool {
            name == current.name
                && amount.value == current.amount
                && type == current.type
                && category == current.category
                && categoryIcon == current.categoryIcon
                && abs(date.timeIntervalSince(current.date)) < 1.0
                && isDone == current.isDone
                && isFixed == current.isFixed
                && isTransfer == current.isTransfer
                && transferGroupId == current.transferGroupId
                && notes == current.notes
                && recurringFrequency == current.recurringFrequency
                && templateId == current.templateId
                && accountId == current.accountId
        }
    }

    nonisolated struct RecurringRuleRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let type: String
        let category: String
        let categoryIcon: String
        let notes: String
        let amount: ImportDecimalString
        let isFixed: Bool
        let accountId: UUID?
        let frequency: String
        let startDate: Date
        let endDate: Date?
        let exceptionsJSON: String
        let materializedThrough: Date?
        let createdAt: Date

        init(_ snapshot: ImportRecurringRuleSnapshot) {
            id = snapshot.id
            name = snapshot.name
            type = snapshot.type
            category = snapshot.category
            categoryIcon = snapshot.categoryIcon
            notes = snapshot.notes
            amount = ImportDecimalString(snapshot.amount)
            isFixed = snapshot.isFixed
            accountId = snapshot.accountId
            frequency = snapshot.frequency
            startDate = snapshot.startDate
            endDate = snapshot.endDate
            exceptionsJSON = snapshot.exceptionsJSON
            materializedThrough = snapshot.materializedThrough
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportRecurringRuleSnapshot {
            ImportRecurringRuleSnapshot(
                id: id,
                name: name,
                type: type,
                category: category,
                categoryIcon: categoryIcon,
                notes: notes,
                amount: amount.value,
                isFixed: isFixed,
                accountId: accountId,
                frequency: frequency,
                startDate: startDate,
                endDate: endDate,
                exceptionsJSON: exceptionsJSON,
                materializedThrough: materializedThrough,
                createdAt: createdAt
            )
        }
    }

    nonisolated struct BudgetRecord: Codable, Equatable, Sendable {
        let id: UUID
        let category: String
        let categoryIcon: String
        let monthlyLimit: ImportDecimalString
        let month: Int
        let year: Int
        let accountId: UUID?
        let createdAt: Date

        init(_ snapshot: ImportBudgetSnapshot) {
            id = snapshot.id
            category = snapshot.category
            categoryIcon = snapshot.categoryIcon
            monthlyLimit = ImportDecimalString(snapshot.monthlyLimit)
            month = snapshot.month
            year = snapshot.year
            accountId = snapshot.accountId
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportBudgetSnapshot {
            ImportBudgetSnapshot(
                id: id,
                category: category,
                categoryIcon: categoryIcon,
                monthlyLimit: monthlyLimit.value,
                month: month,
                year: year,
                accountId: accountId,
                accountName: nil,
                createdAt: createdAt
            )
        }
    }

    nonisolated struct GoalRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let emoji: String
        let targetAmount: ImportDecimalString
        let currentAmount: ImportDecimalString
        let deadline: Date?
        let isCompleted: Bool
        let createdAt: Date

        init(_ snapshot: ImportGoalSnapshot) {
            id = snapshot.id
            name = snapshot.name
            emoji = snapshot.emoji
            targetAmount = ImportDecimalString(snapshot.targetAmount)
            currentAmount = ImportDecimalString(snapshot.currentAmount)
            deadline = snapshot.deadline
            isCompleted = snapshot.isCompleted
            createdAt = snapshot.createdAt
        }

        var snapshot: ImportGoalSnapshot {
            ImportGoalSnapshot(
                id: id,
                name: name,
                emoji: emoji,
                targetAmount: targetAmount.value,
                currentAmount: currentAmount.value,
                deadline: deadline,
                isCompleted: isCompleted,
                createdAt: createdAt
            )
        }
    }

    /// S-88: valori precedenti di una spesa divisa aggiornata da «Aggiungi» (per l'Annulla).
    nonisolated struct SplitRecord: Codable, Equatable, Sendable {
        let id: UUID
        let expenseTransactionId: UUID
        let direction: String
        let schemaVersion: Int
        let mode: String
        let includeMe: Bool
        let participantsJSON: String
        let archivedAt: Date?
        let ruleId: UUID?
        let createdAt: Date

        init(_ snapshot: SplitSnapshot) {
            id = snapshot.id
            expenseTransactionId = snapshot.expenseTransactionId
            direction = snapshot.direction
            schemaVersion = snapshot.schemaVersion
            mode = snapshot.mode
            includeMe = snapshot.includeMe
            participantsJSON = snapshot.participantsJSON
            archivedAt = snapshot.archivedAt
            ruleId = snapshot.ruleId
            createdAt = snapshot.createdAt
        }

        var snapshot: SplitSnapshot {
            SplitSnapshot(
                id: id,
                expenseTransactionId: expenseTransactionId,
                direction: direction,
                schemaVersion: schemaVersion,
                mode: mode,
                includeMe: includeMe,
                participantsJSON: participantsJSON,
                archivedAt: archivedAt,
                ruleId: ruleId,
                createdAt: createdAt
            )
        }
    }

    let version: Int
    let id: UUID
    let mode: ImportMode
    let appliedAt: Date
    let expiresAt: Date
    let backupFileName: String
    let counts: ImportAppliedCounts

    let createdAccountIds: [UUID]
    let createdCategoryIds: [UUID]
    let createdTransactionIds: [UUID]
    let createdRecurringRuleIds: [UUID]
    let createdBudgetIds: [UUID]
    let createdGoalIds: [UUID]

    let previousAccounts: [AccountRecord]
    let previousCategories: [CategoryRecord]
    let previousTransactions: [TransactionRecord]
    let previousRecurringRules: [RecurringRuleRecord]
    let previousBudgets: [BudgetRecord]
    let previousGoals: [GoalRecord]

    /// Movimenti creati o aggiornati dall'import nello stato esatto appena scritto (per caso 25).
    let importedTransactions: [TransactionRecord]

    // S-88: campi aggiuntivi opzionali (assenti nei diari scritti prima: si leggono come vuoti).
    var createdSplitIds: [UUID]? = nil
    var createdSplitPaymentIds: [UUID]? = nil
    var previousSplits: [SplitRecord]? = nil

    func isExpired(at now: Date) -> Bool {
        now > expiresAt
    }
}

// MARK: - Import Journal Header (S-71s4)

/// Intestazione leggera del diario: basta per la riga «Annulla ultima importazione» senza decodificare
/// i movimenti (con 190k movimenti il diario completo pesa ~80 MB). Le chiavi coincidono con quelle di
/// `ImportJournal`, quindi si può decodificare anche da un diario completo senza intestazione.
nonisolated struct ImportJournalHeader: Codable, Equatable, Sendable {
    let version: Int
    let id: UUID
    let mode: ImportMode
    let appliedAt: Date
    let expiresAt: Date

    init(_ journal: ImportJournal) {
        version = journal.version
        id = journal.id
        mode = journal.mode
        appliedAt = journal.appliedAt
        expiresAt = journal.expiresAt
    }

    func isExpired(at now: Date) -> Bool {
        now > expiresAt
    }
}

// MARK: - Private Backup & Journal File Store (I7, I8, Q4, §9)

nonisolated struct ImportBackupStorage: Sendable {
    typealias DiskSpaceProvider = @Sendable (URL) throws -> Int64?

    let baseDirectory: URL
    private let diskSpaceProvider: DiskSpaceProvider

    init(
        baseDirectory: URL = ImportStorageConstants.defaultBaseDirectory,
        diskSpaceProvider: @escaping DiskSpaceProvider = ImportBackupStorage.defaultAvailableDiskSpace(at:)
    ) {
        self.baseDirectory = baseDirectory
        self.diskSpaceProvider = diskSpaceProvider
    }

    var backupsDirectory: URL {
        baseDirectory.appending(path: "backups", directoryHint: .isDirectory)
    }

    var journalURL: URL {
        baseDirectory.appending(path: "journal.json", directoryHint: .notDirectory)
    }

    /// Intestazione leggera accanto al diario (S-71s4). Assente nei diari scritti prima: viene ricreata alla prima lettura.
    var journalHeaderURL: URL {
        baseDirectory.appending(path: "journal-header.json", directoryHint: .notDirectory)
    }

    func backupURL(named fileName: String) -> URL? {
        guard !fileName.isEmpty,
              !fileName.contains("/"),
              !fileName.contains("\\"),
              !fileName.contains(".."),
              fileName.hasPrefix("backup-"),
              fileName.hasSuffix(".json") else {
            return nil
        }
        return backupsDirectory.appending(path: fileName, directoryHint: .notDirectory)
    }

    // MARK: Automatic Backup (I7, Q4, caso 27)

    func writeAutomaticBackup(data: Data, now: Date) throws -> String {
        let requiredBytes = max(
            Int64(data.count) * 2 + ImportStorageConstants.minimumBackupHeadroomBytes,
            ImportStorageConstants.minimumRequiredFreeBytes
        )
        if let available = try? diskSpaceProvider(baseDirectory), available < requiredBytes {
            Logger.persistence.error("ImportStorage: backup blocked for low disk space (requiredBytes=\(requiredBytes))")
            throw ImportApplyError.insufficientDiskSpace
        }

        do {
            try ensureProtectedDirectory(baseDirectory)
            try ensureProtectedDirectory(backupsDirectory)
        } catch {
            throw mapWriteError(error)
        }

        let millis = Int64((now.timeIntervalSince1970 * 1_000.0).rounded())
        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let fileName = "backup-\(millis)-\(suffix).json"
        let destination = backupsDirectory.appending(path: fileName, directoryHint: .notDirectory)

        do {
            try data.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try excludeFromSystemBackup(destination)
        } catch {
            throw mapWriteError(error)
        }

        Logger.persistence.info("ImportStorage: automatic backup written (bytes=\(data.count))")
        return fileName
    }

    func readBackupData(named fileName: String) throws -> Data {
        guard let url = backupURL(named: fileName),
              FileManager.default.fileExists(atPath: url.path) else {
            throw ImportApplyError.backupMissing
        }
        do {
            return try Data(contentsOf: url)
        } catch {
            throw ImportApplyError.backupMissing
        }
    }

    func removeBackup(named fileName: String) {
        guard let url = backupURL(named: fileName) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    func listBackupFileNames() -> [String] {
        backupEntries().map(\.fileName)
    }

    /// I7: mantiene gli ultimi 3 backup e cancella quelli più vecchi di 30 giorni.
    func pruneBackups(now: Date, keeping protectedFileName: String? = nil) {
        let entries = backupEntries()
        guard !entries.isEmpty else { return }

        var keptCount = 0
        var removedCount = 0
        for entry in entries {
            let isProtected = (entry.fileName == protectedFileName)
            let isExpired = now.timeIntervalSince(entry.timestamp) > ImportStorageConstants.backupRetentionInterval

            if isProtected {
                keptCount += 1
                continue
            }
            if isExpired || keptCount >= ImportStorageConstants.maxRetainedBackups {
                if (try? FileManager.default.removeItem(at: entry.url)) != nil {
                    removedCount += 1
                }
            } else {
                keptCount += 1
            }
        }
        if removedCount > 0 {
            Logger.persistence.info("ImportStorage: pruned old backups (removed=\(removedCount), kept=\(keptCount))")
        }
    }

    // MARK: Journal (I8, Q1, caso 28)

    /// Scrive diario e intestazione. Ordine: via la vecchia intestazione, poi il diario, poi la nuova intestazione,
    /// così un'interruzione a metà non lascia mai un'intestazione che descrive un altro diario.
    /// Pesante con molti movimenti: chiamarla fuori dal main thread.
    func writeJournal(_ journal: ImportJournal) throws {
        try ensureProtectedDirectory(baseDirectory)
        let data = try Self.journalEncoder().encode(journal)
        try Self.journalLock.withLock {
            removeJournalHeader()
            do {
                try data.write(to: journalURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                try excludeFromSystemBackup(journalURL)
            } catch {
                throw mapWriteError(error)
            }
            // L'intestazione è solo una scorciatoia: se non si scrive, la lettura ripiega sul diario completo.
            writeJournalHeader(ImportJournalHeader(journal))
        }
    }

    /// Pesante con molti movimenti: chiamarla fuori dal main thread.
    func loadJournal() -> ImportJournal? {
        guard FileManager.default.fileExists(atPath: journalURL.path),
              let data = try? Data(contentsOf: journalURL) else {
            return nil
        }
        return try? Self.journalDecoder().decode(ImportJournal.self, from: data)
    }

    func loadActiveJournal(now: Date) -> ImportJournal? {
        Self.journalLock.lock()
        defer { Self.journalLock.unlock() }
        guard let journal = loadJournal() else { return nil }
        if journal.isExpired(at: now) {
            clearJournal()
            return nil
        }
        return journal
    }

    /// Solo data e modalità dell'ultimo import, senza decodificare i movimenti.
    /// Diari senza intestazione (scritti prima di S-71s4): una decodifica completa, poi l'intestazione viene salvata.
    func loadJournalHeader() -> ImportJournalHeader? {
        Self.journalLock.lock()
        defer { Self.journalLock.unlock() }
        guard FileManager.default.fileExists(atPath: journalURL.path) else {
            removeJournalHeader()
            return nil
        }
        if let data = try? Data(contentsOf: journalHeaderURL),
           let header = try? Self.journalDecoder().decode(ImportJournalHeader.self, from: data) {
            return header
        }
        guard let journal = loadJournal() else { return nil }
        let header = ImportJournalHeader(journal)
        writeJournalHeader(header)
        return header
    }

    func loadActiveJournalHeader(now: Date) -> ImportJournalHeader? {
        Self.journalLock.lock()
        defer { Self.journalLock.unlock() }
        guard let header = loadJournalHeader() else { return nil }
        if header.isExpired(at: now) {
            clearJournal()
            return nil
        }
        return header
    }

    /// Diario dell'import precedente messo da parte durante un nuovo import (S-71s4).
    var parkedJournalURL: URL {
        baseDirectory.appending(path: "journal-parked.json", directoryHint: .notDirectory)
    }

    /// S-71s4: prima del salvataggio di un nuovo import il diario precedente si mette da parte. Se l'app viene
    /// chiusa tra il salvataggio e la scrittura del nuovo diario, non resta un diario che descrive un altro stato
    /// (annullare un vecchio «Sostituisci» cancellerebbe l'import appena fatto): si perde solo l'Annulla.
    func parkJournal() {
        Self.journalLock.withLock {
            removeJournalHeader()
            let fm = FileManager.default
            try? fm.removeItem(at: parkedJournalURL)
            if fm.fileExists(atPath: journalURL.path) {
                try? fm.moveItem(at: journalURL, to: parkedJournalURL)
            }
        }
    }

    /// Salvataggio fallito, nulla è cambiato: il diario precedente torna valido (l'intestazione si ricrea alla lettura).
    func restoreParkedJournal() {
        Self.journalLock.withLock {
            let fm = FileManager.default
            guard fm.fileExists(atPath: parkedJournalURL.path),
                  !fm.fileExists(atPath: journalURL.path) else { return }
            try? fm.moveItem(at: parkedJournalURL, to: journalURL)
        }
    }

    /// Salvataggio riuscito: il diario precedente non descrive più lo stato attuale.
    func discardParkedJournal() {
        Self.journalLock.withLock {
            try? FileManager.default.removeItem(at: parkedJournalURL)
        }
    }

    func clearJournal() {
        Self.journalLock.lock()
        defer { Self.journalLock.unlock() }
        removeJournalHeader()
        try? FileManager.default.removeItem(at: journalURL)
    }

    /// Collaudo S-71s4: una lettura in background che ricrea l'intestazione da un diario vecchio non deve
    /// sovrascrivere quella di un diario appena scritto (né una scadenza vecchia cancellare il diario nuovo).
    /// Ricorsivo perché le letture «Active» chiamano `clearJournal()`.
    private static let journalLock = NSRecursiveLock()

    private func writeJournalHeader(_ header: ImportJournalHeader) {
        do {
            let data = try Self.journalEncoder().encode(header)
            try data.write(to: journalHeaderURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try excludeFromSystemBackup(journalHeaderURL)
        } catch {
            removeJournalHeader()
            Logger.persistence.error("ImportStorage: journal header write failed")
        }
    }

    private func removeJournalHeader() {
        try? FileManager.default.removeItem(at: journalHeaderURL)
    }

    private static func journalEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func journalDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: Helpers

    private struct BackupEntry {
        let url: URL
        let fileName: String
        let timestamp: Date
    }

    private func backupEntries() -> [BackupEntry] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: backupsDirectory,
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url -> BackupEntry? in
            let name = url.lastPathComponent
            guard name.hasPrefix("backup-"), name.hasSuffix(".json") else { return nil }
            let timestamp = Self.parseBackupTimestamp(fileName: name)
                ?? (try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey]))
                    .flatMap { $0.creationDate ?? $0.contentModificationDate }
                ?? Date.distantPast
            return BackupEntry(url: url, fileName: name, timestamp: timestamp)
        }.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp > rhs.timestamp
            }
            return lhs.fileName > rhs.fileName
        }
    }

    private static func parseBackupTimestamp(fileName: String) -> Date? {
        // Format: backup-<epochMillis>-<suffix>.json
        guard fileName.hasPrefix("backup-"), fileName.hasSuffix(".json") else { return nil }
        let body = fileName.dropFirst("backup-".count).dropLast(".json".count)
        let millisToken = body.split(separator: "-", maxSplits: 1).first ?? body
        guard let millis = Int64(millisToken) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(millis) / 1_000.0)
    }

    private func ensureProtectedDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        try excludeFromSystemBackup(url)
    }

    private func excludeFromSystemBackup(_ url: URL) throws {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutableURL.setResourceValues(values)
    }

    private func mapWriteError(_ error: Error) -> ImportApplyError {
        if let cocoa = error as? CocoaError, cocoa.code == .fileWriteOutOfSpace {
            return .insufficientDiskSpace
        }
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOSPC) {
            return .insufficientDiskSpace
        }
        if nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.fileWriteOutOfSpace.rawValue {
            return .insufficientDiskSpace
        }
        return .backupWriteFailed
    }

    static func defaultAvailableDiskSpace(at url: URL) throws -> Int64? {
        var probe = url
        let fm = FileManager.default
        while !fm.fileExists(atPath: probe.path) {
            let parent = probe.deletingLastPathComponent()
            if parent.path == probe.path { break }
            probe = parent
        }
        let values = try probe.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ])
        if let important = values.volumeAvailableCapacityForImportantUsage {
            return important
        }
        if let standard = values.volumeAvailableCapacity {
            return Int64(standard)
        }
        return nil
    }
}
