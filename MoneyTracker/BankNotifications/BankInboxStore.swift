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
    var duplicateCount: Int
    var possibleDuplicateOfId: String?
    var linkedTransactionId: String?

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
    private static let maxTeachItems = 20
    private static let maxMerchantMemory = 500
    private static let confirmedTTLSeconds: Int64 = 35 * 86_400
    private static let teachTTLSeconds: Int64 = 7 * 86_400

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

        snapshot.sourceHealth.removeAll { $0.sourceId == envelope.sourceId }
        snapshot.sourceHealth.append(BankSourceHealth(
            sourceId: envelope.sourceId,
            sourceLabel: envelope.sourceLabel,
            lastReceivedEpochSeconds: nowEpochSeconds,
            errorCount: 0
        ))

        switch parsed.outcome {
        case .drop:
            persist()
            return nil
        case .teach:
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
            if let amt = parsed.amount, parsed.fingerprint != nil {
                if let dupIdx = snapshot.drafts.firstIndex(where: { existing in
                    guard let fp = existing.fingerprint else { return false }
                    return BankFingerprint.matchesRecent(
                        existingFingerprint: fp,
                        channel: envelope.channel,
                        sourceId: envelope.sourceId,
                        direction: parsed.direction,
                        amountCents: amt.cents,
                        currency: amt.currency,
                        last4: parsed.last4,
                        normalizedMerchant: parsed.merchantKey ?? "",
                        eventAtEpochSeconds: parsed.eventAtEpochSeconds
                    )
                }) {
                    snapshot.drafts[dupIdx].duplicateCount += 1
                    persist()
                    return nil
                }
            }

            let linkedAccountId = snapshot.cardLinks.first(where: {
                $0.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
                parsed.last4 != nil && $0.last4 == parsed.last4
            })?.accountId ?? snapshot.cardLinks.first(where: {
                $0.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame && $0.last4 == nil
            })?.accountId

            var draft = BankDraftItem(
                id: UUID().uuidString,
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
                duplicateCount: 0,
                possibleDuplicateOfId: nil,
                linkedTransactionId: nil
            )

            if let amt = parsed.amount {
                let existingSnaps: [DraftSnapshotForDedup] = snapshot.activeDrafts.compactMap { d in
                    guard let c = d.amountCents else { return nil }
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
                draft.possibleDuplicateOfId = BankNotificationEngine.findCrossSourceDuplicate(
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

            if snapshot.activeDrafts.count >= Self.maxActiveDrafts, let oldest = snapshot.activeDrafts.last {
                snapshot.drafts.removeAll { $0.id == oldest.id }
            }
            snapshot.drafts.append(draft)
            persist()
            return draft
        }
    }

    func markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountSource: (sourceId: String, last4: String?)? = nil,
        accountId: String? = nil,
        learnMerchant: (rawCleaned: String, customName: String, categoryName: String?)? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .confirmed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[idx].linkedTransactionId = linkedTransactionId
        }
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
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].status = .dismissed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        }
        persist()
    }

    func clearPossibleDuplicateFlag(draftId: String) {
        if let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) {
            snapshot.drafts[idx].possibleDuplicateOfId = nil
        }
        persist()
    }

    func deleteMerchantMemory(merchantKey: String) {
        snapshot.merchantMemory.removeAll { $0.merchantKey == merchantKey }
        persist()
    }

    func dismissTeachItem(id: String) {
        snapshot.teachItems.removeAll { $0.id == id }
        persist()
    }

    /// Svuota completamente la cassetta (logout, elimina account, «Cancella tutto», §6.3).
    func clearAll() {
        snapshot = BankInboxSnapshot()
        persist()
    }

    private func prune(nowEpochSeconds: Int64) {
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

    func confirm(
        draft: BankDraftItem,
        name: String,
        amount: Decimal,
        direction: BankMovementDirection,
        categoryName: String,
        categoryIcon: String,
        date: Date,
        account: Account?,
        rememberAccount: Bool,
        rememberMerchant: Bool,
        in context: AnyObject // SwiftData ModelContext passed by caller service
    ) async {
        // Delegato a BankDraftConfirmationService
        _ = (draft, name, amount, direction, categoryName, categoryIcon, date, account, rememberAccount, rememberMerchant, context)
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
