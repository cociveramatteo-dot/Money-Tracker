import Foundation
import CoreFoundation
import Darwin

nonisolated enum BankInboxCommitFailure: Equatable, Sendable {
    case preconditionFailed
    case ioFailed
}

nonisolated enum BankInboxPrepareResult: Sendable {
    case staged(StagedBankInboxCommit)
    case failed(BankInboxCommitFailure)
}

nonisolated enum BankInboxCommitResult: Equatable, Sendable {
    case committed
    case failed(BankInboxCommitFailure)
}

nonisolated enum BankInboxPendingValidation: Equatable, Sendable {
    /// Tutti i movimenti collegati esistono ancora: si può completare la conferma in cassetta.
    case valid
    /// Almeno un movimento collegato non esiste più (es. cancellato dall'utente): scarta la voce e lascia la bozza pending.
    case stale
    /// Verifica non disponibile ora (es. errore di lettura o contesto assente): conserva in coda per ritentare.
    case unavailable
}

nonisolated struct StagedBankInboxCommit: Sendable {
    nonisolated enum Kind: Sendable {
        case ownTransfer(
            draftId: String,
            counterpartDraftId: String?,
            linkedTransactionId: String,
            counterpartTransactionId: String? = nil,
            accountObservations: [BankAccountObservation],
            nowEpochSeconds: Int64
        )
        case transferPair(
            pairId: String,
            debitDraftId: String,
            creditDraftId: String,
            debitTransactionId: String,
            creditTransactionId: String,
            debitAccountId: String,
            creditAccountId: String,
            counterpartyKey: String?,
            nowEpochSeconds: Int64
        )
        case singleDraft(
            draftId: String,
            linkedTransactionId: String?,
            companionTransactionId: String? = nil,
            nowEpochSeconds: Int64
        )

        var deduplicationKey: String {
            switch self {
            case let .ownTransfer(draftId, counterpartDraftId, linkedTransactionId, _, _, _):
                return "own|\(draftId)|\(counterpartDraftId ?? "")|\(linkedTransactionId)"
            case let .transferPair(pairId, debitDraftId, creditDraftId, debitTransactionId, creditTransactionId, _, _, _, _):
                return "pair|\(pairId)|\(debitDraftId)|\(creditDraftId)|\(debitTransactionId)|\(creditTransactionId)"
            case let .singleDraft(draftId, linkedTransactionId, _, _):
                return "single|\(draftId)|\(linkedTransactionId ?? "")"
            }
        }

        /// ID dei movimenti SwiftData che devono esistere ancora prima di applicare la conferma pendente.
        var requiredTransactionIdStrings: [String] {
            switch self {
            case let .ownTransfer(_, _, linkedTransactionId, counterpartTransactionId, _, _):
                return [linkedTransactionId, counterpartTransactionId].compactMap { $0 }.filter { !$0.isEmpty }
            case let .transferPair(_, _, _, debitTransactionId, creditTransactionId, _, _, _, _):
                return [debitTransactionId, creditTransactionId].filter { !$0.isEmpty }
            case let .singleDraft(_, linkedTransactionId, companionTransactionId, _):
                return [linkedTransactionId, companionTransactionId].compactMap { $0 }.filter { !$0.isEmpty }
            }
        }
    }

    let stagingURL: URL
    let baseDiskData: Data?
    let stagedSnapshot: BankInboxSnapshot
    let confirmedDrafts: [BankDraftItem]
    let kind: Kind
}

