import Foundation
import SwiftData

/// Conferma bozza bancaria -> crea `Transaction` reale con `Decimal` esatto,
/// rispetta il gate S-92 (`FullAccessGate`), applica S-83n memoria esercenti e segna dirty per sync (§9.3).
@MainActor
enum BankDraftConfirmationService {
    @discardableResult
    static func confirmDraft(
        _ draft: BankDraftItem,
        name: String,
        amount: Decimal,
        direction: BankMovementDirection,
        categoryName: String,
        date: Date,
        account: Account?,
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
        guard amount > 0, direction != .unknown, let account, !account.isArchived else { return nil }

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
