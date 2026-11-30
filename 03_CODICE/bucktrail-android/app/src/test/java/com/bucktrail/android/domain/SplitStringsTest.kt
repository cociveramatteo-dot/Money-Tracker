package com.bucktrail.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** Verifica che tutte le chiavi e i plurali delle spese divise esistano, abbiano gli stessi segnaposto e categorie CLDR corrette in tutte e 7 le lingue (S-80p / §12). */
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

    private val extraSplitStringKeys = setOf(
        "da_recuperare",
        "di_cui_da_recuperare",
        "crediti_da_recuperare",
        "includi_nelle_previsioni",
        "somma_i_crediti_aperti_al_saldo_atteso_e",
        "csv_split_role",
        "csv_personal_share",
        "csv_split_role_expense",
        "csv_split_role_reimbursement",
        "demo_person_marco",
        "demo_person_anna",
        "demo_person_luca",
        "demo_tx_rimborso_cena",
        "demo_tx_rimborso_regalo",
    )

    private val expectedPlurals = setOf(
        "split_open_credits_count",
        "split_reminder_days",
        "split_people_count",
        "split_open_expenses_count",
        "split_people_with_me",
        "split_people_without_me",
        "split_detail_equal_parts",
        "split_detail_custom_parts",
        "split_person_owes_count",
        "split_account_delete_splits_count",
        "split_account_delete_reimbursements_count",
    )

    private val placeholderRegex = Regex("""%(?:(\d+)\$)?([sd])""")

    private fun placeholderSignature(value: String): List<String> {
        val slots = LinkedHashMap<Int, String>()
        var nextImplicit = 1
        for (match in placeholderRegex.findAll(value)) {
            val idx = match.groupValues[1].takeIf { it.isNotEmpty() }?.toInt() ?: nextImplicit++
            slots[idx] = match.groupValues[2]
        }
        return slots.keys.sorted().map { "$it:${slots[it]}" }
    }

    @Test
    fun allSplitStringsAndPluralsExistWithMatchingPlaceholdersInAllSevenLanguages() {
        val resDir = File("src/main/res")
        val factory = DocumentBuilderFactory.newInstance()

        fun loadStrings(folder: String): Map<String, String> {
            val doc = factory.newDocumentBuilder().parse(resDir.resolve("$folder/strings.xml"))
            val nodes = doc.getElementsByTagName("string")
            val map = LinkedHashMap<String, String>()
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                val name = node.attributes.getNamedItem("name").nodeValue
                if (name.startsWith("split_") || name in extraSplitStringKeys) {
                    map[name] = node.textContent
                }
            }
            return map
        }

        fun loadPlurals(folder: String): Map<String, Map<String, String>> {
            val doc = factory.newDocumentBuilder().parse(resDir.resolve("$folder/strings.xml"))
            val nodes = doc.getElementsByTagName("plurals")
            val map = LinkedHashMap<String, Map<String, String>>()
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                val name = node.attributes.getNamedItem("name").nodeValue
                if (name.startsWith("split_")) {
                    val items = LinkedHashMap<String, String>()
                    val children = node.childNodes
                    for (j in 0 until children.length) {
                        val child = children.item(j)
                        if (child.nodeName == "item") {
                            val q = child.attributes.getNamedItem("quantity").nodeValue
                            val text = child.textContent
                            assertTrue("$folder/$name/$q blank", text.isNotBlank())
                            assertFalse("ASCII ellipsis in $folder/$name/$q", text.contains("..."))
                            items[q] = text
                        }
                    }
                    map[name] = items
                }
            }
            return map
        }

        val baseStrings = loadStrings("values")
        val basePlurals = loadPlurals("values")
        assertTrue("Expected at least 140 split strings in values/strings.xml, got ${baseStrings.size}", baseStrings.size >= 140)
        assertEquals("Plurals mismatch in values", expectedPlurals, basePlurals.keys)

        for (folder in folders) {
            val strings = loadStrings(folder)
            assertEquals("Missing/extra split strings in $folder", baseStrings.keys, strings.keys)
            strings.forEach { (k, v) ->
                assertTrue("$folder/$k is blank", v.isNotBlank())
                assertFalse("ASCII ellipsis in $folder/$k: $v", v.contains("..."))
                assertEquals(
                    "Placeholder mismatch in $folder/$k",
                    placeholderSignature(baseStrings.getValue(k)),
                    placeholderSignature(v),
                )
            }

            val plurals = loadPlurals(folder)
            assertEquals("Plurals mismatch in $folder", expectedPlurals, plurals.keys)
            val expectedQuantities = when (folder) {
                "values-ja", "values-b+zh+Hans" -> setOf("other")
                "values", "values-es", "values-fr" -> setOf("one", "many", "other")
                else -> setOf("one", "other")
            }
            plurals.forEach { (k, items) ->
                assertEquals("Plural quantities mismatch in $folder/$k", expectedQuantities, items.keys)
                val baseSig = placeholderSignature(basePlurals.getValue(k).getValue("other"))
                items.forEach { (q, text) ->
                    assertEquals(
                        "Plural placeholder mismatch in $folder/$k/$q",
                        baseSig,
                        placeholderSignature(text),
                    )
                }
            }
        }
    }
}
