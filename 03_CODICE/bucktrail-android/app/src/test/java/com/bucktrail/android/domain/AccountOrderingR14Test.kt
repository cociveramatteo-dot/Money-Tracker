package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Test
import java.math.BigDecimal

class AccountOrderingR14Test {
    private data class MockAcc(
        val id: String,
        val name: String,
        val type: AccountType,
        val balance: BigDecimal,
        val excluded: Boolean,
    )

    @Test
    fun homeSortKeepsLegacyDirections() {
        assertEquals(HomeAccountSortMode.CUSTOM, HomeAccountSortMode.fromRaw("custom"))
        assertEquals(HomeAccountSortMode.BALANCE_DESC, HomeAccountSortMode.fromRaw("balance_desc"))
        assertEquals(HomeAccountSortMode.BALANCE_ASC, HomeAccountSortMode.fromRaw("balance_asc"))
        assertEquals(HomeAccountSortMode.NAME_ASC, HomeAccountSortMode.fromRaw("name_asc"))
        assertEquals(HomeAccountSortMode.NAME_DESC, HomeAccountSortMode.fromRaw("name_desc"))
        assertEquals(HomeAccountSortMode.CUSTOM, HomeAccountSortMode.fromRaw("unknown"))
    }

    @Test
    fun separatesSavingsAndInvestmentsOrdersCategoriesAndEnforcesCategoryContainment() {
        val a1 = MockAcc("1", "Conto B", AccountType.Checking, BigDecimal("500.00"), false)
        val a2 = MockAcc("2", "Carta A", AccountType.Card, BigDecimal("1200.00"), true)
        val a3 = MockAcc("3", "Deposito", AccountType.Savings, BigDecimal("3000.00"), false)
        val a4 = MockAcc("4", "ETF", AccountType.Investment, BigDecimal("7000.00"), false)
        val all = listOf(a1, a2, a3, a4)

        val state = AccountsTabOrderState(
            categoryOrder = listOf(AccountCategoryGroup.INVESTMENTS, AccountCategoryGroup.SAVINGS, AccountCategoryGroup.LIQUIDITY),
            categorySortModes = mapOf(AccountCategoryGroup.LIQUIDITY.raw to AccountGroupSortMode.AMOUNT_DESC),
        )
        val groups = AccountOrdering.orderedGroups(
            activeAccounts = all,
            state = state,
            id = { it.id },
            name = { it.name },
            group = { AccountCategoryGroup.groupFor(it.type) },
            balance = { it.balance },
            isExcluded = { it.excluded },
        )
        assertEquals(listOf(AccountCategoryGroup.INVESTMENTS, AccountCategoryGroup.SAVINGS, AccountCategoryGroup.LIQUIDITY), groups.map { it.first })
        assertEquals(listOf("2", "1"), groups[2].second.map { it.id })

        // Conto non può uscire dalla propria categoria
        val moved = AccountOrdering.moveWithinCategory(listOf("1", "2", "4"), setOf("1", "2"), 0, 1)
        assertEquals(listOf("2", "1"), moved)

        // Flat asc include esclusi
        val flatAsc = AccountOrdering.orderList(all, AccountGroupSortMode.AMOUNT_ASC, emptyList(), { it.id }, { it.name }, { it.balance }, { it.excluded })
        assertEquals(listOf("1", "2", "3", "4"), flatAsc.map { it.id })

        // Home sort modes
        val homeByName = AccountOrdering.orderHome(listOf(a1, a3, a4), listOf("1", "3", "4"), HomeAccountSortMode.NAME_ASC, { it.id }, { it.name }, { it.balance })
        assertEquals(listOf("Conto B", "Deposito", "ETF"), homeByName.map { it.name })
        val homeByBal = AccountOrdering.orderHome(listOf(a1, a3, a4), listOf("1", "3", "4"), HomeAccountSortMode.BALANCE_DESC, { it.id }, { it.name }, { it.balance })
        assertEquals(listOf("4", "3", "1"), homeByBal.map { it.id })

        // Legacy normalization
        assertEquals("Risparmio", AccountCategoryGroup.normalizeLegacyAccountType("Risparmio e investimenti"))
        assertEquals("Investimento", AccountCategoryGroup.normalizeLegacyAccountType("Investimento"))
    }
}
