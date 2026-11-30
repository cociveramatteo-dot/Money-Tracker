import Foundation

// MARK: - Output Types (§4)

nonisolated enum SplitStatus: String, Equatable, Hashable, Sendable {
    case open
    case settled
    case archived
}

nonisolated enum SplitInvalidReason: String, Equatable, Hashable, Sendable {
    case unsupportedFutureVersion
    case missingExpense
    case ineligibleExpense
    case invalidExpenseAmount
    case invalidMode
    case malformedParticipants
    case tooFewParticipants
    case duplicateParticipantId
    case invalidParticipantOwed
    case invalidOwedSum
    case duplicateSplitForExpense
}

nonisolated struct SplitParticipantResult: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let order: Int
    let owed: Decimal
    let received: Decimal       // R_p (applicato utile, 0 <= R_p <= owed)
    let remaining: Decimal      // residuo_p (0 se saldato a mano, altrimenti owed - R_p)
    let forgiven: Decimal       // owed - R_p se saldato a mano, altrimenti 0
    let excess: Decimal         // eccedenza generata dagli incassi in denaro di questa persona
    let settledAt: Date?

    var isSettled: Bool { remaining == 0 }
}

nonisolated struct SplitPaymentOutcome: Equatable, Hashable, Identifiable, Sendable {
    let paymentId: UUID
    let splitId: UUID
    let participantId: UUID?
    let transactionId: UUID?
    let kind: String
    let date: Date
    let createdAt: Date
    let effectiveAmount: Decimal    // e(x): 0 se ignorato
    let applied: Decimal            // quota applicata al credito
    let excess: Decimal             // eccedenza (solo kind == "money"; sempre 0 per "offset")
    let isOtherPayment: Bool        // true se participantId nil o sconosciuto (§4.3, caso 33)

    var id: UUID { paymentId }
    var isEffective: Bool { effectiveAmount > 0 }
}

nonisolated struct SplitResult: Equatable, Hashable, Identifiable, Sendable {
    let splitId: UUID
    let expenseTransactionId: UUID
    let isValid: Bool
    let invalidReason: SplitInvalidReason?

    let status: SplitStatus
    let expenseAmount: Decimal          // A
    let totalOwed: Decimal              // O = Σ owed_p
    let userShare: Decimal              // M = A - O
    let totalReceived: Decimal          // ΣR = Σ_p R_p (money + offset applicati)
    let totalMoneyEffective: Decimal    // Σe_money (incassi in denaro effettivi)
    let totalOffsetApplied: Decimal     // R_off (compensazioni applicate)
    let totalForgiven: Decimal          // F (residuo perdonato con saldato a mano)
    let totalExcess: Decimal            // E (solo eccedenze di incassi in denaro)
    let openCredit: Decimal             // C (0 se Archiviato o Saldato)
    let countedExpense: Decimal         // S = A - ΣR - C

    let participants: [SplitParticipantResult]
    let paymentOutcomes: [SplitPaymentOutcome]

    var id: UUID { splitId }
    var hasExcess: Bool { totalExcess > 0 }
    var isReadOnlyFuture: Bool { invalidReason == .unsupportedFutureVersion }
}

// MARK: - Pure SplitMath Engine (§4, Decimal Only, Zero Double)

