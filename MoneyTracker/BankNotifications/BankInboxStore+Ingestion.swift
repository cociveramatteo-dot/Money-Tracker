import Foundation
import CoreFoundation
import Darwin

extension BankInboxStore {
    @discardableResult
    func ingest(
        envelope: BankNotificationEnvelope,
        appCurrency: String = "EUR",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970),
        requiresEnabled: Bool = false,
        fromAutomation: Bool = false,
        allowGenericSources: Bool = BankFeatureFlags.genericNotificationsEnabled
    ) async -> BankDraftItem? {
        let isWalletEnvelope = BankAccountDirectory.isWalletSource(envelope.sourceId, channel: envelope.channel)
        if !allowGenericSources && !isWalletEnvelope {
            return nil
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let reader = usesDynamicAppScope
            ? MemoryService.readOnlyForActiveAppScope(directoryURL: fileURL.deletingLastPathComponent())
            : memoryService
        let signature = BankNotificationClassifier.ignoreSignature(envelope: envelope)
        let ignored: Set<String>
        if let signature, await reader.isIgnoredSignature(sourceKey: envelope.sourceId, signature: signature) {
            ignored = [signature]
        } else {
            ignored = []
        }
        let formats = await reader.loadFormatTemplates(sourceKey: envelope.sourceId).compactMap { row -> BankFormatCandidate? in
            guard let spec = try? JSONDecoder().decode(BankLearnedFormat.self, from: Data(row.spec.utf8)) else { return nil }
            return BankFormatCandidate(id: row.id, titleKey: row.titleKey, spec: spec,
                                       consolidated: row.state == "consolidated", amountDisabled: row.corrections >= 2)
        }
        let scope = await reader.currentScope()
        let draft = ingestLocked(envelope: envelope, appCurrency: appCurrency, nowEpochSeconds: nowEpochSeconds,
                                 requiresEnabled: requiresEnabled, fromAutomation: fromAutomation,
                                 ignored: ignored, formats: formats, scope: scope)
        if !memoryReadOnly {
            if !ignored.isEmpty { await flushIgnoreHits() }
            if let templateId = draft?.templateId {
                await memoryService.touchBankFormat(sourceKey: envelope.sourceId, id: templateId, at: nowEpochSeconds)
            }
        }
        return draft
    }

    func ingestLocked(
        envelope: BankNotificationEnvelope, appCurrency: String, nowEpochSeconds: Int64,
        requiresEnabled: Bool, fromAutomation: Bool, ignored: Set<String>, formats: [BankFormatCandidate],
        scope: String
    ) -> BankDraftItem? {
        let syncedLinks = snapshot.accountLinks
        let syncedEdges = snapshot.associationEdges
        let syncedScopes = snapshot.sourceScopes
        let syncedUsage = snapshot.sourceUsage
        guard let fileLock = acquireFileLock() else { return nil }
        defer { releaseFileLock(fileLock) }
        // Ricarica sempre prima di scrivere nel caso un altro processo (App Intent) abbia scritto
        reloadInboxFileOnly()
        snapshot.accountLinks = syncedLinks
        snapshot.associationEdges = syncedEdges
        snapshot.sourceScopes = syncedScopes
        snapshot.sourceUsage = syncedUsage
        guard !requiresEnabled || snapshot.enabled else { return nil }
        var firstReceipt = false
        if fromAutomation, envelope.channel == .iosNotification, snapshot.enabled {
            let source = BankAccountDirectory.sourceKey(envelope.sourceId)
            if BankNotificationConnection(enabled: true, bank: source).hasBank {
                var received = snapshot.automaticNotificationSources ?? []
                firstReceipt = received.insert(source).inserted
                snapshot.automaticNotificationSources = received
            }
        }
        defer {
            if firstReceipt {
                CFNotificationCenterPostNotification(
                    CFNotificationCenterGetDarwinNotifyCenter(),
                    CFNotificationName(Self.connectionReceiptNotification as CFString), nil, nil, true
                )
            }
        }
        prune(nowEpochSeconds: nowEpochSeconds)

        let parsed = BankNotificationEngine.parse(
            envelope: envelope,
            profiles: profilesProvider(),
            userRules: snapshot.userRules,
            merchantMemory: snapshot.merchantMemory,
            appCurrency: appCurrency,
            ignoredSignatures: ignored,
            learnedFormats: formats
        )
        guard parsed.messageClass != .security else { return nil }

        let previousIgnored = snapshot.sourceHealth.first { $0.sourceId == envelope.sourceId }?.ignoredCount ?? 0
        snapshot.sourceHealth.removeAll { $0.sourceId == envelope.sourceId }
        snapshot.sourceHealth.append(BankSourceHealth(
            sourceId: envelope.sourceId,
            sourceLabel: envelope.sourceLabel,
            lastReceivedEpochSeconds: nowEpochSeconds,
            errorCount: 0,
            ignoredCount: previousIgnored
        ))

        let releaseKey = parsed.operationHash.map { $0 + (parsed.last4.map { ":" + $0 } ?? "") }
        let related = parsed.operationHash.map { hash in
            snapshot.drafts.filter {
                $0.operationHash == hash && ($0.last4 == nil || parsed.last4 == nil || $0.last4 == parsed.last4) &&
                    Self.isNear($0.eventAtEpochSeconds, envelope.postedAtEpochSeconds, within: Self.authorizationWindow)
            }
        } ?? []
        let waiting = related.filter { $0.awaitsSettlement == true && $0.status == .incomplete }
        let uniqueWaiting = waiting.count == 1 ? waiting.first : nil

        let isWallet = BankAccountDirectory.isWalletSource(envelope.sourceId, channel: envelope.channel)
        var effectiveOutcome = parsed.outcome
        var effectiveDirection = parsed.direction
        var effectiveKind = parsed.kind
        var effectiveAmount = parsed.amount
        var effectiveCleanedMerchant = parsed.cleanedMerchant
        var effectiveRawMerchant = parsed.rawMerchant
        var effectiveMerchantKey = parsed.merchantKey
        var effectiveDisplayName = parsed.displayName

        if isWallet {
            // §27.4 / W09: Wallet importo 0 o vuoto -> incomplete (mai teach o drop silenzioso)
            if effectiveOutcome == .teach || (effectiveAmount != nil && (effectiveAmount?.cents ?? 0) <= 0) {
                effectiveOutcome = .incomplete
                effectiveAmount = nil
                if effectiveDirection == .unknown { effectiveDirection = .out }
                if effectiveKind == .unknown { effectiveKind = .cardPayment }
                if effectiveDisplayName.isEmpty {
                    effectiveDisplayName = envelope.sourceLabel.isEmpty ? "Apple Wallet" : envelope.sourceLabel
                }
            } else if effectiveOutcome == .incomplete, let amt = effectiveAmount, amt.cents > 0,
                      effectiveDirection == .unknown, !parsed.awaitsSettlement {
                // §27.4 / W10: Google Wallet «€5.00 at Bar · Visa ••1234» senza verbo di verso -> uscita pagamento carta
                effectiveDirection = .out
                effectiveKind = .cardPayment
                let isForeign = amt.currency.caseInsensitiveCompare(appCurrency) != .orderedSame
                effectiveOutcome = isForeign ? .incomplete : .draft
                if effectiveCleanedMerchant == nil {
                    let bodyText = [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n")
                    if let mRange = bodyText.range(of: #"(?i)\b(?:at|presso)\s+([^\n·|]+)"#, options: .regularExpression) {
                        let raw = String(bodyText[mRange])
                            .replacingOccurrences(of: #"(?i)^(?:at|presso)\s+"#, with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleaned = BankMerchantNameCleaner.clean(raw)
                        if !cleaned.isEmpty {
                            effectiveRawMerchant = raw
                            effectiveCleanedMerchant = cleaned
                            effectiveMerchantKey = BankMerchantNameCleaner.memoryKey(cleanedMerchant: cleaned)
                            effectiveDisplayName = cleaned
                        }
                    }
                }
            }
        }

        switch effectiveOutcome {
        case .drop:
            if parsed.messageClass == .learnedIgnore, let signature = parsed.ignoreSignature {
                let hit = BankIgnoreHit(id: UUID().uuidString, scope: scope, source: envelope.sourceId,
                                        signature: signature, at: nowEpochSeconds)
                snapshot.pendingIgnoreHits = Array(((snapshot.pendingIgnoreHits ?? []) + [hit]).suffix(500))
                registerIgnored(sourceId: envelope.sourceId)
            }
            if parsed.releasesAuthorization, let releaseKey {
                var releases = snapshot.authorizationReleases ?? [:]
                releases[releaseKey] = nowEpochSeconds
                if releases.count > Self.maxActiveDrafts, let oldest = releases.min(by: { $0.value < $1.value }) {
                    releases.removeValue(forKey: oldest.key)
                }
                snapshot.authorizationReleases = releases
                if let waiting = uniqueWaiting,
                   let index = snapshot.drafts.firstIndex(where: { $0.id == waiting.id }) {
                    snapshot.drafts[index].status = .dismissed
                    snapshot.drafts[index].maskedText = nil
                    snapshot.drafts[index].resolvedAtEpochSeconds = nowEpochSeconds
                }
            }
            persist()
            return nil
        case .teach:
            if isOverSourceLimit(sourceId: envelope.sourceId, nowEpochSeconds: nowEpochSeconds) {
                registerIgnored(sourceId: envelope.sourceId)
                persist()
                return nil
            }
            let item = BankTeachItem(
                id: UUID().uuidString,
                sourceId: envelope.sourceId,
                sourceLabel: envelope.sourceLabel,
                maskedText: parsed.maskedTextForTeach ?? "",
                createdAtEpochSeconds: nowEpochSeconds,
                ignoreSignature: parsed.ignoreSignature,
                suggestsInternalTransfer: parsed.suggestsInternalTransfer ? true : nil
            )
            snapshot.teachItems.insert(item, at: 0)
            if snapshot.teachItems.count > Self.maxTeachItems {
                snapshot.teachItems = Array(snapshot.teachItems.prefix(Self.maxTeachItems))
            }
            persist()
            return nil
        case .draft, .incomplete:
            let wasReleased = releaseKey.flatMap { snapshot.authorizationReleases?[$0] } != nil ||
                parsed.operationHash.flatMap { snapshot.authorizationReleases?[$0] } != nil
            if parsed.awaitsSettlement {
                if wasReleased || related.contains(where: { $0.settledAuthorization == true }) {
                    persist()
                    return nil
                }
                if let matching = waiting.first(where: {
                    $0.amountCents == effectiveAmount?.cents && $0.currency == (effectiveAmount?.currency ?? appCurrency) &&
                        $0.direction == effectiveDirection && $0.last4 == parsed.last4 && $0.merchantKey == effectiveMerchantKey
                }), let index = snapshot.drafts.firstIndex(where: { $0.id == matching.id }) {
                    snapshot.drafts[index].duplicateCount += 1
                    persist()
                    return nil
                }
            }
            let settlesAuthorization = parsed.explicitSettlement && effectiveOutcome == .draft &&
                effectiveDirection == .out && effectiveKind == .cardPayment
            let replaces = settlesAuthorization ? uniqueWaiting : nil
            let deliveryHash = BankFingerprint.deliveryHash(envelope)
            if let deliveryHash,
               let index = snapshot.drafts.firstIndex(where: { $0.deliveryHash == deliveryHash }) {
                snapshot.drafts[index].duplicateCount += 1
                persist()
                return nil
            }

            // §27.4 / W06: aggiornamento importo (es. preautorizzazione carburante -> importo definitivo)
            if !isWallet, parsed.isAmountUpdate, let amt = effectiveAmount, amt.cents > 0 {
                let matches = snapshot.drafts.indices.filter { index in
                    let existing = snapshot.drafts[index]
                    return (existing.status == .pending || existing.status == .incomplete) &&
                    !BankWalletPairing.isWalletDraft(existing) &&
                    existing.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
                    existing.direction == effectiveDirection &&
                    existing.currency.caseInsensitiveCompare(amt.currency) == .orderedSame &&
                    (existing.last4 == nil || parsed.last4 == nil || existing.last4 == parsed.last4) &&
                    (parsed.previousAmountCents == nil || parsed.previousAmountCents == existing.amountCents) &&
                    ((existing.merchantKey != nil && existing.merchantKey == effectiveMerchantKey) ||
                        (parsed.previousAmountCents == nil && existing.preauthSuspect) ||
                        (parsed.operationHash != nil && parsed.operationHash == existing.operationHash)) &&
                    Self.isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, within: Self.authorizationWindow)
                }
                if matches.count == 1, let idx = matches.first {
                    snapshot.drafts[idx].amountCents = amt.cents
                    snapshot.drafts[idx].preauthSuspect = false
                    snapshot.drafts[idx].amountUpdated = true
                    snapshot.drafts[idx].maskedText = nil
                    if snapshot.drafts[idx].currency.caseInsensitiveCompare(appCurrency) == .orderedSame &&
                        snapshot.drafts[idx].direction != .unknown {
                        snapshot.drafts[idx].status = .pending
                    }
                    persist()
                    return snapshot.drafts[idx]
                }
            }

            if replaces == nil && isOverSourceLimit(sourceId: envelope.sourceId, nowEpochSeconds: nowEpochSeconds) {
                registerIgnored(sourceId: envelope.sourceId)
                persist()
                return nil
            }

            let notice = [envelope.title, envelope.subtitle, envelope.body].joined(separator: "\n")
            let transfer = BankTransferDraft.extendedSignals(in: notice)
            let accountEvidence = BankAccountEvidence.parse(
                notice,
                kind: effectiveKind,
                direction: effectiveDirection,
                ownTransfer: transfer.explicit,
                instrumentHint: envelope.instrumentHint,
                sourceId: envelope.sourceId,
                channel: envelope.channel
            )
            let effectiveLast4 = isWallet
                ? (accountEvidence.local.first(where: { $0.kind == .walletCard })?.suffix ?? parsed.last4)
                : parsed.last4
            let linkedAccountId = effectiveLast4.flatMap { last4 in
                snapshot.cardLinks.first {
                    $0.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame && $0.last4 == last4
                }?.accountId
            }
            let transferReference = transfer.explicit || effectiveKind == .transferIn || effectiveKind == .transferOut
                ? transfer.referenceHash : nil
            let maskedText: String? = parsed.matchedProfileId == nil && !isWallet
                ? BankTextNormalizer.maskForTeach(BankTextNormalizer.normalizeWorkingText(
                    title: envelope.title, subtitle: envelope.subtitle, body: envelope.body))
                : nil
            var draft = BankDraftItem(
                id: replaces?.id ?? UUID().uuidString,
                status: effectiveOutcome == .incomplete ? .incomplete : .pending,
                channel: envelope.channel,
                sourceId: envelope.sourceId,
                sourceLabel: envelope.sourceLabel,
                direction: effectiveDirection,
                kind: effectiveKind,
                amountCents: effectiveAmount?.cents,
                currency: effectiveAmount?.currency ?? appCurrency,
                last4: effectiveLast4,
                rawMerchant: effectiveRawMerchant,
                cleanedMerchant: effectiveCleanedMerchant,
                merchantKey: effectiveMerchantKey,
                displayName: effectiveDisplayName,
                suggestedCategory: parsed.ruleAppliedCategory ?? parsed.memoryAppliedCategory,
                suggestedAccountId: linkedAccountId,
                eventAtEpochSeconds: parsed.eventAtEpochSeconds,
                createdAtEpochSeconds: nowEpochSeconds,
                resolvedAtEpochSeconds: nil,
                preauthSuspect: parsed.preauthSuspect,
                isFromSms: envelope.channel == .iosSms,
                foreignCurrencyNotice: parsed.foreignCurrencyNotice,
                fingerprint: parsed.fingerprint,
                deliveryHash: deliveryHash,
                operationHash: parsed.operationHash,
                suggestsOwnTransfer: transfer.explicit ? true : nil,
                transferReferenceHash: transferReference,
                accountEvidence: accountEvidence,
                awaitsSettlement: parsed.awaitsSettlement ? true : nil,
                settledAuthorization: settlesAuthorization ? true : nil,
                duplicateCount: 0,
                possibleDuplicateOfId: nil,
                linkedTransactionId: nil,
                maskedText: maskedText,
                formatTitleKey: maskedText == nil ? nil : BankNotificationClassifier.titleKey(envelope),
                ignoreSignature: parsed.ignoreSignature,
                templateId: parsed.templateId,
                templateProvisional: parsed.templateId == nil ? nil : parsed.templateProvisional,
                fieldOrigins: parsed.amountFromTemplate ? ["amount": "template", "currency": "template"] : nil,
                counterpartyRole: parsed.counterpartyRole,
                amountAmbiguous: parsed.amountAmbiguous ? true : nil,
                isInstantTransfer: transfer.isInstant ? true : nil,
                hasFeeOrFxMarker: transfer.hasFeeOrFxMarker ? true : nil,
                declaredFeeCents: transfer.declaredFeeCents,
                selfTransferPhrase: transfer.selfTransferPhrase ? true : nil
            )

            if let amt = effectiveAmount {
                let existingSnaps: [DraftSnapshotForDedup] = snapshot.activeDrafts.compactMap { d in
                    guard d.awaitsSettlement != true, let c = d.amountCents else { return nil }
                    return DraftSnapshotForDedup(
                        id: d.id,
                        sourceId: d.sourceId,
                        channel: d.channel,
                        direction: d.direction,
                        amountCents: c,
                        currency: d.currency,
                        last4: d.last4,
                        eventAtEpochSeconds: d.eventAtEpochSeconds
                    )
                }
                let similar = snapshot.activeDrafts.first { existing in
                    existing.awaitsSettlement != true && existing.channel == envelope.channel &&
                        existing.sourceId.caseInsensitiveCompare(envelope.sourceId) == .orderedSame &&
                        existing.direction == effectiveDirection && existing.amountCents == amt.cents &&
                        existing.currency == amt.currency && existing.last4 == effectiveLast4 &&
                        existing.merchantKey == effectiveMerchantKey &&
                        Self.isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, within: 600)
                }
                draft.possibleDuplicateOfId = similar?.id ?? BankNotificationEngine.findCrossSourceDuplicate(
                    candidate: DraftSnapshotForDedup(
                        id: draft.id,
                        sourceId: draft.sourceId,
                        channel: draft.channel,
                        direction: draft.direction,
                        amountCents: amt.cents,
                        currency: amt.currency,
                        last4: draft.last4,
                        eventAtEpochSeconds: draft.eventAtEpochSeconds
                    ),
                    existingPending: existingSnaps
                )
            }

            if let replaces {
                snapshot.drafts.removeAll { $0.id == replaces.id }
            } else if snapshot.activeDrafts.count >= Self.maxActiveDrafts, let oldest = snapshot.activeDrafts.last {
                snapshot.drafts.removeAll { $0.id == oldest.id }
            }
            snapshot.drafts.append(draft)
            suspendConflictingSourceRules(for: draft)
            persist()
            return draft
        }
    }

    static func isNear(_ first: Int64, _ second: Int64, within window: Int64) -> Bool {
        let (delta, overflow) = first.subtractingReportingOverflow(second)
        return !overflow && (-window...window).contains(delta)
    }

}
