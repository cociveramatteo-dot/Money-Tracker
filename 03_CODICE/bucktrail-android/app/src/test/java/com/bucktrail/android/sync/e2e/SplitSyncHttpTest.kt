package com.bucktrail.android.sync.e2e

import com.bucktrail.android.sync.HttpSupabaseApi
import com.bucktrail.android.sync.PullOutcome
import com.bucktrail.android.sync.Session
import com.bucktrail.android.sync.SyncEngine
import com.bucktrail.android.sync.SyncMapper
import com.bucktrail.android.sync.e2e.SplitSyncTest.Companion.P1
import com.bucktrail.android.sync.e2e.SplitSyncTest.Companion.S1
import com.bucktrail.android.sync.e2e.SplitSyncTest.Companion.payment
import com.bucktrail.android.sync.e2e.SplitSyncTest.Companion.start
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.util.concurrent.TimeUnit

/**
 * Prova sul filo contro il server finto S-80d `scripts/fake-supabase.py` (come `fakeSupabaseWireRoundTrip` iOS), normale e con
 * `FAKE_NO_SPLITS=1` (Supabase senza lo script delle spese divise): formati reali di PostgREST, guardie E2E, Q6 e kind del vault.
 */
class SplitSyncHttpTest {
    @Test
    fun plainRoundTripKeepsParticipantsTextAndRoundsLikeNumeric() = runBlocking {
        FakeServer(noSplits = false).use { server ->
            val a = SplitSyncTest.Device(server.http, start(payments = listOf(payment(P1, S1, "26.605"))), server.auth)
            a.store.snap = a.store.snap.copy(splits = a.store.snap.splits.map { it.copy(archivedAt = 1_800_000_000_123) })
            a.sync()
            val row = server.http.selectAll("mt_splits", server.session.userId, server.session.accessToken).single()
            assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, row.text("participants"))
            // numeric(15,2): 26.605 -> 26.61; il pull lo riporta in locale, poi più nessuna scrittura (I8).
            assertEquals(0, BigDecimal("26.61").compareTo(BigDecimal(a.store.snap.splitPayments.single().amount)))
            val applied = a.store.applyCount
            assertEquals(PullOutcome.Done, a.engine.pull())
            assertEquals(PullOutcome.Done, a.engine.pull())
            assertEquals(applied, a.store.applyCount)

            // «Ripristina» un archiviato: NULL esplicito nell'upsert completo.
            a.store.snap = a.store.snap.copy(splits = a.store.snap.splits.map { it.copy(archivedAt = null) })
            a.sync()
            val restored = server.http.selectAll("mt_splits", server.session.userId, server.session.accessToken).single()
            assertTrue(restored["archived_at"] == null || restored["archived_at"] == kotlinx.serialization.json.JsonNull)

            // Secondo telefono: stesso testo, nessuna ricodifica.
            val b = SplitSyncTest.Device(server.http, auth = server.auth)
            b.sync()
            assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, b.store.snap.splits.single().participantsJson)
            assertNull(b.store.snap.splits.single().archivedAt)
        }
    }

    @Test
    fun serverWithoutTheScriptSkipsSplitsAndRejectsTheNewVaultKinds() = runBlocking {
        FakeServer(noSplits = true).use { server ->
            val a = SplitSyncTest.Device(server.http, start(payments = listOf(payment(P1, S1, "10.00"))), server.auth)
            a.sync()
            assertEquals(1, server.http.selectAll("mt_transactions", server.session.userId, server.session.accessToken).size)
            assertEquals(1, a.store.snap.splits.size)
            assertEquals(1, a.store.snap.splitPayments.size)
            assertNull(a.state.baseline?.tables?.get("split"))

            // Il vault accetta scritture solo con una chiave viva: la si registra, poi decide il check sul kind (23514).
            val dek = VaultCrypto.randomBytes(32)
            server.http.insertE2e(buildJsonObject {
                put("user_id", JsonPrimitive(server.session.userId)); put("state", JsonPrimitive("migrating"))
                put("version", JsonPrimitive(1)); put("kdf", JsonPrimitive("pbkdf2-sha256"))
                put("kdf_iterations", JsonPrimitive(VaultCrypto.defaultIterations)); put("salt", JsonPrimitive("c2FsdA"))
                put("wrapped_key_passphrase", JsonPrimitive("eA")); put("wrapped_key_recovery", JsonPrimitive("eA"))
                put("key_id", JsonPrimitive(VaultCrypto.keyId(dek))); put("updated_at", JsonPrimitive("2026-11-29T10:00:00.000000Z"))
            }, server.session.accessToken)
            val vault = VaultSupabaseApi(server.http, server.http, dek, server.session.userId)
            val error = runCatching {
                vault.upsert("mt_splits", listOf(SyncMapper.splitRow(a.store.snap.splits.single(), server.session.userId)), server.session.accessToken)
            }.exceptionOrNull()
            assertNotNull(error)
            assertTrue("$error", VaultKind.Split.isUnavailable(error!!))
        }
    }

    @Test
    fun protectionMovesSplitsIntoTheVaultAndBackOverHttp() = runBlocking {
        FakeServer(noSplits = false).use { server ->
            SplitSyncTest.ProtectedDevice(coroutineContext, server.http, server.vaultWithPatch(),
                start(payments = listOf(payment(P1, S1, "26.60"))), server.session).use { d ->
                val original = d.store.snap
                d.enable()
                assertTrue(server.http.selectAll("mt_splits", server.session.userId, server.session.accessToken).isEmpty())
                assertEquals(1, server.http.selectVault(VaultKind.Split, server.session.userId, server.session.accessToken, "id").size)
                assertEquals(1, server.http.selectVault(VaultKind.SplitPayment, server.session.userId, server.session.accessToken, "id").size)
                d.disable()
                // Q7 non scatta: un'app nuova ricopia le spese divise in chiaro prima di cancellare il vault.
                assertEquals(1, server.http.selectAll("mt_splits", server.session.userId, server.session.accessToken).size)
                assertEquals(1, server.http.selectAll("mt_split_payments", server.session.userId, server.session.accessToken).size)
                assertTrue(server.http.selectVault(VaultKind.Split, server.session.userId, server.session.accessToken, "id").isEmpty())
                assertEquals(original.splits, d.store.snap.splits)
            }
        }
    }

    /** Avvia `fake-supabase.py` su una porta libera (stesso schema di `SyncAccountLinkHttpTest`). */
    private class FakeServer(noSplits: Boolean) : AutoCloseable {
        private val log = File.createTempFile("bucktrail-fake-supabase-split", ".log")
        private val process: Process
        val http: HttpSupabaseApi
        val session: Session
        private val address: String

        init {
            val script = listOf(File("scripts/fake-supabase.py"), File("../scripts/fake-supabase.py")).first { it.isFile }
            process = ProcessBuilder("python3", script.absolutePath, "0").redirectErrorStream(true).redirectOutput(log).apply {
                environment().keys.removeIf { it.startsWith("FAKE_") }
                if (noSplits) environment()["FAKE_NO_SPLITS"] = "1"
            }.start()
            val pattern = Regex("http://127\\.0\\.0\\.1:\\d+")
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
            var address = pattern.find(log.readText())?.value
            while (address == null && process.isAlive && System.nanoTime() < deadline) {
                Thread.sleep(20)
                address = pattern.find(log.readText())?.value
            }
            this.address = requireNotNull(address) { log.readText() }
            http = HttpSupabaseApi(this.address, "fake-key")
            session = runBlocking { http.signIn("demo@test.it", "password1") }
        }

        /** Il motore usa il token della sessione: il server finto controlla l'utente su ogni richiesta. */
        val auth = object : SyncEngine.AuthGateway {
            override val userId: String? = session.userId
            override suspend fun <T> authed(block: suspend (String) -> T): T = block(session.accessToken)
        }

        /**
         * `HttpURLConnection` della JVM non conosce PATCH (quello di Android sì): solo nei test il PATCH su `mt_e2e`
         * passa da un socket, con gli stessi filtri e la stessa risposta di `HttpSupabaseApi.mutateCurrentE2e`.
         */
        fun vaultWithPatch(): VaultApi = object : VaultApi by http {
            override suspend fun patchE2e(userId: String, changes: JsonObject, token: String) {
                send("user_id=eq.$userId", changes, token)
            }

            override suspend fun patchE2eIfCurrent(row: JsonObject, changes: JsonObject, token: String): Boolean {
                val keys = listOf("user_id", "key_id", "state") + listOfNotNull("updated_at".takeIf { row.containsKey(it) })
                val filter = keys.joinToString("&") { key ->
                    "$key=eq.${java.net.URLEncoder.encode(checkNotNull(row.text(key)), "UTF-8")}"
                }
                val body = send("$filter&select=user_id", changes, token)
                return (kotlinx.serialization.json.Json.parseToJsonElement(body) as kotlinx.serialization.json.JsonArray)
                    .singleOrNull() is JsonObject
            }

            /** HTTP/1.1 minimo su socket (il server finto risponde con Content-Length e chiude). */
            private fun send(filter: String, changes: JsonObject, token: String): String {
                val url = java.net.URI.create(address)
                val payload = changes.toString().encodeToByteArray()
                java.net.Socket(url.host, url.port).use { socket ->
                    val head = "PATCH /rest/v1/mt_e2e?$filter HTTP/1.1\r\nHost: ${url.host}:${url.port}\r\n" +
                        "apikey: fake-key\r\nAuthorization: Bearer $token\r\nContent-Type: application/json\r\n" +
                        "Prefer: return=representation\r\nContent-Length: ${payload.size}\r\nConnection: close\r\n\r\n"
                    socket.getOutputStream().apply { write(head.encodeToByteArray()); write(payload); flush() }
                    val response = socket.getInputStream().readBytes().decodeToString()
                    val status = response.substringAfter(' ').substringBefore(' ').toInt()
                    val body = response.substringAfter("\r\n\r\n")
                    check(status in 200..299) { "PATCH $status: $body" }
                    return body
                }
            }
        }

        override fun close() {
            process.destroy()
            if (!process.waitFor(3, TimeUnit.SECONDS)) process.destroyForcibly()
            log.delete()
        }
    }
}
