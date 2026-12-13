package com.bucktrail.android.ui.guide

import androidx.annotation.StringRes
import com.bucktrail.android.R
import com.bucktrail.android.store.StoreConfig
import com.bucktrail.android.ui.components.Tab

/** Feature gate e override deterministici per i test UI Compose (nessun impatto sui test esistenti). */
object GuideFeatures {
    val isWalletFeatureEnabled: Boolean get() = true
    val isTrialPurchaseEnabled: Boolean get() = StoreConfig.isPaywallEnabled

    /** Rileva automaticamente se siamo dentro un test strumentale AndroidX senza toccare i test esistenti. */
    val isRunningInstrumentationTest: Boolean by lazy {
        runCatching {
            Class.forName("androidx.test.platform.app.InstrumentationRegistry")
            true
        }.getOrDefault(false)
    }

    @Volatile var enableGuideInInstrumentationTests: Boolean = false
    @Volatile var forcedWelcomeInTest: Boolean = false
    @Volatile var forcedPrimiPassiInTest: Boolean = false
    @Volatile var forcedTipIdInTest: GuideTipId? = null
    @Volatile var forcedTourChapterInTest: GuideChapterId? = null
    @Volatile var forcedMapIdInTest: GuideMapId? = null
    @Volatile var forcedOpenGuidaInTest: Boolean = false
    @Volatile var activeControllerForTest: GuideController? = null

    val suppressAutomaticGuide: Boolean
        get() = isRunningInstrumentationTest && !enableGuideInInstrumentationTests

    fun resetTestOverrides() {
        enableGuideInInstrumentationTests = false
        forcedWelcomeInTest = false
        forcedPrimiPassiInTest = false
        forcedTipIdInTest = null
        forcedTourChapterInTest = null
        forcedMapIdInTest = null
        forcedOpenGuidaInTest = false
        activeControllerForTest = null
    }
}

enum class GuideChapterId(
    val raw: String,
    val number: Int,
    @StringRes val titleRes: Int,
    @StringRes val shortLabelRes: Int,
    @StringRes val doneTitleRes: Int,
    @StringRes val doneBodyRes: Int,
) {
    BASICS(
        raw = "basics",
        number = 1,
        titleRes = R.string.guide_chapter_basics_title,
        shortLabelRes = R.string.guide_chapter_basics_label,
        doneTitleRes = R.string.guide_chapter_basics_done_title,
        doneBodyRes = R.string.guide_chapter_basics_done_body,
    ),
    SHORTCUTS(
        raw = "shortcuts",
        number = 2,
        titleRes = R.string.guide_chapter_shortcuts_title,
        shortLabelRes = R.string.guide_chapter_shortcuts_label,
        doneTitleRes = R.string.guide_chapter_shortcuts_done_title,
        doneBodyRes = R.string.guide_chapter_shortcuts_done_body,
    ),
    PLANNING(
        raw = "planning",
        number = 3,
        titleRes = R.string.guide_chapter_planning_title,
        shortLabelRes = R.string.guide_chapter_planning_label,
        doneTitleRes = R.string.guide_chapter_planning_done_title,
        doneBodyRes = R.string.guide_chapter_planning_done_body,
    ),
    SPLITS(
        raw = "splits",
        number = 4,
        titleRes = R.string.guide_chapter_splits_title,
        shortLabelRes = R.string.guide_chapter_splits_label,
        doneTitleRes = R.string.guide_chapter_splits_done_title,
        doneBodyRes = R.string.guide_chapter_splits_done_body,
    ),
    ACCOUNTS(
        raw = "accounts",
        number = 5,
        titleRes = R.string.guide_chapter_accounts_title,
        shortLabelRes = R.string.guide_chapter_accounts_label,
        doneTitleRes = R.string.guide_chapter_accounts_done_title,
        doneBodyRes = R.string.guide_chapter_accounts_done_body,
    ),
    AUTOMATIONS(
        raw = "automations",
        number = 6,
        titleRes = R.string.guide_chapter_automations_title,
        shortLabelRes = R.string.guide_chapter_automations_label,
        doneTitleRes = R.string.guide_chapter_automations_done_title,
        doneBodyRes = R.string.guide_chapter_automations_done_body,
    );

    val isRecommended: Boolean get() = this == BASICS

    val nextChapter: GuideChapterId?
        get() = entries.getOrNull(ordinal + 1)

    companion object {
        fun fromRaw(raw: String): GuideChapterId? = entries.firstOrNull { it.raw == raw }
    }
}

