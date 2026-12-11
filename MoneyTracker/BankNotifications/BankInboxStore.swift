import Foundation
import CoreFoundation
import Darwin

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

    static let maxActiveDrafts = 200
    static let authorizationWindow: Int64 = 7 * 86400
    static let maxTeachItems = 20
    static let maxMerchantMemory = 500
    static let confirmedTTLSeconds: Int64 = 35 * 86_400
    static let teachTTLSeconds: Int64 = 7 * 86_400
    /// Bozze in attesa mai risolte: scadono dopo 60 giorni (§12.4).
    static let pendingTTLSeconds: Int64 = 60 * 86_400
    /// Limiti per sorgente (§12.4): oltre, la voce viene ignorata e conteggiata in `sourceHealth.ignoredCount`.
    static let maxEntriesPerSourcePerHour = 30
    static let maxEntriesPerSourcePerDay = 200
    /// Età massima di un file `*.staging-*.tmp` orfano prima della rimozione automatica (10 minuti).
    static let stagingOrphanMaxAge: TimeInterval = 10 * 60

    private final class ActiveStagingRegistry: @unchecked Sendable {
        static let shared = ActiveStagingRegistry()
        private let lock = NSLock()
        private var activePaths: Set<String> = []

        private func canonicalPath(for url: URL) -> String {
            url.deletingLastPathComponent()
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .appendingPathComponent(url.lastPathComponent)
                .path
        }

        func register(_ url: URL) {
            let path = canonicalPath(for: url)
            lock.lock()
            activePaths.insert(path)
            lock.unlock()
        }

        func unregister(_ url: URL) {
            let path = canonicalPath(for: url)
            lock.lock()
            activePaths.remove(path)
            lock.unlock()
        }

        func contains(_ url: URL) -> Bool {
            let path = canonicalPath(for: url)
            lock.lock()
            let present = activePaths.contains(path)
            lock.unlock()
            return present
        }
    }

    static func registerActiveStaging(_ url: URL) {
        ActiveStagingRegistry.shared.register(url)
    }

    static func unregisterActiveStaging(_ url: URL) {
        ActiveStagingRegistry.shared.unregister(url)
    }

    static func isActiveStaging(_ url: URL) -> Bool {
        ActiveStagingRegistry.shared.contains(url)
    }

    static func isStagingTempFileName(_ name: String) -> Bool {
        guard name.hasSuffix(".tmp"),
              let marker = name.range(of: ".staging-"),
              marker.lowerBound > name.startIndex else { return false }
        let tmpStart = name.index(name.endIndex, offsetBy: -4)
        return marker.upperBound < tmpStart
    }

    @discardableResult
    static func cleanupOrphanStagingFiles(
        nextTo inboxURL: URL,
        now: Date = Date(),
        maxAge: TimeInterval = BankInboxStore.stagingOrphanMaxAge
    ) -> Int {
        let dir = inboxURL.deletingLastPathComponent()
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .creationDateKey],
            options: [.skipsSubdirectoryDescendants]
        ) else { return 0 }

        var removed = 0
        for entryURL in entries {
            guard isStagingTempFileName(entryURL.lastPathComponent),
                  !isActiveStaging(entryURL) else { continue }
            guard let values = try? entryURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .creationDateKey]),
                  values.isRegularFile == true,
                  let refDate = values.contentModificationDate ?? values.creationDate else { continue }
            if now.timeIntervalSince(refDate) >= maxAge {
                if (try? FileManager.default.removeItem(at: entryURL)) != nil {
                    removed += 1
                }
            }
        }
        return removed
    }

    let fileURL: URL
    let profilesProvider: @Sendable () -> [BankProfile]
    let memoryService: MemoryService
    let memoryReadOnly: Bool
    let usesDynamicAppScope: Bool
    var snapshot: BankInboxSnapshot
    var pendingInboxConfirmations: [StagedBankInboxCommit.Kind] = []
    var isFlushingPendingConfirmations = false

    var hasPendingConfirmations: Bool { !pendingInboxConfirmations.isEmpty || isFlushingPendingConfirmations }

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
        if !memoryReadOnly {
            Self.cleanupOrphanStagingFiles(nextTo: resolvedURL)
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

    static func loadFromDisk(url: URL) -> BankInboxSnapshot {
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
    func acquireFileLock() -> Int32? {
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

    func releaseFileLock(_ descriptor: Int32) {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }

    static func accountLinksURL(nextTo inboxURL: URL) -> URL {
        inboxURL.deletingLastPathComponent().appendingPathComponent("bank-account-links-v1.json")
    }

    /// Legge i vecchi collegamenti in sola lettura (file legacy intatto per una versione, §29.8).
    static func loadLegacyAccountLinks(nextTo inboxURL: URL, legacy: [BankCardLink]) -> [BankAccountLink] {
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

    func reloadInboxFileOnly() {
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

    func syncAccountLinksFromMemory(nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async {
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

    func computeUpdatedObservationLinks(_ observations: [BankAccountObservation], for draft: BankDraftItem, now: Int64) -> [BankAccountLink]? {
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

    func suspendConflictingSourceRules(for draft: BankDraftItem) {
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
    func clearLegacyAccountLinks() -> Bool {
        let url = Self.accountLinksURL(nextTo: fileURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        return (try? Data("[]".utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    func encodedInboxData(from source: BankInboxSnapshot) -> Data? {
        var inbox = source
        inbox.accountLinks = nil
        inbox.associationEdges = nil
        inbox.sourceScopes = nil
        inbox.sourceUsage = nil
        inbox.memorySelfNames = nil
        inbox.memoryPersonAliases = nil
        inbox.memoryTransferPairs = nil
        inbox.memoryNormalHistoryCounterparties = nil
        return try? JSONEncoder().encode(inbox)
    }

    func applyInboxFileAttributes(to url: URL) {
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableURL = url
        try? mutableURL.setResourceValues(resourceValues)
    }

    @discardableResult
    func persist() -> Bool {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let data = encodedInboxData(from: snapshot),
              (try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
        else { return false }
        applyInboxFileAttributes(to: fileURL)
        return true
    }

    func reloadFromDisk() async -> BankInboxSnapshot {
        if let fileLock = acquireFileLock() {
            defer { releaseFileLock(fileLock) }
            if !memoryReadOnly {
                Self.cleanupOrphanStagingFiles(nextTo: fileURL)
            }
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

    func updatedLinks(_ updates: [BankAccountLink]) -> [BankAccountLink]? {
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


    /// «Dimentica tutto» (§29.6, M10): azzera solo la memoria SQLite dell'account corrente.
    /// Cassetta e movimenti SwiftData restano intatti.
    func forgetMemory() async {
        guard !memoryReadOnly else { return }
        await memoryService.forgetAll()
        await syncAccountLinksFromMemory()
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

    func flushIgnoreHits() async {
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
            pendingInboxConfirmations.removeAll()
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
    func isOverSourceLimit(sourceId: String, nowEpochSeconds: Int64) -> Bool {
        let createdTimes =
            snapshot.drafts.filter { $0.sourceId.caseInsensitiveCompare(sourceId) == .orderedSame }.map(\.createdAtEpochSeconds)
            + snapshot.teachItems.filter { $0.sourceId.caseInsensitiveCompare(sourceId) == .orderedSame }.map(\.createdAtEpochSeconds)
        let lastHour = createdTimes.filter { nowEpochSeconds - $0 < 3_600 }.count
        let lastDay = createdTimes.filter { nowEpochSeconds - $0 < 86_400 }.count
        return lastHour >= Self.maxEntriesPerSourcePerHour || lastDay >= Self.maxEntriesPerSourcePerDay
    }

    func registerIgnored(sourceId: String) {
        guard let idx = snapshot.sourceHealth.firstIndex(where: { $0.sourceId == sourceId }) else { return }
        snapshot.sourceHealth[idx].ignoredCount += 1
    }

    func prune(nowEpochSeconds: Int64) {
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
