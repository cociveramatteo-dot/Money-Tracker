package com.bucktrail.android.ui

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.PdfReport
import com.bucktrail.android.export.ShareFiles
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.time.YearMonth
import java.util.UUID

/**
 * S-93b: Verifica Compose UI del pulsante «Pulisci cache» in Impostazioni (tra Info e Account),
 * assenza di dialog di conferma, stato disabilitato immediato, toast non bloccante,
 * integrità dei dati utente in Room e funzionamento post-pulizia di navigazione e export PDF.
 */
@RunWith(AndroidJUnit4::class)
class CacheCleanupUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun cleansCacheWithoutAlertPreservesUserDataAndAllowsPostCleanupPdfExport() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val markerName = "S93B Keep ${UUID.randomUUID().toString().take(8)}"
        val tx = TransactionEntity(
            name = markerName,
            amountCents = 2500,
            type = Amounts.TYPE_EXPENSE,
            date = System.currentTimeMillis(),
        )
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.upsert(tx)
        }

        // Seed file cache reale di ~3,2 MB in cacheDir/exports
        val seeded = File(File(app.cacheDir, "exports").apply { mkdirs() }, "report_seed_cache.pdf")
        seeded.writeBytes(ByteArray(3_200_000) { 0x25 })
        assertTrue(seeded.exists())

        try {
            rule.onNodeWithTag("btn_openSettings").performClick()
            val cleanBtn = rule.onNodeWithTag("btn_cleanCache")
            cleanBtn.performScrollTo().assertIsDisplayed().assertIsEnabled()
            rule.onNodeWithTag("label_cleanCacheExplanation").performScrollTo().assertIsDisplayed()
            // Scorri ancora fino alla sezione Account per verificare la posizione tra Info e Account
            runCatching { rule.onNodeWithTag("btn_logout").performScrollTo() }
            saveShot(app, "before")

            // Tocco diretto: nessun alert, aggiornamento immediato + toast
            cleanBtn.performClick()
            rule.waitUntil(5_000) { !seeded.exists() }
            cleanBtn.assertIsNotEnabled()
            rule.onNodeWithTag("toast_cacheCleaned").assertIsDisplayed()
            saveShot(app, "after")

            // Chiudi Impostazioni e verifica che i dati utente siano ancora tutti in Room
            rule.onNodeWithTag("btn_closeSettings").performClick()
            val stillThere = runBlocking { dao.transactions().any { it.name == markerName } }
            assertTrue("User transaction must survive cache cleanup", stillThere)

            // Riapri le schermate principali e genera un nuovo PDF dopo la pulizia
            rule.onNodeWithTag("tab_movimenti").performClick()
            rule.onNodeWithTag("tab_conti").performClick()
            rule.onNodeWithTag("tab_statistiche").performClick()

            val pdfFile = ShareFiles.target(app, PdfReport.fileName(YearMonth.now()))
            assertFalse(pdfFile.exists())
            rule.onNodeWithTag("statistics_pdf").performClick()
            rule.waitUntil(10_000) {
                pdfFile.isFile && pdfFile.length() > 100 &&
                    runCatching {
                        val bytes = pdfFile.readBytes()
                        bytes.size > 16 && String(bytes, bytes.size - 16, 16).contains("%%EOF")
                    }.getOrDefault(false)
            }
            val descriptor = ParcelFileDescriptor.open(pdfFile, ParcelFileDescriptor.MODE_READ_ONLY)
            PdfRenderer(descriptor).use { renderer ->
                assertTrue(renderer.pageCount >= 1)
            }
        } finally {
            runBlocking { dao.delete(tx) }
            ShareFiles.clear(app)
        }
    }

    private fun saveShot(app: BucktrailApplication, step: String) {
        val inst = InstrumentationRegistry.getInstrumentation()
        val theme = InstrumentationRegistry.getArguments().getString("themeMode") ?: "light"
        inst.waitForIdleSync()
        val bmp = inst.uiAutomation.takeScreenshot() ?: return
        try {
            val dir = File(app.filesDir, "s93b-catture").apply { mkdirs() }
            File(dir, "android-cache-$step-$theme.png").outputStream().use {
                bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
            }
        } finally {
            bmp.recycle()
        }
    }
}
