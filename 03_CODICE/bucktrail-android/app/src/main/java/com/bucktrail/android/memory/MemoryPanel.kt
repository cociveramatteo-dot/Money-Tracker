package com.bucktrail.android.memory

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.addJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import java.io.IOException
import java.util.Locale
import java.util.UUID

internal data class MemoryPanelSnapshot(val bytes: Long, val entries: List<MemoryPanelEntry>)

internal data class MemoryPanelEntry(
    val id: String,
    val kind: Kind,
    val relation: String = "",
    val source: String = "",
    val from: String = "",
    val target: String = "",
    val label: String? = null,
    val state: String = "",
    val confirmations: Int = 0,
    val corrections: Int = 0,
    val at: Long = 0,
    val deletedAt: Long? = null,
    val detail: String? = null,
) {
    enum class Kind { ACCOUNTS, NAMES, FORMATS, IGNORED, TRANSFERS, PEOPLE }
}

private const val panelEventPrefix = "memory-panel:"
private const val archivePrefix = "memory-panel-deleted:"

// Il plugin di serializzazione non è attivo nel modulo: JSON scritto e letto a mano (stesso formato).
private data class PanelRemoval(val id: String, val table: PanelTable, val at: Long, val rows: List<List<String?>>) {
    fun toJson(): String = buildJsonObject {
        put("id", id)
        put("table", table.table)
        put("at", at)
        putJsonArray("rows") { rows.forEach { row -> addJsonArray { row.forEach { add(it) } } } }
    }.toString()

    companion object {
        fun fromJson(value: String): PanelRemoval? {
            val obj = Json.parseToJsonElement(value).jsonObject
            val table = PanelTable.entries.firstOrNull { it.table == obj["table"]?.jsonPrimitive?.contentOrNull } ?: return null
            val rows = obj["rows"]?.jsonArray?.map { row -> row.jsonArray.map { (it as? JsonPrimitive)?.contentOrNull } } ?: return null
            return PanelRemoval(
                obj["id"]?.jsonPrimitive?.contentOrNull ?: return null,
                table,
                obj["at"]?.jsonPrimitive?.contentOrNull?.toLongOrNull() ?: return null,
                rows,
            )
        }
    }
    fun entry(): MemoryPanelEntry? = rows.firstOrNull()?.let { row ->
        when (table) {
            PanelTable.FORMAT -> formatEntry(row, id, rows.size, at)
            PanelTable.IGNORE -> ignoreEntry(row, id, at)
        }
    }
}

private enum class PanelTable(val table: String, val columns: String, val placeholders: String) {
    FORMAT("format_template", "source_key,title_key,spec,state,confirmations,corrections,last_applied_at,created_at", "?,?,?,?,?,?,?,?"),
    IGNORE("ignore_signature", "source_key,signature,hits,created_at", "?,?,?,?"),
}

private fun formatEntry(row: List<String?>, id: String, count: Int, deletedAt: Long? = null): MemoryPanelEntry {
    val spec = row[2]?.let { runCatching { Json.parseToJsonElement(it).jsonObject }.getOrNull() }
    val alias = (spec?.get("alias") as? JsonPrimitive)?.contentOrNull?.trim(':')?.uppercase(Locale.ROOT)
    val currency = (spec?.get("currency") as? JsonPrimitive)?.contentOrNull
    val detail = if (!alias.isNullOrEmpty() && !currency.isNullOrEmpty() && alias != currency) "$alias → $currency" else null
    return MemoryPanelEntry(
        id, MemoryPanelEntry.Kind.FORMATS, source = row[0].orEmpty(), state = row[3].orEmpty(), confirmations = count,
        corrections = row[5]?.toIntOrNull() ?: 0, at = (row[6] ?: row[7])?.toLongOrNull() ?: 0,
        deletedAt = deletedAt, detail = detail,
    )
}

