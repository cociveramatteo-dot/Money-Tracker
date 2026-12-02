package com.bucktrail.android.store

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class StoreStringsTest {
    private val folders = listOf(
        "values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans"
    )
    private val requiredKeys = listOf(
        "store_p1_title", "store_p3_title", "store_p3_body",
        "store_value_1", "store_value_2", "store_value_3",
        "store_p1_price_line", "store_p3_price_line", "store_after_trial_disclosure",
        "store_price_unavailable", "store_start_trial_cta", "store_buy_now_cta",
        "store_buy_now_a11y", "store_export_my_data", "store_restore_cta",
        "store_try_demo_cta", "store_not_now", "store_pending_message",
        "store_pending_short", "store_banner_readonly", "store_banner_unlock",
        "store_banner_not_started", "store_banner_start", "store_banner_buy",
        "store_dismiss_banner", "store_trial_last_day", "store_trial_less_than_day",
        "store_trial_days_remaining", "store_p5_title", "store_p5_subtitle",
        "store_p5_subtitle_other_platform_android", "store_p5_cta",
        "store_settings_section", "store_settings_status_label", "store_settings_unlock_cta",
        "store_manage_google_play", "store_status_loading", "store_status_demo",
        "store_status_purchased", "store_status_other_platform_android",
        "store_status_not_started", "store_status_expired", "store_restore_success",
        "store_restore_not_found_android", "store_restore_failed", "store_error_offline",
        "store_error_unverified", "store_error_generic", "store_not_configured",
        "store_delete_account_purchase_note"
    )

    @Test
    fun allStoreKeysPresentInAllSevenLanguages() {
        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val factory = DocumentBuilderFactory.newInstance()
        for (folder in folders) {
            val file = File(resDir, "$folder/strings.xml")
            assertTrue("Missing ${file.path}", file.exists())
            val doc = factory.newDocumentBuilder().parse(file)
            val nodes = doc.getElementsByTagName("string")
            val found = mutableMapOf<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val name = n.attributes?.getNamedItem("name")?.nodeValue ?: continue
                found[name] = n.textContent.trim()
            }
            for (key in requiredKeys) {
                assertTrue("Missing or empty '$key' in $folder", !found[key].isNullOrBlank())
            }
        }
    }
}
