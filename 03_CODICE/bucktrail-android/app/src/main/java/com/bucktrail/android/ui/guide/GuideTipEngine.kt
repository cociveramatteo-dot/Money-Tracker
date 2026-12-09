package com.bucktrail.android.ui.guide

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** Progresso puro della scheda «Primi passi» (5 voci che si spuntano da sole, parità iOS). */
data class GuideGettingStartedProgress(
    val didCompleteBasicsTour: Boolean,
    val hasAccount: Boolean,
    val hasExpense: Boolean,
    val hasPlannedOrFixed: Boolean,
    val hasTriedWhatIf: Boolean,
) {
    val completedCount: Int
        get() = listOf(didCompleteBasicsTour, hasAccount, hasExpense, hasPlannedOrFixed, hasTriedWhatIf).count { it }

    val totalCount: Int get() = 5
    val isAllDone: Boolean get() = completedCount == totalCount
    val fraction: Float get() = completedCount.toFloat() / totalCount.toFloat()
}

/** Contesto globale per le regole di eleggibilità dei 12 suggerimenti. */
data class GuideTipContext(
    val isDemoMode: Boolean = false,
    val isWelcomeVisible: Boolean = false,
    val isTourActive: Boolean = false,
    val isMapActive: Boolean = false,
    val isPaywallOpen: Boolean = false,
    val paywallShownInSession: Boolean = false,
    val isModalSheetOpen: Boolean = false,
    val suppressForTesting: Boolean = false,
    val forcedTipId: GuideTipId? = null,
    val walletEnabled: Boolean = true,
)

/** Snapshot persistibile del motore suggerimenti (memorizzato in DataStore, mai in Room/sync). */
data class GuideTipSnapshot(
    val lastNewTipAtMs: Long = 0L,
    val homeOpenCount: Int = 0,
    val manualMovementsCount: Int = 0,
    val shownCounts: Map<GuideTipId, Int> = emptyMap(),
    val dismissedIds: Set<GuideTipId> = emptySet(),
)

/** Persistenza astratta (DataStore in produzione, in-memory nei test unitari JVM). */
interface GuideTipStorage {
    fun read(): GuideTipSnapshot
    fun write(snapshot: GuideTipSnapshot)
}

class InMemoryGuideTipStorage(initial: GuideTipSnapshot = GuideTipSnapshot()) : GuideTipStorage {
    private var current = initial
    override fun read(): GuideTipSnapshot = current
    override fun write(snapshot: GuideTipSnapshot) { current = snapshot }
}

/**
 * Motore deterministico dei 12 suggerimenti contestuali (S-91a, parità 100% con iOS `GuideTipEngine.swift`):
 * - Massimo 1 suggerimento visibile alla volta (`activeTipId`)
 * - Massimo 1 nuovo suggerimento all'ora (`HOURLY_COOLDOWN_MS = 3_600_000L`)
 * - Mai in demo, benvenuto, giro, mappa, paywall o con fogli aperti (per scope `MAIN_TAB`)
 * - Ogni suggerimento compare al massimo `maxDisplays` volte (2 o 1) e sparisce per sempre dopo ✕ o uso della funzione.
 */
@Stable
class GuideTipEngine(
    private val storage: GuideTipStorage,
    private val nowProvider: () -> Long = { System.currentTimeMillis() },
) {
    companion object {
        const val HOURLY_COOLDOWN_MS: Long = 3_600_000L
    }

    private var snapshot: GuideTipSnapshot = storage.read()

    var activeTipId: GuideTipId? by mutableStateOf(null)
        private set

    var revision: Int by mutableIntStateOf(0)
        private set

    val homeOpenCount: Int get() = snapshot.homeOpenCount
    val manualMovementsCount: Int get() = snapshot.manualMovementsCount
    val lastNewTipShownAtMs: Long? get() = snapshot.lastNewTipAtMs.takeIf { it > 0L }

    fun hydrate(loaded: GuideTipSnapshot) {
        snapshot = loaded
        revision++
    }

    internal fun bumpRevision() {
        revision++
    }

    private fun updateSnapshot(transform: (GuideTipSnapshot) -> GuideTipSnapshot) {
        snapshot = transform(snapshot)
        storage.write(snapshot)
        revision++
    }

    fun recordHomeOpen() {
        updateSnapshot { it.copy(homeOpenCount = it.homeOpenCount + 1) }
    }

    fun recordManualMovementSaved() {
        updateSnapshot { it.copy(manualMovementsCount = it.manualMovementsCount + 1) }
    }

    fun shownCount(id: GuideTipId): Int = snapshot.shownCounts[id] ?: 0
    fun isDismissedOrDone(id: GuideTipId): Boolean = id in snapshot.dismissedIds

    fun canShow(id: GuideTipId, conditionMet: Boolean, context: GuideTipContext): Boolean {
        // Legge `revision` per iscrivere i Composable alle mutazioni.
        @Suppress("UNUSED_VARIABLE")
        val rev = revision
        context.forcedTipId?.let { return it == id }
        if (!conditionMet) return false
        if (context.suppressForTesting) return false
        if (context.isDemoMode) return false
        if (context.isWelcomeVisible || context.isTourActive || context.isMapActive) return false
        if (context.isPaywallOpen || context.paywallShownInSession) return false

        val def = GuideCatalog.tip(id)
        if (def.requiresWalletFeature && !context.walletEnabled) return false
        if (def.scope == GuideTipScope.MAIN_TAB && context.isModalSheetOpen) return false
        if (isDismissedOrDone(id)) return false

        if (activeTipId == id) return true
        if (activeTipId != null) return false

        if (shownCount(id) >= def.maxDisplays) return false

        val last = lastNewTipShownAtMs
        if (last != null) {
            val elapsed = nowProvider() - last
            if (elapsed in 0 until HOURLY_COOLDOWN_MS) return false
        }
        return true
    }

    fun markDisplayedIfEligible(id: GuideTipId, conditionMet: Boolean, context: GuideTipContext): Boolean {
        context.forcedTipId?.let { return it == id }
        if (!canShow(id, conditionMet, context)) return false
        if (activeTipId == id) return true

        val now = nowProvider()
        activeTipId = id
        updateSnapshot { current ->
            val nextCounts = current.shownCounts.toMutableMap()
            nextCounts[id] = (nextCounts[id] ?: 0) + 1
            current.copy(lastNewTipAtMs = now, shownCounts = nextCounts)
        }
        return true
    }

    fun releaseActiveSlot(ifShowing: GuideTipId) {
        if (activeTipId == ifShowing) {
            activeTipId = null
            revision++
        }
    }

    fun dismiss(id: GuideTipId) {
        if (activeTipId == id) activeTipId = null
        updateSnapshot { it.copy(dismissedIds = it.dismissedIds + id) }
    }

    fun recordAction(action: GuideTipAction) {
        val matching = GuideCatalog.allTips.filter { it.invalidatingAction == action }.map { it.id }
        if (matching.isEmpty()) return
        var changed = false
        if (activeTipId in matching) {
            activeTipId = null
            changed = true
        }
        val toAdd = matching.filterNot { it in snapshot.dismissedIds }
        if (toAdd.isNotEmpty()) {
            updateSnapshot { it.copy(dismissedIds = it.dismissedIds + toAdd) }
        } else if (changed) {
            revision++
        }
    }

    fun resetAllTips() {
        activeTipId = null
        updateSnapshot {
            it.copy(
                lastNewTipAtMs = 0L,
                shownCounts = emptyMap(),
                dismissedIds = emptySet(),
            )
        }
    }
}