enum class GuideBubblePlacement { AUTO, ABOVE, BELOW }

enum class GuideTourGesture {
    CONFIRM_OVERDUE,
    SWIPE_MOVEMENT_LEFT,
    SWIPE_ACCOUNT_LEFT,
    TAP_WHAT_IF,
    TAP_OPEN_CREDITS,
    TAP_EYE,
}

data class GuideTourStep(
    val id: String,
    val chapter: GuideChapterId,
    val host: GuideTourHost = GuideTourHost.ROOT,
    val tab: Tab? = null,
    val planningSegment: Int? = null,
    val anchor: GuideAnchorId,
    val fallbackAnchor: GuideAnchorId? = null,
    @StringRes val titleRes: Int,
    @StringRes val bodyRes: Int,
    @StringRes val gestureRes: Int? = null,
    val expectedGesture: GuideTourGesture? = null,
    val preferredPlacement: GuideBubblePlacement = GuideBubblePlacement.AUTO,
    val allowHoleInteraction: Boolean = false,
    val opensAddTransaction: Boolean = false,
    val preselectsSplitInAddTx: Boolean = false,
    val opensWhatIf: Boolean = false,
    val opensEditFirstAccount: Boolean = false,
    val opensHabits: Boolean = false,
    val opensFirstSplitDetail: Boolean = false,
    val opensSettings: Boolean = false,
    /** La tappa mostra il pannello scorciatoie di questa scheda. */
    val opensPanel: Tab? = null,
    val requiresWalletFeature: Boolean = false,
)

enum class GuideMapId(val raw: String, val host: GuideTourHost, val tab: Tab?) {
    HOME_TOP("homeTop", GuideTourHost.ROOT, Tab.Home),
    HOME_SCROLL("homeScroll", GuideTourHost.ROOT, Tab.Home),
    MOVEMENTS("movements", GuideTourHost.ROOT, Tab.Movements),
    ADD_TX_TOP("addTxTop", GuideTourHost.ADD_TRANSACTION, null),
    ADD_TX_OPTIONS("addTxOptions", GuideTourHost.ADD_TRANSACTION, null),
    PLANNING("planning", GuideTourHost.ROOT, Tab.Plan),
    STATISTICS("statistics", GuideTourHost.ROOT, Tab.Statistics),
    ACCOUNTS("accounts", GuideTourHost.ROOT, Tab.Accounts),
    SETTINGS_PART_1("settingsPart1", GuideTourHost.SETTINGS, null),
    SETTINGS_PART_2("settingsPart2", GuideTourHost.SETTINGS, null);

    val siblingMap: GuideMapId?
        get() = when (this) {
            HOME_TOP -> HOME_SCROLL
            HOME_SCROLL -> HOME_TOP
            ADD_TX_TOP -> ADD_TX_OPTIONS
            ADD_TX_OPTIONS -> ADD_TX_TOP
            SETTINGS_PART_1 -> SETTINGS_PART_2
            SETTINGS_PART_2 -> SETTINGS_PART_1
            else -> null
        }

    val pageIndexInPair: Int?
        get() = when (this) {
            HOME_TOP, ADD_TX_TOP, SETTINGS_PART_1 -> 1
            HOME_SCROLL, ADD_TX_OPTIONS, SETTINGS_PART_2 -> 2
            else -> null
        }
}

enum class GuidePinPlacement {
    CENTER, TOP_TRAILING, TRAILING_CENTER, LEADING_CENTER, TOP_LEADING, BOTTOM_TRAILING, EDGE_TOP_TRAILING
}

data class GuideMapPin(
    val number: Int,
    val anchor: GuideAnchorId,
    val placement: GuidePinPlacement,
    @StringRes val titleRes: Int,
    @StringRes val bodyRes: Int,
)

data class GuideMapDefinition(
    val id: GuideMapId,
    @StringRes val titleRes: Int,
    @StringRes val subtitleRes: Int,
    @StringRes val noteRes: Int?,
    val scrollTarget: GuideAnchorId?,
    val pins: List<GuideMapPin>,
)

enum class GuideTipId(val raw: String) {
    T01_SENTIERO("t01_sentiero"),
    T02_WHAT_IF("t02_whatif"),
    T03_OVERDUE("t03_overdue"),
    T04_MOVEMENTS("t04_movements"),
    T05_CATEGORY("t05_category"),
    T06_FUTURE_DATE("t06_future_date"),
    T07_SPLIT("t07_split"),
    T08_RECONCILE("t08_reconcile"),
    T09_ACCOUNTS("t09_accounts"),
    T10_HABITS("t10_habits"),
    T11_QUICK_ADD("t11_quick_add"),
    T12_WALLET("t12_wallet");

