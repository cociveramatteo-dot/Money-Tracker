package com.bucktrail.android.ui.guide

import androidx.compose.foundation.ScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import java.util.UUID
import kotlin.math.roundToInt

/** Identificatori univoci delle ancore reali usate dal Giro guidato e dalle Mappe a pallini (S-91a). */
enum class GuideAnchorId {
    // Home
    TAB_BAR,
    TAB_SHORTCUT_PANEL,
    HOME_EYE_BUTTON,
    HOME_SETTINGS_BUTTON,
    HOME_HERO_CARD,
    HOME_TRAIL_CHART,
    HOME_HERO_CREDITS_BADGE,
    HOME_ACCOUNT_ORDER_BUTTON,
    HOME_FIXED_SECTION,
    HOME_OVERDUE_SECTION,
    HOME_RECENT_HEADER,
    HOME_OPEN_CREDITS_CARD,
    FAB_BUTTON,

    // Movimenti
    MOVEMENTS_SEARCH_FIELD,
    MOVEMENTS_TYPE_CHIPS,
    MOVEMENTS_SECONDARY_CHIPS,
    MOVEMENTS_ADVANCED_FILTER,
    MOVEMENTS_FIRST_ROW,

    // Nuovo movimento
    ADD_TX_AMOUNT_FIELD,
    ADD_TX_NAME_AND_AMOUNT_AREA,
    ADD_TX_CATEGORY_ROW,
    ADD_TX_FIXED_TOGGLE,
    ADD_TX_TYPE_NORMAL,
    ADD_TX_TYPE_RECURRING,
    ADD_TX_TYPE_SPLIT,
    ADD_TX_SPLIT_SUMMARY_BOX,
    ADD_TX_DATE_ROW,
    ADD_TX_NOTES_FIELD,
    ADD_TX_SAVE_BUTTON,

    // E se…?
    WHAT_IF_RESULTS_CARD,

    // Pianifica
    PLANNING_SEGMENT_PICKER,
    PLANNING_SORT_BUTTON,
    PLANNING_HERO_CARD,
    PLANNING_FIRST_BUDGET_CARD,

    // Statistiche & Abitudini
    STATISTICS_PDF_BUTTON,
    STATISTICS_RANGE_TOGGLE,
    STATISTICS_MONTH_BAR,
    HABITS_FIRST_CARD,

    // Dettaglio credito
    SPLIT_DETAIL_REGISTER_PAYMENT_ROW,

    // Conti & Modifica conto
    ACCOUNTS_ORDER_BUTTON,
    ACCOUNTS_HERO_CARD,
    ACCOUNTS_FIRST_ROW,
    EDIT_ACCOUNT_BALANCE_AREA,

    // Impostazioni & Automazioni Android
    SETTINGS_CURRENCY_ROW,
    SETTINGS_APP_LOCK_ROW,
    SETTINGS_AUDIT_LOG_ROW,
    SETTINGS_IMPORT_SECTION,
    SETTINGS_DEMO_TOGGLE,
    SETTINGS_WALLET_SECTION,
    SETTINGS_SHORTCUTS_SECTION,
    SETTINGS_QUICK_TILE_ROW,
    SETTINGS_WIDGET_ROW,
    SETTINGS_CACHE_SECTION,
}

/** Finestra/contenitore in cui vive l'overlay del tour o della mappa (ogni Dialog Android ha il suo root). */
enum class GuideTourHost {
    ROOT,
    ADD_TRANSACTION,
    WHAT_IF,
    EDIT_ACCOUNT,
    SPLIT_DETAIL,
    SETTINGS,
}

data class GuideAnchorRecord(
    val token: String,
    val host: GuideTourHost,
    val rectInRoot: Rect,
    val cornerRadiusDp: Float,
    val paddingDp: Float,
)

/** Registro live delle coordinate reali (`boundsInRoot`) di tutte le ancore visibili. */
@Stable
class GuideAnchorRegistry {
    private val _records = mutableStateMapOf<GuideAnchorId, GuideAnchorRecord>()
    val records: Map<GuideAnchorId, GuideAnchorRecord> get() = _records

    fun update(
        id: GuideAnchorId,
        token: String,
        host: GuideTourHost,
        rectInRoot: Rect,
        cornerRadiusDp: Float,
        paddingDp: Float,
    ) {
        if (rectInRoot.width <= 1f || rectInRoot.height <= 1f) return
        val q = Rect(
            left = rectInRoot.left.roundToInt().toFloat(),
            top = rectInRoot.top.roundToInt().toFloat(),
            right = rectInRoot.right.roundToInt().toFloat(),
            bottom = rectInRoot.bottom.roundToInt().toFloat(),
        )
        val existing = _records[id]
        if (existing != null &&
            existing.host == host &&
            existing.rectInRoot == q &&
            existing.cornerRadiusDp == cornerRadiusDp &&
            existing.paddingDp == paddingDp
        ) {
            return
        }
        _records[id] = GuideAnchorRecord(
            token = token,
            host = host,
            rectInRoot = q,
            cornerRadiusDp = cornerRadiusDp,
            paddingDp = paddingDp,
        )
    }

    fun remove(id: GuideAnchorId, token: String) {
        if (_records[id]?.token == token) {
            _records.remove(id)
        }
    }

    fun recordFor(id: GuideAnchorId, host: GuideTourHost): GuideAnchorRecord? =
        _records[id]?.takeIf { it.host == host }
}

