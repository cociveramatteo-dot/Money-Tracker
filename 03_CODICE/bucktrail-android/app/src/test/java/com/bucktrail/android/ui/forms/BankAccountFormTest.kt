package com.bucktrail.android.ui.forms

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test

class BankAccountFormTest {
    @Test
    fun pendingLinksBlockSaveAndShowHintTogether() {
        val vectors = requireNotNull(javaClass.classLoader?.getResource("bank-draft-save-vectors.json"))
        for (vector in Json.parseToJsonElement(vectors.readText()).jsonArray) {
            val fields = vector.jsonObject
            assertEquals(
                fields.getValue("id").jsonPrimitive.content,
                fields.getValue("blocksSave").jsonPrimitive.boolean,
                bankDraftsBlockSave(
                    hasBankControls = fields.getValue("hasBankControls").jsonPrimitive.boolean,
                    hasDraftLinks = fields.getValue("hasDraftLinks").jsonPrimitive.boolean,
                    receptionEnabled = fields.getValue("receptionEnabled").jsonPrimitive.boolean,
                    connectionEnabled = fields.getValue("connectionEnabled").jsonPrimitive.boolean,
                ),
            )
        }
    }
}
