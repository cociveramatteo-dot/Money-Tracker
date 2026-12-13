package com.bucktrail.android.ui.guide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Test unitari JVM per S-91a (Tour e Guida Android):
 * - Motore dei 12 suggerimenti contestuali (parità 100% con iOS `GuideTipEngine`)
 * - Scheda «Primi passi» (5 voci auto-spuntanti)
 * - Integrità catalogo (5 capitoli, 18 tappe, 10 mappe, 12 suggerimenti)
 * - Audit delle 7 lingue (`strings.xml`): nessuna chiave mancante, nessuna chiave orfana, nessun termine iOS-only.
 */
class GuideTourAndTipsTest {

    @Test
    fun tipEngineShowsOnlyOneAtATimeAndEnforcesOneHourCooldown() {
        var now = 10_000_000L
        val storage = InMemoryGuideTipStorage()
        val engine = GuideTipEngine(storage) { now }
        val ctx = GuideTipContext()

        assertTrue(engine.canShow(GuideTipId.T01_SENTIERO, conditionMet = true, context = ctx))
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T01_SENTIERO, conditionMet = true, context = ctx))
        assertEquals(GuideTipId.T01_SENTIERO, engine.activeTipId)
        assertEquals(1, engine.shownCount(GuideTipId.T01_SENTIERO))

        // Un secondo suggerimento non può apparire mentre T01 è attivo
        assertFalse(engine.canShow(GuideTipId.T02_WHAT_IF, conditionMet = true, context = ctx))

        // Rilasciato T01, per un'ora intera nessun nuovo suggerimento può comparire
        engine.releaseActiveSlot(GuideTipId.T01_SENTIERO)
        assertNull(engine.activeTipId)
        now += GuideTipEngine.HOURLY_COOLDOWN_MS - 1_000L
        assertFalse(engine.canShow(GuideTipId.T02_WHAT_IF, conditionMet = true, context = ctx))

        // Scaduta l'ora, T02 può comparire
        now += 2_000L
        assertTrue(engine.canShow(GuideTipId.T02_WHAT_IF, conditionMet = true, context = ctx))
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T02_WHAT_IF, conditionMet = true, context = ctx))
        assertEquals(GuideTipId.T02_WHAT_IF, engine.activeTipId)
    }

    @Test
    fun tipEngineRespectsMaxDisplaysDismissAndActionInvalidation() {
        var now = 1_000_000L
        val engine = GuideTipEngine(InMemoryGuideTipStorage()) { now }
        val ctx = GuideTipContext()

        // T01 ha maxDisplays = 2
        assertEquals(2, GuideCatalog.tip(GuideTipId.T01_SENTIERO).maxDisplays)
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T01_SENTIERO, true, ctx))
        engine.releaseActiveSlot(GuideTipId.T01_SENTIERO)
        now += GuideTipEngine.HOURLY_COOLDOWN_MS + 1_000L
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T01_SENTIERO, true, ctx))
        engine.releaseActiveSlot(GuideTipId.T01_SENTIERO)
        now += GuideTipEngine.HOURLY_COOLDOWN_MS + 1_000L
        // Terza volta bloccata
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, ctx))

        // T05 (categoria automatica) ha maxDisplays = 1
        assertEquals(1, GuideCatalog.tip(GuideTipId.T05_CATEGORY).maxDisplays)
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T05_CATEGORY, true, ctx))
        engine.releaseActiveSlot(GuideTipId.T05_CATEGORY)
        now += GuideTipEngine.HOURLY_COOLDOWN_MS + 1_000L
        assertFalse(engine.canShow(GuideTipId.T05_CATEGORY, true, ctx))

        // Dismiss definitivo su T04
        assertTrue(engine.markDisplayedIfEligible(GuideTipId.T04_MOVEMENTS, true, ctx))
        engine.dismiss(GuideTipId.T04_MOVEMENTS)
        assertTrue(engine.isDismissedOrDone(GuideTipId.T04_MOVEMENTS))
        now += GuideTipEngine.HOURLY_COOLDOWN_MS + 1_000L
        assertFalse(engine.canShow(GuideTipId.T04_MOVEMENTS, true, ctx))

        // Azione reale su "E se…?" invalida T02 anche se mai visto
        engine.recordAction(GuideTipAction.OPENED_WHAT_IF)
        assertTrue(engine.isDismissedOrDone(GuideTipId.T02_WHAT_IF))
        assertFalse(engine.canShow(GuideTipId.T02_WHAT_IF, true, ctx))

        // Reset riabilita tutto e azzera cooldown e contatori
        engine.resetAllTips()
        assertFalse(engine.isDismissedOrDone(GuideTipId.T02_WHAT_IF))
        assertFalse(engine.isDismissedOrDone(GuideTipId.T04_MOVEMENTS))
        assertEquals(0, engine.shownCount(GuideTipId.T01_SENTIERO))
        assertTrue(engine.canShow(GuideTipId.T01_SENTIERO, true, ctx))
        assertTrue(engine.canShow(GuideTipId.T02_WHAT_IF, true, ctx))
    }

    @Test
    fun tipEngineSuppressesInDemoTourMapWelcomePaywallAndModalScope() {
        val engine = GuideTipEngine(InMemoryGuideTipStorage()) { 5_000_000L }

        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isDemoMode = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isWelcomeVisible = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isTourActive = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isMapActive = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isPaywallOpen = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(paywallShownInSession = true)))
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(suppressForTesting = true)))

        // Con un foglio modale aperto, MAIN_TAB (T01) è soppresso, ma ADD_TRANSACTION_SHEET (T05) e EDIT_ACCOUNT_SHEET (T08) sono ammessi
        assertFalse(engine.canShow(GuideTipId.T01_SENTIERO, true, GuideTipContext(isModalSheetOpen = true)))
        assertTrue(engine.canShow(GuideTipId.T05_CATEGORY, true, GuideTipContext(isModalSheetOpen = true)))
        assertTrue(engine.canShow(GuideTipId.T08_RECONCILE, true, GuideTipContext(isModalSheetOpen = true)))

        // T12 dipende dal flag walletEnabled
        assertFalse(engine.canShow(GuideTipId.T12_WALLET, true, GuideTipContext(walletEnabled = false)))
        assertTrue(engine.canShow(GuideTipId.T12_WALLET, true, GuideTipContext(walletEnabled = true)))

        // Contatori persistiti
        engine.recordHomeOpen()
        engine.recordHomeOpen()
        engine.recordManualMovementSaved()
        assertEquals(2, engine.homeOpenCount)
        assertEquals(1, engine.manualMovementsCount)
    }

    @Test
    fun gettingStartedProgressComputesCountsAndCompletion() {
        val empty = GuideGettingStartedProgress(
            didCompleteBasicsTour = false,
            hasAccount = false,
            hasExpense = false,
            hasPlannedOrFixed = false,
            hasTriedWhatIf = false,
        )
        assertEquals(0, empty.completedCount)
        assertEquals(5, empty.totalCount)
        assertFalse(empty.isAllDone)
        assertEquals(0f, empty.fraction, 0.0001f)

        val partial = empty.copy(didCompleteBasicsTour = true, hasAccount = true, hasExpense = true)
        assertEquals(3, partial.completedCount)
        assertFalse(partial.isAllDone)
        assertEquals(0.6f, partial.fraction, 0.0001f)

        val done = GuideGettingStartedProgress(true, true, true, true, true)
        assertEquals(5, done.completedCount)
        assertTrue(done.isAllDone)
        assertEquals(1f, done.fraction, 0.0001f)
    }

    @Test
    fun catalogHasFullStructureAndAndroidAutomations() {
        assertEquals(6, GuideChapterId.entries.size)
        val allActiveSteps = GuideCatalog.activeTourSteps(walletEnabled = true)
        assertEquals(24, allActiveSteps.size)
        assertEquals(23, GuideCatalog.activeTourSteps(walletEnabled = false).size)
        assertEquals(10, GuideMapId.entries.size)
        assertEquals(12, GuideTipId.entries.size)

        // Ogni tappa, mappa e suggerimento ha risorse stringa valide
        allActiveSteps.forEach { step ->
            assertNotEquals(0, step.titleRes)
            assertNotEquals(0, step.bodyRes)
        }
        GuideMapId.entries.forEach { id ->
            val map = GuideCatalog.map(id)
            assertNotEquals(0, map.titleRes)
            assertTrue("Map $id must have pins", map.pins.isNotEmpty())
        }
        GuideTipId.entries.forEach { id ->
            val tip = GuideCatalog.tip(id)
            assertNotEquals(0, tip.titleRes)
            assertNotEquals(0, tip.bodyRes)
        }

        // Il capitolo sulle automazioni usa le 3 automazioni Android (tile Impostazioni rapide, widget/scorciatoie, Google Wallet)
        val ch5 = GuideCatalog.steps(GuideChapterId.AUTOMATIONS, walletEnabled = true)
        assertEquals(listOf("5.1", "5.2", "5.3"), ch5.map { it.id })
        assertEquals(GuideAnchorId.SETTINGS_QUICK_TILE_ROW, ch5[0].anchor)
        assertEquals(GuideAnchorId.SETTINGS_WIDGET_ROW, ch5[1].anchor)
        assertEquals(GuideAnchorId.SETTINGS_WALLET_SECTION, ch5[2].anchor)
    }

    @Test
    fun allGuideStringsExistInAllSevenLanguagesAndHaveNoIosOnlyTerms() {
        val resRoot = findAndroidResDir()
        val locales = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val byLocale = locales.associateWith { parseGuideStrings(File(resRoot, "$it/strings.xml")) }

        val italianKeys = byLocale.getValue("values").keys
        assertTrue("Expected >= 280 guide_* keys, found ${italianKeys.size}", italianKeys.size >= 280)

        val forbiddenIosTerms = listOf("Siri", "Face ID", "Tocco posteriore", "Back Tap", "iPhone")
        byLocale.forEach { (locale, entries) ->
            val missing = italianKeys - entries.keys
            val extra = entries.keys - italianKeys
            assertTrue("Missing guide_* keys in $locale: $missing", missing.isEmpty())
            assertTrue("Extra guide_* keys in $locale: $extra", extra.isEmpty())
            entries.forEach { (key, value) ->
                assertTrue("Empty value for $key in $locale", value.isNotBlank())
                forbiddenIosTerms.forEach { forbidden ->
                    assertFalse(
                        "Found iOS-only term '$forbidden' in Android $locale/$key: $value",
                        value.contains(forbidden, ignoreCase = true),
                    )
                }
            }
        }
    }

    private fun findAndroidResDir(): File {
        val candidates = listOf(
            File("src/main/res"),
            File("app/src/main/res"),
            File("03_CODICE/bucktrail-android/app/src/main/res"),
        )
        return candidates.firstOrNull { File(it, "values/strings.xml").isFile }
            ?: error("Could not locate app/src/main/res from ${File(".").absolutePath}")
    }

    private fun parseGuideStrings(xmlFile: File): Map<String, String> {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(xmlFile)
        val nodes = doc.getElementsByTagName("string")
        val out = LinkedHashMap<String, String>()
        for (i in 0 until nodes.length) {
            val el = nodes.item(i)
            val name = el.attributes?.getNamedItem("name")?.nodeValue ?: continue
            if (name.startsWith("guide_")) {
                out[name] = el.textContent ?: ""
            }
        }
        return out
    }
}
