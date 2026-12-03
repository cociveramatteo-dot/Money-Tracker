package com.bucktrail.android.ui.splits

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SplitCreditsActionsR12Test {
    @Test
    fun canTogglePlannedOnlyForNonFixedExpenses() {
        assertTrue(SplitCreditsActions.canTogglePlanned(isFixed = false))
        assertFalse(SplitCreditsActions.canTogglePlanned(isFixed = true))
    }
}
