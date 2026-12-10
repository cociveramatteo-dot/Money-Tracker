import CryptoKit
import Foundation

// MARK: - Shared Pure Helpers (Deterministic UUID & Normalization)

nonisolated enum ImportDeterministicUUID {
    static func make(namespace: String, seed: String) -> UUID {
        let input = Data((namespace + ":" + seed).utf8)
        let digest = Array(SHA256.hash(data: input))
        var bytes = Array(digest.prefix(16))
        // RFC 4122 version 5 & variant 10xx bits
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}

nonisolated enum ImportTextNormalizer {
    static func normalizeKey(_ raw: String) -> String {
        let collapsed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return collapsed.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
    }

    static func truncate(_ raw: String, limit: Int) -> String {
        guard raw.count > limit else { return raw }
        return String(raw.prefix(limit))
    }
}

// MARK: - ImportReader (§4, §5, §8, §9)

nonisolated enum ImportReader {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let iso8601FormatterLock = NSLock()
    nonisolated(unsafe) private static let iso8601DateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
    nonisolated(unsafe) private static let iso8601FractionalDateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let knownRootKeys: Set<String> = [
        "formatVersion", "app", "platform", "exportedAt", "userEmail", "currencyCode",
        "accounts", "categories", "transactions", "recurringRules", "budgets", "goals",
        "splits", "splitPayments"
    ]

    private static let attachmentFeatureKeys: Set<String> = [
        "attachments", "archiveItems"
    ]

    /// Default category canonical Italian name -> SF Symbol icon (matches Category.defaults).
    static let defaultCategoryIcons: [String: String] = [
        "Cibo": "fork.knife",
        "Trasporti": "car.fill",
        "Svago": "gamecontroller.fill",
        "Shopping": "bag.fill",
        "Salute": "heart.fill",
        "Casa": "house.fill",
        "Abbonamenti": "repeat.circle.fill",
        "Lavoro": "briefcase.fill",
        "Istruzione": "book.fill",
        "Viaggi": "airplane",
        "Regali": "gift.fill",
        "Risparmio": "banknote",
        "Giroconto": "arrow.left.arrow.right",
        "Altro": "tray.fill",
        "Rettifica saldo": "arrow.triangle.2.circlepath"
    ]

    // MARK: Public Entry Points

    /// Legge e valida un file fuori dal main thread (§5).
    static func readAsync(
        data: Data,
        timeZone: TimeZone = .current,
        maxBytes: Int = ImportLimits.maxFileBytes
    ) async throws -> ImportFile {
        try await Task.detached(priority: .userInitiated) {
            try read(data: data, timeZone: timeZone, maxBytes: maxBytes)
        }.value
    }

    /// Solo per il CSV (mai per il JSON, che per specifica è UTF-8): se il file non è UTF-8 e non è binario
    /// (nessun byte NUL), lo legge come Windows-1252. Un byte non definito in quella codifica lo rifiuta.
    private static func legacyCSVText(_ data: Data) -> String? {
        guard !data.contains(0x00) else { return nil }
        guard let first = data.first(where: { $0 != 0x20 && $0 != 0x09 && $0 != 0x0A && $0 != 0x0D }),
              first != UInt8(ascii: "{"), first != UInt8(ascii: "[") else { return nil }
        return String(data: data, encoding: .windowsCP1252)
    }

    /// Lettore puro sincrono: riconosce formato (v2, v1, CSV 7 lingue), valida riga per riga.
    /// `maxBytes` ed `enforceRowLimits`: limiti dei file scelti dall'utente; l'Annulla li toglie per il backup automatico,
    /// scritto dall'app stessa (un Sostituisci su 50.000 movimenti produce 50.001 righe: senza questo l'Annulla falliva).
    static func read(
        data: Data,
        timeZone: TimeZone = .current,
        maxBytes: Int = ImportLimits.maxFileBytes,
        enforceRowLimits: Bool = true
    ) throws -> ImportFile {
        if data.count > maxBytes {
            throw ImportReadError.fileTooLarge(bytes: data.count, limit: maxBytes)
        }
        guard !data.isEmpty else {
            throw ImportReadError.emptyFile
        }

        // Strip UTF-8 BOM if present
        let cleanData: Data
        if data.count >= 3, data[0] == 0xEF, data[1] == 0xBB, data[2] == 0xBF {
            cleanData = data.dropFirst(3)
        } else {
            cleanData = data
        }

        let text: String
        if let utf8 = String(data: cleanData, encoding: .utf8) {
            text = utf8
        } else if let legacy = legacyCSVText(cleanData) {
            // QA-002: il CSV salvato da Excel su Windows è in Windows-1252.
            text = legacy
        } else {
            throw ImportReadError.unreadableEncoding
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ImportReadError.emptyFile
        }

        if let first = trimmed.first, first == "{" || first == "[" {
            let rootValue = try ExactJSONParser.parse(cleanData)
            guard let root = rootValue.objectValue else {
                throw ImportReadError.unrecognizedFormat
            }
            return try readJSON(root: root, enforceRowLimits: enforceRowLimits)
        } else {
            return try readCSV(text: text, timeZone: timeZone)
        }
    }

    // MARK: - JSON v2 & v1

    private static func readJSON(root: [String: ExactJSONValue], enforceRowLimits: Bool = true) throws -> ImportFile {
        let format: ImportFormat
        let formatVersion: Int?

        if let versionVal = root["formatVersion"], !versionVal.isNull {
            guard let v = versionVal.intValue else {
                throw ImportReadError.unrecognizedFormat
            }
            if v > ImportLimits.currentFormatVersion {
                throw ImportReadError.unsupportedFutureVersion(version: v)
            } else if v == ImportLimits.currentFormatVersion {
                format = .backupV2
                formatVersion = v
            } else if v == 1 {
                format = .legacyV1
                formatVersion = v
            } else {
                throw ImportReadError.unrecognizedFormat
            }
        } else {
            // §5: JSON con exportedAt + transactions senza formatVersion → v1
            guard root["exportedAt"] != nil, root["transactions"] != nil else {
                throw ImportReadError.unrecognizedFormat
            }
            format = .legacyV1
            formatVersion = nil
        }

        // Check total row count before processing (case 11)
        let rawAccounts = root["accounts"]?.arrayValue ?? []
        let rawCategories = root["categories"]?.arrayValue ?? []
        let rawTransactions = root["transactions"]?.arrayValue ?? []
        let rawRules = root["recurringRules"]?.arrayValue ?? []
        let rawBudgets = root["budgets"]?.arrayValue ?? []
        let rawGoals = root["goals"]?.arrayValue ?? []
        // S-88: spese divise (backup v2, chiavi opzionali). Un v1 non le ha: se ci fossero, si leggono uguale.
        let rawSplits = root["splits"]?.arrayValue ?? []
        let rawSplitPayments = root["splitPayments"]?.arrayValue ?? []

        // If any known collection key is present and neither null nor array, format is malformed
        for key in ["accounts", "categories", "transactions", "recurringRules", "budgets", "goals", "splits", "splitPayments"] {
            if let v = root[key], !v.isNull, v.arrayValue == nil {
                throw ImportReadError.malformedJSON
            }
        }

        let totalRows = rawAccounts.count + rawCategories.count + rawTransactions.count
            + rawRules.count + rawBudgets.count + rawGoals.count
        if enforceRowLimits, totalRows > ImportLimits.maxTotalRows {
            throw ImportReadError.tooManyRows(rows: totalRows, limit: ImportLimits.maxTotalRows)
        }
        // S-88c: le spese divise hanno un tetto loro, così non tolgono posto ai movimenti.
        let splitRows = rawSplits.count + rawSplitPayments.count
        if enforceRowLimits, splitRows > ImportLimits.maxSplitRows {
            throw ImportReadError.tooManyRows(rows: splitRows, limit: ImportLimits.maxSplitRows)
        }

        var warnings: [ImportWarning] = []
        if format == .legacyV1 {
            warnings.append(.legacyFormatIncomplete)
        }

        // Future feature keys & attachments warnings (cases 29 & 30)
        let unknownKeys = root.keys
            .filter { !knownRootKeys.contains($0) && (root[$0]?.isNonEmptyCollection == true) }
            .sorted()
        if !unknownKeys.isEmpty {
            warnings.append(.unknownFutureFeaturesPresent(keys: unknownKeys))
            if unknownKeys.contains(where: { attachmentFeatureKeys.contains($0) }) {
                warnings.append(.attachmentsNotIncluded)
            }
        }

        let exportedAt = root["exportedAt"].flatMap(parseISO8601Date)
        let fallbackCreatedAt = exportedAt ?? ImportLimits.minDate
        let userEmail = root["userEmail"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        let currencyCode = root["currencyCode"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        let platform = root["platform"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)

        var invalidRows: [ImportInvalidRow] = []

        // Parse accounts
        var accounts: [ImportAccountSnapshot] = []
        var seenAccountIds: Set<UUID> = []
        for (i, item) in rawAccounts.enumerated() {
            switch parseAccount(item, index: i, fallbackDate: fallbackCreatedAt, seenIds: &seenAccountIds) {
            case .success(let acc): accounts.append(acc)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .account, index: i, reason: reason))
            }
        }

        // Parse categories
        var categories: [ImportCategorySnapshot] = []
        var seenCategoryIds: Set<UUID> = []
        for (i, item) in rawCategories.enumerated() {
            switch parseCategory(item, index: i, fallbackDate: fallbackCreatedAt, seenIds: &seenCategoryIds) {
            case .success(let cat): categories.append(cat)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .category, index: i, reason: reason))
            }
        }

        // Parse transactions
        var transactions: [ImportTransactionSnapshot] = []
        var seenTxIds: Set<UUID> = []
        for (i, item) in rawTransactions.enumerated() {
            switch parseTransaction(item, fallbackDate: fallbackCreatedAt, seenIds: &seenTxIds) {
            case .success(let tx): transactions.append(tx)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .transaction, index: i, reason: reason))
            }
        }

        // Parse recurring rules
        var recurringRules: [ImportRecurringRuleSnapshot] = []
        var seenRuleIds: Set<UUID> = []
        for (i, item) in rawRules.enumerated() {
            switch parseRecurringRule(item, fallbackDate: fallbackCreatedAt, seenIds: &seenRuleIds) {
            case .success(let rule): recurringRules.append(rule)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .recurringRule, index: i, reason: reason))
            }
        }

        // Parse budgets
        var budgets: [ImportBudgetSnapshot] = []
        var seenBudgetIds: Set<UUID> = []
        for (i, item) in rawBudgets.enumerated() {
            switch parseBudget(item, fallbackDate: fallbackCreatedAt, seenIds: &seenBudgetIds) {
            case .success(let budget): budgets.append(budget)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .budget, index: i, reason: reason))
            }
        }

        // Parse goals
        var goals: [ImportGoalSnapshot] = []
        var seenGoalIds: Set<UUID> = []
        for (i, item) in rawGoals.enumerated() {
            switch parseGoal(item, fallbackDate: fallbackCreatedAt, seenIds: &seenGoalIds) {
            case .success(let goal): goals.append(goal)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .goal, index: i, reason: reason))
            }
        }

        // S-88: spese divise e incassi, con le regole che la sync usa per accettare una riga.
        var splits: [SplitSnapshot] = []
        var seenSplitIds: Set<UUID> = []
        for (i, item) in rawSplits.enumerated() {
            switch parseSplit(item, fallbackDate: fallbackCreatedAt, seenIds: &seenSplitIds) {
            case .success(let split): splits.append(split)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .split, index: i, reason: reason))
            }
        }

        var splitPayments: [SplitPaymentSnapshot] = []
        var seenPaymentIds: Set<UUID> = []
        for (i, item) in rawSplitPayments.enumerated() {
            switch parseSplitPayment(item, fallbackDate: fallbackCreatedAt, seenIds: &seenPaymentIds) {
            case .success(let payment): splitPayments.append(payment)
            case .failure(let reason): invalidRows.append(ImportInvalidRow(entity: .splitPayment, index: i, reason: reason))
            }
        }

        return ImportFile(
            format: format,
            formatVersion: formatVersion,
            platform: platform?.isEmpty == true ? nil : platform,
            exportedAt: exportedAt,
            userEmail: userEmail?.isEmpty == true ? nil : userEmail,
            currencyCode: currencyCode?.isEmpty == true ? nil : currencyCode,
            accounts: accounts,
            categories: categories,
            transactions: transactions,
            recurringRules: recurringRules,
            budgets: budgets,
            goals: goals,
            invalidRows: invalidRows,
            warnings: warnings,
            splits: splits,
            splitPayments: splitPayments
        )
    }

    // MARK: - JSON Entity Parsers

    private static func parseAccount(
        _ value: ExactJSONValue,
        index: Int,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportAccountSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawName = obj["name"]?.stringValue else { return .failure(.missingName) }
        let name = ImportTextNormalizer.truncate(rawName.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !name.isEmpty else { return .failure(.missingName) }

        guard let type = obj["type"]?.stringValue, ImportLimits.validAccountTypes.contains(type) else {
            return .failure(.invalidAccountType)
        }
        guard let initialBalance = parseDecimal(obj["initialBalance"]),
              initialBalance >= -ImportLimits.maxAmount,
              initialBalance <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }

        let createdAt: Date
        if let rawDate = obj["createdAt"], !rawDate.isNull {
            guard let parsed = parseISO8601Date(rawDate) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        let colorHex = ImportTextNormalizer.truncate(
            obj["colorHex"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "000000",
            limit: 16
        )
        let isArchived = obj["isArchived"]?.boolValue ?? false
        let isExcludedFromTotal = obj["isExcludedFromTotal"]?.boolValue ?? false
        let sortOrder = obj["sortOrder"]?.intValue ?? index

        return .success(ImportAccountSnapshot(
            id: id,
            hasExplicitId: true,
            name: name,
            type: type,
            initialBalance: initialBalance,
            colorHex: colorHex.isEmpty ? "000000" : colorHex,
            isArchived: isArchived,
            isExcludedFromTotal: isExcludedFromTotal,
            sortOrder: sortOrder,
            createdAt: createdAt
        ))
    }

    private static func parseCategory(
        _ value: ExactJSONValue,
        index: Int,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportCategorySnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawName = obj["name"]?.stringValue else { return .failure(.missingName) }
        let name = ImportTextNormalizer.truncate(rawName.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !name.isEmpty else { return .failure(.missingName) }

        let iconRaw = obj["icon"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let icon = iconRaw.isEmpty ? (defaultCategoryIcons[name] ?? "circle.dotted") : ImportTextNormalizer.truncate(iconRaw, limit: 64)
        let isDefault = obj["isDefault"]?.boolValue ?? false
        let sortOrder = obj["sortOrder"]?.intValue ?? index

        let createdAt: Date
        if let rawDate = obj["createdAt"], !rawDate.isNull {
            guard let parsed = parseISO8601Date(rawDate) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        return .success(ImportCategorySnapshot(
            id: id,
            hasExplicitId: true,
            name: name,
            icon: icon,
            isDefault: isDefault,
            sortOrder: sortOrder,
            createdAt: createdAt
        ))
    }

    private static func parseTransaction(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportTransactionSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawName = obj["name"]?.stringValue else { return .failure(.missingName) }
        let name = ImportTextNormalizer.truncate(rawName.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !name.isEmpty else { return .failure(.missingName) }

        guard let amount = parseDecimal(obj["amount"]),
              amount >= ImportLimits.minPositiveAmount,
              amount <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }

        guard let type = obj["type"]?.stringValue, ImportLimits.validTransactionTypes.contains(type) else {
            return .failure(.invalidType)
        }

        guard let dateVal = obj["date"], let date = parseISO8601Date(dateVal) else {
            return .failure(.invalidDate)
        }

        let createdAt: Date
        if let rawCreated = obj["createdAt"], !rawCreated.isNull {
            guard let parsed = parseISO8601Date(rawCreated) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        let rawCat = obj["category"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let category = rawCat.isEmpty ? "Altro" : ImportTextNormalizer.truncate(rawCat, limit: ImportLimits.maxNameLength)
        let rawIcon = obj["categoryIcon"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let categoryIcon = rawIcon.isEmpty ? (defaultCategoryIcons[category] ?? "circle.dotted") : ImportTextNormalizer.truncate(rawIcon, limit: 64)

        let notes = ImportTextNormalizer.truncate(obj["notes"]?.stringValue ?? "", limit: ImportLimits.maxNotesLength)
        let isDone = obj["isDone"]?.boolValue ?? true
        let isFixed = obj["isFixed"]?.boolValue ?? false
        let isTransfer = obj["isTransfer"]?.boolValue ?? false

        let rawTransferGroup = obj["transferGroupId"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let transferGroupId: String
        if rawTransferGroup.isEmpty {
            transferGroupId = ""
        } else if let gId = UUID(uuidString: rawTransferGroup) {
            transferGroupId = gId.uuidString
        } else {
            return .failure(.invalidId)
        }

        let recurringFrequency = obj["recurringFrequency"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !recurringFrequency.isEmpty && !ImportLimits.validFrequencies.contains(recurringFrequency) {
            return .failure(.invalidFrequency)
        }

        let rawTemplate = obj["templateId"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let templateId: String
        if rawTemplate.isEmpty {
            templateId = ""
        } else if let tId = UUID(uuidString: rawTemplate) {
            templateId = tId.uuidString
        } else {
            return .failure(.invalidId)
        }

        var accountId: UUID? = nil
        if let rawAccId = obj["accountId"], !rawAccId.isNull {
            guard let str = rawAccId.stringValue else { return .failure(.invalidId) }
            let trimmedId = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedId.isEmpty {
                guard let parsed = UUID(uuidString: trimmedId) else { return .failure(.invalidId) }
                accountId = parsed
            }
        }

        let accountNameRaw = obj["accountName"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        let accountName = accountNameRaw.flatMap { $0.isEmpty ? nil : ImportTextNormalizer.truncate($0, limit: ImportLimits.maxNameLength) }

        return .success(ImportTransactionSnapshot(
            id: id,
            hasExplicitId: true,
            name: name,
            amount: amount,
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
            accountName: accountName,
            createdAt: createdAt
        ))
    }

    private static func parseRecurringRule(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportRecurringRuleSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawName = obj["name"]?.stringValue else { return .failure(.missingName) }
        let name = ImportTextNormalizer.truncate(rawName.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !name.isEmpty else { return .failure(.missingName) }

        guard let amount = parseDecimal(obj["amount"]),
              amount >= ImportLimits.minPositiveAmount,
              amount <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }
        guard let type = obj["type"]?.stringValue, ImportLimits.validTransactionTypes.contains(type) else {
            return .failure(.invalidType)
        }
        guard let frequency = obj["frequency"]?.stringValue, ImportLimits.validFrequencies.contains(frequency) else {
            return .failure(.invalidFrequency)
        }
        guard let rawStart = obj["startDate"], let startDate = parseISO8601Date(rawStart) else {
            return .failure(.invalidDate)
        }

        let endDate: Date?
        if let rawEnd = obj["endDate"], !rawEnd.isNull {
            guard let parsed = parseISO8601Date(rawEnd) else { return .failure(.invalidDate) }
            endDate = parsed
        } else {
            endDate = nil
        }

        let materializedThrough: Date?
        if let rawMat = obj["materializedThrough"], !rawMat.isNull {
            guard let parsed = parseISO8601Date(rawMat) else { return .failure(.invalidDate) }
            materializedThrough = parsed
        } else {
            materializedThrough = nil
        }

        let createdAt: Date
        if let rawCreated = obj["createdAt"], !rawCreated.isNull {
            guard let parsed = parseISO8601Date(rawCreated) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        var accountId: UUID? = nil
        if let rawAccId = obj["accountId"], !rawAccId.isNull {
            guard let str = rawAccId.stringValue else { return .failure(.invalidId) }
            let trimmedId = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedId.isEmpty {
                guard let parsed = UUID(uuidString: trimmedId) else { return .failure(.invalidId) }
                accountId = parsed
            }
        }

        let rawCat = obj["category"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let category = rawCat.isEmpty ? "Altro" : ImportTextNormalizer.truncate(rawCat, limit: ImportLimits.maxNameLength)
        let rawIcon = obj["categoryIcon"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let categoryIcon = rawIcon.isEmpty ? (defaultCategoryIcons[category] ?? "circle.dotted") : ImportTextNormalizer.truncate(rawIcon, limit: 64)
        let notes = ImportTextNormalizer.truncate(obj["notes"]?.stringValue ?? "", limit: ImportLimits.maxNotesLength)
        let isFixed = obj["isFixed"]?.boolValue ?? false
        let exceptionsJSON = obj["exceptionsJSON"]?.stringValue ?? "{}"

        return .success(ImportRecurringRuleSnapshot(
            id: id,
            name: name,
            type: type,
            category: category,
            categoryIcon: categoryIcon,
            notes: notes,
            amount: amount,
            isFixed: isFixed,
            accountId: accountId,
            frequency: frequency,
            startDate: startDate,
            endDate: endDate,
            exceptionsJSON: exceptionsJSON,
            materializedThrough: materializedThrough,
            createdAt: createdAt
        ))
    }

    private static func parseBudget(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportBudgetSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawCat = obj["category"]?.stringValue else { return .failure(.missingName) }
        let category = ImportTextNormalizer.truncate(rawCat.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !category.isEmpty else { return .failure(.missingName) }

        guard let monthlyLimit = parseDecimal(obj["monthlyLimit"]),
              monthlyLimit >= ImportLimits.minPositiveAmount,
              monthlyLimit <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }
        guard let month = obj["month"]?.intValue, (1...12).contains(month),
              let year = obj["year"]?.intValue, (ImportLimits.minYear...ImportLimits.maxYear).contains(year) else {
            return .failure(.invalidMonthOrYear)
        }

        let createdAt: Date
        if let rawCreated = obj["createdAt"], !rawCreated.isNull {
            guard let parsed = parseISO8601Date(rawCreated) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        var accountId: UUID? = nil
        if let rawAccId = obj["accountId"], !rawAccId.isNull {
            guard let str = rawAccId.stringValue else { return .failure(.invalidId) }
            let trimmedId = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedId.isEmpty {
                guard let parsed = UUID(uuidString: trimmedId) else { return .failure(.invalidId) }
                accountId = parsed
            }
        }
        let accountNameRaw = obj["accountName"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        let accountName = accountNameRaw.flatMap { $0.isEmpty ? nil : ImportTextNormalizer.truncate($0, limit: ImportLimits.maxNameLength) }

        let rawIcon = obj["categoryIcon"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let categoryIcon = rawIcon.isEmpty ? (defaultCategoryIcons[category] ?? "circle.dotted") : ImportTextNormalizer.truncate(rawIcon, limit: 64)

        return .success(ImportBudgetSnapshot(
            id: id,
            category: category,
            categoryIcon: categoryIcon,
            monthlyLimit: monthlyLimit,
            month: month,
            year: year,
            accountId: accountId,
            accountName: accountName,
            createdAt: createdAt
        ))
    }

    private static func parseGoal(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<ImportGoalSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let idStr = obj["id"]?.stringValue, let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespaces)) else {
            return .failure(.invalidId)
        }
        guard seenIds.insert(id).inserted else {
            return .failure(.duplicateIdInFile)
        }
        guard let rawName = obj["name"]?.stringValue else { return .failure(.missingName) }
        let name = ImportTextNormalizer.truncate(rawName.trimmingCharacters(in: .whitespacesAndNewlines), limit: ImportLimits.maxNameLength)
        guard !name.isEmpty else { return .failure(.missingName) }

        guard let targetAmount = parseDecimal(obj["targetAmount"]),
              targetAmount >= ImportLimits.minPositiveAmount,
              targetAmount <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }
        guard let currentAmount = parseDecimal(obj["currentAmount"]),
              currentAmount >= 0,
              currentAmount <= ImportLimits.maxAmount else {
            return .failure(.invalidAmount)
        }

        let deadline: Date?
        if let rawDeadline = obj["deadline"], !rawDeadline.isNull {
            guard let parsed = parseISO8601Date(rawDeadline) else { return .failure(.invalidDate) }
            deadline = parsed
        } else {
            deadline = nil
        }

        let createdAt: Date
        if let rawCreated = obj["createdAt"], !rawCreated.isNull {
            guard let parsed = parseISO8601Date(rawCreated) else { return .failure(.invalidDate) }
            createdAt = parsed
        } else {
            createdAt = fallbackDate
        }

        let rawEmoji = obj["emoji"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let emoji = rawEmoji.isEmpty ? "target" : ImportTextNormalizer.truncate(rawEmoji, limit: 32)
        let isCompleted = obj["isCompleted"]?.boolValue ?? false

        return .success(ImportGoalSnapshot(
            id: id,
            name: name,
            emoji: emoji,
            targetAmount: targetAmount,
            currentAmount: currentAmount,
            deadline: deadline,
            isCompleted: isCompleted,
            createdAt: createdAt
        ))
    }

    // MARK: - Spese divise (S-88): controlli di forma e limiti di SplitLimits (partecipanti ≤ 64 KiB,
    // nomi ≤ 40 caratteri, importi entro maxAmount, almeno 0,000001, al massimo 38 cifre significative)

    private static func parseUUID(_ value: ExactJSONValue?) -> UUID? {
        guard let raw = value?.stringValue else { return nil }
        return UUID(uuidString: raw.trimmingCharacters(in: .whitespaces))
    }

    /// Data facoltativa: assente o null → `nil`; presente ma non valida → errore.
    private static func parseOptionalDate(_ value: ExactJSONValue?) -> Result<Date?, ImportInvalidRow.Reason> {
        guard let value, !value.isNull else { return .success(nil) }
        guard let date = parseISO8601Date(value) else { return .failure(.invalidDate) }
        return .success(date)
    }

    private static func parseSplit(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<SplitSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let id = parseUUID(obj["id"]) else { return .failure(.invalidId) }
        guard seenIds.insert(id).inserted else { return .failure(.duplicateIdInFile) }
        guard let expenseId = parseUUID(obj["expenseTransactionId"]) else { return .failure(.invalidId) }
        guard obj["direction"]?.stringValue == SplitLimits.creditDirection,
              obj["schemaVersion"]?.intValue == SplitLimits.supportedSchemaVersion,
              let mode = obj["mode"]?.stringValue,
              mode == SplitLimits.modeEqual || mode == SplitLimits.modeCustom else {
            return .failure(.invalidFields)
        }
        let includeMe: Bool
        if let raw = obj["includeMe"], !raw.isNull {
            guard let flag = raw.boolValue else { return .failure(.invalidFields) }
            includeMe = flag
        } else {
            includeMe = true
        }

        // Partecipanti leggibili → codifica SOLO con `SplitParticipantCodec.encode`; JSON grezzo → copiato così com'è.
        let participantsJSON: String
        if let rawParticipants = obj["participants"], !rawParticipants.isNull {
            guard let participants = parseParticipants(rawParticipants) else { return .failure(.invalidFields) }
            participantsJSON = SplitParticipantCodec.encode(participants)
        } else if let raw = obj["participantsJSON"]?.stringValue {
            participantsJSON = raw
        } else {
            return .failure(.invalidFields)
        }
        guard participantsJSON.utf8.count <= SplitLimits.maxParticipantsJSONBytes else { return .failure(.invalidFields) }

        let archivedAt: Date?
        switch parseOptionalDate(obj["archivedAt"]) {
        case .success(let date): archivedAt = date
        case .failure(let reason): return .failure(reason)
        }
        let ruleId: UUID?
        if let raw = obj["ruleId"], !raw.isNull {
            guard let parsed = parseUUID(raw) else { return .failure(.invalidId) }
            ruleId = parsed
        } else {
            ruleId = nil
        }
        let createdAt: Date
        switch parseOptionalDate(obj["createdAt"]) {
        case .success(let date): createdAt = date ?? fallbackDate
        case .failure(let reason): return .failure(reason)
        }

        return .success(SplitSnapshot(
            id: id,
            expenseTransactionId: expenseId,
            direction: SplitLimits.creditDirection,
            schemaVersion: SplitLimits.supportedSchemaVersion,
            mode: mode,
            includeMe: includeMe,
            participantsJSON: participantsJSON,
            archivedAt: archivedAt,
            ruleId: ruleId,
            createdAt: createdAt
        ))
    }

    private static func parseParticipants(_ value: ExactJSONValue) -> [SplitParticipantSnapshot]? {
        guard let items = value.arrayValue, items.count <= SplitLimits.maxParticipants else { return nil }
        var result: [SplitParticipantSnapshot] = []
        result.reserveCapacity(items.count)
        for item in items {
            guard let obj = item.objectValue,
                  let id = parseUUID(obj["id"]),
                  let order = obj["order"]?.intValue else {
                return nil
            }
            let name: String
            if let raw = obj["name"], !raw.isNull {
                guard let text = raw.stringValue else { return nil }
                name = String(text.prefix(SplitLimits.maxParticipantNameLength)) // come l'editor
            } else {
                name = ""
            }
            let owed: Decimal?
            if let raw = obj["owed"], !raw.isNull {
                guard let parsed = parseSplitAmount(raw) else { return nil }
                owed = parsed
            } else {
                owed = nil
            }
            let settledAt: Date?
            switch parseOptionalDate(obj["settledAt"]) {
            case .success(let date): settledAt = date
            case .failure: return nil
            }
            result.append(SplitParticipantSnapshot(id: id, name: name, owed: owed, settledAt: settledAt, order: order))
        }
        return result
    }

    private static func parseSplitPayment(
        _ value: ExactJSONValue,
        fallbackDate: Date,
        seenIds: inout Set<UUID>
    ) -> Result<SplitPaymentSnapshot, ImportInvalidRow.Reason> {
        guard let obj = value.objectValue else { return .failure(.invalidFields) }
        guard let id = parseUUID(obj["id"]) else { return .failure(.invalidId) }
        guard seenIds.insert(id).inserted else { return .failure(.duplicateIdInFile) }
        guard let splitId = parseUUID(obj["splitId"]) else { return .failure(.invalidId) }
        let participantId: UUID?
        if let raw = obj["participantId"], !raw.isNull {
            guard let parsed = parseUUID(raw) else { return .failure(.invalidId) }
            participantId = parsed
        } else {
            participantId = nil
        }
        guard let kind = obj["kind"]?.stringValue,
              kind == SplitLimits.paymentKindMoney || kind == SplitLimits.paymentKindOffset else {
            return .failure(.invalidFields)
        }
        let transactionId: UUID?
        if let raw = obj["transactionId"], !raw.isNull {
            guard let parsed = parseUUID(raw) else { return .failure(.invalidId) }
            transactionId = parsed
        } else {
            transactionId = nil
        }
        // «money» richiede il movimento di rimborso, «offset» non deve averlo.
        guard (kind == SplitLimits.paymentKindMoney) == (transactionId != nil) else { return .failure(.invalidFields) }
        guard let amount = parseSplitAmount(obj["amount"]), abs(amount) <= SplitLimits.maxAmount else {
            return .failure(.invalidAmount)
        }
        guard let dateValue = obj["date"], let date = parseISO8601Date(dateValue) else { return .failure(.invalidDate) }
        let createdAt: Date
        switch parseOptionalDate(obj["createdAt"]) {
        case .success(let parsed): createdAt = parsed ?? fallbackDate
        case .failure(let reason): return .failure(reason)
        }
        return .success(SplitPaymentSnapshot(
            id: id,
            splitId: splitId,
            participantId: participantId,
            kind: kind,
            amount: amount,
            transactionId: transactionId,
            date: date,
            createdAt: createdAt
        ))
    }

    // MARK: - Exact Decimal & Date Parsing (No Double!)

    static func parseDecimal(_ value: ExactJSONValue?) -> Decimal? {
        guard let value else { return nil }
        let raw: String
        switch value {
        case .number(let lexeme):
            raw = lexeme
        case .string(let s):
            raw = s.trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            return nil
        }
        guard !raw.isEmpty else { return nil }
        // Accept strict JSON numeric grammar (optional sign, digits, optional frac/exp)
        guard matchesNumericPattern(raw) else { return nil }
        guard let dec = Decimal(string: raw, locale: posixLocale), !dec.isNaN else {
            return nil
        }
        return dec
    }

    private static let minSplitAmount = Decimal(string: "0.000001", locale: posixLocale) ?? 0
    private static let maxSplitSignificantDigits = 38

    /// Importo di una spesa divisa con le stesse regole di Android (parità dei backup): rifiuta i valori diversi da
    /// zero sotto 0,000001 (anche quelli che `Decimal` arrotonda a zero) e quelli con più di 38 cifre significative.
    static func parseSplitAmount(_ value: ExactJSONValue?) -> Decimal? {
        guard let dec = parseDecimal(value), let value else { return nil }
        let raw: String
        switch value {
        case .number(let lexeme): raw = lexeme
        case .string(let s): raw = s.trimmingCharacters(in: .whitespacesAndNewlines)
        default: return nil
        }
        let mantissa = raw.prefix { $0 != "e" && $0 != "E" }
        let digits = mantissa.filter { $0.isASCII && $0.isNumber }
        let significant = digits.drop { $0 == "0" }.reversed().drop { $0 == "0" }
        guard significant.count <= maxSplitSignificantDigits else { return nil }
        if significant.isEmpty { return dec }
        guard !dec.isZero, abs(dec) >= minSplitAmount else { return nil }
        return dec
    }

    private static func matchesNumericPattern(_ raw: String) -> Bool {
        let range = raw.range(
            of: #"^[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"#,
            options: .regularExpression
        )
        return range == raw.startIndex..<raw.endIndex
    }

    private static func parseISO8601Date(_ value: ExactJSONValue) -> Date? {
        guard let raw = value.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let parsedDate: Date?
        if let fast = parseStrictInternetDate(raw) {
            parsedDate = fast
        } else {
            iso8601FormatterLock.lock()
            parsedDate = iso8601DateFormatter.date(from: raw)
                ?? iso8601FractionalDateFormatter.date(from: raw)
            iso8601FormatterLock.unlock()
        }

        guard let date = parsedDate else {
            return nil
        }
        guard date >= ImportLimits.minDate, date <= ImportLimits.maxDate else {
            return nil
        }
        return date
    }

    /// S-71s1b: percorso veloce per la forma scritta dagli export (`2016-01-01T00:00:00Z` o `…+01:00`),
    /// molto più rapido di `ISO8601DateFormatter` (~90 µs a data). Accetta solo campi validi, anni 1900–2199,
    /// secondi 0–59 e niente frazioni: tutto il resto ripiega sui formatter, così il risultato non cambia.
    static func parseStrictInternetDate(_ raw: String) -> Date? {
        let b = Array(raw.utf8)
        guard b.count == 20 || b.count == 25 else { return nil }

        func number(_ start: Int, _ length: Int) -> Int? {
            var value = 0
            for i in start..<(start + length) {
                let digit = Int(b[i]) - 0x30
                guard digit >= 0, digit <= 9 else { return nil }
                value = value * 10 + digit
            }
            return value
        }

        guard b[4] == 0x2D, b[7] == 0x2D, b[10] == 0x54, b[13] == 0x3A, b[16] == 0x3A, // - - T : :
              let year = number(0, 4), let month = number(5, 2), let day = number(8, 2),
              let hour = number(11, 2), let minute = number(14, 2), let second = number(17, 2),
              (1900...2199).contains(year), (1...12).contains(month),
              hour <= 23, minute <= 59, second <= 59 else {
            return nil
        }
        let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
        let monthDays = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard day >= 1, day <= monthDays[month - 1] else { return nil }

        var offsetSeconds = 0
        if b.count == 20 {
            guard b[19] == 0x5A else { return nil } // Z
        } else {
            guard b[19] == 0x2B || b[19] == 0x2D, b[22] == 0x3A, // + - :
                  let offsetHour = number(20, 2), let offsetMinute = number(23, 2),
                  offsetHour <= 14, offsetMinute <= 59 else {
                return nil
            }
            offsetSeconds = (offsetHour * 3_600 + offsetMinute * 60) * (b[19] == 0x2B ? 1 : -1)
        }

        // Giorni dal 1970-01-01 nel calendario gregoriano (algoritmo «days from civil»).
        let y = month <= 2 ? year - 1 : year
        let era = y / 400
        let yearOfEra = y - era * 400
        let monthIndex = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * monthIndex + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        let days = era * 146_097 + dayOfEra - 719_468

        let seconds = days * 86_400 + hour * 3_600 + minute * 60 + second - offsetSeconds
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    // MARK: - CSV Bucktrail (7 Languages, F4, Cases 7 & 8)

    private static let csvHeadersByLanguage: [[String]] = [
        // it
        ["Data", "Descrizione", "Importo", "Tipo", "Categoria", "Conto", "Fatto", "Ricorrenza"],
        // en
        ["Date", "Description", "Amount", "Type", "Category", "Account", "Done", "Recurrence"],
        // de
        ["Datum", "Beschreibung", "Betrag", "Typ", "Kategorie", "Konto", "Erledigt", "Wiederholung"],
        // es
        ["Fecha", "Descripción", "Importe", "Tipo", "Categoría", "Cuenta", "Hecho", "Recurrencia"],
        // fr
        ["Date", "Description", "Montant", "Type", "Catégorie", "Compte", "Fait", "Récurrence"],
        // ja
        ["日付", "説明", "金額", "種類", "カテゴリ", "口座", "完了", "繰り返し"],
        // zh-Hans
        ["日期", "描述", "金额", "类型", "类别", "账户", "完成", "重复"]
    ]

    private static let normalizedCSVHeaders: Set<[String]> = Set(
        csvHeadersByLanguage.map { row in row.map(ImportTextNormalizer.normalizeKey) }
    )

    private static let csvExpenseTokens: Set<String> = Set([
        "uscita", "expense", "ausgabe", "gasto", "dépense", "depense", "支出"
    ].map(ImportTextNormalizer.normalizeKey))

    private static let csvIncomeTokens: Set<String> = Set([
        "entrata", "income", "einnahme", "ingreso", "revenu", "収入", "收入"
    ].map(ImportTextNormalizer.normalizeKey))

    private static let csvYesTokens: Set<String> = Set([
        "sì", "si", "yes", "ja", "sí", "oui", "はい", "是", "true", "1"
    ].map(ImportTextNormalizer.normalizeKey))

    private static let csvNoTokens: Set<String> = Set([
        "no", "nein", "non", "いいえ", "否", "false", "0"
    ].map(ImportTextNormalizer.normalizeKey))

    private static let csvFrequencyMap: [String: String] = {
        let pairs: [(String, String)] = [
            ("settimanale", "settimanale"), ("weekly", "settimanale"), ("wöchentlich", "settimanale"),
            ("semanal", "settimanale"), ("hebdomadaire", "settimanale"), ("毎週", "settimanale"), ("每周", "settimanale"),
            ("mensile", "mensile"), ("monthly", "mensile"), ("monatlich", "mensile"),
            ("mensual", "mensile"), ("mensuel", "mensile"), ("毎月", "mensile"), ("每月", "mensile"),
            ("annuale", "annuale"), ("annual", "annuale"), ("jährlich", "annuale"),
            ("anual", "annuale"), ("annuel", "annuale"), ("毎年", "annuale"), ("每年", "annuale")
        ]
        var dict: [String: String] = [:]
        for (k, v) in pairs { dict[ImportTextNormalizer.normalizeKey(k)] = v }
        return dict
    }()

    /// Maps localized default category names (all 7 languages) back to canonical Italian category keys.
    private static let localizedDefaultCategoryMap: [String: String] = {
        let groups: [(String, [String])] = [
            ("Cibo", ["Cibo", "Food", "Essen", "Comida", "Alimentation", "食費", "食物"]),
            ("Trasporti", ["Trasporti", "Transport", "Transporte", "Transports", "交通"]),
            ("Svago", ["Svago", "Entertainment", "Freizeit", "Ocio", "Loisirs", "娯楽", "娱乐"]),
            ("Shopping", ["Shopping", "Einkaufen", "Compras", "ショッピング", "购物"]),
            ("Salute", ["Salute", "Health", "Gesundheit", "Salud", "Santé", "健康"]),
            ("Casa", ["Casa", "Home", "Zuhause", "Hogar", "Maison", "住居", "家庭"]),
            ("Abbonamenti", ["Abbonamenti", "Subscriptions", "Abonnements", "Suscripciones", "サブスク", "订阅"]),
            ("Lavoro", ["Lavoro", "Work", "Arbeit", "Trabajo", "Travail", "仕事", "工作"]),
            ("Istruzione", ["Istruzione", "Education", "Bildung", "Educación", "Éducation", "教育"]),
            ("Viaggi", ["Viaggi", "Travel", "Reisen", "Viajes", "Voyages", "旅行"]),
            ("Regali", ["Regali", "Gifts", "Geschenke", "Regalos", "Cadeaux", "ギフト", "礼物"]),
            ("Giroconto", ["Giroconto", "Internal Transfer", "Interne Überweisung", "Transferencia interna", "Virement interne", "内部振替", "内部转账"]),
            ("Risparmio", ["Risparmio", "Savings", "Sparkonto", "Ahorro", "Épargne", "貯蓄", "储蓄"]),
            ("Altro", ["Altro", "Other", "Sonstiges", "Otro", "Autre", "その他", "其他"])
        ]
        var dict: [String: String] = [:]
        for (canonical, aliases) in groups {
            for alias in aliases {
                dict[ImportTextNormalizer.normalizeKey(alias)] = canonical
            }
        }
        return dict
    }()

    private static func readCSV(text: String, timeZone: TimeZone) throws -> ImportFile {
        let candidates: [Unicode.Scalar] = [",", ";", "\t"]
        let firstLineEnd = text.firstIndex(where: { $0 == "\r" || $0 == "\n" }) ?? text.endIndex
        let firstLine = String(text[..<firstLineEnd])
        let detectedDelimiter = candidates.first { delimiter in
            guard let header = parseCSVRows(firstLine, delimiter: delimiter).first,
                  header.count >= 8 else {
                return false
            }
            let normalizedPrefix = header.prefix(8).map { ImportTextNormalizer.normalizeKey(unescapeCSVFormula($0)) }
            return normalizedCSVHeaders.contains(normalizedPrefix)
        }
        guard let detectedDelimiter else {
            throw ImportReadError.unrecognizedFormat
        }
        let parsedRows = parseCSVRows(text, delimiter: detectedDelimiter)

        let dataRows = parsedRows.dropFirst().filter { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        if dataRows.count > ImportLimits.maxTotalRows {
            throw ImportReadError.tooManyRows(rows: dataRows.count, limit: ImportLimits.maxTotalRows)
        }

        var csvCalendar = Calendar(identifier: .gregorian)
        csvCalendar.timeZone = timeZone

        var transactions: [ImportTransactionSnapshot] = []
        var invalidRows: [ImportInvalidRow] = []
        var accountByNormName: [String: ImportAccountSnapshot] = [:]
        var accountOrder: [String] = []

        for (offset, rawRow) in dataRows.enumerated() {
            let rowNumber = offset + 1 // 1-based data row index
            guard rawRow.count >= 8 else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidFields))
                continue
            }

            let dateStr = unescapeCSVFormula(rawRow[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            let nameRaw = unescapeCSVFormula(rawRow[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            let amountStr = unescapeCSVFormula(rawRow[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            let typeStr = unescapeCSVFormula(rawRow[3]).trimmingCharacters(in: .whitespacesAndNewlines)
            let catStr = unescapeCSVFormula(rawRow[4]).trimmingCharacters(in: .whitespacesAndNewlines)
            let accStr = unescapeCSVFormula(rawRow[5]).trimmingCharacters(in: .whitespacesAndNewlines)
            let doneStr = unescapeCSVFormula(rawRow[6]).trimmingCharacters(in: .whitespacesAndNewlines)
            let recStr = unescapeCSVFormula(rawRow[7]).trimmingCharacters(in: .whitespacesAndNewlines)

            guard let date = parseCSVDate(dateStr, calendar: csvCalendar),
                  date >= ImportLimits.minDate,
                  date <= ImportLimits.maxDate else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidDate))
                continue
            }

            let name = ImportTextNormalizer.truncate(nameRaw, limit: ImportLimits.maxNameLength)
            guard !name.isEmpty else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .missingName))
                continue
            }

            guard let amount = parseCSVAmount(amountStr),
                  amount >= ImportLimits.minPositiveAmount,
                  amount <= ImportLimits.maxAmount else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidAmount))
                continue
            }

            let normType = ImportTextNormalizer.normalizeKey(typeStr)
            let canonicalType: String
            if csvExpenseTokens.contains(normType) {
                canonicalType = "Uscita"
            } else if csvIncomeTokens.contains(normType) {
                canonicalType = "Entrata"
            } else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidType))
                continue
            }

            let normDone = ImportTextNormalizer.normalizeKey(doneStr)
            let isDone: Bool
            if csvYesTokens.contains(normDone) {
                isDone = true
            } else if csvNoTokens.contains(normDone) {
                isDone = false
            } else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidFields))
                continue
            }

            let recurringFrequency: String
            if recStr.isEmpty {
                recurringFrequency = ""
            } else if let mappedFreq = csvFrequencyMap[ImportTextNormalizer.normalizeKey(recStr)] {
                recurringFrequency = mappedFreq
            } else {
                invalidRows.append(ImportInvalidRow(entity: .transaction, index: rowNumber, reason: .invalidFrequency))
                continue
            }

            let trimmedCat = ImportTextNormalizer.truncate(catStr, limit: ImportLimits.maxNameLength)
            let canonicalCategory: String
            if trimmedCat.isEmpty {
                canonicalCategory = "Altro"
            } else if let mapped = localizedDefaultCategoryMap[ImportTextNormalizer.normalizeKey(trimmedCat)] {
                canonicalCategory = mapped
            } else {
                canonicalCategory = trimmedCat
            }
            let categoryIcon = defaultCategoryIcons[canonicalCategory] ?? "circle.dotted"

            let accountName: String?
            let accountId: UUID?
            if accStr.isEmpty {
                accountName = nil
                accountId = nil
            } else {
                let truncAcc = ImportTextNormalizer.truncate(accStr, limit: ImportLimits.maxNameLength)
                let normAcc = ImportTextNormalizer.normalizeKey(truncAcc)
                if let existing = accountByNormName[normAcc] {
                    accountName = existing.name
                    accountId = existing.id
                } else {
                    let syntheticAccId = ImportDeterministicUUID.make(namespace: "csv-account", seed: normAcc)
                    let acc = ImportAccountSnapshot(
                        id: syntheticAccId,
                        hasExplicitId: false,
                        name: truncAcc,
                        type: "Conto Bancario",
                        initialBalance: 0,
                        colorHex: "000000",
                        isArchived: false,
                        isExcludedFromTotal: false,
                        sortOrder: accountOrder.count,
                        createdAt: date
                    )
                    accountByNormName[normAcc] = acc
                    accountOrder.append(normAcc)
                    accountName = acc.name
                    accountId = acc.id
                }
            }

            let syntheticTxId = ImportDeterministicUUID.make(
                namespace: "csv-tx",
                seed: "\(rowNumber)|\(dateStr)|\(name)|\(amount)|\(canonicalType)"
            )
            transactions.append(ImportTransactionSnapshot(
                id: syntheticTxId,
                hasExplicitId: false,
                name: name,
                amount: amount,
                type: canonicalType,
                category: canonicalCategory,
                categoryIcon: categoryIcon,
                date: date,
                isDone: isDone,
                isFixed: false,
                isTransfer: false,
                transferGroupId: "",
                notes: "",
                recurringFrequency: recurringFrequency,
                templateId: "",
                accountId: accountId,
                accountName: accountName,
                createdAt: date
            ))
        }

        let accounts = accountOrder.compactMap { accountByNormName[$0] }
        return ImportFile(
            format: .csv,
            formatVersion: nil,
            platform: nil,
            exportedAt: nil,
            userEmail: nil,
            currencyCode: nil,
            accounts: accounts,
            categories: [],
            transactions: transactions,
            recurringRules: [],
            budgets: [],
            goals: [],
            invalidRows: invalidRows,
            warnings: [.legacyFormatIncomplete]
        )
    }

    /// Data CSV `dd/MM/yyyy` (cifre ASCII, anno di 1–4 cifre come su Android) all'inizio del giorno nel fuso di `calendar`.
    /// S-71s4: `DateFormatter` rifiutava i giorni in cui la mezzanotte non esiste per il cambio d'ora
    /// (es. Brasile 04/11/2018, Cile, Cuba, Libano); qui vale il primo istante del giorno, come `atStartOfDay` su Android.
    static func parseCSVDate(_ raw: String, calendar: Calendar) -> Date? {
        func number(_ part: Substring, maxDigits: Int) -> Int? {
            guard (1...maxDigits).contains(part.utf8.count),
                  part.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
            return Int(part)
        }
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let day = number(parts[0], maxDigits: 2),
              let month = number(parts[1], maxDigits: 2),
              let year = number(parts[2], maxDigits: 4) else { return nil }
        let noon = DateComponents(year: year, month: month, day: day, hour: 12)
        guard noon.isValidDate(in: calendar), let date = calendar.date(from: noon) else { return nil }
        return calendar.startOfDay(for: date)
    }

    /// F4: toglie l'apostrofo iniziale aggiunto da `csvEscape` davanti a `= + - @ \t \r \n`.
    static func unescapeCSVFormula(_ field: String) -> String {
        guard field.first == "'", field.count >= 2 else { return field }
        let secondIndex = field.index(after: field.startIndex)
        let second = field[secondIndex]
        if "=+-@\t\r\n".contains(second) {
            return String(field[secondIndex...])
        }
        return field
    }

    /// Parses CSV amount accepting `.` or `,` decimal separator (and optional thousands separator).
    static func parseCSVAmount(_ raw: String) -> Decimal? {
        let stripped = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
        guard !stripped.isEmpty else { return nil }

        let normalized: String
        let hasComma = stripped.contains(",")
        let hasDot = stripped.contains(".")

        if hasComma && hasDot {
            // Determine decimal separator by last occurrence (e.g. 1.234,56 vs 1,234.56)
            if let lastComma = stripped.lastIndex(of: ","),
               let lastDot = stripped.lastIndex(of: ".") {
                if lastComma > lastDot {
                    normalized = stripped.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                } else {
                    normalized = stripped.replacingOccurrences(of: ",", with: "")
                }
            } else {
                return nil
            }
        } else if hasComma {
            let parts = stripped.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2 {
                normalized = stripped.replacingOccurrences(of: ",", with: ".")
            } else {
                // Multiple commas = thousands separators only
                normalized = stripped.replacingOccurrences(of: ",", with: "")
            }
        } else {
            let parts = stripped.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count <= 2 {
                normalized = stripped
            } else {
                normalized = stripped.replacingOccurrences(of: ".", with: "")
            }
        }

        guard matchesNumericPattern(normalized),
              let dec = Decimal(string: normalized, locale: posixLocale),
              !dec.isNaN else {
            return nil
        }
        return dec
    }

    /// RFC 4180 CSV parser supporting quoted fields, doubled quotes, and embedded newlines.
    private static func parseCSVRows(_ text: String, delimiter: Unicode.Scalar) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var field = ""
        var inQuotes = false

        let scalars = text.unicodeScalars
        var index = scalars.startIndex
        while index < scalars.endIndex {
            let scalar = scalars[index]
            let nextIndex = scalars.index(after: index)
            if inQuotes {
                if scalar == "\"" {
                    if nextIndex < scalars.endIndex && scalars[nextIndex] == "\"" {
                        field.append("\"")
                        index = scalars.index(after: nextIndex)
                        continue
                    } else {
                        inQuotes = false
                        index = nextIndex
                        continue
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                    index = nextIndex
                    continue
                }
            } else {
                if scalar == "\"" && field.isEmpty {
                    inQuotes = true
                    index = nextIndex
                    continue
                } else if scalar == delimiter {
                    currentRow.append(field)
                    field = ""
                    index = nextIndex
                    continue
                } else if scalar == "\r" {
                    currentRow.append(field)
                    rows.append(currentRow)
                    currentRow = []
                    field = ""
                    if nextIndex < scalars.endIndex && scalars[nextIndex] == "\n" {
                        index = scalars.index(after: nextIndex)
                    } else {
                        index = nextIndex
                    }
                    continue
                } else if scalar == "\n" {
                    currentRow.append(field)
                    rows.append(currentRow)
                    currentRow = []
                    field = ""
                    index = nextIndex
                    continue
                } else {
                    field.unicodeScalars.append(scalar)
                    index = nextIndex
                    continue
                }
            }
        }

        if !field.isEmpty || !currentRow.isEmpty {
            currentRow.append(field)
            rows.append(currentRow)
        }
        return rows
    }
}
