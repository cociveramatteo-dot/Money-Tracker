import SwiftUI
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Swipe Rules Parity Conti ↔ Movimenti (S-91u)")
struct SwipeRulesTests {

    @Test("Conto attivo: Elimina su trailing con stesso lato, colore, icona e no full-swipe dei Movimenti")
    func activeAccountDeleteMatchesMovementDelete() throws {
        let movement = SwipeRules.movementSpec(
            canToggleDone: true,
            isDone: false,
            canMarkForReimbursement: false
        )
        let account = SwipeRules.accountSpec(isArchived: false)

        #expect(movement.trailing.count == 1)
        #expect(account.trailing.count == 1)

        let mvDelete = try #require(movement.trailing.first)
        let accDelete = try #require(account.trailing.first)

        #expect(mvDelete.action == .delete)
        #expect(accDelete.action == .delete)
        #expect(mvDelete.edge == .trailing)
        #expect(accDelete.edge == mvDelete.edge)
        #expect(accDelete.edge.horizontalEdge == .trailing)
        #expect(accDelete.allowsFullSwipe == mvDelete.allowsFullSwipe)
        #expect(accDelete.allowsFullSwipe == false)
        #expect(accDelete.tone == mvDelete.tone)
        #expect(accDelete.tone == .danger)
        #expect(accDelete.systemImage == mvDelete.systemImage)
        #expect(accDelete.systemImage == "trash")
    }

    @Test("Conto attivo: nessun leading swipe (Modifica resta sul tap/menu, mai opposto a Movimenti)")
    func activeAccountHasNoLeadingEditSwipe() {
        let account = SwipeRules.accountSpec(isArchived: false)
        #expect(account.leading.isEmpty)
        #expect(SwipeRules.primaryEdge == .leading)
        #expect(SwipeRules.deleteEdge == .trailing)
        #expect(SwipeRules.primaryEdge != SwipeRules.deleteEdge)
    }

    @Test("Conto archiviato: nessuna azione di swipe (azioni nel menu contestuale)")
    func archivedAccountHasNoSwipeActions() {
        let archived = SwipeRules.accountSpec(isArchived: true)
        #expect(archived.leading.isEmpty)
        #expect(archived.trailing.isEmpty)
    }

    @Test("Movimenti: ordine, lato, full-swipe, icone e colori invariati")
    func movementLeadingSpecPreservesExistingOrderAndTones() {
        let plannedWithMark = SwipeRules.movementSpec(
            canToggleDone: true,
            isDone: false,
            canMarkForReimbursement: true
        )
        #expect(plannedWithMark.leading.map(\.action) == [.confirm, .markForReimbursement])
        #expect(plannedWithMark.leading.allSatisfy { $0.edge == .leading && $0.allowsFullSwipe })
        #expect(plannedWithMark.leading[0].tone == .accent)
        #expect(plannedWithMark.leading[0].systemImage == "checkmark.circle.fill")
        #expect(plannedWithMark.leading[1].tone == .planned)
        #expect(plannedWithMark.leading[1].systemImage == "person.2.fill")

        let doneFixed = SwipeRules.movementSpec(
            canToggleDone: true,
            isDone: true,
            canMarkForReimbursement: false
        )
        #expect(doneFixed.leading.map(\.action) == [.markPlanned])
        #expect(doneFixed.leading.first?.tone == .smoke)
        #expect(doneFixed.leading.first?.systemImage == "clock")

        let doneMarkOnly = SwipeRules.movementSpec(
            canToggleDone: false,
            isDone: true,
            canMarkForReimbursement: true
        )
        #expect(doneMarkOnly.leading.map(\.action) == [.markForReimbursement])

        let doneRegular = SwipeRules.movementSpec(
            canToggleDone: false,
            isDone: true,
            canMarkForReimbursement: false
        )
        #expect(doneRegular.leading.isEmpty)
        #expect(doneRegular.trailing.count == 1)

        #expect(SwipeRules.canToggleDone(isFixed: true, isDone: true) == true)
        #expect(SwipeRules.canToggleDone(isFixed: false, isDone: false) == true)
        #expect(SwipeRules.canToggleDone(isFixed: false, isDone: true, isFutureDate: true) == true)
        #expect(SwipeRules.canToggleDone(isFixed: false, isDone: true, isFutureDate: false) == false)
    }
}
