package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.data.DemoSeeder
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.guide.GuideChapterId
import com.bucktrail.android.ui.guide.GuideController
import com.bucktrail.android.ui.guide.GuideFeatures
import com.bucktrail.android.ui.guide.GuideMapId
import com.bucktrail.android.ui.guide.GuideTipId
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/**
 * Test UI Compose S-91a (Tour e Guida Android):
 * 1. Benvenuto (4 schermate W1..W4, «Inizia», una volta sola per installazione).
 * 2. Capitolo 1 completo (Settings → Guida → Giro → 1.1..1.4 → Fine capitolo → Torna ai tuoi dati intatti).
 * 3. Suite di cattura visiva (`-e s91Audit light|dark|de_xl|small360`) per controllo rigoroso pixel-per-pixel.
 */
@RunWith(AndroidJUnit4::class)
class GuideS91UiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Before
    fun setUp() {
        GuideFeatures.resetTestOverrides()
        GuideFeatures.enableGuideInInstrumentationTests = true
    }

    @After
    fun tearDown() {
        GuideFeatures.resetTestOverrides()
    }

    private fun waitController(): GuideController {
        rule.waitUntil(10_000) { GuideFeatures.activeControllerForTest != null }
        val ctrl = GuideFeatures.activeControllerForTest
        assertNotNull(ctrl)
        return ctrl!!
    }

    @Test
    fun welcomeFlowShowsFourScreensAndMarksSeenOncePerInstall() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
        }
        val ctrl = waitController()
        rule.runOnUiThread {
            GuideFeatures.forcedWelcomeInTest = true
            ctrl.isPresentingWelcome = true
        }
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("welcome_screen").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("welcome_title_0").assertIsDisplayed()

        // Scorri fino a W4
        rule.onNodeWithTag("welcome_next").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("welcome_title_1").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("welcome_next").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("welcome_title_2").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("welcome_next").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("welcome_title_3").fetchSemanticsNodes().isNotEmpty() }

        // «Inizia» chiude il benvenuto e lo segna come visto
        rule.onNodeWithTag("welcome_start").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("welcome_screen").fetchSemanticsNodes().isEmpty() }
        assertTrue("Welcome must be marked seen after completion", ctrl.hasSeenWelcome)
        assertFalse("Welcome must NOT reopen automatically once seen", ctrl.shouldShowInitialWelcome)
        assertFalse("Welcome dialog must remain closed", ctrl.isPresentingWelcome)
    }

    @Test
    fun chapterOneTourWalkthroughPreservesRealUserData() {
        val app = rule.activity.application as BucktrailApplication
        val realDao = app.database.dao()
        val markerName = "S91A Real Marker ${UUID.randomUUID().toString().take(8)}"
        val realTx = TransactionEntity(
            name = markerName,
            amountCents = 4200,
            type = Amounts.TYPE_EXPENSE,
            date = System.currentTimeMillis(),
        )
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
            realDao.upsert(realTx)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }
        val ctrl = waitController()
        rule.runOnUiThread { ctrl.markWelcomeSeen() }
        rule.waitForIdle()

        try {
            // Apri Impostazioni → Guida → Giro guidato → Capitolo 1
            rule.onNodeWithTag("btn_openSettings").performClick()
            rule.onNodeWithTag("settings_guide_row").performScrollTo().performClick()
            rule.waitUntil(5_000) { rule.onAllNodesWithTag("guide_hub_tour").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_hub_tour").performClick()
            rule.waitUntil(5_000) { rule.onAllNodesWithTag("guide_chapter_picker").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_chapter_${GuideChapterId.BASICS.raw}").performClick()

            // Tappa 1.1 (Home hero)
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.1").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_bubble_1.1").assertIsDisplayed()
            rule.onNodeWithTag("guide_tour_next").performClick()

            // Tappa 1.2 (Da confermare)
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.2").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_bubble_1.2").assertIsDisplayed()
            rule.onNodeWithTag("guide_tour_next").performClick()

            // Tappa 1.3 (Nuovo movimento dialog)
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.3").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_bubble_1.3").assertIsDisplayed()
            // S-91r: «Indietro» riporta alla tappa precedente, poi si riprende
            rule.onNodeWithTag("guide_tour_back").performClick()
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.2").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_next").performClick()
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.3").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_next").performClick()

            // Tappa 1.4 (Movimenti prima riga)
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_tour_bubble_1.4").fetchSemanticsNodes().isNotEmpty() }
            rule.onNodeWithTag("guide_tour_bubble_1.4").assertIsDisplayed()
            rule.onNodeWithTag("guide_tour_finish").performClick()

            // Riepilogo fine capitolo 1 → Torna ai tuoi dati
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_chapter_done_${GuideChapterId.BASICS.raw}").fetchSemanticsNodes().isNotEmpty() }
            assertTrue(GuideChapterId.BASICS in ctrl.completedChapters)
            rule.onNodeWithTag("guide_done_returnData").performClick()
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_chapter_done_${GuideChapterId.BASICS.raw}").fetchSemanticsNodes().isEmpty() }

            // Verifica: modalità demo spenta e movimento reale dell'utente intatto
            rule.waitUntil(5_000) { runBlocking { !app.repository.state.first().demo } }
            val intact = runBlocking { realDao.transactions().any { it.name == markerName } }
            assertTrue("Real user transaction must remain intact after demo tour", intact)
        } finally {
            runBlocking {
                app.setDemoMode(false)
                realDao.delete(realTx)
            }
        }
    }

    @Test
    fun auditCaptureVisualSuite() {
        val mode = InstrumentationRegistry.getArguments().getString("s91Audit") ?: return
        val app = rule.activity.application as BucktrailApplication
        val ctrl = waitController()
        val outDir = File(app.filesDir, "s91-audit-$mode").apply {
            if (exists()) deleteRecursively()
            mkdirs()
        }

        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }
        rule.runOnUiThread {
            ctrl.markWelcomeSeen()
            ctrl.reopenGettingStarted()
        }
        pause(450)

        // 1. Welcome screens
        rule.runOnUiThread { ctrl.isPresentingWelcome = true }
        waitTag("welcome_title_0")
        pause(350)
        shot(outDir, "01-welcome-w1")
        if (mode == "light") {
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_1"); pause(300); shot(outDir, "02-welcome-w2")
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_2"); pause(300); shot(outDir, "03-welcome-w3")
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_3"); pause(300); shot(outDir, "04-welcome-w4")
        } else {
            // Su dark / de_xl / small360 controlliamo W1 e W4
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_1")
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_2")
            rule.onNodeWithTag("welcome_next").performClick()
            waitTag("welcome_title_3"); pause(300); shot(outDir, "04-welcome-w4")
        }
        rule.onNodeWithTag("welcome_start").performClick()
        pause(350)

        // 2. Empty states (real DB vuoto) + Primi passi card
        runBlocking {
            app.database.clearAllTables()
            app.setDemoMode(false)
        }
        rule.runOnUiThread { ctrl.reopenGettingStarted() }
        pause(500)
        shot(outDir, "05-empty-home-primipassi")

        if (mode == "light") {
            rule.onNodeWithTag("tab_movimenti").performClick(); pause(400); shot(outDir, "06-empty-movimenti")
            rule.onNodeWithTag("tab_pianifica").performClick(); pause(400); shot(outDir, "07-empty-budget")
            rule.runOnUiThread { ctrl.requestedPlanningSegment = 1 }; pause(400); shot(outDir, "08-empty-obiettivi")
            rule.runOnUiThread { ctrl.requestedPlanningSegment = 0 }
            rule.onNodeWithTag("tab_conti").performClick(); pause(400); shot(outDir, "09-empty-conti")
            rule.onNodeWithTag("tab_statistiche").performClick(); pause(400)
            rule.runOnUiThread { ctrl.requestedOpenHabits = true }; pause(450); shot(outDir, "10-empty-abitudini")
            rule.runOnUiThread { ctrl.requestedDismissSheetsToken++ }
            pause(300)
            rule.onNodeWithTag("tab_home").performClick(); pause(300)
        }

        // 3. Guida hub & subpages
        rule.onNodeWithTag("btn_openSettings").performClick()
        waitTag("settings_guide_row")
        rule.onNodeWithTag("settings_guide_row").performScrollTo().performClick()
        waitTag("guide_hub_tour")
        pause(350)
        shot(outDir, "11-guida-hub")

        rule.onNodeWithTag("guide_hub_gestures").performClick()
        waitTag("guide_gestures_screen")
        pause(350)
        shot(outDir, "12-guida-gesti")
        rule.onNodeWithTag("guide_subpage_back").performClick()
        waitTag("guide_hub_tour")

        if (mode == "light") {
            rule.onNodeWithTag("guide_hub_quickAdd").performClick(); pause(350); shot(outDir, "13-guida-rapida-android")
            rule.onNodeWithTag("guide_subpage_back").performClick(); waitTag("guide_hub_tour")
            rule.onNodeWithTag("guide_hub_primiPassi").performClick(); pause(350); shot(outDir, "15-guida-primipassi")
            rule.onNodeWithTag("guide_subpage_back").performClick(); waitTag("guide_hub_tour")
            rule.onNodeWithTag("guide_hub_e2e").performClick(); pause(350); shot(outDir, "16-guida-e2e")
            rule.onNodeWithTag("guide_subpage_back").performClick(); waitTag("guide_hub_tour")
        }

        // Apri Chapter Picker
        rule.onNodeWithTag("guide_hub_tour").performClick()
        waitTag("guide_chapter_picker")
        pause(350)
        shot(outDir, "17-chapter-picker")

        // 4. Tour Chapters (su dati demo completi e freschi)
        runBlocking {
            app.setDemoMode(true)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }
        pause(450)
        val chaptersToCapture = if (mode == "light") {
            GuideChapterId.entries
        } else {
            listOf(GuideChapterId.BASICS, GuideChapterId.AUTOMATIONS)
        }
        for (ch in chaptersToCapture) {
            runBlocking {
                app.setDemoMode(true)
                DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
            }
            pause(350)
            rule.runOnUiThread {
                ctrl.startChapter(ch, demoModeEnabled = true) { enabled -> runBlocking { app.setDemoMode(enabled) } }
            }
            val steps = com.bucktrail.android.ui.guide.GuideCatalog.steps(ch)
            for ((idx, step) in steps.withIndex()) {
                val tag = "guide_tour_bubble_${step.id}"
                val ok = runCatching { waitTag(tag, 7_000) }.isSuccess
                pause(600)
                if (mode == "light" || step.id in setOf("1.1", "1.3", "5.1")) {
                    shot(outDir, "20-tour-${step.id.replace('.', '_')}")
                }
                if (!ok) break
                val nextTag = if (idx == steps.lastIndex) "guide_tour_finish" else "guide_tour_next"
                rule.onNodeWithTag(nextTag).performClick()
                pause(450)
            }
            if (mode == "light" && ch == GuideChapterId.BASICS) {
                runCatching { waitTag("guide_chapter_done_${ch.raw}", 4_000) }
                pause(350)
                shot(outDir, "21-tour-done-basics")
            }
            rule.runOnUiThread {
                ctrl.completedChapterSummary = null
                ctrl.cancelTour { enabled -> runBlocking { app.setDemoMode(enabled) } }
            }
            pause(350)
        }

        // 5. Pin Maps (on demo data so every element is populated)
        runBlocking {
            app.setDemoMode(true)
            DemoSeeder.forceReset(app.demoDatabase.dao(), app.prefs, app::demoName)
        }
        pause(400)
        val mapsToCapture = if (mode == "light") {
            GuideMapId.entries
        } else {
            listOf(GuideMapId.HOME_TOP, GuideMapId.SETTINGS_PART_2)
        }
        for ((i, mapId) in mapsToCapture.withIndex()) {
            rule.runOnUiThread { ctrl.openMap(mapId) }
            runCatching { waitTag("guide_map_overlay_${mapId.raw}", 6_000) }
            pause(650)
            shot(outDir, "30-map-${String.format("%02d", i + 1)}-${mapId.raw}")
            rule.runOnUiThread { ctrl.closeMap() }
            pause(250)
        }

        // 6. Contextual tips (in real mode with demo-like seeded data? No, forcedTipId works even in demo!)
        val tipsToCapture = if (mode == "light") {
            listOf(
                GuideTipId.T01_SENTIERO to "tab_home",
                GuideTipId.T02_WHAT_IF to "tab_home",
                GuideTipId.T03_OVERDUE to "tab_home",
                GuideTipId.T04_MOVEMENTS to "tab_movimenti",
                GuideTipId.T09_ACCOUNTS to "tab_conti",
                GuideTipId.T10_HABITS to "tab_statistiche",
                GuideTipId.T11_QUICK_ADD to "tab_home",
                GuideTipId.T12_WALLET to "tab_home",
            )
        } else {
            listOf(GuideTipId.T01_SENTIERO to "tab_home")
        }
        for ((tipId, tabTag) in tipsToCapture) {
            rule.runOnUiThread {
                ctrl.requestedDismissSheetsToken++
                GuideFeatures.forcedTipIdInTest = tipId
                ctrl.tips.bumpRevision()
            }
            pause(250)
            runCatching { rule.onNodeWithTag(tabTag).performClick() }
            pause(450)
            runCatching { rule.onNodeWithTag("guide_tip_${tipId.raw}").performScrollTo() }
            if (tipId == GuideTipId.T10_HABITS) {
                runCatching { rule.onNodeWithTag("statistics_bottom_spacer").performScrollTo() }
            }
            pause(350)
            shot(outDir, "40-tip-${tipId.raw}")
        }
        GuideFeatures.forcedTipIdInTest = null
        runBlocking { app.setDemoMode(false) }
    }

    private fun waitTag(tag: String, timeoutMs: Long = 6_000) {
        rule.waitUntil(timeoutMs) {
            rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun pause(ms: Long) {
        rule.waitForIdle()
        InstrumentationRegistry.getInstrumentation().waitForIdleSync()
        Thread.sleep(ms)
    }

    private fun shot(dir: File, name: String) {
        val inst = InstrumentationRegistry.getInstrumentation()
        rule.waitForIdle()
        inst.waitForIdleSync()
        inst.uiAutomation.executeShellCommand("screencap -p /sdcard/Download/s91a-${dir.name.removePrefix("s91-audit-")}-$name.png").close()
        val bmp = inst.uiAutomation.takeScreenshot() ?: return
        try {
            File(dir, "$name.png").outputStream().use {
                bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
            }
        } finally {
            bmp.recycle()
        }
    }

    private fun sdShot(name: String) {
        rule.waitForIdle()
        InstrumentationRegistry.getInstrumentation().uiAutomation
            .executeShellCommand("screencap -p /sdcard/Download/s91-$name.png").close()
        Thread.sleep(600)
    }

    @Test
    fun contextualHelpButtonsOpenTheRightMap() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
            app.entitlements.startLocalTrial()   // prova locale: il test non dipende dallo stato dell'emulatore
        }
        waitController()
        rule.onNodeWithTag("tab_movimenti").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("btn_advancedFilter").fetchSemanticsNodes().isNotEmpty() }
        sdShot("help-movimenti")
        if (rule.onAllNodesWithTag("guide_primiPassi_toggle").fetchSemanticsNodes().isNotEmpty()) {
            rule.onNodeWithTag("guide_primiPassi_toggle").performClick(); Thread.sleep(900)
            sdShot("primi-aperta")
            rule.onNodeWithTag("guide_primiPassi_toggle").performClick(); Thread.sleep(900)
        }
        // Movimenti: nessun «?» (tolto su richiesta di Matteo, 2026-12-10)
        rule.onAllNodesWithTag("btn_movementsMapHelp").assertCountEquals(0)

        rule.onNodeWithTag("tab_conti").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("btn_accountsMapHelp").fetchSemanticsNodes().isNotEmpty() }
        sdShot("help-conti")
        rule.onNodeWithTag("btn_accountsMapHelp").assertIsDisplayed().performClick()
        rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_map_overlay_accounts").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("guide_map_overlay_accounts").assertIsDisplayed()
        rule.onNodeWithTag("guide_map_close").performClick()
        // Le Mappe usano la demo ma, chiuse, tornano ai dati dell'utente
        rule.waitUntil(8_000) { !app.repository.isDemo }

        // S-91r: «?» anche in Home, Statistiche, Pianifica
        for ((tab, button, map) in listOf(
            Triple("tab_home", "btn_homeMapHelp", "homeTop"),
            Triple("tab_statistiche", "btn_statisticsMapHelp", "statistics"),
            Triple("tab_pianifica", "btn_planningMapHelp", "planning"),
        )) {
            rule.onNodeWithTag(tab).performClick()
            rule.waitUntil(5_000) { rule.onAllNodesWithTag(button).fetchSemanticsNodes().isNotEmpty() }
            sdShot("help-$map")
            rule.onNodeWithTag(button).assertIsDisplayed().performClick()
            rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_map_overlay_$map").fetchSemanticsNodes().isNotEmpty() }
            Thread.sleep(1500)
            sdShot("help-$map-mappa")
            rule.onNodeWithTag("guide_map_close").performClick()
            rule.waitUntil(8_000) { !app.repository.isDemo }
        }

        // «?» nel foglio Nuovo movimento
        runBlocking { app.setDemoMode(true) }   // senza conti reali il «+» aprirebbe «Nuovo conto»
        rule.waitUntil(8_000) { app.repository.isDemo }
        rule.onNodeWithTag("tab_home").performClick()
        rule.onNodeWithTag("fabButton").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithText(rule.activity.getString(com.bucktrail.android.R.string.spesa_entrata)).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(rule.activity.getString(com.bucktrail.android.R.string.spesa_entrata)).performClick()
        rule.waitUntil(8_000) { rule.onAllNodesWithTag("btn_addTxMapHelp").fetchSemanticsNodes().isNotEmpty() }
        sdShot("help-addtx")
        rule.onNodeWithTag("btn_addTxMapHelp").performClick()
        rule.waitUntil(10_000) { rule.onAllNodesWithTag("guide_map_overlay_addTxTop").fetchSemanticsNodes().isNotEmpty() }
        Thread.sleep(1500)
        sdShot("help-addtx-mappa")
    }

    /** 2026-12-10: la mappa «?» si chiude da sola (come «Chiudi», demo compresa) se cambio scheda. */
    @Test
    fun mapClosesWhenTabChanges() {
        val app = rule.activity.application as BucktrailApplication
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(false)
            app.entitlements.startLocalTrial()
        }
        waitController()
        rule.onNodeWithTag("tab_statistiche").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("btn_statisticsMapHelp").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("btn_statisticsMapHelp").performClick()
        rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_map_overlay_statistics").fetchSemanticsNodes().isNotEmpty() }
        sdShot("mappa-statistiche-aperta")
        rule.onNodeWithTag("guide_map_toggle").performClick(); Thread.sleep(900)
        sdShot("mappa-statistiche-pillola")
        rule.onNodeWithTag("tab_pianifica").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("guide_map_overlay_statistics").fetchSemanticsNodes().isEmpty() }
        rule.waitUntil(8_000) { !app.repository.isDemo }

        rule.onNodeWithTag("tab_conti").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("btn_accountsMapHelp").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("btn_accountsMapHelp").performClick()
        rule.waitUntil(8_000) { rule.onAllNodesWithTag("guide_map_overlay_accounts").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("guide_map_toggle").performClick(); Thread.sleep(900)
        sdShot("mappa-conti-pillola")
        rule.onNodeWithTag("tab_home").performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("guide_map_overlay_accounts").fetchSemanticsNodes().isEmpty() }
    }
}