extension BankInboxStore {
    @discardableResult
    func markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountSource: (sourceId: String, last4: String?)? = nil,
        accountId: String? = nil,
        learnMerchant: (rawCleaned: String, customName: String, categoryName: String?)? = nil,
        learnedCategoryID: String? = nil,
        accountObservations: [BankAccountObservation] = [],
        rememberIdentifier: Bool = false,
        linkAccountToSource: Bool = false,
        contradictedVerifiedAccount: Bool = false,
        reinforcedProbableAccount: Bool = false,
        contradictedProbableAccount: Bool = false,
        expectedProbableAccountId: String? = nil,
        formatConfirmation: BankFormatConfirmation? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let confirmedDraft: BankDraftItem? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            let previousSnapshot = snapshot
            guard let idx = snapshot.drafts.firstIndex(where: { $0.id == draftId }),
                  snapshot.drafts[idx].status == .pending || snapshot.drafts[idx].status == .incomplete,
                  snapshot.drafts[idx].awaitsSettlement != true else { return nil }
            snapshot.drafts[idx].status = .confirmed
            snapshot.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[idx].linkedTransactionId = linkedTransactionId
            snapshot.drafts[idx].learnedAt = nil
            dissolveActivePairsContainingLocked(draftId: draftId)

            var learning = BankDraftLearningPayload(
                accountId: accountId,
                accountObservations: accountObservations.map(BankAccountObservationRecord.init),
                contradictedAccount: contradictedVerifiedAccount,
                rememberIdentifier: rememberIdentifier,
                linkAccountToSource: linkAccountToSource,
                reinforcedProbableAccount: reinforcedProbableAccount,
                contradictedProbableAccount: contradictedProbableAccount,
                expectedProbableAccountId: expectedProbableAccountId
            )
            if let src = rememberAccountSource, let accountId {
                snapshot.cardLinks.removeAll {
                    $0.sourceId.caseInsensitiveCompare(src.sourceId) == .orderedSame && $0.last4 == src.last4
                }
                snapshot.cardLinks.append(BankCardLink(sourceId: src.sourceId, last4: src.last4, accountId: accountId))
            }
            // Il nome della carta è sempre lo stesso: il conto scelto ora vale per le prossime notifiche.
            // e l'interruttore Wallet di quel conto si accende da solo.
            if let account = accountId.flatMap(UUID.init(uuidString:)),
               BankWalletPairing.isWalletDraft(snapshot.drafts[idx]),
               let name = snapshot.drafts[idx].accountEvidence?.local.first(where: { $0.kind == .alias })?.suffix {
                snapshot.setWalletNames(snapshot.walletNames(for: account).filter { $0 != name } + [name], for: account)
            }
            // S-93a regola 2(b): bozza Wallet associata a un conto -> accende Wallet sul conto e salva le 4 cifre
            if rememberIdentifier,
               let accountId, let accUUID = UUID(uuidString: accountId),
               BankWalletPairing.isWalletDraft(snapshot.drafts[idx]) {
                let rawLast4 = snapshot.drafts[idx].accountEvidence?.local.first(where: { $0.kind == .walletCard })?.suffix
                    ?? snapshot.drafts[idx].last4
                if let digits = rawLast4.flatMap(BankInboxStore.normalizeWalletLast4) {
                    var map = snapshot.walletAccounts ?? [:]
                    for (otherKey, var otherCfg) in map where otherKey.caseInsensitiveCompare(accUUID.uuidString) != .orderedSame {
                        if otherCfg.digits.contains(digits) {
                            otherCfg.digits.removeAll { $0 == digits }
                            map[otherKey] = otherCfg
                        }
                    }
                    let targetKey = map.keys.first { $0.caseInsensitiveCompare(accUUID.uuidString) == .orderedSame } ?? accUUID.uuidString
                    let current = map[targetKey] ?? WalletAccountConfig(enabled: false, digits: [])
                    var nextDigits = current.enabled ? current.digits : []
                    if !nextDigits.contains(digits) {
                        nextDigits.append(digits)
                        nextDigits.sort()
                    }
                    map[targetKey] = WalletAccountConfig(enabled: true, digits: nextDigits)
                    snapshot.walletAccounts = map
                }
            }
            if let learn = learnMerchant,
               let key = BankMerchantNameCleaner.memoryKey(cleanedMerchant: learn.rawCleaned),
               !learn.customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let trimmedCustom = learn.customName.trimmingCharacters(in: .whitespacesAndNewlines)
                let rule = MerchantMemoryRule(
                    merchantKey: key,
                    rawExample: learn.rawCleaned,
                    customName: trimmedCustom,
                    categoryName: learn.categoryName,
                    updatedAtEpochSeconds: nowEpochSeconds
                )
                snapshot.merchantMemory.removeAll { $0.merchantKey == key }
                snapshot.merchantMemory.insert(rule, at: 0)
                if snapshot.merchantMemory.count > Self.maxMerchantMemory {
                    snapshot.merchantMemory = Array(snapshot.merchantMemory.prefix(Self.maxMerchantMemory))
                }
                learning.counterpartyKey = key
                learning.customName = trimmedCustom
                learning.changedName = trimmedCustom.caseInsensitiveCompare(learn.rawCleaned) != .orderedSame
                if let cat = learn.categoryName?.trimmingCharacters(in: .whitespacesAndNewlines), !cat.isEmpty {
                    learning.categoryId = learnedCategoryID ?? cat
                    learning.categoryLabel = cat
                    learning.changedCategory = true
                }
            }
            if let formatConfirmation, let linkedTransactionId, !linkedTransactionId.isEmpty {
                learning.formatFeedback = snapshot.drafts[idx].formatFeedback(for: formatConfirmation, at: nowEpochSeconds)
            }
            snapshot.drafts[idx].maskedText = nil
            snapshot.drafts[idx].pendingLearning = learning
            guard persist() else {
                snapshot = previousSnapshot
                return nil
            }
            return snapshot.drafts[idx]
        }()

        guard let confirmedDraft else { return false }
        if !memoryReadOnly {
            await applyLearningAndStamp(draft: confirmedDraft, nowEpochSeconds: nowEpochSeconds)
        }
        return true
    }

    func applyOwnTransferConfirmation(
        to target: inout BankInboxSnapshot,
        draftId: String,
        counterpartDraftId: String?,
        linkedTransactionId: String,
        accountObservations: [BankAccountObservation],
        nowEpochSeconds: Int64
    ) -> [BankDraftItem]? {
        guard let primaryIdx = target.drafts.firstIndex(where: { $0.id == draftId }),
              target.drafts[primaryIdx].status == .pending || target.drafts[primaryIdx].status == .incomplete,
              target.drafts[primaryIdx].awaitsSettlement != true else { return nil }

        var updated: [BankDraftItem] = []

        if let counterpartDraftId, counterpartDraftId != draftId {
            guard let cpIdx = target.drafts.firstIndex(where: { $0.id == counterpartDraftId }),
                  target.drafts[cpIdx].status == .pending || target.drafts[cpIdx].status == .incomplete,
                  target.drafts[cpIdx].awaitsSettlement != true else { return nil }
            target.drafts[cpIdx].status = .confirmed
            target.drafts[cpIdx].resolvedAtEpochSeconds = nowEpochSeconds
            target.drafts[cpIdx].linkedTransactionId = linkedTransactionId
            target.drafts[cpIdx].learnedAt = nil
            target.drafts[cpIdx].maskedText = nil
            target.drafts[cpIdx].pendingLearning = BankDraftLearningPayload()
            dissolveActivePairsContaining(draftId: counterpartDraftId, in: &target)
            updated.append(target.drafts[cpIdx])
        }

        target.drafts[primaryIdx].status = .confirmed
        target.drafts[primaryIdx].resolvedAtEpochSeconds = nowEpochSeconds
        target.drafts[primaryIdx].linkedTransactionId = linkedTransactionId
        target.drafts[primaryIdx].learnedAt = nil
        target.drafts[primaryIdx].maskedText = nil
        target.drafts[primaryIdx].pendingLearning = BankDraftLearningPayload(
            accountObservations: accountObservations.map(BankAccountObservationRecord.init)
        )
        dissolveActivePairsContaining(draftId: draftId, in: &target)
        updated.append(target.drafts[primaryIdx])
        return updated
    }

    func applySingleDraftConfirmation(
        to target: inout BankInboxSnapshot,
        draftId: String,
        linkedTransactionId: String?,
        nowEpochSeconds: Int64
    ) -> BankDraftItem? {
        guard let idx = target.drafts.firstIndex(where: { $0.id == draftId }),
              target.drafts[idx].status == .pending || target.drafts[idx].status == .incomplete,
              target.drafts[idx].awaitsSettlement != true else { return nil }
        target.drafts[idx].status = .confirmed
        target.drafts[idx].resolvedAtEpochSeconds = nowEpochSeconds
        target.drafts[idx].linkedTransactionId = linkedTransactionId
        target.drafts[idx].learnedAt = nil
        dissolveActivePairsContaining(draftId: draftId, in: &target)
        target.drafts[idx].maskedText = nil
        target.drafts[idx].pendingLearning = BankDraftLearningPayload()
        return target.drafts[idx]
    }

    private func applyKind(_ kind: StagedBankInboxCommit.Kind, to target: inout BankInboxSnapshot) -> [BankDraftItem]? {
        switch kind {
        case let .ownTransfer(draftId, counterpartDraftId, linkedTransactionId, _, accountObservations, nowEpochSeconds):
            return applyOwnTransferConfirmation(
                to: &target,
                draftId: draftId,
                counterpartDraftId: counterpartDraftId,
                linkedTransactionId: linkedTransactionId,
                accountObservations: accountObservations,
                nowEpochSeconds: nowEpochSeconds
            )
        case let .transferPair(pairId, debitDraftId, creditDraftId, debitTransactionId, creditTransactionId, _, _, _, nowEpochSeconds):
            guard applyTransferPairConfirmation(
                to: &target,
                pairId: pairId,
                debitDraftId: debitDraftId,
                creditDraftId: creditDraftId,
                debitTransactionId: debitTransactionId,
                creditTransactionId: creditTransactionId,
                nowEpochSeconds: nowEpochSeconds
            ) else { return nil }
            return []
        case let .singleDraft(draftId, linkedTransactionId, _, nowEpochSeconds):
            guard let draft = applySingleDraftConfirmation(
                to: &target,
                draftId: draftId,
                linkedTransactionId: linkedTransactionId,
                nowEpochSeconds: nowEpochSeconds
            ) else { return nil }
            return [draft]
        }
    }

    private func isAlreadyApplied(_ kind: StagedBankInboxCommit.Kind, in current: BankInboxSnapshot) -> Bool {
        switch kind {
        case let .ownTransfer(draftId, counterpartDraftId, linkedTransactionId, _, _, _):
            guard let primary = current.drafts.first(where: { $0.id == draftId }),
                  primary.status == .confirmed,
                  primary.linkedTransactionId == linkedTransactionId else { return false }
            if let counterpartDraftId, counterpartDraftId != draftId {
                guard let cp = current.drafts.first(where: { $0.id == counterpartDraftId }),
                      cp.status == .confirmed,
                      cp.linkedTransactionId == linkedTransactionId else { return false }
            }
            return true
        case let .transferPair(pairId, debitDraftId, creditDraftId, debitTransactionId, creditTransactionId, _, _, _, _):
            if let pair = current.transferPairs?.first(where: { $0.id == pairId }), pair.state != .confirmed {
                return false
            }
            guard let debit = current.drafts.first(where: { $0.id == debitDraftId }),
                  let credit = current.drafts.first(where: { $0.id == creditDraftId }) else { return false }
            return debit.status == .confirmed && debit.linkedTransactionId == debitTransactionId &&
                credit.status == .confirmed && credit.linkedTransactionId == creditTransactionId
        case let .singleDraft(draftId, linkedTransactionId, _, _):
            guard let draft = current.drafts.first(where: { $0.id == draftId }) else { return false }
            return draft.status == .confirmed && draft.linkedTransactionId == linkedTransactionId
        }
    }

    private func runPostCommitLearning(for kind: StagedBankInboxCommit.Kind, drafts: [BankDraftItem]) async {
        guard !memoryReadOnly else { return }
        switch kind {
        case let .ownTransfer(_, _, _, _, _, nowEpochSeconds):
            for draft in drafts {
                await applyLearningAndStamp(draft: draft, nowEpochSeconds: nowEpochSeconds)
            }
        case let .singleDraft(_, _, _, nowEpochSeconds):
            for draft in drafts {
                await applyLearningAndStamp(draft: draft, nowEpochSeconds: nowEpochSeconds)
            }
        case let .transferPair(pairId, _, _, _, _, debitAccountId, creditAccountId, counterpartyKey, nowEpochSeconds):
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
    }

    /// Fase 1 (commit a due fasi): valida le precondizioni sullo stato fresco da disco e scrive
    /// il JSON aggiornato in un file di staging nella stessa cartella prima che SwiftData venga toccato.
    func prepareStagedCommit(_ kind: StagedBankInboxCommit.Kind) async -> BankInboxPrepareResult {
        switch kind {
        case let .ownTransfer(_, _, _, _, _, nowEpochSeconds), let .singleDraft(_, _, _, nowEpochSeconds):
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        case .transferPair:
            break
        }
        guard let fileLock = acquireFileLock() else { return .failed(.ioFailed) }
        defer { releaseFileLock(fileLock) }
        let baseDiskData = FileManager.default.fileExists(atPath: fileURL.path) ? (try? Data(contentsOf: fileURL)) : nil
        reloadInboxFileOnly()

        var candidate = snapshot
        guard let confirmedDrafts = applyKind(kind, to: &candidate) else {
            return .failed(.preconditionFailed)
        }
        let dir = fileURL.deletingLastPathComponent()
        guard (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil,
              let data = encodedInboxData(from: candidate) else {
            return .failed(.ioFailed)
        }
        let stagingURL = dir.appendingPathComponent("bank-inbox-v1.staging-\(UUID().uuidString).tmp")
        Self.registerActiveStaging(stagingURL)
        guard (try? data.write(to: stagingURL, options: [.completeFileProtectionUntilFirstUserAuthentication])) != nil else {
            try? FileManager.default.removeItem(at: stagingURL)
            Self.unregisterActiveStaging(stagingURL)
            return .failed(.ioFailed)
        }
        applyInboxFileAttributes(to: stagingURL)
        return .staged(StagedBankInboxCommit(
            stagingURL: stagingURL,
            baseDiskData: baseDiskData,
            stagedSnapshot: candidate,
            confirmedDrafts: confirmedDrafts,
            kind: kind
        ))
    }

    /// Scarta il file di staging quando il salvataggio SwiftData della Fase 2 fallisce.
    func discardStagedCommit(_ staged: StagedBankInboxCommit) {
        try? FileManager.default.removeItem(at: staged.stagingURL)
        Self.unregisterActiveStaging(staged.stagingURL)
    }

    /// Fase 3 (commit a due fasi): promuove atomicamente il file di staging via POSIX `rename`
    /// se il file su disco non è cambiato, altrimenti ricarica e riapplica senza perdere ingressi concorrenti.
    func commitStagedCommit(_ staged: StagedBankInboxCommit) async -> BankInboxCommitResult {
        let outcome: (result: BankInboxCommitResult, drafts: [BankDraftItem]) = {
            defer { Self.unregisterActiveStaging(staged.stagingURL) }
            guard let fileLock = acquireFileLock() else {
                try? FileManager.default.removeItem(at: staged.stagingURL)
                return (.failed(.ioFailed), [])
            }
            defer { releaseFileLock(fileLock) }

            let currentDiskData = FileManager.default.fileExists(atPath: fileURL.path) ? (try? Data(contentsOf: fileURL)) : nil
            if currentDiskData == staged.baseDiskData,
               FileManager.default.fileExists(atPath: staged.stagingURL.path) {
                let renamed = staged.stagingURL.path.withCString { src in
                    fileURL.path.withCString { dst in
                        Darwin.rename(src, dst) == 0
                    }
                }
                if renamed {
                    applyInboxFileAttributes(to: fileURL)
                    snapshot = staged.stagedSnapshot
                    return (.committed, staged.confirmedDrafts)
                }
            }

            try? FileManager.default.removeItem(at: staged.stagingURL)
            reloadInboxFileOnly()
            let previousSnapshot = snapshot
            guard let confirmedDrafts = applyKind(staged.kind, to: &snapshot) else {
                snapshot = previousSnapshot
                return (.failed(.preconditionFailed), [])
            }
            guard persist() else {
                snapshot = previousSnapshot
                return (.failed(.ioFailed), [])
            }
            return (.committed, confirmedDrafts)
        }()

        guard outcome.result == .committed else { return outcome.result }
        await runPostCommitLearning(for: staged.kind, drafts: outcome.drafts)
        return .committed
    }

    /// Accoda una conferma cassetta pendente nel caso estremo in cui SwiftData abbia già committato,
    /// il commit cassetta sia fallito per I/O e anche il compenso SwiftData sia fallito.
    func enqueuePendingConfirmation(_ kind: StagedBankInboxCommit.Kind) {
        let key = kind.deduplicationKey
        if !pendingInboxConfirmations.contains(where: { $0.deduplicationKey == key }) {
            pendingInboxConfirmations.append(kind)
        }
    }

    /// Ritenta in modo sicuro le conferme cassetta accodate non appena il disco torna scrivibile,
    /// verificando prima che tutti i movimenti collegati esistano ancora in SwiftData.
    @discardableResult
    func flushPendingConfirmations(
        validateTransactions: @Sendable ([UUID]) async -> BankInboxPendingValidation
    ) async -> Int {
        guard !isFlushingPendingConfirmations, !pendingInboxConfirmations.isEmpty else { return 0 }
        isFlushingPendingConfirmations = true
        defer { isFlushingPendingConfirmations = false }

        let queued = pendingInboxConfirmations
        pendingInboxConfirmations.removeAll()
        var remaining: [StagedBankInboxCommit.Kind] = []
        var learningBatch: [(StagedBankInboxCommit.Kind, [BankDraftItem])] = []
        var resolved = 0

        for kind in queued {
            let requiredStrings = kind.requiredTransactionIdStrings
            let requiredUUIDs = requiredStrings.compactMap(UUID.init(uuidString:))
            if requiredUUIDs.count != requiredStrings.count {
                // ID non valido: scarta la voce e lascia la bozza pending.
                continue
            }
            if !requiredUUIDs.isEmpty {
                let verdict = await validateTransactions(requiredUUIDs)
                switch verdict {
                case .valid:
                    break
                case .stale:
                    // Almeno un movimento è stato cancellato nel frattempo: scarta la voce e lascia la bozza pending.
                    continue
                case .unavailable:
                    remaining.append(kind)
                    continue
                }
            }

            let step: (keep: Bool, committedDrafts: [BankDraftItem]?, resolved: Bool) = {
                guard let fileLock = acquireFileLock() else { return (true, nil, false) }
                defer { releaseFileLock(fileLock) }
                reloadInboxFileOnly()
                if isAlreadyApplied(kind, in: snapshot) {
                    return (false, nil, true)
                }
                let previousSnapshot = snapshot
                guard let drafts = applyKind(kind, to: &snapshot) else {
                    snapshot = previousSnapshot
                    return (false, nil, false)
                }
                guard persist() else {
                    snapshot = previousSnapshot
                    return (true, nil, false)
                }
                return (false, drafts, true)
            }()
            if step.keep {
                remaining.append(kind)
            } else {
                if step.resolved { resolved += 1 }
                if let drafts = step.committedDrafts {
                    learningBatch.append((kind, drafts))
                }
            }
        }

        let newlyEnqueued = pendingInboxConfirmations
        pendingInboxConfirmations.removeAll()
        for item in remaining + newlyEnqueued {
            enqueuePendingConfirmation(item)
        }
        for (kind, drafts) in learningBatch {
            await runPostCommitLearning(for: kind, drafts: drafts)
        }
        return resolved
    }

    /// Conferma atomica del giroconto su una o due bozze (`draftId` + eventuale `counterpartDraftId`)
    /// sotto un singolo file lock e un singolo `persist()`: o vengono confermate tutte o nessuna.
    @discardableResult
    func markOwnTransferConfirmed(
        draftId: String,
        counterpartDraftId: String? = nil,
        linkedTransactionId: String,
        accountObservations: [BankAccountObservation] = [],
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let confirmedDrafts: [BankDraftItem]? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            let previousSnapshot = snapshot
            guard let updated = applyOwnTransferConfirmation(
                to: &snapshot,
                draftId: draftId,
                counterpartDraftId: counterpartDraftId,
                linkedTransactionId: linkedTransactionId,
                accountObservations: accountObservations,
                nowEpochSeconds: nowEpochSeconds
            ), persist() else {
                snapshot = previousSnapshot
                return nil
            }
            return updated
        }()

        guard let confirmedDrafts else { return false }
        if !memoryReadOnly {
            for draft in confirmedDrafts {
                await applyLearningAndStamp(draft: draft, nowEpochSeconds: nowEpochSeconds)
            }
        }
        return true
    }

    /// Recupero §29.4.2 (M11): all'apertura ri-apprende in modo idempotente ogni bozza `confirmed`
    /// con `learnedAt == nil` e imposta `learnedAt = nowEpochSeconds`.
    @discardableResult
    func recoverPendingLearning(nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)) async -> Int {
        guard !memoryReadOnly else { return 0 }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        await flushIgnoreHits()
        let pending: [BankDraftItem] = {
            guard let fileLock = acquireFileLock() else { return [] }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            return snapshot.drafts.filter { $0.status == .confirmed && $0.learnedAt == nil }
        }()
        var recovered = 0
        for draft in pending {
            let applied = await applyLearningAndStamp(draft: draft, nowEpochSeconds: nowEpochSeconds)
            if applied { recovered += 1 }
        }
        return recovered
    }

    @discardableResult
    func applyLearningAndStamp(draft: BankDraftItem, nowEpochSeconds: Int64) async -> Bool {
        let status = await memoryService.storeStatus()
        guard status == .ready || status == .corruptRecovered else { return false }
        let failuresBefore = await memoryService.failedWriteCount()

        let eventId = "\(draft.id)|confirm"
        let at = draft.resolvedAtEpochSeconds ?? nowEpochSeconds
        let payload = draft.pendingLearning

        // 1. Osservazioni e associazioni conto -> MemoryService (§27.5, §29.8)
        let sourceKey = BankAccountDirectory.sourceKey(draft.sourceId)
        if let chosenAccountId = payload?.accountId, !chosenAccountId.isEmpty,
           BankAccountDirectory.isConcreteSource(sourceKey) {
            let localIds = draft.accountEvidence?.local ?? []
            if payload?.contradictedAccount == true {
                // §27.2.8 / A12: conferma di un conto diverso dal verified -> il verified passa a `suspended`
                for id in localIds {
                    _ = await memoryService.contradictAccount(
                        sourceKey: sourceKey,
                        kind: MemoryIdentifierKind(id.kind),
                        suffix: id.suffix,
                        chosenAccountId: chosenAccountId,
                        eventId: "\(eventId)|contradict|\(id.kind.rawValue)|\(id.suffix)",
                        at: at
                    )
                }
            }
            if payload?.rememberIdentifier == true,
               draft.accountEvidence?.ambiguous != true,
               draft.accountEvidence?.settlement != true {
                // §27.5 / A06 / A12 / W05: verifica l'identificativo verso il conto scelto e revoca eventuali sospesi
                for id in localIds {
                    _ = await memoryService.verifyAccountAndRevokeSuspended(
                        sourceKey: sourceKey,
                        kind: MemoryIdentifierKind(id.kind),
                        suffix: id.suffix,
                        accountId: chosenAccountId,
                        eventId: "\(eventId)|verify|\(id.kind.rawValue)|\(id.suffix)",
                        at: at,
                        origin: "inbox"
                    )
                }
            }
            if payload?.linkAccountToSource == true {
                // §27.2.5 / A07 / A11: aggiunge il conto a scope(source)
                _ = await memoryService.recordSourceScope(
                    sourceKey: sourceKey,
                    accountId: chosenAccountId,
                    eventId: "\(eventId)|scope",
                    at: at,
                    origin: "inbox"
                )
            }
            if payload?.contradictedProbableAccount == true,
               let expectedProbable = payload?.expectedProbableAccountId,
               !expectedProbable.isEmpty {
                _ = await memoryService.contradictSourceUsage(
                    sourceKey: sourceKey,
                    expectedAccountId: expectedProbable,
                    eventId: "\(eventId)|probable-contradict",
                    at: at
                )
            }
            if localIds.isEmpty || payload?.reinforcedProbableAccount == true {
                // §27.5 / A01-A03: rinforza uso fonte -> conto per consolidamento (3 conferme) e ordinamento lista
                _ = await memoryService.confirmSourceUsage(
                    sourceKey: sourceKey,
                    accountId: chosenAccountId,
                    eventId: "\(eventId)|source-usage",
                    at: at,
                    origin: "inbox"
                )
            }
        }
        if payload?.rememberIdentifier != true, let obsRecords = payload?.accountObservations, !obsRecords.isEmpty {
            let observations = obsRecords.map { BankAccountObservation(accountId: $0.accountId, role: $0.evidenceRole) }
            if let updatedLinks = computeUpdatedObservationLinks(observations, for: draft, now: at) {
                if await memoryService.replaceAccountLinks(updatedLinks, now: at) {
                    snapshot.accountLinks = updatedLinks
                }
            }
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        // 2. Titolo e categoria appresi per campo indipendente (§29.4.3, idempotente su eventId)
        if let cp = payload?.counterpartyKey ?? draft.merchantKey, !cp.isEmpty {
            if let customName = payload?.customName, !customName.isEmpty {
                if payload?.changedName == true {
                    _ = await memoryService.correctTitle(
                        counterpartyKey: cp, title: customName, eventId: eventId, at: at, origin: "inbox"
                    )
                } else {
                    _ = await memoryService.confirmTitle(
                        counterpartyKey: cp, title: customName, eventId: eventId, at: at, origin: "inbox"
                    )
                }
            }
            if let catId = payload?.categoryId, !catId.isEmpty, draft.direction != .unknown {
                if payload?.changedCategory == true {
                    _ = await memoryService.correctCategory(
                        counterpartyKey: cp, direction: draft.direction,
                        categoryId: catId, categoryLabel: payload?.categoryLabel,
                        eventId: eventId, at: at, origin: "inbox"
                    )
                } else {
                    _ = await memoryService.confirmCategory(
                        counterpartyKey: cp, direction: draft.direction,
                        categoryId: catId, categoryLabel: payload?.categoryLabel,
                        eventId: eventId, at: at, origin: "inbox"
                    )
                }
            }
        }

        if let feedback = draft.pendingLearning?.formatFeedback,
           !(await memoryService.learnBankFormat(sourceKey: draft.sourceId, feedback: feedback, eventId: eventId, at: at)) {
            return false
        }

        // 3. Marca `learnedAt` sulla bozza e pulisce il payload temporaneo, solo se nessuna scrittura è fallita:
        //    altrimenti la bozza resta da recuperare al prossimo avvio (§29.4.2). I rifiuti voluti (testo sensibile)
        //    non sono errori di scrittura e non bloccano il timbro.
        guard await memoryService.failedWriteCount() == failuresBefore else { return false }
        if let fileLock = acquireFileLock() {
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if let idx = snapshot.drafts.firstIndex(where: { $0.id == draft.id }) {
                snapshot.drafts[idx].learnedAt = nowEpochSeconds
                snapshot.drafts[idx].pendingLearning = nil
                persist()
            }
        }
        return true
    }

}
