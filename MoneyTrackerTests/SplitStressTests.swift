import Foundation
import Testing
@testable import MoneyTracker

/// S-80s — prova ai limiti (§14.4, casi 29, 33, 34, 51, 52; §13 input ostili).
/// Dati generati con seme fisso: riproducibili su ogni macchina.
@Suite("Split — stress test (500 split, 5000 incassi, input ostili)")
struct SplitStressTests {

    // MARK: - Generatore deterministico

    private struct SeededRNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private struct Dataset {
        var splits: [SplitSnapshot] = []
        var payments: [SplitPaymentSnapshot] = []
        var transactions: [SplitTxSnapshot] = []
    }

    private static let base = Date(timeIntervalSince1970: 1_780_000_000)

    /// 500 split (3–6 persone, equal/custom, alcuni archiviati/saldati a mano) e 5000 incassi
    /// (money + offset + «altri incassi» + rimborsi pianificati/ignorati + duplicati da sync).
    private static func makeDataset(seed: UInt64, splits splitCount: Int = 500, payments paymentCount: Int = 5000) -> Dataset {
        var rng = SeededRNG(state: seed)
        var ds = Dataset()
        var participantsBySplit: [UUID: [UUID]] = [:]
        let accountId = UUID()

        for i in 0..<splitCount {
            let expenseId = UUID()
            let cents = Int.random(in: 100...500_000, using: &rng)
            let amount = Decimal(cents) / 100
            ds.transactions.append(SplitTxSnapshot(
                id: expenseId, amount: amount, type: "Uscita",
                date: base.addingTimeInterval(Double(i) * 3600), accountId: accountId
            ))
            let n = Int.random(in: 1...5, using: &rng)
            let custom = Bool.random(using: &rng)
            var people: [SplitParticipantSnapshot] = []
            var budget = amount
            for o in 0..<n {
                var owed: Decimal? = nil
                if custom {
                    let share = SplitMath.floorToUnit(budget / Decimal(n - o + 1), scale: 2)
                    owed = share
                    budget -= share
                }
                let settled: Date? = Int.random(in: 0..<10, using: &rng) == 0 ? base : nil
                people.append(SplitParticipantSnapshot(
                    id: UUID(), name: ["Marco", "  marco ", "Anna", "Ünïcødé 👩‍👩‍👧", ""][o % 5],
                    owed: owed, settledAt: settled, order: o
                ))
            }
            let splitId = UUID()
            participantsBySplit[splitId] = people.map(\.id)
            ds.splits.append(SplitSnapshot(
                id: splitId, expenseTransactionId: expenseId,
                mode: custom ? SplitLimits.modeCustom : SplitLimits.modeEqual,
                includeMe: custom ? true : Bool.random(using: &rng),
                participantsJSON: SplitParticipantCodec.encode(people),
                archivedAt: Int.random(in: 0..<20, using: &rng) == 0 ? base : nil,
                createdAt: base.addingTimeInterval(Double(i))
            ))
        }

        for k in 0..<paymentCount {
            let split = ds.splits[Int.random(in: 0..<ds.splits.count, using: &rng)]
            let people = participantsBySplit[split.id] ?? []
            let roll = Int.random(in: 0..<10, using: &rng)
            let pid: UUID? = roll == 0 ? nil : (roll == 1 ? UUID() : people.randomElement(using: &rng))
            let amount = Decimal(Int.random(in: 1...20_000, using: &rng)) / 100
            let date = base.addingTimeInterval(Double(Int.random(in: 0..<1_000_000, using: &rng)))
            if Int.random(in: 0..<4, using: &rng) == 0 {
                ds.payments.append(SplitPaymentSnapshot(
                    id: UUID(), splitId: split.id, participantId: pid,
                    kind: SplitLimits.paymentKindOffset, amount: amount, date: date,
                    createdAt: base.addingTimeInterval(Double(k))
                ))
            } else {
                let txId = UUID()
                ds.transactions.append(SplitTxSnapshot(
                    id: txId, amount: amount, type: "Entrata", date: date,
                    isDone: Int.random(in: 0..<15, using: &rng) != 0, accountId: accountId
                ))
                let payment = SplitPaymentSnapshot(
                    id: UUID(), splitId: split.id, participantId: pid,
                    kind: SplitLimits.paymentKindMoney, amount: amount, transactionId: txId,
                    date: date, createdAt: base.addingTimeInterval(Double(k))
                )
                ds.payments.append(payment)
                // Caso 34 / I8: la stessa riga arrivata due volte dalla sync.
                if Int.random(in: 0..<50, using: &rng) == 0 { ds.payments.append(payment) }
            }
        }
        return ds
    }

