import Foundation
import Testing
@testable import MoneyTracker

@Suite("SplitMath & SplitIndex — vettori §4, mockup S-80m e invarianti I2–I4, I7, I9")
struct SplitMathTests {
    private static let vectorsURL: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/split-vectors.json")

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func dec(_ s: String) throws -> Decimal {
        try #require(Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")))
    }

    private func iso(_ s: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: s))
    }

    // MARK: - Shared Vectors Fixture Decoder

    private struct VectorFile: Decodable {
        let version: Int
        let vectors: [VectorCase]
    }

    private struct VectorCase: Decodable {
        let id: String
        let currencyCode: String
        let projectionDay: String?
        let includedAccountIds: [String]?
        let transactions: [VectorTx]
        let splits: [VectorSplit]
        let payments: [VectorPayment]
        let expected: VectorExpected
    }

    private struct VectorTx: Decodable {
        let id: String
        let amount: String
        let type: String
        let date: String
        let isDone: Bool
        let isTransfer: Bool
        let templateId: String
        let recurringFrequency: String
        let accountId: String?
    }

    private struct VectorSplit: Decodable {
        let id: String
        let expenseTransactionId: String
        let direction: String
        let schemaVersion: Int
        let mode: String
        let includeMe: Bool
        let participantsJSON: String
        let archivedAt: String?
        let createdAt: String
    }

    private struct VectorPayment: Decodable {
        let id: String
        let splitId: String
        let participantId: String?
        let kind: String
        let amount: String
        let transactionId: String?
        let date: String
        let createdAt: String
    }

    private struct VectorExpected: Decodable {
        let openCredits: String?
        let splits: [String: ExpectedSplit]
        let statsAmounts: [String: String]?
    }

    private struct ExpectedSplit: Decodable {
        let isValid: Bool
        let invalidReason: String?
        let status: String?
        let totalOwed: String?
        let userShare: String?
        let totalReceived: String?
        let totalMoneyEffective: String?
        let totalOffsetApplied: String?
        let totalForgiven: String?
        let totalExcess: String?
        let openCredit: String?
        let countedExpense: String?
        let participants: [String: ExpectedParticipant]?
    }

    private struct ExpectedParticipant: Decodable {
        let owed: String
        let received: String
        let remaining: String
    }

    // MARK: - 1. All Shared Vectors (≥ 25)

    @Test func executesAllSharedSplitVectors() throws {
        let data = try Data(contentsOf: Self.vectorsURL)
        let decoded = try JSONDecoder().decode(VectorFile.self, from: data)
        #expect(decoded.version == 1)
        #expect(decoded.vectors.count >= 30)

        for vector in decoded.vectors {
            let txs: [SplitTxSnapshot] = try vector.transactions.map { t in
                SplitTxSnapshot(
                    id: try #require(UUID(uuidString: t.id)),
                    amount: try dec(t.amount),
                    type: t.type,
                    date: try iso(t.date),
                    isDone: t.isDone,
                    isTransfer: t.isTransfer,
                    templateId: t.templateId,
                    recurringFrequency: t.recurringFrequency,
                    accountId: t.accountId.flatMap(UUID.init(uuidString:))
                )
            }
            let splits: [SplitSnapshot] = try vector.splits.map { s in
                SplitSnapshot(
                    id: try #require(UUID(uuidString: s.id)),
                    expenseTransactionId: try #require(UUID(uuidString: s.expenseTransactionId)),
                    direction: s.direction,
                    schemaVersion: s.schemaVersion,
                    mode: s.mode,
                    includeMe: s.includeMe,
                    participantsJSON: s.participantsJSON,
                    archivedAt: try s.archivedAt.map(iso),
                    createdAt: try iso(s.createdAt)
                )
            }
            let payments: [SplitPaymentSnapshot] = try vector.payments.map { p in
                SplitPaymentSnapshot(
                    id: try #require(UUID(uuidString: p.id)),
                    splitId: try #require(UUID(uuidString: p.splitId)),
                    participantId: p.participantId.flatMap(UUID.init(uuidString:)),
                    kind: p.kind,
                    amount: try dec(p.amount),
                    transactionId: p.transactionId.flatMap(UUID.init(uuidString:)),
                    date: try iso(p.date),
                    createdAt: try iso(p.createdAt)
                )
            }

            let index = SplitIndex.build(
                splits: splits,
                payments: payments,
                transactions: txs,
                currencyCode: vector.currencyCode
            )

            let splitById = Dictionary(uniqueKeysWithValues: splits.map { ($0.id, $0) })
            let scale = SplitMath.fractionDigits(forCurrencyCode: vector.currencyCode)

            for (splitIdStr, exp) in vector.expected.splits {
                let splitId = try #require(UUID(uuidString: splitIdStr))
                let res = try #require(index.result(for: splitId), "Missing result for \(vector.id) / \(splitIdStr)")
                #expect(res.isValid == exp.isValid, "[\(vector.id)] isValid mismatch")
                if let expReason = exp.invalidReason {
                    #expect(res.invalidReason?.rawValue == expReason, "[\(vector.id)] invalidReason mismatch")
                }
                if let expStatus = exp.status {
                    #expect(res.status.rawValue == expStatus, "[\(vector.id)] status mismatch")
                }
                if let v = exp.totalOwed { #expect(res.totalOwed == (try dec(v)), "[\(vector.id)] totalOwed") }
                if let v = exp.userShare { #expect(res.userShare == (try dec(v)), "[\(vector.id)] userShare") }
                if let v = exp.totalReceived { #expect(res.totalReceived == (try dec(v)), "[\(vector.id)] totalReceived") }
                if let v = exp.totalMoneyEffective { #expect(res.totalMoneyEffective == (try dec(v)), "[\(vector.id)] totalMoneyEffective") }
                if let v = exp.totalOffsetApplied { #expect(res.totalOffsetApplied == (try dec(v)), "[\(vector.id)] totalOffsetApplied") }
                if let v = exp.totalForgiven { #expect(res.totalForgiven == (try dec(v)), "[\(vector.id)] totalForgiven") }
                if let v = exp.totalExcess { #expect(res.totalExcess == (try dec(v)), "[\(vector.id)] totalExcess") }
                if let v = exp.openCredit { #expect(res.openCredit == (try dec(v)), "[\(vector.id)] openCredit") }
                if let v = exp.countedExpense { #expect(res.countedExpense == (try dec(v)), "[\(vector.id)] countedExpense") }

                if let expParts = exp.participants {
                    let byId = Dictionary(uniqueKeysWithValues: res.participants.map { ($0.id.uuidString, $0) })
                    for (pidStr, ep) in expParts {
                        let actual = try #require(byId[pidStr], "[\(vector.id)] missing participant \(pidStr)")
                        #expect(actual.owed == (try dec(ep.owed)), "[\(vector.id)] owed \(pidStr)")
                        #expect(actual.received == (try dec(ep.received)), "[\(vector.id)] received \(pidStr)")
                        #expect(actual.remaining == (try dec(ep.remaining)), "[\(vector.id)] remaining \(pidStr)")
                    }
                }

                // Always verify I2, I3 & I4 on every valid vector result
                if res.isValid, let snap = splitById[splitId] {
                    assertInvariantsI2I3I4(result: res, split: snap, scale: scale, label: vector.id)
                }
            }

            if let expStats = vector.expected.statsAmounts {
                let txById = Dictionary(uniqueKeysWithValues: txs.map { ($0.id.uuidString, $0) })
                for (txIdStr, expAmt) in expStats {
                    let tx = try #require(txById[txIdStr], "[\(vector.id)] missing tx \(txIdStr)")
                    #expect(index.statsAmount(of: tx) == (try dec(expAmt)), "[\(vector.id)] statsAmount \(txIdStr)")
                }
            }

            if let expOpen = vector.expected.openCredits,
               let projDayStr = vector.projectionDay,
               let accStrs = vector.includedAccountIds {
                let includedIds = Set(accStrs.compactMap(UUID.init(uuidString:)))
                let actualOpen = index.openCredits(
                    includedAccountIds: includedIds,
                    projectionDay: try iso(projDayStr),
                    calendar: Self.utcCalendar
                )
                #expect(actualOpen == (try dec(expOpen)), "[\(vector.id)] openCredits")
            }
        }
    }

    // MARK: - 2. Exact Match with Approved S-80m Mockup Numbers

    @Test func matchesApprovedS80mMockupNumbersExactly() throws {
        let accMain = UUID()
        let accRevolut = UUID()
        let day = try iso("2026-11-29T00:00:00Z")

        // 1. Cena pizzeria 80,00 € / 3 (Marco 26,66 € + Anna 26,66 € + tu 26,68 €); Marco rimborsa 30,00 € su Revolut
        let txCena = SplitTxSnapshot(id: UUID(), amount: try dec("80.00"), type: "Uscita", date: try iso("2026-11-28T20:00:00Z"), accountId: accMain)
        let txReimbMarco = SplitTxSnapshot(id: UUID(), amount: try dec("30.00"), type: "Entrata", date: try iso("2026-11-28T21:00:00Z"), accountId: accRevolut)
        let pMarco1 = SplitParticipantSnapshot(id: UUID(), name: "Marco", order: 0)
        let pAnna1 = SplitParticipantSnapshot(id: UUID(), name: "Anna", order: 1)
        let splitCena = SplitSnapshot(id: UUID(), expenseTransactionId: txCena.id, mode: "equal", includeMe: true, participantsJSON: SplitParticipantCodec.encode([pMarco1, pAnna1]))
        let payMarco = SplitPaymentSnapshot(id: UUID(), splitId: splitCena.id, participantId: pMarco1.id, kind: "money", amount: try dec("30.00"), transactionId: txReimbMarco.id, date: txReimbMarco.date)

        // 2. Biglietti concerto 40,00 € / 2 (Anna 20,00 €, tu 20,00 €)
        let txConcerto = SplitTxSnapshot(id: UUID(), amount: try dec("40.00"), type: "Uscita", date: try iso("2026-11-24T12:00:00Z"), accountId: accMain)
        let pAnna2 = SplitParticipantSnapshot(id: UUID(), name: " anna ", order: 0) // verifies normalization
        let splitConcerto = SplitSnapshot(id: UUID(), expenseTransactionId: txConcerto.id, mode: "equal", includeMe: true, participantsJSON: SplitParticipantCodec.encode([pAnna2]))

        // 3. Regalo Leo 75,00 € / 3 (Luca 25,00 €, Sara 25,00 € già pagati, tu 25,00 €)
        let txRegalo = SplitTxSnapshot(id: UUID(), amount: try dec("75.00"), type: "Uscita", date: try iso("2026-11-18T12:00:00Z"), accountId: accMain)
        let txReimbSara = SplitTxSnapshot(id: UUID(), amount: try dec("25.00"), type: "Entrata", date: try iso("2026-11-19T12:00:00Z"), accountId: accMain)
        let pLuca = SplitParticipantSnapshot(id: UUID(), name: "Luca", order: 0)
        let pSara = SplitParticipantSnapshot(id: UUID(), name: "Sara", order: 1)
        let splitRegalo = SplitSnapshot(id: UUID(), expenseTransactionId: txRegalo.id, mode: "equal", includeMe: true, participantsJSON: SplitParticipantCodec.encode([pLuca, pSara]))
        let paySara = SplitPaymentSnapshot(id: UUID(), splitId: splitRegalo.id, participantId: pSara.id, kind: "money", amount: try dec("25.00"), transactionId: txReimbSara.id, date: txReimbSara.date)

        // 4. Spesa supermercato 30,00 € / 2 (Persona 1 senza nome 15,00 €, tu 15,00 €)
        let txSpesa = SplitTxSnapshot(id: UUID(), amount: try dec("30.00"), type: "Uscita", date: try iso("2026-11-15T12:00:00Z"), accountId: accMain)
        let pUnnamed = SplitParticipantSnapshot(id: UUID(), name: "", order: 0)
        let splitSpesa = SplitSnapshot(id: UUID(), expenseTransactionId: txSpesa.id, mode: "equal", includeMe: true, participantsJSON: SplitParticipantCodec.encode([pUnnamed]))

        let index = SplitIndex.build(
            splits: [splitCena, splitConcerto, splitRegalo, splitSpesa],
            payments: [payMarco, paySara],
            transactions: [txCena, txReimbMarco, txConcerto, txRegalo, txReimbSara, txSpesa],
            currencyCode: "EUR"
        )

        // Verifica numeri esatti dei mockup 04–10
        let resCena = try #require(index.result(for: splitCena.id))
        #expect(resCena.totalOwed == (try dec("53.32")))
        #expect(resCena.userShare == (try dec("26.68")))
        #expect(resCena.totalReceived == (try dec("26.66")))
        #expect(resCena.totalExcess == (try dec("3.34")))
        #expect(resCena.openCredit == (try dec("26.66")))
        #expect(index.statsAmount(of: txCena) == (try dec("26.68")))
        #expect(index.statsAmount(of: txReimbMarco) == (try dec("3.34")))
        #expect(index.statsAmount(of: txReimbSara) == 0)

        // Totale Home hero & Da recuperare & Filtro = 26,66 + 20,00 + 25,00 + 15,00 = 86,66 €
        let openTotal = index.openCredits(includedAccountIds: [accMain, accRevolut], projectionDay: day, calendar: Self.utcCalendar)
        #expect(openTotal == (try dec("86.66")))

        // Riepilogo per persona (mockup 09): Anna 46,66 € (2 spese), Luca 25,00 € (1 spesa), senza nome 15,00 €
        let summaries = index.personSummaries()
        #expect(summaries.count == 3)
        #expect(summaries[0].displayName == "Anna")
        #expect(summaries[0].totalRemaining == (try dec("46.66")))
        #expect(summaries[0].items.count == 2)
        #expect(summaries[1].displayName == "Luca")
        #expect(summaries[1].totalRemaining == (try dec("25.00")))
        #expect(summaries[1].items.count == 1)
        #expect(summaries[2].isNamed == false)
        #expect(summaries[2].totalRemaining == (try dec("15.00")))
    }

    // MARK: - 3. Codec & Zero-Split Invariant (I5)

    @Test func participantCodecRoundTripsDecimalsAndRejectsBrokenOrOversizedPayload() throws {
        let p1 = SplitParticipantSnapshot(id: UUID(), name: "Marco", owed: try dec("123456789.12"), settledAt: try iso("2026-11-29T10:00:00Z"), order: 0)
        let p2 = SplitParticipantSnapshot(id: UUID(), name: "Anna", owed: try dec("0.1"), settledAt: nil, order: 1)
        let encoded = SplitParticipantCodec.encode([p1, p2])
        let decoded = try #require(SplitParticipantCodec.decode(encoded))
        #expect(decoded == [p1, p2])

        #expect(SplitParticipantCodec.decode("{not-an-array}") == nil)
        #expect(SplitParticipantCodec.decode("[{\"id\":\"bad\"}]") == nil)
        let huge = "[" + String(repeating: " ", count: SplitLimits.maxParticipantsJSONBytes + 10) + "]"
        #expect(SplitParticipantCodec.decode(huge) == nil)
    }

    @Test func accepts50ParticipantsAndRejects51() throws {
        let txId = UUID()
        let tx = SplitTxSnapshot(
            id: txId,
            amount: try dec("100.00"),
            type: "Uscita",
            date: try iso("2026-11-28T12:00:00Z"),
            accountId: UUID()
        )

        let fifty = (0..<50).map { idx in
            SplitParticipantSnapshot(id: UUID(), name: "P\(idx + 1)", order: idx)
        }
        let encoded50 = SplitParticipantCodec.encode(fifty)
        let decoded50 = try #require(SplitParticipantCodec.decode(encoded50))
        #expect(decoded50.count == 50)

        let split50 = SplitSnapshot(
            id: UUID(),
            expenseTransactionId: txId,
            mode: SplitLimits.modeEqual,
            includeMe: false,
            participantsJSON: encoded50,
            createdAt: tx.date
        )
        let res50 = SplitMath.evaluate(split: split50, payments: [], transactionsById: [txId: tx], currencyCode: "EUR")
        #expect(res50.isValid == true)
        #expect(res50.participants.count == 50)
        #expect(res50.totalOwed == (try dec("100.00")))
        #expect(res50.userShare == 0)
        #expect(res50.participants.allSatisfy { $0.owed == (try? dec("2.00")) })
        assertInvariantsI2I3I4(result: res50, split: split50, scale: 2, label: "50-participants")

        let fiftyOne = (0..<51).map { idx in
            SplitParticipantSnapshot(id: UUID(), name: "P\(idx + 1)", order: idx)
        }
        let encoded51 = SplitParticipantCodec.encode(fiftyOne)
        #expect(SplitParticipantCodec.decode(encoded51) == nil)

        let split51 = SplitSnapshot(
            id: UUID(),
            expenseTransactionId: txId,
            mode: SplitLimits.modeEqual,
            includeMe: false,
            participantsJSON: encoded51,
            createdAt: tx.date
        )
        let res51 = SplitMath.evaluate(split: split51, payments: [], transactionsById: [txId: tx], currencyCode: "EUR")
        #expect(res51.isValid == false)
        #expect(res51.invalidReason == .malformedParticipants)
    }

    @Test func zeroSplitsPreservesOriginalAmounts() throws {
        let tx = SplitTxSnapshot(id: UUID(), amount: try dec("42.50"), type: "Uscita", date: try iso("2026-11-28T12:00:00Z"), accountId: UUID())
        let index = SplitIndex.build(splits: [], payments: [], transactions: [tx], currencyCode: "EUR")
        #expect(index == .empty)
        #expect(index.statsAmount(of: tx) == tx.amount)
        #expect(index.isSplitExpense(tx.id) == false)
        #expect(index.isReimbursement(tx.id) == false)
    }

    // MARK: - 4. Property Tests — 1000 Fixed-Seed Cases (I2, I3, I4, I7, I9)

    @Test func propertyTests1000CasesVerifyInvariantsI2I3I4I7I9() {
        var rng = SplitMix64(seed: 0x5EED_80A0_2026_1129)
        let scales = [2, 2, 2, 0, 3] // EUR, JPY, KWD
        let baseEpoch: TimeInterval = 1_760_000_000

        for caseIdx in 0..<1000 {
            let scale = scales[Int(rng.next() % UInt64(scales.count))]
            let unit = SplitMath.minorUnit(scale: scale)

            let includeMe = (rng.next() & 1) == 0
            let mode = (rng.next() & 1) == 0 ? SplitLimits.modeEqual : SplitLimits.modeCustom
            let minP = includeMe ? 1 : 2
            let pCount = minP + Int(rng.next() % 7) // 1..8 participants

            // Pick a quantized positive expense amount A >= totalParts * unit so equal splits have O > 0
            let totalParts = pCount + (includeMe ? 1 : 0)
            let minorCount = UInt64(totalParts) + (rng.next() % 200_000)
            let expenseAmount = Decimal(minorCount) * unit

            let accId = rng.nextUUID()
            let expenseId = rng.nextUUID()
            let expenseTx = SplitTxSnapshot(
                id: expenseId,
                amount: expenseAmount,
                type: "Uscita",
                date: Date(timeIntervalSince1970: baseEpoch + Double(rng.next() % 86400 * 10)),
                isDone: true,
                accountId: accId
            )

            // Build participants
            var participants: [SplitParticipantSnapshot] = []
            if mode == SplitLimits.modeEqual {
                for order in 0..<pCount {
                    let settled: Date? = (rng.next() % 5 == 0)
                        ? Date(timeIntervalSince1970: baseEpoch + 5000 + Double(order))
                        : nil
                    participants.append(SplitParticipantSnapshot(
                        id: rng.nextUUID(),
                        name: (rng.next() % 4 == 0) ? "" : "P\(order)",
                        owed: nil,
                        settledAt: settled,
                        order: order
                    ))
                }
            } else {
                // Custom: distribute between 1 unit and expenseAmount across participants so 0 < O <= A
                var budgetMinor = minorCount
                var assigned: [UInt64] = Array(repeating: 0, count: pCount)
                let firstShare = 1 + (rng.next() % budgetMinor)
                assigned[0] = firstShare
                budgetMinor -= firstShare
                for i in 1..<pCount {
                    if budgetMinor == 0 { break }
                    let share = rng.next() % (budgetMinor + 1)
                    assigned[i] = share
                    budgetMinor -= share
                }
                for order in 0..<pCount {
                    let settled: Date? = (rng.next() % 5 == 0)
                        ? Date(timeIntervalSince1970: baseEpoch + 5000 + Double(order))
                        : nil
                    participants.append(SplitParticipantSnapshot(
                        id: rng.nextUUID(),
                        name: (rng.next() % 4 == 0) ? "" : "P\(order)",
                        owed: Decimal(assigned[order]) * unit,
                        settledAt: settled,
                        order: order
                    ))
                }
            }

            let splitId = rng.nextUUID()
            let archivedAt: Date? = (rng.next() % 6 == 0)
                ? Date(timeIntervalSince1970: baseEpoch + 90_000)
                : nil

            let splitSnap = SplitSnapshot(
                id: splitId,
                expenseTransactionId: expenseId,
                mode: mode,
                includeMe: includeMe,
                participantsJSON: SplitParticipantCodec.encode(participants),
                archivedAt: archivedAt,
                createdAt: Date(timeIntervalSince1970: baseEpoch)
            )

            // Build 0..10 random payments (money valid, money invalid/unlinked, offset, unassigned)
            var txs: [SplitTxSnapshot] = [expenseTx]
            var payments: [SplitPaymentSnapshot] = []
            let payCount = Int(rng.next() % 11)
            for k in 0..<payCount {
                let kind = (rng.next() % 3 == 0) ? SplitLimits.paymentKindOffset : SplitLimits.paymentKindMoney
                let targetRoll = rng.next() % 5
                let pid: UUID? = if targetRoll == 0 {
                    nil // unassigned
                } else if targetRoll == 1 {
                    rng.nextUUID() // removed participant
                } else {
                    participants[Int(rng.next() % UInt64(participants.count))].id
                }
                let amtMinor = rng.next() % (minorCount + 50) // includes 0 and overpayments!
                let amt = Decimal(amtMinor) * unit
                let pDate = Date(timeIntervalSince1970: baseEpoch + Double((rng.next() % 50) * 60))
                let pCreated = Date(timeIntervalSince1970: baseEpoch + Double((rng.next() % 50) * 60 + UInt64(k)))

                var linkedTxId: UUID? = nil
                if kind == SplitLimits.paymentKindMoney {
                    let txId = rng.nextUUID()
                    linkedTxId = txId
                    let txRoll = rng.next() % 6
                    if txRoll != 0 { // txRoll == 0 simulates missing transaction
                        let validIncome = (txRoll != 1)
                        let isDone = (txRoll != 2)
                        let isTransfer = (txRoll == 3)
                        txs.append(SplitTxSnapshot(
                            id: txId,
                            amount: amt,
                            type: validIncome ? "Entrata" : "Uscita",
                            date: pDate,
                            isDone: isDone,
                            isTransfer: isTransfer,
                            accountId: accId
                        ))
                    }
                }
                payments.append(SplitPaymentSnapshot(
                    id: rng.nextUUID(),
                    splitId: splitId,
                    participantId: pid,
                    kind: kind,
                    amount: amt,
                    transactionId: linkedTxId,
                    date: pDate,
                    createdAt: pCreated
                ))
            }

            // Build baseline index
            let baseIndex = SplitIndex.build(splits: [splitSnap], payments: payments, transactions: txs, scale: scale)
            guard let res = baseIndex.result(for: splitId) else {
                Issue.record("Case \(caseIdx): missing split result")
                continue
            }
            #expect(res.isValid == true, "Case \(caseIdx): expected valid split")

            // I2, I3, I4
            assertInvariantsI2I3I4(result: res, split: splitSnap, scale: scale, label: "case-\(caseIdx)")

            // I7: Determinism under random permutation of payments, transactions, and participant JSON order
            var shuffledParticipants = participants
            rng.shuffle(&shuffledParticipants)
            let shuffledSplit = SplitSnapshot(
                id: splitSnap.id,
                expenseTransactionId: splitSnap.expenseTransactionId,
                mode: splitSnap.mode,
                includeMe: splitSnap.includeMe,
                participantsJSON: SplitParticipantCodec.encode(shuffledParticipants),
                archivedAt: splitSnap.archivedAt,
                createdAt: splitSnap.createdAt
            )
            var shuffledPayments = payments
            rng.shuffle(&shuffledPayments)
            var shuffledTxs = txs
            rng.shuffle(&shuffledTxs)

            let permIndex = SplitIndex.build(
                splits: [shuffledSplit],
                payments: shuffledPayments,
                transactions: shuffledTxs,
                scale: scale
            )
            #expect(permIndex.result(for: splitId) == res, "Case \(caseIdx): I7 determinism violated")
            for tx in txs {
                #expect(permIndex.statsAmount(of: tx) == baseIndex.statsAmount(of: tx), "Case \(caseIdx): I7 statsAmount")
            }

            // I9: Injecting orphan splits, orphan payments, future-version split, and duplicate split changes NOTHING
            let orphanSplit = SplitSnapshot(
                id: rng.nextUUID(),
                expenseTransactionId: rng.nextUUID(), // missing expense
                participantsJSON: SplitParticipantCodec.encode(participants),
                createdAt: Date(timeIntervalSince1970: baseEpoch + 100)
            )
            let orphanPayment = SplitPaymentSnapshot(
                id: rng.nextUUID(),
                splitId: rng.nextUUID(), // missing split
                kind: "money",
                amount: Decimal(999),
                transactionId: rng.nextUUID(),
                date: Date(timeIntervalSince1970: baseEpoch + 200)
            )
            let duplicateNewerSplit = SplitSnapshot(
                id: rng.nextUUID(),
                expenseTransactionId: expenseId,
                participantsJSON: SplitParticipantCodec.encode(participants),
                createdAt: Date(timeIntervalSince1970: baseEpoch + 500) // newer -> ignored (case 51)
            )
            let futureSplit = SplitSnapshot(
                id: rng.nextUUID(),
                expenseTransactionId: rng.nextUUID(),
                direction: "debt",
                schemaVersion: 2,
                participantsJSON: "[]",
                createdAt: Date(timeIntervalSince1970: baseEpoch + 600)
            )

            var noisySplits = [splitSnap, orphanSplit, duplicateNewerSplit, futureSplit]
            rng.shuffle(&noisySplits)
            var noisyPayments = payments + [orphanPayment]
            rng.shuffle(&noisyPayments)

            let noisyIndex = SplitIndex.build(
                splits: noisySplits,
                payments: noisyPayments,
                transactions: txs,
                scale: scale
            )
            #expect(noisyIndex.result(for: splitId) == res, "Case \(caseIdx): I9 result changed by orphans")
            #expect(noisyIndex.result(for: orphanSplit.id)?.isValid == false)
            #expect(noisyIndex.result(for: duplicateNewerSplit.id)?.invalidReason == .duplicateSplitForExpense)
            #expect(noisyIndex.result(for: futureSplit.id)?.isReadOnlyFuture == true)
            for tx in txs {
                #expect(noisyIndex.statsAmount(of: tx) == baseIndex.statsAmount(of: tx), "Case \(caseIdx): I9 statsAmount")
            }
            let projDay = Date(timeIntervalSince1970: baseEpoch)
            #expect(
                noisyIndex.openCredits(includedAccountIds: [accId], projectionDay: projDay, calendar: Self.utcCalendar)
                    == baseIndex.openCredits(includedAccountIds: [accId], projectionDay: projDay, calendar: Self.utcCalendar),
                "Case \(caseIdx): I9 openCredits changed"
            )
        }
    }

    // MARK: - Invariant Assertions Helper (I2, I3, I4)

    private func isMultiple(_ value: Decimal, ofScale scale: Int) -> Bool {
        var scaled = value * pow(Decimal(10), scale)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return scaled == rounded
    }

    private func assertInvariantsI2I3I4(result: SplitResult, split: SplitSnapshot, scale: Int, label: String) {
        // I2: Somma quote = A esatta, M = A - O >= 0 + verifica non tautologica delle quote equal (A6)
        let sumOwed = result.participants.reduce(Decimal(0)) { $0 + $1.owed }
        #expect(sumOwed == result.totalOwed, "[\(label)] I2 sumOwed")
        #expect(sumOwed + result.userShare == result.expenseAmount, "[\(label)] I2 sum + userShare == A")
        #expect(result.userShare >= 0, "[\(label)] I2 userShare >= 0")

        if split.mode == SplitLimits.modeEqual {
            let u = SplitMath.minorUnit(scale: scale)
            let totalParts = result.participants.count + (split.includeMe ? 1 : 0)
            let n = Decimal(totalParts)
            let q = SplitMath.floorToUnit(result.expenseAmount / n, scale: scale)

            // Verifica indipendente che q = floor_u(A / N): multiplo di u con q*N <= A < (q + u)*N
            #expect(isMultiple(q, ofScale: scale), "[\(label)] I2 q multiple of u")
            #expect(q * n <= result.expenseAmount, "[\(label)] I2 q*N <= A")
            #expect((q + u) * n > result.expenseAmount, "[\(label)] I2 (q+u)*N > A")

            for p in result.participants {
                #expect(isMultiple(p.owed, ofScale: scale), "[\(label)] I2 participant owed multiple of u")
            }

            let amountIsMultipleOfU = isMultiple(result.expenseAmount, ofScale: scale)
            if split.includeMe {
                for p in result.participants {
                    #expect(p.owed == q, "[\(label)] I2 includeMe participant owed == q")
                }
                let diff = result.userShare - q
                #expect(diff >= 0 && diff < n * u, "[\(label)] I2 0 <= M - q < N*u (diff=\(diff))")
                if amountIsMultipleOfU {
                    #expect(isMultiple(result.userShare, ofScale: scale), "[\(label)] I2 M multiple of u")
                }
            } else {
                let shares = result.participants.map(\.owed)
                for s in shares {
                    #expect(s == q || s == q + u, "[\(label)] I2 !includeMe share in {q, q+u}")
                }
                for i in 0..<(shares.count - 1) {
                    #expect(shares[i] >= shares[i + 1], "[\(label)] I2 !includeMe shares non-increasing")
                }
                if let first = shares.first, let last = shares.last {
                    #expect(first - last <= u, "[\(label)] I2 !includeMe spread <= u")
                }
                if amountIsMultipleOfU {
                    #expect(result.userShare == 0, "[\(label)] I2 !includeMe M == 0 for multiple of u")
                } else {
                    #expect(result.userShare > 0 && result.userShare < u, "[\(label)] I2 !includeMe sub-unit remainder on M")
                }
            }
        }

        // I3: Limiti
        for p in result.participants {
            #expect(p.received >= 0 && p.received <= p.owed, "[\(label)] I3 R_p bounds")
            #expect(p.remaining >= 0, "[\(label)] I3 remaining >= 0")
            #expect(p.forgiven >= 0, "[\(label)] I3 forgiven >= 0")
            #expect(p.excess >= 0, "[\(label)] I3 excess >= 0")
        }
        #expect(result.totalExcess >= 0, "[\(label)] I3 E >= 0")
        #expect(result.openCredit >= 0, "[\(label)] I3 C >= 0")
        #expect(result.countedExpense >= 0 && result.countedExpense <= result.expenseAmount, "[\(label)] I3 0 <= S <= A")

        // I4: Conservazione
        // (A - Σe_money) - (S - E) == C + R_off
        let lhs = (result.expenseAmount - result.totalMoneyEffective) - (result.countedExpense - result.totalExcess)
        let rhs = result.openCredit + result.totalOffsetApplied
        #expect(lhs == rhs, "[\(label)] I4 conservation: lhs=\(lhs) rhs=\(rhs)")

        // Σ applied + E == Σe_money + R_off
        let sumApplied = result.paymentOutcomes.reduce(Decimal(0)) { $0 + $1.applied }
        #expect(sumApplied == result.totalReceived, "[\(label)] I4 sumApplied == totalReceived")
        #expect(
            sumApplied + result.totalExcess == result.totalMoneyEffective + result.totalOffsetApplied,
            "[\(label)] I4 applied + E == money + offset"
        )
    }

    // MARK: - Deterministic PRNG (SplitMix64)

    @Test func currencyFractionDigitsAndCaseFoldingMatchAndroidParity() throws {
        // Intera tabella Android SplitMath.kt (r.260-269): 0, 3, 4 decimali + 2 decimali e lowercase
        let zeroDigitCurrencies: Set<String> = [
            "ADP", "AFN", "ALL", "BIF", "BYR", "CLP", "COP", "DJF", "ESP", "GNF",
            "HUF", "IDR", "IQD", "IRR", "ISK", "ITL", "JPY", "KMF", "KPW", "KRW",
            "LAK", "LBP", "LUF", "MGA", "MGF", "MMK", "MRO", "PKR", "PYG", "RSD",
            "RWF", "SLL", "SOS", "STD", "SYP", "TMM", "TRL", "UGX", "UYI", "VND",
            "VUV", "XAF", "XOF", "XPF", "YER", "ZMK", "ZWD",
        ]
        let threeDigitCurrencies: Set<String> = [
            "BHD", "JOD", "KWD", "LYD", "OMR", "TND",
        ]
        let fourDigitCurrencies: Set<String> = [
            "CLF", "UYW",
        ]
        let twoDigitSampleCurrencies: [String] = [
            "AED", "ARS", "AUD", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EGP",
            "EUR", "GBP", "HKD", "ILS", "INR", "MXN", "MYR", "NOK", "NZD", "PHP",
            "PLN", "RON", "RUB", "SAR", "SEK", "SGD", "THB", "TRY", "TWD", "UAH",
            "USD", "ZAR", "XXX", "ZZZ",
        ]

        for code in zeroDigitCurrencies.sorted() {
            #expect(SplitMath.fractionDigits(forCurrencyCode: code) == 0, "Zero-digit currency \(code)")
            #expect(SplitMath.fractionDigits(forCurrencyCode: code.lowercased()) == 0, "Zero-digit lowercase \(code)")
        }
        for code in threeDigitCurrencies.sorted() {
            #expect(SplitMath.fractionDigits(forCurrencyCode: code) == 3, "Three-digit currency \(code)")
            #expect(SplitMath.fractionDigits(forCurrencyCode: code.lowercased()) == 3, "Three-digit lowercase \(code)")
        }
        for code in fourDigitCurrencies.sorted() {
            #expect(SplitMath.fractionDigits(forCurrencyCode: code) == 4, "Four-digit currency \(code)")
            #expect(SplitMath.fractionDigits(forCurrencyCode: code.lowercased()) == 4, "Four-digit lowercase \(code)")
        }
        for code in twoDigitSampleCurrencies {
            #expect(SplitMath.fractionDigits(forCurrencyCode: code) == 2, "Two-digit currency \(code)")
            #expect(SplitMath.fractionDigits(forCurrencyCode: code.lowercased()) == 2, "Two-digit lowercase \(code)")
        }
        // Verifica esaustiva di tutte le valute ISO comuni conosciute da iOS rispetto alla tabella Android
        for code in Locale.commonISOCurrencyCodes {
            let upper = code.uppercased()
            let expected: Int
            if zeroDigitCurrencies.contains(upper) {
                expected = 0
            } else if threeDigitCurrencies.contains(upper) {
                expected = 3
            } else if fourDigitCurrencies.contains(upper) {
                expected = 4
            } else {
                expected = 2
            }
            #expect(SplitMath.fractionDigits(forCurrencyCode: upper) == expected, "ISO currency parity mismatch for \(upper)")
        }
        #expect(SplitMath.minorUnit(forCurrencyCode: "IQD") == 1)
        #expect(SplitMath.minorUnit(forCurrencyCode: "KWD") == (try dec("0.001")))
        #expect(SplitMath.minorUnit(forCurrencyCode: "CLF") == (try dec("0.0001")))

        // Vettori di case-folding e NFD identici a SplitMathTest.kt (Android)
        let cases: [(String, String)] = [
            // ß / ẞ
            ("Straße", "strasse"),
            ("STRASSE", "strasse"),
            ("STRAẞE", "strasse"),
            ("ß", "ss"),
            ("ẞ", "ss"),
            ("groß", "gross"),
            ("GROẞ", "gross"),
            // İ / I / ı / NFD I + U+0307
            ("İpek", "ipek"),
            ("I\u{0307}pek", "ipek"),
            ("Ipek", "ipek"),
            ("ıpek", "ıpek"),
            ("İ", "i"),
            ("i\u{0307}", "i"),
            // Greek sigma (Σ / σ / ς) + accents
            ("ΟΣ", "οσ"),
            ("ος", "οσ"),
            ("οσ", "οσ"),
            ("ς", "σ"),
            ("ΟΔΟΣ", "οδοσ"),
            ("οδός", "οδοσ"),
            ("οδο\u{0301}ς", "οδοσ"),
            ("Μάϊος", "μαιοσ"),
            // Cyrillic & special
            ("ᲂ", "ᲂ"),
            ("Фёдор", "федор"),
            // Ligatures, whitespace, Latin NFD vs NFC
            ("  Oﬃce\tCafé  ", "office cafe"),
            ("  Oﬃce\tCafe\u{0301}  ", "office cafe"),
            ("José", "jose"),
            ("jose", "jose"),
            ("Jose\u{0301}", "jose"),
            ("Müller", "muller"),
            ("Mu\u{0308}ller", "muller"),
            ("Niño", "nino"),
            ("Nin\u{0303}o", "nino"),
            ("Åsa", "asa"),
            ("A\u{030A}sa", "asa"),
            // Non-Latin scripts & marks preserved / stripped identically
            ("שָׁלוֹם", "שָׁלוֹם"),
            ("أحمد", "أحمد"),
            ("क्", "क्"),
            ("☀\u{FE0F}", "☀\u{FE0F}"),
            ("a\u{0897}", "a"),
            ("a\u{20DD}", "a"),
            // Japanese voicing marks (NFC vs NFD)
            ("ば", "ば"),
            ("は\u{3099}", "ば"),
            ("ぱ", "ぱ"),
            ("は\u{309A}", "ぱ"),
            ("ガ", "ガ"),
            ("カ\u{3099}", "ガ"),
            ("は\u{0301}\u{3099}", "ば"),
            ("は\u{3099}\u{0301}", "ば\u{0301}"),
        ]
        for (raw, expected) in cases {
            #expect(SplitIndex.normalizePersonName(raw) == expected, "Input \(raw)")
        }
    }

    private struct SplitMix64 {
        private var state: UInt64
        init(seed: UInt64) { self.state = seed }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func nextUUID() -> UUID {
            let hi = next()
            let lo = next()
            var b: [UInt8] = [
                UInt8((hi >> 56) & 0xFF), UInt8((hi >> 48) & 0xFF), UInt8((hi >> 40) & 0xFF), UInt8((hi >> 32) & 0xFF),
                UInt8((hi >> 24) & 0xFF), UInt8((hi >> 16) & 0xFF), UInt8((hi >> 8) & 0xFF),  UInt8(hi & 0xFF),
                UInt8((lo >> 56) & 0xFF), UInt8((lo >> 48) & 0xFF), UInt8((lo >> 40) & 0xFF), UInt8((lo >> 32) & 0xFF),
                UInt8((lo >> 24) & 0xFF), UInt8((lo >> 16) & 0xFF), UInt8((lo >> 8) & 0xFF),  UInt8(lo & 0xFF)
            ]
            b[6] = (b[6] & 0x0F) | 0x40
            b[8] = (b[8] & 0x3F) | 0x80
            return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
        }

        mutating func shuffle<T>(_ array: inout [T]) {
            guard array.count > 1 else { return }
            for i in stride(from: array.count - 1, through: 1, by: -1) {
                let j = Int(next() % UInt64(i + 1))
                array.swapAt(i, j)
            }
        }
    }
}
