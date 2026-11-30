import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("SplitDeletion & S-80j Localization", .serialized)
struct SplitDeletionTests {
    private func makeV4Container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    // MARK: - Caso 12 / A9: Eliminazione spesa divisa con rimborsi

    @Test("A9 / Caso 12: elimina spesa divisa tenendo i rimborsi come entrate normali")
    func deleteSplitExpenseKeepReimbursements() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let mainAcc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        let cardAcc = Account(name: "Revolut", type: .carta, initialBalance: 500)
        context.insert(mainAcc)
        context.insert(cardAcc)

        let expense = Transaction(
            name: "Cena pizzeria",
            amount: 80,
            type: .uscita,
            category: "Cibo",
            date: makeDate(2026, 11, 28),
            isDone: true,
            account: mainAcc
        )
        let marco = SplitParticipant(name: "Marco", order: 0)
        let anna = SplitParticipant(name: "Anna", order: 1)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco, anna])

        let reimbTx = Transaction(
            name: "Rimborso · Cena pizzeria · Marco",
            amount: 30,
            type: .entrata,
            category: "Cibo",
            date: makeDate(2026, 11, 29),
            isDone: true,
            account: cardAcc
        )
        let payment = SplitPayment(
            splitId: split.id,
            participantId: marco.id,
            kind: SplitLimits.paymentKindMoney,
            amount: 30,
            transactionId: reimbTx.id,
            date: makeDate(2026, 11, 29)
        )
        context.insert(expense)
        context.insert(split)
        context.insert(reimbTx)
        context.insert(payment)
        try context.save()

        let plan = SplitDeletion.inspectTransactionDeletion(
            transaction: expense,
            splits: [split],
            payments: [payment],
            transactions: [expense, reimbTx]
        )
        guard case .splitExpenseWithReimbursements(_, _, _, let linked) = plan else {
            Issue.record("Atteso .splitExpenseWithReimbursements")
            return
        }
        #expect(linked.map(\.id) == [reimbTx.id])

        #expect(SplitDeletion.deleteSplitExpense(
            expense,
            choice: .keepReimbursements,
            splits: [split],
            payments: [payment],
            transactions: [expense, reimbTx],
            context: context
        ))

        let remainingTxs = try context.fetch(FetchDescriptor<Transaction>())
        let remainingSplits = try context.fetch(FetchDescriptor<Split>())
        let remainingPayments = try context.fetch(FetchDescriptor<SplitPayment>())

        #expect(remainingTxs.map(\.id) == [reimbTx.id])
        #expect(remainingSplits.isEmpty)
        #expect(remainingPayments.isEmpty)
        // Il rimborso resta sul suo conto (I1: saldo reale intatto).
        #expect(cardAcc.currentBalance == 530)
        #expect(mainAcc.currentBalance == 1000)
    }

    @Test("A9 / Caso 12: elimina spesa divisa eliminando anche i rimborsi collegati")
    func deleteSplitExpenseDeleteReimbursements() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let mainAcc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        let cardAcc = Account(name: "Revolut", type: .carta, initialBalance: 500)
        context.insert(mainAcc)
        context.insert(cardAcc)

        let expense = Transaction(
            name: "Cena pizzeria",
            amount: 80,
            type: .uscita,
            category: "Cibo",
            date: makeDate(2026, 11, 28),
            isDone: true,
            account: mainAcc
        )
        let marco = SplitParticipant(name: "Marco", order: 0)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let reimbTx = Transaction(
            name: "Rimborso · Cena pizzeria · Marco",
            amount: 40,
            type: .entrata,
            category: "Cibo",
            date: makeDate(2026, 11, 29),
            isDone: true,
            account: cardAcc
        )
        let payment = SplitPayment(
            splitId: split.id,
            participantId: marco.id,
            kind: SplitLimits.paymentKindMoney,
            amount: 40,
            transactionId: reimbTx.id,
            date: makeDate(2026, 11, 29)
        )
        context.insert(expense)
        context.insert(split)
        context.insert(reimbTx)
        context.insert(payment)
        try context.save()

        #expect(SplitDeletion.deleteSplitExpense(
            expense,
            choice: .deleteReimbursements,
            splits: [split],
            payments: [payment],
            transactions: [expense, reimbTx],
            context: context
        ))

        #expect(try context.fetch(FetchDescriptor<Transaction>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Split>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<SplitPayment>()).isEmpty)
        #expect(cardAcc.currentBalance == 500)
        #expect(mainAcc.currentBalance == 1000)
    }

    @Test("Eliminazione spesa divisa con sole compensazioni (offset) non richiede scelta A9")
    func deleteSplitExpenseWithOffsetOnlyDoesNotRequireConfirmation() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let acc = Account(name: "Principale", type: .conto, initialBalance: 100)
        context.insert(acc)
        let expense = Transaction(name: "Biglietti", amount: 60, type: .uscita, category: "Svago", date: makeDate(2026, 11, 20), isDone: true, account: acc)
        let luca = SplitParticipant(name: "Luca", order: 0)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [luca])
        let offset = SplitPayment(splitId: split.id, participantId: luca.id, kind: SplitLimits.paymentKindOffset, amount: 30, transactionId: nil, date: makeDate(2026, 11, 21))

        context.insert(expense)
        context.insert(split)
        context.insert(offset)
        try context.save()

        let plan = SplitDeletion.inspectTransactionDeletion(
            transaction: expense,
            splits: [split],
            payments: [offset],
            transactions: [expense]
        )
        guard case .splitExpenseWithoutMoneyReimbursements = plan else {
            Issue.record("Atteso .splitExpenseWithoutMoneyReimbursements")
            return
        }
        #expect(!SplitDeletion.requiresConfirmation(for: expense, splits: [split], payments: [offset], transactions: [expense]))
    }

    // MARK: - Caso 13: Eliminazione rimborso da Movimenti

    @Test("Caso 13: eliminazione rimborso calcola il credito riaperto esatto e rimuove movimento + incasso")
    func deleteReimbursementReopensCredit() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let mainAcc = Account(name: "Principale", type: .conto, initialBalance: 1000)
        let cardAcc = Account(name: "Revolut", type: .carta, initialBalance: 200)
        context.insert(mainAcc)
        context.insert(cardAcc)

        let expense = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 28), isDone: true, account: mainAcc)
        let marco = SplitParticipant(name: "Marco", order: 0)
        let anna = SplitParticipant(name: "Anna", order: 1)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco, anna])
        let reimbTx = Transaction(name: "Rimborso · Cena pizzeria · Marco", amount: 30, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 29), isDone: true, account: cardAcc)
        let payment = SplitPayment(splitId: split.id, participantId: marco.id, kind: SplitLimits.paymentKindMoney, amount: 30, transactionId: reimbTx.id, date: makeDate(2026, 11, 29))

        context.insert(expense)
        context.insert(split)
        context.insert(reimbTx)
        context.insert(payment)
        try context.save()

        let plan = SplitDeletion.inspectTransactionDeletion(
            transaction: reimbTx,
            splits: [split],
            payments: [payment],
            transactions: [expense, reimbTx],
            currencyCode: "EUR"
        )
        guard case .reimbursement(_, _, let payerName, let expenseName, let creditAfterDeletion) = plan else {
            Issue.record("Atteso .reimbursement")
            return
        }
        #expect(payerName == "Marco")
        #expect(expenseName == "Cena pizzeria")
        #expect(creditAfterDeletion == Decimal(string: "53.32"))

        #expect(SplitDeletion.deleteReimbursementTransaction(reimbTx, payments: [payment], context: context))

        let remainingTxs = try context.fetch(FetchDescriptor<Transaction>())
        let remainingPayments = try context.fetch(FetchDescriptor<SplitPayment>())
        #expect(remainingTxs.map(\.id) == [expense.id])
        #expect(remainingPayments.isEmpty)

        let rebuilt = SplitSnapshotAdapter.buildIndex(splits: [split], payments: remainingPayments, transactions: remainingTxs, currencyCode: "EUR")
        #expect(rebuilt.result(for: split.id)?.openCredit == Decimal(string: "53.32"))
        #expect(cardAcc.currentBalance == 200)
    }

    // MARK: - §6.4 & Caso 16 & Caso 51

    @Test("§6.4: deleteSplitPayment elimina movimento per money e solo incasso per offset")
    func deleteSplitPaymentMoneyVsOffset() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let acc = Account(name: "Conto", type: .conto, initialBalance: 500)
        context.insert(acc)
        let expense = Transaction(name: "Regalo", amount: 60, type: .uscita, category: "Regali", date: makeDate(2026, 11, 10), isDone: true, account: acc)
        let p1 = SplitParticipant(name: "Marco", order: 0)
        let p2 = SplitParticipant(name: "Anna", order: 1)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [p1, p2])

        let reimbTx = Transaction(name: "Rimborso", amount: 20, type: .entrata, category: "Regali", date: makeDate(2026, 11, 11), isDone: true, account: acc)
        let moneyPay = SplitPayment(splitId: split.id, participantId: p1.id, kind: SplitLimits.paymentKindMoney, amount: 20, transactionId: reimbTx.id, date: makeDate(2026, 11, 11))
        let offsetPay = SplitPayment(splitId: split.id, participantId: p2.id, kind: SplitLimits.paymentKindOffset, amount: 20, transactionId: nil, date: makeDate(2026, 11, 12))

        context.insert(expense)
        context.insert(split)
        context.insert(reimbTx)
        context.insert(moneyPay)
        context.insert(offsetPay)
        try context.save()

        #expect(acc.currentBalance == 460)

        // Elimina offset: saldo del conto invariato (I1).
        #expect(SplitDeletion.deleteSplitPayment(offsetPay, allPayments: [moneyPay, offsetPay], transactions: [expense, reimbTx], context: context))
        #expect(acc.currentBalance == 460)
        #expect(try context.fetch(FetchDescriptor<SplitPayment>()).map(\.id) == [moneyPay.id])

        // Elimina money: elimina anche il movimento di entrata collegato.
        #expect(SplitDeletion.deleteSplitPayment(moneyPay, allPayments: [moneyPay], transactions: [expense, reimbTx], context: context))
        #expect(acc.currentBalance == 440)
        #expect(try context.fetch(FetchDescriptor<SplitPayment>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Transaction>()).map(\.id) == [expense.id])
    }

    @Test("Caso 16: unlinkReimbursement elimina SplitPayment e mantiene l'entrata normale")
    func unlinkReimbursementKeepsIncomeTransaction() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let acc = Account(name: "Conto", type: .conto, initialBalance: 500)
        context.insert(acc)
        let expense = Transaction(name: "Cena", amount: 50, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 10), isDone: true, account: acc)
        let p1 = SplitParticipant(name: "Marco", order: 0)
        let split = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [p1])
        let reimbTx = Transaction(name: "Rimborso", amount: 25, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 11), isDone: true, account: acc)
        let pay = SplitPayment(splitId: split.id, participantId: p1.id, kind: SplitLimits.paymentKindMoney, amount: 25, transactionId: reimbTx.id, date: makeDate(2026, 11, 11))

        context.insert(expense); context.insert(split); context.insert(reimbTx); context.insert(pay)
        try context.save()

        #expect(SplitDeletion.unlinkReimbursement(reimbTx, payments: [pay], context: context))
        #expect(try context.fetch(FetchDescriptor<SplitPayment>()).isEmpty)
        let remainingTxs = try context.fetch(FetchDescriptor<Transaction>())
        #expect(Set(remainingTxs.map(\.id)) == Set([expense.id, reimbTx.id]))
        #expect(acc.currentBalance == 475)
    }

    @Test("Caso 51: deleteDuplicateSplits elimina lo split duplicato e i suoi incassi preservando il vincente")
    func deleteDuplicateSplitsPreservesPrimary() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let acc = Account(name: "Conto", type: .conto, initialBalance: 500)
        context.insert(acc)
        let expense = Transaction(name: "Cena", amount: 60, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 10), isDone: true, account: acc)
        let p1 = SplitParticipant(name: "Marco", order: 0)
        let primary = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [p1], createdAt: makeDate(2026, 11, 10))
        let duplicate = Split(expenseTransactionId: expense.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [p1], createdAt: makeDate(2026, 11, 11))
        let dupPayment = SplitPayment(splitId: duplicate.id, participantId: p1.id, kind: SplitLimits.paymentKindOffset, amount: 30, date: makeDate(2026, 11, 12))

        context.insert(expense); context.insert(primary); context.insert(duplicate); context.insert(dupPayment)
        try context.save()

        let indexBefore = SplitSnapshotAdapter.buildIndex(splits: [primary, duplicate], payments: [dupPayment], transactions: [expense])
        #expect(indexBefore.hasDuplicateSplits(forExpenseId: expense.id))
        #expect(indexBefore.primarySplitIdByExpenseId[expense.id] == primary.id)

        #expect(SplitDeletion.deleteDuplicateSplits(
            forExpenseId: expense.id,
            keepingSplitId: primary.id,
            splits: [primary, duplicate],
            payments: [dupPayment],
            context: context
        ))

        let remainingSplits = try context.fetch(FetchDescriptor<Split>())
        let remainingPayments = try context.fetch(FetchDescriptor<SplitPayment>())
        #expect(remainingSplits.map(\.id) == [primary.id])
        #expect(remainingPayments.isEmpty)
    }

    // MARK: - Casi 19 & 20: Eliminazione conto

    @Test("Casi 19 & 20: eliminazione conto spesa conserva rimborsi su altri conti; eliminazione conto rimborso riapre credito")
    func accountDeletionImpactAndCleanup() throws {
        let container = try makeV4Container()
        let context = container.mainContext

        let accA = Account(name: "Conto A", type: .conto, initialBalance: 1000)
        let accB = Account(name: "Conto B", type: .carta, initialBalance: 200)
        context.insert(accA)
        context.insert(accB)

        // Spesa 1 su A, rimborso su B (caso 19 eliminando A, caso 20 eliminando B)
        let exp1 = Transaction(name: "Cena", amount: 80, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 10), isDone: true, account: accA)
        let marco = SplitParticipant(name: "Marco", order: 0)
        let split1 = Split(expenseTransactionId: exp1.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco])
        let reimb1 = Transaction(name: "Rimborso Cena", amount: 40, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 11), isDone: true, account: accB)
        let pay1 = SplitPayment(splitId: split1.id, participantId: marco.id, kind: SplitLimits.paymentKindMoney, amount: 40, transactionId: reimb1.id, date: makeDate(2026, 11, 11))

        context.insert(exp1); context.insert(split1); context.insert(reimb1); context.insert(pay1)
        try context.save()

        let impactA = SplitDeletion.accountDeletionImpact(account: accA, splits: [split1], payments: [pay1])
        #expect(impactA == .init(splitExpenseCount: 1, reimbursementCount: 0))

        let impactB = SplitDeletion.accountDeletionImpact(account: accB, splits: [split1], payments: [pay1])
        #expect(impactB == .init(splitExpenseCount: 0, reimbursementCount: 1))

        // Caso 20: elimino Conto B (conto del rimborso) → incasso rimosso, spesa su A riapre credito a 40.
        SplitDeletion.stageSplitCleanupForAccountDeletion(account: accB, splits: [split1], payments: [pay1], context: context)
        context.delete(accB)
        try context.save()

        let afterB = try context.fetch(FetchDescriptor<SplitPayment>())
        let txsAfterB = try context.fetch(FetchDescriptor<Transaction>())
        let splitsAfterB = try context.fetch(FetchDescriptor<Split>())
        #expect(afterB.isEmpty)
        #expect(splitsAfterB.map(\.id) == [split1.id])
        #expect(txsAfterB.map(\.id) == [exp1.id])
        let idxAfterB = SplitSnapshotAdapter.buildIndex(splits: splitsAfterB, payments: afterB, transactions: txsAfterB)
        #expect(idxAfterB.result(for: split1.id)?.openCredit == 40)

        // Caso 19: ricreo un rimborso su un nuovo Conto C, poi elimino Conto A (conto spesa) → rimborso su C resta entrata normale!
        let accC = Account(name: "Conto C", type: .contanti, initialBalance: 0)
        context.insert(accC)
        let reimbC = Transaction(name: "Rimborso Contanti", amount: 40, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 12), isDone: true, account: accC)
        let payC = SplitPayment(splitId: split1.id, participantId: marco.id, kind: SplitLimits.paymentKindMoney, amount: 40, transactionId: reimbC.id, date: makeDate(2026, 11, 12))
        context.insert(reimbC); context.insert(payC)
        try context.save()

        SplitDeletion.stageSplitCleanupForAccountDeletion(account: accA, splits: [split1], payments: [payC], context: context)
        context.delete(accA)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<Split>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<SplitPayment>()).isEmpty)
        let remainingAfterA = try context.fetch(FetchDescriptor<Transaction>())
        #expect(remainingAfterA.map(\.id) == [reimbC.id])
        #expect(accC.currentBalance == 40)
    }

    // MARK: - Localizzazione 7 lingue (S-80j)

    @Test("Tutte le chiavi S-80j e il plurale sono presenti e non vuoti nelle 7 lingue")
    func localizationKeysPresentInAllSevenLanguages() throws {
        let langs = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let requiredKeys = [
            "Da recuperare",
            "Dettaglio credito",
            "Da sistemare",
            "Saldato",
            "Archiviato",
            "Registra incasso",
            "Promemoria",
            "Segna saldato",
            "Riapri",
            "Sistema",
            "Altri incassi",
            "Ricevuto più del dovuto",
            "Da chi",
            "Senza movimento di denaro (compensato)",
            "Compensato",
            "Crea conto Contanti",
            "Elimina duplicato",
            "split_row_your_share",
            "split_received_of",
            "split_of_total",
            "split_row_excess",
            "split_person_to_settle",
            "split_status_open",
            "split_detail_total_expense",
            "split_detail_your_share",
            "split_detail_people_header",
            "split_detail_equal_parts",
            "split_detail_custom_parts",
            "split_detail_payments_header",
            "split_detail_swipe_delete",
            "split_detail_no_payments",
            "split_person_owed_received",
            "split_payment_income_row",
            "split_payment_ignored_note",
            "split_payment_excess_badge",
            "split_future_readonly_title",
            "split_future_readonly_message",
            "split_duplicate_message",
            "split_invalid_message",
            "split_share_single_reminder",
            "split_payment_context_subtitle",
            "split_payment_remaining_badge",
            "split_payment_amount_label",
            "split_payment_owed_hint",
            "split_offset_exceeds_remaining",
            "split_payment_excess_warning",
            "split_payment_account_label",
            "split_payment_date_title",
            "split_payment_date_subtitle",
            "split_payment_offset_subtitle",
            "split_payment_cta_with_amount",
            "split_reimbursement_title_format",
            "split_delete_expense_title",
            "split_delete_expense_message",
            "split_delete_reimbursement_title",
            "split_delete_reimbursement_message",
            "split_delete_payment_title",
            "split_delete_offset_message",
            "split_delete_money_payment_message",
            "split_account_delete_impact",
            "split_reimbursement_linked_to",
            "split_unlink_reimbursement",
        ]

        let appBundle = Bundle(for: Split.self)
        for lang in langs {
            let lprojPath = try #require(appBundle.path(forResource: lang, ofType: "lproj"), "Bundle mancante per \(lang)")
            let langBundle = try #require(Bundle(path: lprojPath))
            for key in requiredKeys {
                let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: nil)
                #expect(value != "__MISSING__", "Chiave mancante \(key) in \(lang)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Chiave vuota \(key) in \(lang)")
            }
            for count in [1, 2, 4] {
                let fmt = langBundle.localizedString(forKey: "split_open_credits_count", value: "__MISSING__", table: nil)
                #expect(fmt != "__MISSING__", "Plurale split_open_credits_count mancante in \(lang)")
                let rendered = String.localizedStringWithFormat(fmt, count)
                #expect(rendered.contains("\(count)"), "Plurale non formattato per \(count) in \(lang): \(rendered)")
            }
        }
    }

    @Test("stageRemoveSplits keep vs delete reimbursements preserves expense and shared reimbursements")
    func stageRemoveSplitsRespectsChoice() throws {
        let container = try makeV4Container()
        let context = container.mainContext
        let account = Account(name: "Conto", type: .conto)
        let expenseA = Transaction(name: "Cena A", amount: 80, type: .uscita, category: "Cibo", account: account)
        let expenseB = Transaction(name: "Cena B", amount: 60, type: .uscita, category: "Cibo", account: account)
        let reimbA = Transaction(name: "Rimborso A", amount: 40, type: .entrata, category: "Cibo", account: account)
        let reimbB = Transaction(name: "Rimborso B", amount: 30, type: .entrata, category: "Cibo", account: account)
        let pA = SplitParticipant(name: "Marco", order: 0)
        let pB = SplitParticipant(name: "Anna", order: 0)
        let splitA = Split(expenseTransactionId: expenseA.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [pA])
        let splitB = Split(expenseTransactionId: expenseB.id, mode: SplitLimits.modeEqual, includeMe: true, participants: [pB])
        let payA = SplitPayment(splitId: splitA.id, participantId: pA.id, kind: SplitLimits.paymentKindMoney, amount: 40, transactionId: reimbA.id)
        let payB = SplitPayment(splitId: splitB.id, participantId: pB.id, kind: SplitLimits.paymentKindMoney, amount: 30, transactionId: reimbB.id)
        [account].forEach(context.insert)
        [expenseA, expenseB, reimbA, reimbB].forEach(context.insert)
        [splitA, splitB].forEach(context.insert)
        [payA, payB].forEach(context.insert)
        try context.save()

        // Keep reimbursements on A
        SplitDeletion.stageRemoveSplits(
            forExpenseId: expenseA.id,
            choice: .keepReimbursements,
            splits: [splitA, splitB],
            payments: [payA, payB],
            transactions: [expenseA, expenseB, reimbA, reimbB],
            context: context
        )
        #expect(context.safeSave())

        let txsAfterA = try context.fetch(FetchDescriptor<Transaction>())
        let splitsAfterA = try context.fetch(FetchDescriptor<Split>())
        #expect(txsAfterA.contains { $0.id == expenseA.id })
        #expect(txsAfterA.contains { $0.id == reimbA.id })
        #expect(!splitsAfterA.contains { $0.id == splitA.id })

        // Delete reimbursements on B
        SplitDeletion.stageRemoveSplits(
            forExpenseId: expenseB.id,
            choice: .deleteReimbursements,
            splits: splitsAfterA,
            payments: try context.fetch(FetchDescriptor<SplitPayment>()),
            transactions: txsAfterA,
            context: context
        )
        #expect(context.safeSave())

        let txsAfterB = try context.fetch(FetchDescriptor<Transaction>())
        let splitsAfterB = try context.fetch(FetchDescriptor<Split>())
        let paymentsAfterB = try context.fetch(FetchDescriptor<SplitPayment>())
        #expect(txsAfterB.contains { $0.id == expenseB.id })
        #expect(!txsAfterB.contains { $0.id == reimbB.id })
        #expect(splitsAfterB.isEmpty)
        #expect(paymentsAfterB.isEmpty)
    }

    // MARK: - S-80j2: Duplicate Transaction IDs & A14 Read-Only Future Presentation

    @Test("S-80j2: duplicate Transaction IDs do not crash Home open credits, SplitDetail lookup, or SplitDeletion")
    func duplicateTransactionIdsDoNotCrash() throws {
        let container = try makeV4Container()
        let context = container.mainContext
        let account = Account(name: "Principale", type: .conto, initialBalance: 1000)
        context.insert(account)

        let sharedExpenseId = UUID()
        let sharedReimbId = UUID()
        let expense1 = Transaction(name: "Cena dup 1", amount: 80, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 28), isDone: true, account: account)
        expense1.id = sharedExpenseId
        let expense2 = Transaction(name: "Cena dup 2", amount: 80, type: .uscita, category: "Cibo", date: makeDate(2026, 11, 28), isDone: true, account: account)
        expense2.id = sharedExpenseId

        let reimb1 = Transaction(name: "Rimborso dup 1", amount: 26.66, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 28), isDone: true, account: account)
        reimb1.id = sharedReimbId
        let reimb2 = Transaction(name: "Rimborso dup 2", amount: 26.66, type: .entrata, category: "Cibo", date: makeDate(2026, 11, 28), isDone: true, account: account)
        reimb2.id = sharedReimbId

        let marco = SplitParticipant(name: "Marco", order: 0)
        let anna = SplitParticipant(name: "Anna", order: 1)
        let split = Split(expenseTransactionId: sharedExpenseId, mode: SplitLimits.modeEqual, includeMe: true, participants: [marco, anna])
        let payment = SplitPayment(splitId: split.id, participantId: marco.id, kind: SplitLimits.paymentKindMoney, amount: 26.66, transactionId: sharedReimbId)

        [expense1, expense2, reimb1, reimb2].forEach(context.insert)
        context.insert(split)
        context.insert(payment)
        try context.save()

        let allTxs = [expense1, expense2, reimb1, reimb2]
        let allSplits = [split]
        let allPayments = [payment]

        // 1. SplitIndex + Home txById lookup with duplicate IDs must not crash
        let index = SplitSnapshotAdapter.buildIndex(splits: allSplits, payments: allPayments, transactions: allTxs, currencyCode: "EUR")
        let result = try #require(index.result(for: split.id))
        #expect(result.isValid)
        #expect(result.openCredit == Decimal(string: "26.66")!)

        // Home open-credit builder & SplitDetail txById lookup with duplicate IDs must not crash
        let homeOpenCredits = DashboardView.openCreditPairs(splitIndex: index, transactions: allTxs)
        #expect(homeOpenCredits.count == 1)
        #expect(homeOpenCredits[0].0.splitId == split.id)
        let detailTxById = SplitDetailView.transactionsById(allTxs)
        #expect(detailTxById[sharedExpenseId] != nil)
        #expect(detailTxById[sharedReimbId] != nil)

        // 2. RowLookup & SplitDeletion inspection with duplicate IDs must not crash
        let rowLookup = SplitDeletion.makeRowLookup(splits: allSplits, payments: allPayments, transactions: allTxs)
        #expect(rowLookup.requiresConfirmation(for: sharedExpenseId))
        #expect(rowLookup.requiresConfirmation(for: sharedReimbId))
        #expect(rowLookup.detailTarget(for: expense1, splitIndex: index) == split.id)
        #expect(rowLookup.detailTarget(for: reimb1, splitIndex: index) == split.id)

        let planExpense = SplitDeletion.inspectTransactionDeletion(
            transaction: expense1,
            splits: allSplits,
            payments: allPayments,
            transactions: allTxs
        )
        if case .splitExpenseWithReimbursements = planExpense {
            // expected
        } else {
            Issue.record("Atteso .splitExpenseWithReimbursements anche con Transaction.id duplicati")
        }

        let planReimb = SplitDeletion.inspectTransactionDeletion(
            transaction: reimb1,
            splits: allSplits,
            payments: allPayments,
            transactions: allTxs
        )
        if case .reimbursement = planReimb {
            // expected
        } else {
            Issue.record("Atteso .reimbursement anche con Transaction.id duplicati")
        }
    }

    @Test("S-80j2 A14: future schemaVersion split maps to .readOnlyFuture presentation, not .invalid")
    func readOnlyFuturePresentationIsNotInvalid() {
        let expense = Transaction(name: "Spesa futura", amount: 100, type: .uscita, category: "Cibo")
        let futureSplit = Split(
            expenseTransactionId: expense.id,
            schemaVersion: 2,
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [SplitParticipant(name: "Marco", order: 0)]
        )
        let index = SplitSnapshotAdapter.buildIndex(splits: [futureSplit], payments: [], transactions: [expense], currencyCode: "EUR")
        let presentation = MovementRow.SplitPresentation.make(for: expense, splitIndex: index, money: { $0.currencyFormatted })
        if case .readOnlyFuture = presentation?.role {
            // expected
        } else {
            Issue.record("Uno split con schemaVersion > 1 deve produrre .readOnlyFuture, non .invalid")
        }
    }
}
