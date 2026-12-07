import Foundation
import CoreFoundation
import Darwin
import Observation

nonisolated enum BankDraftStatus: String, Codable, Equatable, Sendable {
    case pending
    case incomplete
    case confirmed
    case dismissed
}

nonisolated struct BankDraftItem: Codable, Equatable, Sendable, Identifiable {
    let id: String
    var status: BankDraftStatus
    let channel: BankNotificationChannel
    let sourceId: String
    let sourceLabel: String
    var direction: BankMovementDirection
    let kind: BankMovementKind
    var amountCents: Int64?
    var currency: String
    let last4: String?
    var rawMerchant: String?
    var cleanedMerchant: String?
    var merchantKey: String?
    var displayName: String
    var suggestedCategory: String?
    var suggestedAccountId: String?
    var eventAtEpochSeconds: Int64
    let createdAtEpochSeconds: Int64
    var resolvedAtEpochSeconds: Int64?
    var preauthSuspect: Bool
    let isFromSms: Bool
    let foreignCurrencyNotice: String?
    let fingerprint: String?
    var deliveryHash: String? = nil
    var operationHash: String? = nil
    var suggestsOwnTransfer: Bool? = nil
    var transferReferenceHash: String? = nil
    var accountEvidence: BankAccountEvidence? = nil
    var awaitsSettlement: Bool? = nil
    var settledAuthorization: Bool? = nil
    var duplicateCount: Int
    var possibleDuplicateOfId: String?
    var duplicateOfId: String? = nil
    var walletPairDismissed: Bool? = nil
    var merchantInheritedFromWallet: Bool? = nil
    var amountUpdated: Bool? = nil
    var linkedTransactionId: String?
    /// `true` quando l'utente ha risposto «È un altro» al sospetto doppione con un movimento già registrato.
    /// Opzionale per restare compatibile con i file già su disco.
    var existingMatchDismissed: Bool?
    /// Timestamp epoch dell'avvenuto apprendimento in `MemoryService` (§29.4.2, §31).
    var learnedAt: Int64? = nil
    /// Payload minimo non sensibile per il recupero dell'apprendimento in caso di crash (§29.4.2).
    var pendingLearning: BankDraftLearningPayload? = nil
    var maskedText: String? = nil
    var formatTitleKey: String? = nil
    var ignoreSignature: String? = nil
    var templateId: Int64? = nil
    var templateProvisional: Bool? = nil
    var fieldOrigins: [String: String]? = nil
    var counterpartyRole: BankCounterpartyRole? = nil
    var amountAmbiguous: Bool? = nil
    /// Strato 4 (§28, §31): abbinamento trasferimenti tra conti propri
    var pairId: String? = nil
    var rejectedPairIds: [String]? = nil
    var isInstantTransfer: Bool? = nil
    var hasFeeOrFxMarker: Bool? = nil
    var declaredFeeCents: Int64? = nil
    var selfTransferPhrase: Bool? = nil

    var parsedWithProvisionalFormat: Bool { templateProvisional == true }

    func formatFeedback(for confirmation: BankFormatConfirmation, at: Int64) -> BankFormatFeedback? {
        guard let maskedText, let formatTitleKey, at - createdAtEpochSeconds <= 604_800,
              confirmation.cents > 0 else { return nil }
        let spec = BankLearnedFormat.learn(text: maskedText, cents: confirmation.cents, currency: confirmation.currency,
                                            direction: confirmation.direction, kind: kind)
        let amountApplied = fieldOrigins?["amount"] == "template"
        guard templateId != nil || spec != nil else { return nil }
        return BankFormatFeedback(templateId: templateId, titleKey: formatTitleKey, spec: spec,
                                  correctedAmount: amountApplied && (amountCents != confirmation.cents ||
                                    currency != confirmation.currency || direction != confirmation.direction),
                                  amountApplied: amountApplied)
    }

    func foreignAmount(in currencyCode: String) -> String? {
        guard currency.caseInsensitiveCompare(currencyCode) != .orderedSame, let decimalAmount else { return nil }
        return "\(decimalAmount) \(currency)"
    }

    var decimalAmount: Decimal? {
        guard let amountCents else { return nil }
        return Decimal(amountCents) / Decimal(100)
    }
}

nonisolated struct BankTeachItem: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let sourceId: String
    let sourceLabel: String
    let maskedText: String
    let createdAtEpochSeconds: Int64
    var ignoreSignature: String? = nil
    var suggestsInternalTransfer: Bool? = nil
}

nonisolated struct BankCardLink: Codable, Equatable, Sendable {
    let sourceId: String
    let last4: String?
    let accountId: String
}

nonisolated struct BankSourceHealth: Codable, Equatable, Sendable, Identifiable {
    var id: String { sourceId }
    let sourceId: String
    let sourceLabel: String
    var lastReceivedEpochSeconds: Int64
    var errorCount: Int
    /// Voci scartate perché la sorgente ha superato il limite orario/giornaliero (§12.4).
    var ignoredCount: Int = 0

    init(sourceId: String, sourceLabel: String, lastReceivedEpochSeconds: Int64, errorCount: Int, ignoredCount: Int = 0) {
        self.sourceId = sourceId
        self.sourceLabel = sourceLabel
        self.lastReceivedEpochSeconds = lastReceivedEpochSeconds
        self.errorCount = errorCount
        self.ignoredCount = ignoredCount
    }

    private enum CodingKeys: String, CodingKey {
        case sourceId, sourceLabel, lastReceivedEpochSeconds, errorCount, ignoredCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceId = try c.decode(String.self, forKey: .sourceId)
        sourceLabel = try c.decode(String.self, forKey: .sourceLabel)
        lastReceivedEpochSeconds = try c.decode(Int64.self, forKey: .lastReceivedEpochSeconds)
        errorCount = try c.decode(Int.self, forKey: .errorCount)
        ignoredCount = try c.decodeIfPresent(Int.self, forKey: .ignoredCount) ?? 0
    }
}

nonisolated struct BankIgnoreHit: Codable, Equatable, Sendable {
    let id: String
    let scope: String
    let source: String
    let signature: String
    let at: Int64
}

nonisolated struct BankInboxSnapshot: Codable, Equatable, Sendable {
    var version: Int = 1
    var enabled: Bool = false
    var drafts: [BankDraftItem] = []
    var teachItems: [BankTeachItem] = []
    var cardLinks: [BankCardLink] = []
    var accountLinks: [BankAccountLink]? = nil
    var associationEdges: [BankAssociationEdge]? = nil
    var sourceScopes: [String: Set<String>]? = nil
    var sourceUsage: [String: [BankSourceUsageEdge]]? = nil
    var suspendedAccountRules: Set<UUID>? = nil
    var userRules: [UserBankRule] = []
    var merchantMemory: [MerchantMemoryRule] = []
    var sourceHealth: [BankSourceHealth] = []
    var authorizationReleases: [String: Int64]? = nil
    var pendingIgnoreHits: [BankIgnoreHit]? = nil
    var accountConnections: [String: BankNotificationConnection]? = nil
    var automaticNotificationSources: Set<String>? = nil
    var transferPairs: [BankTransferPair]? = nil
    var memorySelfNames: Set<String>? = nil
    var memoryPersonAliases: Set<String>? = nil
    var memoryTransferPairs: [MemoryTransferPairRecord]? = nil
    var memoryNormalHistoryCounterparties: Set<String>? = nil

    var activeTransferPairs: [BankTransferPair] {
        (transferPairs ?? []).filter { $0.state == .fused || $0.state == .proposed }
    }

    var activeDrafts: [BankDraftItem] {
        drafts
            .filter { $0.status == .pending || $0.status == .incomplete }
            .sorted { $0.eventAtEpochSeconds > $1.eventAtEpochSeconds }
    }
}

