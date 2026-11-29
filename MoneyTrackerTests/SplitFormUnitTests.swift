import Foundation
import Testing
@testable import MoneyTracker

@Suite("Split Form & Editor (S-80i1)")
@MainActor
struct SplitFormUnitTests {

    @Test("Error evaluation reports both sum excess and invalid participant without negative user share")
    func validationMessagesDetailWhoAndHowMuch() {
        var draft = SplitEditorDraft()
        draft.mode = SplitLimits.modeCustom
        draft.includeMe = true
        draft.participants = [
            SplitEditorParticipant(name: "Marco", owedText: "45"),
            SplitEditorParticipant(name: "Marco", owedText: "40"),
            SplitEditorParticipant(name: "", owedText: "12,5a")
        ]

        let eval = draft.evaluate(
            amount: Decimal(80),
            expenseId: UUID(),
            expenseDate: Date(),
            isDone: true,
            templateId: "",
            recurringFrequency: "",
            existingSplit: nil,
            payments: [],
            transactions: [],
            currencyCode: "EUR"
        )

        #expect(eval.validationKey == "split_error_invalid_quote")
        #expect(eval.secondaryValidationKey == "split_error_sum_exceeds")
        #expect(eval.requestedUserShare == 0)
        #expect(eval.validationMessages.count == 2)
        // First message: sum exceeds by 5 (85 of 80)
        #expect(eval.validationMessages[0].contains("5"))
        #expect(eval.validationMessages[0].contains("85"))
        #expect(eval.validationMessages[0].contains("80"))
        // Second message: invalid quote on Persona 3
        let persona3 = String(format: NSLocalizedString("split_person_placeholder", comment: ""), 3)
        #expect(eval.validationMessages[1].contains(persona3))
    }

    @Test("recentParticipantNames preserves most-recent split order and deduplicates normalized names")
    func recentNamesOrderedByRecency() {
        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_100_000)

        let oldSplit = Split(
            expenseTransactionId: UUID(),
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [
                SplitParticipant(name: "Elena", order: 0),
                SplitParticipant(name: "Marco", order: 1)
            ],
            createdAt: olderDate
        )
        let newSplit = Split(
            expenseTransactionId: UUID(),
            mode: SplitLimits.modeEqual,
            includeMe: true,
            participants: [
                SplitParticipant(name: "Giulia", order: 1),
                SplitParticipant(name: "marco ", order: 0)
            ],
            createdAt: newerDate
        )

        let recent = AddTransactionView.recentParticipantNames(from: [oldSplit, newSplit], limit: 5)
        #expect(recent == ["marco", "Giulia", "Elena"])
    }
}
