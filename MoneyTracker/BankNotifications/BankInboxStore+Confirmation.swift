import Foundation
import CoreFoundation
import Darwin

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

            guard let primaryIdx = snapshot.drafts.firstIndex(where: { $0.id == draftId }),
                  snapshot.drafts[primaryIdx].status == .pending || snapshot.drafts[primaryIdx].status == .incomplete,
                  snapshot.drafts[primaryIdx].awaitsSettlement != true else { return nil }

            var updated: [BankDraftItem] = []

            if let counterpartDraftId, counterpartDraftId != draftId {
                guard let cpIdx = snapshot.drafts.firstIndex(where: { $0.id == counterpartDraftId }),
                      snapshot.drafts[cpIdx].status == .pending || snapshot.drafts[cpIdx].status == .incomplete,
                      snapshot.drafts[cpIdx].awaitsSettlement != true else { return nil }
                snapshot.drafts[cpIdx].status = .confirmed
                snapshot.drafts[cpIdx].resolvedAtEpochSeconds = nowEpochSeconds
                snapshot.drafts[cpIdx].linkedTransactionId = linkedTransactionId
                snapshot.drafts[cpIdx].learnedAt = nil
                snapshot.drafts[cpIdx].maskedText = nil
                snapshot.drafts[cpIdx].pendingLearning = BankDraftLearningPayload()
                dissolveActivePairsContainingLocked(draftId: counterpartDraftId)
                updated.append(snapshot.drafts[cpIdx])
            }

            snapshot.drafts[primaryIdx].status = .confirmed
            snapshot.drafts[primaryIdx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[primaryIdx].linkedTransactionId = linkedTransactionId
            snapshot.drafts[primaryIdx].learnedAt = nil
            snapshot.drafts[primaryIdx].maskedText = nil
            snapshot.drafts[primaryIdx].pendingLearning = BankDraftLearningPayload(
                accountObservations: accountObservations.map(BankAccountObservationRecord.init)
            )
            dissolveActivePairsContainingLocked(draftId: draftId)
            updated.append(snapshot.drafts[primaryIdx])

            guard persist() else {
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
