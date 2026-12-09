package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.BankIgnoreHit
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankSourceUsageEdge
import com.bucktrail.android.banknotif.engine.TextNormalizer
import com.bucktrail.android.banknotif.engine.BankFormatCandidate
import com.bucktrail.android.banknotif.engine.BankFormatFeedback
import com.bucktrail.android.banknotif.engine.BankLearnedFormat
import java.io.IOException
import java.util.Locale
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put

internal data class MemoryIdentity(val userId: String?, val demo: Boolean = false) {
    // Id in minuscolo come su iOS: stesso utente, stesso scope su entrambe le piattaforme (§29.9).
    val scope: String? get() = if (demo) null else memoryScope(userId?.lowercase(Locale.ROOT))
}

/** The foreground serializes mutations. A background reader only gets a read-only graph. */
internal class MemoryService(private val database: MemoryDatabase) {
    fun <T> read(identity: MemoryIdentity, onCorruption: () -> Unit = {}, action: (MemoryGraph) -> T): T? {
        val scope = identity.scope ?: return null
        return try {
            database.read(scope) { action(MemoryGraph(it)) }
        } catch (_: CorruptMemoryFile) {
            onCorruption()
            null
        } catch (_: IOException) {
            null
        }
    }

    @Synchronized
    fun <T> write(identity: MemoryIdentity, action: (MemoryGraph) -> T): T? {
        val scope = identity.scope ?: return null
        return try {
            val apply: (MemorySql) -> T = {
                val graph = MemoryGraph(it)
                graph.initialize(scope)
                action(graph)
            }
            try {
                database.write(scope, apply)
            } catch (_: CorruptMemoryFile) {
                database.quarantine(scope)
                database.write(scope) {
                    it.execute("INSERT INTO meta(key,value) VALUES ('recovered','1')")
                    apply(it)
                }
            }
        } catch (_: IOException) {
            null
        }
    }

    fun panelSnapshot(identity: MemoryIdentity): MemoryPanelSnapshot? {
        val scope = identity.scope ?: return null
        val entries = read(identity) { it.panel().entries() } ?: return null
        val bytes = (database as? MemoryStore)?.panelBytes(scope) ?: 0
        return MemoryPanelSnapshot(bytes, entries)
    }

    /**
     * «Dimentica tutto»: cancella davvero il file dell'account (pagine libere, WAL e copie `.corrupt` comprese),
     * poi lo ricrea con il marcatore di importazione. Prima verifica la versione senza distruggere niente.
     */
    @Synchronized
    fun forgetAll(identity: MemoryIdentity): Boolean {
        val scope = identity.scope ?: return false
        // Opening first checks user_version before any destructive operation.
        if (write(identity) { true } != true) return false
        return try {
            database.delete(scope)
            write(identity) { it.putMeta("legacy_import_v1", "1") } != null
        } catch (_: IOException) {
            false
        }
    }

    @Synchronized
    fun deleteAccount(identity: MemoryIdentity) {
        identity.scope?.let(database::delete)
    }
}

internal data class MemoryNode(val kind: String, val key: String, val scope: String = "", val label: String? = null) {
    companion object {
        fun party(key: String) = MemoryNode("counterparty", normalizedKey(key))
        fun source(source: String) = MemoryNode("source", normalizedKey(source))
        fun account(id: String) = MemoryNode("ledger_account", id)
        fun category(id: String) = MemoryNode("category", id)
        fun title(value: String) = MemoryNode("phrase", normalizedKey(value), "title", value.trim())
        fun normalizedKey(key: String): String = TextNormalizer.foldForMatch(key)
            .replace(Regex(" +"), " ").trim()

        fun identifier(source: String, kind: String, suffix: String): MemoryNode {
            val tail = suffix.trim()
            val safe = when (kind) {
                "card", "walletCard" -> tail.matches(Regex("[0-9]{4}"))
                "account" -> tail.matches(Regex("[A-Za-z0-9]{4}"))
                "alias" -> tail.isNotEmpty() && tail.length <= 40 && !BankAccountIdentity.containsSensitiveIdentifier(tail)
                "sourceOnly" -> tail.isEmpty()
                else -> false
            }
            require(safe)
            return MemoryNode("identifier", "$kind:${tail.uppercase(Locale.ROOT)}", normalizedKey(source))
        }
    }
}

internal enum class EvidenceKind(val wire: String) {
    CONFIRM("confirm"), CORRECT("correct"), CONTRADICT("contradict"), REVOKE("revoke"),
    ASSUME("assume"), LEGACY("legacy"), LEGACY_VERIFIED("legacy_verified"),
    LEGACY_SUSPENDED("legacy_suspended"),
}

internal data class MemoryLink(
    val from: MemoryNode,
    val to: MemoryNode,
    val relation: String,
    val context: String = "",
)

internal data class MemoryEvent(val id: String, val at: Long, val kind: EvidenceKind)

data class MemoryTransferPairRecord(
    val debitAccountId: String,
    val creditAccountId: String,
    val counterpartyKey: String,
    val state: String,
    val confirmations: Int,
    val lastAtEpochSeconds: Long,
)

internal data class MemoryCandidate(
    val key: String,
    val state: String,
    val lastAt: Long,
    val confirmations: Int = 0,
)

internal data class MemoryAccountSuggestion(
    val candidates: List<MemoryCandidate>,
    val conflict: Boolean,
)

internal data class MemoryEdge(
    val id: String,
    val link: MemoryLink,
    val state: String,
    val lastAt: Long,
    val confirmations: Int,
    val contradictions: Int,
    val payload: String?,
)

internal data class MemoryHistoryEntry(
    val counterparty: String,
    val direction: String,
    val categoryId: String?,
    val accountId: String?,
    val amountCents: Long,
    val at: Long,
)

