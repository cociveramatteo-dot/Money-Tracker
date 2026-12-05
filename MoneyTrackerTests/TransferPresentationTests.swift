import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
struct TransferPresentationTests {
    @Test("Vecchi e nuovi giroconti appaiono una volta con il percorso fra conti")
    func pairedTransferPresentation() {
        let from = Account(name: "Intesa", type: .conto, initialBalance: 100)
        let to = Account(name: "PayPal", type: .conto, initialBalance: 50)
        let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        let group = UUID().uuidString
        let debit = Transaction(name: "Trasferimento → PayPal", amount: 25, type: .uscita, date: day,
                                isTransfer: true, transferGroupId: group, account: from)
        let credit = Transaction(name: "Trasferimento ← Intesa", amount: 25, type: .entrata, date: day.addingTimeInterval(7200),
                                 isTransfer: true, transferGroupId: group.lowercased(), account: to)
        #expect(TransferPresentation.pairedLeg(of: debit, in: [debit, credit])?.id == credit.id)
        let first = TransferPresentation.Index([credit, debit])
        #expect(first.oneRowPerTransfer(in: [credit, debit]).map(\.id) == [debit.id])
        #expect(first.oneRowPerTransfer(in: [credit]).map(\.id) == [debit.id])
        #expect(first.presentation(for: credit)?.customTitle == nil)
        #expect(first.presentation(for: debit)?.route == "Intesa → PayPal")

        debit.name = "Fondo viaggio"
        credit.name = "Fondo viaggio"
        let named = TransferPresentation.Index([debit, credit])
        #expect(named.presentation(for: debit)?.title == "Fondo viaggio")
        #expect(named.presentation(for: credit)?.matches("PayPal") == true)
        debit.name = "Trasferimento → Weekend"
        credit.name = debit.name
        #expect(named.presentation(for: debit)?.title == "Trasferimento → Weekend")

        credit.amount = 20
        let inconsistent = TransferPresentation.Index([debit, credit])
        #expect(inconsistent.oneRowPerTransfer(in: [debit, credit]).count == 2)
    }

    @Test("Righe incoerenti non sono gemelle per modifica, completamento o eliminazione")
    func ambiguousGroupDoesNotSelectAnotherMovement() throws {
        let group = UUID().uuidString
        let date = Date()
        let debit = Transaction(name: "Uscita", amount: 25, type: .uscita, date: date,
                                isTransfer: true, transferGroupId: group)
        let credit = Transaction(name: "Entrata", amount: 25, type: .entrata, date: date,
                                 isTransfer: true, transferGroupId: group.lowercased())
        let unrelated = Transaction(name: "Spesa", amount: 25, type: .uscita, date: date,
                                   transferGroupId: group)
        let ambiguous = [debit, credit, unrelated]
        #expect(TransferPresentation.pairedLeg(of: debit, in: ambiguous) == nil)
        #expect(TransferPresentation.Index(ambiguous).oneRowPerTransfer(in: ambiguous).count == 3)

        credit.isDone = !debit.isDone
        #expect(TransferPresentation.pairedLeg(of: debit, in: [debit, credit]) == nil)
        credit.isDone = debit.isDone
        credit.amount = 40
        #expect(TransferPresentation.pairedLeg(of: debit, in: [debit, credit]) == nil)

        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        for row in ambiguous { context.insert(row) }
        try context.save()
        #expect(SplitDeletion.deleteStandardTransaction(debit, allTransactions: ambiguous, context: context))
        #expect(Set(try context.fetch(FetchDescriptor<Transaction>()).map(\.id)) == [credit.id, unrelated.id])
    }

    @Test("Un giroconto da notifica con date diverse mantiene la stessa coppia")
    func bankTransferWithDifferentDatesKeepsLinkedLegs() {
        let group = UUID()
        let debit = Transaction(name: "Giro", amount: 25, type: .uscita, date: Date(),
                                isTransfer: true, transferGroupId: group.uuidString)
        let credit = Transaction(name: "Giro", amount: 25, type: .entrata, date: debit.date.addingTimeInterval(172_800),
                                 isTransfer: true, transferGroupId: group.uuidString.lowercased())
        debit.id = BankTransferDraft.legID(group, credit: false)
        credit.id = BankTransferDraft.legID(group, credit: true)
        let ledger = [debit, credit]
        #expect(TransferPresentation.pairedLeg(of: debit, in: ledger)?.id == credit.id)
        #expect(TransferPresentation.Index(ledger).oneRowPerTransfer(in: ledger).count == 1)
    }

    @Test("Il pianificato resta fuori dai saldi attesi, il giroconto effettuato aggiorna entrambi i conti")
    func balancesWithOneExcludedAccount() throws {
        let schema = Schema(versionedSchema: SchemaV4.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration.isolatedInMemory(schema: schema))
        let context = container.mainContext
        let day = Date()
        let from = Account(name: "Conto", type: .conto, initialBalance: 100)
        let to = Account(name: "Risparmio", type: .risparmio, initialBalance: 50, isExcludedFromTotal: true)
        context.insert(from)
        context.insert(to)
        let group = UUID().uuidString
        let debit = Transaction(name: "Giro", amount: 25, type: .uscita, date: day, isDone: false,
                                isTransfer: true, transferGroupId: group, account: from)
        let credit = Transaction(name: "Giro", amount: 25, type: .entrata, date: day, isDone: false,
                                 isTransfer: true, transferGroupId: group, account: to)
        context.insert(debit)
        context.insert(credit)
        try context.save()
        #expect(MonthlyPlannedBalance.expected(for: from, day: day) == 100)
        #expect(MonthlyPlannedBalance.expected(for: to, day: day) == 50)
        debit.isDone = true
        credit.isDone = true
        #expect(context.safeSave())
        #expect(from.currentBalance == 75)
        #expect(to.currentBalance == 75)
        #expect(MonthlyPlannedBalance.expected(for: from, day: day) == 75)
    }
}
