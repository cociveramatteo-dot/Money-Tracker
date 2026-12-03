package com.bucktrail.android.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.math.BigDecimal

/** R-14: Categorie conto separate (Liquidità · Risparmi · Investimenti). */
@Serializable
enum class AccountCategoryGroup(val raw: String) {
    LIQUIDITY("liquidity"),
    SAVINGS("savings"),
    INVESTMENTS("investments");

    companion object {
        val defaultOrder: List<AccountCategoryGroup> = listOf(LIQUIDITY, SAVINGS, INVESTMENTS)

        fun fromRaw(raw: String): AccountCategoryGroup? = entries.firstOrNull { it.raw == raw }

        fun groupFor(type: AccountType): AccountCategoryGroup = when (type) {
            AccountType.Cash, AccountType.Card, AccountType.Checking -> LIQUIDITY
            AccountType.Savings -> SAVINGS
            AccountType.Investment -> INVESTMENTS
        }

        fun normalizeLegacyAccountType(raw: String): String {
            val trimmed = raw.trim()
            val lowered = trimmed.lowercase()
            return if (lowered == "risparmio e investimenti" || lowered == "risparmi e investimenti") {
                AccountType.Savings.raw
            } else {
                trimmed
            }
        }

        fun groupForRawType(raw: String): AccountCategoryGroup =
            groupFor(AccountType.from(normalizeLegacyAccountType(raw)))
    }
}

enum class HomeAccountSortMode(val raw: String) {
    CUSTOM("custom"),
    BALANCE_DESC("balance_desc"),
    BALANCE_ASC("balance_asc"),
    NAME_ASC("name_asc"),
    NAME_DESC("name_desc");

    companion object {
        fun fromRaw(raw: String): HomeAccountSortMode = entries.firstOrNull { it.raw == raw } ?: CUSTOM
    }
}

@Serializable
enum class AccountsDisplayMode(val raw: String) {
    BY_CATEGORY("by_category"),
    FLAT("flat");
}

@Serializable
enum class AccountGroupSortMode(val raw: String) {
    CUSTOM("custom"),
    AMOUNT_DESC("amount_desc"),
    AMOUNT_ASC("amount_asc");

    fun toggledAmountDirection(): AccountGroupSortMode = when (this) {
        AMOUNT_DESC -> AMOUNT_ASC
        AMOUNT_ASC, CUSTOM -> AMOUNT_DESC
    }
}

@Serializable
data class AccountsTabOrderState(
    val mode: AccountsDisplayMode = AccountsDisplayMode.BY_CATEGORY,
    val categoryOrder: List<AccountCategoryGroup> = AccountCategoryGroup.defaultOrder,
    val categorySortModes: Map<String, AccountGroupSortMode> = emptyMap(),
    val categoryCustomIds: Map<String, List<String>> = emptyMap(),
    val flatSortMode: AccountGroupSortMode = AccountGroupSortMode.CUSTOM,
    val flatCustomIds: List<String> = emptyList(),
    val archivedSortMode: AccountGroupSortMode = AccountGroupSortMode.CUSTOM,
    val archivedCustomIds: List<String> = emptyList(),
) {
    val normalizedCategoryOrder: List<AccountCategoryGroup>
        get() {
            val out = mutableListOf<AccountCategoryGroup>()
            categoryOrder.forEach { if (it !in out) out.add(it) }
            AccountCategoryGroup.defaultOrder.forEach { if (it !in out) out.add(it) }
            return out
        }

    fun sortModeFor(group: AccountCategoryGroup): AccountGroupSortMode =
        categorySortModes[group.raw] ?: AccountGroupSortMode.CUSTOM

    fun withSortMode(group: AccountCategoryGroup, mode: AccountGroupSortMode): AccountsTabOrderState =
        copy(categorySortModes = categorySortModes + (group.raw to mode))

    fun customIdsFor(group: AccountCategoryGroup): List<String> =
        categoryCustomIds[group.raw].orEmpty()

    fun withCustomIds(group: AccountCategoryGroup, ids: List<String>): AccountsTabOrderState =
        copy(categoryCustomIds = categoryCustomIds + (group.raw to ids))

    fun encodeJson(): String = codec.encodeToString(this)

    companion object {
        const val STORAGE_KEY = "accountsTabOrderStateV5"
        private val codec = Json { ignoreUnknownKeys = true; encodeDefaults = true }

        fun decode(raw: String): AccountsTabOrderState {
            if (raw.isBlank()) return AccountsTabOrderState()
            return runCatching { codec.decodeFromString<AccountsTabOrderState>(raw) }.getOrDefault(AccountsTabOrderState())
        }
    }
}

