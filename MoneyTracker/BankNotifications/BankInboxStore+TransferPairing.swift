import Foundation
import CoreFoundation
import Darwin

extension BankInboxStore {
    // MARK: - Strato 4 · Transfer Pairing Actions (§28, S-83g1)

    func dissolveActivePairsContaining(draftId: String, in target: inout BankInboxSnapshot) {
        guard var pairs = target.transferPairs else { return }
        var clearedDraftIds = Set<String>()
        pairs.removeAll { pair in
            guard (pair.state == .proposed || pair.state == .fused),
                  pair.debitDraftId == draftId || pair.creditDraftId == draftId else { return false }
            clearedDraftIds.insert(pair.debitDraftId)
            clearedDraftIds.insert(pair.creditDraftId)
            return true
        }
        for i in target.drafts.indices where clearedDraftIds.contains(target.drafts[i].id) {
            target.drafts[i].pairId = nil
        }
        target.transferPairs = pairs.isEmpty ? nil : pairs
    }

    func dissolveActivePairsContainingLocked(draftId: String) {
        dissolveActivePairsContaining(draftId: draftId, in: &snapshot)
    }

    /// §28.5: calcola l'abbinamento trasferimenti ad app aperta (mai nel processo di ricezione). Idempotente.
    @discardableResult
    func reconcileTransferPairs(
        activeAccounts: [BankAccountSummary],
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        extraPersonAliases: Set<String> = [],
        pruneExpired: Bool = false
    ) async -> BankTransferPairingResult {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let activeAccountIds = Set(activeAccounts.map(\.id))
        let result: BankTransferPairingResult = {
            guard let fileLock = acquireFileLock() else {
                return BankTransferPairingResult(pairs: snapshot.transferPairs ?? [], ambiguousChoices: [])
            }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if pruneExpired {
                prune(nowEpochSeconds: nowEpochSeconds)
            }
            let edges = snapshot.activeAssociationEdges.filter { activeAccountIds.contains($0.accountId) }
            let suspended = snapshot.suspendedAccountRules ?? []
            let walletPairs = BankWalletPairing.pairs(
                in: snapshot.activeDrafts,
                edges: edges,
                activeAccountIDs: activeAccountIds,
                suspendedSourceOnlyRules: suspended
            )
            let walletPairedIds = Set(walletPairs.flatMap { [$0.walletDraftId, $0.bankDraftId] })

            var resolvedAccounts: [String: BankTransferSideAccount] = [:]
            for draft in snapshot.activeDrafts {
                let src = BankAccountDirectory.sourceKey(draft.sourceId)
                var scopeIds = Set<UUID>()
                if BankAccountDirectory.isConcreteSource(src) {
                    for (rawId, conn) in snapshot.accountConnections ?? [:] where conn.enabled && conn.source == src {
                        if let u = UUID(uuidString: rawId), activeAccountIds.contains(u) { scopeIds.insert(u) }
                    }
                    for rawId in snapshot.sourceScopes?[src] ?? [] {
                        if let u = UUID(uuidString: rawId), activeAccountIds.contains(u) { scopeIds.insert(u) }
                    }
                }
                let assoc = BankAccountAssociationResolver.resolve(
                    draft: draft,
                    role: .local,
                    edges: edges,
                    activeAccounts: activeAccounts,
                    scopeAccountIds: scopeIds,
                    sourceUsage: snapshot.sourceUsage?[src] ?? [],
                    suspendedSourceOnlyRules: suspended,
                    walletConflict: walletPairs.contains { ($0.walletDraftId == draft.id || $0.bankDraftId == draft.id) && $0.conflictOnBoth },
                    nowEpochSeconds: nowEpochSeconds
                )
                let resolvedId: String? = (assoc.state == .verified || assoc.state == .probable) ? assoc.accountId?.uuidString : nil
                resolvedAccounts[draft.id] = BankTransferSideAccount(
                    accountId: resolvedId,
                    isVerified: assoc.state == .verified,
                    scopeAccountIds: Set(scopeIds.map(\.uuidString))
                )
            }

            let allPersonAliases = (snapshot.memoryPersonAliases ?? []).union(extraPersonAliases)
            let evaluated = BankTransferPairing.evaluate(
                activeDrafts: snapshot.activeDrafts,
                existingPairs: snapshot.transferPairs ?? [],
                resolvedAccounts: resolvedAccounts,
                verifiedLinks: edges,
                selfNames: snapshot.memorySelfNames ?? [],
                personAliases: allPersonAliases,
                normalHistoryCounterparties: snapshot.memoryNormalHistoryCounterparties ?? [],
                learnedTransferPairs: snapshot.memoryTransferPairs ?? [],
                walletPairedDraftIds: walletPairedIds,
                nowEpochSeconds: nowEpochSeconds
            )

            var activePairByDraft: [String: String] = [:]
            for pair in evaluated.activePairs {
                activePairByDraft[pair.debitDraftId] = pair.id
                activePairByDraft[pair.creditDraftId] = pair.id
            }
            var changed = (snapshot.transferPairs ?? []) != evaluated.pairs
            snapshot.transferPairs = evaluated.pairs.isEmpty ? nil : evaluated.pairs
            for idx in snapshot.drafts.indices {
                let d = snapshot.drafts[idx]
                let expected: String? = (d.status == .pending || d.status == .incomplete) ? activePairByDraft[d.id] : nil
                if snapshot.drafts[idx].pairId != expected {
                    snapshot.drafts[idx].pairId = expected
                    changed = true
                }
            }
            if changed || pruneExpired {
                persist()
            }
            return evaluated
        }()
        return result
    }