    private static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        return s[s.count / 2]
    }

    // MARK: - §14.4 / caso 52: prestazioni

    @Test("500 split + 5000 incassi: indice costruito in tempo utile (obiettivo < 50 ms in Release)")
    func indexBuildPerformance() {
        let ds = Self.makeDataset(seed: 0x5805)
        _ = SplitIndex.build(splits: ds.splits, payments: ds.payments, transactions: ds.transactions, scale: 2)
        var timings: [Double] = []
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            let idx = SplitIndex.build(splits: ds.splits, payments: ds.payments, transactions: ds.transactions, scale: 2)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            timings.append(ms)
            #expect(idx.resultsBySplitId.count == 500)
        }
        let med = Self.median(timings)
        print("S-80s indexBuild 500/5000 median ms:", med, timings)
        // Build Debug (-Onone) sul simulatore: margine largo; il valore misurato è nel log.
        #expect(med < 200)
    }

    @Test("Riepilogo per persona e crediti in previsione su 500 split: tempo utile")
    func consumersPerformance() {
        let ds = Self.makeDataset(seed: 0x5806)
        let idx = SplitIndex.build(splits: ds.splits, payments: ds.payments, transactions: ds.transactions, scale: 2)
        let start = DispatchTime.now().uptimeNanoseconds
        let people = idx.personSummaries()
        let credits = idx.openCredits(includedAccountIds: Set(ds.transactions.compactMap(\.accountId)), projectionDay: Self.base)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        print("S-80s consumers median ms:", ms)
        #expect(ms < 500)
        #expect(credits >= 0)
        // Nomi «Marco» e «  marco » si sommano nella stessa persona (caso 30).
        #expect(people.filter { $0.isNamed && SplitIndex.normalizePersonName($0.displayName) == "marco" }.count <= 1)
    }

    // MARK: - Invarianti sul dataset grande (I2, I3, I4, I7, I8)

    @Test("Invarianti I2–I4 su 500 split / 5000 incassi")
    func invariantsOnLargeDataset() {
        let ds = Self.makeDataset(seed: 0xC0FFEE)
        let idx = SplitIndex.build(splits: ds.splits, payments: ds.payments, transactions: ds.transactions, scale: 2)
        var validCount = 0
        for r in idx.resultsBySplitId.values where r.isValid {
            validCount += 1
            #expect(r.totalOwed + r.userShare == r.expenseAmount)                       // I2
            #expect(r.userShare >= 0)
            #expect(r.openCredit >= 0 && r.totalExcess >= 0)                            // I3
            #expect(r.countedExpense >= 0 && r.countedExpense <= r.expenseAmount)
            for p in r.participants {
                #expect(p.received >= 0 && p.received <= p.owed)
                #expect(p.remaining >= 0)
            }
            // I4
            let lhs = (r.expenseAmount - r.totalMoneyEffective) - (r.countedExpense - r.totalExcess)
            #expect(lhs == r.openCredit + r.totalOffsetApplied)
            let applied = r.paymentOutcomes.reduce(Decimal(0)) { $0 + $1.applied }
            #expect(applied + r.totalExcess == r.totalMoneyEffective + r.totalOffsetApplied)
        }
        #expect(validCount > 400)
    }

    @Test("I7/I8: ordine di arrivo rimescolato e righe duplicate non cambiano nulla")
    func determinismUnderShuffleAndDuplication() {
        let ds = Self.makeDataset(seed: 0xBEEF, splits: 120, payments: 1200)
        let reference = SplitIndex.build(splits: ds.splits, payments: ds.payments, transactions: ds.transactions, scale: 2)
        var rng = SeededRNG(state: 42)
        for _ in 0..<5 {
            let idx = SplitIndex.build(
                splits: (ds.splits + ds.splits).shuffled(using: &rng),
                payments: (ds.payments + ds.payments).shuffled(using: &rng),
                transactions: ds.transactions.shuffled(using: &rng),
                scale: 2
            )
            #expect(idx == reference)
        }
    }

    // MARK: - §13 / casi 28–29: input ostili da sync

    private func evaluate(json: String, mode: String = SplitLimits.modeCustom, amount: Decimal = 100) -> SplitResult {
        let expenseId = UUID()
        let split = SplitSnapshot(id: UUID(), expenseTransactionId: expenseId, mode: mode, participantsJSON: json)
        return SplitMath.evaluate(
            split: split, payments: [],
            transactionsById: [expenseId: SplitTxSnapshot(id: expenseId, amount: amount, type: "Uscita", date: Self.base)],
            scale: 2
        )
    }

    @Test("participantsJSON ostile: nessun crash, split «Da sistemare»")
    func hostileParticipantsJSON() {
        let id = UUID().uuidString
        let cases: [String] = [
            "",
            "null",
            "{}",
            "[",
            String(repeating: "[", count: 10_000),                                 // annidamento profondo
            "[" + String(repeating: "{\"id\":\"\(id)\",\"order\":1},", count: 2000) + "{}]", // > 64 KiB
            "[{\"id\":\"\(id)\",\"order\":0,\"owed\":\"1e999999\"}]",                 // esponente enorme
            "[{\"id\":\"\(id)\",\"order\":0,\"owed\":\"NaN\"}]",
            "[{\"id\":\"\(id)\",\"order\":0,\"owed\":-5}]",
            "[{\"id\":\"\(id)\",\"order\":0,\"owed\":\"1000000000.01\"}]",
            "[{\"id\":\"\(id)\",\"order\":99999999999999999999999}]",                 // Int overflow
            "[{\"id\":\"non-uuid\",\"order\":0}]",
            "[{\"id\":\"\(id)\",\"order\":0,\"name\":\"\\ud800\"}]",                  // surrogato orfano
            "[{\"id\":\"\(id)\",\"order\":0,\"settledAt\":\"ieri\"}]",
            "[{\"id\":\"\(id)\",\"order\":0,\"owed\":\"10\"},{\"id\":\"\(id)\",\"order\":1,\"owed\":\"10\"}]", // id duplicato
        ]
        for json in cases {
            let r = evaluate(json: json)
            #expect(!r.isValid, "atteso non valido: \(json.prefix(80))")
            #expect(r.countedExpense == 100)
            #expect(r.openCredit == 0)
        }
    }

    @Test("51 persone rifiutate, 50 accettate (limite §13)")
    func participantCountLimit() {
        func people(_ n: Int) -> String {
            SplitParticipantCodec.encode((0..<n).map { SplitParticipantSnapshot(id: UUID(), name: String(repeating: "x", count: 40), order: $0) })
        }
        #expect(evaluate(json: people(50), mode: SplitLimits.modeEqual).isValid)
        #expect(!evaluate(json: people(51), mode: SplitLimits.modeEqual).isValid)
    }

    @Test("Importi al limite 1e9 e importi minimi: quote esatte, nessun valore negativo")
    func extremeAmounts() {
        for amount in [Decimal(string: "0.01")!, Decimal(string: "0.02")!, Decimal(1_000_000_000), Decimal(string: "999999999.99")!] {
            for n in [1, 2, 49] {
                for includeMe in [true, false] {
                    let (shares, user) = SplitMath.computeEqualShares(expenseAmount: amount, participantCount: n, includeMe: includeMe, scale: 2)
                    #expect(shares.reduce(0, +) + user == amount)
                    #expect(user >= 0)
                    #expect(shares.allSatisfy { $0 >= 0 })
                }
            }
        }
        // Spesa oltre il limite → non valida (caso 29)
        let json = SplitParticipantCodec.encode([SplitParticipantSnapshot(id: UUID(), order: 0)])
        #expect(!evaluate(json: json, mode: SplitLimits.modeEqual, amount: Decimal(string: "1000000000.01")!).isValid)
        // 0,01 € diviso in 2 con me incluso: amico deve 0 → O = 0 → non valido (il form lo blocca)
        #expect(!evaluate(json: json, mode: SplitLimits.modeEqual, amount: Decimal(string: "0.01")!).isValid)
    }

    @Test("Stesso movimento di rimborso puntato da due split: conta una volta sola")
    func sharedReimbursementCountsOnce() {
        let e1 = UUID(), e2 = UUID(), r = UUID()
        let p1 = SplitParticipantSnapshot(id: UUID(), order: 0)
        let p2 = SplitParticipantSnapshot(id: UUID(), order: 0)
        let s1 = SplitSnapshot(id: UUID(), expenseTransactionId: e1, participantsJSON: SplitParticipantCodec.encode([p1]), createdAt: Self.base)
        let s2 = SplitSnapshot(id: UUID(), expenseTransactionId: e2, participantsJSON: SplitParticipantCodec.encode([p2]), createdAt: Self.base.addingTimeInterval(1))
        let txs = [
            SplitTxSnapshot(id: e1, amount: 40, type: "Uscita", date: Self.base),
            SplitTxSnapshot(id: e2, amount: 40, type: "Uscita", date: Self.base),
            SplitTxSnapshot(id: r, amount: 20, type: "Entrata", date: Self.base),
        ]
        let pays = [
            SplitPaymentSnapshot(id: UUID(), splitId: s1.id, participantId: p1.id, amount: 20, transactionId: r, date: Self.base),
            SplitPaymentSnapshot(id: UUID(), splitId: s2.id, participantId: p2.id, amount: 20, transactionId: r, date: Self.base),
        ]
        let idx = SplitIndex.build(splits: [s2, s1], payments: pays.reversed(), transactions: txs, scale: 2)
        let total = idx.resultsBySplitId.values.reduce(Decimal(0)) { $0 + $1.totalMoneyEffective }
        #expect(total == 20)
        #expect(idx.result(for: s1.id)?.openCredit == 0)
        #expect(idx.result(for: s2.id)?.openCredit == 20)
    }

    // MARK: - Promemoria con centinaia di crediti aperti

    @Test("Promemoria: con 500 crediti aperti si programmano al massimo 20 notifiche (limite iOS 64)")
    func reminderPlanIsCapped() {
        let ds = Self.makeDataset(seed: 0xA1A1, splits: 500, payments: 0)
        let idx = SplitIndex.build(splits: ds.splits, payments: [], transactions: ds.transactions, scale: 2)
        let expenses = Dictionary(uniqueKeysWithValues: ds.transactions.map {
            ($0.id, SplitReminderExpenseInfo(id: $0.id, name: "Spesa", date: $0.date))
        })
        let created = Dictionary(uniqueKeysWithValues: ds.splits.map { ($0.id, $0.createdAt) })
        let plan = SplitReminderPlanner.plan(
            index: idx, splitCreatedAt: created, expenses: expenses, reminderDays: 7,
            hideAmounts: false, now: Self.base, money: { "\($0)" }
        )
        #expect(plan.count == SplitReminderPlanner.maxScheduled)
        // I più vicini, in ordine.
        #expect(plan.map(\.fireDate) == plan.map(\.fireDate).sorted())
        let openCount = idx.resultsBySplitId.values.filter { $0.isValid && $0.status == .open }.count
        #expect(openCount > SplitReminderPlanner.maxScheduled)
    }

    // MARK: - Cache a impronta con modelli SwiftData (caso 52: ogni render calcola l'impronta)

    @MainActor
    @Test("SplitIndexCache: impronta su 500 split / 5000 incassi senza ricostruire l'indice")
    func cacheFingerprintCost() throws {
        let ds = Self.makeDataset(seed: 0x5807)
        let txs = ds.transactions.map { t in
            let tx = Transaction(name: "x", amount: t.amount, type: t.type == "Uscita" ? .uscita : .entrata, date: t.date, isDone: t.isDone)
            tx.id = t.id
            return tx
        }
        let splits = ds.splits.map { s in
            Split(id: s.id, expenseTransactionId: s.expenseTransactionId, mode: s.mode, includeMe: s.includeMe,
                  rawParticipantsJSON: s.participantsJSON, archivedAt: s.archivedAt, createdAt: s.createdAt)
        }
        let payments = ds.payments.map { p in
            SplitPayment(id: p.id, splitId: p.splitId, participantId: p.participantId, kind: p.kind,
                         amount: p.amount, transactionId: p.transactionId, date: p.date, createdAt: p.createdAt)
        }
        let cache = SplitIndexCache()
        _ = cache.index(splits: splits, payments: payments, transactions: txs)
        #expect(cache.buildCount == 1)
        var timings: [Double] = []
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            _ = cache.index(splits: splits, payments: payments, transactions: txs)
            timings.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        }
        #expect(cache.buildCount == 1, "dati invariati: nessuna ricostruzione")
        let med = Self.median(timings)
        print("S-80s cache fingerprint 500/5000 median ms:", med, timings)
        #expect(med < 200)
    }

    // MARK: - Promemoria: applicazioni sovrapposte (concorrenza)

    @MainActor
    final class SlowReminderCenter: SplitReminderNotificationCenter {
        var pending: Set<String> = []
        func pendingIdentifiers() async -> [String] {
            let snapshot = Array(pending)
            for _ in 0..<5 { await Task.yield() }
            return snapshot
        }
        func removePending(identifiers: [String]) { identifiers.forEach { pending.remove($0) } }
        func add(identifier: String, title: String, body: String, fireComponents: DateComponents) async throws {
            for _ in 0..<5 { await Task.yield() }
            pending.insert(identifier)
        }
    }

    @MainActor
    @Test("Promemoria: due applicazioni sovrapposte non lasciano il promemoria di un credito chiuso")
    func overlappingAppliesLeaveNoStaleReminder() async {
        let center = SlowReminderCenter()
        let scheduler = SplitReminderScheduler(center: center)
        let request = SplitReminderRequest(
            identifier: SplitReminderPlanner.identifier(for: UUID()), splitId: UUID(),
            fireDate: Self.base.addingTimeInterval(86_400), title: "t", body: "b"
        )
        let first = Task { @MainActor in await scheduler.apply([request]) }
        await Task.yield()
        await scheduler.apply([])
        await first.value
        #expect(center.pending.isEmpty, "vince l'ultimo piano (credito chiuso → nessun promemoria)")
    }
}
