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

    private static let instantPattern = try! NSRegularExpression(
        pattern: #"\b(?:istantane[oa]|instant|immediat[oa]|sofort|inmediat[oa]|ricarica|top[- ]?up|topup)\b"#
    )
    private static let feeOrFxPattern = try! NSRegularExpression(
        pattern: #"\b(?:commission[ei]?|fee|fees|gebuehr|gebuhr|comision|frais|tasso di cambio|exchange rate|cambio)\b"#
    )
    private static let declaredFeeAmountPattern = try! NSRegularExpression(
        pattern: #"\b(?:commission[ei]?|fee|gebuehr|gebuhr|comision|frais)[ \t]*[:=-]?[ \t]*(?:[€$£]|eur|usd|gbp|chf)?[ \t]*(\d{1,6}(?:[.,]\d{1,2})?)\b"#
    )
    private static let selfPhrasePattern = try! NSRegularExpression(
        pattern: #"\b(?:a te stess[oa]|to yourself|own account|mio conto|tuo conto|proprio conto|stesso intestatario)\b"#
    )

    struct ExtendedSignals: Equatable, Sendable {
        let explicit: Bool
        let referenceHash: String?
        let isInstant: Bool
        let hasFeeOrFxMarker: Bool
        let declaredFeeCents: Int64?
        let selfTransferPhrase: Bool
    }

    static func extendedSignals(in text: String) -> ExtendedSignals {
        let base = signals(in: text)
        let folded = operationText(text)
        let ns = folded as NSString
        let full = NSRange(location: 0, length: ns.length)
        let isInstant = instantPattern.firstMatch(in: folded, range: full) != nil
        let hasFeeOrFx = feeOrFxPattern.firstMatch(in: folded, range: full) != nil
        let selfPhrase = selfPhrasePattern.firstMatch(in: folded, range: full) != nil
        var declaredFee: Int64? = nil
        if let m = declaredFeeAmountPattern.firstMatch(in: folded, range: full) {
            let rawNum = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")
            if let dec = Decimal(string: rawNum), dec > 0 {
                var scaled = dec * 100
                var rounded = Decimal()
                NSDecimalRound(&rounded, &scaled, 0, .plain)
                declaredFee = NSDecimalNumber(decimal: rounded).int64Value
            }
        }
        return ExtendedSignals(
            explicit: base.explicit,
            referenceHash: base.referenceHash,
            isInstant: isInstant,
            hasFeeOrFxMarker: hasFeeOrFx,
            declaredFeeCents: declaredFee,
            selfTransferPhrase: selfPhrase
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

// MARK: - Strato 4 · Abbinamento Trasferimenti (§28, §31, S-83g1)

nonisolated enum BankTransferPairTier: String, Codable, Equatable, Sendable {
    case fused
    case suggested
}

nonisolated enum BankTransferPairState: String, Codable, Equatable, Sendable {
    case proposed
    case fused
    case rejected
    case confirmed
}

nonisolated enum BankTransferPairReason: String, Codable, Equatable, Sendable {
    case sameReference
    case selfCounterparty
    case institutionMatch
    case counterpartyIdentifier
    case learnedPair
    case amountAndTime
    case approxWithFee
    case userPromoted

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = BankTransferPairReason(rawValue: raw) ?? .amountAndTime
    }
}

nonisolated struct BankTransferPair: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let debitDraftId: String
    let creditDraftId: String
    var tier: BankTransferPairTier
    var reason: BankTransferPairReason
    var state: BankTransferPairState
    let createdAtEpochSeconds: Int64
    var feeCents: Int64? = nil
    var reasonDetail: String? = nil
    var rejectedCounterpartyKey: String? = nil
    var rejectedAtEpochSeconds: Int64? = nil
}

nonisolated struct BankTransferAmbiguousChoice: Equatable, Sendable, Identifiable {
    var id: String { anchorDraftId }
    let anchorDraftId: String
    let candidateDraftIds: [String]
}

