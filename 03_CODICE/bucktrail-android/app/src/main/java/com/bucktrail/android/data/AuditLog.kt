package com.bucktrail.android.data

import com.bucktrail.android.domain.AuditDiff
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import java.io.File
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean

/** Serializzazione tollerante degli snapshot ripristinabili (R-06). */
object AuditRestoreCodec {
    sealed class Snapshot {
        data class Tx(val entity: TransactionEntity) : Snapshot()
        data class Acc(val entity: AccountEntity) : Snapshot()
        data class Bud(val entity: BudgetEntity) : Snapshot()
        data class G(val entity: GoalEntity) : Snapshot()
    }

    /** Scelta prudente (R-06, parità iOS): i trasferimenti sono coppie di 2 leg, non ripristinabili singolarmente. */
    fun encodeTransaction(t: TransactionEntity): String? {
        if (t.isTransfer) return null
        val m = linkedMapOf<String, JsonPrimitive>(
            "kind" to JsonPrimitive(AuditDiff.TRANSACTION),
            "id" to JsonPrimitive(t.id),
            "name" to JsonPrimitive(t.name),
            "amountCents" to JsonPrimitive(t.amountCents),
            "type" to JsonPrimitive(t.type),
            "category" to JsonPrimitive(t.category),
            "categoryIcon" to JsonPrimitive(t.categoryIcon),
            "date" to JsonPrimitive(t.date),
            "isDone" to JsonPrimitive(t.isDone),
            "isFixed" to JsonPrimitive(t.isFixed),
            "isTransfer" to JsonPrimitive(t.isTransfer),
            "transferGroupId" to JsonPrimitive(t.transferGroupId),
            "notes" to JsonPrimitive(t.notes),
            "recurringFrequency" to JsonPrimitive(t.recurringFrequency),
            "templateId" to JsonPrimitive(t.templateId),
            "createdAt" to JsonPrimitive(t.createdAt),
        )
        t.accountId?.let { m["accountId"] = JsonPrimitive(it) }
        return JsonObject(m).toString()
    }

    fun encodeAccount(a: AccountEntity): String = JsonObject(mapOf(
        "kind" to JsonPrimitive(AuditDiff.ACCOUNT),
        "id" to JsonPrimitive(a.id),
        "name" to JsonPrimitive(a.name),
        "type" to JsonPrimitive(a.type),
        "initialBalanceCents" to JsonPrimitive(a.initialBalanceCents),
        "colorHex" to JsonPrimitive(a.colorHex),
        "createdAt" to JsonPrimitive(a.createdAt),
        "isArchived" to JsonPrimitive(a.isArchived),
        "isExcludedFromTotal" to JsonPrimitive(a.isExcludedFromTotal),
    )).toString()

    fun encodeBudget(b: BudgetEntity): String {
        val m = linkedMapOf<String, JsonPrimitive>(
            "kind" to JsonPrimitive(AuditDiff.BUDGET),
            "id" to JsonPrimitive(b.id),
            "category" to JsonPrimitive(b.category),
            "categoryIcon" to JsonPrimitive(b.categoryIcon),
            "monthlyLimitCents" to JsonPrimitive(b.monthlyLimitCents),
            "month" to JsonPrimitive(b.month),
            "year" to JsonPrimitive(b.year),
            "createdAt" to JsonPrimitive(b.createdAt),
        )
        b.accountId?.let { m["accountId"] = JsonPrimitive(it) }
        return JsonObject(m).toString()
    }

    fun encodeGoal(g: GoalEntity): String {
        val m = linkedMapOf<String, JsonPrimitive>(
            "kind" to JsonPrimitive(AuditDiff.GOAL),
            "id" to JsonPrimitive(g.id),
            "name" to JsonPrimitive(g.name),
            "emoji" to JsonPrimitive(g.emoji),
            "targetCents" to JsonPrimitive(g.targetCents),
            "currentCents" to JsonPrimitive(g.currentCents),
            "isCompleted" to JsonPrimitive(g.isCompleted),
            "createdAt" to JsonPrimitive(g.createdAt),
        )
        g.deadline?.let { m["deadline"] = JsonPrimitive(it) }
        return JsonObject(m).toString()
    }

