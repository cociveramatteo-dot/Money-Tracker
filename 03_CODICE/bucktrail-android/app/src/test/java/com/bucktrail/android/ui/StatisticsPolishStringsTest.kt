package com.bucktrail.android.ui

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertTrue
import org.junit.Test

class StatisticsPolishStringsTest {
    @Test
    fun shortTrendRangeIncludesMonthCountInEveryLanguage() {
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val builder = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        for (folder in folders) {
            val strings = builder.parse(File("src/main/res/$folder/strings.xml")).getElementsByTagName("string")
            val range = (0 until strings.length)
                .map { strings.item(it) }
                .single { it.attributes.getNamedItem("name").nodeValue == "statistics_range_months" }
                .textContent
            val label = range.format(12)
            assertTrue("$folder: $label", label.contains("12") && label.length > 2)
        }
    }
}