nonisolated enum BankSingleTransferHint: Equatable, Sendable {
    case learnedPair(debitAccountId: UUID, creditAccountId: UUID, counterpartyLabel: String)
    case cardSettlement(creditCardAccountId: UUID)
}

nonisolated struct BankTransferSideAccount: Equatable, Sendable {
    let accountId: String? // UUID string if verified or probable; nil if choose/conflict
    let isVerified: Bool
    let scopeAccountIds: Set<String>
}

nonisolated struct BankTransferPairingResult: Equatable, Sendable {
    let pairs: [BankTransferPair]
    let ambiguousChoices: [BankTransferAmbiguousChoice]

    var activePairs: [BankTransferPair] {
        pairs.filter { $0.state == .fused || $0.state == .proposed }
    }
    var fusedPairs: [BankTransferPair] {
        pairs.filter { $0.state == .fused }
    }
    var suggestedPairs: [BankTransferPair] {
        pairs.filter { $0.state == .proposed }
    }
    var hiddenBehindFusedDraftIds: Set<String> {
        Set(fusedPairs.flatMap { [$0.debitDraftId, $0.creditDraftId] })
    }
    var pairedDraftIds: Set<String> {
        Set(activePairs.flatMap { [$0.debitDraftId, $0.creditDraftId] })
    }
    var excludedFromConfirmAllDraftIds: Set<String> {
        var ids = pairedDraftIds
        for group in ambiguousChoices {
            ids.insert(group.anchorDraftId)
            ids.formUnion(group.candidateDraftIds)
        }
        return ids
    }
}

