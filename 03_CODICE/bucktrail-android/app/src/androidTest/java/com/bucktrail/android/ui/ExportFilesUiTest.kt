package com.bucktrail.android.ui

import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.MainActivity
import com.bucktrail.android.R
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.CsvExport
import com.bucktrail.android.domain.PdfReport
import com.bucktrail.android.export.ShareFiles
import java.time.YearMonth
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ExportFilesUiTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test
    fun generatesReadableCsvJsonAndPdfFromTheirNormalScreens() {
        val app = rule.activity.application as BucktrailApplication
        val dao = app.demoDatabase.dao()
        val expense = TransactionEntity(
            name = "ST export \"${UUID.randomUUID()}\"",
            amountCents = 1937, type = Amounts.TYPE_EXPENSE, date = System.currentTimeMillis(),
        )
        runBlocking {
            app.prefs.setNotifications(false)
            app.setDemoMode(true)
            dao.upsert(expense)
        }
        try {
            rule.onNodeWithTag("btn_openSettings").performClick()
            rule.onNodeWithTag("btn_generateCsv").performScrollTo().performClick()
            val csv = ShareFiles.target(app, CsvExport.FILE_NAME)
            val token = expense.name.substringAfter('"').substringBeforeLast('"')
            rule.waitUntil(7_500) { csv.isFile && csv.readText().contains(token) }
            val csvData = csv.readText()
            assertTrue(csvData.contains("\"\"$token\"\""))
            rule.onNodeWithText(rule.activity.getString(R.string.condividi_csv)).assertIsDisplayed()
            captureStressScreen("flussi", "export-csv")

            rule.onNodeWithTag("btn_generateJson").performScrollTo().performClick()
            val json = ShareFiles.target(app, JsonExport.FILE_NAME)
            rule.waitUntil(7_500) { json.isFile && json.readText().contains(token) }
            val backup = JSONObject(json.readText())
            assertEquals(2, backup.getInt("formatVersion"))
            assertTrue(backup.getJSONArray("transactions").toString().contains(token))
            rule.onNodeWithText(rule.activity.getString(R.string.esporta_json_condividi)).assertIsDisplayed()
            captureStressScreen("flussi", "export-json")
            rule.onNodeWithTag("btn_closeSettings").performClick()

            rule.onNodeWithTag("tab_statistiche").performClick()
            val file = ShareFiles.target(app, PdfReport.fileName(YearMonth.now()))
            val started = System.currentTimeMillis()
            rule.onNodeWithTag("statistics_pdf").performClick()
            rule.waitUntil(10_000) { file.length() > 0 && file.lastModified() >= started }
            val descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            PdfRenderer(descriptor).use { renderer ->
                assertTrue(renderer.pageCount >= 1)
                renderer.openPage(0).use { page -> assertTrue(page.width > 0 && page.height > 0) }
            }
            captureStressScreen("flussi", "export-pdf")
        } finally {
            runBlocking { dao.delete(expense) }
        }
    }
}
