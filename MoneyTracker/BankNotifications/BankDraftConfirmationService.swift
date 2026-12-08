import Foundation
import SwiftData

/// Token per annullare immediatamente la conversione di un movimento singolo in trasferimento (§28.6, T10).
nonisolated struct BankTransferConversionUndoToken: Equatable, Sendable {
    let draftId: String
    let memoryEventId: String
    let debitLegId: UUID
    let creditLegId: UUID
    let originalId: UUID
    let originalName: String
    let originalAmount: Decimal
    let originalType: String
    let originalCategory: String
    let originalCategoryIcon: String
    let originalDate: Date
    let originalIsDone: Bool
    let originalIsFixed: Bool
    let originalNotes: String
    let originalCreatedAt: Date
    let originalAccountId: UUID?
}

/// Conferma bozza bancaria -> crea `Transaction` reale con `Decimal` esatto,
/// rispetta il gate S-92 (`FullAccessGate`), applica S-83n memoria esercenti e segna dirty per sync (§9.3).
@MainActor
enum BankDraftConfirmationService {
    private static var inboxesConfirming: Set<ObjectIdentifier> = []

    /// Salva il compenso SwiftData con un singolo retry automatico in caso di errore transitorio (es. SQLite busy).
    private static func saveCompensation(
        context: ModelContext,
        saveContext: (@MainActor (ModelContext) -> Bool)?
    ) -> Bool {
        let attempt: () -> Bool = { saveContext?(context) ?? context.safeSave() }
        if attempt() { return true }
        return attempt()
    }

