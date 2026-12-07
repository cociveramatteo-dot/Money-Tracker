package com.bucktrail.android.memory

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException

class MemoryPanelTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun revocationCanBeRestoredAndResetAffectsOnlyTheActiveMemory() {
        val service = MemoryService(MemorySqliteTestDatabase(folder.newFolder()))
        val identity = MemoryIdentity(null)
        val other = MemoryIdentity("different")
        val link = MemoryLink(MemoryNode.party("Supermercato"), MemoryNode.title("Spesa"), "titled")
        assertTrue(service.write(identity) {
            it.record(link, MemoryEvent("original", 1, EvidenceKind.CORRECT))
            true
        } == true)
        val entry = snapshot(service, identity).single()
        assertTrue(service.write(identity) { it.panel().delete(entry) } == true)
        assertTrue(service.read(identity) { it.suggestTitle("Supermercato", 2).isEmpty() } == true)
        val removed = snapshot(service, identity).single()
        assertNotNull(removed.deletedAt)
        assertTrue(service.write(identity) { it.panel().restore(removed) } == true)
        assertNull(snapshot(service, identity).single().deletedAt)
        assertTrue(service.forgetAll(other))
        assertEquals(1, snapshot(service, identity).size)
        assertTrue(service.forgetAll(identity))
        assertTrue(snapshot(service, identity).isEmpty())
    }

    @Test fun stoppedIgnoreAndDeletedFormatsRetainCountersForRestore() {
        val database = MemorySqliteTestDatabase(folder.newFolder())
        val service = MemoryService(database)
        val identity = MemoryIdentity(null)
        val signature = "wise|aggiornamenti|scheletro del corpo"
        service.write(identity) { it.recordIgnoreSignature("wise", signature, 1) }
        database.raw(checkNotNull(identity.scope)) { sql ->
            sql.execute("UPDATE ignore_signature SET hits=4 WHERE source_key='wise';")
            for (title in listOf("pagamento", "addebito")) {
                sql.execute(
                    "INSERT INTO format_template(source_key,title_key,spec,state,confirmations,created_at) VALUES ('wise',?,'{}','provisional',1,1);",
                    title,
                )
            }
        }
        val entries = snapshot(service, identity)
        assertEquals(2, entries.first { it.kind == MemoryPanelEntry.Kind.FORMATS }.confirmations)
        val ignored = entries.first { it.kind == MemoryPanelEntry.Kind.IGNORED }
        assertEquals(4, ignored.confirmations)
        assertEquals("aggiornamenti", ignored.label)
        for (entry in entries) assertTrue(service.write(identity) { it.panel().delete(entry) } == true)
        assertNull(service.read(identity) { it.ignoreHits("wise", signature) })
        assertTrue(snapshot(service, identity).all { it.deletedAt != null })
        for (entry in snapshot(service, identity)) assertTrue(service.write(identity) { it.panel().restore(entry) } == true)
        assertEquals(4L, service.read(identity) { it.ignoreHits("wise", signature) })
        assertEquals(2, snapshot(service, identity).first { it.kind == MemoryPanelEntry.Kind.FORMATS }.confirmations)
    }

    @Test fun panelDeleteAndForgetAllAreTransactionalAllOrNothing() {
        val backing = MemorySqliteTestDatabase(folder.newFolder())
        var failSqlContaining: String? = null
        var failDelete = false
        val intercepting = object : MemoryDatabase by backing {
            override fun delete(scope: String) {
                if (failDelete) { failDelete = false; throw IOException("Injected file deletion failure") }
                backing.delete(scope)
            }

            override fun <T> write(scope: String, action: (MemorySql) -> T): T = backing.write(scope) { raw ->
                action(object : MemorySql {
                    override fun execute(sql: String, vararg args: String?) {
                        val needle = failSqlContaining
                        if (needle != null && sql.contains(needle, ignoreCase = true)) {
                            failSqlContaining = null
                            throw IOException("Injected mid-transaction failure on: $needle")
                        }
                        raw.execute(sql, *args)
                    }

                    override fun rows(sql: String, vararg args: String) = raw.rows(sql, *args)
                })
            }
        }
        val service = MemoryService(intercepting)
        val identity = MemoryIdentity(null)
        val link = MemoryLink(MemoryNode.party("Supermercato"), MemoryNode.title("Spesa"), "titled")
        val signature = "wise|aggiornamenti|scheletro"
        assertTrue(service.write(identity) { graph ->
            graph.record(link, MemoryEvent("orig-1", 10, EvidenceKind.CORRECT))
            graph.recordIgnoreSignature("wise", signature, 10)
            true
        } == true)
        backing.raw(checkNotNull(identity.scope)) { sql ->
            sql.execute(
                "INSERT INTO format_template(source_key,title_key,spec,state,confirmations,created_at) VALUES ('wise','pagamento','{}','provisional',1,10);",
            )
        }
        val initialEntries = snapshot(service, identity)
        assertEquals(3, initialEntries.size)

        // 1. Fallimento a metà della cancellazione di un formato (dopo archiviazione in meta): rollback totale.
        val formatEntry = initialEntries.first { it.kind == MemoryPanelEntry.Kind.FORMATS }
        failSqlContaining = "DELETE FROM format_template"
        assertNull(service.write(identity) { it.panel().delete(formatEntry) })
        assertEquals(3, snapshot(service, identity).size)
        assertTrue(snapshot(service, identity).all { it.deletedAt == null })
        backing.raw("local") {
            assertEquals(0L, it.long("SELECT COUNT(*) FROM meta WHERE key GLOB 'memory-panel-deleted:*'"))
            assertEquals(1L, it.long("SELECT COUNT(*) FROM format_template WHERE source_key='wise'"))
        }

        // 2. Fallimento a metà della cancellazione di una voce grafo (dopo inserimento evidence REVOKE): rollback totale.
        val edgeEntry = initialEntries.first { it.id.startsWith("edge:") }
        failSqlContaining = "UPDATE edge SET"
        assertNull(service.write(identity) { it.panel().delete(edgeEntry) })
        assertEquals("Spesa", service.read(identity) { it.suggestTitle("Supermercato", 20).single().key })
        assertTrue(snapshot(service, identity).all { it.deletedAt == null })

        // 3. Fallimento della cancellazione del file in «Dimentica tutto»: tutto resta intatto.
        failDelete = true
        assertFalse(service.forgetAll(identity))
        assertEquals(3, snapshot(service, identity).size)
        assertEquals("Spesa", service.read(identity) { it.suggestTitle("Supermercato", 20).single().key })
        assertEquals(0L, service.read(identity) { it.ignoreHits("wise", signature) })
        backing.raw("local") {
            assertEquals(1L, it.long("SELECT COUNT(*) FROM edge"))
            assertEquals(1L, it.long("SELECT COUNT(*) FROM format_template"))
            assertEquals(1L, it.long("SELECT COUNT(*) FROM ignore_signature"))
        }

        // 4. Senza errori, «Dimentica tutto» cancella il file, lo ricrea vuoto e marca legacy_import_v1=1.
        assertTrue(service.forgetAll(identity))
        assertTrue(snapshot(service, identity).isEmpty())
        assertEquals("1", service.read(identity) { it.meta("legacy_import_v1") })
    }

    private fun snapshot(service: MemoryService, identity: MemoryIdentity) =
        checkNotNull(service.panelSnapshot(identity)).entries
}
