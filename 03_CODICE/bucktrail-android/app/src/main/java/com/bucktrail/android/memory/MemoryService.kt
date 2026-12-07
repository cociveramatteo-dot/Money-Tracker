package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.engine.TextNormalizer
import java.io.IOException
import java.util.Locale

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
        private const val CONSOLIDATED_SECONDS = 180L * 86_400L
        private const val STALE_SECONDS = 540L * 86_400L
        private val VISIBLE = setOf("verified", "observed", "assumed")
        private val EXCLUSIVE = setOf("categorized", "titled")
    }

    fun initialize(scope: String) {
        sql.execute("INSERT OR IGNORE INTO meta(key,value) VALUES ('scope',?), ('created_at',?)",
            scope, (System.currentTimeMillis() / 1000).toString())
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
        val tombstone = totals(id)[EvidenceKind.REVOKE.wire]?.position?.at
        if (tombstone != null && event.kind != EvidenceKind.REVOKE) {
            if (event.at < tombstone) return
            val state = sql.rows("SELECT state FROM edge WHERE id=?", id).single().single()
            if (state == "revoked" && event.kind != EvidenceKind.CORRECT) return
        }
        if (meta(compactedKey(id, event.id)) != null) return
        sql.execute("INSERT OR IGNORE INTO evidence(edge_id,event_id,kind,at) VALUES (?,?,?,?)",
            id, event.id, event.kind.wire, at)
        if (sql.long("SELECT changes()") == 0L) return
        if (payload != null) sql.execute("UPDATE edge SET payload=? WHERE id=?", payload, id)
        compact(id)
        recalculate(id)
        settleExclusive(link)
    }

    fun undo(eventId: String) {
        val affected = sql.rows("SELECT edge_id FROM evidence WHERE event_id=? AND void=0", eventId)
            .map { it[0]!! }.toSet()
        if (affected.isEmpty()) return
        sql.execute("UPDATE evidence SET void=1 WHERE event_id=?", eventId)
        val links = affected.flatMap { edges(edgeId = it) }.map { it.link }
        affected.forEach(::recalculate)
        links.forEach(::settleExclusive)
    }

    private fun compactedKey(id: String, eventId: String) = "compacted:$id:$eventId"

    private fun compact(id: String) {
        val excess = sql.long("SELECT COUNT(*) FROM evidence WHERE edge_id=?", id) - MAX_EVIDENCES
        if (excess <= 0) return
        val rows = sql.rows(
            """SELECT id,event_id,kind,at,void FROM evidence WHERE edge_id=?
               ORDER BY at,id LIMIT ?""", id, excess.toString(),
        )
        for (row in rows) {
            // Keep event identities for replay and summarize the discarded active evidence.
            putMeta(compactedKey(id, row[1]!!), "1")
            if (row[4] == "0") {
                val key = "baseline:$id:${row[2]}"
                val old = meta(key)?.let(::unpackTotal)
                val position = maxOf(old?.position ?: EvidencePosition.OLDEST,
                    EvidencePosition(row[3]!!.toLong(), row[0]!!.toLong()))
                putMeta(key, "${(old?.count ?: 0) + 1}:${position.at}:${position.id}")
            }
            sql.execute("DELETE FROM evidence WHERE id=?", row[0])
        }
    }

    private data class EvidencePosition(val at: Long, val id: Long) : Comparable<EvidencePosition> {
        override fun compareTo(other: EvidencePosition): Int =
            compareValuesBy(this, other, EvidencePosition::at, EvidencePosition::id)

        companion object { val OLDEST = EvidencePosition(Long.MIN_VALUE, Long.MIN_VALUE) }
    }

    private data class EvidenceTotal(val count: Long, val position: EvidencePosition)

    private fun unpackTotal(value: String): EvidenceTotal {
        val (count, at, id) = value.split(':').map(String::toLong)
        return EvidenceTotal(count, EvidencePosition(at, id))
    }

    private fun totals(id: String): Map<String, EvidenceTotal> {
        val totals = mutableMapOf<String, EvidenceTotal>()
        for (row in sql.rows("SELECT kind,at,id FROM evidence WHERE edge_id=? AND void=0", id)) {
            val kind = row[0]!!
            val live = totals[kind]
            val position = EvidencePosition(row[1]!!.toLong(), row[2]!!.toLong())
            totals[kind] = EvidenceTotal((live?.count ?: 0) + 1, maxOf(position, live?.position ?: EvidencePosition.OLDEST))
        }
        for (row in sql.rows("SELECT key,value FROM meta WHERE key GLOB ?", "baseline:$id:*")) {
            val kind = row[0]!!.substringAfterLast(':')
            val baseline = unpackTotal(row[1]!!)
            val live = totals[kind]
            totals[kind] = EvidenceTotal((live?.count ?: 0) + baseline.count,
                maxOf(baseline.position, live?.position ?: EvidencePosition.OLDEST))
        }
        return totals
    }

    private fun latestCorrection(totals: Map<String, EvidenceTotal>): EvidencePosition =
        listOfNotNull(totals["correct"]?.position, totals["legacy_verified"]?.position).maxOrNull() ?: EvidencePosition.OLDEST

    private fun recalculate(id: String) {
        val totals = totals(id)
        val correction = latestCorrection(totals)
        val contradiction = listOfNotNull(totals["contradict"]?.position, totals["legacy_suspended"]?.position).maxOrNull()
        val revoke = totals["revoke"]?.position
        val state = when {
            totals.isEmpty() -> "void"
            revoke != null && revoke >= correction -> "revoked"
            contradiction != null && contradiction >= correction -> "suspended"
            correction != EvidencePosition.OLDEST -> "verified"
            "assume" in totals -> "assumed"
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
            .filter { it.state == "verified" && it.link.to.key != chosenId }
            .forEach { record(it.link, event.copy(kind = EvidenceKind.CONTRADICT)) }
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

    fun prune(now: Long) {
        val overEdges = sql.long("SELECT COUNT(*) FROM edge") - MAX_EDGES
        val overNodes = sql.long("SELECT COUNT(*) FROM node") - MAX_NODES
        if (overEdges <= 0 && overNodes <= 0) return
        val candidates = """
            SELECT id FROM edge WHERE state IN ('observed','void')
            ORDER BY (last_at<?) DESC,last_at,id LIMIT ?
        """.trimIndent()
        val cutoff = (now - STALE_SECONDS).toString()
        val limit = maxOf(overEdges, overNodes).toString()
        val doomed = sql.rows(candidates, cutoff, limit).map { it[0]!! }
        val hasCompactedEvidence = sql.long("SELECT EXISTS(SELECT 1 FROM meta WHERE key GLOB 'baseline:*' OR key GLOB 'compacted:*')") == 1L
        if (hasCompactedEvidence) {
            for (id in doomed) sql.execute("DELETE FROM meta WHERE key GLOB ? OR key GLOB ?", "baseline:$id:*", "compacted:$id:*")
        }
        sql.execute("DELETE FROM edge WHERE id IN ($candidates)", cutoff, limit)
        sql.execute(
            """DELETE FROM node WHERE NOT EXISTS (SELECT 1 FROM edge WHERE from_id=node.id)
               AND NOT EXISTS (SELECT 1 FROM edge WHERE to_id=node.id)""",
        )
    }
}
