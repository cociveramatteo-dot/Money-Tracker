package com.bucktrail.android.auth

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** Verifica presenza e coerenza di tutte le chiavi S-89 nelle 7 lingue Android (S-89j, §6.6). */
class SocialAuthStringsTest {
    private val folders = listOf(
        "values",
        "values-en",
        "values-de",
        "values-es",
        "values-fr",
        "values-ja",
        "values-b+zh+Hans",
    )

    private val requiredKeys = listOf(
        "auth_welcome_subtitle",
        "auth_continue_google",
        "auth_continue_email",
        "auth_last_used",
        "auth_legal_privacy",
        "auth_legal_terms",
        "auth_google_unavailable",
        "auth_google_not_configured",
        "auth_error_account_banned",
        "auth_error_provider_disabled",
        "auth_error_social_retry",
        "auth_signin_google_hint",
        "auth_signup_google_hint",
        "auth_apple_android_link",
        "auth_apple_android_title",
        "auth_apple_android_body",
        "auth_apple_android_ok",
        "auth_signed_in_with",
        "auth_provider_email",
        "auth_apple_private_relay",
        "auth_apple_manual_revoke_title",
        "auth_apple_manual_revoke_body",
        "auth_apple_manual_revoke_open",
    )

    @Test
    fun allSocialAuthKeysExistInAllSevenLanguagesAndAndroidHintsDoNotMentionApple() {
        val resDir = File("src/main/res")
        val factory = DocumentBuilderFactory.newInstance()

        for (folder in folders) {
            val doc = factory.newDocumentBuilder().parse(resDir.resolve("$folder/strings.xml"))
            val nodes = doc.getElementsByTagName("string")
            val map = LinkedHashMap<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val name = n.attributes.getNamedItem("name").nodeValue
                map[name] = n.textContent
            }

            for (key in requiredKeys) {
                val value = map[key]
                assertNotNull("Missing $folder/$key", value)
                assertTrue("Blank $folder/$key", value!!.isNotBlank())
                assertFalse("ASCII ellipsis in $folder/$key", value.contains("..."))
            }

            // §6.6 D1 b: suggerimenti C5/C6 su Android NON devono nominare Apple
            assertFalse(
                "C6 Android hint in $folder must not mention Apple",
                map.getValue("auth_signin_google_hint").contains("apple", ignoreCase = true),
            )
            assertFalse(
                "C5 Android hint in $folder must not mention Apple",
                map.getValue("auth_signup_google_hint").contains("apple", ignoreCase = true),
            )
            assertTrue(
                "Missing %1\$s in $folder/auth_signed_in_with",
                map.getValue("auth_signed_in_with").contains("%1\$s"),
            )
        }
    }
}