    /// T02: l'utente tocca «Sì, è un trasferimento» su una coppia T2 -> promossa a T1 fusa (`userPromoted`).
    @discardableResult
    func promoteTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) -> BankTransferPair? {
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard var pairs = snapshot.transferPairs,
              let idx = pairs.firstIndex(where: { $0.id == pairId && $0.state == .proposed }) else { return nil }
        pairs[idx].tier = .fused
        pairs[idx].state = .fused
        pairs[idx].reason = .userPromoted
        let promoted = pairs[idx]
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == promoted.debitDraftId || snapshot.drafts[i].id == promoted.creditDraftId {
            snapshot.drafts[i].pairId = promoted.id
        }
        persist()
        return promoted
    }

    /// T05: l'utente sceglie una coppia dalla lista «Quale di questi?» -> crea una coppia T1 fusa (`userPromoted`).
    @discardableResult
    func promoteDraftsAsTransferPair(
        debitDraftId: String,
        creditDraftId: String,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BankTransferPair? {
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard let debit = snapshot.activeDrafts.first(where: { $0.id == debitDraftId }),
              let credit = snapshot.activeDrafts.first(where: { $0.id == creditDraftId }) else { return nil }
        let pid = BankTransferPairing.pairID(first: debit.id, second: credit.id)
        var pairs = snapshot.transferPairs ?? []
        pairs.removeAll { $0.id == pid && $0.state != .confirmed }
        let fee: Int64? = {
            guard let c1 = debit.amountCents, let c2 = credit.amountCents, c1 > c2 else { return nil }
            return c1 - c2
        }()
        let pair = BankTransferPair(
            id: pid,
            debitDraftId: debit.id,
            creditDraftId: credit.id,
            tier: .fused,
            reason: .userPromoted,
            state: .fused,
            createdAtEpochSeconds: nowEpochSeconds,
            feeCents: fee
        )
        pairs.append(pair)
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == debit.id || snapshot.drafts[i].id == credit.id {
            snapshot.drafts[i].pairId = pid
        }
        persist()
        return pair
    }

    /// T03 / T18 / T24: «No, sono due movimenti» oppure «Separa» -> coppia `rejected`, bozze tornano normali, mai più proposta.
    func rejectTransferPair(pairId: String, nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        guard var pairs = snapshot.transferPairs,
              let idx = pairs.firstIndex(where: { $0.id == pairId }) else { return }
        let debitId = pairs[idx].debitDraftId
        let creditId = pairs[idx].creditDraftId
        let debitDraft = snapshot.drafts.first(where: { $0.id == debitId })
        let creditDraft = snapshot.drafts.first(where: { $0.id == creditId })
        let cpKey: String? = {
            if let d = debitDraft, let c = creditDraft {
                return BankTransferPairing.primaryCounterpartyKey(debit: d, credit: c)
            }
            return nil
        }()
        pairs[idx].state = .rejected
        pairs[idx].rejectedAtEpochSeconds = nowEpochSeconds
        pairs[idx].rejectedCounterpartyKey = cpKey
        snapshot.transferPairs = pairs
        for i in snapshot.drafts.indices where snapshot.drafts[i].id == debitId || snapshot.drafts[i].id == creditId {
            snapshot.drafts[i].pairId = nil
            var rejected = snapshot.drafts[i].rejectedPairIds ?? []
            if !rejected.contains(pairId) { rejected.append(pairId) }
            snapshot.drafts[i].rejectedPairIds = rejected
        }
        persist()
    }

    func applyTransferPairConfirmation(
        to target: inout BankInboxSnapshot,
        pairId: String,
        debitDraftId: String,
        creditDraftId: String,
        debitTransactionId: String,
        creditTransactionId: String,
        nowEpochSeconds: Int64
    ) -> Bool {
        guard debitDraftId != creditDraftId else { return false }
        if var pairs = target.transferPairs, let idx = pairs.firstIndex(where: { $0.id == pairId }) {
            guard pairs[idx].state != .rejected else { return false }
            pairs[idx].state = .confirmed
            target.transferPairs = pairs
        }
        var foundDebit = false
        var foundCredit = false
        for i in target.drafts.indices {
            if target.drafts[i].id == debitDraftId {
                foundDebit = true
                target.drafts[i].status = .confirmed
                target.drafts[i].resolvedAtEpochSeconds = nowEpochSeconds
                target.drafts[i].linkedTransactionId = debitTransactionId
                target.drafts[i].maskedText = nil
                target.drafts[i].pairId = pairId
                target.drafts[i].learnedAt = nowEpochSeconds
            } else if target.drafts[i].id == creditDraftId {
                foundCredit = true
                target.drafts[i].status = .confirmed
                target.drafts[i].resolvedAtEpochSeconds = nowEpochSeconds
                target.drafts[i].linkedTransactionId = creditTransactionId
                target.drafts[i].maskedText = nil
                target.drafts[i].pairId = pairId
                target.drafts[i].learnedAt = nowEpochSeconds
            }
        }
        return foundDebit && foundCredit
    }

    /// Marca una coppia trasferimento e le due bozze come confermate, e apprende S9 `transfer_pair` in memoria (§28.5).
    @discardableResult
    func markTransferPairConfirmed(
        pairId: String,
        debitDraftId: String,
        creditDraftId: String,
        debitTransactionId: String,
        creditTransactionId: String,
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        let updated: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            let previousSnapshot = snapshot
            guard applyTransferPairConfirmation(
                to: &snapshot,
                pairId: pairId,
                debitDraftId: debitDraftId,
                creditDraftId: creditDraftId,
                debitTransactionId: debitTransactionId,
                creditTransactionId: creditTransactionId,
                nowEpochSeconds: nowEpochSeconds
            ), persist() else {
                snapshot = previousSnapshot
                return false
            }
            return true
        }()
        guard updated else { return false }
        if !memoryReadOnly {
            let eventId = "transfer-pair|\(pairId)|confirm"
            _ = await memoryService.confirmTransferPair(
                debitAccountId: debitAccountId,
                creditAccountId: creditAccountId,
                counterpartyKey: counterpartyKey,
                eventId: eventId,
                at: nowEpochSeconds,
                origin: "transfer_pair"
            )
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
        return true
    }

    /// T10 Annulla: riporta una bozza confermata a `pending` e invalida l'evidenza in memoria (§29.4.6).
    func revertDraftToPending(draftId: String, undoEventId: String? = nil) async {
        let reverted: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }) else { return false }
            snapshot.drafts[idx].status = .pending
            snapshot.drafts[idx].linkedTransactionId = nil
            snapshot.drafts[idx].resolvedAtEpochSeconds = nil
            snapshot.drafts[idx].learnedAt = nil
            snapshot.drafts[idx].pendingLearning = nil
            return persist()
        }()
        if reverted, !memoryReadOnly {
            if let undoEventId, !undoEventId.isEmpty {
                _ = await memoryService.undo(eventId: undoEventId)
            }
            _ = await memoryService.undo(eventId: "\(draftId)|confirm")
            await syncAccountLinksFromMemory()
        }
    }

    @discardableResult
    func recordSelfName(_ name: String, eventId: String = "self|\(UUID().uuidString)", at: Int64 = Int64(Date().timeIntervalSince1970)) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordSelfName(name, eventId: eventId, at: at)
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

    @discardableResult
    func recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String?,
        eventId: String = "person|\(UUID().uuidString)",
        at: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordPersonAlias(
            counterpartyKey: counterpartyKey,
            personId: personId,
            personLabel: personLabel,
            eventId: eventId,
            at: at
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

    @discardableResult
    func recordLearnedTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String = "transfer-learn|\(UUID().uuidString)",
        at: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.correctTransferPair(
            debitAccountId: debitAccountId,
            creditAccountId: creditAccountId,
            counterpartyKey: counterpartyKey,
            eventId: eventId,
            at: at,
            origin: "transfer"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: at)
        return ok
    }

}