private fun ignoreEntry(row: List<String?>, id: String, deletedAt: Long? = null): MemoryPanelEntry =
    MemoryPanelEntry(
        id, MemoryPanelEntry.Kind.IGNORED, source = row[0].orEmpty(),
        label = row[1]?.split('|', limit = 3)?.getOrNull(1)?.take(42)?.takeIf(String::isNotBlank),
        confirmations = row[2]?.toIntOrNull() ?: 0, at = row[3]?.toLongOrNull() ?: 0,
        deletedAt = deletedAt,
    )

/** Presentation queries and undo for the settings panel. The learning paths keep their existing graph operations. */
internal class MemoryPanel(private val sql: MemorySql, private val graph: MemoryGraph) {
    fun entries(): List<MemoryPanelEntry> {
        val edges = sql.rows(
            """
            SELECT e.id,e.rel,a.scope,a.key,b.key,b.label,e.state,e.confirmations,e.corrections,e.last_at,
                   e.payload,(SELECT CASE WHEN ev.event_id GLOB 'memory-panel:*' THEN ev.at END
                       FROM evidence ev WHERE ev.edge_id=e.id AND ev.void=0 AND ev.kind='revoke'
                       ORDER BY ev.at DESC,ev.id DESC LIMIT 1),
                   (SELECT MIN(ev.at) FROM evidence ev WHERE ev.edge_id=e.id AND ev.void=0 AND ev.kind='correct')
            FROM edge e JOIN node a ON a.id=e.from_id JOIN node b ON b.id=e.to_id
            WHERE e.state != 'void' AND e.rel IN ('uses_account','titled','categorized','transfer_pair','alias_of_person','self')
              AND (e.rel != 'uses_account' OR a.kind='identifier')
            ORDER BY e.last_at DESC,e.id;
            """.trimIndent(),
        ).mapNotNull { row ->
            val kind = when (row[1]) {
                "uses_account" -> MemoryPanelEntry.Kind.ACCOUNTS
                "titled", "categorized" -> MemoryPanelEntry.Kind.NAMES
                "transfer_pair" -> MemoryPanelEntry.Kind.TRANSFERS
                "alias_of_person", "self" -> MemoryPanelEntry.Kind.PEOPLE
                else -> return@mapNotNull null
            }
            val state = row[6].orEmpty()
            val deletedAt = row[11]?.toLongOrNull()
            if (state == "revoked" && deletedAt == null) return@mapNotNull null
            val payload = row[10]?.let { runCatching { Json.parseToJsonElement(it).jsonObject }.getOrNull() }
            val enabled = payload?.get("enabled")?.toString() != "false"
            MemoryPanelEntry(
                "edge:${row[0]}", kind, row[1].orEmpty(), row[2].orEmpty(), row[3].orEmpty(), row[4].orEmpty(),
                row[5], if (state != "revoked" && !enabled) "suspended" else state,
                row[7]?.toIntOrNull() ?: 0, row[8]?.toIntOrNull() ?: 0,
                (row[12] ?: row[9])?.toLongOrNull() ?: 0, deletedAt.takeIf { state == "revoked" },
            )
        }
        val formats = rows(PanelTable.FORMAT, "ORDER BY state='consolidated' DESC, confirmations DESC")
            .groupBy { it[0].orEmpty() }.toSortedMap().map { (source, group) ->
                formatEntry(group.first(), "format:$source", group.size)
            }
        val ignored = rows(PanelTable.IGNORE, "ORDER BY created_at DESC").map {
            ignoreEntry(it, "ignore:${it[0]}:${it[1]}")
        }
        val deleted = sql.rows("SELECT value FROM meta WHERE key GLOB 'memory-panel-deleted:*';").mapNotNull {
            it[0]?.let(::decode)?.entry()
        }
        return edges + formats + ignored + deleted
    }