nonisolated enum SplitMath {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    /// Cifre decimali della valuta corrente (es. EUR → 2, JPY → 0, KWD → 3; §4, caso 23).
    static func fractionDigits(forCurrencyCode code: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = posixLocale
        return max(0, formatter.maximumFractionDigits)
    }

    /// Unità minima `u = 10^-cifre` della valuta (es. EUR → 0.01, JPY → 1).
    static func minorUnit(forCurrencyCode code: String) -> Decimal {
        minorUnit(scale: fractionDigits(forCurrencyCode: code))
    }

    static func minorUnit(scale: Int) -> Decimal {
        guard scale > 0 else { return 1 }
        return Decimal(sign: .plus, exponent: -scale, significand: 1)
    }

    /// Arrotondamento per difetto al multiplo di `u` (`floor_u`), puro su `Decimal`.
    static func floorToUnit(_ value: Decimal, scale: Int) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .down)
        return output
    }

    /// Calcola le quote dovute in parti uguali (regola A6, §4.1).
    /// Restituisce `(owedByParticipantInSortedOrder, userShare)`.
    static func computeEqualShares(
        expenseAmount: Decimal,
        participantCount: Int,
        includeMe: Bool,
        currencyCode: String = "EUR"
    ) -> (participantShares: [Decimal], userShare: Decimal) {
        let scale = fractionDigits(forCurrencyCode: currencyCode)
        return computeEqualShares(
            expenseAmount: expenseAmount,
            participantCount: participantCount,
            includeMe: includeMe,
            scale: scale
        )
    }

    static func computeEqualShares(
        expenseAmount: Decimal,
        participantCount: Int,
        includeMe: Bool,
        scale: Int
    ) -> (participantShares: [Decimal], userShare: Decimal) {
        let totalParts = participantCount + (includeMe ? 1 : 0)
        guard participantCount >= 1, totalParts >= 2, expenseAmount > 0 else {
            return ([], expenseAmount)
        }
        let n = Decimal(totalParts)
        let q = floorToUnit(expenseAmount / n, scale: scale)
        let remainder = expenseAmount - q * n

        if includeMe {
            let shares = Array(repeating: q, count: participantCount)
            let userShare = q + remainder
            return (shares, userShare)
        } else {
            // Regola A6 con utente escluso (!includeMe):
            // i centesimi/unità intere di resto vanno ai primi `extraCount` partecipanti in `order`.
            // Se `expenseAmount` non è un multiplo esatto di `u` (es. cambio valuta o dato da sync),
            // la frazione sotto l'unità minima (`< u`) resta su `userShare` (M = A - Σ owed_p),
            // così ogni quota partecipante è un multiplo esatto di `u` e Σ owed_p + M == A resta esatto.
            let u = minorUnit(scale: scale)
            let extraUnits = floorToUnit(remainder / u, scale: 0)
            let extraCount = max(0, min(participantCount, NSDecimalNumber(decimal: extraUnits).intValue))
            var shares: [Decimal] = []
            shares.reserveCapacity(participantCount)
            for idx in 0..<participantCount {
                shares.append(idx < extraCount ? (q + u) : q)
            }
            let totalOwed = shares.reduce(Decimal(0), +)
            return (shares, expenseAmount - totalOwed)
        }
    }

    /// Valuta un singolo split dato il dizionario dei movimenti e gli incassi collegati (§4.1–§4.5).
    static func evaluate(
        split: SplitSnapshot,
        payments: [SplitPaymentSnapshot],
        transactionsById: [UUID: SplitTxSnapshot],
        currencyCode: String = "EUR",
        isDuplicateForExpense: Bool = false
    ) -> SplitResult {
        let scale = fractionDigits(forCurrencyCode: currencyCode)
        return evaluate(
            split: split,
            payments: payments,
            transactionsById: transactionsById,
            scale: scale,
            isDuplicateForExpense: isDuplicateForExpense
        )
    }

    static func evaluate(
        split: SplitSnapshot,
        payments: [SplitPaymentSnapshot],
        transactionsById: [UUID: SplitTxSnapshot],
        scale: Int,
        isDuplicateForExpense: Bool = false
    ) -> SplitResult {
        var usedMoneyTransactionIds: Set<UUID> = []
        return evaluate(
            split: split,
            payments: payments,
            transactionsById: transactionsById,
            scale: scale,
            isDuplicateForExpense: isDuplicateForExpense,
            usedMoneyTransactionIds: &usedMoneyTransactionIds
        )
    }

    static func evaluate(
        split: SplitSnapshot,
        payments: [SplitPaymentSnapshot],
        transactionsById: [UUID: SplitTxSnapshot],
        scale: Int,
        isDuplicateForExpense: Bool = false,
        usedMoneyTransactionIds: inout Set<UUID>
    ) -> SplitResult {
        // A14: compatibilità in avanti (schemaVersion > 1 o direction sconosciuta → sola lettura, ignorato)
        if split.schemaVersion > SplitLimits.supportedSchemaVersion
            || split.schemaVersion < 1
            || split.direction != SplitLimits.creditDirection {
            return invalidResult(for: split, reason: .unsupportedFutureVersion)
        }

        // Caso 51: secondo split sulla stessa spesa
        if isDuplicateForExpense {
            return invalidResult(for: split, reason: .duplicateSplitForExpense)
        }

        // §4.2: spesa esistente ed eleggibile (A11)
        guard let expense = transactionsById[split.expenseTransactionId] else {
            return invalidResult(for: split, reason: .missingExpense)
        }
        guard expense.type == "Uscita",
              !expense.isTransfer,
              expense.templateId.isEmpty,
              expense.recurringFrequency.isEmpty else {
            return invalidResult(for: split, reason: .ineligibleExpense, expenseAmount: expense.amount)
        }
        let totalAmount = expense.amount
        guard !totalAmount.isNaN, totalAmount > 0, totalAmount <= SplitLimits.maxAmount else {
            return invalidResult(for: split, reason: .invalidExpenseAmount, expenseAmount: totalAmount)
        }

        guard split.mode == SplitLimits.modeEqual || split.mode == SplitLimits.modeCustom else {
            return invalidResult(for: split, reason: .invalidMode, expenseAmount: totalAmount)
        }

        // Decodifica tollerante dei partecipanti (§13)
        guard let decodedParticipants = SplitParticipantCodec.decode(split.participantsJSON) else {
            return invalidResult(for: split, reason: .malformedParticipants, expenseAmount: totalAmount)
        }

        let sortedParticipants = decodedParticipants.sorted { lhs, rhs in
            if lhs.order != rhs.order { return lhs.order < rhs.order }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        let totalParts = sortedParticipants.count + (split.includeMe ? 1 : 0)
        guard sortedParticipants.count >= 1,
              sortedParticipants.count <= SplitLimits.maxParticipants,
              totalParts >= 2 else {
            return invalidResult(for: split, reason: .tooFewParticipants, expenseAmount: totalAmount)
        }

        var seenParticipantIds: Set<UUID> = []
        for p in sortedParticipants {
            guard seenParticipantIds.insert(p.id).inserted else {
                return invalidResult(for: split, reason: .duplicateParticipantId, expenseAmount: totalAmount)
            }
        }

        // §4.1: calcolo del dovuto O e della quota utente M
        var owedByIndex: [Decimal] = []
        owedByIndex.reserveCapacity(sortedParticipants.count)

        if split.mode == SplitLimits.modeEqual {
            let (shares, _) = computeEqualShares(
                expenseAmount: totalAmount,
                participantCount: sortedParticipants.count,
                includeMe: split.includeMe,
                scale: scale
            )
            owedByIndex = shares
        } else {
            for p in sortedParticipants {
                guard let owed = p.owed,
                      !owed.isNaN,
                      owed >= 0,
                      owed <= SplitLimits.maxAmount else {
                    return invalidResult(for: split, reason: .invalidParticipantOwed, expenseAmount: totalAmount)
                }
                owedByIndex.append(owed)
            }
        }

        let totalOwed = owedByIndex.reduce(Decimal(0), +)
        guard totalOwed > 0, totalOwed <= totalAmount else {
            return invalidResult(for: split, reason: .invalidOwedSum, expenseAmount: totalAmount)
        }
        let userShare = totalAmount - totalOwed

        // §4.3: ordinamento stabile degli incassi (date, createdAt, id) + dedup per id (I8)
        let sortedPayments = deduplicateAndSortPayments(payments.filter { $0.splitId == split.id })
        let participantIndexById = Dictionary(
            uniqueKeysWithValues: sortedParticipants.enumerated().map { ($0.element.id, $0.offset) }
        )

        var receivedByIndex = Array(repeating: Decimal(0), count: sortedParticipants.count)
        var excessByIndex = Array(repeating: Decimal(0), count: sortedParticipants.count)

        var totalMoneyEffective: Decimal = 0
        var totalOffsetApplied: Decimal = 0
        var totalExcess: Decimal = 0

        var targetedPayments: [(SplitPaymentSnapshot, Int)] = []
        var otherPayments: [SplitPaymentSnapshot] = []

        for payment in sortedPayments {
            if let pid = payment.participantId, let pIdx = participantIndexById[pid] {
                targetedPayments.append((payment, pIdx))
            } else {
                otherPayments.append(payment)
            }
        }

        var outcomeByPaymentId: [UUID: SplitPaymentOutcome] = [:]
        outcomeByPaymentId.reserveCapacity(sortedPayments.count)

        // Fase 1: incassi intestati a una persona specifica (in ordine stabile)
        for (payment, pIdx) in targetedPayments {
            let eff = effectiveAmount(
                of: payment,
                transactionsById: transactionsById,
                usedMoneyTransactionIds: &usedMoneyTransactionIds
            )
            if eff <= 0 {
                outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                    paymentId: payment.id,
                    splitId: split.id,
                    participantId: payment.participantId,
                    transactionId: payment.transactionId,
                    kind: payment.kind,
                    date: payment.date,
                    createdAt: payment.createdAt,
                    effectiveAmount: 0,
                    applied: 0,
                    excess: 0,
                    isOtherPayment: false
                )
                continue
            }

            let room = max(Decimal(0), owedByIndex[pIdx] - receivedByIndex[pIdx])
            let applied = min(eff, room)
            receivedByIndex[pIdx] += applied

            let excess: Decimal
            if payment.kind == SplitLimits.paymentKindMoney {
                totalMoneyEffective += eff
                excess = eff - applied
                excessByIndex[pIdx] += excess
                totalExcess += excess
            } else {
                // Compensazioni: mai eccedenza (§4.3)
                totalOffsetApplied += applied
                excess = 0
            }

            outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                paymentId: payment.id,
                splitId: split.id,
                participantId: payment.participantId,
                transactionId: payment.transactionId,
                kind: payment.kind,
                date: payment.date,
                createdAt: payment.createdAt,
                effectiveAmount: eff,
                applied: applied,
                excess: excess,
                isOtherPayment: false
            )
        }

        // Fase 2: «Altri incassi» (participantId nil o sconosciuto, §4.3, caso 33)
        // Applicati al residuo delle persone NON saldate a mano, in ordine di `order`.
        for payment in otherPayments {
            let eff = effectiveAmount(
                of: payment,
                transactionsById: transactionsById,
                usedMoneyTransactionIds: &usedMoneyTransactionIds
            )
            if eff <= 0 {
                outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                    paymentId: payment.id,
                    splitId: split.id,
                    participantId: payment.participantId,
                    transactionId: payment.transactionId,
                    kind: payment.kind,
                    date: payment.date,
                    createdAt: payment.createdAt,
                    effectiveAmount: 0,
                    applied: 0,
                    excess: 0,
                    isOtherPayment: true
                )
                continue
            }

            var remainingToApply = eff
            var appliedTotal: Decimal = 0
            for idx in sortedParticipants.indices {
                if remainingToApply <= 0 { break }
                guard sortedParticipants[idx].settledAt == nil else { continue }
                let room = max(Decimal(0), owedByIndex[idx] - receivedByIndex[idx])
                if room <= 0 { continue }
                let take = min(remainingToApply, room)
                receivedByIndex[idx] += take
                appliedTotal += take
                remainingToApply -= take
            }

            let excess: Decimal
            if payment.kind == SplitLimits.paymentKindMoney {
                totalMoneyEffective += eff
                excess = eff - appliedTotal
                totalExcess += excess
            } else {
                totalOffsetApplied += appliedTotal
                excess = 0
            }

            outcomeByPaymentId[payment.id] = SplitPaymentOutcome(
                paymentId: payment.id,
                splitId: split.id,
                participantId: payment.participantId,
                transactionId: payment.transactionId,
                kind: payment.kind,
                date: payment.date,
                createdAt: payment.createdAt,
                effectiveAmount: eff,
                applied: appliedTotal,
                excess: excess,
                isOtherPayment: true
            )
        }

        // §4.4: risultati per persona, stato, credito aperto C, spesa contata S
        var participantResults: [SplitParticipantResult] = []
        participantResults.reserveCapacity(sortedParticipants.count)

        var totalReceived: Decimal = 0
        var totalForgiven: Decimal = 0
        var sumRemaining: Decimal = 0

        for idx in sortedParticipants.indices {
            let p = sortedParticipants[idx]
            let owed = owedByIndex[idx]
            let received = receivedByIndex[idx]
            let remaining: Decimal
            let forgiven: Decimal
            if p.settledAt != nil {
                remaining = 0
                forgiven = owed - received
            } else {
                remaining = owed - received
                forgiven = 0
            }
            totalReceived += received
            totalForgiven += forgiven
            sumRemaining += remaining

            participantResults.append(SplitParticipantResult(
                id: p.id,
                name: p.name,
                order: p.order,
                owed: owed,
                received: received,
                remaining: remaining,
                forgiven: forgiven,
                excess: excessByIndex[idx],
                settledAt: p.settledAt
            ))
        }

        let status: SplitStatus
        let openCredit: Decimal
        if split.archivedAt != nil {
            status = .archived
            openCredit = 0
        } else if sumRemaining == 0 {
            status = .settled
            openCredit = 0
        } else {
            status = .open
            openCredit = sumRemaining // == totalOwed - totalReceived - totalForgiven
        }

        // §4.5: S = A - ΣR - C in ogni stato
        let countedExpense = totalAmount - totalReceived - openCredit
        let orderedOutcomes = sortedPayments.compactMap { outcomeByPaymentId[$0.id] }

        return SplitResult(
            splitId: split.id,
            expenseTransactionId: split.expenseTransactionId,
            isValid: true,
            invalidReason: nil,
            status: status,
            expenseAmount: totalAmount,
            totalOwed: totalOwed,
            userShare: userShare,
            totalReceived: totalReceived,
            totalMoneyEffective: totalMoneyEffective,
            totalOffsetApplied: totalOffsetApplied,
            totalForgiven: totalForgiven,
            totalExcess: totalExcess,
            openCredit: openCredit,
            countedExpense: countedExpense,
            participants: participantResults,
            paymentOutcomes: orderedOutcomes
        )
    }

    // MARK: - Internal Helpers

    private static func deduplicateAndSortPayments(_ payments: [SplitPaymentSnapshot]) -> [SplitPaymentSnapshot] {
        let sorted = payments.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        var seen: Set<UUID> = []
        var unique: [SplitPaymentSnapshot] = []
        unique.reserveCapacity(sorted.count)
        for p in sorted where seen.insert(p.id).inserted {
            unique.append(p)
        }
        return unique
    }

    private static func effectiveAmount(
        of payment: SplitPaymentSnapshot,
        transactionsById: [UUID: SplitTxSnapshot],
        usedMoneyTransactionIds: inout Set<UUID>
    ) -> Decimal {
        switch payment.kind {
        case SplitLimits.paymentKindOffset:
            guard !payment.amount.isNaN,
                  payment.amount > 0,
                  payment.amount <= SplitLimits.maxAmount else {
                return 0
            }
            return payment.amount

        case SplitLimits.paymentKindMoney:
            guard let txId = payment.transactionId,
                  let tx = transactionsById[txId],
                  tx.type == "Entrata",
                  tx.isDone,
                  !tx.isTransfer,
                  !tx.amount.isNaN,
                  tx.amount > 0,
                  tx.amount <= SplitLimits.maxAmount else {
                return 0
            }
            guard usedMoneyTransactionIds.insert(txId).inserted else {
                return 0
            }
            return tx.amount

        default:
            return 0
        }
    }

    private static func invalidResult(
        for split: SplitSnapshot,
        reason: SplitInvalidReason,
        expenseAmount: Decimal = 0
    ) -> SplitResult {
        SplitResult(
            splitId: split.id,
            expenseTransactionId: split.expenseTransactionId,
            isValid: false,
            invalidReason: reason,
            status: split.archivedAt != nil ? .archived : .open,
            expenseAmount: expenseAmount,
            totalOwed: 0,
            userShare: expenseAmount,
            totalReceived: 0,
            totalMoneyEffective: 0,
            totalOffsetApplied: 0,
            totalForgiven: 0,
            totalExcess: 0,
            openCredit: 0,
            countedExpense: expenseAmount,
            participants: [],
            paymentOutcomes: []
        )
    }
}