    companion object {
        fun fromRaw(raw: String): GuideTipId? = entries.firstOrNull { it.raw == raw }
    }
}

enum class GuideTipScope { MAIN_TAB, ADD_TRANSACTION_SHEET, EDIT_ACCOUNT_SHEET }

enum class GuideTipAction {
    OPENED_WHAT_IF,
    CONFIRMED_OVERDUE,
    INTERACTED_MOVEMENT_ROW,
    SAVED_SPLIT_EXPENSE,
    ADJUSTED_ACCOUNT_BALANCE,
    INTERACTED_ACCOUNT_ROW,
    OPENED_HABITS,
    OPENED_QUICK_ADD_GUIDE,
    OPENED_WALLET_GUIDE,
}

data class GuideTipDefinition(
    val id: GuideTipId,
    val scope: GuideTipScope = GuideTipScope.MAIN_TAB,
    @StringRes val titleRes: Int,
    @StringRes val bodyRes: Int,
    @StringRes val ctaRes: Int? = null,
    val maxDisplays: Int = 2,
    val invalidatingAction: GuideTipAction? = null,
    val pointsDownward: Boolean = false,
    val requiresWalletFeature: Boolean = false,
)

/** Catalogo unico S-91a: 5 capitoli (18 tappe), 10 mappe, 12 suggerimenti, parità iOS + adattamenti Android. */
object GuideCatalog {

    fun steps(chapter: GuideChapterId, walletEnabled: Boolean = GuideFeatures.isWalletFeatureEnabled): List<GuideTourStep> =
        allTourSteps.filter { it.chapter == chapter && (!it.requiresWalletFeature || walletEnabled) }

    fun activeTourSteps(walletEnabled: Boolean = GuideFeatures.isWalletFeatureEnabled): List<GuideTourStep> =
        allTourSteps.filter { !it.requiresWalletFeature || walletEnabled }

