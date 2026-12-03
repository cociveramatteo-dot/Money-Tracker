package com.bucktrail.android.ui

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertTrue
import org.junit.Test

class RecurrenceConfirmationStringsTest {
    @Test
    fun eachLanguageIncludesTheSeriesAndDateForEveryDeletionScope() {
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val scopes = listOf("occurrence", "from", "after", "all", "month")
        val builder = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        for (folder in folders) {
            val strings = builder.parse(File("src/main/res/$folder/strings.xml")).getElementsByTagName("string")
            val translations = (0 until strings.length).map { strings.item(it) }
            fun translation(suffix: String) = translations.single {
                it.attributes.getNamedItem("name").nodeValue == "delete_recurrence_$suffix"
            }.textContent

            for (scope in scopes) {
                val text = translation(scope).format("Series 17%", "2026-12-29")
                assertTrue("$folder/$scope: $text", "Series 17%" in text && "2026-12-29" in text)
            }
            assertTrue("$folder: completed movements", translation("keep_history").isNotBlank())
        }
    }
}
