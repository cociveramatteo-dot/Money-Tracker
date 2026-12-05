import CryptoKit
import Foundation

nonisolated enum BankTransferDraft {
    struct ReferenceIndex {
        private let draftsByReference: [String: [BankDraftItem]]

        init(_ drafts: [BankDraftItem]) {
            var groups: [String: [BankDraftItem]] = [:]
            for draft in drafts {
                if let reference = draft.transferReferenceHash {
                    groups[reference, default: []].append(draft)
                }
            }
            draftsByReference = groups
        }

        func candidates(for draft: BankDraftItem) -> [BankDraftItem] {
            guard let reference = draft.transferReferenceHash else { return [] }
            return draftsByReference[reference] ?? []
        }
    }

    private static let reference = try! NSRegularExpression(
        pattern: #"\b(trn|cro|end[- ]to[- ]end (?:id|reference))(?:[ \t]*[:#][ \t]*|[ \t]+)([a-z0-9][a-z0-9-]{9,39})(?![a-z0-9-])"#
    )

    static func operationText(_ text: String) -> String {
        BankTextNormalizer.foldForMatch(text).replacingOccurrences(
            of: #"\b(?:causale|payment description|payment purpose|memo|verwendungszweck|motif|objet du virement|concepto)\b[ \t]*(?:[:=][ \t]*)?(?:\r?\n[ \t]*)?[^\r\n;|]*"#,
            with: "", options: .regularExpression
        )
    }

    static func signals(in text: String) -> (explicit: Bool, referenceHash: String?) {
        let folded = operationText(text)
        let explicit = folded.range(of: #"\b(giroconto|tra i tuoi conti|tra conti propri|between your (own )?accounts|entre tus cuentas|entre vos comptes|zwischen ihren eigenen konten)\b"#, options: .regularExpression) != nil
        let ns = folded as NSString
        let values = Set(reference.matches(in: folded, range: NSRange(location: 0, length: ns.length)).compactMap { match -> String? in
            let value = ns.substring(with: match.range(at: 2))
            guard value.contains(where: \.isNumber), Set(value).count >= 5 else { return nil }
            let label = ns.substring(with: match.range(at: 1))
            return (label.hasPrefix("end") ? "e2e" : label) + "|" + value
        })
        return (explicit, values.count == 1 ? values.first.map { digest($0).map { String(format: "%02x", $0) }.joined() } : nil)
    }

    static func relatedNotices(for draft: BankDraftItem, in drafts: [BankDraftItem]) -> [BankDraftItem] {
        guard let reference = draft.transferReferenceHash else { return [] }
        return drafts.filter { other in
            guard other.id != draft.id, other.status != .dismissed, other.awaitsSettlement != true,
                  other.possibleDuplicateOfId == nil,
                  other.transferReferenceHash == reference else { return false }
            let (delta, overflow) = other.eventAtEpochSeconds.subtractingReportingOverflow(draft.eventAtEpochSeconds)
            return !overflow && (-604800...604800).contains(delta)
        }
    }

    static func counterpart(for draft: BankDraftItem, in drafts: [BankDraftItem],
                            accountID: (BankDraftItem) -> String? = { $0.suggestedAccountId }) -> BankDraftItem? {
        guard draft.direction != .unknown else { return nil }
        let matches = relatedNotices(for: draft, in: drafts).filter { $0.direction != .unknown && $0.direction != draft.direction }
        guard matches.count == 1, let other = matches.first, let amount = draft.amountCents, amount > 0,
              other.amountCents == amount, other.currency.caseInsensitiveCompare(draft.currency) == .orderedSame,
              let account = accountID(draft), let otherAccount = accountID(other),
              otherAccount.caseInsensitiveCompare(account) != .orderedSame else { return nil }
        return other
    }

    static func groupID(for draft: BankDraftItem, debit: UUID, credit: UUID) -> UUID? {
        if let reference = draft.transferReferenceHash {
            return stableID(["bank-transfer", reference, debit.uuidString.lowercased(), credit.uuidString.lowercased()].joined(separator: "|"))
        }
        return UUID(uuidString: draft.id)
    }

    static func legID(_ groupID: UUID, credit: Bool) -> UUID {
        stableID("bank-transfer-leg|\(groupID.uuidString.lowercased())|\(credit ? "credit" : "debit")")
    }

    private static func digest(_ value: String) -> [UInt8] {
        Array(SHA256.hash(data: Data(value.utf8)))
    }

    static func stableID(_ value: String) -> UUID {
        var b = digest(value)
        b[6] = (b[6] & 15) | 128
        b[8] = (b[8] & 63) | 128
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}