    fun decode(raw: String?): Snapshot? {
        if (raw.isNullOrBlank()) return null
        return runCatching {
            val o = Json.parseToJsonElement(raw) as JsonObject
            when (o["kind"]?.jsonPrimitive?.contentOrNull) {
                AuditDiff.TRANSACTION -> {
                    val isTransfer = o["isTransfer"]?.jsonPrimitive?.booleanOrNull ?: false
                    if (isTransfer) return@runCatching null
                    Snapshot.Tx(TransactionEntity(
                        id = o["id"]!!.jsonPrimitive.content,
                        accountId = o["accountId"]?.jsonPrimitive?.contentOrNull,
                        name = o["name"]!!.jsonPrimitive.content,
                        amountCents = o["amountCents"]!!.jsonPrimitive.longOrNull!!,
                        type = o["type"]!!.jsonPrimitive.content,
                        category = o["category"]?.jsonPrimitive?.contentOrNull ?: "Altro",
                        categoryIcon = o["categoryIcon"]?.jsonPrimitive?.contentOrNull ?: "circle.dotted",
                        date = o["date"]!!.jsonPrimitive.longOrNull!!,
                        isDone = o["isDone"]?.jsonPrimitive?.booleanOrNull ?: true,
                        isFixed = o["isFixed"]?.jsonPrimitive?.booleanOrNull ?: false,
                        isTransfer = false,
                        transferGroupId = o["transferGroupId"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                        notes = o["notes"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                        recurringFrequency = o["recurringFrequency"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                        templateId = o["templateId"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                        createdAt = o["createdAt"]?.jsonPrimitive?.longOrNull ?: System.currentTimeMillis(),
                    ))
                }
                AuditDiff.ACCOUNT -> Snapshot.Acc(AccountEntity(
                    id = o["id"]!!.jsonPrimitive.content,
                    name = o["name"]!!.jsonPrimitive.content,
                    type = o["type"]?.jsonPrimitive?.contentOrNull ?: "Conto Bancario",
                    initialBalanceCents = o["initialBalanceCents"]!!.jsonPrimitive.longOrNull!!,
                    colorHex = o["colorHex"]?.jsonPrimitive?.contentOrNull ?: "000000",
                    createdAt = o["createdAt"]?.jsonPrimitive?.longOrNull ?: System.currentTimeMillis(),
                    isArchived = o["isArchived"]?.jsonPrimitive?.booleanOrNull ?: false,
                    isExcludedFromTotal = o["isExcludedFromTotal"]?.jsonPrimitive?.booleanOrNull ?: false,
                ))
                AuditDiff.BUDGET -> Snapshot.Bud(BudgetEntity(
                    id = o["id"]!!.jsonPrimitive.content,
                    accountId = o["accountId"]?.jsonPrimitive?.contentOrNull,
                    category = o["category"]!!.jsonPrimitive.content,
                    categoryIcon = o["categoryIcon"]?.jsonPrimitive?.contentOrNull ?: "circle.dotted",
                    monthlyLimitCents = o["monthlyLimitCents"]!!.jsonPrimitive.longOrNull!!,
                    month = o["month"]!!.jsonPrimitive.intOrNull!!,
                    year = o["year"]!!.jsonPrimitive.intOrNull!!,
                    createdAt = o["createdAt"]?.jsonPrimitive?.longOrNull ?: System.currentTimeMillis(),
                ))
                AuditDiff.GOAL -> Snapshot.G(GoalEntity(
                    id = o["id"]!!.jsonPrimitive.content,
                    name = o["name"]!!.jsonPrimitive.content,
                    emoji = o["emoji"]?.jsonPrimitive?.contentOrNull ?: "target",
                    targetCents = o["targetCents"]!!.jsonPrimitive.longOrNull!!,
                    currentCents = o["currentCents"]?.jsonPrimitive?.longOrNull ?: 0L,
                    deadline = o["deadline"]?.jsonPrimitive?.longOrNull,
                    isCompleted = o["isCompleted"]?.jsonPrimitive?.booleanOrNull ?: false,
                    createdAt = o["createdAt"]?.jsonPrimitive?.longOrNull ?: System.currentTimeMillis(),
                ))
                else -> null
            }
        }.getOrNull()
    }
}

/** Registro append-only (§4.11 + R-06, `audit-log.jsonl`): una riga JSON per evento, mai riscritta; si cancella con i dati locali. */
class AuditLog(private val file: File) {
    data class Entry(
        val id: String,
        val timestamp: Long,
        val entityType: String,
        val action: String,
        val summary: String,
        val restoreJson: String? = null,
    ) {
        val isRestorable: Boolean
            get() = (action == "updated" || action == "deleted") && AuditRestoreCodec.decode(restoreJson) != null
    }

    @Synchronized
    fun append(events: List<AuditDiff.Event>, now: Long = System.currentTimeMillis()) {
        appendDetailed(events.map { AuditDiff.DetailedEvent(it.type, it.action, it.summary, null) }, now)
    }

    @Synchronized
    fun appendDetailed(events: List<AuditDiff.DetailedEvent>, now: Long = System.currentTimeMillis()) {
        if (events.isEmpty()) return
        file.parentFile?.mkdirs()
        file.appendText(events.joinToString("") { e ->
            val fields = linkedMapOf(
                "id" to JsonPrimitive(UUID.randomUUID().toString()),
                "timestamp" to JsonPrimitive(now),
                "entityType" to JsonPrimitive(e.type),
                "action" to JsonPrimitive(e.action),
                "summary" to JsonPrimitive(e.summary),
            )
            e.restoreJson?.let { fields["restore"] = JsonPrimitive(it) }
            JsonObject(fields).toString() + "\n"
        })
    }

    @Synchronized
    fun appendRestored(entityType: String, summary: String, now: Long = System.currentTimeMillis()) {
        appendDetailed(listOf(AuditDiff.DetailedEvent(entityType, "restored", summary, restoreJson = null)), now)
    }

    /** Tutte le voci, dalla più recente; le righe illeggibili si saltano (retrocompatibile con file pre-R-06). */
    @Synchronized
    fun readAll(): List<Entry> {
        if (!file.exists()) return emptyList()
        return file.readLines().mapNotNull { line ->
            runCatching {
                val o = Json.parseToJsonElement(line) as JsonObject
                Entry(
                    id = o["id"]!!.jsonPrimitive.content,
                    timestamp = o["timestamp"]!!.jsonPrimitive.longOrNull!!,
                    entityType = o["entityType"]!!.jsonPrimitive.content,
                    action = o["action"]!!.jsonPrimitive.content,
                    summary = o["summary"]!!.jsonPrimitive.contentOrNull.orEmpty(),
                    restoreJson = o["restore"]?.jsonPrimitive?.contentOrNull,
                )
            }.getOrNull()
        }.reversed()
    }

    /** Logout, eliminazione account, cambio utente. */
    @Synchronized
    fun clearAll() { file.delete() }
}

/** Osserva i dati reali (mai la demo) e registra ogni creazione, modifica ed eliminazione, come iOS. */
class AuditTracker(private val log: AuditLog) {
    private val skipNext = AtomicBoolean(false)

    /** Evita la doppia registrazione durante un «Ripristina» (R-06): la voce `"restored"` viene scritta esplicitamente. */
    fun suppressNextDiff() { skipNext.set(true) }

    fun start(scope: CoroutineScope, states: Flow<LedgerState>) = scope.launch(Dispatchers.Default) {
        var previous: List<AuditDiff.Item>? = null
        var generation = -1
        states.collect { s ->
            if (s.demo) { previous = null; return@collect }
            val items = s.auditItems()
            val before = previous
            if (before == null || s.generation != generation) { generation = s.generation; previous = items; return@collect }
            previous = items
            if (skipNext.compareAndSet(true, false)) return@collect
            log.appendDetailed(AuditDiff.diffDetailed(before, items))
        }
    }
}
