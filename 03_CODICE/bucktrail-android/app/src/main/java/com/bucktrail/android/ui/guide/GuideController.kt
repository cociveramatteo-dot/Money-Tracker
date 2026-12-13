package com.bucktrail.android.ui.guide

import android.content.Context
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.bucktrail.android.ui.components.Tab
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

private val Context.guideDataStore: DataStore<Preferences> by preferencesDataStore(name = "bucktrail_guide_prefs")

/** Persistenza locale in DataStore dedicata al tour, suggerimenti e Primi passi (mai sincronizzata). */
class GuidePrefsStore(private val context: Context) {
    private object K {
        val welcomeSeen = booleanPreferencesKey("guide_welcome_seen")
        val completedChapters = stringPreferencesKey("guide_completed_chapters")
        val gettingStartedDismissed = booleanPreferencesKey("guide_getting_started_dismissed")
        val triedWhatIf = booleanPreferencesKey("guide_action_tried_whatif")
        val gsOverrides = stringPreferencesKey("guide_gs_manual_overrides")
        val lastNewTipAt = longPreferencesKey("guide_tip_last_shown_at")
        val homeOpens = intPreferencesKey("guide_tip_home_opens")
        val manualMovements = intPreferencesKey("guide_tip_manual_movements")
        val dismissedTips = stringPreferencesKey("guide_tip_dismissed_ids")
        fun shownCount(id: GuideTipId) = intPreferencesKey("guide_tip_${id.raw}_shown")
    }

    data class LoadedState(
        val welcomeSeen: Boolean,
        val completedChapters: Set<GuideChapterId>,
        val gettingStartedDismissed: Boolean,
        val triedWhatIf: Boolean,
        val gettingStartedOverrides: Map<String, Boolean>,
        val tipSnapshot: GuideTipSnapshot,
    )

    suspend fun load(): LoadedState {
        val p = context.guideDataStore.data.first()
        val chapters = (p[K.completedChapters] ?: "")
            .split(",")
            .filter { it.isNotBlank() }
            .mapNotNull { GuideChapterId.fromRaw(it) }
            .toSet()
        val dismissed = (p[K.dismissedTips] ?: "")
            .split(",")
            .filter { it.isNotBlank() }
            .mapNotNull { GuideTipId.fromRaw(it) }
            .toSet()
        val counts = GuideTipId.entries.associateWith { p[K.shownCount(it)] ?: 0 }.filterValues { it > 0 }
        return LoadedState(
            welcomeSeen = p[K.welcomeSeen] ?: false,
            completedChapters = chapters,
            gettingStartedDismissed = p[K.gettingStartedDismissed] ?: false,
            triedWhatIf = p[K.triedWhatIf] ?: false,
            gettingStartedOverrides = (p[K.gsOverrides] ?: "").split(",")
                .mapNotNull { e -> e.split("=").takeIf { it.size == 2 }?.let { it[0] to (it[1] == "1") } }
                .toMap(),
            tipSnapshot = GuideTipSnapshot(
                lastNewTipAtMs = p[K.lastNewTipAt] ?: 0L,
                homeOpenCount = p[K.homeOpens] ?: 0,
                manualMovementsCount = p[K.manualMovements] ?: 0,
                shownCounts = counts,
                dismissedIds = dismissed,
            ),
        )
    }

