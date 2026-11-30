package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** Verifica che tutte le chiavi e i plurali S-80n (`split_*`) esistano e non siano vuoti in tutte e 7 le lingue (§12). */
class SplitStringsTest {
    private val folders = listOf(
        "values",
        "values-en",
        "values-de",
        "values-es",
        "values-fr",
        "values-ja",
        "values-b+zh+Hans",
    )

    private val expectedPlurals = setOf(
        "split_open_credits_count",
        "split_reminder_days",
        "split_people_count",
        "split_open_expenses_count",
        "split_person_owes_count",
    )

    @Test
    fun allSplitStringsAndPluralsExistInAllSevenLanguages() {
        val resDir = File("src/main/res")
        val factory = DocumentBuilderFactory.newInstance()

        fun loadStrings(folder: String): Map<String, String> {
            val doc = factory.newDocumentBuilder().parse(resDir.resolve("$folder/strings.xml"))
            val nodes = doc.getElementsByTagName("string")
            val map = LinkedHashMap<String, String>()
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                val name = node.attributes.getNamedItem("name").nodeValue
                if (name.startsWith("split_")) {
                    map[name] = node.textContent
                }
            }
            return map
        }

        fun loadPlurals(folder: String): Map<String, Set<String>> {
            val doc = factory.newDocumentBuilder().parse(resDir.resolve("$folder/strings.xml"))
            val nodes = doc.getElementsByTagName("plurals")
            val map = LinkedHashMap<String, Set<String>>()
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                val name = node.attributes.getNamedItem("name").nodeValue
                if (name.startsWith("split_")) {
                    val items = HashSet<String>()
                    val children = node.childNodes
                    for (j in 0 until children.length) {
                        val child = children.item(j)
                        if (child.nodeName == "item") {
                            val q = child.attributes.getNamedItem("quantity").nodeValue
                            assertTrue("$folder/$name/$q blank", child.textContent.isNotBlank())
                            items.add(q)
                        }
                    }
                    map[name] = items
                }
            }
            return map
        }

        val baseStrings = loadStrings("values")
        assertTrue("Expected at least 130 split_* strings in values/strings.xml", baseStrings.size >= 130)

        for (folder in folders) {
            val strings = loadStrings(folder)
            assertEquals("Missing/extra split_* strings in $folder", baseStrings.keys, strings.keys)
            strings.forEach { (k, v) ->
                assertTrue("$folder/$k is blank", v.isNotBlank())
            }

            val plurals = loadPlurals(folder)
            assertEquals("Plurals mismatch in $folder", expectedPlurals, plurals.keys)
            val expectedQuantities = if (folder == "values-ja" || folder == "values-b+zh+Hans") setOf("other") else setOf("one", "other")
            plurals.forEach { (k, quantities) ->
                assertEquals("Plural quantities mismatch in $folder/$k", expectedQuantities, quantities)
            }
        }
    }
}
