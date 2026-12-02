package com.bucktrail.android.banknotif.engine

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

object BankProfilesLoader {
    private val json = Json { ignoreUnknownKeys = true }

    fun parseJson(raw: String): List<BankProfile> {
        val root = json.parseToJsonElement(raw).jsonObject
        val arr = root["profiles"]?.jsonArray ?: return emptyList()
        return arr.mapNotNull { el ->
            val obj = el.jsonObject
            val id = obj["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val sources = obj["sources"]?.jsonObject ?: return@mapNotNull null
            val ios = sources["iosAppNames"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            val android = sources["androidPackages"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            val match = obj["match"]?.jsonObject
            val titleAll = match?.get("titleContainsAll")?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            val bodyAll = match?.get("bodyContainsAll")?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            val kindRaw = obj["kind"]?.jsonPrimitive?.content ?: "unknown"
            val dirRaw = obj["direction"]?.jsonPrimitive?.content ?: "unknown"
            val kind = MovementKind.entries.firstOrNull { it.wireName == kindRaw } ?: MovementKind.UNKNOWN
            val direction = MovementDirection.entries.firstOrNull { it.wireName == dirRaw } ?: MovementDirection.UNKNOWN
            val amountAfter = obj["amount"]?.jsonObject?.get("after")?.jsonPrimitive?.content
            val merchObj = obj["merchant"]?.jsonObject
            val merchantAfter = merchObj?.get("after")?.jsonPrimitive?.content
            val merchantUntil = merchObj?.get("until")?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            val last4After = obj["last4"]?.jsonObject?.get("after")?.jsonPrimitive?.content
            val samples = obj["samples"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty()
            BankProfile(
                id = id,
                iosAppNames = ios,
                androidPackages = android,
                titleContainsAll = titleAll,
                bodyContainsAll = bodyAll,
                kind = kind,
                direction = direction,
                amountAfter = amountAfter,
                merchantAfter = merchantAfter,
                merchantUntil = merchantUntil,
                last4After = last4After,
                samples = samples
            )
        }
    }
}
