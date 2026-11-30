package com.bucktrail.android.sync

import android.annotation.SuppressLint
import android.content.Context
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull

/** `syncService.*` di iOS in SharedPreferences (sopravvive al riavvio; non contiene segreti). */
class SharedPrefsSyncState(context: Context) : SyncStateStore {
    private val prefs = context.applicationContext.getSharedPreferences("bucktrail_sync", Context.MODE_PRIVATE)
    private val lock = Any()

    override var lastUserId: String?
        get() = prefs.getString("lastUserId", null)
        set(v) { prefs.edit().putString("lastUserId", v).apply() }
    override var syncedUserId: String?
        get() = prefs.getString("syncedUserId", null)
        set(v) { prefs.edit().putString("syncedUserId", v).apply() }
    override var lastPull: Long
        get() = prefs.getLong("lastPull", 0)
        set(v) { prefs.edit().putLong("lastPull", v).apply() }
    override var lastSyncedCount: Int
        get() = prefs.getInt("lastSyncedCount", -1)
        set(v) { prefs.edit().putInt("lastSyncedCount", v).apply() }
    override var hasPendingChanges: Boolean
        get() = prefs.getBoolean("pending", false)
        set(v) { prefs.edit().putBoolean("pending", v).apply() }

    override fun accountDeletions(user: String): Set<String> =
        prefs.getStringSet("accountDeletions." + user.lowercase(), emptySet()).orEmpty().toSet()

    override fun setAccountDeletions(user: String, ids: Set<String>) {
        prefs.edit().putStringSet("accountDeletions." + user.lowercase(), ids).apply()
    }

    override var baseline: SyncBaseline?
        get() {
            val text = prefs.getString("baseline", null) ?: return null
            return runCatching {
                val json = Json.parseToJsonElement(text).jsonObject
                fun readTables(name: String) = json[name]?.jsonObject.orEmpty().mapValues { (_, ids) ->
                    ids.jsonArray.map { it.jsonPrimitive.content.lowercase() }.toSet()
                }
                SyncBaseline(json.getValue("user").jsonPrimitive.content.lowercase(), readTables("tables"),
                    readTables("deletedElsewhere"), readTables("ignoredWithoutLocal"))
            }.getOrNull()
        }
        set(value) {
            val editor = prefs.edit()
            if (value == null) {
                editor.remove("baseline").apply()
                return
            }
            fun writeTables(tables: Map<String, Set<String>>) = JsonObject(tables.mapValues { (_, ids) ->
                JsonArray(ids.map { JsonPrimitive(it.lowercase()) })
            })
            val json = buildJsonObject {
                put("user", JsonPrimitive(value.user.lowercase()))
                put("tables", writeTables(value.tables))
                if (value.deletedElsewhere.isNotEmpty()) put("deletedElsewhere", writeTables(value.deletedElsewhere))
                if (value.ignoredWithoutLocal.isNotEmpty()) put("ignoredWithoutLocal", writeTables(value.ignoredWithoutLocal))
            }
            editor.putString("baseline", json.toString()).apply()
        }

    override fun dirty(): Map<String, Long> = synchronized(lock) {
        val text = prefs.getString("dirty", null) ?: return emptyMap()
        runCatching { Json.parseToJsonElement(text).jsonObject.mapValues { it.value.jsonPrimitive.longOrNull ?: 0L } }.getOrDefault(emptyMap())
    }

    private fun write(map: Map<String, Long>) {
        val json: JsonObject = buildJsonObject { map.forEach { (k, v) -> put(k, JsonPrimitive(v)) } }
        prefs.edit().putString("dirty", json.toString()).apply()
    }

    override fun markDirty(ids: Collection<String>, stamp: Long) = synchronized(lock) { write(dirty() + ids.associateWith { stamp }) }

    override fun clearDirty(uploaded: Map<String, Long>) = synchronized(lock) {
        val current = dirty()
        write(current.filter { (id, stamp) -> uploaded[id] != stamp })
    }

    override fun reset() { prefs.edit().clear().apply() }

    /**
     * S-71s3: `commit()` sincrono anche senza modifiche scrive su disco lo stato in memoria e attende le `apply()`
     * ancora in coda, così i segni dell'import/Annulla sopravvivono a una chiusura immediata dell'app.
     */
    @SuppressLint("ApplySharedPref") // voluto: la scrittura deve essere sincrona e durevole
    override fun flush() {
        prefs.edit().commit()
    }
}