    suspend fun setWelcomeSeen(seen: Boolean) = context.guideDataStore.edit { it[K.welcomeSeen] = seen }
    suspend fun setCompletedChapters(chapters: Set<GuideChapterId>) = context.guideDataStore.edit {
        it[K.completedChapters] = chapters.map { c -> c.raw }.sorted().joinToString(",")
    }
    suspend fun setGettingStartedDismissed(dismissed: Boolean) = context.guideDataStore.edit {
        it[K.gettingStartedDismissed] = dismissed
    }
    suspend fun setGettingStartedOverrides(map: Map<String, Boolean>) = context.guideDataStore.edit {
        it[K.gsOverrides] = map.entries.sortedBy { e -> e.key }.joinToString(",") { e -> "${e.key}=${if (e.value) 1 else 0}" }
    }
    suspend fun setTriedWhatIf(value: Boolean) = context.guideDataStore.edit { it[K.triedWhatIf] = value }
    suspend fun saveTipSnapshot(snapshot: GuideTipSnapshot) = context.guideDataStore.edit { p ->
        p[K.lastNewTipAt] = snapshot.lastNewTipAtMs
        p[K.homeOpens] = snapshot.homeOpenCount
        p[K.manualMovements] = snapshot.manualMovementsCount
        p[K.dismissedTips] = snapshot.dismissedIds.map { it.raw }.sorted().joinToString(",")
        GuideTipId.entries.forEach { id ->
            val count = snapshot.shownCounts[id] ?: 0
            if (count > 0) p[K.shownCount(id)] = count else p.remove(K.shownCount(id))
        }
    }
}

