import Foundation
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
    var awaitsSettlement: Bool? = nil
    var settledAuthorization: Bool? = nil
    var duplicateCount: Int
    var possibleDuplicateOfId: String?
    var linkedTransactionId: String?
    /// `true` quando l'utente ha risposto «È un altro» al sospetto doppione con un movimento già registrato.
    /// Opzionale per restare compatibile con i file già su disco.
    var existingMatchDismissed: Bool?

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
    var userRules: [UserBankRule] = []
    var merchantMemory: [MerchantMemoryRule] = []
    var sourceHealth: [BankSourceHealth] = []
    var authorizationReleases: [String: Int64]? = nil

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
    static let shared = BankInboxStore()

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
    private var snapshot: BankInboxSnapshot

    init(
        fileURL: URL? = nil,
        profilesProvider: @escaping @Sendable () -> [BankProfile] = { BankNotificationEngine.loadBundledProfiles() }
    ) {
        let resolvedURL = fileURL ?? Self.defaultFileURL()
        self.fileURL = resolvedURL
        self.profilesProvider = profilesProvider
        self.snapshot = Self.loadFromDisk(url: resolvedURL)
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

    private func persist() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableURL = fileURL
        try? mutableURL.setResourceValues(resourceValues)
    }

    func reloadFromDisk() -> BankInboxSnapshot {
        snapshot = Self.loadFromDisk(url: fileURL)
        return snapshot
    }

    func currentSnapshot() -> BankInboxSnapshot {
        snapshot
    }

    func isEnabled() -> Bool {
        snapshot.enabled
    }

    func setEnabled(_ enabled: Bool, clearDraftsOnDisable: Bool = false) {
        snapshot.enabled = enabled
        if !enabled && clearDraftsOnDisable {
            snapshot.drafts = []
            snapshot.teachItems = []
        }
        persist()
    }

    @discardableResult
    func ingest(
        envelope: BankNotificationEnvelope,
        appCurrency: String = "EUR",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BankDraftItem? {
        // Ricarica sempre prima di scrivere nel caso un altro processo (App Intent) abbia scritto
        snapshot = Self.loadFromDisk(url: fileURL)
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

            let transfer = BankTransferDraft.signals(in: [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n"))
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
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        snapshot = Self.loadFromDisk(url: fileURL)
        guard let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }),
              snapshot.drafts[idx].status == .pending || snapshot.drafts[idx].status == .incomplete,
              snapshot.drafts[idx].awaitsSettlement != true else { return }
        snapshot.drafts[idx].status = .confirmed
        snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        snapshot.drafts[idx].linkedTransactionId = linkedTransactionId
        if let src = rememberAccountSource, let accountId {
            snapshot.cardLinks.removeAll {
                $0.sourceId.caseInsensitiveCompare(src.sourceId) == .orderedSame && $0.last4 == src.last4
            }
            snapshot.cardLinks.append(BankCardLink(sourceId: src.sourceId, last4: src.last4, accountId: accountId))
        }
        if let learn = learnMerchant,
           let key = BankMerchantNameCleaner.memoryKey(cleanedMerchant: learn.rawCleaned),
           !learn.customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let rule = MerchantMemoryRule(
                merchantKey: key,
                rawExample: learn.rawCleaned,
                customName: learn.customName.trimmingCharacters(in: .whitespacesAndNewlines),
                categoryName: learn.categoryName,
                updatedAtEpochSeconds: nowEpochSeconds
            )
            snapshot.merchantMemory.removeAll { $0.merchantKey == key }
            snapshot.merchantMemory.insert(rule, at: 0)
            if snapshot.merchantMemory.count > Self.maxMerchantMemory {
                snapshot.merchantMemory = Array(snapshot.merchantMemory.prefix(Self.maxMerchantMemory))
            }
        }
        persist()
    }

    func dismissDraft(draftId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) {
        snapshot = Self.loadFromDisk(url: fileURL)
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        }
        persist()
    }

    func clearPossibleDuplicateFlag(draftId: String) {
        snapshot = Self.loadFromDisk(url: fileURL)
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
        snapshot = Self.loadFromDisk(url: fileURL)
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[idx].linkedTransactionId = transactionId
        }
        persist()
    }

    /// «È un altro»: azzera il sospetto di doppione con i movimenti esistenti.
    func dismissExistingMatchFlag(draftId: String) {
        snapshot = Self.loadFromDisk(url: fileURL)
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].existingMatchDismissed = true
        }
        persist()
    }

    func deleteMerchantMemory(merchantKey: String) {
        snapshot = Self.loadFromDisk(url: fileURL)
        snapshot.merchantMemory.removeAll { $0.merchantKey == merchantKey }
        persist()
    }

    func dismissTeachItem(id: String) {
        snapshot = Self.loadFromDisk(url: fileURL)
        snapshot.teachItems.removeAll { $0.id == id }
        persist()
    }

    /// Svuota completamente la cassetta (logout, elimina account, «Cancella tutto», §6.3).
    func clearAll() {
        snapshot = BankInboxSnapshot()
        persist()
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
    static let shared = BankInboxViewModel()

    private(set) var snapshot: BankInboxSnapshot = BankInboxSnapshot()
    private let store: BankInboxStore

    init(store: BankInboxStore = .shared) {
        self.store = store
    }

    func reload() async {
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

    func clearAll() async {
        await store.clearAll()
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

    func markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountSource: (sourceId: String, last4: String?)?,
        accountId: String?,
        learnMerchant: (rawCleaned: String, customName: String, categoryName: String?)?
    ) async {
        await store.markConfirmed(
            draftId: draftId,
            linkedTransactionId: linkedTransactionId,
            rememberAccountSource: rememberAccountSource,
            accountId: accountId,
            learnMerchant: learnMerchant
        )
        snapshot = await store.currentSnapshot()
    }
}
