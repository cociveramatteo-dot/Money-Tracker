package com.bucktrail.android.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "bucktrail_prefs")

/** Preferenze locali (UserDefaults iOS, §2); non sincronizzate. */
data class PrefsState(
    val currencyCode: String = "EUR",
    val notificationsEnabled: Boolean = true,
    /** Falso al primo avvio: la chiave `notificationsEnabled` non esiste ancora e va chiesto il permesso. */
    val notificationsDecided: Boolean = true,
    val demoModeEnabled: Boolean = false,
    val appLockEnabled: Boolean = false,
    val hideBalance: Boolean = false,
    /** UUID separati da virgola, nell'ordine scelto per la Home. */
    val homeAccountOrderedShown: String = "",
    val showFixedExpensesTotal: Boolean = true,
    val showFixedIncomeTotal: Boolean = true,
    val splitsIncludeInForecast: Boolean = true,
    val splitsReminderDays: Int = 0,
    val homeOpenCreditsExpanded: Boolean = false,
    val txFilterMin: String = "",
    val txFilterMax: String = "",
    val txFilterUseDates: Boolean = false,
    /** `balanceThreshold_<accountId>` -> stringa `fixedFractionString` ("0.00" = disattivata). */
    val balanceThresholds: Map<String, String> = emptyMap(),
    val demoSeedVersion: Int = 0,
    val overdueConfirmDelay: String = "next_day",
    /** R-13: ID dei conti collegati alle notifiche bancarie. */
    val accountBankNotifIds: Set<String> = emptySet(),
    /** R-14: Modalità ordinamento Home + JSON ordinamento Conti. */
    val homeAccountSortMode: String = "custom",
    val accountsTabOrderJson: String = "",
) {
    val homeAccountIds: List<String> get() = homeAccountOrderedShown.split(",").filter { it.isNotBlank() }
}

class AppPrefs(private val context: Context) {
    private object K {
        val currency = stringPreferencesKey("currencyCode")
        val notifications = booleanPreferencesKey("notificationsEnabled")
        val demo = booleanPreferencesKey("demoModeEnabled")
        val lock = booleanPreferencesKey("appLockEnabled")
        val demoSeed = intPreferencesKey("demoSeedVersion")
        val hide = booleanPreferencesKey("hideBalance")
        val homeAccounts = stringPreferencesKey("homeAccountOrderedShown")
        val fixedExp = booleanPreferencesKey("showFixedExpensesTotal")
        val fixedInc = booleanPreferencesKey("showFixedIncomeTotal")
        val splitsIncludeInForecast = booleanPreferencesKey("splits.includeInForecast")
        val splitsReminderDays = intPreferencesKey("splits.reminderDays")
        val homeOpenCreditsExpanded = booleanPreferencesKey("homeOpenCreditsExpanded")
        val filterMin = stringPreferencesKey("txFilterMin")
        val filterMax = stringPreferencesKey("txFilterMax")
        val filterDates = booleanPreferencesKey("txFilterUseDates")
        val overdueConfirmDelay = stringPreferencesKey("overdueConfirmDelay")
        val homeAccountSortMode = stringPreferencesKey("homeAccountSortMode")
        val accountsTabOrderJson = stringPreferencesKey("accountsTabOrderStateV5")
        const val THRESHOLD = "balanceThreshold_"
        const val BANK_NOTIF_ACCOUNT = "accountBankNotif_"
    }