    val allTourSteps: List<GuideTourStep> = listOf(
        // Capitolo 1 · Le basi (4)
        GuideTourStep(
            id = "1.1",
            chapter = GuideChapterId.BASICS,
            host = GuideTourHost.ROOT,
            tab = Tab.Home,
            anchor = GuideAnchorId.HOME_HERO_CARD,
            titleRes = R.string.guide_step_1_1_title,
            bodyRes = R.string.guide_step_1_1_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
        ),
        GuideTourStep(
            id = "1.2",
            chapter = GuideChapterId.BASICS,
            host = GuideTourHost.ROOT,
            tab = Tab.Home,
            anchor = GuideAnchorId.HOME_OVERDUE_SECTION,
            titleRes = R.string.guide_step_1_2_title,
            bodyRes = R.string.guide_step_1_2_body,
            gestureRes = R.string.guide_step_1_2_gesture,
            expectedGesture = GuideTourGesture.CONFIRM_OVERDUE,
            preferredPlacement = GuideBubblePlacement.BELOW,
            allowHoleInteraction = true,
        ),
        GuideTourStep(
            id = "1.3",
            chapter = GuideChapterId.BASICS,
            host = GuideTourHost.ADD_TRANSACTION,
            tab = Tab.Home,
            anchor = GuideAnchorId.ADD_TX_NAME_AND_AMOUNT_AREA,
            titleRes = R.string.guide_step_1_3_title,
            bodyRes = R.string.guide_step_1_3_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
            allowHoleInteraction = true,
            opensAddTransaction = true,
        ),
        GuideTourStep(
            id = "1.4",
            chapter = GuideChapterId.BASICS,
            host = GuideTourHost.ROOT,
            tab = Tab.Movements,
            anchor = GuideAnchorId.MOVEMENTS_FIRST_ROW,
            titleRes = R.string.guide_step_1_4_title,
            bodyRes = R.string.guide_step_1_4_body,
            gestureRes = R.string.guide_step_1_4_gesture,
            expectedGesture = GuideTourGesture.SWIPE_MOVEMENT_LEFT,
            preferredPlacement = GuideBubblePlacement.BELOW,
            allowHoleInteraction = true,
        ),


        // Capitolo 2 · Barra e scorciatoie (6)
        GuideTourStep(
            id = "6.1",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_BAR,
            titleRes = R.string.guide_step_k_1_title,
            bodyRes = R.string.guide_step_k_1_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
        ),
        GuideTourStep(
            id = "6.2",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            titleRes = R.string.guide_step_k_2_title,
            bodyRes = R.string.guide_step_k_2_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensPanel = Tab.Home,
        ),
        GuideTourStep(
            id = "6.3",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            titleRes = R.string.guide_step_k_3_title,
            bodyRes = R.string.guide_step_k_3_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensPanel = Tab.Movements,
        ),
        GuideTourStep(
            id = "6.4",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            titleRes = R.string.guide_step_k_4_title,
            bodyRes = R.string.guide_step_k_4_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensPanel = Tab.Statistics,
        ),
        GuideTourStep(
            id = "6.5",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            titleRes = R.string.guide_step_k_5_title,
            bodyRes = R.string.guide_step_k_5_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensPanel = Tab.Plan,
        ),
        GuideTourStep(
            id = "6.6",
            chapter = GuideChapterId.SHORTCUTS,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            titleRes = R.string.guide_step_k_6_title,
            bodyRes = R.string.guide_step_k_6_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensPanel = Tab.Accounts,
        ),

        // Capitolo 3 · Pianificare e prevedere (4)
        GuideTourStep(
            id = "2.1",
            chapter = GuideChapterId.PLANNING,
            host = GuideTourHost.ROOT,
            tab = Tab.Home,
            anchor = GuideAnchorId.TAB_SHORTCUT_PANEL,
            opensPanel = Tab.Home,
            titleRes = R.string.guide_step_2_1_title,
            bodyRes = R.string.guide_step_2_1_body,
            expectedGesture = GuideTourGesture.TAP_WHAT_IF,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            allowHoleInteraction = true,
        ),
        GuideTourStep(
            id = "2.2",
            chapter = GuideChapterId.PLANNING,
            host = GuideTourHost.WHAT_IF,
            tab = Tab.Home,
            anchor = GuideAnchorId.WHAT_IF_RESULTS_CARD,
            titleRes = R.string.guide_step_2_2_title,
            bodyRes = R.string.guide_step_2_2_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensWhatIf = true,
        ),
        GuideTourStep(
            id = "2.3",
            chapter = GuideChapterId.PLANNING,
            host = GuideTourHost.ROOT,
            tab = Tab.Plan,
            planningSegment = 0,
            anchor = GuideAnchorId.PLANNING_FIRST_BUDGET_CARD,
            titleRes = R.string.guide_step_2_3_title,
            bodyRes = R.string.guide_step_2_3_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
        ),
        GuideTourStep(
            id = "2.4",
            chapter = GuideChapterId.PLANNING,
            host = GuideTourHost.ROOT,
            tab = Tab.Statistics,
            anchor = GuideAnchorId.HABITS_FIRST_CARD,
            titleRes = R.string.guide_step_2_4_title,
            bodyRes = R.string.guide_step_2_4_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
            opensHabits = true,
        ),

        // Capitolo 3 · Spese divise (3)
        GuideTourStep(
            id = "3.1",
            chapter = GuideChapterId.SPLITS,
            host = GuideTourHost.ADD_TRANSACTION,
            tab = Tab.Home,
            anchor = GuideAnchorId.ADD_TX_SPLIT_SUMMARY_BOX,
            titleRes = R.string.guide_step_3_1_title,
            bodyRes = R.string.guide_step_3_1_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
            opensAddTransaction = true,
            preselectsSplitInAddTx = true,
        ),
        GuideTourStep(
            id = "3.2",
            chapter = GuideChapterId.SPLITS,
            host = GuideTourHost.ROOT,
            tab = Tab.Home,
            anchor = GuideAnchorId.HOME_OPEN_CREDITS_CARD,
            titleRes = R.string.guide_step_3_2_title,
            bodyRes = R.string.guide_step_3_2_body,
            expectedGesture = GuideTourGesture.TAP_OPEN_CREDITS,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            allowHoleInteraction = true,
        ),
        GuideTourStep(
            id = "3.3",
            chapter = GuideChapterId.SPLITS,
            host = GuideTourHost.SPLIT_DETAIL,
            tab = Tab.Home,
            anchor = GuideAnchorId.SPLIT_DETAIL_REGISTER_PAYMENT_ROW,
            titleRes = R.string.guide_step_3_3_title,
            bodyRes = R.string.guide_step_3_3_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensFirstSplitDetail = true,
        ),

        // Capitolo 4 · Conti e dati (4)
        GuideTourStep(
            id = "4.1",
            chapter = GuideChapterId.ACCOUNTS,
            host = GuideTourHost.EDIT_ACCOUNT,
            tab = Tab.Accounts,
            anchor = GuideAnchorId.EDIT_ACCOUNT_BALANCE_AREA,
            titleRes = R.string.guide_step_4_1_title,
            bodyRes = R.string.guide_step_4_1_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensEditFirstAccount = true,
        ),
        GuideTourStep(
            id = "4.2",
            chapter = GuideChapterId.ACCOUNTS,
            host = GuideTourHost.ROOT,
            tab = Tab.Accounts,
            anchor = GuideAnchorId.ACCOUNTS_FIRST_ROW,
            titleRes = R.string.guide_step_4_2_title,
            bodyRes = R.string.guide_step_4_2_body,
            gestureRes = R.string.guide_step_4_2_gesture,
            expectedGesture = GuideTourGesture.SWIPE_ACCOUNT_LEFT,
            preferredPlacement = GuideBubblePlacement.BELOW,
            allowHoleInteraction = true,
        ),
        GuideTourStep(
            id = "4.3",
            chapter = GuideChapterId.ACCOUNTS,
            host = GuideTourHost.ROOT,
            tab = Tab.Home,
            anchor = GuideAnchorId.HOME_EYE_BUTTON,
            titleRes = R.string.guide_step_4_3_title,
            bodyRes = R.string.guide_step_4_3_body,
            expectedGesture = GuideTourGesture.TAP_EYE,
            preferredPlacement = GuideBubblePlacement.BELOW,
            allowHoleInteraction = true,
        ),
        GuideTourStep(
            id = "4.4",
            chapter = GuideChapterId.ACCOUNTS,
            host = GuideTourHost.ROOT,
            tab = Tab.Statistics,
            anchor = GuideAnchorId.STATISTICS_PDF_BUTTON,
            titleRes = R.string.guide_step_4_4_title,
            bodyRes = R.string.guide_step_4_4_body,
            preferredPlacement = GuideBubblePlacement.BELOW,
        ),

        // Capitolo 5 · Registrare senza aprire l'app (Android: Tile, Widget/Scorciatoia, Google Wallet)
        GuideTourStep(
            id = "5.1",
            chapter = GuideChapterId.AUTOMATIONS,
            host = GuideTourHost.SETTINGS,
            anchor = GuideAnchorId.SETTINGS_QUICK_TILE_ROW,
            fallbackAnchor = GuideAnchorId.SETTINGS_SHORTCUTS_SECTION,
            titleRes = R.string.guide_step_5_1_title,
            bodyRes = R.string.guide_step_5_1_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensSettings = true,
        ),
        GuideTourStep(
            id = "5.2",
            chapter = GuideChapterId.AUTOMATIONS,
            host = GuideTourHost.SETTINGS,
            anchor = GuideAnchorId.SETTINGS_WIDGET_ROW,
            fallbackAnchor = GuideAnchorId.SETTINGS_SHORTCUTS_SECTION,
            titleRes = R.string.guide_step_5_2_title,
            bodyRes = R.string.guide_step_5_2_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensSettings = true,
        ),
        GuideTourStep(
            id = "5.3",
            chapter = GuideChapterId.AUTOMATIONS,
            host = GuideTourHost.SETTINGS,
            anchor = GuideAnchorId.SETTINGS_WALLET_SECTION,
            titleRes = R.string.guide_step_5_3_title,
            bodyRes = R.string.guide_step_5_3_body,
            preferredPlacement = GuideBubblePlacement.ABOVE,
            opensSettings = true,
            requiresWalletFeature = true,
        ),
    )