/// Cassetta locale iOS per notifiche bancarie (S-83d + S-83n).
/// File protetto con `.completeUntilFirstUserAuthentication` + `isExcludedFromBackup = true`.
/// Condiviso nel container App Group (`BankInbox/bank-inbox-v1.json`) così gli App Intents
/// (`openAppWhenRun = false`) scrivono nello stesso file letto dall'app, mai in iCloud/sync (§6.3).
actor BankInboxStore {
    static let shared: BankInboxStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting-bank-connection") {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let file = folder.appendingPathComponent("bank-inbox-v1.json")
            var fixture = BankInboxSnapshot()
            fixture.automaticNotificationSources = ["unicredit"]
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(fixture).write(to: file)
            return BankInboxStore(fileURL: file)
        }
        #endif
        return BankInboxStore()
    }()

    /// Istanza dedicata agli App Intent (`openAppWhenRun = false`): apre la memoria SQLite
    /// in sola lettura (`SQLITE_OPEN_READONLY`, `busy_timeout = 200 ms`, mai scritture, §29.1).
    static let intentShared = BankInboxStore(memoryReadOnly: true)

    static let connectionReceiptNotification = "com.bucktrail.app.bank-notification-received"

    private static let maxActiveDrafts = 200
    private static let authorizationWindow: Int64 = 7 * 86400
    private static let maxTeachItems = 20
    private static let maxMerchantMemory = 500
    private static let confirmedTTLSeconds: Int64 = 35 * 86_400
    private static let teachTTLSeconds: Int64 = 7 * 86_400
    /// Bozze in attesa mai risolte: scadono dopo 60 giorni (§12.4).
    private static let pendingTTLSeconds: Int64 = 60 * 86_400
    /// Limiti per sorgente (§12.4): oltre, la voce viene ignorata e conteggiata in `sourceHealth.ignoredCount`.
    static let maxEntriesPerSourcePerHour = 30
    static let maxEntriesPerSourcePerDay = 200

    private let fileURL: URL
    private let profilesProvider: @Sendable () -> [BankProfile]
    private let memoryService: MemoryService
    private let memoryReadOnly: Bool
    private let usesDynamicAppScope: Bool
    private var snapshot: BankInboxSnapshot

    init(
        fileURL: URL? = nil,
        profilesProvider: @escaping @Sendable () -> [BankProfile] = { BankNotificationEngine.loadBundledProfiles() },
        memoryService: MemoryService? = nil,
        memoryReadOnly: Bool = false
    ) {
        let resolvedURL = fileURL ?? Self.defaultFileURL()
        self.fileURL = resolvedURL
        self.profilesProvider = profilesProvider
        self.memoryReadOnly = memoryReadOnly
        self.usesDynamicAppScope = (memoryService == nil && memoryReadOnly && fileURL == nil)
        if let memoryService {
            self.memoryService = memoryService
        } else if memoryReadOnly {
            self.memoryService = fileURL == nil
                ? MemoryService.readOnlyForActiveAppScope(directoryURL: resolvedURL.deletingLastPathComponent())
                : MemoryService.readOnly(directoryURL: resolvedURL.deletingLastPathComponent())
        } else {
            self.memoryService = fileURL == nil
                ? MemoryService.shared
                : MemoryService(directoryURL: resolvedURL.deletingLastPathComponent(), accessMode: .readWrite)
        }
        self.snapshot = Self.loadFromDisk(url: resolvedURL)
        self.snapshot.accountLinks = Self.loadLegacyAccountLinks(nextTo: resolvedURL, legacy: self.snapshot.cardLinks)
    }

    static func defaultFileURL() -> URL {
        let base: URL
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.bucktrail.app") {
            base = groupURL
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
        }
        return base.appendingPathComponent("BankInbox", isDirectory: true)
            .appendingPathComponent("bank-inbox-v1.json")
    }

    private static func loadFromDisk(url: URL) -> BankInboxSnapshot {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return BankInboxSnapshot()
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(BankInboxSnapshot.self, from: data)
        } catch {
            // Recovery da JSON corrotto (§6.3): sposta in .corrupt e riparte pulito
            let corruptURL = url.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: corruptURL)
            try? FileManager.default.moveItem(at: url, to: corruptURL)
            return BankInboxSnapshot()
        }
    }

    // The main app and App Intents open this directory in separate processes.
    private func acquireFileLock() -> Int32? {
        let directory = fileURL.deletingLastPathComponent()
        guard (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil else { return nil }
        let lockURL = directory.appendingPathComponent("bank-inbox.lock")
        let descriptor = open(lockURL.path, O_RDWR | O_CREAT, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { return nil }
        for _ in 0..<60 {
            if flock(descriptor, LOCK_EX | LOCK_NB) == 0 { return descriptor }
            if errno != EWOULDBLOCK && errno != EINTR { break }
            usleep(25_000)
        }
        close(descriptor)
        return nil
    }

    private func releaseFileLock(_ descriptor: Int32) {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }

    private static func accountLinksURL(nextTo inboxURL: URL) -> URL {
        inboxURL.deletingLastPathComponent().appendingPathComponent("bank-account-links-v1.json")
    }

    /// Legge i vecchi collegamenti in sola lettura (file legacy intatto per una versione, §29.8).
    private static func loadLegacyAccountLinks(nextTo inboxURL: URL, legacy: [BankCardLink]) -> [BankAccountLink] {
        let url = accountLinksURL(nextTo: inboxURL)
        if FileManager.default.fileExists(atPath: url.path) {
            guard let data = try? Data(contentsOf: url) else { return [] }
            return (try? JSONDecoder().decode([BankAccountLink].self, from: data)) ?? []
        }
        // Older suggestions had no proof of the instrument role. Preserve them as observations.
        return legacy.compactMap { old in
            guard let account = UUID(uuidString: old.accountId), let rawSuffix = old.last4,
                  let suffix = BankAccountIdentifierKind.card.normalizedSuffix(rawSuffix),
                  BankAccountDirectory.isConcreteSource(old.sourceId) else { return nil }
            let key = "\(BankAccountDirectory.sourceKey(old.sourceId))|\(suffix)|\(account.uuidString)"
            return BankAccountLink(id: BankTransferDraft.stableID("legacy-account-link|"+key),
                                   sourceId: BankAccountDirectory.sourceKey(old.sourceId), kind: .card,
                                   suffix: suffix, accountId: account, label: nil, verified: false,
                                   enabled: true, updatedAtEpochSeconds: 0)
        }
    }

    private func reloadInboxFileOnly() {
        let preservedLinks = snapshot.accountLinks
        let preservedEdges = snapshot.associationEdges
        let preservedScopes = snapshot.sourceScopes
        let preservedUsage = snapshot.sourceUsage
        let preservedSelfNames = snapshot.memorySelfNames
        let preservedPersonAliases = snapshot.memoryPersonAliases
        let preservedTransferPairs = snapshot.memoryTransferPairs
        let preservedNormalHistory = snapshot.memoryNormalHistoryCounterparties
        snapshot = Self.loadFromDisk(url: fileURL)
        snapshot.accountLinks = preservedLinks
        snapshot.associationEdges = preservedEdges
        snapshot.sourceScopes = preservedScopes
        snapshot.sourceUsage = preservedUsage
        snapshot.memorySelfNames = preservedSelfNames
        snapshot.memoryPersonAliases = preservedPersonAliases
        snapshot.memoryTransferPairs = preservedTransferPairs
        snapshot.memoryNormalHistoryCounterparties = preservedNormalHistory
    }

    private func syncAccountLinksFromMemory(nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async {
        if memoryReadOnly {
            let reader = usesDynamicAppScope
                ? MemoryService.readOnlyForActiveAppScope(directoryURL: fileURL.deletingLastPathComponent())
                : memoryService
            let status = await reader.storeStatus()
            switch status {
            case .disabledDemo:
                snapshot.accountLinks = []
                snapshot.associationEdges = []
                snapshot.sourceScopes = [:]
                snapshot.sourceUsage = [:]
                snapshot.memorySelfNames = []
                snapshot.memoryPersonAliases = []
                snapshot.memoryTransferPairs = []
                snapshot.memoryNormalHistoryCounterparties = []
            case .ready, .corruptRecovered:
                snapshot.accountLinks = await reader.loadAccountLinks()
                snapshot.associationEdges = await reader.loadAssociationEdges()
                snapshot.sourceScopes = await reader.loadAllSourceScopes()
                snapshot.sourceUsage = await reader.loadAllSourceUsage()
                snapshot.memorySelfNames = await reader.loadSelfNames()
                snapshot.memoryPersonAliases = await reader.loadPersonAliases()
                snapshot.memoryTransferPairs = await reader.loadTransferPairs()
                snapshot.memoryNormalHistoryCounterparties = await reader.loadNormalHistoryCounterparties()
            case .readOnlyUnavailable, .disabledFutureVersion:
                snapshot.accountLinks = Self.loadLegacyAccountLinks(nextTo: fileURL, legacy: snapshot.cardLinks)
                snapshot.associationEdges = nil
                snapshot.sourceScopes = nil
                snapshot.sourceUsage = nil
                snapshot.memorySelfNames = nil
                snapshot.memoryPersonAliases = nil
                snapshot.memoryTransferPairs = nil
                snapshot.memoryNormalHistoryCounterparties = nil
            }
            if usesDynamicAppScope {
                await reader.close()
            }
            return
        }

        let status = await memoryService.storeStatus()
        switch status {
        case .disabledDemo:
            snapshot.accountLinks = []
            snapshot.associationEdges = []
            snapshot.sourceScopes = [:]
            snapshot.sourceUsage = [:]
            snapshot.memorySelfNames = []
            snapshot.memoryPersonAliases = []
            snapshot.memoryTransferPairs = []
            snapshot.memoryNormalHistoryCounterparties = []
            return
        case .disabledFutureVersion, .readOnlyUnavailable:
            snapshot.accountLinks = Self.loadLegacyAccountLinks(nextTo: fileURL, legacy: snapshot.cardLinks)
            snapshot.associationEdges = nil
            snapshot.sourceScopes = nil
            snapshot.sourceUsage = nil
            snapshot.memorySelfNames = nil
            snapshot.memoryPersonAliases = nil
            snapshot.memoryTransferPairs = nil
            snapshot.memoryNormalHistoryCounterparties = nil
            return
        case .ready, .corruptRecovered:
            if !(await memoryService.hasCompletedLegacyImport()) {
                let legacyLinks = Self.loadLegacyAccountLinks(nextTo: fileURL, legacy: [])
                let legacy = MemoryLegacySnapshot(
                    accountLinks: legacyLinks,
                    legacyCardLinks: snapshot.cardLinks,
                    merchantMemory: snapshot.merchantMemory,
                    userRules: snapshot.userRules,
                    importedAt: nowEpochSeconds
                )
                _ = await memoryService.importLegacyIfNeeded(legacy)
            }
            snapshot.accountLinks = await memoryService.loadAccountLinks()
            snapshot.associationEdges = await memoryService.loadAssociationEdges()
            snapshot.sourceScopes = await memoryService.loadAllSourceScopes()
            snapshot.sourceUsage = await memoryService.loadAllSourceUsage()
            snapshot.memorySelfNames = await memoryService.loadSelfNames()
            snapshot.memoryPersonAliases = await memoryService.loadPersonAliases()
            snapshot.memoryTransferPairs = await memoryService.loadTransferPairs()
            snapshot.memoryNormalHistoryCounterparties = await memoryService.loadNormalHistoryCounterparties()
        }
    }

    func saveAccountLink(_ link: BankAccountLink, requiresEnabled: Bool = false) async -> Bool {
        guard !memoryReadOnly else { return false }
        let now = Int64(Date().timeIntervalSince1970)
        await syncAccountLinksFromMemory(nowEpochSeconds: now)
        let preparedLinks: [BankAccountLink]? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if requiresEnabled {
                let legacy = AccountNotificationLinkStore.isLinked(accountId: link.accountId)
                guard snapshot.enabled, !link.enabled || snapshot.connection(for: link.accountId, legacyEnabled: legacy).enabled
                else { return nil }
            }
            return updatedLinks([link])
        }()
        guard let links = preparedLinks else { return false }
        guard await memoryService.replaceAccountLinks(links, now: now) else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: now)
        if let fileLock = acquireFileLock() {
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if snapshot.suspendedAccountRules?.remove(link.id) != nil { persist() }
        }
        return true
    }

    private func computeUpdatedObservationLinks(_ observations: [BankAccountObservation], for draft: BankDraftItem, now: Int64) -> [BankAccountLink]? {
        guard let evidence = draft.accountEvidence, !evidence.ambiguous, !evidence.settlement,
              BankAccountDirectory.isConcreteSource(draft.sourceId) else { return nil }
        let source = BankAccountDirectory.sourceKey(draft.sourceId)
        guard !BankAccountDirectory.containsSensitiveIdentifier(source) else { return nil }
        var links = snapshot.accountLinks ?? []
        let original = links
        for observation in observations {
            let identities = evidence.identifiers(for: observation.role)
            guard identities.count == 1, let identity = identities.first else { continue }
            if let index = links.firstIndex(where: { $0.sourceId == source && $0.identifier == identity && $0.accountId == observation.accountId }) {
                links[index].updatedAtEpochSeconds = now
            } else if links.count < 500 {
                links.append(BankAccountLink(id: UUID(), sourceId: source, kind: identity.kind, suffix: identity.suffix,
                                             accountId: observation.accountId, label: nil, verified: false, enabled: true,
                                             updatedAtEpochSeconds: now))
            }
        }
        return links != original ? links : nil
    }

    private func suspendConflictingSourceRules(for draft: BankDraftItem) {
        guard let evidence = draft.accountEvidence else { return }
        let outsideScope = draft.kind == .transferIn || draft.kind == .transferOut ||
            draft.kind == .directDebit || draft.suggestsOwnTransfer == true || evidence.settlement
        guard evidence.cardPayment || outsideScope else { return }
        let source = BankAccountDirectory.sourceKey(draft.sourceId)
        let rules = (snapshot.accountLinks ?? []).filter { $0.sourceId == source && $0.enabled && $0.verified }
        for rule in rules where rule.kind == .sourceOnly {
            let incompatible = outsideScope || evidence.ambiguous || evidence.local.contains { identifier in
                let linked = Set(rules.filter { $0.identifier == identifier }.map(\.accountId))
                return linked != [rule.accountId]
            }
            if incompatible {
                var suspended = snapshot.suspendedAccountRules ?? []
                suspended.insert(rule.id)
                snapshot.suspendedAccountRules = suspended
            }
        }
    }

    @discardableResult
    /// Scrive un elenco vuoto nel file legacy `bank-account-links-v1.json` (non lo cancella: un file assente
    /// farebbe ripiegare `loadLegacyAccountLinks` sui vecchi collegamenti carta).
    private func clearLegacyAccountLinks() -> Bool {
        let url = Self.accountLinksURL(nextTo: fileURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        return (try? Data("[]".utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    private func persist() -> Bool {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var inbox = snapshot
        inbox.accountLinks = nil
        inbox.associationEdges = nil
        inbox.sourceScopes = nil
        inbox.sourceUsage = nil
        inbox.memorySelfNames = nil
        inbox.memoryPersonAliases = nil
        inbox.memoryTransferPairs = nil
        inbox.memoryNormalHistoryCounterparties = nil
        guard let data = try? JSONEncoder().encode(inbox),
              (try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
        else { return false }
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableURL = fileURL
        try? mutableURL.setResourceValues(resourceValues)
        return true
    }

    func reloadFromDisk() async -> BankInboxSnapshot {
        if let fileLock = acquireFileLock() {
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
        }
        await syncAccountLinksFromMemory()
        return snapshot
    }

    func currentSnapshot() async -> BankInboxSnapshot {
        await syncAccountLinksFromMemory()
        await flushIgnoreHits()
        return snapshot
    }

    func isEnabled() -> Bool {
        guard let fileLock = acquireFileLock() else { return snapshot.enabled }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        return snapshot.enabled
    }

    private func updatedLinks(_ updates: [BankAccountLink]) -> [BankAccountLink]? {
        var links = snapshot.accountLinks ?? []
        for var link in updates {
            let source = BankAccountDirectory.sourceKey(link.sourceId)
            guard BankAccountDirectory.isConcreteSource(source), source.count <= 120,
                  !BankAccountDirectory.containsSensitiveIdentifier(source),
                  let suffix = link.kind.normalizedSuffix(link.suffix) else { return nil }
            let label = link.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard label.count <= 80, !BankAccountDirectory.containsSensitiveIdentifier(label) else { return nil }
            link.sourceId = source
            link.suffix = suffix
            link.label = label.isEmpty ? nil : label
            links.removeAll {
                $0.id == link.id || ($0.sourceId == source && $0.identifier == link.identifier && $0.accountId == link.accountId)
            }
            guard links.count < 500 else { return nil }
            links.append(link)
        }
        return links
    }

    func setEnabled(_ enabled: Bool, clearDraftsOnDisable: Bool = false) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        snapshot.enabled = enabled
        if !enabled && clearDraftsOnDisable {
            snapshot.drafts = []
            snapshot.teachItems = []
        }
        persist()
    }

    func saveConnection(_ connection: BankNotificationConnection, for accountID: UUID,
                        links updates: [BankAccountLink] = []) async -> Bool {
        let now = Int64(Date().timeIntervalSince1970)
        await syncAccountLinksFromMemory(nowEpochSeconds: now)
        let validation: (previousLinks: [BankAccountLink], nextLinks: [BankAccountLink])? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard snapshot.enabled, !connection.enabled || connection.hasBank,
                  connection.bank.isEmpty || connection.hasBank else { return nil }
            guard updates.allSatisfy({ $0.accountId == accountID && (connection.enabled || !$0.enabled) }),
                  let links = updatedLinks(updates) else { return nil }
            return (snapshot.accountLinks ?? [], links)
        }()
        guard let validation else { return false }

        if !updates.isEmpty {
            guard !memoryReadOnly, await memoryService.replaceAccountLinks(validation.nextLinks, now: now) else {
                return false
            }
        }

        let persisted: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard snapshot.enabled else { return false }
            for link in updates { snapshot.suspendedAccountRules?.remove(link.id) }
            var connections = snapshot.accountConnections ?? [:]
            connections[accountID.uuidString] = connection
            snapshot.accountConnections = connections
            return persist()
        }()

        if persisted {
            if !updates.isEmpty { await syncAccountLinksFromMemory(nowEpochSeconds: now) }
            return true
        }
        if !updates.isEmpty {
            _ = await memoryService.replaceAccountLinks(validation.previousLinks, now: now)
            snapshot.accountLinks = validation.previousLinks
        }
        return false
    }

    @discardableResult
    func ingest(
        envelope: BankNotificationEnvelope,
        appCurrency: String = "EUR",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        requiresEnabled: Bool = false,
        fromAutomation: Bool = false
    ) async -> BankDraftItem? {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let reader = usesDynamicAppScope
            ? MemoryService.readOnlyForActiveAppScope(directoryURL: fileURL.deletingLastPathComponent())
            : memoryService
        let signature = BankNotificationClassifier.ignoreSignature(envelope: envelope)
        let ignored: Set<String>
        if let signature, await reader.isIgnoredSignature(sourceKey: envelope.sourceId, signature: signature) {
            ignored = [signature]
        } else {
            ignored = []
        }
        let formats = await reader.loadFormatTemplates(sourceKey: envelope.sourceId).compactMap { row -> BankFormatCandidate? in
            guard let spec = try? JSONDecoder().decode(BankLearnedFormat.self, from: Data(row.spec.utf8)) else { return nil }
            return BankFormatCandidate(id: row.id, titleKey: row.titleKey, spec: spec,
                                       consolidated: row.state == "consolidated", amountDisabled: row.corrections >= 2)
        }
        let scope = await reader.currentScope()
        let draft = ingestLocked(envelope: envelope, appCurrency: appCurrency, nowEpochSeconds: nowEpochSeconds,
                                 requiresEnabled: requiresEnabled, fromAutomation: fromAutomation,
                                 ignored: ignored, formats: formats, scope: scope)
        if !memoryReadOnly {
            if !ignored.isEmpty { await flushIgnoreHits() }
            if let templateId = draft?.templateId {
                await memoryService.touchBankFormat(sourceKey: envelope.sourceId, id: templateId, at: nowEpochSeconds)
            }
        }
        return draft
    }

    private func ingestLocked(
        envelope: BankNotificationEnvelope, appCurrency: String, nowEpochSeconds: Int64,
        requiresEnabled: Bool, fromAutomation: Bool, ignored: Set<String>, formats: [BankFormatCandidate],
        scope: String
    ) -> BankDraftItem? {
        let syncedLinks = snapshot.accountLinks
        let syncedEdges = snapshot.associationEdges
        let syncedScopes = snapshot.sourceScopes
        let syncedUsage = snapshot.sourceUsage
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        // Ricarica sempre prima di scrivere nel caso un altro processo (App Intent) abbia scritto
        reloadInboxFileOnly()
        snapshot.accountLinks = syncedLinks
        snapshot.associationEdges = syncedEdges
        snapshot.sourceScopes = syncedScopes
        snapshot.sourceUsage = syncedUsage
        guard !requiresEnabled || snapshot.enabled else { return nil }
        var firstReceipt = false
        if fromAutomation, envelope.channel == .iosNotification, snapshot.enabled {
            let source = BankAccountDirectory.sourceKey(envelope.sourceId)
            if BankNotificationConnection(enabled: true, bank: source).hasBank {
                var received = snapshot.automaticNotificationSources ?? []
                firstReceipt = received.insert(source).inserted
                snapshot.automaticNotificationSources = received
            }
        }
        defer {
            if firstReceipt {
                CFNotificationCenterPostNotification(
                    CFNotificationCenterGetDarwinNotifyCenter(),
                    CFNotificationName(Self.connectionReceiptNotification as CFString), nil, nil, true
                )
            }
        }
        prune(nowEpochSeconds: nowEpochSeconds)

        let parsed = BankNotificationEngine.parse(
            envelope: envelope,
            profiles: profilesProvider(),
            userRules: snapshot.userRules,
            merchantMemory: snapshot.merchantMemory,
            appCurrency: appCurrency,
            ignoredSignatures: ignored,
            learnedFormats: formats
        )
        guard parsed.messageClass != .security else { return nil }

        let previousIgnored = snapshot.sourceHealth.first { $0.sourceId == envelope.sourceId }?.ignoredCount ?? 0
        snapshot.sourceHealth.removeAll { $0.sourceId == envelope.sourceId }
        snapshot.sourceHealth.append(BankSourceHealth(
            sourceId: envelope.sourceId,
            sourceLabel: envelope.sourceLabel,
            lastReceivedEpochSeconds: nowEpochSeconds,
            errorCount: 0,
            ignoredCount: previousIgnored
        ))

        let releaseKey = parsed.operationHash.map { $0 + (parsed.last4.map { ":" + $0 } ?? "") }
        let related = parsed.operationHash.map { hash in
            snapshot.drafts.filter {
                $0.operationHash == hash && ($0.last4 == nil || parsed.last4 == nil || $0.last4 == parsed.last4) &&
                    Self.isNear($0.eventAtEpochSeconds, envelope.postedAtEpochSeconds, within: Self.authorizationWindow)
            }
        } ?? []
        let waiting = related.filter { $0.awaitsSettlement == true && $0.status == .incomplete }
        let uniqueWaiting = waiting.count == 1 ? waiting.first : nil

        let isWallet = BankAccountDirectory.isWalletSource(envelope.sourceId, channel: envelope.channel)
        var effectiveOutcome = parsed.outcome
        var effectiveDirection = parsed.direction
        var effectiveKind = parsed.kind
        var effectiveAmount = parsed.amount
        var effectiveCleanedMerchant = parsed.cleanedMerchant
        var effectiveRawMerchant = parsed.rawMerchant
        var effectiveMerchantKey = parsed.merchantKey
        var effectiveDisplayName = parsed.displayName

        if isWallet {
            // §27.4 / W09: Wallet importo 0 o vuoto -> incomplete (mai teach o drop silenzioso)
            if effectiveOutcome == .teach || (effectiveAmount != nil && (effectiveAmount?.cents ?? 0) <= 0) {
                effectiveOutcome = .incomplete
                effectiveAmount = nil
                if effectiveDirection == .unknown { effectiveDirection = .out }
                if effectiveKind == .unknown { effectiveKind = .cardPayment }
                if effectiveDisplayName.isEmpty {
                    effectiveDisplayName = envelope.sourceLabel.isEmpty ? "Apple Wallet" : envelope.sourceLabel
                }
            } else if effectiveOutcome == .incomplete, let amt = effectiveAmount, amt.cents > 0,
                      effectiveDirection == .unknown, !parsed.awaitsSettlement {
                // §27.4 / W10: Google Wallet «€5.00 at Bar · Visa ••1234» senza verbo di verso -> uscita pagamento carta
                effectiveDirection = .out
                effectiveKind = .cardPayment
                let isForeign = amt.currency.caseInsensitiveCompare(appCurrency) != .orderedSame
                effectiveOutcome = isForeign ? .incomplete : .draft
                if effectiveCleanedMerchant == nil {
                    let bodyText = [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n")
                    if let mRange = bodyText.range(of: #"(?i)\b(?:at|presso)\s+([^\n·|]+)"#, options: .regularExpression) {
                        let raw = String(bodyText[mRange])
                            .replacingOccurrences(of: #"(?i)^(?:at|presso)\s+"#, with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleaned = BankMerchantNameCleaner.clean(raw)
                        if !cleaned.isEmpty {
                            effectiveRawMerchant = raw
                            effectiveCleanedMerchant = cleaned
                            effectiveMerchantKey = BankMerchantNameCleaner.memoryKey(cleanedMerchant: cleaned)
                            effectiveDisplayName = cleaned
                        }
                    }
                }
            }
        }

        switch effectiveOutcome {
        case .drop:
            if parsed.messageClass == .learnedIgnore, let signature = parsed.ignoreSignature {
                let hit = BankIgnoreHit(id: UUID().uuidString, scope: scope, source: envelope.sourceId,
                                        signature: signature, at: nowEpochSeconds)
                snapshot.pendingIgnoreHits = Array(((snapshot.pendingIgnoreHits ?? []) + [hit]).suffix(500))
                registerIgnored(sourceId: envelope.sourceId)
            }
            if parsed.releasesAuthorization, let releaseKey {
                var releases = snapshot.authorizationReleases ?? [:]
                releases[releaseKey] = nowEpochSeconds
                if releases.count > Self.maxActiveDrafts, let oldest = releases.min(by: { $0.value < $1.value }) {
                    releases.removeValue(forKey: oldest.key)
                }
                snapshot.authorizationReleases = releases
                if let waiting = uniqueWaiting,
                   let index = snapshot.drafts.firstIndex(where: { $0.id == waiting.id }) {
                    snapshot.drafts[index].status = .dismissed
                    snapshot.drafts[index].maskedText = nil
                    snapshot.drafts[index].resolvedAtEpochSeconds = nowEpochSeconds
                }
            }
            persist()
            return nil
        case .teach:
            if isOverSourceLimit(sourceId: envelope.sourceId, nowEpochSeconds: nowEpochSeconds) {
                registerIgnored(sourceId: envelope.sourceId)
                persist()
                return nil
            }
            let item = BankTeachItem(
                id: UUID().uuidString,
                sourceId: envelope.sourceId,
                sourceLabel: envelope.sourceLabel,
                maskedText: parsed.maskedTextForTeach ?? "",
                createdAtEpochSeconds: nowEpochSeconds,
                ignoreSignature: parsed.ignoreSignature,
                suggestsInternalTransfer: parsed.suggestsInternalTransfer ? true : nil
            )
            snapshot.teachItems.insert(item, at: 0)
            if snapshot.teachItems.count > Self.maxTeachItems {
                snapshot.teachItems = Array(snapshot.teachItems.prefix(Self.maxTeachItems))
            }
            persist()
            return nil
        case .draft, .incomplete:
            let wasReleased = releaseKey.flatMap { snapshot.authorizationReleases?[$0] } != nil ||
                parsed.operationHash.flatMap { snapshot.authorizationReleases?[$0] } != nil
            if parsed.awaitsSettlement {
                if wasReleased || related.contains(where: { $0.settledAuthorization == true }) {
                    persist()
                    return nil
                }
                if let matching = waiting.first(where: {
                    $0.amountCents == effectiveAmount?.cents && $0.currency == (effectiveAmount?.currency ?? appCurrency) &&
                        $0.direction == effectiveDirection && $0.last4 == parsed.last4 && $0.merchantKey == effectiveMerchantKey
                }), let index = snapshot.drafts.firstIndex(where: { $0.id == matching.id }) {
                    snapshot.drafts[index].duplicateCount += 1
                    persist()
                    return nil
                }
            }
            let settlesAuthorization = parsed.explicitSettlement && effectiveOutcome == .draft &&
                effectiveDirection == .out && effectiveKind == .cardPayment
            let replaces = settlesAuthorization ? uniqueWaiting : nil
            let deliveryHash = BankFingerprint.deliveryHash(envelope)
            if let deliveryHash,
               let index = snapshot.drafts.firstIndex(where: { $0.deliveryHash == deliveryHash }) {
                snapshot.drafts[index].duplicateCount += 1
                persist()
                return nil
            }

            // §27.4 / W06: aggiornamento importo (es. preautorizzazione carburante -> importo definitivo)
            if !isWallet, parsed.isAmountUpdate, let amt = effectiveAmount, amt.cents > 0 {
                let matches = snapshot.drafts.indices.filter { index in
                    let existing = snapshot.drafts[index]
                    return (existing.status == .pending || existing.status == .incomplete) &&
                    !BankWalletPairing.isWalletDraft(existing) &&
                    existing.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
                    existing.direction == effectiveDirection &&
                    existing.currency.caseInsensitiveCompare(amt.currency) == .orderedSame &&
                    (existing.last4 == nil || parsed.last4 == nil || existing.last4 == parsed.last4) &&
                    (parsed.previousAmountCents == nil || parsed.previousAmountCents == existing.amountCents) &&
                    ((existing.merchantKey != nil && existing.merchantKey == effectiveMerchantKey) ||
                        (parsed.previousAmountCents == nil && existing.preauthSuspect) ||
                        (parsed.operationHash != nil && parsed.operationHash == existing.operationHash)) &&
                    Self.isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, within: Self.authorizationWindow)
                }
                if matches.count == 1, let idx = matches.first {
                    snapshot.drafts[idx].amountCents = amt.cents
                    snapshot.drafts[idx].preauthSuspect = false
                    snapshot.drafts[idx].amountUpdated = true
                    snapshot.drafts[idx].maskedText = nil
                    if snapshot.drafts[idx].currency.caseInsensitiveCompare(appCurrency) == .orderedSame &&
                        snapshot.drafts[idx].direction != .unknown {
                        snapshot.drafts[idx].status = .pending
                    }
                    persist()
                    return snapshot.drafts[idx]
                }
            }

            if replaces == nil && isOverSourceLimit(sourceId: envelope.sourceId, nowEpochSeconds: nowEpochSeconds) {
                registerIgnored(sourceId: envelope.sourceId)
                persist()
                return nil
            }

            let notice = [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n")
            let transfer = BankTransferDraft.extendedSignals(in: notice)
            let accountEvidence = BankAccountEvidence.parse(
                notice,
                kind: effectiveKind,
                direction: effectiveDirection,
                ownTransfer: transfer.explicit,
                instrumentHint: envelope.instrumentHint,
                sourceId: envelope.sourceId,
                channel: envelope.channel
            )
            let effectiveLast4 = isWallet
                ? (accountEvidence.local.first(where: { $0.kind == .walletCard })?.suffix ?? parsed.last4)
                : parsed.last4
            let linkedAccountId = effectiveLast4.flatMap { last4 in
                snapshot.cardLinks.first {
                    $0.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame && $0.last4 == last4
                }?.accountId
            }
            let transferReference = transfer.explicit || effectiveKind == .transferIn || effectiveKind == .transferOut
                ? transfer.referenceHash : nil
            let maskedText: String? = parsed.matchedProfileId == nil && !isWallet
                ? BankTextNormalizer.maskForTeach(BankTextNormalizer.normalizeWorkingText(
                    title: envelope.title, subtitle: envelope.subtitle, body: envelope.body))
                : nil
            var draft = BankDraftItem(
                id: replaces?.id ?? UUID().uuidString,
                status: effectiveOutcome == .incomplete ? .incomplete : .pending,
                channel: envelope.channel,
                sourceId: envelope.sourceId,
                sourceLabel: envelope.sourceLabel,
                direction: effectiveDirection,
                kind: effectiveKind,
                amountCents: effectiveAmount?.cents,
                currency: effectiveAmount?.currency ?? appCurrency,
                last4: effectiveLast4,
                rawMerchant: effectiveRawMerchant,
                cleanedMerchant: effectiveCleanedMerchant,
                merchantKey: effectiveMerchantKey,
                displayName: effectiveDisplayName,
                suggestedCategory: parsed.ruleAppliedCategory ?? parsed.memoryAppliedCategory,
                suggestedAccountId: linkedAccountId,
                eventAtEpochSeconds: parsed.eventAtEpochSeconds,
                createdAtEpochSeconds: nowEpochSeconds,
                resolvedAtEpochSeconds: nil,
                preauthSuspect: parsed.preauthSuspect,
                isFromSms: envelope.channel == .iosSms,
                foreignCurrencyNotice: parsed.foreignCurrencyNotice,
                fingerprint: parsed.fingerprint,
                deliveryHash: deliveryHash,
                operationHash: parsed.operationHash,
                suggestsOwnTransfer: transfer.explicit ? true : nil,
                transferReferenceHash: transferReference,
                accountEvidence: accountEvidence,
                awaitsSettlement: parsed.awaitsSettlement ? true : nil,
                settledAuthorization: settlesAuthorization ? true : nil,
                duplicateCount: 0,
                possibleDuplicateOfId: nil,
                linkedTransactionId: nil,
                maskedText: maskedText,
                formatTitleKey: maskedText == nil ? nil : BankNotificationClassifier.titleKey(envelope),
                ignoreSignature: parsed.ignoreSignature,
                templateId: parsed.templateId,
                templateProvisional: parsed.templateId == nil ? nil : parsed.templateProvisional,
                fieldOrigins: parsed.amountFromTemplate ? ["amount": "template", "currency": "template"] : nil,
                counterpartyRole: parsed.counterpartyRole,
                amountAmbiguous: parsed.amountAmbiguous ? true : nil,
                isInstantTransfer: transfer.isInstant ? true : nil,
                hasFeeOrFxMarker: transfer.hasFeeOrFxMarker ? true : nil,
                declaredFeeCents: transfer.declaredFeeCents,
                selfTransferPhrase: transfer.selfTransferPhrase ? true : nil
            )

            if let amt = effectiveAmount {
                let existingSnaps: [DraftSnapshotForDedup] = snapshot.activeDrafts.compactMap { d in
                    guard d.awaitsSettlement != true, let c = d.amountCents else { return nil }
                    return DraftSnapshotForDedup(
                        id: d.id,
                        sourceId: d.sourceId,
                        channel: d.channel,
                        direction: d.direction,
                        amountCents: c,
                        currency: d.currency,
                        last4: d.last4,
                        eventAtEpochSeconds: d.eventAtEpochSeconds
                    )
                }
                let similar = snapshot.activeDrafts.first { existing in
                    existing.awaitsSettlement != true && existing.channel == envelope.channel &&
                        existing.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
                        existing.direction == effectiveDirection && existing.amountCents == amt.cents &&
                        existing.currency == amt.currency && existing.last4 == effectiveLast4 &&
                        existing.merchantKey == effectiveMerchantKey &&
                        Self.isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, within: 600)
                }
                draft.possibleDuplicateOfId = similar?.id ?? BankNotificationEngine.findCrossSourceDuplicate(
                    candidate: DraftSnapshotForDedup(
                        id: draft.id,
                        sourceId: draft.sourceId,
                        channel: draft.channel,
                        direction: draft.direction,
                        amountCents: amt.cents,
                        currency: amt.currency,
                        last4: draft.last4,
                        eventAtEpochSeconds: draft.eventAtEpochSeconds
                    ),
                    existingPending: existingSnaps
                )
            }

            if let replaces {
                snapshot.drafts.removeAll { $0.id == replaces.id }
            } else if snapshot.activeDrafts.count >= Self.maxActiveDrafts, let oldest = snapshot.activeDrafts.last {
                snapshot.drafts.removeAll { $0.id == oldest.id }
            }
            snapshot.drafts.append(draft)
            suspendConflictingSourceRules(for: draft)
            persist()
            return draft
        }
    }

    private static func isNear(_ first: Int64, _ second: Int64, within window: Int64) -> Bool {
        let (delta, overflow) = first.subtractingReportingOverflow(second)
        return !overflow && (-window...window).contains(delta)
    }

    func markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountSource: (sourceId: String, last4: String?)? = nil,
        accountId: String? = nil,
        learnMerchant: (rawCleaned: String, customName: String, categoryName: String?)? = nil,
        learnedCategoryID: String? = nil,
        accountObservations: [BankAccountObservation] = [],
        rememberIdentifier: Bool = false,
        linkAccountToSource: Bool = false,
        contradictedVerifiedAccount: Bool = false,
        reinforcedProbableAccount: Bool = false,
        contradictedProbableAccount: Bool = false,
        expectedProbableAccountId: String? = nil,
        formatConfirmation: BankFormatConfirmation? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let confirmedDraft: BankDraftItem? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }),
                  snapshot.drafts[idx].status == .pending || snapshot.drafts[idx].status == .incomplete,
                  snapshot.drafts[idx].awaitsSettlement != true else { return nil }
            snapshot.drafts[idx].status = .confirmed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[idx].linkedTransactionId = linkedTransactionId
            snapshot.drafts[idx].learnedAt = nil
            dissolveActivePairsContainingLocked(draftId: draftId)

            var learning = BankDraftLearningPayload(
                accountId: accountId,
                accountObservations: accountObservations.map(BankAccountObservationRecord.init),
                contradictedAccount: contradictedVerifiedAccount,
                rememberIdentifier: rememberIdentifier,
                linkAccountToSource: linkAccountToSource,
                reinforcedProbableAccount: reinforcedProbableAccount,
                contradictedProbableAccount: contradictedProbableAccount,
                expectedProbableAccountId: expectedProbableAccountId
            )
            if let src = rememberAccountSource, let accountId {
                snapshot.cardLinks.removeAll {
                    $0.sourceId.caseInsensitiveCompare(src.sourceId) == .orderedSame && $0.last4 == src.last4
                }
                snapshot.cardLinks.append(BankCardLink(sourceId: src.sourceId, last4: src.last4, accountId: accountId))
            }
            if let learn = learnMerchant,
               let key = BankMerchantNameCleaner.memoryKey(cleanedMerchant: learn.rawCleaned),
               !learn.customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let trimmedCustom = learn.customName.trimmingCharacters(in: .whitespacesAndNewlines)
                let rule = MerchantMemoryRule(
                    merchantKey: key,
                    rawExample: learn.rawCleaned,
                    customName: trimmedCustom,
                    categoryName: learn.categoryName,
                    updatedAtEpochSeconds: nowEpochSeconds
                )
                snapshot.merchantMemory.removeAll { $0.merchantKey == key }
                snapshot.merchantMemory.insert(rule, at: 0)
                if snapshot.merchantMemory.count > Self.maxMerchantMemory {
                    snapshot.merchantMemory = Array(snapshot.merchantMemory.prefix(Self.maxMerchantMemory))
                }
                learning.counterpartyKey = key
                learning.customName = trimmedCustom
                learning.changedName = trimmedCustom.caseInsensitiveCompare(learn.rawCleaned) != .orderedSame
                if let cat = learn.categoryName?.trimmingCharacters(in: .whitespacesAndNewlines), !cat.isEmpty {
                    learning.categoryId = learnedCategoryID ?? cat
                    learning.categoryLabel = cat
                    learning.changedCategory = true
                }
            }
            if let formatConfirmation, let linkedTransactionId, !linkedTransactionId.isEmpty {
                learning.formatFeedback = snapshot.drafts[idx].formatFeedback(for: formatConfirmation, at: nowEpochSeconds)
            }
            snapshot.drafts[idx].maskedText = nil
            snapshot.drafts[idx].pendingLearning = learning
            persist()
            return snapshot.drafts[idx]
        }()

        if let confirmedDraft, !memoryReadOnly {
            await applyLearningAndStamp(draft: confirmedDraft, nowEpochSeconds: nowEpochSeconds)
        }
    }

    /// Recupero §29.4.2 (M11): all'apertura ri-apprende in modo idempotente ogni bozza `confirmed`
    /// con `learnedAt == nil` e imposta `learnedAt = nowEpochSeconds`.
    @discardableResult
    func recoverPendingLearning(nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async -> Int {
        guard !memoryReadOnly else { return 0 }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        await flushIgnoreHits()
        let pending: [BankDraftItem] = {
            guard let fileLock = acquireFileLock() else { return [] }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            return snapshot.drafts.filter { $0.status == .confirmed && $0.learnedAt == nil }
        }()
        var recovered = 0
        for draft in pending {
            let applied = await applyLearningAndStamp(draft: draft, nowEpochSeconds: nowEpochSeconds)
            if applied { recovered += 1 }
        }
        return recovered
    }

    @discardableResult
    private func applyLearningAndStamp(draft: BankDraftItem, nowEpochSeconds: Int64) async -> Bool {
        let status = await memoryService.storeStatus()
        guard status == .ready || status == .corruptRecovered else { return false }
        let failuresBefore = await memoryService.failedWriteCount()

        let eventId = "\(draft.id)|confirm"
        let at = draft.resolvedAtEpochSeconds ?? nowEpochSeconds
        let payload = draft.pendingLearning

        // 1. Osservazioni e associazioni conto -> MemoryService (§27.5, §29.8)
        let sourceKey = BankAccountDirectory.sourceKey(draft.sourceId)
        if let chosenAccountId = payload?.accountId, !chosenAccountId.isEmpty,
           BankAccountDirectory.isConcreteSource(sourceKey) {
            let localIds = draft.accountEvidence?.local ?? []
            if payload?.contradictedAccount == true {
                // §27.2.8 / A12: conferma di un conto diverso dal verified -> il verified passa a `suspended`
                for id in localIds {
                    _ = await memoryService.contradictAccount(
                        sourceKey: sourceKey,
                        kind: MemoryIdentifierKind(id.kind),
                        suffix: id.suffix,
                        chosenAccountId: chosenAccountId,
                        eventId: "\(eventId)|contradict|\(id.kind.rawValue)|\(id.suffix)",
                        at: at
                    )
                }
            }
            if payload?.rememberIdentifier == true,
               draft.accountEvidence?.ambiguous != true,
               draft.accountEvidence?.settlement != true {
                // §27.5 / A06 / A12 / W05: verifica l'identificativo verso il conto scelto e revoca eventuali sospesi
                for id in localIds {
                    _ = await memoryService.verifyAccountAndRevokeSuspended(
                        sourceKey: sourceKey,
                        kind: MemoryIdentifierKind(id.kind),
                        suffix: id.suffix,
                        accountId: chosenAccountId,
                        eventId: "\(eventId)|verify|\(id.kind.rawValue)|\(id.suffix)",
                        at: at,
                        origin: "inbox"
                    )
                }
            }
            if payload?.linkAccountToSource == true {
                // §27.2.5 / A07 / A11: aggiunge il conto a scope(source)
                _ = await memoryService.recordSourceScope(
                    sourceKey: sourceKey,
                    accountId: chosenAccountId,
                    eventId: "\(eventId)|scope",
                    at: at,
                    origin: "inbox"
                )
            }
            if payload?.contradictedProbableAccount == true,
               let expectedProbable = payload?.expectedProbableAccountId,
               !expectedProbable.isEmpty {
                _ = await memoryService.contradictSourceUsage(
                    sourceKey: sourceKey,
                    expectedAccountId: expectedProbable,
                    eventId: "\(eventId)|probable-contradict",
                    at: at
                )
            }
            if localIds.isEmpty || payload?.reinforcedProbableAccount == true {
                // §27.5 / A01-A03: rinforza uso fonte -> conto per consolidamento (3 conferme) e ordinamento lista
                _ = await memoryService.confirmSourceUsage(
                    sourceKey: sourceKey,
                    accountId: chosenAccountId,
                    eventId: "\(eventId)|source-usage",
                    at: at,
                    origin: "inbox"
                )
            }
        }
        if payload?.rememberIdentifier != true, let obsRecords = payload?.accountObservations, !obsRecords.isEmpty {
            let observations = obsRecords.map { BankAccountObservation(accountId: $0.accountId, role: $0.evidenceRole) }
            if let updatedLinks = computeUpdatedObservationLinks(observations, for: draft, now: at) {
                if await memoryService.replaceAccountLinks(updatedLinks, now: at) {
                    snapshot.accountLinks = updatedLinks
                }
            }
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        // 2. Titolo e categoria appresi per campo indipendente (§29.4.3, idempotente su eventId)
        if let cp = payload?.counterpartyKey ?? draft.merchantKey, !cp.isEmpty {
            if let customName = payload?.customName, !customName.isEmpty {
                if payload?.changedName == true {
                    _ = await memoryService.correctTitle(
                        counterpartyKey: cp, title: customName, eventId: eventId, at: at, origin: "inbox"
                    )
                } else {
                    _ = await memoryService.confirmTitle(
                        counterpartyKey: cp, title: customName, eventId: eventId, at: at, origin: "inbox"
                    )
                }
            }
            if let catId = payload?.categoryId, !catId.isEmpty, draft.direction != .unknown {
                if payload?.changedCategory == true {
                    _ = await memoryService.correctCategory(
                        counterpartyKey: cp, direction: draft.direction,
                        categoryId: catId, categoryLabel: payload?.categoryLabel,
                        eventId: eventId, at: at, origin: "inbox"
                    )
                } else {
                    _ = await memoryService.confirmCategory(
                        counterpartyKey: cp, direction: draft.direction,
                        categoryId: catId, categoryLabel: payload?.categoryLabel,
                        eventId: eventId, at: at, origin: "inbox"
                    )
                }
            }
        }

        if let feedback = draft.pendingLearning?.formatFeedback,
           !(await memoryService.learnBankFormat(sourceKey: draft.sourceId, feedback: feedback, eventId: eventId, at: at)) {
            return false
        }

        // 3. Marca `learnedAt` sulla bozza e pulisce il payload temporaneo, solo se nessuna scrittura è fallita:
        //    altrimenti la bozza resta da recuperare al prossimo avvio (§29.4.2). I rifiuti voluti (testo sensibile)
        //    non sono errori di scrittura e non bloccano il timbro.
        guard await memoryService.failedWriteCount() == failuresBefore else { return false }
        if let fileLock = acquireFileLock() {
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if let idx = snapshot.drafts.firstIndex(where: { $0.id == draft.id }) {
                snapshot.drafts[idx].learnedAt = nowEpochSeconds
                snapshot.drafts[idx].pendingLearning = nil
                persist()
            }
        }
        return true
    }

    /// «Dimentica tutto» (§29.6, M10): azzera solo la memoria SQLite dell'account corrente.
    /// Cassetta e movimenti SwiftData restano intatti.
    func forgetMemory() async {
        guard !memoryReadOnly else { return }
        await memoryService.forgetAll()
        await syncAccountLinksFromMemory()
    }

    // MARK: - Strato 3 & Wallet Actions (§27, S-83w1)

    /// Risposta «Sì» a una domanda in linea (A05 «La carta ••X è di Y?», W04 «Nel Wallet ••9876 è ••1234 di X?»).
    @discardableResult
    func verifyIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "inline|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.verifyAccountAndRevokeSuspended(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "inline_question"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Registra un collegamento `assumed` (usato da Wallet / test W01, W10, W11).
    @discardableResult
    func recordAssumedIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "assumed|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.recordAssumedAccount(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "wallet"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Aggiunge un conto a `scope(source)` (§27.2.5, A07, A11).
    @discardableResult
    func recordSourceScope(
        sourceId: String,
        accountId: UUID,
        eventId: String = "scope|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordSourceScope(
            sourceKey: sourceId,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "scope"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Interruttore «Pagamenti col telefono (Wallet)» in Conti (§27.4, W01).
    @discardableResult
    func setWalletEnabled(
        accountId: UUID,
        enabled: Bool,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        customLast4: String? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let verifiedCardSuffixes = (snapshot.associationEdges ?? [])
            .filter { $0.accountId == accountId && $0.kind == .card && $0.state == .verified && $0.enabled }
            .map(\.suffix)
        let ok = await memoryService.setWalletEnabled(
            accountId: accountId.uuidString,
            enabled: enabled,
            walletSourceKey: walletSourceId,
            cardSuffixes: verifiedCardSuffixes,
            customLast4: customLast4,
            eventId: "wallet-toggle|\(accountId.uuidString)|\(nowEpochSeconds)",
            at: nowEpochSeconds
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Verifica col primo pagamento vero (§27.4, W03): se una coppia Wallet+banca ha un `walletCard` `assumed`
    /// verso lo stesso conto verificato della banca, lo promuove automaticamente a `verified` senza domande.
    @discardableResult
    func reconcileWalletPairs(
        activeAccountIDs: Set<UUID>,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> [BankWalletPairMatch] {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let edges = snapshot.activeAssociationEdges
        let pairs = BankWalletPairing.pairs(
            in: snapshot.activeDrafts,
            edges: edges,
            activeAccountIDs: activeAccountIDs,
            suspendedSourceOnlyRules: snapshot.suspendedAccountRules ?? []
        )
        guard !memoryReadOnly else { return pairs }
        var promoted = false
        for pair in pairs {
            if let suffix = pair.autoVerifyWalletSuffix, let bankAccId = pair.bankAccountId,
               let walletDraft = snapshot.activeDrafts.first(where: { $0.id == pair.walletDraftId }) {
                let ok = await memoryService.promoteAssumedWalletCard(
                    walletSourceKey: walletDraft.sourceId,
                    suffix: suffix,
                    accountId: bankAccId.uuidString,
                    eventId: "wallet-auto-verify|\(pair.walletDraftId)|\(pair.bankDraftId)",
                    at: nowEpochSeconds
                )
                if ok { promoted = true }
            }
        }
        if promoted {
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
        return pairs
    }

    /// «Tieni uno solo» su coppia Wallet + banca (§27.4, W03, W04, W08):
    /// resta la bozza della banca (che eredita l'esercente del Wallet se il suo è vuoto),
    /// la bozza Wallet diventa `dismissed` con `duplicateOfId = bankDraftId`.
    @discardableResult
    func keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: (walletSourceId: String, walletSuffix: String, accountId: UUID)? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> BankDraftItem? {
        if let link = verifyDeviceCard, !memoryReadOnly {
            _ = await memoryService.verifyAccountAndRevokeSuspended(
                sourceKey: link.walletSourceId,
                kind: .walletCard,
                suffix: link.walletSuffix,
                accountId: link.accountId.uuidString,
                eventId: "wallet-device-link|\(walletDraftId)|\(bankDraftId)",
                at: nowEpochSeconds,
                origin: "wallet_pair_question"
            )
        }
        let keptBank: BankDraftItem? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }),
                  let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) else { return nil }
            let wallet = snapshot.drafts[wIdx]
            let bankHasNoMerchant = snapshot.drafts[bIdx].cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
            if bankHasNoMerchant, let wCleaned = wallet.cleanedMerchant, !wCleaned.isEmpty {
                snapshot.drafts[bIdx].rawMerchant = wallet.rawMerchant
                snapshot.drafts[bIdx].cleanedMerchant = wCleaned
                snapshot.drafts[bIdx].merchantKey = wallet.merchantKey
                snapshot.drafts[bIdx].displayName = wallet.displayName.isEmpty ? wCleaned : wallet.displayName
                snapshot.drafts[bIdx].merchantInheritedFromWallet = true
            }
            snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            snapshot.drafts[wIdx].status = .dismissed
            snapshot.drafts[wIdx].maskedText = nil
            snapshot.drafts[wIdx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[wIdx].duplicateOfId = bankDraftId
            snapshot.drafts[wIdx].possibleDuplicateOfId = bankDraftId
            persist()
            return snapshot.drafts[bIdx]
        }()
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return keptBank
    }

    /// «Sono due pagamenti» su coppia Wallet + banca (§27.4): separa le due bozze.
    func separateWalletPair(walletDraftId: String, bankDraftId: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }) {
            snapshot.drafts[wIdx].walletPairDismissed = true
            if snapshot.drafts[wIdx].possibleDuplicateOfId == bankDraftId {
                snapshot.drafts[wIdx].possibleDuplicateOfId = nil
            }
        }
        if let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) {
            snapshot.drafts[bIdx].walletPairDismissed = true
            if snapshot.drafts[bIdx].possibleDuplicateOfId == walletDraftId {
                snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            }
        }
        persist()
    }

    func accountLinkState(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID
    ) async -> MemoryEdgeState? {
        guard let normalized = kind.normalizedSuffix(suffix) else { return nil }
        return await memoryService.accountLinkState(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString
        )
    }

    func dismissDraft(draftId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].maskedText = nil
            snapshot.drafts[idx].pairId = nil
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        }
        dissolveActivePairsContainingLocked(draftId: draftId)
        persist()
    }

    // MARK: - Strato 4 · Transfer Pairing Actions (§28, S-83g1)

    private func dissolveActivePairsContainingLocked(draftId: String) {
        guard var pairs = snapshot.transferPairs else { return }
        var clearedDraftIds = Set<String>()
        pairs.removeAll { pair in
            guard (pair.state == .proposed || pair.state == .fused),
                  pair.debitDraftId == draftId || pair.creditDraftId == draftId else { return false }
            clearedDraftIds.insert(pair.debitDraftId)
            clearedDraftIds.insert(pair.creditDraftId)
            return true
        }
        for i in snapshot.drafts.indices where clearedDraftIds.contains(snapshot.drafts[i].id) {
            snapshot.drafts[i].pairId = nil
        }
        snapshot.transferPairs = pairs.isEmpty ? nil : pairs
    }

    /// §28.5: calcola l'abbinamento trasferimenti ad app aperta (mai nel processo di ricezione). Idempotente.
    @discardableResult
    func reconcileTransferPairs(
        activeAccounts: [BankAccountSummary],
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        extraPersonAliases: Set<String> = [],
        pruneExpired: Bool = false
    ) async -> BankTransferPairingResult {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let activeAccountIds = Set(activeAccounts.map(\.id))
        let result: BankTransferPairingResult = {
            guard let fileLock = acquireFileLock() else {
                return BankTransferPairingResult(pairs: snapshot.transferPairs ?? [], ambiguousChoices: [])
            }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if pruneExpired {
                prune(nowEpochSeconds: nowEpochSeconds)
            }
            let edges = snapshot.activeAssociationEdges.filter { activeAccountIds.contains($0.accountId) }
            let suspended = snapshot.suspendedAccountRules ?? []
            let walletPairs = BankWalletPairing.pairs(
                in: snapshot.activeDrafts,
                edges: edges,
                activeAccountIDs: activeAccountIds,
                suspendedSourceOnlyRules: suspended
            )
            let walletPairedIds = Set(walletPairs.flatMap { [$0.walletDraftId, $0.bankDraftId] })

            var resolvedAccounts: [String: BankTransferSideAccount] = [:]
            for draft in snapshot.activeDrafts {
                let src = BankAccountDirectory.sourceKey(draft.sourceId)
                var scopeIds = Set<UUID>()
                if BankAccountDirectory.isConcreteSource(src) {
                    for (rawId, conn) in snapshot.accountConnections ?? [:] where conn.enabled && conn.source == src {
                        if let u = UUID(uuidString: rawId), activeAccountIds.contains(u) { scopeIds.insert(u) }
                    }
                    for rawId in snapshot.sourceScopes?[src] ?? [] {
                        if let u = UUID(uuidString: rawId), activeAccountIds.contains(u) { scopeIds.insert(u) }
                    }
                }
                let assoc = BankAccountAssociationResolver.resolve(
                    draft: draft,
                    role: .local,
                    edges: edges,
                    activeAccounts: activeAccounts,
                    scopeAccountIds: scopeIds,
                    sourceUsage: snapshot.sourceUsage?[src] ?? [],
                    suspendedSourceOnlyRules: suspended,
                    walletConflict: walletPairs.contains { ($0.walletDraftId == draft.id || $0.bankDraftId == draft.id) && $0.conflictOnBoth },
                    nowEpochSeconds: nowEpochSeconds
                )
                let resolvedId: String? = (assoc.state == .verified || assoc.state == .probable) ? assoc.accountId?.uuidString : nil
                resolvedAccounts[draft.id] = BankTransferSideAccount(
                    accountId: resolvedId,
                    isVerified: assoc.state == .verified,
                    scopeAccountIds: Set(scopeIds.map(\.uuidString))
                )
            }

            let allPersonAliases = (snapshot.memoryPersonAliases ?? []).union(extraPersonAliases)
            let evaluated = BankTransferPairing.evaluate(
                activeDrafts: snapshot.activeDrafts,
                existingPairs: snapshot.transferPairs ?? [],
                resolvedAccounts: resolvedAccounts,
                verifiedLinks: edges,
                selfNames: snapshot.memorySelfNames ?? [],
                personAliases: allPersonAliases,
                normalHistoryCounterparties: snapshot.memoryNormalHistoryCounterparties ?? [],
                learnedTransferPairs: snapshot.memoryTransferPairs ?? [],
                walletPairedDraftIds: walletPairedIds,
                nowEpochSeconds: nowEpochSeconds
            )

            var activePairByDraft: [String: String] = [:]
            for pair in evaluated.activePairs {
                activePairByDraft[pair.debitDraftId] = pair.id
                activePairByDraft[pair.creditDraftId] = pair.id
            }
            var changed = (snapshot.transferPairs ?? []) != evaluated.pairs
            snapshot.transferPairs = evaluated.pairs.isEmpty ? nil : evaluated.pairs
            for idx in snapshot.drafts.indices {
                let d = snapshot.drafts[idx]
                let expected: String? = (d.status == .pending || d.status == .incomplete) ? activePairByDraft[d.id] : nil
                if snapshot.drafts[idx].pairId != expected {
                    snapshot.drafts[idx].pairId = expected
                    changed = true
                }
            }
            if changed || pruneExpired {
                persist()
            }
            return evaluated
        }()
        return result
    }

    /// T02: l'utente tocca «Sì, è un trasferimento» su una coppia T2 -> promossa a T1 fusa (`userPromoted`).
    @discardableResult
    func promoteTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) -> BankTransferPair? {
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard var pairs = snapshot.transferPairs,
              let idx = pairs.firstIndex(where: { $0.id == pairId && $0.state == .proposed }) else { return nil }
        pairs[idx].tier = .fused
        pairs[idx].state = .fused
        pairs[idx].reason = .userPromoted
        let promoted = pairs[idx]
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == promoted.debitDraftId || snapshot.drafts[i].id == promoted.creditDraftId {
            snapshot.drafts[i].pairId = promoted.id
        }
        persist()
        return promoted
    }

    /// T05: l'utente sceglie una coppia dalla lista «Quale di questi?» -> crea una coppia T1 fusa (`userPromoted`).
    @discardableResult
    func promoteDraftsAsTransferPair(
        debitDraftId: String,
        creditDraftId: String,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BankTransferPair? {
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard let debit = snapshot.activeDrafts.first(where: { $0.id == debitDraftId }),
              let credit = snapshot.activeDrafts.first(where: { $0.id == creditDraftId }) else { return nil }
        let pid = BankTransferPairing.pairID(first: debit.id, second: credit.id)
        var pairs = snapshot.transferPairs ?? []
        pairs.removeAll { $0.id == pid && $0.state != .confirmed }
        let fee: Int64? = {
            guard let c1 = debit.amountCents, let c2 = credit.amountCents, c1 > c2 else { return nil }
            return c1 - c2
        }()
        let pair = BankTransferPair(
            id: pid,
            debitDraftId: debit.id,
            creditDraftId: credit.id,
            tier: .fused,
            reason: .userPromoted,
            state: .fused,
            createdAtEpochSeconds: nowEpochSeconds,
            feeCents: fee
        )
        pairs.append(pair)
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == debit.id || snapshot.drafts[i].id == credit.id {
            snapshot.drafts[i].pairId = pid
        }
        persist()
        return pair
    }

    /// T03 / T18 / T24: «No, sono due movimenti» oppure «Separa» -> coppia `rejected`, bozze tornano normali, mai più proposta.
    func rejectTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard var pairs = snapshot.transferPairs,
              let idx = pairs.firstIndex(where: { $0.id == pairId }) else { return }
        let debitId = pairs[idx].debitDraftId
        let creditId = pairs[idx].creditDraftId
        let debitDraft = snapshot.drafts.first(where: { $0.id == debitId })
        let creditDraft = snapshot.drafts.first(where: { $0.id == creditId })
        let cpKey: String? = {
            if let d = debitDraft, let c = creditDraft {
                return BankTransferPairing.primaryCounterpartyKey(debit: d, credit: c)
            }
            return nil
        }()
        pairs[idx].state = .rejected
        pairs[idx].rejectedAtEpochSeconds = nowEpochSeconds
        pairs[idx].rejectedCounterpartyKey = cpKey
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == debitId || snapshot.drafts[i].id == creditId {
            snapshot.drafts[i].pairId = nil
            var rejected = snapshot.drafts[i].rejectedPairIds ?? []
            if !rejected.contains(pairId) { rejected.append(pairId) }
            snapshot.drafts[i].rejectedPairIds = rejected
        }
        persist()
    }

    /// Marca una coppia trasferimento e le due bozze come confermate, e apprende S9 `transfer_pair` in memoria (§28.5).
    func markTransferPairConfirmed(
        pairId: String,
        debitDraftId: String,
        creditDraftId: String,
        debitTransactionId: String,
        creditTransactionId: String,
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async {
        let updated: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if var pairs = snapshot.transferPairs, let idx = pairs.firstIndex(where: { $0.id == pairId }) {
                pairs[idx].state = .confirmed
                snapshot.transferPairs = pairs
            }
            for i in snapshot.drafts.indices {
                if snapshot.drafts[i].id == debitDraftId {
                    snapshot.drafts[i].status = .confirmed
                    snapshot.drafts[i].resolvedAtEpochSeconds = nowEpochSeconds
                    snapshot.drafts[i].linkedTransactionId = debitTransactionId
                    snapshot.drafts[i].maskedText = nil
                    snapshot.drafts[i].pairId = pairId
                    snapshot.drafts[i].learnedAt = nowEpochSeconds
                } else if snapshot.drafts[i].id == creditDraftId {
                    snapshot.drafts[i].status = .confirmed
                    snapshot.drafts[i].resolvedAtEpochSeconds = nowEpochSeconds
                    snapshot.drafts[i].linkedTransactionId = creditTransactionId
                    snapshot.drafts[i].maskedText = nil
                    snapshot.drafts[i].pairId = pairId
                    snapshot.drafts[i].learnedAt = nowEpochSeconds
                }
            }
            return persist()
        }()
        if updated, !memoryReadOnly {
            let eventId = "transfer-pair|\(pairId)|confirm"
            _ = await memoryService.confirmTransferPair(
                debitAccountId: debitAccountId,
                creditAccountId: creditAccountId,
                counterpartyKey: counterpartyKey,
                eventId: eventId,
                at: nowEpochSeconds,
                origin: "transfer_pair"
            )
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
    }

    /// T10 Annulla: riporta una bozza confermata a `pending` e invalida l'evidenza in memoria (§29.4.6).
    func revertDraftToPending(draftId: String, undoEventId: String? = nil) async {
        let reverted: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) else { return false }
            snapshot.drafts[idx].status = .pending
            snapshot.drafts[idx].linkedTransactionId = nil
            snapshot.drafts[idx].resolvedAtEpochSeconds = nil
            snapshot.drafts[idx].learnedAt = nil
            snapshot.drafts[idx].pendingLearning = nil
            return persist()
        }()
        if reverted, !memoryReadOnly {
            if let undoEventId, !undoEventId.isEmpty {
                _ = await memoryService.undo(eventId: undoEventId)
            }
            _ = await memoryService.undo(eventId: "\(draftId)|confirm")
            await syncAccountLinksFromMemory()
        }
    }

    @discardableResult
    func recordSelfName(_ name: String, eventId: String = "self|\(UUID().uuidString)", at: Int64 = Int64(Date().timeIntervalSince1970)) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordSelfName(name, eventId: eventId, at: at)
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

    @discardableResult
    func recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String?,
        eventId: String = "person|\(UUID().uuidString)",
        at: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordPersonAlias(
            counterpartyKey: counterpartyKey,
            personId: personId,
            personLabel: personLabel,
            eventId: eventId,
            at: at
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

    @discardableResult
    func recordLearnedTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String = "transfer-learn|\(UUID().uuidString)",
        at: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.correctTransferPair(
            debitAccountId: debitAccountId,
            creditAccountId: creditAccountId,
            counterpartyKey: counterpartyKey,
            eventId: eventId,
            at: at,
            origin: "transfer"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

    func clearPossibleDuplicateFlag(draftId: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].possibleDuplicateOfId = nil
        }
        persist()
    }

    /// «È questo»: la bozza coincide con un movimento già registrato. La bozza viene scartata
    /// e collegata a quel movimento (nessun nuovo movimento).
    func linkDraftToExistingTransaction(
        draftId: String,
        transactionId: String,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].maskedText = nil
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[idx].linkedTransactionId = transactionId
        }
        persist()
    }

    /// «È un altro»: azzera il sospetto di doppione con i movimenti esistenti.
    func dismissExistingMatchFlag(draftId: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].existingMatchDismissed = true
        }
        persist()
    }

    func deleteMerchantMemory(merchantKey: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        snapshot.merchantMemory.removeAll { $0.merchantKey == merchantKey }
        persist()
    }

    private func flushIgnoreHits() async {
        guard !memoryReadOnly else { return }
        let scope = await memoryService.currentScope()
        let hits: [BankIgnoreHit] = {
            guard let fileLock = acquireFileLock() else { return [] }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            return (snapshot.pendingIgnoreHits ?? []).filter { $0.scope == scope }
        }()
        guard !hits.isEmpty, await memoryService.recordBankIgnoreHits(hits, scope: scope),
              let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        let ids = Set(hits.map(\.id))
        snapshot.pendingIgnoreHits?.removeAll { ids.contains($0.id) }
        if snapshot.pendingIgnoreHits?.isEmpty == true { snapshot.pendingIgnoreHits = nil }
        persist()
    }

    /// Operazione del motore per bozze e voci «Da insegnare». La memoria è l'unico archivio delle regole.
    @discardableResult
    func ignoreMessages(like id: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async -> Bool {
        guard !memoryReadOnly else { return false }
        let target: (source: String, signature: String)? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if let draft = snapshot.activeDrafts.first(where: { $0.id == id }), let signature = draft.ignoreSignature {
                return (draft.sourceId, signature)
            }
            if let item = snapshot.teachItems.first(where: { $0.id == id }), let signature = item.ignoreSignature {
                return (item.sourceId, signature)
            }
            return nil
        }()
        guard let target, await memoryService.recordIgnoreSignature(sourceKey: target.source, signature: target.signature,
                                                                  at: nowEpochSeconds) else { return false }
        guard let fileLock = acquireFileLock() else { return false }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        snapshot.drafts.removeAll { $0.id == id && ($0.status == .pending || $0.status == .incomplete) }
        snapshot.teachItems.removeAll { $0.id == id }
        return persist()
    }

    func dismissTeachItem(id: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        snapshot.teachItems.removeAll { $0.id == id }
        persist()
    }

    /// Svuota la cassetta e i collegamenti legacy dell'utente corrente. La memoria dell'account viene cancellata
    /// solo con `deleteMemory` (elimina account, «Cancella tutto»); al logout resta nel suo file (§6.3, §29.6).
    func clearAll(legacyDefaultsSuite: String? = nil, deleteMemory: Bool = true) async {
        let clearedInbox: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            snapshot = BankInboxSnapshot()
            snapshot.accountLinks = []
            // Il file legacy dei collegamenti appartiene all'utente che esce: va svuotato, altrimenti l'import
            // una tantum e il ripiego in sola lettura lo passerebbero all'account successivo.
            return persist() && clearLegacyAccountLinks()
        }()
        if clearedInbox, let defaults = legacyDefaultsSuite.map(UserDefaults.init(suiteName:)) ?? .standard {
            AccountNotificationLinkStore.clearAll(defaults: defaults)
        }
        if deleteMemory, !memoryReadOnly {
            await memoryService.forgetAll()
            await syncAccountLinksFromMemory()
        }
    }

    /// Conta le voci (bozze + non riconosciute) create dalla sorgente nell'ultima ora e nell'ultimo giorno.
    private func isOverSourceLimit(sourceId: String, nowEpochSeconds: Int64) -> Bool {
        let createdTimes =
            snapshot.drafts.filter { $0.sourceId.caseInsensitiveCompare(sourceId) == .orderedSame }.map(\.createdAtEpochSeconds)
            + snapshot.teachItems.filter { $0.sourceId.caseInsensitiveCompare(sourceId) == .orderedSame }.map(\.createdAtEpochSeconds)
        let lastHour = createdTimes.filter { nowEpochSeconds - $0 < 3_600 }.count
        let lastDay = createdTimes.filter { nowEpochSeconds - $0 < 86_400 }.count
        return lastHour >= Self.maxEntriesPerSourcePerHour || lastDay >= Self.maxEntriesPerSourcePerDay
    }

    private func registerIgnored(sourceId: String) {
        guard let idx = snapshot.sourceHealth.firstIndex(where: { $0.sourceId == sourceId }) else { return }
        snapshot.sourceHealth[idx].ignoredCount += 1
    }

    private func prune(nowEpochSeconds: Int64) {
        snapshot.pendingIgnoreHits?.removeAll { nowEpochSeconds - $0.at > 90 * 86_400 }
        snapshot.authorizationReleases = snapshot.authorizationReleases?.filter {
            Self.isNear(nowEpochSeconds, $0.value, within: Self.authorizationWindow)
        }
        snapshot.drafts.removeAll { d in
            guard d.status == .pending || d.status == .incomplete else { return false }
            return (nowEpochSeconds - d.createdAtEpochSeconds) > Self.pendingTTLSeconds
        }
        snapshot.drafts.removeAll { d in
            guard d.status == .confirmed || d.status == .dismissed else { return false }
            let ref = d.resolvedAtEpochSeconds ?? d.createdAtEpochSeconds
            return (nowEpochSeconds - ref) > Self.confirmedTTLSeconds
        }
        for index in snapshot.drafts.indices where nowEpochSeconds - snapshot.drafts[index].createdAtEpochSeconds > 604_800 {
            snapshot.drafts[index].maskedText = nil
        }
        snapshot.teachItems.removeAll { (nowEpochSeconds - $0.createdAtEpochSeconds) > Self.teachTTLSeconds }
        // T19: scioglie le coppie attive se una delle due bozze è scaduta o sparita
        if var pairs = snapshot.transferPairs {
            let activeIds = Set(snapshot.activeDrafts.map(\.id))
            var dissolvedDraftIds = Set<String>()
            pairs.removeAll { pair in
                switch pair.state {
                case .proposed, .fused:
                    let stillValid = activeIds.contains(pair.debitDraftId) && activeIds.contains(pair.creditDraftId)
                    if !stillValid {
                        dissolvedDraftIds.insert(pair.debitDraftId)
                        dissolvedDraftIds.insert(pair.creditDraftId)
                    }
                    return !stillValid
                case .rejected:
                    let eitherActive = activeIds.contains(pair.debitDraftId) || activeIds.contains(pair.creditDraftId)
                    let refTime = pair.rejectedAtEpochSeconds ?? pair.createdAtEpochSeconds
                    return !eitherActive && (nowEpochSeconds - refTime) > BankTransferPairing.rejectedCounterpartyCooldownSeconds
                case .confirmed:
                    let allIds = Set(snapshot.drafts.map(\.id))
                    return !allIds.contains(pair.debitDraftId) && !allIds.contains(pair.creditDraftId)
                }
            }
            for i in snapshot.drafts.indices where dissolvedDraftIds.contains(snapshot.drafts[i].id) {
                snapshot.drafts[i].pairId = nil
            }
            snapshot.transferPairs = pairs.isEmpty ? nil : pairs
        }
    }
}

