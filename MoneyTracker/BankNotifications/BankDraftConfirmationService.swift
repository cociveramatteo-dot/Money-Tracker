import Foundation
import SwiftData

/// Conferma bozza bancaria -> crea `Transaction` reale con `Decimal` esatto,
/// rispetta il gate S-92 (`FullAccessGate`), applica S-83n memoria esercenti e segna dirty per sync (§9.3).
@MainActor
enum BankDraftConfirmationService {
    private static var inFlight: Set<String> = []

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

        guard let transactionID = UUID(uuidString: draft.id), inFlight.insert(draft.id).inserted else { return nil }
        defer { inFlight.remove(draft.id) }

        await viewModel.reload()
        guard let current = viewModel.snapshot.activeDrafts.first(where: { $0.id == draft.id }),
              current.awaitsSettlement != true, current.possibleDuplicateOfId == nil,
              current.eventAtEpochSeconds == draft.eventAtEpochSeconds,
              current.amountCents == draft.amountCents, !account.isArchived else { return nil }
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
}