val LocalGuideController = compositionLocalOf<GuideController?> { null }
val LocalGuideHost = compositionLocalOf { GuideTourHost.ROOT }

/** Registra la geometria reale della vista tramite `onGloballyPositioned` (`boundsInRoot`), mai coordinate fisse. */
fun Modifier.guideAnchor(
    id: GuideAnchorId,
    cornerRadiusDp: Float = 18f,
    paddingDp: Float = 6f,
    hostOverride: GuideTourHost? = null,
    lockHorizontal: Boolean = false,
): Modifier = composed {
    val controller = LocalGuideController.current ?: return@composed this
    val host = hostOverride ?: LocalGuideHost.current
    val token = remember(id) { UUID.randomUUID().toString() }
    val density = LocalDensity.current.density
    DisposableEffect(controller, id, token) {
        onDispose { controller.anchors.remove(id, token) }
    }
    this.onGloballyPositioned { coords ->
        if (coords.isAttached && coords.size.width > 0 && coords.size.height > 0) {
            val pos = coords.positionInRoot()
            var left = pos.x
            var right = pos.x + coords.size.width.toFloat()
            // Righe con gesto di scorrimento: il buco resta fermo mentre la riga si sposta (S-91r).
            if (lockHorizontal) {
                // Riquadro a tutta larghezza: la riga scorre dentro, il buco non si muove né si restringe.
                val rootWidth = coords.findRootCoordinates().size.width.toFloat()
                left = 12f * density
                right = rootWidth - 12f * density
            }
            val rect = Rect(
                left = left,
                top = pos.y,
                right = right,
                bottom = pos.y + coords.size.height.toFloat(),
            )
            controller.anchors.update(
                id = id,
                token = token,
                host = host,
                rectInRoot = rect,
                cornerRadiusDp = cornerRadiusDp,
                paddingDp = paddingDp,
            )
        }
    }
}

fun Modifier.conditionalGuideAnchor(
    enabled: Boolean,
    id: GuideAnchorId,
    cornerRadiusDp: Float = 18f,
    paddingDp: Float = 6f,
    hostOverride: GuideTourHost? = null,
    lockHorizontal: Boolean = false,
): Modifier = if (enabled) guideAnchor(id, cornerRadiusDp, paddingDp, hostOverride, lockHorizontal) else this

/**
 * Auto-scroll basato sulle coordinate reali (`boundsInRoot`) dell'ancora richiesta da Tour o Mappe:
 * porta l'elemento esattamente nella fascia visibile sicura (sopra tab bar / legenda / sotto header),
 * indipendentemente da dimensione schermo e fontScale.
 */
@Composable
fun GuideAutoScrollEffect(
    scrollState: ScrollState,
    host: GuideTourHost,
    topAnchors: Set<GuideAnchorId> = emptySet(),
) {
    val controller = LocalGuideController.current ?: return
    val density = LocalDensity.current
    val activeKey = controller.requestedScrollNonce
    val mapKey = controller.activeMap
    val stepKey = controller.currentStep?.id

    LaunchedEffect(activeKey, mapKey, stepKey) {
        val activeStep = controller.currentStep?.takeIf { it.host == host }
        val activeMap = controller.activeMap?.takeIf { it.host == host }
        val anchor = when {
            activeStep != null -> activeStep.anchor
            activeMap != null -> controller.requestedScrollAnchor ?: GuideCatalog.map(activeMap).scrollTarget
            else -> controller.requestedScrollAnchor
        } ?: return@LaunchedEffect

        // Barra e pannello stanno sopra lo scorrimento: la pagina resta dov'è.
        if (anchor == GuideAnchorId.TAB_BAR || anchor == GuideAnchorId.TAB_SHORTCUT_PANEL) return@LaunchedEffect

        if (anchor in topAnchors) {
            scrollState.animateScrollTo(0)
            return@LaunchedEffect
        }

        // Attende layout completo della ScrollState e registrazione reale dell'ancora
        var rec: GuideAnchorRecord? = null
        repeat(24) {
            rec = controller.anchors.recordFor(anchor, host)
            if (rec != null && scrollState.maxValue in 1 until Int.MAX_VALUE) return@repeat
            delay(45)
        }
        val found = rec ?: return@LaunchedEffect
        if (scrollState.maxValue <= 0 || scrollState.maxValue == Int.MAX_VALUE) return@LaunchedEffect

        val isMap = activeMap != null
        val desiredTopDp = if (isMap) 150.dp else 220.dp
        val desiredTopPx = with(density) { desiredTopDp.toPx() }
        val delta = (found.rectInRoot.top - desiredTopPx).roundToInt()
        if (kotlin.math.abs(delta) > 12) {
            val target = (scrollState.value + delta).coerceIn(0, scrollState.maxValue)
            scrollState.scrollTo(target)
        }
        // Secondo assestamento dopo il primo scroll (utile con fontScale >= 1.5 su Dialog lunghi)
        delay(80)
        val afterRec = controller.anchors.recordFor(anchor, host)
        if (afterRec != null && scrollState.maxValue in 1 until Int.MAX_VALUE) {
            val delta2 = (afterRec.rectInRoot.top - desiredTopPx).roundToInt()
            if (kotlin.math.abs(delta2) > 20) {
                val target2 = (scrollState.value + delta2).coerceIn(0, scrollState.maxValue)
                scrollState.scrollTo(target2)
            }
        }
    }
}