/** Stato centrale e orchestratore del Tour, Mappe, Benvenuto, Primi passi e Suggerimenti su Android. */
@Stable
class GuideController(
    private val prefsStore: GuidePrefsStore,
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
    nowProvider: () -> Long = { System.currentTimeMillis() },
) {
    val anchors = GuideAnchorRegistry()

    private val tipStorageAdapter = object : GuideTipStorage {
        private var cached = GuideTipSnapshot()
        override fun read(): GuideTipSnapshot = cached
        override fun write(snapshot: GuideTipSnapshot) {
            cached = snapshot
            scope.launch(Dispatchers.IO) { runCatching { prefsStore.saveTipSnapshot(snapshot) } }
        }
    }

    val tips = GuideTipEngine(tipStorageAdapter, nowProvider)

    var loaded by mutableStateOf(false)
        private set

    // Welcome
    var hasSeenWelcome by mutableStateOf(true)
        private set
    var isPresentingWelcome by mutableStateOf(false)

    // Tour
    var completedChapters by mutableStateOf<Set<GuideChapterId>>(emptySet())
        private set
    var isShowingChapterPicker by mutableStateOf(false)
    var activeChapter by mutableStateOf<GuideChapterId?>(null)
    var currentStepIndex by mutableIntStateOf(0)
    var completedChapterSummary by mutableStateOf<GuideChapterId?>(null)
    var didEnableDemoForTour by mutableStateOf(false)

    // Maps
    var activeMap by mutableStateOf<GuideMapId?>(null)
    var highlightedMapPin by mutableStateOf<Int?>(null)

    // Navigation commands driven by Tour / Maps / Guida
    var requestedTab by mutableStateOf<Tab?>(null)
    var requestedPlanningSegment by mutableStateOf<Int?>(null)
    var requestedOpenAddTransaction by mutableStateOf(false)
    var requestedAddTxPreselectSplit by mutableStateOf(false)
    var requestedOpenWhatIf by mutableStateOf(false)
    var requestedEditFirstAccount by mutableStateOf(false)
    var requestedOpenHabits by mutableStateOf(false)
    var requestedOpenFirstSplitDetail by mutableStateOf(false)
    var requestedOpenSettings by mutableStateOf(false)
    var requestedOpenGuida by mutableStateOf(false)
    var requestedDismissSheetsToken by mutableIntStateOf(0)
    var requestedScrollAnchor by mutableStateOf<GuideAnchorId?>(null)
    var requestedScrollNonce by mutableIntStateOf(0)
    /** Scorciatoie da tenere aperte per la tappa in corso. */
    var guidePanel by mutableStateOf<Tab?>(null)
        private set
    /** Tappa la cui navigazione è stata richiesta tutta. */
    var navigatedStepId by mutableStateOf<String?>(null)
        private set
    var tourPreparationNonce by mutableIntStateOf(0)

    // Primi passi
    var isGettingStartedDismissed by mutableStateOf(false)
        private set
    var hasTriedWhatIf by mutableStateOf(false)
        private set
    /** Scelte manuali dell'utente sui Primi passi (S-91r): prevalgono sul calcolo automatico. */
    var gettingStartedOverrides by mutableStateOf<Map<String, Boolean>>(emptyMap())
        private set

    // Global tip gate
    var paywallShownInSession by mutableStateOf(false)

    init {
        scope.launch {
            val state = runCatching { prefsStore.load() }.getOrNull()
            if (state != null) {
                hasSeenWelcome = state.welcomeSeen
                completedChapters = state.completedChapters
                isGettingStartedDismissed = state.gettingStartedDismissed
                hasTriedWhatIf = state.triedWhatIf
                gettingStartedOverrides = state.gettingStartedOverrides
                tips.hydrate(state.tipSnapshot)
            } else {
                hasSeenWelcome = false
            }
            loaded = true
        }
    }

    // ---- Welcome ----

    val shouldShowInitialWelcome: Boolean
        get() {
            if (!loaded) return false
            if (GuideFeatures.isRunningInstrumentationTest) {
                return GuideFeatures.forcedWelcomeInTest && !hasSeenWelcome
            }
            return !hasSeenWelcome
        }

    fun markWelcomeSeen() {
        hasSeenWelcome = true
        isPresentingWelcome = false
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setWelcomeSeen(true) } }
    }

    fun replayWelcome() {
        isPresentingWelcome = true
    }

    // ---- Primi passi ----

    fun markTriedWhatIf() {
        if (!hasTriedWhatIf) {
            hasTriedWhatIf = true
            scope.launch(Dispatchers.IO) { runCatching { prefsStore.setTriedWhatIf(true) } }
        }
        tips.recordAction(GuideTipAction.OPENED_WHAT_IF)
    }

    fun applyOverrides(p: GuideGettingStartedProgress): GuideGettingStartedProgress {
        val o = gettingStartedOverrides
        return GuideGettingStartedProgress(
            didCompleteBasicsTour = o["tour"] ?: p.didCompleteBasicsTour,
            hasAccount = o["accounts"] ?: p.hasAccount,
            hasExpense = o["expense"] ?: p.hasExpense,
            hasPlannedOrFixed = o["planned"] ?: p.hasPlannedOrFixed,
            hasTriedWhatIf = o["whatif"] ?: p.hasTriedWhatIf,
        )
    }

    fun setGettingStartedStep(id: String, done: Boolean) {
        gettingStartedOverrides = gettingStartedOverrides + (id to done)
        val snap = gettingStartedOverrides
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setGettingStartedOverrides(snap) } }
    }

    /** «Riavvia Primi passi»: tutte le voci da fare e la scheda torna in Home. Nessun dato dell'utente viene toccato. */
    fun restartGettingStarted() {
        gettingStartedOverrides = listOf("tour", "accounts", "expense", "planned", "whatif").associateWith { false }
        val snap = gettingStartedOverrides
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setGettingStartedOverrides(snap) } }
        reopenGettingStarted()
    }

    fun dismissGettingStarted() {
        isGettingStartedDismissed = true
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setGettingStartedDismissed(true) } }
    }

    fun reopenGettingStarted() {
        isGettingStartedDismissed = false
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setGettingStartedDismissed(false) } }
    }

    fun shouldShowGettingStartedCard(progress: GuideGettingStartedProgress, isDemoMode: Boolean): Boolean {
        if (!loaded) return false
        if (GuideFeatures.forcedPrimiPassiInTest) return !isGettingStartedDismissed
        if (GuideFeatures.suppressAutomaticGuide) return false
        if (isDemoMode) return false
        if (isGettingStartedDismissed) return false
        if (progress.isAllDone) return false
        return true
    }

    // ---- Tour state ----

    val isTourActive: Boolean
        get() = activeChapter != null || isShowingChapterPicker || completedChapterSummary != null

    val currentChapterSteps: List<GuideTourStep>
        get() = activeChapter?.let { GuideCatalog.steps(it) } ?: emptyList()

    val currentStep: GuideTourStep?
        get() = currentChapterSteps.getOrNull(currentStepIndex)

    private var pickerJob: kotlinx.coroutines.Job? = null
    private var summaryJob: kotlinx.coroutines.Job? = null

    fun openTourChapterPicker(demoModeEnabled: Boolean, setDemoMode: (Boolean) -> Unit) {
        pickerJob?.cancel()
        summaryJob?.cancel()
        activeMap = null
        highlightedMapPin = null
        completedChapterSummary = null
        activeChapter = null
        requestedOpenGuida = false
        if (!demoModeEnabled) {
            didEnableDemoForTour = true
            setDemoMode(true)
        }
        requestedDismissSheetsToken++
        requestedOpenSettings = false
        requestedTab = Tab.Home
        pickerJob = scope.launch {
            delay(260)
            if (activeChapter == null && activeMap == null) {
                isShowingChapterPicker = true
            }
        }
    }

    fun startChapter(chapter: GuideChapterId, demoModeEnabled: Boolean, setDemoMode: (Boolean) -> Unit) {
        pickerJob?.cancel()
        summaryJob?.cancel()
        activeMap = null
        highlightedMapPin = null
        isShowingChapterPicker = false
        completedChapterSummary = null
        requestedOpenGuida = false

        // S-91r: ogni capitolo parte da una demo completa e fresca (il reset avviene in BucktrailApp a inizio capitolo).
        if (!demoModeEnabled) {
            didEnableDemoForTour = true
            setDemoMode(true)
        }

        val steps = GuideCatalog.steps(chapter)
        if (steps.isEmpty()) return

        activeChapter = chapter
        currentStepIndex = 0
        tourPreparationNonce++
        navigateToCurrentStep()
    }

    fun advanceStep() {
        val chapter = activeChapter ?: return
        val steps = GuideCatalog.steps(chapter)
        if (currentStepIndex + 1 < steps.size) {
            currentStepIndex++
            navigateToCurrentStep()
        } else {
            finishChapter(chapter)
        }
    }

    /** Torna alla tappa precedente (S-91r): si può rivedere senza chiudere e riaprire il giro. */
    fun previousStep() {
        if (activeChapter == null || currentStepIndex <= 0) return
        currentStepIndex--
        navigateToCurrentStep()
    }

    /** Durante una tappa «prova» lo scorrimento verticale è bloccato ovunque, anche dentro il buco (S-91r). */
    val locksUnderlyingScroll: Boolean
        get() = activeChapter != null && currentStep?.allowHoleInteraction == true

    fun skipMissingAnchorIfNeeded(stepId: String) {
        if (currentStep?.id == stepId) advanceStep()
    }

    fun handleInteractiveGesture(gesture: GuideTourGesture) {
        val step = currentStep ?: return
        if (step.expectedGesture != gesture) return
        // Occhio: si accende/spegne a piacere, si prosegue solo con «Avanti» (S-91r).
        if (gesture == GuideTourGesture.TAP_EYE) return
        val stepId = step.id
        scope.launch {
            delay(320)
            if (currentStep?.id == stepId) advanceStep()
        }
    }

    private fun finishChapter(chapter: GuideChapterId) {
        pickerJob?.cancel()
        completedChapters = completedChapters + chapter
        scope.launch(Dispatchers.IO) { runCatching { prefsStore.setCompletedChapters(completedChapters) } }
        activeChapter = null
        currentStepIndex = 0
        clearNavigationRequests()
        requestedDismissSheetsToken++
        summaryJob?.cancel()
        summaryJob = scope.launch {
            delay(260)
            if (activeChapter == null && activeMap == null) {
                completedChapterSummary = chapter
            }
        }
    }

    fun cancelTour(setDemoMode: (Boolean) -> Unit) {
        pickerJob?.cancel()
        summaryJob?.cancel()
        isShowingChapterPicker = false
        activeChapter = null
        currentStepIndex = 0
        completedChapterSummary = null
        clearNavigationRequests()
        requestedDismissSheetsToken++
        if (didEnableDemoForTour) {
            didEnableDemoForTour = false
            setDemoMode(false)
        }
    }

    fun exitTourToUserData(setDemoMode: (Boolean) -> Unit) {
        pickerJob?.cancel()
        summaryJob?.cancel()
        isShowingChapterPicker = false
        activeChapter = null
        currentStepIndex = 0
        completedChapterSummary = null
        clearNavigationRequests()
        requestedDismissSheetsToken++
        didEnableDemoForTour = false
        setDemoMode(false)
    }

    // ---- Maps ----

    /** Controllo della demo registrato da BucktrailApp: le Mappe si aprono sempre sui dati demo (S-91r). */
    var demoIsOn: (() -> Boolean)? = null
    var setDemo: ((Boolean) -> Unit)? = null
    /** Rigenera i dati demo (solo se la demo è accesa). */
    var demoReset: (() -> Unit)? = null

    /**
     * Le mappe «?» si aprono sempre sui dati veri: i pallini compaiono solo per ciò che c'è davvero a schermo.
     * [sheetPresented]: il foglio che ospita la mappa è già aperto (non va richiuso: perderebbe ciò che si sta scrivendo).
     */
    fun openMap(mapId: GuideMapId, sheetPresented: Boolean = false) {
        pickerJob?.cancel()
        summaryJob?.cancel()
        isShowingChapterPicker = false
        activeChapter = null
        completedChapterSummary = null
        highlightedMapPin = null
        requestedOpenGuida = false
        requestedScrollAnchor = null
        val def = GuideCatalog.map(mapId)
        activeMap = mapId
        if (sheetPresented && mapId.host == GuideTourHost.ADD_TRANSACTION) scrollMap(def) else applyMapNavigation(def)
    }

    fun switchMap(to: GuideMapId) {
        val sameSheet = activeMap?.host == to.host && to.host == GuideTourHost.ADD_TRANSACTION
        highlightedMapPin = null
        requestedScrollAnchor = null
        val def = GuideCatalog.map(to)
        activeMap = to
        if (sameSheet) scrollMap(def) else applyMapNavigation(def)
    }

    private fun scrollMap(def: GuideMapDefinition) {
        def.scrollTarget?.let { target ->
            scope.launch {
                delay(320)
                if (activeMap == def.id) requestScroll(target)
            }
        }
    }

    fun closeMap() {
        activeMap = null
        highlightedMapPin = null
        clearNavigationRequests()
    }

    private fun applyMapNavigation(def: GuideMapDefinition) {
        clearNavigationRequests()
        when (def.id.host) {
            GuideTourHost.ROOT -> {
                requestedDismissSheetsToken++
                def.id.tab?.let { requestedTab = it }
                if (def.id == GuideMapId.PLANNING) requestedPlanningSegment = 0
            }
            GuideTourHost.ADD_TRANSACTION -> {
                requestedDismissSheetsToken++
                requestedTab = Tab.Home
                scope.launch {
                    delay(200)
                    if (activeMap != def.id) return@launch
                    requestedAddTxPreselectSplit = false
                    requestedOpenAddTransaction = true
                    def.scrollTarget?.let { target ->
                        delay(360)
                        if (activeMap == def.id) requestScroll(target)
                    }
                }
                return
            }
            GuideTourHost.SETTINGS -> {
                requestedOpenSettings = true
            }
            else -> Unit
        }
        scrollMap(def)
    }

    // ---- Step navigation orchestration ----

    private fun clearNavigationRequests() {
        requestedOpenAddTransaction = false
        requestedAddTxPreselectSplit = false
        requestedOpenWhatIf = false
        requestedEditFirstAccount = false
        requestedOpenHabits = false
        requestedOpenFirstSplitDetail = false
        requestedOpenSettings = false
        requestedScrollAnchor = null
        guidePanel = null
    }

    fun requestScroll(anchor: GuideAnchorId) {
        requestedScrollAnchor = anchor
        requestedScrollNonce++
    }

    private fun navigateToCurrentStep() {
        val step = currentStep ?: return
        clearNavigationRequests()
        step.tab?.let { requestedTab = it }
        step.planningSegment?.let { requestedPlanningSegment = it }
        val stepId = step.id
        navigatedStepId = null

        when {
            step.host == GuideTourHost.ROOT -> {
                requestedDismissSheetsToken++
                if (step.opensHabits) {
                    scope.launch {
                        delay(240)
                        if (currentStep?.id == stepId) requestedOpenHabits = true
                    }
                }
                scope.launch {
                    if (step.opensPanel != null) {
                        delay(300)
                        if (currentStep?.id != stepId) return@launch
                        guidePanel = step.opensPanel
                    } else {
                        delay(360)
                        if (currentStep?.id != stepId) return@launch
                        requestScroll(step.anchor)
                    }
                    navigatedStepId = stepId
                }
            }
            step.opensAddTransaction -> {
                requestedDismissSheetsToken++
                scope.launch {
                    delay(240)
                    if (currentStep?.id != stepId) return@launch
                    requestedAddTxPreselectSplit = step.preselectsSplitInAddTx
                    requestedOpenAddTransaction = true
                    delay(420)
                    if (currentStep?.id == stepId) requestScroll(step.anchor)
                }
            }
            step.opensWhatIf -> {
                requestedDismissSheetsToken++
                scope.launch {
                    delay(240)
                    if (currentStep?.id != stepId) return@launch
                    requestedOpenWhatIf = true
                    navigatedStepId = stepId
                }
            }
            step.opensFirstSplitDetail -> {
                requestedDismissSheetsToken++
                scope.launch {
                    delay(240)
                    if (currentStep?.id != stepId) return@launch
                    requestedOpenFirstSplitDetail = true
                    delay(420)
                    if (currentStep?.id != stepId) return@launch
                    requestScroll(step.anchor)
                    navigatedStepId = stepId
                }
            }
            step.opensEditFirstAccount -> {
                requestedDismissSheetsToken++
                scope.launch {
                    delay(240)
                    if (currentStep?.id != stepId) return@launch
                    requestedEditFirstAccount = true
                    delay(420)
                    if (currentStep?.id != stepId) return@launch
                    requestScroll(step.anchor)
                    navigatedStepId = stepId
                }
            }
            step.opensSettings -> {
                requestedOpenSettings = true
                scope.launch {
                    delay(380)
                    if (currentStep?.id != stepId) return@launch
                    requestScroll(step.anchor)
                    navigatedStepId = stepId
                }
            }
        }
    }

    fun tipContext(isDemoMode: Boolean, isPaywallOpen: Boolean, isModalSheetOpen: Boolean): GuideTipContext =
        GuideTipContext(
            isDemoMode = isDemoMode,
            isWelcomeVisible = shouldShowInitialWelcome || isPresentingWelcome,
            isTourActive = isTourActive,
            isMapActive = activeMap != null,
            isPaywallOpen = isPaywallOpen,
            paywallShownInSession = paywallShownInSession,
            isModalSheetOpen = isModalSheetOpen,
            suppressForTesting = GuideFeatures.suppressAutomaticGuide,
            forcedTipId = GuideFeatures.forcedTipIdInTest,
            walletEnabled = GuideFeatures.isWalletFeatureEnabled,
        )
}