    val state: Flow<PrefsState> = context.dataStore.data.map { p ->
        PrefsState(
            currencyCode = p[K.currency] ?: "EUR",
            notificationsEnabled = p[K.notifications] ?: true,
            notificationsDecided = p[K.notifications] != null,
            demoModeEnabled = p[K.demo] ?: false,
            appLockEnabled = p[K.lock] ?: false,
            hideBalance = p[K.hide] ?: false,
            homeAccountOrderedShown = p[K.homeAccounts] ?: "",
            showFixedExpensesTotal = p[K.fixedExp] ?: true,
            showFixedIncomeTotal = p[K.fixedInc] ?: true,
            splitsIncludeInForecast = p[K.splitsIncludeInForecast] ?: true,
            splitsReminderDays = p[K.splitsReminderDays] ?: 0,
            homeOpenCreditsExpanded = p[K.homeOpenCreditsExpanded] ?: false,
            txFilterMin = p[K.filterMin] ?: "",
            txFilterMax = p[K.filterMax] ?: "",
            txFilterUseDates = p[K.filterDates] ?: false,
            balanceThresholds = p.asMap().entries.filter { it.key.name.startsWith(K.THRESHOLD) }
                .associate { it.key.name.removePrefix(K.THRESHOLD) to it.value.toString() },
            demoSeedVersion = p[K.demoSeed] ?: 0,
            overdueConfirmDelay = p[K.overdueConfirmDelay] ?: "next_day",
            accountBankNotifIds = p.asMap().entries
                .filter { it.key.name.startsWith(K.BANK_NOTIF_ACCOUNT) && it.value == true }
                .map { it.key.name.removePrefix(K.BANK_NOTIF_ACCOUNT) }
                .toSet(),
            homeAccountSortMode = p[K.homeAccountSortMode] ?: "custom",
            accountsTabOrderJson = p[K.accountsTabOrderJson] ?: "",
        )
    }

    suspend fun setHideBalance(value: Boolean) = context.dataStore.edit { it[K.hide] = value }
    suspend fun setCurrency(code: String) = context.dataStore.edit { it[K.currency] = code }
    suspend fun setNotifications(value: Boolean) = context.dataStore.edit { it[K.notifications] = value }
    suspend fun setDemoSeedVersion(value: Int) = context.dataStore.edit { it[K.demoSeed] = value }
    suspend fun setDemoMode(value: Boolean) = context.dataStore.edit { it[K.demo] = value }
    suspend fun setAppLock(value: Boolean) = context.dataStore.edit { it[K.lock] = value }
    suspend fun setHomeAccounts(ids: List<String>) = context.dataStore.edit { it[K.homeAccounts] = ids.joinToString(",") }
    suspend fun setShowFixedExpenses(value: Boolean) = context.dataStore.edit { it[K.fixedExp] = value }
    suspend fun setShowFixedIncome(value: Boolean) = context.dataStore.edit { it[K.fixedInc] = value }
    suspend fun setSplitsIncludeInForecast(value: Boolean) = context.dataStore.edit { it[K.splitsIncludeInForecast] = value }
    suspend fun setSplitsReminderDays(days: Int) = context.dataStore.edit { it[K.splitsReminderDays] = days }
    suspend fun setHomeOpenCreditsExpanded(expanded: Boolean) = context.dataStore.edit { it[K.homeOpenCreditsExpanded] = expanded }
    suspend fun setTxFilters(min: String, max: String, useDates: Boolean) = context.dataStore.edit {
        it[K.filterMin] = min; it[K.filterMax] = max; it[K.filterDates] = useDates
    }
    suspend fun setBalanceThreshold(accountId: String, fixedFraction: String) =
        context.dataStore.edit { it[stringPreferencesKey(K.THRESHOLD + accountId)] = fixedFraction }
    suspend fun removeBalanceThreshold(accountId: String) =
        context.dataStore.edit { it.remove(stringPreferencesKey(K.THRESHOLD + accountId)) }
    suspend fun setOverdueConfirmDelay(raw: String) =
        context.dataStore.edit { it[K.overdueConfirmDelay] = raw }
    suspend fun setAccountBankNotif(accountId: String, enabled: Boolean) =
        context.dataStore.edit {
            val key = booleanPreferencesKey(K.BANK_NOTIF_ACCOUNT + accountId)
            if (enabled) it[key] = true else it.remove(key)
        }
    suspend fun clearAccountBankNotifications() {
        context.dataStore.edit { prefs ->
            prefs.asMap().keys.filter { it.name.startsWith(K.BANK_NOTIF_ACCOUNT) }.forEach { prefs.remove(it) }
        }
    }

    suspend fun setHomeAccountSortMode(raw: String) =
        context.dataStore.edit { it[K.homeAccountSortMode] = raw }
    suspend fun setAccountsTabOrderJson(json: String) =
        context.dataStore.edit { it[K.accountsTabOrderJson] = json }
}