internal class MemoryGraph(private val sql: MemorySql) {
    companion object {
        const val MAX_NODES = 20_000
        const val MAX_EDGES = 50_000
        const val MAX_EVIDENCES = 20
        // Ultimi ID di evento compattati ricordati per arco (idempotenza), oltre cadono i più vecchi (S-83n5).
        const val MAX_COMPACTED_EVENTS = 200
        private const val CONSOLIDATED_SECONDS = 180L * 86_400L
        private val VISIBLE = setOf("verified", "observed", "assumed")
        private val EXCLUSIVE = setOf("categorized", "titled")
    }

    fun panel() = MemoryPanel(sql, this)

    fun initialize(scope: String) {
        sql.execute("INSERT OR IGNORE INTO meta(key,value) VALUES ('scope',?), ('created_at',?)",
            scope, (System.currentTimeMillis() / 1000).toString())
        migrateEvidencePayloads()
        if (meta("dirty") == "1") {
            val all = edges()
            all.forEach { recalculate(it.id) }
            all.map { it.link }.distinctBy { Triple(it.from, it.relation, it.context) }.forEach(::settleExclusive)
            putMeta("dirty", "0")
        }
    }

    fun meta(key: String): String? =
        sql.rows("SELECT value FROM meta WHERE key=?", key).firstOrNull()?.first()

    fun putMeta(key: String, value: String) {
        sql.execute("INSERT OR REPLACE INTO meta(key,value) VALUES (?,?)", key, value)
    }

    fun loadBankFormats(sourceKey: String): List<BankFormatCandidate> =
        sql.rows(
            """SELECT id, title_key, spec, state, corrections FROM format_template
               WHERE source_key = ? ORDER BY confirmations DESC, COALESCE(last_applied_at, created_at) DESC, id ASC""",
            MemoryNode.normalizedKey(sourceKey),
        ).mapNotNull { row ->
            val spec = row[2]?.let { raw ->
                (runCatching { Json.parseToJsonElement(raw) }.getOrNull() as? JsonObject)?.let(BankLearnedFormat::fromJson)
            } ?: return@mapNotNull null
            BankFormatCandidate(requireNotNull(row[0]).toLong(), row[1].orEmpty(), spec,
                row[3] == "consolidated", (row[4]?.toIntOrNull() ?: 0) >= 2)
        }

    fun learnBankFormat(sourceKey: String, feedback: BankFormatFeedback, eventId: String, at: Long) {
        val source = MemoryNode.normalizedKey(sourceKey)
        val title = MemoryNode.normalizedKey(feedback.titleKey)
        if (source.isEmpty() || BankAccountIdentity.containsSensitiveIdentifier(source) ||
            BankAccountIdentity.containsSensitiveIdentifier(title)) return
        val eventKey = "bankFormatEvent:$eventId"
        if (meta(eventKey) != null) return
        val templateId = feedback.templateId
        if (templateId != null && feedback.amountApplied) {
            if (feedback.correctedAmount) {
                sql.execute(
                    """UPDATE format_template SET corrections = MIN(2, corrections + 1), confirmations = 0,
                       state = 'provisional', last_applied_at = ? WHERE id = ? AND source_key = ?""",
                    at.toString(), templateId.toString(), source,
                )
            } else {
                sql.execute(
                    """UPDATE format_template SET confirmations = confirmations + 1, corrections = 0,
                       state = CASE WHEN confirmations >= 1 THEN 'consolidated' ELSE 'provisional' END,
                       last_applied_at = ? WHERE id = ? AND source_key = ? AND corrections < 2""",
                    at.toString(), templateId.toString(), source,
                )
            }
        } else {
            val spec = feedback.spec?.toJson()?.toString()
            if (spec != null && !BankAccountIdentity.containsSensitiveIdentifier(spec)) {
                sql.execute(
                    """INSERT OR IGNORE INTO format_template(source_key, title_key, spec, state, confirmations, created_at)
                       VALUES(?, ?, ?, 'provisional', 1, ?)""",
                    source, title, spec, at.toString(),
                )
                sql.execute(
                    """DELETE FROM format_template WHERE id IN (SELECT id FROM format_template WHERE source_key = ?
                       ORDER BY state = 'consolidated' DESC, COALESCE(last_applied_at, created_at) DESC, id DESC
                       LIMIT -1 OFFSET 20)""", source,
                )
                sql.execute(
                    """DELETE FROM format_template WHERE id IN (SELECT id FROM format_template
                       ORDER BY state = 'consolidated' DESC, COALESCE(last_applied_at, created_at) DESC, id DESC
                       LIMIT -1 OFFSET 300)""",
                )
            }
        }
        putMeta(eventKey, at.toString())
        sql.execute("DELETE FROM meta WHERE key GLOB 'bankFormatEvent:*' AND CAST(value AS INTEGER) < ?",
            (at - 90 * 86_400L).toString())
    }

    fun touchBankFormat(sourceKey: String, id: Long, at: Long) {
        sql.execute(
            "UPDATE format_template SET last_applied_at = MAX(COALESCE(last_applied_at, 0), ?) WHERE id = ? AND source_key = ?",
            at.toString(), id.toString(), MemoryNode.normalizedKey(sourceKey),
        )
    }

    fun recordIgnoreSignature(sourceKey: String, signature: String, at: Long): Boolean {
        val source = MemoryNode.normalizedKey(sourceKey)
        if (source.isEmpty() || signature.isBlank() || BankAccountIdentity.containsSensitiveIdentifier(source) ||
            BankAccountIdentity.containsSensitiveIdentifier(signature)) return false
        sql.execute("INSERT OR IGNORE INTO ignore_signature(source_key, signature, hits, created_at) VALUES (?, ?, 0, ?)",
            source, signature, at.toString())
        sql.execute(
            """DELETE FROM ignore_signature WHERE rowid IN (SELECT rowid FROM ignore_signature
               ORDER BY created_at DESC, hits DESC, rowid DESC LIMIT -1 OFFSET 500)""",
        )
        return true
    }