object AccountOrdering {
    fun <T> orderHome(
        accounts: List<T>,
        savedIds: List<String>,
        mode: HomeAccountSortMode,
        id: (T) -> String,
        name: (T) -> String,
        balance: (T) -> BigDecimal,
    ): List<T> {
        val visible = if (savedIds.isEmpty()) {
            accounts
        } else {
            val map = accounts.associateBy(id)
            val matched = savedIds.mapNotNull { map[it] }
            matched.ifEmpty { accounts }
        }
        return when (mode) {
            HomeAccountSortMode.CUSTOM -> {
                if (savedIds.isEmpty()) visible.sortedByDescending(balance).take(3) else visible
            }
            HomeAccountSortMode.BALANCE_DESC -> visible.sortedWith(
                compareByDescending<T>(balance).thenBy { name(it).lowercase() },
            )
            HomeAccountSortMode.BALANCE_ASC -> visible.sortedWith(
                compareBy<T>(balance).thenBy { name(it).lowercase() },
            )
            HomeAccountSortMode.NAME_ASC -> visible.sortedBy { name(it).lowercase() }
            HomeAccountSortMode.NAME_DESC -> visible.sortedByDescending { name(it).lowercase() }
        }
    }

    fun <T> orderList(
        accounts: List<T>,
        sortMode: AccountGroupSortMode,
        customIds: List<String>,
        id: (T) -> String,
        name: (T) -> String,
        balance: (T) -> BigDecimal,
        isExcluded: (T) -> Boolean,
    ): List<T> = when (sortMode) {
        AccountGroupSortMode.AMOUNT_DESC -> accounts.sortedWith(
            compareByDescending<T>(balance).thenBy { name(it).lowercase() },
        )
        AccountGroupSortMode.AMOUNT_ASC -> accounts.sortedWith(
            compareBy<T>(balance).thenBy { name(it).lowercase() },
        )
        AccountGroupSortMode.CUSTOM -> {
            if (customIds.isEmpty()) {
                AccountEditing.includedFirst(accounts, isExcluded)
            } else {
                val rank = customIds.withIndex().associate { it.value to it.index }
                accounts.withIndex().sortedWith(
                    compareBy<IndexedValue<T>> { rank[id(it.value)] ?: Int.MAX_VALUE }.thenBy { it.index },
                ).map { it.value }
            }
        }
    }

    fun <T> orderedGroups(
        activeAccounts: List<T>,
        state: AccountsTabOrderState,
        id: (T) -> String,
        name: (T) -> String,
        group: (T) -> AccountCategoryGroup,
        balance: (T) -> BigDecimal,
        isExcluded: (T) -> Boolean,
    ): List<Pair<AccountCategoryGroup, List<T>>> =
        state.normalizedCategoryOrder.mapNotNull { cat ->
            val subset = activeAccounts.filter { group(it) == cat }
            if (subset.isEmpty()) null
            else cat to orderList(
                accounts = subset,
                sortMode = state.sortModeFor(cat),
                customIds = state.customIdsFor(cat),
                id = id, name = name, balance = balance, isExcluded = isExcluded,
            )
        }

    /** Sposta un conto strettamente dentro la propria categoria (non può uscire dalla categoria). */
    fun moveWithinCategory(
        ids: List<String>,
        allowedIdsInCategory: Set<String>,
        fromIndex: Int,
        toIndex: Int,
    ): List<String> {
        val filtered = ids.filter { it in allowedIdsInCategory }.toMutableList()
        if (fromIndex !in filtered.indices || toIndex !in filtered.indices || fromIndex == toIndex) {
            return filtered
        }
        val item = filtered.removeAt(fromIndex)
        filtered.add(toIndex, item)
        return filtered
    }
}
