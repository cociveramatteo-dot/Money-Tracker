import Foundation

/// A giroconto is one row with a debit and credit linked by the existing ledger group.
struct TransferPresentation {
    static let defaultStoredTitle = "Trasferimento"

    let debit: Transaction?
    let credit: Transaction?

    static func customTitle(_ storedTitle: String) -> String? {
        let title = storedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != defaultStoredTitle,
              !title.hasPrefix("Trasferimento → "), !title.hasPrefix("Trasferimento ← ") else { return nil }
        return title
    }

    var customTitle: String? {
        if let debit, let credit, debit.name == credit.name {
            let title = debit.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty || title == Self.defaultStoredTitle ? nil : title
        }
        return debit.flatMap { Self.customTitle($0.name) } ?? credit.flatMap { Self.customTitle($0.name) }
    }

    var title: String {
        customTitle ?? NSLocalizedString("Trasferimento", comment: "Default title for an internal transfer")
    }

    var route: String {
        "\(debit?.account?.name ?? "—") → \(credit?.account?.name ?? "—")"
    }

    func matches(_ query: String) -> Bool {
        title.localizedCaseInsensitiveContains(query) || route.localizedCaseInsensitiveContains(query)
    }

    static func pairedLeg(of transaction: Transaction, in transactions: [Transaction]) -> Transaction? {
        guard transaction.isTransfer, !transaction.transferGroupId.isEmpty else { return nil }
        let matches = transactions.filter {
            $0.isTransfer && $0.id != transaction.id && $0.type != transaction.type &&
                $0.transferGroupId.caseInsensitiveCompare(transaction.transferGroupId) == .orderedSame
        }
        return matches.count == 1 ? matches.first : nil
    }

    struct Index {
        private let pairs: [UUID: TransferPresentation]

        init(_ transactions: [Transaction]) {
            let transfers = transactions.filter { $0.isTransfer && !$0.transferGroupId.isEmpty }
            let groups = Dictionary(grouping: transfers) { $0.transferGroupId.lowercased() }
            var pairs: [UUID: TransferPresentation] = [:]
            for group in groups.values where group.count == 2 {
                guard let debit = group.first(where: { $0.type == TransactionType.uscita.rawValue }),
                      let credit = group.first(where: { $0.type == TransactionType.entrata.rawValue }),
                      debit.id != credit.id, debit.amount == credit.amount, debit.isDone == credit.isDone else { continue }
                if !Calendar.current.isDate(debit.date, inSameDayAs: credit.date) {
                    guard let groupID = UUID(uuidString: debit.transferGroupId),
                          debit.id == BankTransferDraft.legID(groupID, credit: false),
                          credit.id == BankTransferDraft.legID(groupID, credit: true) else { continue }
                }
                let transfer = TransferPresentation(debit: debit, credit: credit)
                pairs[debit.id] = transfer
                pairs[credit.id] = transfer
            }
            self.pairs = pairs
        }

        func presentation(for transaction: Transaction) -> TransferPresentation? {
            guard transaction.isTransfer else { return nil }
            return pairs[transaction.id] ?? TransferPresentation(
                debit: transaction.transactionType == .uscita ? transaction : nil,
                credit: transaction.transactionType == .entrata ? transaction : nil
            )
        }

        func oneRowPerTransfer(in transactions: [Transaction]) -> [Transaction] {
            var seen = Set<UUID>()
            return transactions.compactMap { transaction in
                guard let debit = pairs[transaction.id]?.debit else { return transaction }
                return seen.insert(debit.id).inserted ? debit : nil
            }
        }
    }
}