    fun ignoreHits(sourceKey: String, signature: String): Long? =
        sql.rows("SELECT hits FROM ignore_signature WHERE source_key = ? AND signature = ?",
            MemoryNode.normalizedKey(sourceKey), signature).firstOrNull()?.first()?.toLongOrNull()

    /** Gli ascoltatori lasciano gli scarti nel journal e il servizio li applica una volta sola. */
    fun recordBankIgnoreHits(hits: List<BankIgnoreHit>) {
        for (hit in hits) {
            val event = "bankIgnoreEvent:${hit.id}"
            if (meta(event) != null) continue
            sql.execute("UPDATE ignore_signature SET hits = hits + 1 WHERE source_key = ? AND signature = ?",
                MemoryNode.normalizedKey(hit.source), hit.signature)
            putMeta(event, hit.at.toString())
        }
        val latest = hits.maxOfOrNull { it.at } ?: return
        sql.execute("DELETE FROM meta WHERE key GLOB 'bankIgnoreEvent:*' AND CAST(value AS INTEGER) < ?",
            (latest - 90 * 86_400L).toString())
    }

    fun removeIgnoreSignature(sourceKey: String, signature: String) {
        sql.execute("DELETE FROM ignore_signature WHERE source_key = ? AND signature = ?",
            MemoryNode.normalizedKey(sourceKey), signature)
    }

    private fun node(node: MemoryNode, at: Long): String {
        sql.execute(
            "INSERT OR IGNORE INTO node(kind,key,scope,created_at,label) VALUES (?,?,?,?,?)",
            node.kind, node.key, node.scope, at.toString(), node.label,
        )
        return sql.long("SELECT id FROM node WHERE kind=? AND key=? AND scope=?",
            node.kind, node.key, node.scope).toString()
    }

    fun record(link: MemoryLink, event: MemoryEvent, payload: String? = null) {
        if (link.from.key.isBlank() || link.to.key.isBlank()) return
        val from = node(link.from, event.at)
        val to = node(link.to, event.at)
        val at = event.at.toString()
        sql.execute(
            """INSERT OR IGNORE INTO edge(from_id,to_id,rel,context,state,first_at,last_at,origin,payload)
               VALUES (?,?,?,?,'observed',?,?,?,?)""",
            from, to, link.relation, link.context, at, at, event.kind.wire, payload,
        )
        val id = sql.long("SELECT id FROM edge WHERE from_id=? AND to_id=? AND rel=? AND context=?",
            from, to, link.relation, link.context).toString()
        val existingPayload = edgePayload(id)
        if (event.id in compactedEvents(existingPayload)) return
        val tombstone = totals(id, existingPayload)[EvidenceKind.REVOKE.wire]?.position?.at
        if (tombstone != null && event.kind != EvidenceKind.REVOKE) {
            if (event.at < tombstone) return
            val state = sql.rows("SELECT state FROM edge WHERE id=?", id).single().single()
            if (state == "revoked" && event.kind != EvidenceKind.CORRECT && event.kind != EvidenceKind.ASSUME) return
        }
        sql.execute("INSERT OR IGNORE INTO evidence(edge_id,event_id,kind,at) VALUES (?,?,?,?)",
            id, event.id, event.kind.wire, at)
        if (sql.long("SELECT changes()") == 0L) return
        val mergedPayload = if (payload == null) existingPayload else existingPayload + parsePayload(payload)
        val compactedPayload = compact(id, mergedPayload)
        if (compactedPayload != existingPayload) savePayload(id, compactedPayload)
        recalculate(id, compactedPayload)
        settleExclusive(link)
    }

    fun undo(eventId: String) {
        val affected = sql.rows("SELECT edge_id FROM evidence WHERE event_id=? AND void=0", eventId)
            .map { it[0]!! }.toSet()
        if (affected.isEmpty()) return
        sql.execute("UPDATE evidence SET void=1 WHERE event_id=?", eventId)
        val links = affected.flatMap { edges(edgeId = it) }.map { it.link }
        affected.forEach { recalculate(it) }
        links.forEach(::settleExclusive)
    }

    // Un payload illeggibile vale come vuoto (come `MemoryEdgePayload.decode` su iOS): mai un'eccezione fuori dal grafo.
    private fun parsePayload(value: String?): Map<String, JsonElement> =
        value?.let { runCatching { Json.parseToJsonElement(it) as? JsonObject }.getOrNull() }.orEmpty()

    private fun edgePayload(id: String) =
        parsePayload(sql.rows("SELECT payload FROM edge WHERE id=?", id).single().single())

    private fun savePayload(id: String, payload: Map<String, JsonElement>) {
        sql.execute("UPDATE edge SET payload=? WHERE id=?", JsonObject(payload).toString(), id)
    }

