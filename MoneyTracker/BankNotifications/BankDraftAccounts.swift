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
    private var links: [BankAccountLink]
    private var associationEdges: [BankAssociationEdge]
    private let activeAccountIDs: Set<UUID>
    private let activeSummaries: [BankAccountSummary]

    init(accounts: [Account], snapshot: BankInboxSnapshot, referenceIndex: BankTransferDraft.ReferenceIndex? = nil) {
        self.snapshot = snapshot
        self.referenceIndex = referenceIndex
        let digital = accounts.filter { $0.accountType != .contanti }
        let profileIDs = Set(digital.map(\.id))
        let rawLinks = snapshot.activeAccountLinks.filter { profileIDs.contains($0.accountId) }
        let rawEdges = snapshot.activeAssociationEdges
        let baseEdges: [BankAssociationEdge]
        if !rawEdges.isEmpty {
            baseEdges = rawEdges.filter { profileIDs.contains($0.accountId) }
        } else {
            baseEdges = rawLinks.map { link in
                BankAssociationEdge(
                    sourceId: BankAccountDirectory.sourceKey(link.sourceId),
                    kind: link.kind,
                    suffix: link.suffix,
                    accountId: link.accountId,
                    state: link.verified ? .verified : .observed,
                    enabled: link.enabled,
                    confirmations: link.verified ? 0 : 1,
                    contradictions: 0,
                    lastAtEpochSeconds: link.updatedAtEpochSeconds,
                    linkId: link.id,
                    label: link.label
                )
            }
        }
        // S-93a: quando `walletAccounts` è presente e il generico è archiviato, Wallet risolve SOLO
        // sui conti con interruttore Wallet acceso e sulle loro ultime 4 cifre attive (regole a-d).
        if !BankFeatureFlags.genericNotificationsEnabled, let walletMap = snapshot.walletAccounts, !walletMap.isEmpty {
            let walletSources = [BankAccountDirectory.appleWalletSourceId, BankAccountDirectory.googleWalletSourceId]
            let nonWalletEdges = baseEdges.filter { !BankAccountDirectory.isWalletSource($0.sourceId) }
            var walletEdges: [BankAssociationEdge] = []
            var walletLinks: [BankAccountLink] = []
            for (rawId, cfg) in walletMap {
                guard cfg.enabled, let accId = UUID(uuidString: rawId), profileIDs.contains(accId) else { continue }
                for digits in cfg.digits {
                    for src in walletSources {
                        walletEdges.append(BankAssociationEdge(
                            sourceId: src,
                            kind: .walletCard,
                            suffix: digits,
                            accountId: accId,
                            state: .verified,
                            enabled: true,
                            confirmations: 1,
                            contradictions: 0,
                            lastAtEpochSeconds: 0,
                            linkId: nil,
                            label: nil
                        ))
                        walletLinks.append(BankAccountLink(
                            id: BankTransferDraft.stableID("wallet|\(src)|\(digits)|\(accId.uuidString)"),
                            sourceId: src,
                            kind: .walletCard,
                            suffix: digits,
                            accountId: accId,
                            label: nil,
                            verified: true,
                            enabled: true,
                            updatedAtEpochSeconds: 0
                        ))
                    }
                }
            }
            associationEdges = nonWalletEdges + walletEdges
            links = rawLinks.filter { !BankAccountDirectory.isWalletSource($0.sourceId) } + walletLinks
        } else {
            associationEdges = baseEdges
            links = rawLinks
        }
        // Nomi di carta imparati alla conferma: valgono per Wallet con o senza le 4 cifre.
        let named = (snapshot.walletCardNames ?? [:]).compactMap { name, rawId in
            UUID(uuidString: rawId).flatMap { profileIDs.contains($0) ? (name: name, account: $0) : nil }
        }
        let nameLinks = named.map { card in
            BankAccountLink(
                id: BankTransferDraft.stableID("walletName|\(card.name)|\(card.account.uuidString)"),
                sourceId: BankAccountDirectory.appleWalletSourceId, kind: .alias, suffix: card.name,
                accountId: card.account, label: nil, verified: true, enabled: true, updatedAtEpochSeconds: 0
            )
        }
        let isLearnedName = { (source: String, kind: BankAccountIdentifierKind, suffix: String) in
            kind == .alias && source == BankAccountDirectory.appleWalletSourceId && named.contains { $0.name == suffix }
        }
        associationEdges.removeAll { isLearnedName($0.sourceId, $0.kind, $0.suffix) }
        links.removeAll { isLearnedName($0.sourceId, $0.kind, $0.suffix) }
        links += nameLinks
        associationEdges += nameLinks.map { link in
            BankAssociationEdge(
                sourceId: link.sourceId, kind: link.kind, suffix: link.suffix, accountId: link.accountId,
                state: .verified, enabled: true, confirmations: 1, contradictions: 0,
                lastAtEpochSeconds: 0, linkId: link.id, label: nil
            )
        }
        let activeDigital = digital.filter { !$0.isArchived }
        activeAccountIDs = Set(activeDigital.map(\.id))
        activeSummaries = activeDigital.map { BankAccountSummary(id: $0.id, name: $0.name) }
    }

    func resolve(_ draft: BankDraftItem, role: BankAccountEvidence.Role = .local) -> BankAccountDirectory.Resolution {
        BankAccountDirectory.resolve(
            draft, role: role, links: links, activeAccounts: activeAccountIDs,
            suspendedRules: snapshot.suspendedAccountRules ?? []
        )
    }

    /// §27.1: `scope(source)` = conti attivi (non Contanti) con `BankNotificationConnection.enabled` per la fonte
    /// più i conti aggiunti esplicitamente via «Collega questo conto a <fonte>» in memoria.
    func scopeAccountIDs(for sourceId: String) -> Set<UUID> {
        let src = BankAccountDirectory.sourceKey(sourceId)
        guard BankAccountDirectory.isConcreteSource(src) else { return [] }
        // S-93a: per Wallet (con configurazione 4 cifre attiva) nessuna preselezione «unico conto della fonte»; conta solo il match 4 cifre.
        if !BankFeatureFlags.genericNotificationsEnabled &&
            BankAccountDirectory.isWalletSource(src) &&
            snapshot.walletAccounts?.isEmpty == false {
            return []
        }
        var ids = Set<UUID>()
        for (rawId, connection) in snapshot.accountConnections ?? [:] {
            guard connection.enabled, connection.source == src,
                  let uuid = UUID(uuidString: rawId), activeAccountIDs.contains(uuid) else { continue }
            ids.insert(uuid)
        }
        for rawId in snapshot.sourceScopes?[src] ?? [] {
            if let uuid = UUID(uuidString: rawId), activeAccountIDs.contains(uuid) {
                ids.insert(uuid)
            }
        }
        return ids
    }

    func walletPairs() -> [BankWalletPairMatch] {
        BankWalletPairing.pairs(
            in: snapshot.activeDrafts,
            edges: associationEdges,
            activeAccountIDs: activeAccountIDs,
            suspendedSourceOnlyRules: snapshot.suspendedAccountRules ?? []
        )
    }

    func walletPair(for draft: BankDraftItem) -> BankWalletPairMatch? {
        walletPairs().first { $0.walletDraftId == draft.id || $0.bankDraftId == draft.id }
    }

    func resolveAssociation(
        _ draft: BankDraftItem,
        role: BankAccountEvidence.Role = .local,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BankAccountAssociation {
        let src = BankAccountDirectory.sourceKey(draft.sourceId)
        let pair = walletPair(for: draft)
        let walletConflict = pair?.conflictOnBoth == true
        return BankAccountAssociationResolver.resolve(
            draft: draft,
            role: role,
            edges: associationEdges,
            activeAccounts: activeSummaries,
            scopeAccountIds: scopeAccountIDs(for: draft.sourceId),
            sourceUsage: snapshot.sourceUsage?[src] ?? [],
            suspendedSourceOnlyRules: snapshot.suspendedAccountRules ?? [],
            walletConflict: walletConflict,
            nowEpochSeconds: nowEpochSeconds
        )
    }

    func isExcludedFromConfirmAll(
        _ draft: BankDraftItem,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Bool {
        if walletPair(for: draft) != nil { return true }
        return draft.parsedWithProvisionalFormat || !resolveAssociation(draft, nowEpochSeconds: nowEpochSeconds).eligibleForConfirmAll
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
        // §27.4: le bozze Wallet non partecipano mai all'abbinamento dei trasferimenti (§28).
        guard !BankWalletPairing.isWalletDraft(draft) else { return nil }
        let candidates = (referenceIndex?.candidates(for: draft) ?? snapshot.drafts)
            .filter { !BankWalletPairing.isWalletDraft($0) }
        return BankTransferDraft.counterpart(for: draft, in: candidates) {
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