    fun delete(entry: MemoryPanelEntry): Boolean = inSavepoint("memory_panel_delete") {
        val now = System.currentTimeMillis() / 1000
        val eventId = panelEventPrefix + UUID.randomUUID()
        if (entry.id.startsWith("edge:")) {
            val edge = graph.edges(edgeId = entry.id.removePrefix("edge:")).singleOrNull() ?: return@inSavepoint false
            if (edge.state in setOf("void", "revoked") || edge.link.from.key != entry.from ||
                edge.link.to.key != entry.target || edge.link.relation != entry.relation
            ) return@inSavepoint false
            graph.record(edge.link, MemoryEvent(eventId, now, EvidenceKind.REVOKE))
            return@inSavepoint true
        }

        val table = when (entry.kind) {
            MemoryPanelEntry.Kind.FORMATS -> PanelTable.FORMAT
            MemoryPanelEntry.Kind.IGNORED -> PanelTable.IGNORE
            else -> return@inSavepoint false
        }
        val signature = entry.id.removePrefix("ignore:${entry.source}:")
        val archived = when (table) {
            PanelTable.FORMAT -> rows(table, "WHERE source_key=?", entry.source)
            PanelTable.IGNORE -> rows(table, "WHERE source_key=? AND signature=?", entry.source, signature)
        }
        if (archived.isEmpty()) return@inSavepoint false
        graph.putMeta(archivePrefix + eventId, PanelRemoval(eventId, table, now, archived).toJson())
        when (table) {
            PanelTable.FORMAT -> sql.execute("DELETE FROM format_template WHERE source_key=?", entry.source)
            PanelTable.IGNORE -> graph.removeIgnoreSignature(entry.source, signature)
        }
        if (sql.long("SELECT changes()") == 0L) throw IOException("Memory panel delete affected no rows")
        sql.execute(
            """DELETE FROM meta WHERE key IN (SELECT key FROM meta WHERE key GLOB 'memory-panel-deleted:*'
               ORDER BY rowid DESC LIMIT -1 OFFSET 20)""",
        )
        true
    }

    fun restore(entry: MemoryPanelEntry): Boolean = inSavepoint("memory_panel_restore") {
        if (entry.id.startsWith("edge:")) {
            val eventId = sql.rows(
                """SELECT ev.event_id FROM evidence ev JOIN edge e ON e.id=ev.edge_id
                   WHERE ev.edge_id=? AND ev.kind='revoke' AND ev.void=0 AND e.state='revoked'
                   ORDER BY ev.at DESC,ev.id DESC LIMIT 1;""",
                entry.id.removePrefix("edge:"),
            ).firstOrNull()?.firstOrNull() ?: return@inSavepoint false
            if (!eventId.startsWith(panelEventPrefix)) return@inSavepoint false
            graph.undo(eventId)
            return@inSavepoint true
        }

        val key = archivePrefix + entry.id
        val removal = graph.meta(key)?.let(::decode) ?: return@inSavepoint false
        val table = removal.table
        removal.rows.forEach {
            sql.execute("INSERT OR IGNORE INTO ${table.table}(${table.columns}) VALUES (${table.placeholders});", *it.toTypedArray())
        }
        sql.execute("DELETE FROM meta WHERE key=?", key)
        if (sql.long("SELECT changes()") == 0L) throw IOException("Memory panel restore affected no rows")
        true
    }

    private inline fun <T> inSavepoint(name: String, block: () -> T): T {
        sql.execute("SAVEPOINT $name")
        return try {
            block().also { sql.execute("RELEASE SAVEPOINT $name") }
        } catch (error: Throwable) {
            runCatching {
                sql.execute("ROLLBACK TO SAVEPOINT $name")
                sql.execute("RELEASE SAVEPOINT $name")
            }
            throw error
        }
    }

    private fun rows(table: PanelTable, clause: String, vararg args: String) =
        sql.rows("SELECT ${table.columns} FROM ${table.table} $clause;", *args)

    private fun decode(value: String) = runCatching { PanelRemoval.fromJson(value) }.getOrNull()
}