    private fun compactedEvents(payload: Map<String, JsonElement>): List<String> =
        (payload["compactedEvents"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }

    private fun baseline(payload: Map<String, JsonElement>): Map<String, EvidenceTotal> =
        (payload["evidenceBaseline"] as? JsonObject).orEmpty().mapNotNull { (kind, value) ->
            val total = value as? JsonObject ?: return@mapNotNull null
            fun field(name: String) = (total[name] as? JsonPrimitive)?.longOrNull
            val count = field("count") ?: return@mapNotNull null
            kind to EvidenceTotal(count, field("at") ?: 0L, field("id") ?: 0L)
        }.toMap()

    private fun compact(id: String, payload: Map<String, JsonElement>):
        Map<String, JsonElement> {
        val excess = sql.long("SELECT COUNT(*) FROM evidence WHERE edge_id=?", id) - MAX_EVIDENCES
        if (excess <= 0) return payload
        val rows = sql.rows(
            """SELECT id,event_id,kind,at,void FROM evidence WHERE edge_id=?
               ORDER BY at,id LIMIT ?""", id, excess.toString(),
        )
        val totals = baseline(payload).toMutableMap()
        for ((evidenceId, _, kind, at, void) in rows) {
            if (void == "0") totals.add(kind!!, EvidenceTotal(1, at!!.toLong(), evidenceId!!.toLong()))
            sql.execute("DELETE FROM evidence WHERE id=?", evidenceId)
        }
        val events = (compactedEvents(payload) + rows.map { it[1]!! }).takeLast(MAX_COMPACTED_EVENTS)
        return payload + summary(events, totals)
    }

    private fun summary(events: List<String>, totals: Map<String, EvidenceTotal>) = mapOf(
        "compactedEvents" to JsonArray(events.map(::JsonPrimitive)),
        "evidenceBaseline" to JsonObject(totals.mapValues { (_, total) ->
            buildJsonObject {
                put("count", total.count)
                put("at", total.at)
                put("id", total.id)
            }
        }),
    )

    /** Lift the old v1 metadata into each surviving edge in the first writer transaction. */
    private fun migrateEvidencePayloads() {
        if (meta("evidence_payload_v1") != null) return
        // Righe malformate si scartano: la migrazione non deve mai bloccare l'apertura della memoria.
        val eventsByEdge = sql.rows("SELECT key FROM meta WHERE key GLOB 'compacted:*'")
            .mapNotNull { it.single()?.split(':', limit = 3)?.takeIf { parts -> parts.size == 3 } }
            .groupBy({ it[1] }, { it[2] })
        val totalsByEdge = sql.rows("SELECT key,value FROM meta WHERE key GLOB 'baseline:*'")
            .mapNotNull { (key, value) ->
                val keyParts = key?.split(':', limit = 3)?.takeIf { it.size == 3 } ?: return@mapNotNull null
                val numbers = value?.split(':')?.mapNotNull(String::toLongOrNull)?.takeIf { it.size == 3 }
                    ?: return@mapNotNull null
                Triple(keyParts[1], keyParts[2], EvidenceTotal(numbers[0], numbers[1], numbers[2]))
            }
            .groupBy({ it.first }, { it.second to it.third })
        for (id in eventsByEdge.keys + totalsByEdge.keys) {
            val row = sql.rows("SELECT payload FROM edge WHERE id=?", id).firstOrNull() ?: continue
            val totals = totalsByEdge[id].orEmpty().toMap()
            savePayload(id, parsePayload(row.single()) + summary(eventsByEdge[id].orEmpty().takeLast(MAX_COMPACTED_EVENTS), totals))
        }
        sql.execute("DELETE FROM meta WHERE key GLOB 'compacted:*' OR key GLOB 'baseline:*'")
        putMeta("evidence_payload_v1", "1")
    }

    private data class EvidencePosition(val at: Long, val id: Long) : Comparable<EvidencePosition> {
        override fun compareTo(other: EvidencePosition): Int =
            compareValuesBy(this, other, EvidencePosition::at, EvidencePosition::id)

        companion object { val OLDEST = EvidencePosition(Long.MIN_VALUE, Long.MIN_VALUE) }
    }

    private data class EvidenceTotal(val count: Long, val at: Long, val id: Long) {
        val position: EvidencePosition get() = EvidencePosition(at, id)
    }

    private fun MutableMap<String, EvidenceTotal>.add(kind: String, total: EvidenceTotal) {
        val previous = get(kind)
        val latest = maxOf(previous?.position ?: EvidencePosition.OLDEST, total.position)
        this[kind] = EvidenceTotal((previous?.count ?: 0) + total.count, latest.at, latest.id)
    }

    private fun totals(id: String, payload: Map<String, JsonElement> = edgePayload(id)):
        Map<String, EvidenceTotal> {
        val totals = baseline(payload).toMutableMap()
        for ((kind, at, evidenceId) in sql.rows("SELECT kind,at,id FROM evidence WHERE edge_id=? AND void=0", id)) {
            totals.add(kind!!, EvidenceTotal(1, at!!.toLong(), evidenceId!!.toLong()))
        }
        return totals
    }

    private fun latestCorrection(totals: Map<String, EvidenceTotal>): EvidencePosition =
        listOfNotNull(totals["correct"]?.position, totals["legacy_verified"]?.position).maxOrNull() ?: EvidencePosition.OLDEST

    private fun recalculate(id: String, payload: Map<String, JsonElement> = edgePayload(id)) {
        val totals = totals(id, payload)
        val correction = latestCorrection(totals)
        val contradiction = listOfNotNull(totals["contradict"]?.position, totals["legacy_suspended"]?.position).maxOrNull()
        val revoke = totals["revoke"]?.position
        val assume = totals["assume"]?.position
        val state = when {
            totals.isEmpty() -> "void"
            revoke != null && revoke >= correction && (assume == null || revoke >= assume) -> "revoked"
            contradiction != null && contradiction >= correction -> "suspended"
            correction != EvidencePosition.OLDEST -> "verified"
            assume != null -> "assumed"
            else -> "observed"
        }
        val lastAt = totals.values.maxOfOrNull { it.position.at } ?: 0
        fun count(kind: String) = (totals[kind]?.count ?: 0).toString()
        sql.execute("UPDATE edge SET state=?,confirmations=?,corrections=?,contradictions=?,last_at=?,revision=revision+1 WHERE id=?",
            state, count("confirm"), count("correct"), count("contradict"), lastAt.toString(), id)
    }

    private fun settleExclusive(link: MemoryLink) {
        if (link.relation !in EXCLUSIVE) return
        val choices = edges(link.from, link.relation, link.context)
            .filter { it.state in VISIBLE }
            .mapNotNull { edge ->
                latestCorrection(totals(edge.id)).takeUnless { it == EvidencePosition.OLDEST }?.let { edge.id to it }
            }
        val winner = choices.maxByOrNull { it.second }?.first
        choices.forEach { (id, _) -> sql.execute("UPDATE edge SET state=? WHERE id=?", if (id == winner) "verified" else "observed", id) }
    }

    fun edges(
        from: MemoryNode? = null,
        relation: String? = null,
        context: String? = null,
        edgeId: String? = null,
    ): List<MemoryEdge> {
        val filters = mutableListOf<String>()
        val parameters = mutableListOf<String>()
        if (edgeId != null) {
            filters += "e.id=?"
            parameters += edgeId
        }
        if (from != null) {
            filters += "a.kind=? AND a.key=? AND a.scope=?"
            parameters += listOf(from.kind, from.key, from.scope)
        }
        if (relation != null) {
            filters += "e.rel=?"
            parameters += relation
        }
        if (context != null) {
            filters += "e.context=?"
            parameters += context
        }
        val where = if (filters.isEmpty()) "" else filters.joinToString(" AND ", "WHERE ")
        return sql.rows(
            """SELECT e.id,a.kind,a.key,a.scope,b.kind,b.key,b.scope,e.rel,e.context,e.state,e.last_at,
               e.confirmations,e.contradictions,e.payload,b.label FROM edge e
               JOIN node a ON a.id=e.from_id JOIN node b ON b.id=e.to_id $where""",
            *parameters.toTypedArray(),
        ).map {
            MemoryEdge(it[0]!!, MemoryLink(MemoryNode(it[1]!!, it[2]!!, it[3]!!),
                MemoryNode(it[4]!!, it[5]!!, it[6]!!, it[14]), it[7]!!, it[8]!!),
                it[9]!!, it[10]!!.toLong(), it[11]!!.toInt(), it[12]!!.toInt(), it[13])
        }
    }

    fun suggest(from: MemoryNode, relation: String, context: String, validIds: Set<String>?, now: Long): List<MemoryCandidate> =
        edges(from, relation, context).asSequence()
            .filter { it.state in VISIBLE && (validIds == null || it.link.to.key in validIds) }
            .map { edge ->
                val state = if (edge.state == "observed" && edge.confirmations >= 3 && edge.contradictions == 0 &&
                    now - edge.lastAt <= CONSOLIDATED_SECONDS) "consolidated" else edge.state
                MemoryCandidate(edge.link.to.label ?: edge.link.to.key, state, edge.lastAt, edge.confirmations)
            }.sortedWith(compareBy<MemoryCandidate> { listOf("verified", "consolidated", "assumed", "observed").indexOf(it.state) }
                .thenByDescending { it.lastAt }.thenByDescending { it.confirmations }.thenBy { it.key })
            .toList()

    fun suggestAccount(identifier: MemoryNode, active: Set<String>, now: Long): MemoryAccountSuggestion {
        val candidates = suggest(identifier, "uses_account", "source=${identifier.scope}", active, now)
        val conflict = candidates.count { it.state == "verified" } > 1
        return MemoryAccountSuggestion(if (conflict) emptyList() else candidates, conflict)
    }

    fun contradictAccount(identifier: MemoryNode, chosenId: String, event: MemoryEvent) {
        edges(identifier, "uses_account", "source=${identifier.scope}")
            .filter { it.state == "verified" && !it.link.to.key.equals(chosenId, ignoreCase = true) }
            .forEach { record(it.link, event.copy(kind = EvidenceKind.CONTRADICT)) }
    }

    fun accountLinkState(sourceKey: String, kind: String, suffix: String, accountId: String): String? {
        val node = runCatching { MemoryNode.identifier(sourceKey, kind, suffix) }.getOrNull() ?: return null
        val match = edges(node, "uses_account", "source=${node.scope}")
            .firstOrNull { it.link.to.key.equals(accountId, ignoreCase = true) } ?: return null
        return match.state.takeUnless { it == "void" }
    }

    fun verifyAccountAndRevokeSuspended(
        identifier: MemoryNode,
        accountId: String,
        event: MemoryEvent,
        payload: String? = null,
    ) {
        val target = MemoryLink(identifier, MemoryNode.account(accountId), "uses_account", "source=${identifier.scope}")
        record(target, event.copy(kind = EvidenceKind.CORRECT), payload)
        edges(identifier, "uses_account", "source=${identifier.scope}")
            .filter { it.state == "suspended" && !it.link.to.key.equals(accountId, ignoreCase = true) }
            .forEach { edge ->
                record(edge.link, MemoryEvent("${event.id}|revoke|${edge.link.to.key}", event.at, EvidenceKind.REVOKE))
            }
    }

    fun recordSourceScope(sourceKey: String, accountId: String, event: MemoryEvent) {
        val src = MemoryNode.normalizedKey(sourceKey)
        if (src.isEmpty() || accountId.isBlank() || BankAccountIdentity.containsSensitiveIdentifier(src)) return
        val link = MemoryLink(MemoryNode.source(src), MemoryNode.account(accountId), "uses_account", "scope")
        record(link, event.copy(kind = EvidenceKind.CORRECT))
    }

    fun loadAllSourceScopes(): Map<String, Set<String>> =
        edges(relation = "uses_account", context = "scope")
            .filter { it.link.from.kind == "source" && it.link.to.kind == "ledger_account" && it.state == "verified" }
            .groupBy({ it.link.from.key }, { it.link.to.key })
            .mapValues { (_, ids) -> ids.toSet() }

    fun confirmSourceUsage(sourceKey: String, accountId: String, event: MemoryEvent) {
        val src = MemoryNode.normalizedKey(sourceKey)
        if (src.isEmpty() || accountId.isBlank() || BankAccountIdentity.containsSensitiveIdentifier(src)) return
        val link = MemoryLink(MemoryNode.source(src), MemoryNode.account(accountId), "uses_account", "usage")
        record(link, event.copy(kind = EvidenceKind.CONFIRM))
    }

    fun contradictSourceUsage(sourceKey: String, expectedAccountId: String, event: MemoryEvent) {
        val src = MemoryNode.normalizedKey(sourceKey)
        if (src.isEmpty() || expectedAccountId.isBlank() || BankAccountIdentity.containsSensitiveIdentifier(src)) return
        val link = MemoryLink(MemoryNode.source(src), MemoryNode.account(expectedAccountId), "uses_account", "usage")
        record(link, event.copy(kind = EvidenceKind.CONTRADICT))
    }

    fun loadAllSourceUsage(): Map<String, List<BankSourceUsageEdge>> =
        edges(relation = "uses_account", context = "usage")
            .filter { it.link.from.kind == "source" && it.link.to.kind == "ledger_account" && it.state !in setOf("revoked", "void") }
            .map { edge ->
                BankSourceUsageEdge(
                    sourceId = edge.link.from.key,
                    accountId = edge.link.to.key,
                    confirmations = edge.confirmations,
                    contradictions = edge.contradictions,
                    lastAtEpochSeconds = edge.lastAt,
                )
            }
            .groupBy { it.sourceId }

    fun setWalletEnabled(
        accountId: String,
        enabled: Boolean,
        walletSourceKey: String,
        cardSuffixes: List<String>,
        customLast4: String?,
        eventId: String,
        at: Long,
    ) {
        val src = MemoryNode.normalizedKey(walletSourceKey)
        if (src.isEmpty() || accountId.isBlank()) return
        if (!enabled) {
            edges(relation = "uses_account", context = "source=$src")
                .filter {
                    it.link.from.kind == "identifier" &&
                        it.link.from.key.startsWith("walletCard:") &&
                        it.link.to.key.equals(accountId, ignoreCase = true) &&
                        it.state !in setOf("revoked", "void")
                }
                .forEach { edge ->
                    record(edge.link, MemoryEvent("$eventId|wallet-off|${edge.id}", at, EvidenceKind.REVOKE))
                }
            return
        }
        val payload = buildJsonObject {
            put("enabled", true)
            put("updatedAt", at)
        }.toString()
        for (raw in cardSuffixes) {
            val suffix = com.bucktrail.android.banknotif.BankIdentifierKind.WALLET_CARD.suffix(raw) ?: continue
            val node = MemoryNode.identifier(src, "walletCard", suffix)
            val existing = edges(node, "uses_account", "source=$src")
                .firstOrNull { it.link.to.key.equals(accountId, ignoreCase = true) }
            if (existing?.state == "verified") continue
            record(
                MemoryLink(node, MemoryNode.account(accountId), "uses_account", "source=$src"),
                MemoryEvent("$eventId|assumed|$suffix", at, EvidenceKind.ASSUME),
                payload,
            )
        }
        val customSuffix = customLast4?.let { com.bucktrail.android.banknotif.BankIdentifierKind.WALLET_CARD.suffix(it) }
        if (customSuffix != null) {
            val node = MemoryNode.identifier(src, "walletCard", customSuffix)
            verifyAccountAndRevokeSuspended(
                identifier = node,
                accountId = accountId,
                event = MemoryEvent("$eventId|custom|$customSuffix", at, EvidenceKind.CORRECT),
                payload = payload,
            )
        }
    }

    fun promoteAssumedWalletCard(
        walletSourceKey: String,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Long,
    ): Boolean {
        val src = MemoryNode.normalizedKey(walletSourceKey)
        val clean = com.bucktrail.android.banknotif.BankIdentifierKind.WALLET_CARD.suffix(suffix) ?: return false
        val node = MemoryNode.identifier(src, "walletCard", clean)
        val existing = edges(node, "uses_account", "source=$src")
            .firstOrNull { it.link.to.key.equals(accountId, ignoreCase = true) } ?: return false
        if (existing.state != "assumed") return existing.state == "verified"
        verifyAccountAndRevokeSuspended(
            identifier = node,
            accountId = accountId,
            event = MemoryEvent(eventId, at, EvidenceKind.CORRECT),
        )
        return true
    }

    fun suggestTitle(party: String, now: Long): List<MemoryCandidate> =
        suggest(MemoryNode.party(party), "titled", "", null, now)

    fun pairTransfer(debitId: String, party: String?, active: Set<String>, now: Long): List<MemoryCandidate> {
        val from = MemoryNode.account(debitId)
        val eligible = active - debitId
        val partyKey = party?.let(MemoryNode::normalizedKey).orEmpty()
        if (partyKey.isNotEmpty()) {
            val matches = suggest(from, "transfer_pair", "cp=$partyKey", eligible, now)
            if (matches.isNotEmpty()) return matches
        }
        return suggest(from, "transfer_pair", "", eligible, now)
    }

    // Strato 4 · Transfer Pairing Memory APIs (S8, S9, S10, S12, §28, S-83g2)

    fun recordSelfName(name: String, eventId: String, at: Long, origin: String = "user"): Boolean {
        val key = MemoryNode.normalizedKey(name)
        val trimmed = name.trim()
        if (key.isEmpty() || BankAccountIdentity.containsSensitiveIdentifier(trimmed)) return false
        record(
            MemoryLink(
                from = MemoryNode("self", "owner"),
                to = MemoryNode("self", key, "name", trimmed),
                relation = "self",
                context = "",
            ),
            MemoryEvent(eventId, at, EvidenceKind.CORRECT),
        )
        return true
    }

    fun loadSelfNames(): Set<String> = sql.rows(
        """SELECT tn.key
           FROM edge e
           JOIN node fn ON fn.id=e.from_id
           JOIN node tn ON tn.id=e.to_id
           WHERE fn.kind='self' AND tn.kind='self' AND e.rel='self'
             AND e.state NOT IN ('revoked','suspended','void')""",
    ).mapNotNull { it[0]?.takeIf(String::isNotBlank) }.toSet()

    fun recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String?,
        eventId: String,
        at: Long,
        origin: String = "user",
    ): Boolean {
        val cp = MemoryNode.normalizedKey(counterpartyKey)
        if (cp.isEmpty() || personId.isBlank() ||
            BankAccountIdentity.containsSensitiveIdentifier(cp) ||
            (personLabel != null && BankAccountIdentity.containsSensitiveIdentifier(personLabel))
        ) return false
        record(
            MemoryLink(
                from = MemoryNode.party(cp),
                to = MemoryNode("person", personId, "", personLabel),
                relation = "alias_of_person",
                context = "",
            ),
            MemoryEvent(eventId, at, EvidenceKind.CORRECT),
        )
        return true
    }

