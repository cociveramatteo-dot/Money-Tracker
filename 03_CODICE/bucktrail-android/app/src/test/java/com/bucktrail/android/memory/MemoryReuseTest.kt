package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.engine.ExistingTxForDedup
import com.bucktrail.android.banknotif.engine.MovementDirection
import com.bucktrail.android.data.CategoryEntity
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
import java.math.BigDecimal

/** S-83n3 · M01–M04, M19, M20: stessi vettori di iOS (copie identiche, controllate byte per byte). */
class MemoryReuseTest {
    @get:Rule val folder = TemporaryFolder()

    private val bytes = checkNotNull(javaClass.classLoader!!.getResourceAsStream("memory-reuse-vectors-v1.json")).readBytes()
    private val root = Json.parseToJsonElement(bytes.decodeToString()).jsonObject
    private val categoryId = root.text("categoryId")
    private val participantId = root.text("participantId")
    private val epoch = root.text("epoch").toLong()
    private val cases = root.getValue("cases").jsonArray.map { it.jsonObject }

    private fun case(id: String) = cases.first { it.text("id") == id }
    private fun JsonObject.value(name: String) = this[name]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.text(name: String) = checkNotNull(value(name)) { name }
    private fun catalog(name: String?) = name?.let { listOf(CategoryEntity(id = categoryId, name = it, icon = "cart")) }.orEmpty()

    @Test fun vectorsAreIdenticalToIosAndCoverTheExpectedCases() {
        assertArrayEquals(File(checkNotNull(System.getProperty("memoryReuseIosVectors"))).readBytes(), bytes)
        assertEquals(1, root.text("version").toInt())
        assertEquals(listOf("M01", "M02", "M03", "M04", "M19", "M20"), cases.map { it.text("id") })
    }

    @Test fun bankManualAndGuidedCategoriesM01ThroughM04() {
        val service = MemoryService(MemorySqliteTestDatabase(folder.newFolder()))
        val identity = MemoryIdentity(null)
        val first = cases.first()
        val party = MemoryReuse.counterparty(first.text("party"))!!
        val initial = catalog("Spesa")
        assertNull(service.read(identity) { MemoryReuse.category(it, party, "out", initial, epoch) })
        assertEquals(true, service.write(identity) {
            it.record(
                MemoryLink(MemoryNode.party(party), MemoryNode.category(categoryId), "categorized", "dir=out"),
                MemoryEvent("bank-confirmation", epoch, EvidenceKind.CORRECT),
            )
            true
        })
        for (vector in cases.take(4)) {
            val names = catalog(vector.value("category"))
            val direct = service.read(identity) {
                MemoryReuse.category(it, MemoryReuse.counterparty(vector.text("party"))!!, "out", names, epoch)
            }
            assertEquals(vector.text("id"), vector.value("expected"), direct?.name)
            vector.value("guided")?.let { guided ->
                val proposal = service.read(identity) {
                    MemoryReuse.category(it, MemoryReuse.counterparty(guided)!!, "out", names, epoch)
                }
                assertEquals(vector.text("id"), vector.value("expected"), proposal?.name)
            }
        }
        assertNull(service.read(identity) { MemoryReuse.category(it, party, "in", initial, epoch) })
    }

    @Test fun recurringM19() {
        val vector = case("M19")
        val service = MemoryService(MemorySqliteTestDatabase(folder.newFolder()))
        val identity = MemoryIdentity(null)
        val title = vector.text("title")
        val cents = vector.text("cents").toLong()
        val account = vector.text("accountId")
        assertEquals(true, service.write(identity) {
            it.record(
                MemoryLink(MemoryNode.party(vector.text("party")), MemoryNode.title(title), "titled"),
                MemoryEvent(vector.text("id"), epoch, EvidenceKind.CORRECT),
            )
            true
        })
        val remembered = checkNotNull(service.read(identity) { it.suggestTitle(vector.text("party"), epoch).firstOrNull()?.key })
        val expected = ExistingTxForDedup(vector.text("expected"), title, MovementDirection.OUT, cents, account, epoch, false, false)
        assertEquals(vector.text("expected"), MemoryReuse.recurringMatches(remembered, cents, epoch, account, listOf(expected)))
        assertNull(MemoryReuse.recurringMatches(remembered, cents, epoch, "other-account", listOf(expected)))
        assertNull(MemoryReuse.recurringMatches(remembered, cents, epoch, account, listOf(expected, expected)))
    }

    @Test fun refundM20() {
        val vector = case("M20")
        val service = MemoryService(MemorySqliteTestDatabase(folder.newFolder()))
        val identity = MemoryIdentity(null)
        val amount = BigDecimal(vector.text("cents")).movePointLeft(2)
        val name = vector.text("title")
        assertEquals(true, service.write(identity) {
            it.recordPersonAlias(vector.text("party"), participantId, name, vector.text("id"), epoch)
        })
        val ids = checkNotNull(service.read(identity) { it.personAliasTargets(vector.text("party")) })
        val credit = MemoryReuse.Credit(root.text("splitId"), participantId, name, amount)
        val namesake = MemoryReuse.Credit("other-split", "other-person", name, amount)
        assertEquals(vector.text("expected"), MemoryReuse.credit(ids, amount, listOf(credit, namesake))?.participantId?.lowercase())
        assertNull(MemoryReuse.credit(ids, amount.add(BigDecimal.ONE), listOf(credit)))
        assertNull(MemoryReuse.credit(ids + "other-person", amount, listOf(credit, namesake)))
    }
}
