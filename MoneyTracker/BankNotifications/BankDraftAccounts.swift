import Foundation
import SwiftData

/// Resolves current rules against the accounts in the open ledger. Saved draft suggestions are historical.
@MainActor
struct BankDraftAccounts {
    struct TransferEndpoints {
        let debit: BankAccountDirectory.Resolution
        let credit: BankAccountDirectory.Resolution
        let contradictsVerifiedRoute: Bool
    }

    let snapshot: BankInboxSnapshot
    private let referenceIndex: BankTransferDraft.ReferenceIndex?
    private let links: [BankAccountLink]
    private let activeAccountIDs: Set<UUID>

    init(accounts: [Account], snapshot: BankInboxSnapshot, referenceIndex: BankTransferDraft.ReferenceIndex? = nil) {
        self.snapshot = snapshot
        self.referenceIndex = referenceIndex
        let digital = accounts.filter { $0.accountType != .contanti }
        let profileIDs = Set(digital.map(\.id))
        links = (snapshot.accountLinks ?? []).filter { profileIDs.contains($0.accountId) }
        activeAccountIDs = Set(digital.filter { !$0.isArchived }.map(\.id))
    }

    func resolve(_ draft: BankDraftItem, role: BankAccountEvidence.Role = .local) -> BankAccountDirectory.Resolution {
        BankAccountDirectory.resolve(
            draft, role: role, links: links, activeAccounts: activeAccountIDs,
            suspendedRules: snapshot.suspendedAccountRules ?? []
        )
    }

    private func localEndpoint(_ draft: BankDraftItem) -> BankAccountDirectory.Resolution {
        let role: BankAccountEvidence.Role
        switch draft.direction {
        case .out: role = .debit
        case .in: role = .credit
        case .unknown: return resolve(draft)
        }
        return combine(resolve(draft, role: role), resolve(draft))
    }

    func counterpart(for draft: BankDraftItem) -> BankDraftItem? {
        BankTransferDraft.counterpart(for: draft, in: referenceIndex?.candidates(for: draft) ?? snapshot.drafts) {
            localEndpoint($0).accountID?.uuidString
        }
    }

    func transferEndpoints(_ draft: BankDraftItem) -> TransferEndpoints {
        let local = resolve(draft)
        let remote = counterpart(for: draft).map(localEndpoint) ?? .unknown
        var debit = resolve(draft, role: .debit)
        var credit = resolve(draft, role: .credit)
        var contradictsVerifiedRoute = false
        switch draft.direction {
        case .out:
            contradictsVerifiedRoute = disagree(debit, local) || disagree(credit, remote)
            debit = combine(debit, local)
            credit = combine(credit, remote)
        case .in:
            contradictsVerifiedRoute = disagree(debit, remote) || disagree(credit, local)
            debit = combine(debit, remote)
            credit = combine(credit, local)
        case .unknown:
            break
        }
        if let source = debit.accountID, source == credit.accountID {
            return TransferEndpoints(debit: .conflict, credit: .conflict, contradictsVerifiedRoute: true)
        }
        let ruleConflict = hasVerifiedRuleConflict(draft) && (debit == .conflict || credit == .conflict)
        return TransferEndpoints(
            debit: debit,
            credit: credit,
            contradictsVerifiedRoute: contradictsVerifiedRoute || ruleConflict
        )
    }

    private func hasVerifiedRuleConflict(_ draft: BankDraftItem) -> Bool {
        guard let evidence = draft.accountEvidence, !evidence.ambiguous else { return false }
        let roles: [BankAccountEvidence.Role] = [.local, .debit, .credit]
        return roles.allSatisfy { role in
            Dictionary(grouping: evidence.identifiers(for: role), by: \.kind).values.allSatisfy { $0.count <= 1 }
        }
    }

    func permitsLinking(_ draft: BankDraftItem, debit: UUID, credit: UUID, requiresVerifiedEvidence: Bool) -> Bool {
        guard let evidence = draft.accountEvidence else { return true }
        if evidence.ambiguous { return false }
        let sides: [(BankAccountEvidence.Role, UUID)] =
            [(.debit, debit), (.credit, credit)] + (draft.direction == .unknown ? [] :
                [(.local, draft.direction == .out ? debit : credit)])
        return sides.allSatisfy { role, expected in
            guard !evidence.identifiers(for: role).isEmpty else { return true }
            switch resolve(draft, role: role) {
            case .conflict: return false
            case .unknown: return !requiresVerifiedEvidence
            case .verified(let id, _): return id == expected
            }
        }
    }

    func observations(_ draft: BankDraftItem, debit: Account, credit: Account) -> [BankAccountObservation] {
        let evidence = draft.accountEvidence
        let pairs: [(Account, BankAccountEvidence.Role)] = [
            (debit, evidence?.debit.isEmpty == false ? .debit : .local),
            (credit, evidence?.credit.isEmpty == false ? .credit : .local)
        ]
        return pairs.compactMap { account, role in
            guard account.accountType != .contanti else { return nil }
            if role == .local && !((draft.direction == .out && account.id == debit.id) ||
                                   (draft.direction == .in && account.id == credit.id)) { return nil }
            return BankAccountObservation(accountId: account.id, role: role)
        }
    }

    private func combine(_ first: BankAccountDirectory.Resolution,
                         _ second: BankAccountDirectory.Resolution) -> BankAccountDirectory.Resolution {
        if first == .conflict || second == .conflict { return .conflict }
        if disagree(first, second) { return .conflict }
        return first == .unknown ? second : first
    }

    private func disagree(_ first: BankAccountDirectory.Resolution, _ second: BankAccountDirectory.Resolution) -> Bool {
        guard let firstID = first.accountID, let secondID = second.accountID else { return false }
        return firstID != secondID
    }
}