nonisolated enum BankTransferPairing {
    static let instantWindowSeconds: Int64 = 1_800       // ±30 min
    static let ordinaryPastGraceSeconds: Int64 = 1_800   // t1 - 30 min
    static let ordinaryFutureWindowSeconds: Int64 = 345_600 // t1 + 96 h
    static let rejectedCounterpartyCooldownSeconds: Int64 = 90 * 86_400

    private static let institutionStopWords: Set<String> = [
        "com", "app", "bank", "banca", "conto", "card", "carta", "mobile", "italia", "italy",
        "android", "ios", "pay", "wallet", "topup", "top", "srl", "spa", "ltd", "gmbh",
        "group", "europe", "eu", "net", "org", "co", "uk", "de", "it", "fr", "es"
    ]

    static func pairID(first: String, second: String) -> String {
        let a = first.lowercased()
        let b = second.lowercased()
        let lo = min(a, b)
        let hi = max(a, b)
        return BankTransferDraft.stableID("bank-pair|\(lo)|\(hi)").uuidString.lowercased()
    }

    static func pairGroupID(
        pair: BankTransferPair,
        debitDraft: BankDraftItem,
        creditDraft: BankDraftItem,
        debitAccountId: UUID,
        creditAccountId: UUID
    ) -> UUID {
        let debitRef = debitDraft.transferReferenceHash
        let creditRef = creditDraft.transferReferenceHash
        if let ref = debitRef ?? creditRef,
           debitRef == nil || creditRef == nil || debitRef == creditRef {
            return BankTransferDraft.stableID(
                ["bank-transfer", ref, debitAccountId.uuidString.lowercased(), creditAccountId.uuidString.lowercased()]
                    .joined(separator: "|")
            )
        }
        return BankTransferDraft.stableID(
            ["bank-transfer-pair", pair.id.lowercased(), debitAccountId.uuidString.lowercased(), creditAccountId.uuidString.lowercased()]
                .joined(separator: "|")
        )
    }

    static func feeTransactionID(groupID: UUID) -> UUID {
        BankTransferDraft.stableID("bank-transfer-fee|\(groupID.uuidString.lowercased())")
    }

    static func isWithinTransferWindow(debitEpoch: Int64, creditEpoch: Int64, isInstant: Bool) -> Bool {
        let (delta, overflow) = creditEpoch.subtractingReportingOverflow(debitEpoch)
        guard !overflow else { return false }
        if isInstant {
            return delta >= -instantWindowSeconds && delta <= instantWindowSeconds
        }
        return delta >= -ordinaryPastGraceSeconds && delta <= ordinaryFutureWindowSeconds
    }

    static func normalizedCounterparty(for draft: BankDraftItem) -> String {
        let raw = (draft.cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? draft.cleanedMerchant!
            : (draft.rawMerchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        guard !raw.isEmpty else { return "" }
        return MemoryScope.normalizedKey(raw)
    }

    static func primaryCounterpartyKey(debit: BankDraftItem, credit: BankDraftItem) -> String? {
        let d = normalizedCounterparty(for: debit)
        if !d.isEmpty { return d }
        let c = normalizedCounterparty(for: credit)
        return c.isEmpty ? nil : c
    }

    static func isInstantDraft(_ draft: BankDraftItem) -> Bool {
        draft.isInstantTransfer == true || draft.kind == .topUp
    }

    private enum AmountMatch: Equatable {
        case exact
        case approx(feeCents: Int64)
    }

    private struct CandidateEdge {
        let debit: BankDraftItem
        let credit: BankDraftItem
        let pairId: String
        let amountMatch: AmountMatch
    }

    static func evaluate(
        activeDrafts: [BankDraftItem],
        existingPairs: [BankTransferPair],
        resolvedAccounts: [String: BankTransferSideAccount],
        verifiedLinks: [BankAssociationEdge],
        selfNames: Set<String>,
        personAliases: Set<String>,
        normalHistoryCounterparties: Set<String>,
        learnedTransferPairs: [MemoryTransferPairRecord],
        walletPairedDraftIds: Set<String>,
        nowEpochSeconds: Int64
    ) -> BankTransferPairingResult {
        let activeById = Dictionary(activeDrafts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let existingById = Dictionary(existingPairs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        // Preserva coppie confermate e coppie rifiutate ancora rilevanti (o entro 90 giorni per il blocco controparte).
        var preservedPairs: [BankTransferPair] = existingPairs.filter { pair in
            switch pair.state {
            case .confirmed:
                return true
            case .rejected:
                let eitherActive = activeById[pair.debitDraftId] != nil || activeById[pair.creditDraftId] != nil
                let refTime = pair.rejectedAtEpochSeconds ?? pair.createdAtEpochSeconds
                let withinCooldown = pair.rejectedCounterpartyKey != nil &&
                    (nowEpochSeconds - refTime) <= rejectedCounterpartyCooldownSeconds
                return eitherActive || withinCooldown
            case .proposed, .fused:
                return false
            }
        }

        let confirmedDraftIds = Set(preservedPairs.filter { $0.state == .confirmed }.flatMap { [$0.debitDraftId, $0.creditDraftId] })
        let rejectedPairIds = Set(preservedPairs.filter { $0.state == .rejected }.map(\.id))
        let rejectedCounterparties: Set<String> = Set(preservedPairs.compactMap { pair -> String? in
            guard pair.state == .rejected, let key = pair.rejectedCounterpartyKey, !key.isEmpty else { return nil }
            let refTime = pair.rejectedAtEpochSeconds ?? pair.createdAtEpochSeconds
            return (nowEpochSeconds - refTime) <= rejectedCounterpartyCooldownSeconds ? key : nil
        })

        let normalizedSelfNames = Set(selfNames.map(MemoryScope.normalizedKey).filter { !$0.isEmpty })
        let normalizedPersonAliases = Set(personAliases.map(MemoryScope.normalizedKey).filter { !$0.isEmpty })
        let normalizedHistory = Set(normalHistoryCounterparties.map(MemoryScope.normalizedKey).filter { !$0.isEmpty })

        // §28.2.1: eleggibilità singolo lato
        func isBaseEligible(_ d: BankDraftItem) -> Bool {
            guard d.status == .pending || d.status == .incomplete else { return false }
            guard !BankAccountDirectory.isWalletSource(d.sourceId, channel: d.channel) else { return false }
            guard d.awaitsSettlement != true, !d.preauthSuspect else { return false }
            guard d.possibleDuplicateOfId == nil, d.duplicateOfId == nil else { return false }
            guard !walletPairedDraftIds.contains(d.id) else { return false }
            guard d.suggestsOwnTransfer != true else { return false }
            guard !confirmedDraftIds.contains(d.id) else { return false }
            return true
        }

        func isDebitEligible(_ d: BankDraftItem) -> Bool {
            guard isBaseEligible(d), d.direction == .out else { return false }
            switch d.kind {
            case .transferOut, .cardPayment:
                return true
            case .unknown:
                return !normalizedCounterparty(for: d).isEmpty
            default:
                return false
            }
        }

        func isCreditEligible(_ d: BankDraftItem) -> Bool {
            guard isBaseEligible(d), d.direction == .in else { return false }
            switch d.kind {
            case .transferIn, .incomeOther, .topUp:
                return true
            case .unknown:
                return !normalizedCounterparty(for: d).isEmpty
            default:
                return false
            }
        }

        // B1: preserva le coppie promosse manualmente dall'utente (T02 / T05 «Quale di questi?»)
        // finché entrambe le bozze sono ancora attive e idonee; le esclude dagli archi prima di contare l'unicità.
        var userPromotedDraftIds = Set<String>()
        for pair in existingPairs where pair.state == .fused && pair.reason == .userPromoted {
            guard let debit = activeById[pair.debitDraftId],
                  let credit = activeById[pair.creditDraftId],
                  debit.id != credit.id,
                  isDebitEligible(debit),
                  isCreditEligible(credit),
                  !rejectedPairIds.contains(pair.id),
                  !(debit.rejectedPairIds ?? []).contains(pair.id),
                  !(credit.rejectedPairIds ?? []).contains(pair.id),
                  !userPromotedDraftIds.contains(debit.id),
                  !userPromotedDraftIds.contains(credit.id) else { continue }
            let acc1 = resolvedAccounts[debit.id]?.accountId?.lowercased()
            let acc2 = resolvedAccounts[credit.id]?.accountId?.lowercased()
            if let a1 = acc1, let a2 = acc2, a1 == a2 { continue }
            userPromotedDraftIds.insert(debit.id)
            userPromotedDraftIds.insert(credit.id)
            preservedPairs.append(pair)
        }

        let debitCandidates = activeDrafts.filter { d in
            isDebitEligible(d) && !userPromotedDraftIds.contains(d.id)
        }

        let creditCandidates = activeDrafts.filter { d in
            isCreditEligible(d) && !userPromotedDraftIds.contains(d.id)
        }

        // Costruisci tutti gli archi candidati (D1, D2)
        var edges: [CandidateEdge] = []
        for d1 in debitCandidates {
            let src1 = BankAccountDirectory.sourceKey(d1.sourceId)
            let side1 = resolvedAccounts[d1.id]
            let acc1 = side1?.accountId?.lowercased()
            let scope1 = Set((side1?.scopeAccountIds ?? []).map { $0.lowercased() })
            let cp1 = normalizedCounterparty(for: d1)

            for d2 in creditCandidates {
                guard d1.id != d2.id else { continue }
                let pid = pairID(first: d1.id, second: d2.id)
                if rejectedPairIds.contains(pid) { continue }
                if (d1.rejectedPairIds ?? []).contains(pid) || (d2.rejectedPairIds ?? []).contains(pid) { continue }

                // §28.2.2-3: fonti e conti
                let src2 = BankAccountDirectory.sourceKey(d2.sourceId)
                let side2 = resolvedAccounts[d2.id]
                let acc2 = side2?.accountId?.lowercased()
                let scope2 = Set((side2?.scopeAccountIds ?? []).map { $0.lowercased() })

                if let a1 = acc1, let a2 = acc2 {
                    if a1 == a2 { continue }
                } else {
                    if src1 == src2 { continue }
                    if acc1 == nil && scope1.isEmpty { continue }
                    if acc2 == nil && scope2.isEmpty { continue }
                    if let a1 = acc1, acc2 == nil, scope2 == [a1] { continue }
                    if let a2 = acc2, acc1 == nil, scope1 == [a2] { continue }
                    if acc1 == nil, acc2 == nil, scope1.union(scope2).count < 2 { continue }
                }

                // §28.2.4: valuta e importo
                guard d1.currency.caseInsensitiveCompare(d2.currency) == .orderedSame else { continue }
                let sameRef = d1.transferReferenceHash != nil && d1.transferReferenceHash == d2.transferReferenceHash
                let amountMatch: AmountMatch
                if let c1 = d1.amountCents, c1 > 0, let c2 = d2.amountCents, c2 > 0 {
                    if c1 == c2 {
                        amountMatch = .exact
                    } else if d1.hasFeeOrFxMarker == true || d2.hasFeeOrFxMarker == true ||
                              d1.declaredFeeCents != nil || d2.declaredFeeCents != nil {
                        let diff = abs(c1 - c2)
                        let base = max(c1, c2)
                        let tolerance = max(Int64(200), (base * 2) / 100)
                        guard diff <= tolerance, c1 >= c2 else { continue }
                        amountMatch = .approx(feeCents: c1 - c2)
                    } else {
                        continue
                    }
                } else if sameRef {
                    amountMatch = .exact
                } else {
                    continue
                }

                // §28.2.5: finestra temporale
                let isInstant = isInstantDraft(d1) || isInstantDraft(d2)
                guard isWithinTransferWindow(
                    debitEpoch: d1.eventAtEpochSeconds,
                    creditEpoch: d2.eventAtEpochSeconds,
                    isInstant: isInstant
                ) else { continue }

                // §28.3: indizi contrari (bloccano anche T2)
                let cp2 = normalizedCounterparty(for: d2)
                if hasContraryClue(
                    d1: d1, d2: d2, cp1: cp1, cp2: cp2,
                    acc1: acc1, acc2: acc2,
                    selfNames: normalizedSelfNames,
                    personAliases: normalizedPersonAliases,
                    normalHistory: normalizedHistory,
                    rejectedCounterparties: rejectedCounterparties,
                    learnedTransferPairs: learnedTransferPairs
                ) {
                    continue
                }

                edges.append(CandidateEdge(debit: d1, credit: d2, pairId: pid, amountMatch: amountMatch))
            }
        }

        // §28.2.6: unicità (1-a-1) o lista «Quale di questi?» (T05)
        var byDebit: [String: [CandidateEdge]] = [:]
        var byCredit: [String: [CandidateEdge]] = [:]
        for edge in edges {
            byDebit[edge.debit.id, default: []].append(edge)
            byCredit[edge.credit.id, default: []].append(edge)
        }

        var activePairs: [BankTransferPair] = []
        var ambiguousChoices: [BankTransferAmbiguousChoice] = []
        var ambiguousAnchorSeen = Set<String>()

        for edge in edges {
            let debitCount = byDebit[edge.debit.id]?.count ?? 0
            let creditCount = byCredit[edge.credit.id]?.count ?? 0
            guard debitCount == 1 && creditCount == 1 else { continue }

            let acc1 = resolvedAccounts[edge.debit.id]?.accountId?.lowercased()
            let acc2 = resolvedAccounts[edge.credit.id]?.accountId?.lowercased()
            let existing = existingById[edge.pairId]

            let clue = positiveClue(
                d1: edge.debit, d2: edge.credit,
                acc1: acc1, acc2: acc2,
                verifiedLinks: verifiedLinks,
                selfNames: normalizedSelfNames,
                learnedTransferPairs: learnedTransferPairs
            )

            let feeCents: Int64?
            switch edge.amountMatch {
            case .exact: feeCents = nil
            case .approx(let f): feeCents = f
            }

            let tier: BankTransferPairTier
            let state: BankTransferPairState
            let reason: BankTransferPairReason
            let detail: String?

            if case .exact = edge.amountMatch, let clue {
                tier = .fused
                state = .fused
                reason = clue.reason
                detail = clue.detail
            } else if case .approx = edge.amountMatch {
                tier = .suggested
                state = .proposed
                reason = .approxWithFee
                detail = nil
            } else {
                tier = .suggested
                state = .proposed
                reason = .amountAndTime
                detail = nil
            }

            activePairs.append(BankTransferPair(
                id: edge.pairId,
                debitDraftId: edge.debit.id,
                creditDraftId: edge.credit.id,
                tier: tier,
                reason: reason,
                state: state,
                createdAtEpochSeconds: existing?.createdAtEpochSeconds ?? nowEpochSeconds,
                feeCents: feeCents,
                reasonDetail: detail
            ))
        }

        // Raccolta scelte ambigue (T05): lato con >1 candidati
        for (creditId, list) in byCredit where list.count > 1 {
            if ambiguousAnchorSeen.insert(creditId).inserted {
                let sorted = list.sorted {
                    if $0.debit.eventAtEpochSeconds != $1.debit.eventAtEpochSeconds {
                        return $0.debit.eventAtEpochSeconds < $1.debit.eventAtEpochSeconds
                    }
                    return $0.debit.id < $1.debit.id
                }
                ambiguousChoices.append(BankTransferAmbiguousChoice(
                    anchorDraftId: creditId,
                    candidateDraftIds: sorted.map(\.debit.id)
                ))
            }
        }
        for (debitId, list) in byDebit where list.count > 1 {
            if ambiguousAnchorSeen.insert(debitId).inserted {
                let sorted = list.sorted {
                    if $0.credit.eventAtEpochSeconds != $1.credit.eventAtEpochSeconds {
                        return $0.credit.eventAtEpochSeconds < $1.credit.eventAtEpochSeconds
                    }
                    return $0.credit.id < $1.credit.id
                }
                ambiguousChoices.append(BankTransferAmbiguousChoice(
                    anchorDraftId: debitId,
                    candidateDraftIds: sorted.map(\.credit.id)
                ))
            }
        }

        activePairs.sort {
            let t0 = activeById[$0.debitDraftId]?.eventAtEpochSeconds ?? 0
            let t1 = activeById[$1.debitDraftId]?.eventAtEpochSeconds ?? 0
            if t0 != t1 { return t0 > t1 }
            return $0.id < $1.id
        }
        ambiguousChoices.sort { $0.anchorDraftId < $1.anchorDraftId }

        preservedPairs.append(contentsOf: activePairs)
        return BankTransferPairingResult(pairs: preservedPairs, ambiguousChoices: ambiguousChoices)
    }

    /// Suggerimenti su singolo avviso (§28.6): T16 (coppia appresa in memoria) e T25 (regolamento carta di credito).
    static func singleDraftHint(
        for draft: BankDraftItem,
        resolvedAccountId: UUID?,
        activeAccounts: [(id: UUID, name: String, isCreditCard: Bool)],
        learnedTransferPairs: [MemoryTransferPairRecord]
    ) -> BankSingleTransferHint? {
        guard draft.status == .pending || draft.status == .incomplete,
              !BankAccountDirectory.isWalletSource(draft.sourceId, channel: draft.channel),
              draft.suggestsOwnTransfer != true,
              draft.possibleDuplicateOfId == nil else { return nil }

        // §28.6 Regolamento carta di credito: singolo avviso con `evidence.settlement` -> suggerimento T2 verso conto carta
        if draft.accountEvidence?.settlement == true {
            let cards = activeAccounts.filter { $0.isCreditCard && $0.id != resolvedAccountId }
            if cards.count == 1, let card = cards.first {
                return .cardSettlement(creditCardAccountId: card.id)
            }
        }

        // §28.6 / T16: solo avviso uscita + coppia appresa A -> B con la stessa controparte normalizzata
        if draft.direction == .out, let debitId = resolvedAccountId {
            let cp = normalizedCounterparty(for: draft)
            guard !cp.isEmpty else { return nil }
            let activeIds = Set(activeAccounts.map(\.id))
            let debitStr = debitId.uuidString.lowercased()
            if let learned = learnedTransferPairs.first(where: {
                $0.debitAccountId.lowercased() == debitStr &&
                !$0.counterpartyKey.isEmpty &&
                $0.counterpartyKey == cp &&
                UUID(uuidString: $0.creditAccountId).map({ activeIds.contains($0) && $0 != debitId }) == true
            }), let creditUUID = UUID(uuidString: learned.creditAccountId) {
                let label = draft.cleanedMerchant ?? draft.rawMerchant ?? cp
                return .learnedPair(debitAccountId: debitId, creditAccountId: creditUUID, counterpartyLabel: label)
            }
        }

        return nil
    }

    private static func hasContraryClue(
        d1: BankDraftItem,
        d2: BankDraftItem,
        cp1: String,
        cp2: String,
        acc1: String?,
        acc2: String?,
        selfNames: Set<String>,
        personAliases: Set<String>,
        normalHistory: Set<String>,
        rejectedCounterparties: Set<String>,
        learnedTransferPairs: [MemoryTransferPairRecord]
    ) -> Bool {
        let cps = [cp1, cp2].filter { !$0.isEmpty }
        guard !cps.isEmpty else { return false }

        // 1. Alias di una persona delle spese divise (T04)
        for cp in cps where !selfNames.contains(cp) {
            if personAliases.contains(cp) { return true }
        }
        // 2. Coppia rifiutata con la stessa controparte negli ultimi 90 giorni (T24)
        for cp in cps {
            if rejectedCounterparties.contains(cp) { return true }
        }
        // 3. Controparte con storico di spese/entrate normali (salvo selfName, istituto o coppia appresa)
        for cp in cps where !selfNames.contains(cp) {
            guard normalHistory.contains(cp) else { continue }
            let isInstitution = matchesInstitution(counterparty: cp, otherSourceId: d2.sourceId, otherSourceLabel: d2.sourceLabel) ||
                matchesInstitution(counterparty: cp, otherSourceId: d1.sourceId, otherSourceLabel: d1.sourceLabel)
            let isLearned = isLearnedPair(acc1: acc1, acc2: acc2, cp: cp, learnedTransferPairs: learnedTransferPairs)
            if !isInstitution && !isLearned {
                return true
            }
        }
        return false
    }

    private static func positiveClue(
        d1: BankDraftItem,
        d2: BankDraftItem,
        acc1: String?,
        acc2: String?,
        verifiedLinks: [BankAssociationEdge],
        selfNames: Set<String>,
        learnedTransferPairs: [MemoryTransferPairRecord]
    ) -> (reason: BankTransferPairReason, detail: String?)? {
        // 1. Stesso riferimento qualificato TRN/CRO/E2E (T13) — il più forte
        if let ref1 = d1.transferReferenceHash, !ref1.isEmpty, ref1 == d2.transferReferenceHash {
            return (.sameReference, nil)
        }

        let cp1 = normalizedCounterparty(for: d1)
        let cp2 = normalizedCounterparty(for: d2)

        // 2. Controparte = utente stesso (`selfName` o frase «a te stesso/to yourself/own account») (T01)
        if d1.selfTransferPhrase == true || d2.selfTransferPhrase == true ||
            (!cp1.isEmpty && selfNames.contains(cp1)) ||
            (!cp2.isEmpty && selfNames.contains(cp2)) {
            let label = (!cp1.isEmpty && selfNames.contains(cp1)) ? (d1.cleanedMerchant ?? cp1) :
                        ((!cp2.isEmpty && selfNames.contains(cp2)) ? (d2.cleanedMerchant ?? cp2) : nil)
            return (.selfCounterparty, label)
        }

        // 3. Controparte = istituto dell'altro lato (T20, Trade Republic)
        if !cp1.isEmpty && matchesInstitution(counterparty: cp1, otherSourceId: d2.sourceId, otherSourceLabel: d2.sourceLabel) {
            return (.institutionMatch, d2.sourceLabel)
        }
        if !cp2.isEmpty && matchesInstitution(counterparty: cp2, otherSourceId: d1.sourceId, otherSourceLabel: d1.sourceLabel) {
            return (.institutionMatch, d1.sourceLabel)
        }

        // 4. Identificativo controparte corrisponde a collegamento verified del conto dell'altro lato (T23)
        let activeVerified = verifiedLinks.filter { $0.state == .verified && $0.enabled }
        if let a2 = acc2, let cpIds1 = d1.accountEvidence?.counterparty, !cpIds1.isEmpty {
            if cpIds1.contains(where: { cpId in
                activeVerified.contains { $0.accountId.uuidString.lowercased() == a2 && $0.identifier == cpId }
            }) {
                return (.counterpartyIdentifier, nil)
            }
        }
        if let a1 = acc1, let cpIds2 = d2.accountEvidence?.counterparty, !cpIds2.isEmpty {
            if cpIds2.contains(where: { cpId in
                activeVerified.contains { $0.accountId.uuidString.lowercased() == a1 && $0.identifier == cpId }
            }) {
                return (.counterpartyIdentifier, nil)
            }
        }

        // 5. Coppia appresa A -> B con la stessa controparte normalizzata (S9)
        if !cp1.isEmpty && isLearnedPair(acc1: acc1, acc2: acc2, cp: cp1, learnedTransferPairs: learnedTransferPairs) {
            return (.learnedPair, d1.cleanedMerchant ?? cp1)
        }
        if !cp2.isEmpty && isLearnedPair(acc1: acc1, acc2: acc2, cp: cp2, learnedTransferPairs: learnedTransferPairs) {
            return (.learnedPair, d2.cleanedMerchant ?? cp2)
        }

        return nil
    }

    private static func isLearnedPair(
        acc1: String?,
        acc2: String?,
        cp: String,
        learnedTransferPairs: [MemoryTransferPairRecord]
    ) -> Bool {
        guard let a1 = acc1, let a2 = acc2, !cp.isEmpty else { return false }
        return learnedTransferPairs.contains {
            $0.debitAccountId.lowercased() == a1 &&
            $0.creditAccountId.lowercased() == a2 &&
            $0.counterpartyKey == cp
        }
    }

    static func matchesInstitution(counterparty: String, otherSourceId: String, otherSourceLabel: String) -> Bool {
        let cpTokens = significantTokens(counterparty)
        guard !cpTokens.isEmpty else { return false }
        let labelTokens = significantTokens(otherSourceLabel)
        let sourceTokens = significantTokens(otherSourceId)

        if !labelTokens.isEmpty && tokensMatch(brandTokens: labelTokens, in: cpTokens) {
            return true
        }
        if !sourceTokens.isEmpty && tokensMatch(brandTokens: sourceTokens, in: cpTokens) {
            return true
        }
        return false
    }

    private static func significantTokens(_ raw: String) -> [String] {
        let folded = BankTextNormalizer.foldForMatch(raw)
        let cleaned = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        let parts = String(cleaned).split(separator: " ").map(String.init)
        return parts.filter { $0.count >= 3 && !institutionStopWords.contains($0) }
    }

    private static func tokensMatch(brandTokens: [String], in cpTokens: [String]) -> Bool {
        guard !brandTokens.isEmpty else { return false }
        return brandTokens.allSatisfy { brand in
            cpTokens.contains { cp in
                if cp == brand { return true }
                if brand.count >= 5 && cp.count >= 5 && (cp.hasPrefix(brand) || brand.hasPrefix(cp)) { return true }
                if brand.count >= 6 && cp.count >= 6 && editDistanceAtMostOne(brand, cp) { return true }
                return false
            }
        }
    }

    private static func editDistanceAtMostOne(_ a: String, _ b: String) -> Bool {
        let ca = Array(a)
        let cb = Array(b)
        if abs(ca.count - cb.count) > 1 { return false }
        var i = 0, j = 0, edits = 0
        while i < ca.count && j < cb.count {
            if ca[i] == cb[j] {
                i += 1; j += 1
            } else {
                edits += 1
                if edits > 1 { return false }
                if ca.count > cb.count { i += 1 }
                else if cb.count > ca.count { j += 1 }
                else { i += 1; j += 1 }
            }
        }
        if i < ca.count || j < cb.count { edits += 1 }
        return edits <= 1
    }
}