    @discardableResult
    static func confirmDraft(
        _ draft: BankDraftItem,
        name: String,
        amount: Decimal,
        direction: BankMovementDirection,
        categoryName: String,
        date: Date,
        account: Account?,
        enteredCurrency: String? = nil,
        requiresVerifiedAccount: Bool = false,
        allowConsolidatedProbable: Bool = false,
        allowOverrideVerified: Bool = false,
        verifyIdentifierOnConfirm: Bool = false,
        linkAccountToSource: Bool = false,
        rememberAccount: Bool,
        rememberMerchant: Bool,
        categories: [Category],
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared,
        entitlementStore: EntitlementStore = .shared
    ) async -> Transaction? {
        guard entitlementStore.canWrite else {
            entitlementStore.presentedPaywallContext = .writeAttempt
            return nil
        }
        guard amount > 0, direction != .unknown, draft.awaitsSettlement != true, let account, !account.isArchived else { return nil }

        let inbox = ObjectIdentifier(viewModel)
        guard let transactionID = UUID(uuidString: draft.id), inboxesConfirming.insert(inbox).inserted else { return nil }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        guard let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }),
              current.awaitsSettlement != true, current.possibleDuplicateOfId == nil,
              current.eventAtEpochSeconds == draft.eventAtEpochSeconds,
              current.amountCents == draft.amountCents, !account.isArchived else { return nil }
        if enteredCurrency == nil, current.suggestsOwnTransfer == true || current.transferReferenceHash != nil { return nil }
        guard account.modelContext === context,
              let accounts = try? context.fetch(FetchDescriptor<Account>()) else { return nil }
        let accountRules = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
        let resolved = accountRules.resolve(current)
        let association = accountRules.resolveAssociation(current)
        if !allowOverrideVerified, let locked = resolved.accountID, locked != account.id { return nil }
        if requiresVerifiedAccount {
            let okVerified = resolved.accountID == account.id && current.accountEvidence?.settlement != true
            let okConsolidated = allowConsolidatedProbable && association.eligibleForConfirmAll &&
                association.accountId == account.id && accountRules.walletPair(for: current) == nil &&
                current.accountEvidence?.settlement != true
            guard !current.parsedWithProvisionalFormat, okVerified || okConsolidated else { return nil }
        }
        let appCurrency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        guard appCurrency.caseInsensitiveCompare(enteredCurrency ?? current.currency) == .orderedSame else { return nil }
        var existingDescriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == transactionID })
        existingDescriptor.fetchLimit = 1
        guard let existing = try? context.fetch(existingDescriptor) else { return nil }
        if let saved = existing.first {
            SyncService.shared.markTransactionDirty(saved.id)
            await viewModel.markConfirmed(draftId: draft.id, linkedTransactionId: saved.id.uuidString,
                                          rememberAccountSource: nil, accountId: nil, learnMerchant: nil,
                                          formatConfirmation: BankFormatConfirmation(
                                            cents: NSDecimalNumber(decimal: saved.amount * 100).int64Value,
                                            currency: appCurrency.uppercased(),
                                            direction: saved.transactionType == .entrata ? .in : .out))
            return saved
        }

        let links = BankTransferDraft.relatedNotices(for: current, in: viewModel.snapshot.drafts)
            .filter { $0.status == .confirmed }
            .compactMap { $0.linkedTransactionId.flatMap(UUID.init(uuidString:)) }
        for linkedID in links {
            let request = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == linkedID })
            guard let matches = try? context.fetch(request), matches.first?.isTransfer != true else { return nil }
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? draft.displayName : trimmedName
        let resolvedCat = categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Altro" : categoryName
        let catIcon = categories.first { $0.name == resolvedCat }?.icon ?? DS.categoryIcon(for: resolvedCat)

        // Note sempre vuote: nessun testo bancario grezzo entra in sync (§9.3)
        let tx = Transaction(
            name: finalName,
            amount: amount,
            type: direction == .in ? .entrata : .uscita,
            category: resolvedCat,
            categoryIcon: catIcon,
            date: date,
            isDone: true,
            notes: "",
            account: account
        )
        tx.id = transactionID
        context.insert(tx)
        guard context.safeSave() else {
            context.delete(tx)
            return nil
        }
        AccountBalanceCache.shared.invalidateAll()
        SyncService.shared.markTransactionDirty(tx.id)

        let observations = !verifyIdentifierOnConfirm && rememberAccount && account.accountType != .contanti && resolved == .unknown
            ? [BankAccountObservation(accountId: account.id, role: .local)] : []
        let contradictedVerified = allowOverrideVerified && resolved.accountID != nil && resolved.accountID != account.id
        let reinforcedProbable = association.state == .probable && association.accountId == account.id
        let contradictedProbable = association.state == .probable && association.accountId != nil && association.accountId != account.id
        let learnTuple: (rawCleaned: String, customName: String, categoryName: String?)? = {
            guard rememberMerchant, let cleaned = draft.cleanedMerchant, !cleaned.isEmpty else { return nil }
            let changedName = finalName.caseInsensitiveCompare(cleaned) != .orderedSame
            let changedCat = resolvedCat != "Altro"
            guard changedName || changedCat else { return nil }
            return (cleaned, finalName, resolvedCat)
        }()

        let learnedCategories = categories.filter { $0.name == resolvedCat }
        await viewModel.markConfirmed(
            draftId: draft.id,
            linkedTransactionId: tx.id.uuidString,
            rememberAccountSource: nil,
            accountId: account.accountType != .contanti ? account.id.uuidString : nil,
            learnMerchant: learnTuple,
            learnedCategoryID: learnedCategories.count == 1 ? learnedCategories.first?.id.uuidString : nil,
            accountObservations: observations,
            rememberIdentifier: verifyIdentifierOnConfirm && rememberAccount && account.accountType != .contanti,
            linkAccountToSource: linkAccountToSource && account.accountType != .contanti,
            contradictedVerifiedAccount: contradictedVerified,
            reinforcedProbableAccount: reinforcedProbable,
            contradictedProbableAccount: contradictedProbable,
            expectedProbableAccountId: contradictedProbable ? association.accountId?.uuidString : nil,
            formatConfirmation: BankFormatConfirmation(cents: NSDecimalNumber(decimal: amount * 100).int64Value,
                                                       currency: appCurrency.uppercased(), direction: direction)
        )
        return tx
    }

    /// Serializes the existing split-payment save with the other inbox confirmation actions.
    static func confirmRefund(
        _ draft: BankDraftItem, accountId: UUID, scope: String, context: ModelContext,
        viewModel: BankInboxViewModel, savePayment: (UUID) -> Bool
    ) async -> Bool {
        let inbox = ObjectIdentifier(viewModel)
        guard FullAccessGate.allowWrite(), let id = UUID(uuidString: draft.id),
              inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        let currentScope = MemoryScopeDefaults.load()
        let currency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        guard !currentScope.demoMode, currentScope.scope == scope,
              let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }), current == draft,
              current.status == .pending, current.kind == .transferIn, current.direction == .in,
              current.suggestsOwnTransfer != true, current.transferReferenceHash == nil,
              current.existingMatchDismissed != true, current.possibleDuplicateOfId == nil, current.awaitsSettlement != true,
              current.foreignAmount(in: currency) == nil,
              let accounts = try? context.fetch(FetchDescriptor<Account>()) else { return false }
        let association = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot).resolveAssociation(current)
        guard association.accountId == accountId, association.inlineQuestion == nil,
              accounts.contains(where: { $0.id == accountId && !$0.isArchived }),
              savePayment(id) else { return false }
        AccountBalanceCache.shared.invalidateAll()
        SyncService.shared.markTransactionDirty(id)
        await viewModel.markConfirmed(draftId: draft.id, linkedTransactionId: id.uuidString,
                                      rememberAccountSource: nil, accountId: nil, learnMerchant: nil)
        return true
    }

    static func recordedTransfer(
        for draft: BankDraftItem,
        in drafts: [BankDraftItem],
        context: ModelContext,
        accountRules: BankDraftAccounts? = nil
    ) -> TransferPresentation? {
        let confirmed = BankTransferDraft.relatedNotices(for: draft, in: drafts).filter { $0.status == .confirmed }
        let links = Set(confirmed.map { $0.linkedTransactionId.flatMap(UUID.init(uuidString:)) })
        guard links.count == 1, let linkedID = links.compactMap({ $0 }).first else { return nil }
        let linked = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == linkedID })
        guard let debit = try? context.fetch(linked).first, debit.isTransfer, debit.isDone,
              debit.transactionType == .uscita, let from = debit.account, !from.isArchived else { return nil }
        let group = debit.transferGroupId
        let grouped = FetchDescriptor<Transaction>(predicate: #Predicate { $0.transferGroupId == group })
        guard let rows = try? context.fetch(grouped), rows.count == 2,
              let credit = TransferPresentation.pairedLeg(of: debit, in: rows), credit.isDone,
              credit.transactionType == .entrata, credit.amount == debit.amount,
              let to = credit.account, !to.isArchived, from.id != to.id else { return nil }
        if let accountRules, !accountRules.permitsLinking(draft, debit: from.id, credit: to.id, requiresVerifiedEvidence: false) {
            return nil
        }
        return TransferPresentation(debit: debit, credit: credit)
    }

    @discardableResult
    static func confirmOwnTransfer(
        _ draft: BankDraftItem,
        amount: Decimal,
        date: Date,
        debit: Account,
        credit: Account,
        currency: String,
        rememberAccounts: Bool = true,
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared,
        entitlementStore: EntitlementStore = .shared,
        saveContext: (@MainActor (ModelContext) -> Bool)? = nil
    ) async -> Bool {
        guard entitlementStore.canWrite else {
            entitlementStore.presentedPaywallContext = .writeAttempt
            return false
        }
        let inbox = ObjectIdentifier(viewModel)
        guard debit.id != credit.id, amount > 0, amount <= 1_000_000_000,
              let draftID = UUID(uuidString: draft.id), inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        guard let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }),
              current.eventAtEpochSeconds == draft.eventAtEpochSeconds, current.amountCents == draft.amountCents,
              current.transferReferenceHash == draft.transferReferenceHash, current.currency == draft.currency,
              current.awaitsSettlement != true, current.possibleDuplicateOfId == nil,
              !debit.isArchived, !credit.isArchived,
              debit.modelContext === context, credit.modelContext === context,
              (UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR").caseInsensitiveCompare(currency) == .orderedSame
        else { return false }

        guard let accounts = try? context.fetch(FetchDescriptor<Account>()) else { return false }
        let accountRules = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
        let drafts = viewModel.snapshot.drafts
        let confirmed = BankTransferDraft.relatedNotices(for: current, in: drafts).filter { $0.status == .confirmed }
        let linkedIDs = Set(confirmed.map { $0.linkedTransactionId.flatMap(UUID.init(uuidString:)) })
        let group: UUID
        let groupID: String
        let endpoints = accountRules.transferEndpoints(current)
        if confirmed.isEmpty {
            guard !endpoints.contradictsVerifiedRoute else { return false }
            if let locked = endpoints.debit.accountID, locked != debit.id { return false }
            if let locked = endpoints.credit.accountID, locked != credit.id { return false }
            guard let newGroup = BankTransferDraft.groupID(for: current, debit: debit.id, credit: credit.id) else { return false }
            group = newGroup
            groupID = group.uuidString
        } else {
            guard let recorded = recordedTransfer(for: current, in: drafts, context: context, accountRules: accountRules),
                  let savedDebit = recorded.debit, savedDebit.account?.id == debit.id,
                  recorded.credit?.account?.id == credit.id, savedDebit.amount == amount,
                  let savedGroup = UUID(uuidString: savedDebit.transferGroupId) else { return false }
            group = savedGroup
            groupID = savedDebit.transferGroupId
        }
        let debitID = group == draftID ? draftID : BankTransferDraft.legID(group, credit: false)
        let creditID = BankTransferDraft.legID(group, credit: true)
        let request = FetchDescriptor<Transaction>(predicate: #Predicate {
            $0.id == draftID || $0.id == debitID || $0.id == creditID || $0.transferGroupId == groupID
        })
        guard let existing = try? context.fetch(request),
              confirmed.isEmpty || existing.contains(where: { linkedIDs.contains($0.id) }) else { return false }
        let sourceID: UUID
        let destinationID: UUID
        let existingPair: (source: Transaction, destination: Transaction)?
        if existing.isEmpty {
            sourceID = debitID
            destinationID = creditID
            existingPair = nil
        } else {
            let eventDate = Date(timeIntervalSince1970: TimeInterval(current.eventAtEpochSeconds))
            guard existing.count == 2, existing.allSatisfy({ $0.isTransfer && $0.isDone && $0.transferGroupId.caseInsensitiveCompare(groupID) == .orderedSame && $0.amount == amount }),
                  let out = existing.first(where: { $0.transactionType == .uscita && $0.account?.id == debit.id }),
                  let incoming = existing.first(where: { $0.transactionType == .entrata && $0.account?.id == credit.id }),
                  !confirmed.isEmpty || out.id == draftID || abs(out.date.timeIntervalSince(eventDate)) <= 604800 else { return false }
            sourceID = out.id
            destinationID = incoming.id
            existingPair = (out, incoming)
        }

        let counterpartId: String? = {
            guard let counterpart = accountRules.counterpart(for: current), counterpart.status != .confirmed,
                  amount == current.decimalAmount, currency.caseInsensitiveCompare(current.currency) == .orderedSame,
                  endpoints.debit.accountID == debit.id, endpoints.credit.accountID == credit.id,
                  accountRules.permitsLinking(counterpart, debit: debit.id, credit: credit.id, requiresVerifiedEvidence: true)
            else { return nil }
            return counterpart.id
        }()
        let observations = rememberAccounts && confirmed.isEmpty
            ? accountRules.observations(current, debit: debit, credit: credit) : []

        // Fase 1: valida e prepara la cassetta su file di staging PRIMA di scrivere in SwiftData.
        let prepared = await viewModel.prepareStagedCommit(.ownTransfer(
            draftId: current.id,
            counterpartDraftId: counterpartId,
            linkedTransactionId: sourceID.uuidString,
            counterpartTransactionId: destinationID.uuidString,
            accountObservations: observations,
            nowEpochSeconds: Int64(Date().timeIntervalSince1970)
        ))
        let staged: StagedBankInboxCommit
        switch prepared {
        case .staged(let token):
            staged = token
        case .failed(.preconditionFailed):
            return false
        case .failed(.ioFailed):
            viewModel.recordConfirmationError(existingPair == nil ? .rolledBack : .existingTransferInboxUpdateFailed)
            return false
        }

        // Fase 2: salva SwiftData (se fallisce, scarta lo staging senza aver mai toccato la cassetta).
        let source: Transaction
        let destination: Transaction
        let createdNew: Bool
        if let existingPair {
            source = existingPair.source
            destination = existingPair.destination
            createdNew = false
        } else {
            source = Transaction(name: TransferPresentation.defaultStoredTitle, amount: amount, type: .uscita,
                                 category: "Giroconto", categoryIcon: "arrow.left.arrow.right", date: date,
                                 isTransfer: true, transferGroupId: groupID, account: debit)
            destination = Transaction(name: TransferPresentation.defaultStoredTitle, amount: amount, type: .entrata,
                                      category: "Giroconto", categoryIcon: "arrow.left.arrow.right", date: date,
                                      isTransfer: true, transferGroupId: groupID, account: credit)
            source.id = debitID
            destination.id = creditID
            context.insert(source)
            context.insert(destination)
            let saved = saveContext?(context) ?? context.safeSave()
            guard saved else {
                source.account = nil
                destination.account = nil
                context.delete(source)
                context.delete(destination)
                context.rollback()
                AccountBalanceCache.shared.invalidateAll()
                await viewModel.discardStagedCommit(staged)
                viewModel.recordConfirmationError(.rolledBack)
                return false
            }
            createdNew = true
        }

        // Fase 3: promuove atomicamente il file di staging (POSIX rename o reload+reapply).
        let commitResult = await viewModel.commitStagedCommit(staged)
        switch commitResult {
        case .committed:
            viewModel.clearConfirmationError()
            if createdNew {
                AccountBalanceCache.shared.invalidateAll()
            }
            if confirmed.isEmpty {
                SyncService.shared.markTransactionDirty(source.id)
                SyncService.shared.markTransactionDirty(destination.id)
            }
            return true
        case .failed(let reason):
            // Fase 4: compenso SwiftData con retry; se fallisce anche il compenso, rollback context,
            // cache/sync coerenti con i movimenti salvati, riconciliazione pendente ed errore esplicito.
            if createdNew {
                source.account = nil
                destination.account = nil
                context.delete(source)
                context.delete(destination)
                if saveCompensation(context: context, saveContext: saveContext) {
                    AccountBalanceCache.shared.invalidateAll()
                    viewModel.recordConfirmationError(.rolledBack)
                } else {
                    context.rollback()
                    AccountBalanceCache.shared.invalidateAll()
                    SyncService.shared.markTransactionDirty(source.id)
                    SyncService.shared.markTransactionDirty(destination.id)
                    if reason == .ioFailed {
                        await viewModel.enqueuePendingConfirmation(staged.kind, context: context)
                    }
                    viewModel.recordConfirmationError(.inboxUpdatePending)
                }
            } else if reason == .ioFailed {
                viewModel.recordConfirmationError(.existingTransferInboxUpdateFailed)
            }
            return false
        }
    }

    // MARK: - Strato 4 · Conferma coppia, conversione T10 (+ Annulla) e collegamento manuale T12 (§28.5-28.6)

    /// Conferma una coppia di trasferimento (T1 fusa o promossa da T2, T01/T13/T14/T21).
    /// Idempotente: una conferma ripetuta ritrova le stesse scritture senza creare doppioni.
    @discardableResult
    static func confirmTransferPair(
        _ pair: BankTransferPair,
        debit: Account,
        credit: Account,
        transferAmount: Decimal,
        date: Date,
        recordFeeAsExpense: Bool = true,
        feeCategoryName: String = "Commissioni",
        categories: [Category] = [],
        currency: String? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared,
        entitlementStore: EntitlementStore = .shared,
        saveContext: (@MainActor (ModelContext) -> Bool)? = nil
    ) async -> Bool {
        guard entitlementStore.canWrite else {
            entitlementStore.presentedPaywallContext = .writeAttempt
            return false
        }
        let inbox = ObjectIdentifier(viewModel)
        guard debit.id != credit.id, transferAmount > 0, transferAmount <= 1_000_000_000,
              !debit.isArchived, !credit.isArchived,
              debit.modelContext === context, credit.modelContext === context,
              inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        // m5: ricontrolla che la coppia esista ancora nello snapshot e non sia stata rifiutata
        guard let currentPair = (viewModel.snapshot.transferPairs ?? []).first(where: { $0.id == pair.id }),
              currentPair.debitDraftId == pair.debitDraftId,
              currentPair.creditDraftId == pair.creditDraftId,
              currentPair.state != .rejected else { return false }

        let allDrafts = viewModel.snapshot.drafts
        guard let debitDraft = allDrafts.first(where: { $0.id == currentPair.debitDraftId }),
              let creditDraft = allDrafts.first(where: { $0.id == currentPair.creditDraftId }) else { return false }

        let appCurrency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        let effectiveCurrency = currency ?? debitDraft.currency
        guard appCurrency.caseInsensitiveCompare(effectiveCurrency) == .orderedSame,
              debitDraft.currency.caseInsensitiveCompare(creditDraft.currency) == .orderedSame else { return false }

        guard let accounts = try? context.fetch(FetchDescriptor<Account>()) else { return false }
        let accountRules = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
        if let lockedDebit = accountRules.resolve(debitDraft).accountID, lockedDebit != debit.id { return false }
        if let lockedCredit = accountRules.resolve(creditDraft).accountID, lockedCredit != credit.id { return false }

        let group = BankTransferPairing.pairGroupID(
            pair: currentPair,
            debitDraft: debitDraft,
            creditDraft: creditDraft,
            debitAccountId: debit.id,
            creditAccountId: credit.id
        )
        let groupID = group.uuidString
        let debitID = BankTransferDraft.legID(group, credit: false)
        let creditID = BankTransferDraft.legID(group, credit: true)
        let feeID = BankTransferPairing.feeTransactionID(groupID: group)

        let feeCents = (recordFeeAsExpense ? currentPair.feeCents : nil).flatMap { $0 > 0 ? $0 : nil }
        let feeDecimal = feeCents.map { Decimal($0) / Decimal(100) }

        let legRequest = FetchDescriptor<Transaction>(predicate: #Predicate {
            $0.id == debitID || $0.id == creditID || $0.transferGroupId == groupID
        })
        guard let existingLegs = try? context.fetch(legRequest) else { return false }

        let sourceID: UUID
        let destinationID: UUID
        let existingPair: (source: Transaction, destination: Transaction)?
        if existingLegs.isEmpty {
            guard currentPair.state == .fused || currentPair.state == .proposed,
                  (debitDraft.status == .pending || debitDraft.status == .incomplete),
                  (creditDraft.status == .pending || creditDraft.status == .incomplete) else { return false }
            sourceID = debitID
            destinationID = creditID
            existingPair = nil
        } else {
            // T21: conferma ripetuta -> ritrova le stesse due scritture senza duplicarle
            guard existingLegs.count == 2,
                  existingLegs.allSatisfy({ $0.isTransfer && $0.isDone && $0.transferGroupId.caseInsensitiveCompare(groupID) == .orderedSame && $0.amount == transferAmount }),
                  let out = existingLegs.first(where: { $0.transactionType == .uscita && $0.account?.id == debit.id }),
                  let incoming = existingLegs.first(where: { $0.transactionType == .entrata && $0.account?.id == credit.id }) else {
                return false
            }
            sourceID = out.id
            destinationID = incoming.id
            existingPair = (out, incoming)
        }

        let cpKey = BankTransferPairing.primaryCounterpartyKey(debit: debitDraft, credit: creditDraft)
        // Fase 1: prepara e valida la cassetta su file di staging PRIMA di scrivere in SwiftData.
        let prepared = await viewModel.prepareStagedCommit(.transferPair(
            pairId: pair.id,
            debitDraftId: debitDraft.id,
            creditDraftId: creditDraft.id,
            debitTransactionId: sourceID.uuidString,
            creditTransactionId: destinationID.uuidString,
            debitAccountId: debit.id.uuidString,
            creditAccountId: credit.id.uuidString,
            counterpartyKey: cpKey,
            nowEpochSeconds: nowEpochSeconds
        ))
        let staged: StagedBankInboxCommit
        switch prepared {
        case .staged(let token):
            staged = token
        case .failed(.preconditionFailed):
            return false
        case .failed(.ioFailed):
            viewModel.recordConfirmationError(existingPair == nil ? .rolledBack : .existingTransferInboxUpdateFailed)
            return false
        }

        // Fase 2: salva SwiftData (se fallisce, scarta lo staging senza toccare la cassetta).
        let source: Transaction
        let destination: Transaction
        var insertedFee: Transaction? = nil
        let createdNew: Bool

        if let existingPair {
            source = existingPair.source
            destination = existingPair.destination
            createdNew = false
        } else {
            source = Transaction(
                name: TransferPresentation.defaultStoredTitle,
                amount: transferAmount,
                type: .uscita,
                category: "Giroconto",
                categoryIcon: "arrow.left.arrow.right",
                date: date,
                isTransfer: true,
                transferGroupId: groupID,
                account: debit
            )
            destination = Transaction(
                name: TransferPresentation.defaultStoredTitle,
                amount: transferAmount,
                type: .entrata,
                category: "Giroconto",
                categoryIcon: "arrow.left.arrow.right",
                date: date,
                isTransfer: true,
                transferGroupId: groupID,
                account: credit
            )
            source.id = debitID
            destination.id = creditID
            context.insert(source)
            context.insert(destination)

            if let feeDecimal, feeDecimal > 0 {
                let feeFetch = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == feeID })
                let existingFee = (try? context.fetch(feeFetch))?.first
                if existingFee == nil {
                    // m3: nome localizzato e categoria coerente con le categorie esistenti (altrimenti "Altro")
                    let localizedFeeCategory = NSLocalizedString("bank_notif_transfer_fee_category", value: "Commissioni", comment: "")
                    let preferredFeeCategories = [feeCategoryName, localizedFeeCategory, "Commissioni"]
                    let matchedCat = preferredFeeCategories.lazy.compactMap { candidate in
                        categories.first(where: { $0.name.caseInsensitiveCompare(candidate) == .orderedSame })
                    }.first
                    let resolvedCat = matchedCat?.name ?? "Altro"
                    let catIcon = matchedCat?.icon
                        ?? categories.first(where: { $0.name == resolvedCat })?.icon
                        ?? DS.categoryIcon(for: resolvedCat)
                    let feeTx = Transaction(
                        name: NSLocalizedString("bank_notif_transfer_fee_name", value: "Commissione", comment: ""),
                        amount: feeDecimal,
                        type: .uscita,
                        category: resolvedCat,
                        categoryIcon: catIcon,
                        date: date,
                        isDone: true,
                        notes: "",
                        account: debit
                    )
                    feeTx.id = feeID
                    context.insert(feeTx)
                    insertedFee = feeTx
                }
            }

            let saved = saveContext?(context) ?? context.safeSave()
            guard saved else {
                source.account = nil
                destination.account = nil
                context.delete(source)
                context.delete(destination)
                if let insertedFee {
                    insertedFee.account = nil
                    context.delete(insertedFee)
                }
                context.rollback()
                AccountBalanceCache.shared.invalidateAll()
                await viewModel.discardStagedCommit(staged)
                viewModel.recordConfirmationError(.rolledBack)
                return false
            }
            createdNew = true
        }

        // Fase 3: promuove atomicamente lo staging nella cassetta.
        let commitResult = await viewModel.commitStagedCommit(staged)
        switch commitResult {
        case .committed:
            viewModel.clearConfirmationError()
            if createdNew {
                AccountBalanceCache.shared.invalidateAll()
                SyncService.shared.markTransactionDirty(source.id)
                SyncService.shared.markTransactionDirty(destination.id)
                if let insertedFee { SyncService.shared.markTransactionDirty(insertedFee.id) }
            }
            return true
        case .failed(let reason):
            // Fase 4: compenso SwiftData con retry; se fallisce anche il compenso, rollback context,
            // cache/sync coerenti con i movimenti salvati, riconciliazione pendente ed errore esplicito.
            if createdNew {
                source.account = nil
                destination.account = nil
                context.delete(source)
                context.delete(destination)
                if let insertedFee {
                    insertedFee.account = nil
                    context.delete(insertedFee)
                }
                if saveCompensation(context: context, saveContext: saveContext) {
                    AccountBalanceCache.shared.invalidateAll()
                    viewModel.recordConfirmationError(.rolledBack)
                } else {
                    context.rollback()
                    AccountBalanceCache.shared.invalidateAll()
                    SyncService.shared.markTransactionDirty(source.id)
                    SyncService.shared.markTransactionDirty(destination.id)
                    if let insertedFee { SyncService.shared.markTransactionDirty(insertedFee.id) }
                    if reason == .ioFailed {
                        await viewModel.enqueuePendingConfirmation(staged.kind, context: context)
                    }
                    viewModel.recordConfirmationError(.inboxUpdatePending)
                }
            } else if reason == .ioFailed {
                viewModel.recordConfirmationError(.existingTransferInboxUpdateFailed)
            }
            return false
        }
    }

    /// §28.6 (T10): trasforma un movimento ordinario E già confermato + una bozza del lato opposto
    /// in un trasferimento (in un unico salvataggio: crea coppia, cancella E) e restituisce il token Annulla.
    /// Non consentita se E è in spesa divisa, ricorrenza, ha allegati o è stato modificato da un altro dispositivo (T11).
    static func convertSingleSideToTransfer(
        _ draft: BankDraftItem,
        existingTransaction: Transaction,
        debit: Account,
        credit: Account,
        splitIndex: SplitIndex = .empty,
        modifiedRemotelyIds: Set<UUID> = [],
        attachmentTransactionIds: Set<UUID> = [],
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared,
        entitlementStore: EntitlementStore = .shared,
        saveContext: (@MainActor (ModelContext) -> Bool)? = nil
    ) async -> BankTransferConversionUndoToken? {
        guard entitlementStore.canWrite else {
            entitlementStore.presentedPaywallContext = .writeAttempt
            return nil
        }
        let inbox = ObjectIdentifier(viewModel)
        guard debit.id != credit.id, !debit.isArchived, !credit.isArchived,
              debit.modelContext === context, credit.modelContext === context,
              existingTransaction.modelContext === context,
              !existingTransaction.isTransfer, existingTransaction.isDone,
              !splitIndex.isSplitExpense(existingTransaction),
              !splitIndex.isReimbursement(existingTransaction),
              existingTransaction.templateId.isEmpty,
              existingTransaction.recurringFrequency.isEmpty,
              !attachmentTransactionIds.contains(existingTransaction.id),
              !modifiedRemotelyIds.contains(existingTransaction.id),
              inboxesConfirming.insert(inbox).inserted else { return nil }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        guard let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }),
              let amount = current.decimalAmount, amount > 0,
              existingTransaction.amount == amount,
              current.direction == .in || current.direction == .out else { return nil }

        // m2: tipo e conto di E devono essere coerenti con direction/debit/credit
        let expectedTxType: TransactionType = current.direction == .in ? .uscita : .entrata
        let expectedExistingAccountId = current.direction == .in ? debit.id : credit.id
        guard existingTransaction.transactionType == expectedTxType,
              existingTransaction.account?.id == expectedExistingAccountId else { return nil }

        let appCurrency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        guard appCurrency.caseInsensitiveCompare(current.currency) == .orderedSame else { return nil }

        if let accounts = try? context.fetch(FetchDescriptor<Account>()) {
            let accountRules = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
            let expectedLocalId = current.direction == .in ? credit.id : debit.id
            if let locked = accountRules.resolve(current).accountID, locked != expectedLocalId { return nil }
        }

        let originalSnapshot = (
            id: existingTransaction.id,
            name: existingTransaction.name,
            amount: existingTransaction.amount,
            type: existingTransaction.type,
            category: existingTransaction.category,
            categoryIcon: existingTransaction.categoryIcon,
            date: existingTransaction.date,
            isDone: existingTransaction.isDone,
            isFixed: existingTransaction.isFixed,
            notes: existingTransaction.notes,
            createdAt: existingTransaction.createdAt,
            accountId: existingTransaction.account?.id
        )

        let group = BankTransferDraft.stableID(
            ["bank-transfer-convert", existingTransaction.id.uuidString.lowercased(), current.id.lowercased(),
             debit.id.uuidString.lowercased(), credit.id.uuidString.lowercased()].joined(separator: "|")
        )
        let groupID = group.uuidString
        let debitID = BankTransferDraft.legID(group, credit: false)
        let creditID = BankTransferDraft.legID(group, credit: true)
        let transferDate = current.direction == .in
            ? existingTransaction.date
            : Date(timeIntervalSince1970: TimeInterval(current.eventAtEpochSeconds))

        let linkedId = (current.direction == .in ? creditID : debitID).uuidString
        let companionId = (current.direction == .in ? debitID : creditID).uuidString
        let memoryEventId = "convert|\(current.id)|\(originalSnapshot.id.uuidString.lowercased())"

        // Fase 1: prepara e valida la cassetta su file di staging PRIMA di toccare SwiftData (non cancella E se fallisce).
        let prepared = await viewModel.prepareStagedCommit(.singleDraft(
            draftId: current.id,
            linkedTransactionId: linkedId,
            companionTransactionId: companionId,
            nowEpochSeconds: nowEpochSeconds
        ))
        let staged: StagedBankInboxCommit
        switch prepared {
        case .staged(let token):
            staged = token
        case .failed(.preconditionFailed):
            return nil
        case .failed(.ioFailed):
            viewModel.recordConfirmationError(.conversionRolledBack)
            return nil
        }

        // Fase 2: salva SwiftData (se fallisce, rollback ripristina E e scarta lo staging).
        let source = Transaction(
            name: TransferPresentation.defaultStoredTitle,
            amount: amount,
            type: .uscita,
            category: "Giroconto",
            categoryIcon: "arrow.left.arrow.right",
            date: transferDate,
            isTransfer: true,
            transferGroupId: groupID,
            account: debit
        )
        let destination = Transaction(
            name: TransferPresentation.defaultStoredTitle,
            amount: amount,
            type: .entrata,
            category: "Giroconto",
            categoryIcon: "arrow.left.arrow.right",
            date: transferDate,
            isTransfer: true,
            transferGroupId: groupID,
            account: credit
        )
        source.id = debitID
        destination.id = creditID

        let originalAccount = existingTransaction.account
        context.delete(existingTransaction)
        context.insert(source)
        context.insert(destination)
        let saved = saveContext?(context) ?? context.safeSave()
        guard saved else {
            source.account = nil
            destination.account = nil
            context.rollback()
            AccountBalanceCache.shared.invalidateAll()
            await viewModel.discardStagedCommit(staged)
            viewModel.recordConfirmationError(.conversionRolledBack)
            return nil
        }

        // Fase 3: promuove atomicamente lo staging nella cassetta.
        let commitResult = await viewModel.commitStagedCommit(staged)
        switch commitResult {
        case .committed:
            viewModel.clearConfirmationError()
            AccountBalanceCache.shared.invalidateAll()
            SyncService.shared.markTransactionDirty(source.id)
            SyncService.shared.markTransactionDirty(destination.id)
            let cp = BankTransferPairing.normalizedCounterparty(for: current)
            _ = await viewModel.recordLearnedTransferPair(
                debitAccountId: debit.id.uuidString,
                creditAccountId: credit.id.uuidString,
                counterpartyKey: cp.isEmpty ? nil : cp,
                eventId: memoryEventId,
                at: nowEpochSeconds
            )

            return BankTransferConversionUndoToken(
                draftId: current.id,
                memoryEventId: memoryEventId,
                debitLegId: debitID,
                creditLegId: creditID,
                originalId: originalSnapshot.id,
                originalName: originalSnapshot.name,
                originalAmount: originalSnapshot.amount,
                originalType: originalSnapshot.type,
                originalCategory: originalSnapshot.category,
                originalCategoryIcon: originalSnapshot.categoryIcon,
                originalDate: originalSnapshot.date,
                originalIsDone: originalSnapshot.isDone,
                originalIsFixed: originalSnapshot.isFixed,
                originalNotes: originalSnapshot.notes,
                originalCreatedAt: originalSnapshot.createdAt,
                originalAccountId: originalSnapshot.accountId
            )
        case .failed(let reason):
            // Fase 4: compenso SwiftData con retry; se il ripristino riesce marca dirty il movimento
            // ripristinato (così un eventuale pull sync non può mai rimuoverlo). Se anche il compenso
            // fallisce: rollback context, cache/sync coerenti con i leg salvati, riconciliazione pendente ed errore.
            source.account = nil
            destination.account = nil
            context.delete(source)
            context.delete(destination)
            let restored = Transaction(
                name: originalSnapshot.name,
                amount: originalSnapshot.amount,
                type: TransactionType(rawValue: originalSnapshot.type) ?? .uscita,
                category: originalSnapshot.category,
                categoryIcon: originalSnapshot.categoryIcon,
                date: originalSnapshot.date,
                isDone: originalSnapshot.isDone,
                isFixed: originalSnapshot.isFixed,
                notes: originalSnapshot.notes,
                account: originalAccount
            )
            restored.id = originalSnapshot.id
            restored.createdAt = originalSnapshot.createdAt
            context.insert(restored)
            if saveCompensation(context: context, saveContext: saveContext) {
                AccountBalanceCache.shared.invalidateAll()
                SyncService.shared.markTransactionDirty(restored.id)
                viewModel.recordConfirmationError(.conversionRolledBack)
            } else {
                context.rollback()
                AccountBalanceCache.shared.invalidateAll()
                SyncService.shared.markTransactionDirty(source.id)
                SyncService.shared.markTransactionDirty(destination.id)
                if reason == .ioFailed {
                    await viewModel.enqueuePendingConfirmation(staged.kind, context: context)
                }
                viewModel.recordConfirmationError(.inboxUpdatePending)
            }
            return nil
        }
    }

    /// §28.6 (T10): Annulla la conversione ripristinando E con i suoi campi originali, rimuovendo i 2 leg
    /// e riportando la bozza in stato `pending`.
    @discardableResult
    static func undoTransferConversion(
        _ token: BankTransferConversionUndoToken,
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared
    ) async -> Bool {
        // B2: idempotente e protetto da doppio tocco; richiede entrambi i lati presenti e originalId assente
        let inbox = ObjectIdentifier(viewModel)
        guard token.debitLegId != token.creditLegId,
              inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        let debitId = token.debitLegId
        let creditId = token.creditLegId
        let originalId = token.originalId
        let legsRequest = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == debitId || $0.id == creditId })
        guard let legs = try? context.fetch(legsRequest),
              legs.count == 2,
              Set(legs.map(\.id)) == [debitId, creditId] else { return false }

        var originalRequest = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == originalId })
        originalRequest.fetchLimit = 1
        guard let existingOriginal = try? context.fetch(originalRequest),
              existingOriginal.isEmpty else { return false }

        for leg in legs { context.delete(leg) }

        let account: Account? = {
            guard let accId = token.originalAccountId else { return nil }
            let req = FetchDescriptor<Account>(predicate: #Predicate { $0.id == accId })
            return (try? context.fetch(req))?.first
        }()

        let restored = Transaction(
            name: token.originalName,
            amount: token.originalAmount,
            type: TransactionType(rawValue: token.originalType) ?? .uscita,
            category: token.originalCategory,
            categoryIcon: token.originalCategoryIcon,
            date: token.originalDate,
            isDone: token.originalIsDone,
            isFixed: token.originalIsFixed,
            notes: token.originalNotes,
            account: account
        )
        restored.id = token.originalId
        restored.createdAt = token.originalCreatedAt
        context.insert(restored)

        guard context.safeSave() else {
            context.rollback()
            return false
        }
        AccountBalanceCache.shared.invalidateAll()
        SyncService.shared.markTransactionDirty(restored.id)
        await viewModel.revertDraftToPending(draftId: token.draftId, undoEventId: token.memoryEventId)
        return true
    }

    /// §28.6 (T12): collega una bozza bancaria a un trasferimento manuale già registrato senza creare nuovi movimenti.
    @discardableResult
    static func linkNoticeToExistingTransfer(
        _ draft: BankDraftItem,
        transfer: TransferPresentation,
        context: ModelContext,
        viewModel: BankInboxViewModel = .shared
    ) async -> Bool {
        let inbox = ObjectIdentifier(viewModel)
        guard let debit = transfer.debit, let credit = transfer.credit,
              let from = debit.account, let to = credit.account,
              !from.isArchived, !to.isArchived, from.id != to.id,
              debit.isTransfer, credit.isTransfer, debit.isDone, credit.isDone,
              debit.amount == credit.amount,
              inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload(context: context)
        guard let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }),
              let amount = current.decimalAmount, amount == debit.amount else { return false }

        let appCurrency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        guard appCurrency.caseInsensitiveCompare(current.currency) == .orderedSame else { return false }

        if let accounts = try? context.fetch(FetchDescriptor<Account>()) {
            let accountRules = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
            guard accountRules.permitsLinking(current, debit: from.id, credit: to.id, requiresVerifiedEvidence: false) else {
                return false
            }
        }

        let linkedId = (current.direction == .in ? credit.id : debit.id).uuidString
        return await viewModel.markConfirmed(
            draftId: current.id,
            linkedTransactionId: linkedId,
            rememberAccountSource: nil,
            accountId: nil,
            learnMerchant: nil
        )
    }

}
