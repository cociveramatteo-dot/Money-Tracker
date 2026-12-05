import Foundation
import SwiftData

/// Resolves current rules against the accounts in the open ledger. Saved draft suggestions are historical.
@MainActor
struct BankDraftAccounts {
    let accounts: [Account]
    let snapshot: BankInboxSnapshot

    private var digitalAccounts: [Account] { accounts.filter { $0.accountType != .contanti } }

    func resolve(_ draft: BankDraftItem, role: BankAccountEvidence.Role = .local) -> BankAccountDirectory.Resolution {
        let candidates = digitalAccounts
        let profile = Set(candidates.map(\.id))
        return BankAccountDirectory.resolve(
            draft, role: role,
            links: (snapshot.accountLinks ?? []).filter { profile.contains($0.accountId) },
            activeAccounts: Set(candidates.filter { !$0.isArchived }.map(\.id)),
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
        let explicit = resolve(draft, role: role)
        return explicit == .unknown ? resolve(draft) : explicit
    }

    func counterpart(for draft: BankDraftItem) -> BankDraftItem? {
        BankTransferDraft.counterpart(for: draft, in: snapshot.drafts) { localEndpoint($0).accountID?.uuidString }
    }

    func transferEndpoints(_ draft: BankDraftItem) -> (debit: BankAccountDirectory.Resolution, credit: BankAccountDirectory.Resolution) {
        let local = localEndpoint(draft)
        let remote = counterpart(for: draft).map(localEndpoint) ?? .unknown
        var debit = resolve(draft, role: .debit)
        var credit = resolve(draft, role: .credit)
        switch draft.direction {
        case .out:
            debit = combine(debit, local)
            credit = combine(credit, remote)
        case .in:
            debit = combine(debit, remote)
            credit = combine(credit, local)
        case .unknown:
            break
        }
        if let source = debit.accountID, source == credit.accountID {
            return (.conflict, .conflict)
        }
        return (debit, credit)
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
        if let a = first.accountID, let b = second.accountID, a != b { return .conflict }
        return first == .unknown ? second : first
    }
}
