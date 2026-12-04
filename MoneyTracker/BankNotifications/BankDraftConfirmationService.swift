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
        let appCurrency = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
        guard appCurrency.caseInsensitiveCompare(enteredCurrency ?? current.currency) == .orderedSame else { return nil }
        var existingDescriptor = FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == transactionID })
        existingDescriptor.fetchLimit = 1
        guard let existing = try? context.fetch(existingDescriptor) else { return nil }
        if let saved = existing.first {
            SyncService.shared.markTransactionDirty(saved.id)
            await viewModel.markConfirmed(draftId: draft.id, linkedTransactionId: saved.id.uuidString,
                                          rememberAccountSource: nil, accountId: nil, learnMerchant: nil)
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

        let rememberSrc: (sourceId: String, last4: String?)? = rememberAccount
            ? draft.last4.map { (draft.sourceId, $0) }
            : nil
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
            rememberAccountSource: rememberSrc,
            accountId: account.id.uuidString,
            learnMerchant: learnTuple
        )
        return tx
    }

    @discardableResult
    static func confirmOwnTransfer(
        _ draft: BankDraftItem,
        amount: Decimal,
        date: Date,
        debit: Account,
        credit: Account,
        currency: String,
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
              current == draft, current.awaitsSettlement != true, current.possibleDuplicateOfId == nil,
              !debit.isArchived, !credit.isArchived,
              debit.modelContext === context, credit.modelContext === context,
              (UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR").caseInsensitiveCompare(currency) == .orderedSame,
              let group = BankTransferDraft.groupID(for: current, debit: debit.id, credit: credit.id)
        else { return false }

        let groupID = group.uuidString
        let related = BankTransferDraft.relatedNotices(for: current, in: viewModel.snapshot.drafts)
        let confirmed = related.filter { $0.status == .confirmed }
        let linkedIDs = Set(confirmed.map { $0.linkedTransactionId.flatMap(UUID.init(uuidString:)) })
        guard linkedIDs.count <= 1, !linkedIDs.contains(nil) else { return false }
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
        } else {
            let eventDate = Date(timeIntervalSince1970: TimeInterval(current.eventAtEpochSeconds))
            guard existing.count == 2, existing.allSatisfy({ $0.isTransfer && $0.isDone && $0.transferGroupId.caseInsensitiveCompare(groupID) == .orderedSame && $0.amount == amount }),
                  let out = existing.first(where: { $0.transactionType == .uscita && $0.account?.id == debit.id }),
                  let incoming = existing.first(where: { $0.transactionType == .entrata && $0.account?.id == credit.id }),
                  out.id == draftID || abs(out.date.timeIntervalSince(eventDate)) <= 604800 else { return false }
            source = out
            destination = incoming
        }
        SyncService.shared.markTransactionDirty(source.id)
        SyncService.shared.markTransactionDirty(destination.id)

        let counterpart = BankTransferDraft.counterpart(for: current, in: viewModel.snapshot.drafts)
        let localAccount = current.direction == .out ? debit.id : credit.id
        let remoteAccount = current.direction == .out ? credit.id : debit.id
        if let counterpart, counterpart.status != .confirmed, amount == current.decimalAmount,
           currency.caseInsensitiveCompare(current.currency) == .orderedSame,
           current.suggestedAccountId?.caseInsensitiveCompare(localAccount.uuidString) == .orderedSame,
           counterpart.suggestedAccountId?.caseInsensitiveCompare(remoteAccount.uuidString) == .orderedSame {
            await viewModel.markConfirmed(draftId: counterpart.id, linkedTransactionId: source.id.uuidString,
                                          rememberAccountSource: nil, accountId: nil, learnMerchant: nil)
        }
        await viewModel.markConfirmed(draftId: current.id, linkedTransactionId: source.id.uuidString,
                                      rememberAccountSource: nil, accountId: nil, learnMerchant: nil)
        return true
    }

}
