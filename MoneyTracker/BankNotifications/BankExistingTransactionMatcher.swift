import Foundation

/// Risultato della ricerca del primo lato già registrato come spesa/entrata E (§28.6, T10, T11).
@MainActor
struct BankExistingSingleSideTransferMatch {
    enum BlockReason: Equatable, Sendable {
        case split
        case recurring
        case attachments
        case modifiedRemotely
    }

    let transaction: Transaction
    let blockReason: BlockReason?
    var canConvert: Bool { blockReason == nil }
}

/// Anti-doppioni tra bozze bancarie e movimenti già registrati dall'utente (S-83).
/// Collega le `Transaction` SwiftData al motore puro `BankNotificationEngine.findExistingTransactionMatches`.
@MainActor
enum BankExistingTransactionMatcher {

    /// Giorni di storico dei movimenti da considerare (coincide con la finestra massima del motore + margine).
    static let lookbackDays = 60

    /// Importo in centesimi senza passare da `Double` (arrotondamento bancario non necessario: gli importi hanno 2 decimali).
    static func cents(_ amount: Decimal) -> Int64 {
        var value = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    static func existing(from transaction: Transaction) -> ExistingTxForDedup {
        ExistingTxForDedup(
            id: transaction.id.uuidString,
            name: transaction.name,
            direction: transaction.transactionType == .entrata ? .in : .out,
            amountCents: cents(transaction.amount),
            accountId: transaction.account?.id.uuidString,
            dateEpochSeconds: Int64(transaction.date.timeIntervalSince1970),
            isDone: transaction.isDone,
            isTransfer: transaction.isTransfer
        )
    }

    /// Movimenti che potrebbero essere già la stessa operazione della bozza (max 3, i più vicini).
    /// Nessun risultato se la bozza non è completa, non è in attesa o l'utente ha già risposto «È un altro».
    static func matches(for draft: BankDraftItem, in transactions: [Transaction]) -> [Transaction] {
        guard draft.status == .pending,
              draft.existingMatchDismissed != true,
              draft.direction != .unknown,
              let draftCents = draft.amountCents, draftCents > 0 else { return [] }
        // Prefiltro economico (stessa regola del motore: ±7 giorni al massimo, stesso importo) prima di convertire:
        // con molte bozze e molti movimenti evita migliaia di allocazioni a ogni ridisegno della schermata.
        let window = TimeInterval(7 * 86_400)
        let event = TimeInterval(draft.eventAtEpochSeconds)
        let candidates = transactions.filter {
            abs($0.date.timeIntervalSince1970 - event) <= window && cents($0.amount) == draftCents
        }
        let found = BankNotificationEngine.findExistingTransactionMatches(
            direction: draft.direction,
            amountCents: draftCents,
            eventAtEpochSeconds: draft.eventAtEpochSeconds,
            accountId: draft.suggestedAccountId?.uppercased(),
            cleanedMerchant: draft.cleanedMerchant,
            transactions: candidates.map(existing(from:))
        )
        let ids = found.map(\.id)
        let byId = Dictionary(candidates.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0] }
    }

