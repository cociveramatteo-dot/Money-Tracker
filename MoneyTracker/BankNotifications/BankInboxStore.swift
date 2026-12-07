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
    let rawMerchant: String?
    let cleanedMerchant: String?
    let merchantKey: String?
    var displayName: String
    var suggestedCategory: String?
    var suggestedAccountId: String?
    var eventAtEpochSeconds: Int64
    let createdAtEpochSeconds: Int64
    var resolvedAtEpochSeconds: Int64?
    let preauthSuspect: Bool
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
    var linkedTransactionId: String?
    /// `true` quando l'utente ha risposto «È un altro» al sospetto doppione con un movimento già registrato.
    /// Opzionale per restare compatibile con i file già su disco.
    var existingMatchDismissed: Bool?
    /// Timestamp epoch dell'avvenuto apprendimento in `MemoryService` (§29.4.2, §31).
    var learnedAt: Int64? = nil
    /// Payload minimo non sensibile per il recupero dell'apprendimento in caso di crash (§29.4.2).
    var pendingLearning: BankDraftLearningPayload? = nil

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

nonisolated struct BankInboxSnapshot: Codable, Equatable, Sendable {
    var version: Int = 1
    var enabled: Bool = false
    var drafts: [BankDraftItem] = []
    var teachItems: [BankTeachItem] = []
    var cardLinks: [BankCardLink] = []
    var accountLinks: [BankAccountLink]? = nil
    var suspendedAccountRules: Set<UUID>? = nil
    var userRules: [UserBankRule] = []
    var merchantMemory: [MerchantMemoryRule] = []
    var sourceHealth: [BankSourceHealth] = []
    var authorizationReleases: [String: Int64]? = nil
    var accountConnections: [String: BankNotificationConnection]? = nil
    var automaticNotificationSources: Set<String>? = nil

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
        snapshot = Self.loadFromDisk(url: fileURL)
        snapshot.accountLinks = preservedLinks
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
            case .ready, .corruptRecovered:
                snapshot.accountLinks = await reader.loadAccountLinks()
            case .readOnlyUnavailable, .disabledFutureVersion:
                snapshot.accountLinks = Self.loadLegacyAccountLinks(nextTo: fileURL, legacy: snapshot.cardLinks)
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
            return
        case .disabledFutureVersion, .readOnlyUnavailable:
            snapshot.accountLinks = Self.loadLegacyAccountLinks(nextTo: fileURL, legacy: snapshot.cardLinks)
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
        snapshot.accountLinks = links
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
            if !updates.isEmpty { snapshot.accountLinks = validation.nextLinks }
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
        let syncedLinks = snapshot.accountLinks
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        // Ricarica sempre prima di scrivere nel caso un altro processo (App Intent) abbia scritto
        reloadInboxFileOnly()
        snapshot.accountLinks = syncedLinks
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
            appCurrency: appCurrency
        )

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

        switch parsed.outcome {
        case .drop:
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
                createdAtEpochSeconds: nowEpochSeconds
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
                    $0.amountCents == parsed.amount?.cents && $0.currency == (parsed.amount?.currency ?? appCurrency) &&
                        $0.direction == parsed.direction && $0.last4 == parsed.last4 && $0.merchantKey == parsed.merchantKey
                }), let index = snapshot.drafts.firstIndex(where: { $0.id == matching.id }) {
                    snapshot.drafts[index].duplicateCount += 1
                    persist()
                    return nil
                }
            }
            let settlesAuthorization = parsed.explicitSettlement && parsed.outcome == .draft &&
                parsed.direction == .out && parsed.kind == .cardPayment
            let replaces = settlesAuthorization ? uniqueWaiting : nil
            let deliveryHash = BankFingerprint.deliveryHash(envelope)
            if let deliveryHash,
               let index = snapshot.drafts.firstIndex(where: { $0.deliveryHash == deliveryHash }) {
                snapshot.drafts[index].duplicateCount += 1
                persist()
                return nil
            }

            if replaces == nil && isOverSourceLimit(sourceId: envelope.sourceId, nowEpochSeconds: nowEpochSeconds) {
                registerIgnored(sourceId: envelope.sourceId)
                persist()
                return nil
            }

            let linkedAccountId = parsed.last4.flatMap { last4 in
                snapshot.cardLinks.first {
                    $0.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame && $0.last4 == last4
                }?.accountId
            }

            let notice = [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n")
            let transfer = BankTransferDraft.signals(in: notice)
            let accountEvidence = BankAccountEvidence.parse(notice, kind: parsed.kind,
                                                           direction: parsed.direction, ownTransfer: transfer.explicit)
            let transferReference = transfer.explicit || parsed.kind == .transferIn || parsed.kind == .transferOut
                ? transfer.referenceHash : nil
            var draft = BankDraftItem(
                id: replaces?.id ?? UUID().uuidString,
                status: parsed.outcome == .incomplete ? .incomplete : .pending,
                channel: envelope.channel,
                sourceId: envelope.sourceId,
                sourceLabel: envelope.sourceLabel,
                direction: parsed.direction,
                kind: parsed.kind,
                amountCents: parsed.amount?.cents,
                currency: parsed.amount?.currency ?? appCurrency,
                last4: parsed.last4,
                rawMerchant: parsed.rawMerchant,
                cleanedMerchant: parsed.cleanedMerchant,
                merchantKey: parsed.merchantKey,
                displayName: parsed.displayName,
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
                linkedTransactionId: nil
            )

            if let amt = parsed.amount {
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
                        existing.direction == parsed.direction && existing.amountCents == amt.cents &&
                        existing.currency == amt.currency && existing.last4 == parsed.last4 &&
                        existing.merchantKey == parsed.merchantKey &&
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
        accountObservations: [BankAccountObservation] = [],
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

            var learning = BankDraftLearningPayload(
                accountId: accountId,
                accountObservations: accountObservations.map(BankAccountObservationRecord.init)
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
                    learning.categoryId = cat
                    learning.categoryLabel = cat
                    learning.changedCategory = true
                }
            }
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

        // 1. Osservazioni carta/conto -> adattatore BankAccountLink in MemoryService
        if let obsRecords = payload?.accountObservations, !obsRecords.isEmpty {
            let observations = obsRecords.map { BankAccountObservation(accountId: $0.accountId, role: $0.evidenceRole) }
            if let updatedLinks = computeUpdatedObservationLinks(observations, for: draft, now: at) {
                if await memoryService.replaceAccountLinks(updatedLinks, now: at) {
                    snapshot.accountLinks = updatedLinks
                }
            }
        }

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
        snapshot.accountLinks = await memoryService.loadAccountLinks()
    }

    func dismissDraft(draftId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        }
        persist()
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
            snapshot.accountLinks = await memoryService.loadAccountLinks()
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
        snapshot.teachItems.removeAll { (nowEpochSeconds - $0.createdAtEpochSeconds) > Self.teachTTLSeconds }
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
        accountObservations: [BankAccountObservation] = []
    ) async {
        await store.markConfirmed(
            draftId: draftId,
            linkedTransactionId: linkedTransactionId,
            rememberAccountSource: rememberAccountSource,
            accountId: accountId,
            learnMerchant: learnMerchant,
            accountObservations: accountObservations
        )
        snapshot = await store.currentSnapshot()
    }
}
