import Foundation
import Observation
import SwiftData

nonisolated enum BankTransferConfirmationError: CaseIterable, Equatable, Sendable {
    case rolledBack
    case existingTransferInboxUpdateFailed
    case conversionRolledBack
    case inboxUpdatePending

    var localizationKey: String {
        switch self {
        case .rolledBack:
            return "bank_notif_transfer_review"
        case .existingTransferInboxUpdateFailed:
            return "bank_notif_transfer_existing_inbox_error"
        case .conversionRolledBack:
            return "bank_notif_transfer_convert_rolled_back"
        case .inboxUpdatePending:
            return "bank_notif_transfer_inbox_pending"
        }
    }

    var fallbackMessage: String {
        switch self {
        case .rolledBack:
            return "Giroconto non salvato. Controlla i conti e le notifiche collegate."
        case .existingTransferInboxUpdateFailed:
            return "Il giroconto è già registrato, ma non è stato possibile aggiornare la cassetta. Riprova."
        case .conversionRolledBack:
            return "Conversione in trasferimento non completata. Il movimento originale è rimasto intatto."
        case .inboxUpdatePending:
            return "Il giroconto è stato salvato, ma la cassetta non è stata aggiornata. Riapri o aggiorna la cassetta per completare l'allineamento."
        }
    }

    func localizedMessage(in bundle: Bundle = .main) -> String {
        bundle.localizedString(forKey: localizationKey, value: fallbackMessage, table: nil)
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
    private(set) var lastConfirmationError: BankTransferConfirmationError? = nil
    private let store: BankInboxStore
    private weak var pendingConfirmationContext: ModelContext?

    init(store: BankInboxStore = .shared) {
        self.store = store
    }

    func clearConfirmationError() {
        lastConfirmationError = nil
    }

    func recordConfirmationError(_ error: BankTransferConfirmationError) {
        lastConfirmationError = error
    }

    func reload(context: ModelContext? = nil) async {
        if let context {
            pendingConfirmationContext = context
        }
        _ = await store.flushPendingConfirmations { [weak self] transactionIds in
            guard let self else { return .unavailable }
            return await self.validatePendingTransactions(transactionIds)
        }
        _ = await store.recoverPendingLearning()
        snapshot = await store.reloadFromDisk()
        if lastConfirmationError == .inboxUpdatePending, !(await store.hasPendingConfirmations) {
            lastConfirmationError = nil
        }
    }

    private func validatePendingTransactions(_ transactionIds: [UUID]) -> BankInboxPendingValidation {
        guard let context = pendingConfirmationContext else { return .unavailable }
        for txId in transactionIds {
            var descriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == txId })
            descriptor.fetchLimit = 1
            guard let matches = try? context.fetch(descriptor) else {
                return .unavailable
            }
            if matches.isEmpty {
                return .stale
            }
        }
        return .valid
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
        lastConfirmationError = nil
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

    func injectDemoWalletPayment(amountText: String = "4,50 €", merchant: String = "Bar Mario", cardLast4: String = "2813") async {
        let env = BankNotificationEnvelope(
            channel: .iosWallet,
            sourceId: BankAccountDirectory.appleWalletSourceId,
            sourceLabel: "Apple Wallet",
            title: "Apple Pay",
            subtitle: "",
            body: "Pagamento \(amountText) presso \(merchant)",
            postedAtEpochSeconds: Int64(Date().timeIntervalSince1970),
            instrumentHint: "Visa •••• \(cardLast4)"
        )
        _ = await store.ingest(envelope: env)
        snapshot = await store.currentSnapshot()
    }

    @discardableResult
    func migrateWalletAssociationsIfNeeded(activeAccountIds: Set<UUID>? = nil) async -> Bool {
        let ok = await store.migrateWalletAssociationsIfNeeded(activeAccountIds: activeAccountIds)
        snapshot = await store.currentSnapshot()
        return ok
    }

    @discardableResult
    func setWalletAccountEnabled(accountId: UUID, enabled: Bool) async -> Bool {
        let ok = await store.setWalletAccountEnabled(accountId: accountId, enabled: enabled)
        snapshot = await store.currentSnapshot()
        return ok
    }

    @discardableResult
    func addWalletDigits(
        _ rawDigits: String,
        for accountId: UUID,
        activeAccountIds: Set<UUID>? = nil,
        moveFromConflict: Bool = false
    ) async -> WalletDigitMutationResult {
        let res = await store.addWalletDigits(
            rawDigits, for: accountId, activeAccountIds: activeAccountIds, moveFromConflict: moveFromConflict
        )
        snapshot = await store.currentSnapshot()
        return res
    }

    @discardableResult
    func editWalletDigits(
        oldDigits: String,
        newRawDigits: String,
        for accountId: UUID,
        activeAccountIds: Set<UUID>? = nil,
        moveFromConflict: Bool = false
    ) async -> WalletDigitMutationResult {
        let res = await store.editWalletDigits(
            oldDigits: oldDigits, newRawDigits: newRawDigits, for: accountId,
            activeAccountIds: activeAccountIds, moveFromConflict: moveFromConflict
        )
        snapshot = await store.currentSnapshot()
        return res
    }

    @discardableResult
    func removeWalletDigits(_ rawDigits: String, for accountId: UUID) async -> Bool {
        let ok = await store.removeWalletDigits(rawDigits, for: accountId)
        snapshot = await store.currentSnapshot()
        return ok
    }

    @discardableResult
    func saveWalletAccountConfig(
        accountId: UUID,
        enabled: Bool,
        digits: [String],
        activeAccountIds: Set<UUID>? = nil,
        moveConflictingDigits: Bool = false
    ) async -> WalletDigitMutationResult {
        let res = await store.saveWalletAccountConfig(
            accountId: accountId, enabled: enabled, digits: digits,
            activeAccountIds: activeAccountIds, moveConflictingDigits: moveConflictingDigits
        )
        snapshot = await store.currentSnapshot()
        return res
    }

    @discardableResult
    func saveWalletNames(_ names: [String], for accountId: UUID) async -> Bool {
        let saved = await store.saveWalletNames(names, for: accountId)
        snapshot = await store.currentSnapshot()
        return saved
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

    @discardableResult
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
    ) async -> Bool {
        let confirmed = await store.markConfirmed(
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
        return confirmed
    }

    @discardableResult
    func markOwnTransferConfirmed(
        draftId: String,
        counterpartDraftId: String? = nil,
        linkedTransactionId: String,
        accountObservations: [BankAccountObservation] = []
    ) async -> Bool {
        let confirmed = await store.markOwnTransferConfirmed(
            draftId: draftId,
            counterpartDraftId: counterpartDraftId,
            linkedTransactionId: linkedTransactionId,
            accountObservations: accountObservations
        )
        snapshot = await store.currentSnapshot()
        return confirmed
    }

    func prepareStagedCommit(_ kind: StagedBankInboxCommit.Kind) async -> BankInboxPrepareResult {
        await store.prepareStagedCommit(kind)
    }

    func discardStagedCommit(_ staged: StagedBankInboxCommit) async {
        await store.discardStagedCommit(staged)
    }

    func commitStagedCommit(_ staged: StagedBankInboxCommit) async -> BankInboxCommitResult {
        let result = await store.commitStagedCommit(staged)
        snapshot = await store.currentSnapshot()
        return result
    }

    func enqueuePendingConfirmation(_ kind: StagedBankInboxCommit.Kind, context: ModelContext? = nil) async {
        if let context {
            pendingConfirmationContext = context
        }
        await store.enqueuePendingConfirmation(kind)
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

    @discardableResult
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
    ) async -> Bool {
        let confirmed = await store.markTransferPairConfirmed(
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
        return confirmed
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