    fun map(id: GuideMapId): GuideMapDefinition = allMaps.first { it.id == id }

    val allMaps: List<GuideMapDefinition> = listOf(
        GuideMapDefinition(
            id = GuideMapId.HOME_TOP,
            titleRes = R.string.guide_map_home1_title,
            subtitleRes = R.string.guide_map_home1_subtitle,
            noteRes = R.string.guide_map_home1_note,
            scrollTarget = GuideAnchorId.HOME_HERO_CARD,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.TAB_BAR, GuidePinPlacement.TOP_LEADING, R.string.guide_map_tabbar_t, R.string.guide_map_tabbar_b),
                GuideMapPin(2, GuideAnchorId.HOME_EYE_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_home1_p2_t, R.string.guide_map_home1_p2_b),
                GuideMapPin(3, GuideAnchorId.HOME_SETTINGS_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_home1_p3_t, R.string.guide_map_home1_p3_b),
                GuideMapPin(4, GuideAnchorId.HOME_TRAIL_CHART, GuidePinPlacement.CENTER, R.string.guide_map_home1_p4_t, R.string.guide_map_home1_p4_b),
                GuideMapPin(5, GuideAnchorId.HOME_HERO_CREDITS_BADGE, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_home1_p5_t, R.string.guide_map_home1_p5_b),
                GuideMapPin(6, GuideAnchorId.HOME_ACCOUNT_ORDER_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_home1_p6_t, R.string.guide_map_home1_p6_b),
                GuideMapPin(7, GuideAnchorId.FAB_BUTTON, GuidePinPlacement.TOP_LEADING, R.string.guide_map_home1_p7_t, R.string.guide_map_home1_p7_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.HOME_SCROLL,
            titleRes = R.string.guide_map_home2_title,
            subtitleRes = R.string.guide_map_home2_subtitle,
            noteRes = R.string.guide_map_home2_note,
            scrollTarget = GuideAnchorId.HOME_FIXED_SECTION,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.HOME_FIXED_SECTION, GuidePinPlacement.TOP_LEADING, R.string.guide_map_home2_p1_t, R.string.guide_map_home2_p1_b),
                GuideMapPin(2, GuideAnchorId.HOME_RECENT_HEADER, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_home2_p2_t, R.string.guide_map_home2_p2_b),
                GuideMapPin(3, GuideAnchorId.HOME_OPEN_CREDITS_CARD, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_home2_p3_t, R.string.guide_map_home2_p3_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.MOVEMENTS,
            titleRes = R.string.guide_map_mov_title,
            subtitleRes = R.string.guide_map_mov_subtitle,
            noteRes = R.string.guide_map_mov_note,
            scrollTarget = GuideAnchorId.MOVEMENTS_SEARCH_FIELD,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.TAB_BAR, GuidePinPlacement.TOP_LEADING, R.string.guide_map_tabbar_t, R.string.guide_map_tabbar_b),
                GuideMapPin(2, GuideAnchorId.MOVEMENTS_SEARCH_FIELD, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_mov_p1_t, R.string.guide_map_mov_p1_b),
                GuideMapPin(3, GuideAnchorId.MOVEMENTS_TYPE_CHIPS, GuidePinPlacement.EDGE_TOP_TRAILING, R.string.guide_map_mov_p2_t, R.string.guide_map_mov_p2_b),
                GuideMapPin(4, GuideAnchorId.MOVEMENTS_SECONDARY_CHIPS, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_mov_p3_t, R.string.guide_map_mov_p3_b),
                GuideMapPin(5, GuideAnchorId.MOVEMENTS_ADVANCED_FILTER, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_mov_p4_t, R.string.guide_map_mov_p4_b),
                GuideMapPin(6, GuideAnchorId.MOVEMENTS_FIRST_ROW, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_mov_p5_t, R.string.guide_map_mov_p5_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.ADD_TX_TOP,
            titleRes = R.string.guide_map_new1_title,
            subtitleRes = R.string.guide_map_new1_subtitle,
            noteRes = R.string.guide_map_new1_note,
            scrollTarget = GuideAnchorId.ADD_TX_AMOUNT_FIELD,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.ADD_TX_AMOUNT_FIELD, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_new1_p1_t, R.string.guide_map_new1_p1_b),
                GuideMapPin(2, GuideAnchorId.ADD_TX_CATEGORY_ROW, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_new1_p2_t, R.string.guide_map_new1_p2_b),
                GuideMapPin(3, GuideAnchorId.ADD_TX_TYPE_NORMAL, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_new1_p3_t, R.string.guide_map_new1_p3_b),
                GuideMapPin(4, GuideAnchorId.ADD_TX_TYPE_RECURRING, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_new1_p4_t, R.string.guide_map_new1_p4_b),
                GuideMapPin(5, GuideAnchorId.ADD_TX_TYPE_SPLIT, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_new1_p5_t, R.string.guide_map_new1_p5_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.ADD_TX_OPTIONS,
            titleRes = R.string.guide_map_new2_title,
            subtitleRes = R.string.guide_map_new2_subtitle,
            noteRes = R.string.guide_map_new2_note,
            scrollTarget = GuideAnchorId.ADD_TX_FIXED_TOGGLE,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.ADD_TX_FIXED_TOGGLE, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_new2_p1_t, R.string.guide_map_new2_p1_b),
                GuideMapPin(2, GuideAnchorId.ADD_TX_DATE_ROW, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_new2_p2_t, R.string.guide_map_new2_p2_b),
                GuideMapPin(3, GuideAnchorId.ADD_TX_NOTES_FIELD, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_new2_p3_t, R.string.guide_map_new2_p3_b),
                GuideMapPin(4, GuideAnchorId.ADD_TX_SAVE_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_new2_p4_t, R.string.guide_map_new2_p4_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.PLANNING,
            titleRes = R.string.guide_map_plan_title,
            subtitleRes = R.string.guide_map_plan_subtitle,
            noteRes = R.string.guide_map_plan_note,
            scrollTarget = GuideAnchorId.PLANNING_SEGMENT_PICKER,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.TAB_BAR, GuidePinPlacement.TOP_LEADING, R.string.guide_map_tabbar_t, R.string.guide_map_tabbar_b),
                GuideMapPin(2, GuideAnchorId.PLANNING_SEGMENT_PICKER, GuidePinPlacement.TOP_LEADING, R.string.guide_map_plan_p1_t, R.string.guide_map_plan_p1_b),
                GuideMapPin(3, GuideAnchorId.PLANNING_SORT_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_plan_p2_t, R.string.guide_map_plan_p2_b),
                GuideMapPin(4, GuideAnchorId.PLANNING_HERO_CARD, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_plan_p4_t, R.string.guide_map_plan_p4_b),
                GuideMapPin(5, GuideAnchorId.PLANNING_FIRST_BUDGET_CARD, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_plan_p5_t, R.string.guide_map_plan_p5_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.STATISTICS,
            titleRes = R.string.guide_map_stats_title,
            subtitleRes = R.string.guide_map_stats_subtitle,
            noteRes = R.string.guide_map_stats_note,
            scrollTarget = GuideAnchorId.STATISTICS_MONTH_BAR,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.TAB_BAR, GuidePinPlacement.TOP_LEADING, R.string.guide_map_tabbar_t, R.string.guide_map_tabbar_b),
                GuideMapPin(2, GuideAnchorId.STATISTICS_PDF_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_stats_p1_t, R.string.guide_map_stats_p1_b),
                GuideMapPin(3, GuideAnchorId.STATISTICS_RANGE_TOGGLE, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_stats_p2_t, R.string.guide_map_stats_p2_b),
                GuideMapPin(4, GuideAnchorId.STATISTICS_MONTH_BAR, GuidePinPlacement.LEADING_CENTER, R.string.guide_map_stats_p3_t, R.string.guide_map_stats_p3_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.ACCOUNTS,
            titleRes = R.string.guide_map_acc_title,
            subtitleRes = R.string.guide_map_acc_subtitle,
            noteRes = R.string.guide_map_acc_note,
            scrollTarget = GuideAnchorId.ACCOUNTS_HERO_CARD,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.TAB_BAR, GuidePinPlacement.TOP_LEADING, R.string.guide_map_tabbar_t, R.string.guide_map_tabbar_b),
                GuideMapPin(2, GuideAnchorId.ACCOUNTS_ORDER_BUTTON, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_acc_p1_t, R.string.guide_map_acc_p1_b),
                GuideMapPin(3, GuideAnchorId.ACCOUNTS_HERO_CARD, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_acc_p2_t, R.string.guide_map_acc_p2_b),
                GuideMapPin(4, GuideAnchorId.ACCOUNTS_FIRST_ROW, GuidePinPlacement.TOP_TRAILING, R.string.guide_map_acc_p3_t, R.string.guide_map_acc_p3_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.SETTINGS_PART_1,
            titleRes = R.string.guide_map_set1_title,
            subtitleRes = R.string.guide_map_set1_subtitle,
            noteRes = R.string.guide_map_set1_note,
            scrollTarget = GuideAnchorId.SETTINGS_CURRENCY_ROW,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.SETTINGS_CURRENCY_ROW, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set1_p1_t, R.string.guide_map_set1_p1_b),
                GuideMapPin(2, GuideAnchorId.SETTINGS_APP_LOCK_ROW, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set1_p2_t, R.string.guide_map_set1_p2_b),
                GuideMapPin(3, GuideAnchorId.SETTINGS_AUDIT_LOG_ROW, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set1_p3_t, R.string.guide_map_set1_p3_b),
            ),
        ),
        GuideMapDefinition(
            id = GuideMapId.SETTINGS_PART_2,
            titleRes = R.string.guide_map_set2_title,
            subtitleRes = R.string.guide_map_set2_subtitle,
            noteRes = R.string.guide_map_set2_note,
            scrollTarget = GuideAnchorId.SETTINGS_IMPORT_SECTION,
            pins = listOf(
                GuideMapPin(1, GuideAnchorId.SETTINGS_IMPORT_SECTION, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set2_p1_t, R.string.guide_map_set2_p1_b),
                GuideMapPin(2, GuideAnchorId.SETTINGS_DEMO_TOGGLE, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set2_p2_t, R.string.guide_map_set2_p2_b),
                GuideMapPin(3, GuideAnchorId.SETTINGS_SHORTCUTS_SECTION, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set2_p3_t, R.string.guide_map_set2_p3_b),
                GuideMapPin(4, GuideAnchorId.SETTINGS_WALLET_SECTION, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set2_p4_t, R.string.guide_map_set2_p4_b),
                GuideMapPin(5, GuideAnchorId.SETTINGS_CACHE_SECTION, GuidePinPlacement.TRAILING_CENTER, R.string.guide_map_set2_p5_t, R.string.guide_map_set2_p5_b),
            ),
        ),
    )

    fun tip(id: GuideTipId): GuideTipDefinition = allTips.first { it.id == id }

    val allTips: List<GuideTipDefinition> = listOf(
        GuideTipDefinition(
            id = GuideTipId.T01_SENTIERO,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t01_title,
            bodyRes = R.string.guide_tip_t01_body,
            maxDisplays = 2,
        ),
        GuideTipDefinition(
            id = GuideTipId.T02_WHAT_IF,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t02_title,
            bodyRes = R.string.guide_tip_t02_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.OPENED_WHAT_IF,
        ),
        GuideTipDefinition(
            id = GuideTipId.T03_OVERDUE,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t03_title,
            bodyRes = R.string.guide_tip_t03_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.CONFIRMED_OVERDUE,
        ),
        GuideTipDefinition(
            id = GuideTipId.T04_MOVEMENTS,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t04_title,
            bodyRes = R.string.guide_tip_t04_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.INTERACTED_MOVEMENT_ROW,
        ),
        GuideTipDefinition(
            id = GuideTipId.T05_CATEGORY,
            scope = GuideTipScope.ADD_TRANSACTION_SHEET,
            titleRes = R.string.guide_tip_t05_title,
            bodyRes = R.string.guide_tip_t05_body,
            maxDisplays = 1,
        ),
        GuideTipDefinition(
            id = GuideTipId.T06_FUTURE_DATE,
            scope = GuideTipScope.ADD_TRANSACTION_SHEET,
            titleRes = R.string.guide_tip_t06_title,
            bodyRes = R.string.guide_tip_t06_body,
            maxDisplays = 1,
        ),
        GuideTipDefinition(
            id = GuideTipId.T07_SPLIT,
            scope = GuideTipScope.ADD_TRANSACTION_SHEET,
            titleRes = R.string.guide_tip_t07_title,
            bodyRes = R.string.guide_tip_t07_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.SAVED_SPLIT_EXPENSE,
        ),
        GuideTipDefinition(
            id = GuideTipId.T08_RECONCILE,
            scope = GuideTipScope.EDIT_ACCOUNT_SHEET,
            titleRes = R.string.guide_tip_t08_title,
            bodyRes = R.string.guide_tip_t08_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.ADJUSTED_ACCOUNT_BALANCE,
        ),
        GuideTipDefinition(
            id = GuideTipId.T09_ACCOUNTS,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t09_title,
            bodyRes = R.string.guide_tip_t09_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.INTERACTED_ACCOUNT_ROW,
        ),
        GuideTipDefinition(
            id = GuideTipId.T10_HABITS,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t10_title,
            bodyRes = R.string.guide_tip_t10_body,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.OPENED_HABITS,
            pointsDownward = true,
        ),
        GuideTipDefinition(
            id = GuideTipId.T11_QUICK_ADD,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t11_title,
            bodyRes = R.string.guide_tip_t11_body,
            ctaRes = R.string.guide_tip_t11_cta,
            maxDisplays = 2,
            invalidatingAction = GuideTipAction.OPENED_QUICK_ADD_GUIDE,
        ),
        GuideTipDefinition(
            id = GuideTipId.T12_WALLET,
            scope = GuideTipScope.MAIN_TAB,
            titleRes = R.string.guide_tip_t12_title,
            bodyRes = R.string.guide_tip_t12_body,
            ctaRes = R.string.guide_tip_t12_cta,
            maxDisplays = 1,
            invalidatingAction = GuideTipAction.OPENED_WALLET_GUIDE,
            requiresWalletFeature = true,
        ),
    )
}
