import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-80j3: `SplitDeletion.RowLookup.requiresConfirmation` (calcolo leggero per riga, caso 52)
/// deve coincidere con `inspectTransactionDeletion` (piano completo) sul «serve la conferma sì/no».
@MainActor
@Suite("SplitDeletion · RowLookup coincide con inspectTransactionDeletion", .serialized)
struct SplitRowLookupParityTests {
    private struct Fixture {
        let container: ModelContainer
        let splits: [Split]
        let payments: [SplitPayment]
        let transactions: [Transaction]
    }

    private func makeContext() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
    }

    private func makeDate(_ day: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }

    private func expense(_ name: String, _ amount: Decimal, account: Account) -> Transaction {
        Transaction(name: name, amount: amount, type: .uscita, category: "Cibo", date: makeDate(20), isDone: true, account: account)
    }

    private func income(_ name: String, _ amount: Decimal, account: Account) -> Transaction {
        Transaction(name: name, amount: amount, type: .entrata, category: "Cibo", date: makeDate(22), isDone: true, account: account)
    }

    private func moneyPayment(_ split: Split, _ participant: SplitParticipant, _ amount: Decimal, _ tx: Transaction) -> SplitPayment {
        SplitPayment(
            splitId: split.id,
            participantId: participant.id,
            kind: SplitLimits.paymentKindMoney,
            amount: amount,
            transactionId: tx.id,
            date: makeDate(22)
        )
    }

    /// Il piano richiede un dialogo di conferma solo nei due casi che diventano `PendingConfirmation`.
    private func inspectRequiresConfirmation(_ tx: Transaction, _ f: Fixture) -> Bool {
        let plan = SplitDeletion.inspectTransactionDeletion(
            transaction: tx,
            splits: f.splits,
            payments: f.payments,
            transactions: f.transactions
        )
        switch plan {
        case .splitExpenseWithReimbursements, .reimbursement:
            return true
        case .standard, .splitExpenseWithoutMoneyReimbursements, .orphanReimbursement:
            return false
        }
    }

    /// Confronta i due calcoli su ogni movimento e restituisce l'esito (uguale per entrambi).
    @discardableResult
    private func assertParity(_ f: Fixture, sourceLocation: SourceLocation = #_sourceLocation) -> [UUID: Bool] {
        let lookup = SplitDeletion.makeRowLookup(splits: f.splits, payments: f.payments, transactions: f.transactions)
        var outcome: [UUID: Bool] = [:]
        for tx in f.transactions {
            let expected = inspectRequiresConfirmation(tx, f)
            let actual = lookup.requiresConfirmation(for: tx.id)
            #expect(actual == expected, "Divergenza su «\(tx.name)»: RowLookup=\(actual), inspect=\(expected)", sourceLocation: sourceLocation)
            outcome[tx.id] = expected
        }
        return outcome
    }

    @Test("Spesa con rimborso esclusivo: conferma su spesa e su rimborso")
    func exclusiveReimbursement() throws {
        let container = try makeContext()
        let ctx = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        ctx.insert(acc)
        let exp = expense("Cena", 80, account: acc)
        let marco = SplitParticipant(name: "Marco", order: 0)
        let split = Split(expenseTransactionId: exp.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let reimb = income("Rimborso Marco", 40, account: acc)
        let pay = moneyPayment(split, marco, 40, reimb)
        for m in [exp, reimb] as [any PersistentModel] { ctx.insert(m) }
        ctx.insert(split)
        ctx.insert(pay)
        try ctx.save()

        let f = Fixture(container: container, splits: [split], payments: [pay], transactions: [exp, reimb])
        let outcome = assertParity(f)
        #expect(outcome[exp.id] == true)
        #expect(outcome[reimb.id] == true)
    }

    @Test("Rimborso condiviso tra due split: la spesa non chiede conferma, il rimborso sì")
    func sharedReimbursementBetweenTwoSplits() throws {
        let container = try makeContext()
        let ctx = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        ctx.insert(acc)
        let anna = SplitParticipant(name: "Anna", order: 0)
        let anna2 = SplitParticipant(name: "Anna", order: 0)
        let expA = expense("Cena", 60, account: acc)
        let expB = expense("Taxi", 20, account: acc)
        let splitA = Split(expenseTransactionId: expA.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [anna])
        let splitB = Split(expenseTransactionId: expB.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [anna2])
        let reimb = income("Rimborso Anna", 40, account: acc)
        let payA = moneyPayment(splitA, anna, 30, reimb)
        let payB = moneyPayment(splitB, anna2, 10, reimb)
        for m in [expA, expB, reimb] as [any PersistentModel] { ctx.insert(m) }
        for m in [splitA, splitB] as [any PersistentModel] { ctx.insert(m) }
        for m in [payA, payB] as [any PersistentModel] { ctx.insert(m) }
        try ctx.save()

        let f = Fixture(container: container, splits: [splitA, splitB], payments: [payA, payB], transactions: [expA, expB, reimb])
        let outcome = assertParity(f)
        #expect(outcome[expA.id] == false)
        #expect(outcome[expB.id] == false)
        #expect(outcome[reimb.id] == true)
    }

    @Test("Rimborso orfano (spesa sparita): nessuna conferma")
    func orphanReimbursement() throws {
        let container = try makeContext()
        let ctx = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        ctx.insert(acc)
        let marco = SplitParticipant(name: "Marco", order: 0)
        let missingExpenseId = UUID()
        let split = Split(expenseTransactionId: missingExpenseId, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let reimb = income("Rimborso orfano", 25, account: acc)
        let pay = moneyPayment(split, marco, 25, reimb)
        ctx.insert(reimb)
        ctx.insert(split)
        ctx.insert(pay)
        try ctx.save()

        let f = Fixture(container: container, splits: [split], payments: [pay], transactions: [reimb])
        let outcome = assertParity(f)
        #expect(outcome[reimb.id] == false)

        // Variante: il pagamento punta a uno split che non esiste più.
        let ghost = SplitPayment(
            splitId: UUID(),
            participantId: marco.id,
            kind: SplitLimits.paymentKindMoney,
            amount: 25,
            transactionId: reimb.id,
            date: makeDate(22)
        )
        ctx.insert(ghost)
        try ctx.save()
        let f2 = Fixture(container: container, splits: [], payments: [ghost], transactions: [reimb])
        let outcome2 = assertParity(f2)
        #expect(outcome2[reimb.id] == false)
    }

    @Test("Movimento che è insieme spesa divisa e rimborso: prevale la spesa")
    func expenseThatIsAlsoReimbursement() throws {
        let container = try makeContext()
        let ctx = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        ctx.insert(acc)
        let marco = SplitParticipant(name: "Marco", order: 0)
        let luca = SplitParticipant(name: "Luca", order: 0)

        // Prima spesa divisa, il cui «rimborso» è a sua volta una spesa divisa.
        let first = expense("Concerto", 100, account: acc)
        let firstSplit = Split(expenseTransactionId: first.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let hybrid = expense("Spesa ibrida", 50, account: acc)
        let hybridSplit = Split(expenseTransactionId: hybrid.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [luca])
        let payToFirst = moneyPayment(firstSplit, marco, 50, hybrid)
        for m in [first, hybrid] as [any PersistentModel] { ctx.insert(m) }
        for m in [firstSplit, hybridSplit] as [any PersistentModel] { ctx.insert(m) }
        ctx.insert(payToFirst)
        try ctx.save()

        // Caso A: la spesa ibrida non ha rimborsi propri → niente conferma (vince il ramo spesa).
        let fA = Fixture(container: container, splits: [firstSplit, hybridSplit], payments: [payToFirst], transactions: [first, hybrid])
        let outcomeA = assertParity(fA)
        #expect(outcomeA[hybrid.id] == false)
        #expect(outcomeA[first.id] == true)

        // Caso B: la spesa ibrida ha anche un rimborso esclusivo → conferma.
        let reimb = income("Rimborso Luca", 25, account: acc)
        let payToHybrid = moneyPayment(hybridSplit, luca, 25, reimb)
        ctx.insert(reimb)
        ctx.insert(payToHybrid)
        try ctx.save()
        let fB = Fixture(
            container: container,
            splits: [firstSplit, hybridSplit],
            payments: [payToFirst, payToHybrid],
            transactions: [first, hybrid, reimb]
        )
        let outcomeB = assertParity(fB)
        #expect(outcomeB[hybrid.id] == true)
        #expect(outcomeB[reimb.id] == true)
    }

    @Test("Spesa senza split: nessuna conferma")
    func expenseWithoutSplit() throws {
        let container = try makeContext()
        let ctx = container.mainContext
        let acc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        ctx.insert(acc)
        let plain = expense("Spesa normale", 15, account: acc)
        let plainIncome = income("Stipendio", 1500, account: acc)
        ctx.insert(plain)
        ctx.insert(plainIncome)
        try ctx.save()

        // Senza alcuno split né pagamento…
        let empty = Fixture(container: container, splits: [], payments: [], transactions: [plain, plainIncome])
        let outcome = assertParity(empty)
        #expect(outcome[plain.id] == false)
        #expect(outcome[plainIncome.id] == false)

        // …e con altri split presenti nell'archivio che non la riguardano.
        let marco = SplitParticipant(name: "Marco", order: 0)
        let other = expense("Altra cena", 40, account: acc)
        let otherSplit = Split(expenseTransactionId: other.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let reimb = income("Rimborso Marco", 20, account: acc)
        let pay = moneyPayment(otherSplit, marco, 20, reimb)
        for m in [other, reimb] as [any PersistentModel] { ctx.insert(m) }
        ctx.insert(otherSplit)
        ctx.insert(pay)
        try ctx.save()
        let busy = Fixture(container: container, splits: [otherSplit], payments: [pay], transactions: [plain, plainIncome, other, reimb])
        let outcome2 = assertParity(busy)
        #expect(outcome2[plain.id] == false)
        #expect(outcome2[plainIncome.id] == false)
    }
}