/// Bridge `@MainActor @Observable` per osservare `BankInboxStore` dalle viste SwiftUI.
@MainActor
@Observable
final class BankInboxViewModel {
    static let shared: BankInboxViewModel = {
        let viewModel = BankInboxViewModel()
        // The observer and its opaque reference both live for the lifetime of the app.
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(viewModel).toOpaque(),
            { _, reference, _, _, _ in
                guard let reference else { return }
                let viewModel = Unmanaged<BankInboxViewModel>.fromOpaque(reference).takeUnretainedValue()
                Task { @MainActor in await viewModel.reload() }
            },
            BankInboxStore.connectionReceiptNotification as CFString, nil, .deliverImmediately
        )
        return viewModel
    }()

    private(set) var snapshot: BankInboxSnapshot = BankInboxSnapshot()
    private(set) var lastTransferPairing: BankTransferPairingResult? = nil
    private let store: BankInboxStore

    init(store: BankInboxStore = .shared) {
        self.store = store
    }

    func reload() async {
        _ = await store.recoverPendingLearning()
        snapshot = await store.reloadFromDisk()
    }

    func forgetMemory() async {
        await store.forgetMemory()
        snapshot = await store.currentSnapshot()
    }

    func refreshMemoryProjection() async {
        snapshot = await store.reloadFromDisk()
    }

    func setEnabled(_ enabled: Bool, clearDraftsOnDisable: Bool = false) async {
        await store.setEnabled(enabled, clearDraftsOnDisable: clearDraftsOnDisable)
        snapshot = await store.currentSnapshot()
    }

    func dismissDraft(_ id: String) async {
        await store.dismissDraft(draftId: id)
        snapshot = await store.currentSnapshot()
    }

    func clearPossibleDuplicate(_ id: String) async {
        await store.clearPossibleDuplicateFlag(draftId: id)
        snapshot = await store.currentSnapshot()
    }

    func linkToExistingTransaction(draftId: String, transactionId: String) async {
        await store.linkDraftToExistingTransaction(draftId: draftId, transactionId: transactionId)
        snapshot = await store.currentSnapshot()
    }

    func dismissExistingMatch(_ id: String) async {
        await store.dismissExistingMatchFlag(draftId: id)
        snapshot = await store.currentSnapshot()
    }

    func deleteMerchantMemory(_ key: String) async {
        await store.deleteMerchantMemory(merchantKey: key)
        snapshot = await store.currentSnapshot()
    }

    func dismissTeachItem(_ id: String) async {
        await store.dismissTeachItem(id: id)
        snapshot = await store.currentSnapshot()
    }

    func clearAll(deleteMemory: Bool = true) async {
        await store.clearAll(deleteMemory: deleteMemory)
        snapshot = await store.currentSnapshot()
    }

    func injectDemoNotification(title: String, body: String, sourceLabel: String = "UniCredit", sourceId: String = "unicredit") async {
        let env = BankNotificationEnvelope(
            channel: .iosNotification,
            sourceId: sourceId,
            sourceLabel: sourceLabel,
            title: title,
            subtitle: "",
            body: body,
            postedAtEpochSeconds: Int64(Date().timeIntervalSince1970)
        )
        _ = await store.ingest(envelope: env)
        snapshot = await store.currentSnapshot()
    }

    func saveConnection(_ connection: BankNotificationConnection, for accountID: UUID,
                        links: [BankAccountLink] = []) async -> Bool {
        let saved = await store.saveConnection(connection, for: accountID, links: links)
        snapshot = await store.currentSnapshot()
        return saved
    }

    func saveAccountLink(_ link: BankAccountLink) async -> Bool {
        let saved = await store.saveAccountLink(link, requiresEnabled: true)
        snapshot = await store.currentSnapshot()
        return saved
    }

    func markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountSource: (sourceId: String, last4: String?)?,
        accountId: String?,
        learnMerchant: (rawCleaned: String, customName: String, categoryName: String?)?,
        learnedCategoryID: String? = nil,
        accountObservations: [BankAccountObservation] = [],
        rememberIdentifier: Bool = false,
        linkAccountToSource: Bool = false,
        contradictedVerifiedAccount: Bool = false,
        reinforcedProbableAccount: Bool = false,
        contradictedProbableAccount: Bool = false,
        expectedProbableAccountId: String? = nil,
        formatConfirmation: BankFormatConfirmation? = nil
    ) async {
        await store.markConfirmed(
            draftId: draftId,
            linkedTransactionId: linkedTransactionId,
            rememberAccountSource: rememberAccountSource,
            accountId: accountId,
            learnMerchant: learnMerchant,
            learnedCategoryID: learnedCategoryID,
            accountObservations: accountObservations,
            rememberIdentifier: rememberIdentifier,
            linkAccountToSource: linkAccountToSource,
            contradictedVerifiedAccount: contradictedVerifiedAccount,
            reinforcedProbableAccount: reinforcedProbableAccount,
            contradictedProbableAccount: contradictedProbableAccount,
            expectedProbableAccountId: expectedProbableAccountId,
            formatConfirmation: formatConfirmation
        )
        snapshot = await store.currentSnapshot()
    }

    func verifyIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID
    ) async -> Bool {
        let ok = await store.verifyIdentifierLink(sourceId: sourceId, kind: kind, suffix: suffix, accountId: accountId)
        snapshot = await store.currentSnapshot()
        return ok
    }

    func setWalletEnabled(accountId: UUID, enabled: Bool, customLast4: String? = nil) async -> Bool {
        let ok = await store.setWalletEnabled(accountId: accountId, enabled: enabled, customLast4: customLast4)
        snapshot = await store.currentSnapshot()
        return ok
    }

    func reconcileWalletPairs(activeAccountIDs: Set<UUID>) async {
        _ = await store.reconcileWalletPairs(activeAccountIDs: activeAccountIDs)
        snapshot = await store.currentSnapshot()
    }

    func keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: (walletSourceId: String, walletSuffix: String, accountId: UUID)? = nil
    ) async {
        _ = await store.keepOneWalletPair(
            walletDraftId: walletDraftId,
            bankDraftId: bankDraftId,
            verifyDeviceCard: verifyDeviceCard
        )
        snapshot = await store.currentSnapshot()
    }

    func separateWalletPair(walletDraftId: String, bankDraftId: String) async {
        await store.separateWalletPair(walletDraftId: walletDraftId, bankDraftId: bankDraftId)
        snapshot = await store.currentSnapshot()
    }

    @discardableResult
    func reconcileTransferPairs(
        accounts: [Account],
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        extraPersonAliases: Set<String> = [],
        pruneExpired: Bool = false
    ) async -> BankTransferPairingResult {
        let summaries = accounts
            .filter { !$0.isArchived && $0.accountType != .contanti }
            .map { BankAccountSummary(id: $0.id, name: $0.name) }
        let res = await store.reconcileTransferPairs(
            activeAccounts: summaries,
            nowEpochSeconds: nowEpochSeconds,
            extraPersonAliases: extraPersonAliases,
            pruneExpired: pruneExpired
        )
        lastTransferPairing = res
        snapshot = await store.currentSnapshot()
        return res
    }

    func promoteTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async {
        _ = await store.promoteTransferPair(pairId: pairId, nowEpochSeconds: nowEpochSeconds)
        snapshot = await store.currentSnapshot()
    }

    func promoteDraftsAsTransferPair(debitDraftId: String, creditDraftId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async {
        _ = await store.promoteDraftsAsTransferPair(debitDraftId: debitDraftId, creditDraftId: creditDraftId, nowEpochSeconds: nowEpochSeconds)
        snapshot = await store.currentSnapshot()
    }

    func rejectTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async {
        await store.rejectTransferPair(pairId: pairId, nowEpochSeconds: nowEpochSeconds)
        snapshot = await store.currentSnapshot()
    }

    func markTransferPairConfirmed(
        pairId: String,
        debitDraftId: String,
        creditDraftId: String,
        debitTransactionId: String,
        creditTransactionId: String,
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async {
        await store.markTransferPairConfirmed(
            pairId: pairId,
            debitDraftId: debitDraftId,
            creditDraftId: creditDraftId,
            debitTransactionId: debitTransactionId,
            creditTransactionId: creditTransactionId,
            debitAccountId: debitAccountId,
            creditAccountId: creditAccountId,
            counterpartyKey: counterpartyKey,
            nowEpochSeconds: nowEpochSeconds
        )
        snapshot = await store.currentSnapshot()
    }

    func revertDraftToPending(draftId: String, undoEventId: String? = nil) async {
        await store.revertDraftToPending(draftId: draftId, undoEventId: undoEventId)
        snapshot = await store.currentSnapshot()
    }

    @discardableResult
    func recordSelfName(_ name: String, at: Int64 = Int64(Date().timeIntervalSince1970)) async -> Bool {
        let ok = await store.recordSelfName(name, at: at)
        snapshot = await store.currentSnapshot()
        return ok
    }

    @discardableResult
    func recordPersonAlias(counterpartyKey: String, personId: String, personLabel: String?, at: Int64 = Int64(Date().timeIntervalSince1970)) async -> Bool {
        let ok = await store.recordPersonAlias(counterpartyKey: counterpartyKey, personId: personId, personLabel: personLabel, at: at)
        snapshot = await store.currentSnapshot()
        return ok
    }

    @discardableResult
    func recordLearnedTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String = "transfer-learn|\(UUID().uuidString)",
        at: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        let ok = await store.recordLearnedTransferPair(
            debitAccountId: debitAccountId,
            creditAccountId: creditAccountId,
            counterpartyKey: counterpartyKey,
            eventId: eventId,
            at: at
        )
        snapshot = await store.currentSnapshot()
        return ok
    }
}