    /// §28.6 (T10 / T11): cerca un movimento ordinario E di verso opposto, stesso importo, conto diverso
    /// entro la finestra di trasferimento §28.2.5. Rifiuta la conversione se E è in spesa divisa,
    /// ricorrenza, ha allegati o è stato modificato da un altro dispositivo.
    static func singleSideTransferMatch(
        for draft: BankDraftItem,
        resolvedAccountId: UUID?,
        appCurrency: String = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR",
        in transactions: [Transaction],
        splitIndex: SplitIndex = .empty,
        modifiedRemotelyIds: Set<UUID> = [],
        attachmentTransactionIds: Set<UUID> = []
    ) -> BankExistingSingleSideTransferMatch? {
        guard draft.status == .pending || draft.status == .incomplete,
              draft.existingMatchDismissed != true,
              !BankAccountDirectory.isWalletSource(draft.sourceId, channel: draft.channel),
              draft.suggestsOwnTransfer != true,
              draft.possibleDuplicateOfId == nil,
              draft.awaitsSettlement != true,
              draft.direction == .in || draft.direction == .out,
              draft.currency.caseInsensitiveCompare(appCurrency) == .orderedSame,
              let draftCents = draft.amountCents, draftCents > 0 else { return nil }

        let isInstant = BankTransferPairing.isInstantDraft(draft)
        let expectedTxType: TransactionType = draft.direction == .in ? .uscita : .entrata

        let candidates = transactions.filter { tx in
            guard !tx.isTransfer, tx.isDone,
                  tx.transactionType == expectedTxType,
                  cents(tx.amount) == draftCents,
                  let acc = tx.account, !acc.isArchived, acc.accountType != .contanti else { return false }
            if let resolvedAccountId, acc.id == resolvedAccountId { return false }
            let txEpoch = Int64(tx.date.timeIntervalSince1970)
            let debitEpoch = draft.direction == .in ? txEpoch : draft.eventAtEpochSeconds
            let creditEpoch = draft.direction == .in ? draft.eventAtEpochSeconds : txEpoch
            return BankTransferPairing.isWithinTransferWindow(
                debitEpoch: debitEpoch,
                creditEpoch: creditEpoch,
                isInstant: isInstant
            )
        }
        guard candidates.count == 1, let match = candidates.first else { return nil }

        let blockReason: BankExistingSingleSideTransferMatch.BlockReason? = {
            if splitIndex.isSplitExpense(match) || splitIndex.isReimbursement(match) { return .split }
            if !match.templateId.isEmpty || !match.recurringFrequency.isEmpty { return .recurring }
            if attachmentTransactionIds.contains(match.id) { return .attachments }
            if modifiedRemotelyIds.contains(match.id) { return .modifiedRemotely }
            return nil
        }()
        return BankExistingSingleSideTransferMatch(transaction: match, blockReason: blockReason)
    }

    /// §28.6 (T12): trasferimento manuale A -> B già registrato con lo stesso importo entro la finestra §28.2.5
    /// (anche senza TRN/CRO/E2E) → offre «Collega avviso» senza creare nuovi movimenti.
    static func manualTransferMatch(
        for draft: BankDraftItem,
        resolvedAccountId: UUID?,
        appCurrency: String = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR",
        in transactions: [Transaction],
        accountRules: BankDraftAccounts? = nil
    ) -> TransferPresentation? {
        guard draft.status == .pending || draft.status == .incomplete,
              draft.existingMatchDismissed != true,
              !BankAccountDirectory.isWalletSource(draft.sourceId, channel: draft.channel),
              draft.possibleDuplicateOfId == nil,
              draft.awaitsSettlement != true,
              draft.direction == .in || draft.direction == .out,
              draft.currency.caseInsensitiveCompare(appCurrency) == .orderedSame,
              let draftCents = draft.amountCents, draftCents > 0 else { return nil }

        let isInstant = BankTransferPairing.isInstantDraft(draft)
        let grouped = Dictionary(
            grouping: transactions.filter { $0.isTransfer && $0.isDone && !$0.transferGroupId.isEmpty },
            by: { $0.transferGroupId.lowercased() }
        )
        var matches: [TransferPresentation] = []
        for (_, rows) in grouped {
            guard rows.count == 2,
                  let debit = rows.first(where: { $0.transactionType == .uscita }),
                  let credit = rows.first(where: { $0.transactionType == .entrata }),
                  cents(debit.amount) == draftCents,
                  cents(credit.amount) == draftCents,
                  let from = debit.account, !from.isArchived,
                  let to = credit.account, !to.isArchived,
                  from.id != to.id else { continue }

            if let resolvedAccountId {
                if draft.direction == .out && from.id != resolvedAccountId { continue }
                if draft.direction == .in && to.id != resolvedAccountId { continue }
            }
            if let accountRules, !accountRules.permitsLinking(draft, debit: from.id, credit: to.id, requiresVerifiedEvidence: false) {
                continue
            }
            let transferEpoch = Int64(debit.date.timeIntervalSince1970)
            let draftEpoch = draft.eventAtEpochSeconds
            let inWindow = BankTransferPairing.isWithinTransferWindow(
                debitEpoch: transferEpoch, creditEpoch: draftEpoch, isInstant: isInstant
            ) || BankTransferPairing.isWithinTransferWindow(
                debitEpoch: draftEpoch, creditEpoch: transferEpoch, isInstant: isInstant
            )
            guard inWindow else { continue }
            matches.append(TransferPresentation(debit: debit, credit: credit))
        }
        return matches.count == 1 ? matches.first : nil
    }
}