    fun personAliasTargets(counterparty: String): Set<String> = sql.rows(
        """SELECT tn.key
           FROM edge e
           JOIN node fn ON fn.id=e.from_id
           JOIN node tn ON tn.id=e.to_id
           WHERE fn.kind='counterparty' AND fn.key=? AND fn.scope=''
             AND tn.kind='person' AND e.rel='alias_of_person' AND e.context=''
             AND e.state NOT IN ('revoked','suspended','void')""",
        MemoryNode.normalizedKey(counterparty),
    ).mapNotNull { it[0]?.takeIf(String::isNotBlank) }.toSet()

    fun loadPersonAliases(): Set<String> = sql.rows(
        """SELECT fn.key
           FROM edge e
           JOIN node fn ON fn.id=e.from_id
           JOIN node tn ON tn.id=e.to_id
           WHERE fn.kind='counterparty' AND tn.kind='person' AND e.rel='alias_of_person'
             AND e.state NOT IN ('revoked','suspended','void')""",
    ).mapNotNull { it[0]?.takeIf(String::isNotBlank) }.toSet()

    fun recordTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String,
        at: Long,
        explicit: Boolean = false,
        origin: String = "transfer",
    ): Boolean {
        if (debitAccountId.isBlank() || creditAccountId.isBlank() || debitAccountId.equals(creditAccountId, ignoreCase = true)) {
            return false
        }
        val cp = counterpartyKey?.let(MemoryNode::normalizedKey).orEmpty()
        if (BankAccountIdentity.containsSensitiveIdentifier(cp)) return false
        val context = if (cp.isEmpty()) "" else "cp=$cp"
        record(
            MemoryLink(
                from = MemoryNode.account(debitAccountId),
                to = MemoryNode.account(creditAccountId),
                relation = "transfer_pair",
                context = context,
            ),
            MemoryEvent(eventId, at, if (explicit) EvidenceKind.CORRECT else EvidenceKind.CONFIRM),
        )
        return true
    }

    fun loadTransferPairs(): List<MemoryTransferPairRecord> = sql.rows(
        """SELECT fn.key, tn.key, e.context, e.state, e.confirmations, e.last_at
           FROM edge e
           JOIN node fn ON fn.id=e.from_id
           JOIN node tn ON tn.id=e.to_id
           WHERE fn.kind='ledger_account' AND tn.kind='ledger_account' AND e.rel='transfer_pair'
             AND e.state NOT IN ('revoked','suspended','void')
           ORDER BY e.last_at DESC, e.confirmations DESC""",
    ).mapNotNull { row ->
        val debit = row[0]?.takeIf(String::isNotBlank) ?: return@mapNotNull null
        val credit = row[1]?.takeIf(String::isNotBlank) ?: return@mapNotNull null
        if (debit.equals(credit, ignoreCase = true)) return@mapNotNull null
        val ctx = row[2].orEmpty()
        val cp = if (ctx.startsWith("cp=")) ctx.removePrefix("cp=") else ""
        MemoryTransferPairRecord(
            debitAccountId = debit,
            creditAccountId = credit,
            counterpartyKey = cp,
            state = row[3] ?: "observed",
            confirmations = row[4]?.toIntOrNull() ?: 0,
            lastAtEpochSeconds = row[5]?.toLongOrNull() ?: 0L,
        )
    }

    fun loadNormalHistoryCounterparties(): Set<String> = sql.rows(
        "SELECT DISTINCT counterparty_key FROM history_index WHERE count > 0",
    ).mapNotNull { it[0]?.takeIf(String::isNotBlank) }.toSet()

    fun suggestCategory(party: String, direction: String, valid: Set<String>, now: Long): List<MemoryCandidate> {
        val explicit = suggest(MemoryNode.party(party), "categorized", "dir=$direction", valid, now)
        if (explicit.isNotEmpty()) return explicit
        return sql.rows(
            """SELECT category_id,MAX(last_at),SUM(count) FROM history_index
               WHERE counterparty_key=? AND direction=? AND category_id<>'' GROUP BY category_id
               ORDER BY SUM(count) DESC,MAX(last_at) DESC,category_id""",
            MemoryNode.party(party).key, direction,
        ).filter { it[0] in valid }.map { MemoryCandidate(it[0]!!, "history", it[1]!!.toLong(), it[2]!!.toInt()) }
    }

    /** S-93a: registra subito un movimento manuale completato in `history_index`. */
    fun recordManualMovement(
        party: String,
        direction: String,
        categoryId: String,
        accountId: String,
        amountCents: Long,
        at: Long,
    ) {
        if (direction !in setOf("in", "out")) return
        val cp = MemoryNode.party(party).key
        if (cp.isBlank() || BankAccountIdentity.containsSensitiveIdentifier(cp)) return
        val cat = categoryId.trim()
        val acc = accountId.trim()
        val existing = sql.rows(
            """SELECT count,last_at,amount_mode_cents FROM history_index
               WHERE counterparty_key=? AND direction=? AND category_id=? AND account_id=? LIMIT 1""",
            cp, direction, cat, acc,
        ).firstOrNull()
        if (existing != null) {
            val nextCount = (existing[0]?.toIntOrNull() ?: 0) + 1
            val nextAt = maxOf(existing[1]?.toLongOrNull() ?: 0L, at)
            val nextMode = if (amountCents > 0L) amountCents else (existing[2]?.toLongOrNull() ?: 0L)
            sql.execute(
                """UPDATE history_index SET count=?,last_at=?,amount_mode_cents=?
                   WHERE counterparty_key=? AND direction=? AND category_id=? AND account_id=?""",
                nextCount.toString(), nextAt.toString(), nextMode.toString(), cp, direction, cat, acc,
            )
        } else {
            sql.execute(
                """INSERT INTO history_index(counterparty_key,direction,category_id,account_id,count,last_at,amount_mode_cents)
                   VALUES (?,?,?,?,?,?,?)""",
                cp, direction, cat, acc, "1", at.toString(), amountCents.coerceAtLeast(0L).toString(),
            )
        }
    }

    /** S-93a: suggerisce il conto più frequente (a parità, più recente) per controparte e direzione. */
    fun suggestAccountFromHistory(party: String, direction: String, activeAccountIds: Set<String>): String? {
        if (direction !in setOf("in", "out") || activeAccountIds.isEmpty()) return null
        val cp = MemoryNode.party(party).key
        if (cp.isBlank()) return null
        val byLower = activeAccountIds.associateBy { it.lowercase() }
        val rows = sql.rows(
            """SELECT account_id FROM history_index
               WHERE counterparty_key=? AND direction=? AND account_id<>''
               GROUP BY account_id
               ORDER BY SUM(count) DESC,MAX(last_at) DESC,account_id""",
            cp, direction,
        )
        for (row in rows) {
            val raw = row[0] ?: continue
            byLower[raw.lowercase()]?.let { return it }
        }
        return null
    }

    /** S-93a: suggerisce l'importo ricorrente (centesimi) se visto almeno `minCount` volte. */
    fun suggestRecurringAmountFromHistory(party: String, direction: String, minCount: Int = 2): Long? {
        if (direction !in setOf("in", "out") || minCount < 1) return null
        val cp = MemoryNode.party(party).key
        if (cp.isBlank()) return null
        val row = sql.rows(
            """SELECT amount_mode_cents,SUM(count) FROM history_index
               WHERE counterparty_key=? AND direction=? AND amount_mode_cents IS NOT NULL AND amount_mode_cents>0
               GROUP BY amount_mode_cents
               ORDER BY SUM(count) DESC,MAX(last_at) DESC,amount_mode_cents
               LIMIT 1""",
            cp, direction,
        ).firstOrNull() ?: return null
        val cents = row[0]?.toLongOrNull() ?: return null
        val count = row[1]?.toIntOrNull() ?: 0
        return cents.takeIf { it > 0L && count >= minCount }
    }

    fun rebuildHistory(entries: List<MemoryHistoryEntry>) {
        sql.execute("DELETE FROM history_index")
        val grouped = entries.groupBy {
            listOf(MemoryNode.party(it.counterparty).key, it.direction, it.categoryId.orEmpty(), it.accountId.orEmpty())
        }
        for ((key, group) in grouped) {
            if (key.first().isBlank()) continue
            val mode = group.groupingBy { it.amountCents }.eachCount().entries
                .maxWith(compareBy<Map.Entry<Long, Int>> { it.value }.thenByDescending { it.key }).key
            sql.execute(
                """INSERT INTO history_index(counterparty_key,direction,category_id,account_id,count,last_at,amount_mode_cents)
                   VALUES (?,?,?,?,?,?,?)""",
                key[0], key[1], key[2], key[3], group.size.toString(), group.maxOf { it.at }.toString(), mode.toString(),
            )
        }
    }

    fun prune(maxEdges: Int = MAX_EDGES, maxNodes: Int = MAX_NODES) {
        val excessEdges = sql.long("SELECT COUNT(*) FROM edge") - maxEdges
        val excessNodes = sql.long("SELECT COUNT(*) FROM node") - maxNodes
        if (excessEdges <= 0 && excessNodes <= 0) return
        if (excessNodes > 0) removeOrphanNodes()
        val excess = maxOf(excessEdges, sql.long("SELECT COUNT(*) FROM node") - maxNodes)
        if (excess <= 0) return

        // §29.5: ascending recency puts stale observations first. Voided links have last_at = 0.
        sql.execute(
            """DELETE FROM edge WHERE id IN (
                SELECT id FROM edge WHERE state IN ('observed','void')
                ORDER BY last_at,id LIMIT ?
            )""", excess.toString(),
        )
        removeOrphanNodes()
    }

    private fun removeOrphanNodes() {
        sql.execute(
            """DELETE FROM node WHERE NOT EXISTS (SELECT 1 FROM edge WHERE from_id=node.id)
               AND NOT EXISTS (SELECT 1 FROM edge WHERE to_id=node.id)""",
        )
    }
}
