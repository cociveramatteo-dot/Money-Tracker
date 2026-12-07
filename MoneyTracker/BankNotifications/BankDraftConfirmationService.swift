import Foundation
import SwiftData

/// Conferma bozza bancaria -> crea `Transaction` reale con `Decimal` esatto,
/// rispetta il gate S-92 (`FullAccessGate`), applica S-83n memoria esercenti e segna dirty per sync (§9.3).
@MainActor
enum BankDraftConfirmationService {
    private static var inboxesConfirming: Set<ObjectIdentifier> = []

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

        await viewModel.reload()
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

        await viewModel.markConfirmed(
            draftId: draft.id,
            linkedTransactionId: tx.id.uuidString,
            rememberAccountSource: nil,
            accountId: account.accountType != .contanti ? account.id.uuidString : nil,
            learnMerchant: learnTuple,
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
        entitlementStore: EntitlementStore = .shared
    ) async -> Bool {
        guard entitlementStore.canWrite else {
            entitlementStore.presentedPaywallContext = .writeAttempt
            return false
        }
        let inbox = ObjectIdentifier(viewModel)
        guard debit.id != credit.id, amount > 0, amount <= 1_000_000_000,
              let draftID = UUID(uuidString: draft.id), inboxesConfirming.insert(inbox).inserted else { return false }
        defer { inboxesConfirming.remove(inbox) }

        await viewModel.reload()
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
        let source: Transaction
        let destination: Transaction
        if existing.isEmpty {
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
            guard context.safeSave() else {
                context.delete(source)
                context.delete(destination)
                return false
            }
            AccountBalanceCache.shared.invalidateAll()
        } else {
            let eventDate = Date(timeIntervalSince1970: TimeInterval(current.eventAtEpochSeconds))
            guard existing.count == 2, existing.allSatisfy({ $0.isTransfer && $0.isDone && $0.transferGroupId.caseInsensitiveCompare(groupID) == .orderedSame && $0.amount == amount }),
                  let out = existing.first(where: { $0.transactionType == .uscita && $0.account?.id == debit.id }),
                  let incoming = existing.first(where: { $0.transactionType == .entrata && $0.account?.id == credit.id }),
                  !confirmed.isEmpty || out.id == draftID || abs(out.date.timeIntervalSince(eventDate)) <= 604800 else { return false }
            source = out
            destination = incoming
        }
        if confirmed.isEmpty {
            SyncService.shared.markTransactionDirty(source.id)
            SyncService.shared.markTransactionDirty(destination.id)
        }

        if let counterpart = accountRules.counterpart(for: current), counterpart.status != .confirmed,
           amount == current.decimalAmount, currency.caseInsensitiveCompare(current.currency) == .orderedSame,
           endpoints.debit.accountID == debit.id, endpoints.credit.accountID == credit.id,
           accountRules.permitsLinking(counterpart, debit: debit.id, credit: credit.id, requiresVerifiedEvidence: true) {
            await viewModel.markConfirmed(draftId: counterpart.id, linkedTransactionId: source.id.uuidString,
                                          rememberAccountSource: nil, accountId: nil, learnMerchant: nil)
        }
        let observations = rememberAccounts && confirmed.isEmpty
            ? accountRules.observations(current, debit: debit, credit: credit) : []
        await viewModel.markConfirmed(draftId: current.id, linkedTransactionId: source.id.uuidString,
                                      rememberAccountSource: nil, accountId: nil, learnMerchant: nil,
                                      accountObservations: observations)
        return true
    }

}
