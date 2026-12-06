package com.bucktrail.android.memory

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class MemoryServiceTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun m16FrozenCopiesAreIdenticalAndEveryVectorRuns() {
        val schema = resource(SCHEMA_NAME)
        assertArrayEquals(File(checkNotNull(System.getProperty("memoryIosSchema"))).readBytes(), schema)
        assertArrayEquals(File(checkNotNull(System.getProperty("memoryAndroidAsset"))).readBytes(), schema)
        val vectors = resource("memory-vectors-v1.json")
        assertArrayEquals(File(checkNotNull(System.getProperty("memoryIosVectors"))).readBytes(), vectors)

        val root = Json.parseToJsonElement(vectors.decodeToString()).jsonObject
        for (item in root.array("scopeParity")) {
            assertEquals(item.value("expectedScope"), memoryScope(item.value("userId")))
        }
        val constants = root.getValue("constants").jsonObject
        assertEquals(MemoryGraph.MAX_EDGES, constants.required("maxEdges").toInt())
        assertEquals(MemoryGraph.MAX_NODES, constants.required("maxNodes").toInt())
        assertEquals(MemoryGraph.MAX_EVIDENCES, constants.required("maxEvidencesPerEdge").toInt())
        for (scenario in root.array("scenarios")) {
            val label = scenario.required("id")
            val service = MemoryService(MemorySqliteTestDatabase(folder.newFolder(label)))
            var identity = MemoryIdentity(scenario.value("initialUserId"))
            for (step in scenario.array("steps")) {
                when (val operation = step.required("op")) {
                    "switchAccount" -> identity = MemoryIdentity(step.value("userId"))
                    "setDemoMode" -> identity = identity.copy(demo = step.required("enabled").toBooleanStrict())
                    "forgetAll" -> assertTrue(label, service.forgetAll(identity))
                    "undo" -> service.write(identity) { it.undo(step.required("eventId")) }
                    "rebuildHistory" -> service.write(identity) { graph -> graph.rebuildHistory(step.array("entries").map(::historyEntry)) }
                    "correct", "confirm", "contradict", "revoke", "recordAssumed" -> {
                        val kind = when (operation) {
                            "correct" -> EvidenceKind.CORRECT
                            "confirm" -> EvidenceKind.CONFIRM
                            "contradict" -> EvidenceKind.CONTRADICT
                            "revoke" -> EvidenceKind.REVOKE
                            else -> EvidenceKind.ASSUME
                        }
                        service.write(identity) { graph -> applyEvent(graph, step, kind) }
                    }
                    "suggestAccount", "suggestCategory", "suggestTitle", "pairTransfer" ->
                        checkSuggestion(label, service, identity, step)
                    else -> error("Unimplemented operation $operation in $label")
                }
            }
        }
    }

    private fun applyEvent(graph: MemoryGraph, step: JsonObject, kind: EvidenceKind) {
        val event = MemoryEvent(step.required("eventId"), step.required("at").toLong(), kind)
        val link = when (step.required("target")) {
            "account" -> {
                val source = identifier(step)
                if (kind == EvidenceKind.CONTRADICT) {
                    graph.contradictAccount(source, step.required("chosenAccountId"), event)
                    return
                }
                MemoryLink(source, MemoryNode.account(step.required("accountId")), "uses_account", accountContext(step))
            }
            "category" -> MemoryLink(party(step), MemoryNode.category(step.required("categoryId")), "categorized", direction(step))
            "title" -> MemoryLink(party(step), MemoryNode.title(step.required("title")), "titled")
            "transferPair" -> MemoryLink(
                MemoryNode.account(step.required("debitAccountId")),
                MemoryNode.account(step.required("creditAccountId")), "transfer_pair", transferContext(step),
            )
            else -> error("Unimplemented target $step")
        }
        graph.record(link, event)
    }

    private fun checkSuggestion(label: String, service: MemoryService, identity: MemoryIdentity, step: JsonObject) {
        val now = step.required("now").toLong()
        val operation = step.required("op")
        val expected = step.getValue("expect").jsonObject
        val account = if (operation == "suggestAccount") service.read(identity) { graph ->
            graph.suggestAccount(identifier(step), step.ids("activeAccountIds"), now)
        } else null
        val candidates = if (operation == "suggestAccount") account?.candidates.orEmpty() else service.read(identity) { graph ->
            when (operation) {
                "suggestCategory" -> graph.suggestCategory(step.required("counterpartyKey"), step.required("direction"), step.ids("validCategoryIds"), now)
                "suggestTitle" -> graph.suggestTitle(step.required("counterpartyKey"), now)
                else -> graph.pairTransfer(step.required("debitAccountId"), step.value("counterpartyKey"), step.ids("activeAccountIds"), now)
            }
        }.orEmpty()
        val conflict = account?.conflict ?: false
        val top = candidates.firstOrNull()
        val topKey = expected.keys.single { it.startsWith("top") && it != "topState" }
        assertEquals(label, expected.value(topKey), top?.key)
        assertEquals(label, expected.value("topState"), top?.state)
        if ("conflict" in expected) assertEquals(label, expected.required("conflict").toBooleanStrict(), conflict)
        for ((key, value) in expected) {
            if (key.startsWith("ordered")) {
                assertEquals(label, value.jsonArray.map { it.jsonPrimitive.content }, candidates.map { it.key })
            }
        }
    }

    @Test fun m05M06UndoVoidsEvidenceButHistoryRebuildDoesNotUnlearn() {
        val db = MemorySqliteTestDatabase(folder.root)
        val service = MemoryService(db)
        val identity = MemoryIdentity(null)
        val point = MemoryNode.party("market")
        val link = MemoryLink(point, MemoryNode.title("Market"), "titled")
        service.write(identity) { it.record(link, MemoryEvent("draft|confirm", 100, EvidenceKind.CORRECT)) }
        service.write(identity) { it.rebuildHistory(emptyList()) }
        assertEquals("verified", service.read(identity) { it.suggest(point, "titled", "", null, 200).single().state })
        service.write(identity) { it.undo("draft|confirm") }
        db.raw("local") { assertEquals(1L, it.long("SELECT void FROM evidence")) }
        assertTrue(service.read(identity) { it.suggest(point, "titled", "", null, 200).isEmpty() } == true)
    }

    @Test fun m14NewerSchemaIsNeitherUpdatedNorDeleted() {
        val db = MemorySqliteTestDatabase(folder.root)
        val service = MemoryService(db)
        val identity = MemoryIdentity(null)
        service.write(identity) { it.putMeta("future", "keep") }
        db.raw("local") { it.execute("PRAGMA user_version=9") }
        assertNull(service.read(identity) { it.meta("future") })
        assertNull(service.write(identity) { it.putMeta("future", "overwrite") })
        assertFalse(service.forgetAll(identity))
        db.raw("local") {
            assertEquals(9L, it.long("PRAGMA user_version"))
            assertEquals("keep", it.rows("SELECT value FROM meta WHERE key='future'").single().single())
        }
    }

    @Test fun m15PrunesOldObservedEdgesAndPreservesVerifiedAndRevoked() {
        val db = MemorySqliteTestDatabase(folder.root)
        val identity = MemoryIdentity(null)
        val service = MemoryService(db)
        service.write(identity) { }
        db.raw("local") {
            it.execute("INSERT INTO node(id,kind,key,created_at) VALUES (1,'source','from',0),(2,'ledger_account','to',0)")
            it.execute(
                """WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<50001)
                   INSERT INTO edge(from_id,to_id,rel,context,state,first_at,last_at,origin)
                   SELECT 1,2,'uses_account',i,CASE i WHEN 1 THEN 'verified' WHEN 2 THEN 'revoked' ELSE 'observed' END,0,i,'test'
                   FROM n""",
            )
        }
        service.write(identity) { it.prune(100_000_000) }
        db.raw("local") {
            assertEquals(50_000L, it.long("SELECT COUNT(*) FROM edge"))
            assertEquals(2L, it.long("SELECT COUNT(*) FROM edge WHERE state IN ('verified','revoked')"))
            assertEquals(0L, it.long("SELECT COUNT(*) FROM edge WHERE context='3'"))
        }
    }

    @Test fun compactedConfirmationCannotBeReplayedAndRecentUndoStillWorks() {
        val db = MemorySqliteTestDatabase(folder.root)
        val service = MemoryService(db)
        val identity = MemoryIdentity(null)
        val link = MemoryLink(MemoryNode.party("market"), MemoryNode.category("food"), "categorized", "dir=out")
        service.write(identity) { graph ->
            for (i in 1..25) graph.record(link, MemoryEvent("event-$i", i.toLong(), EvidenceKind.CONFIRM))
            graph.record(link, MemoryEvent("event-1", 1, EvidenceKind.CONFIRM))
            graph.undo("event-25")
        }
        db.raw("local") {
            assertEquals(20L, it.long("SELECT COUNT(*) FROM evidence"))
            assertEquals(24L, it.long("SELECT confirmations FROM edge"))
        }
    }

    private fun historyEntry(item: JsonObject) = MemoryHistoryEntry(
        item.required("counterpartyKey"), item.required("direction"), item.value("categoryId"),
        item.value("accountId"), item.required("amountCents").toLong(), item.required("at").toLong(),
    )

    private fun identifier(item: JsonObject) = MemoryNode.identifier(
        item.required("sourceKey"), item.required("identifierKind"), item.required("identifierSuffix"),
    )
    private fun party(item: JsonObject) = MemoryNode.party(item.required("counterpartyKey"))
    private fun accountContext(item: JsonObject) = "source=${item.required("sourceKey")}"
    private fun direction(item: JsonObject) = "dir=${item.required("direction")}"
    private fun transferContext(item: JsonObject) = item.value("counterpartyKey")?.let { "cp=$it" }.orEmpty()
    private fun JsonObject.value(name: String) = this[name]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.required(name: String) = checkNotNull(value(name)) { name }
    private fun JsonObject.array(name: String) = getValue(name).jsonArray.map { it.jsonObject }
    private fun JsonObject.ids(name: String) = getValue(name).jsonArray.map { it.jsonPrimitive.content }.toSet()
}
