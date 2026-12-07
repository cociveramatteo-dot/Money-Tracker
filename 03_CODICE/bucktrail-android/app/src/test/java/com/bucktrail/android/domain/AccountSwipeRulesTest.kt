package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** S-91u: fissa la parità delle direzioni di swipe tra Conti e Movimenti. */
class AccountSwipeRulesTest {

    @Test
    fun activeAccountDeleteMatchesMovementDeleteDirectionColorAndConfirmation() {
        val movement = SwipeRules.movementSpec(
            canToggleDone = true,
            isDone = false,
            canMarkForReimbursement = false,
        )
        val account = SwipeRules.accountSpec(isArchived = false)

        assertEquals(1, movement.trailing.size)
        assertEquals(1, account.trailing.size)

        val mvDelete = movement.trailing.single()
        val accDelete = account.trailing.single()

        assertEquals(MovementSwipeAction.DELETE, mvDelete.action)
        assertEquals(AccountSwipeAction.DELETE, accDelete.action)
        assertEquals(SwipeEdge.TRAILING, mvDelete.edge)
        assertEquals(mvDelete.edge, accDelete.edge)
        assertEquals(mvDelete.allowsFullSwipe, accDelete.allowsFullSwipe)
        assertFalse(accDelete.allowsFullSwipe)
        assertEquals(mvDelete.tone, accDelete.tone)
        assertEquals(SwipeTone.DANGER, accDelete.tone)
        assertEquals(mvDelete.iconName, accDelete.iconName)
        assertEquals("trash", accDelete.iconName)
    }

    @Test
    fun activeAccountHasNoLeadingEditSwipeOppositeToMovements() {
        val account = SwipeRules.accountSpec(isArchived = false)
        assertTrue(account.leading.isEmpty())
        assertNotEquals(SwipeRules.primaryEdge, SwipeRules.deleteEdge)
        assertEquals(SwipeEdge.LEADING, SwipeRules.primaryEdge)
        assertEquals(SwipeEdge.TRAILING, SwipeRules.deleteEdge)
    }

    @Test
    fun archivedAccountExposesNoSwipeActions() {
        val archived = SwipeRules.accountSpec(isArchived = true)
        assertTrue(archived.leading.isEmpty())
        assertTrue(archived.trailing.isEmpty())
    }

    @Test
    fun movementLeadingSpecPreservesExistingOrderAndTones() {
        val plannedWithMark = SwipeRules.movementSpec(
            canToggleDone = true,
            isDone = false,
            canMarkForReimbursement = true,
        )
        assertEquals(
            listOf(MovementSwipeAction.CONFIRM, MovementSwipeAction.MARK_FOR_REIMBURSEMENT),
            plannedWithMark.leading.map { it.action },
        )
        assertTrue(plannedWithMark.leading.all { it.edge == SwipeEdge.LEADING && it.allowsFullSwipe })
        assertEquals(SwipeTone.ACCENT, plannedWithMark.leading[0].tone)
        assertEquals(SwipeTone.PLANNED, plannedWithMark.leading[1].tone)

        val doneFixed = SwipeRules.movementSpec(
            canToggleDone = true,
            isDone = true,
            canMarkForReimbursement = false,
        )
        assertEquals(listOf(MovementSwipeAction.MARK_PLANNED), doneFixed.leading.map { it.action })
        assertEquals(SwipeTone.SMOKE, doneFixed.leading.single().tone)
        assertEquals("clock", doneFixed.leading.single().iconName)

        val doneMarkOnly = SwipeRules.movementSpec(
            canToggleDone = false,
            isDone = true,
            canMarkForReimbursement = true,
        )
        assertEquals(listOf(MovementSwipeAction.MARK_FOR_REIMBURSEMENT), doneMarkOnly.leading.map { it.action })

        val doneRegular = SwipeRules.movementSpec(
            canToggleDone = false,
            isDone = true,
            canMarkForReimbursement = false,
        )
        assertTrue(doneRegular.leading.isEmpty())
        assertEquals(1, doneRegular.trailing.size)
    }
}
