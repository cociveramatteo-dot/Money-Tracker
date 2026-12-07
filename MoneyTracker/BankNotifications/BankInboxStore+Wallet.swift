import Foundation
import CoreFoundation
import Darwin

extension BankInboxStore {
    // MARK: - Strato 3 & Wallet Actions (§27, S-83w1)

    /// Risposta «Sì» a una domanda in linea (A05 «La carta ••X è di Y?», W04 «Nel Wallet ••9876 è ••1234 di X?»).
    @discardableResult
    func verifyIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "inline|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.verifyAccountAndRevokeSuspended(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "inline_question"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Registra un collegamento `assumed` (usato da Wallet / test W01, W10, W11).
    @discardableResult
    func recordAssumedIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "assumed|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.recordAssumedAccount(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "wallet"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Aggiunge un conto a `scope(source)` (§27.2.5, A07, A11).
    @discardableResult
    func recordSourceScope(
        sourceId: String,
        accountId: UUID,
        eventId: String = "scope|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordSourceScope(
            sourceKey: sourceId,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "scope"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Interruttore «Pagamenti col telefono (Wallet)» in Conti (§27.4, W01).
    @discardableResult
    func setWalletEnabled(
        accountId: UUID,
        enabled: Bool,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        customLast4: String? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let verifiedCardSuffixes = (snapshot.associationEdges ?? [])
            .filter { $0.accountId == accountId && $0.kind == .card && $0.state == .verified && $0.enabled }
            .map(\.suffix)
        let ok = await memoryService.setWalletEnabled(
            accountId: accountId.uuidString,
            enabled: enabled,
            walletSourceKey: walletSourceId,
            cardSuffixes: verifiedCardSuffixes,
            customLast4: customLast4,
            eventId: "wallet-toggle|\(accountId.uuidString)|\(nowEpochSeconds)",
            at: nowEpochSeconds
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Verifica col primo pagamento vero (§27.4, W03): se una coppia Wallet+banca ha un `walletCard` `assumed`
    /// verso lo stesso conto verificato della banca, lo promuove automaticamente a `verified` senza domande.
    @discardableResult
    func reconcileWalletPairs(
        activeAccountIDs: Set<UUID>,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> [BankWalletPairMatch] {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let edges = snapshot.activeAssociationEdges
        let pairs = BankWalletPairing.pairs(
            in: snapshot.activeDrafts,
            edges: edges,
            activeAccountIDs: activeAccountIDs,
            suspendedSourceOnlyRules: snapshot.suspendedAccountRules ?? []
        )
        guard !memoryReadOnly else { return pairs }
        var promoted = false
        for pair in pairs {
            if let suffix = pair.autoVerifyWalletSuffix, let bankAccId = pair.bankAccountId,
               let walletDraft = snapshot.activeDrafts.first(where: { $0.id == pair.walletDraftId }) {
                let ok = await memoryService.promoteAssumedWalletCard(
                    walletSourceKey: walletDraft.sourceId,
                    suffix: suffix,
                    accountId: bankAccId.uuidString,
                    eventId: "wallet-auto-verify|\(pair.walletDraftId)|\(pair.bankDraftId)",
                    at: nowEpochSeconds
                )
                if ok { promoted = true }
            }
        }
        if promoted {
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
        return pairs
    }

    /// «Tieni uno solo» su coppia Wallet + banca (§27.4, W03, W04, W08):
    /// resta la bozza della banca (che eredita l'esercente del Wallet se il suo è vuoto),
    /// la bozza Wallet diventa `dismissed` con `duplicateOfId = bankDraftId`.
    @discardableResult
    func keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: (walletSourceId: String, walletSuffix: String, accountId: UUID)? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> BankDraftItem? {
        if let link = verifyDeviceCard, !memoryReadOnly {
            _ = await memoryService.verifyAccountAndRevokeSuspended(
                sourceKey: link.walletSourceId,
                kind: .walletCard,
                suffix: link.walletSuffix,
                accountId: link.accountId.uuidString,
                eventId: "wallet-device-link|\(walletDraftId)|\(bankDraftId)",
                at: nowEpochSeconds,
                origin: "wallet_pair_question"
            )
        }
        let keptBank: BankDraftItem? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }),
                  let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) else { return nil }
            let wallet = snapshot.drafts[wIdx]
            let bankHasNoMerchant = snapshot.drafts[bIdx].cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
            if bankHasNoMerchant, let wCleaned = wallet.cleanedMerchant, !wCleaned.isEmpty {
                snapshot.drafts[bIdx].rawMerchant = wallet.rawMerchant
                snapshot.drafts[bIdx].cleanedMerchant = wCleaned
                snapshot.drafts[bIdx].merchantKey = wallet.merchantKey
                snapshot.drafts[bIdx].displayName = wallet.displayName.isEmpty ? wCleaned : wallet.displayName
                snapshot.drafts[bIdx].merchantInheritedFromWallet = true
            }
            snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            snapshot.drafts[wIdx].status = .dismissed
            snapshot.drafts[wIdx].maskedText = nil
            snapshot.drafts[wIdx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[wIdx].duplicateOfId = bankDraftId
            snapshot.drafts[wIdx].possibleDuplicateOfId = bankDraftId
            persist()
            return snapshot.drafts[bIdx]
        }()
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return keptBank
    }

    /// «Sono due pagamenti» su coppia Wallet + banca (§27.4): separa le due bozze.
    func separateWalletPair(walletDraftId: String, bankDraftId: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }) {
            snapshot.drafts[wIdx].walletPairDismissed = true
            if snapshot.drafts[wIdx].possibleDuplicateOfId == bankDraftId {
                snapshot.drafts[wIdx].possibleDuplicateOfId = nil
            }
        }
        if let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) {
            snapshot.drafts[bIdx].walletPairDismissed = true
            if snapshot.drafts[bIdx].possibleDuplicateOfId == walletDraftId {
                snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            }
        }
        persist()
    }

    func accountLinkState(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID
    ) async -> MemoryEdgeState? {
        guard let normalized = kind.normalizedSuffix(suffix) else { return nil }
        return await memoryService.accountLinkState(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString
        )
    }

}
