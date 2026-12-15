package com.bucktrail.android.auth

import android.app.Activity
import com.bucktrail.android.sync.ApiException
import com.bucktrail.android.sync.AuthErrors
import com.bucktrail.android.sync.AuthManager
import com.bucktrail.android.sync.AuthMessage
import com.bucktrail.android.sync.ErrorKind
import com.bucktrail.android.sync.HttpSupabaseApi
import com.bucktrail.android.sync.Session
import com.bucktrail.android.sync.SessionStore
import com.bucktrail.android.sync.SupabaseApi
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.net.ServerSocket
import java.util.Base64
import kotlin.concurrent.thread

class SocialAuthAndroidTest {

    private fun makeJwt(payload: String): String {
        val enc = Base64.getUrlEncoder().withoutPadding()
        val h = enc.encodeToString("""{"alg":"RS256"}""".toByteArray(Charsets.UTF_8))
        val p = enc.encodeToString(payload.toByteArray(Charsets.UTF_8))
        return "$h.$p.sig"
    }

    @Test
    fun sharedNonceVectorsMatchAndGenerate1000UniqueNonces() {
        val stream = javaClass.classLoader!!.getResourceAsStream("nonce-vectors.json")
        assertNotNull("nonce-vectors.json fixture missing", stream)
        val root = Json.parseToJsonElement(stream!!.bufferedReader().readText()).jsonObject
        val vectors = root["vectors"]!!.jsonArray
        assertTrue(vectors.size >= 3)

        for (el in vectors) {
            val obj = el.jsonObject
            val raw = obj["raw"]!!.jsonPrimitive.content
            val valid = obj["valid"]!!.jsonPrimitive.boolean
            if (valid) {
                val expected = obj["sha256_hex"]!!.jsonPrimitive.content
                assertEquals(expected, NonceFactory.hash(raw))
            } else {
                var threw = false
                try {
                    NonceFactory.hash(raw)
                } catch (_: IllegalArgumentException) {
                    threw = true
                }
                assertTrue("Expected empty nonce rejection", threw)
            }
        }

        val allowed = Regex("^[A-Za-z0-9_-]{43}$")
        val hex = Regex("^[0-9a-f]{64}$")
        val seen = HashSet<String>(1024)
        repeat(1000) {
            val pair = NonceFactory.generate()
            assertTrue(allowed.matches(pair.raw))
            assertTrue(hex.matches(pair.hashed))
            assertEquals(NonceFactory.hash(pair.raw), pair.hashed)
            assertTrue(seen.add(pair.raw))
        }
        assertEquals(1000, seen.size)
    }

    @Test
    fun idTokenNonceValidatorAcceptsExactMatchAndRejectsMalformedOrMismatched() {
        val pair = NonceFactory.generate()
        val good = makeJwt("""{"sub":"u1","nonce":"${pair.hashed}"}""")
        val wrong = makeJwt("""{"sub":"u1","nonce":"0000"}""")
        val missing = makeJwt("""{"sub":"u1"}""")

        assertTrue(IdTokenNonceValidator.matches(good, pair.hashed))
        assertFalse(IdTokenNonceValidator.matches(good, ""))
        assertFalse(IdTokenNonceValidator.matches(wrong, pair.hashed))
        assertFalse(IdTokenNonceValidator.matches(missing, pair.hashed))
        assertFalse(IdTokenNonceValidator.matches("only.two", pair.hashed))
        assertFalse(IdTokenNonceValidator.matches("a.b.c.d", pair.hashed))
        assertFalse(IdTokenNonceValidator.matches("a.!!!bad!!!.c", pair.hashed))
    }

    @Test
    fun httpSupabaseApiSignInWithIdTokenSendsExpectedPayloadAndParsesProviders() = runBlocking {
        var capturedPath = ""
        var capturedBody = ""
        var responseStatus = 200
        var responseBody = """
            {
              "access_token": "at-google-1",
              "refresh_token": "rt-google-1",
              "expires_in": 3600,
              "user": {
                "id": "11111111-1111-1111-1111-111111111111",
                "email": "g@test.it",
                "created_at": "2026-12-01T10:00:00Z",
                "identities": [{"provider": "google"}, {"provider": "email"}]
              }
            }
        """.trimIndent()

        val server = ServerSocket(0)
        val running = java.util.concurrent.atomic.AtomicBoolean(true)
        val worker = thread(isDaemon = true) {
            while (running.get()) {
                val sock = runCatching { server.accept() }.getOrNull() ?: break
                sock.use { s ->
                    val reader = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8))
                    val requestLine = reader.readLine() ?: return@use
                    capturedPath = requestLine.split(" ").getOrElse(1) { "" }
                    var contentLength = 0
                    while (true) {
                        val line = reader.readLine() ?: break
                        if (line.isEmpty()) break
                        if (line.lowercase().startsWith("content-length:")) {
                            contentLength = line.substringAfter(":").trim().toIntOrNull() ?: 0
                        }
                    }
                    val buf = CharArray(contentLength)
                    var read = 0
                    while (read < contentLength) {
                        val n = reader.read(buf, read, contentLength - read)
                        if (n <= 0) break
                        read += n
                    }
                    capturedBody = String(buf, 0, read)
                    val bodyBytes = responseBody.toByteArray(Charsets.UTF_8)
                    val out = s.getOutputStream()
                    out.write("HTTP/1.1 $responseStatus OK\r\nContent-Type: application/json\r\nContent-Length: ${bodyBytes.size}\r\nConnection: close\r\n\r\n".toByteArray(Charsets.UTF_8))
                    out.write(bodyBytes)
                    out.flush()
                }
            }
        }
        try {
            val api = HttpSupabaseApi("http://127.0.0.1:${server.localPort}", "anon-test")
            val session = api.signInWithIdToken("google", "tok.pay.sig", "raw-nonce-123")
            assertEquals("/auth/v1/token?grant_type=id_token", capturedPath)
            val sent = Json.parseToJsonElement(capturedBody).jsonObject
            assertEquals("google", sent["provider"]!!.jsonPrimitive.content)
            assertEquals("tok.pay.sig", sent["id_token"]!!.jsonPrimitive.content)
            assertEquals("raw-nonce-123", sent["nonce"]!!.jsonPrimitive.content)
            assertEquals("at-google-1", session.accessToken)
            assertEquals("g@test.it", session.email)
            assertEquals(listOf("email", "google"), session.providers)
            assertFalse(session.hasAppleIdentity)

            // Round-trip JSON persistence of Session with providers
            val restored = Session.fromJson(session.toJson())
            assertEquals(session, restored)

            // 400 / 403 / 429 error status mapping
            for ((code, kind) in listOf(400 to ErrorKind.Client, 403 to ErrorKind.Unauthorized, 429 to ErrorKind.RateLimit)) {
                responseStatus = code
                responseBody = """{"msg":"err $code"}"""
                var caught: ApiException? = null
                try {
                    api.signInWithIdToken("google", "tok", "n")
                } catch (e: ApiException) {
                    caught = e
                }
                assertNotNull(caught)
                assertEquals(kind, caught!!.kind)
                assertEquals(code, caught.status)
            }
        } finally {
            running.set(false)
            runCatching { server.close() }
            worker.join(1000)
        }
    }

    @Test
    fun socialCoordinatorHandlesSuccessMismatchUnavailableAndLifecycle() = runBlocking {
        class MemStore(var s: Session? = null) : SessionStore {
            override fun load() = s
            override fun save(session: Session?) { s = session }
        }
        class FakeApi : SupabaseApi {
            var idTokenCalls = 0
            override suspend fun signIn(email: String, password: String) = error("unused")
            override suspend fun signUp(email: String, password: String) = null
            override suspend fun refresh(refreshToken: String) = error("unused")
            override suspend fun signOut(accessToken: String) = Unit
            override suspend fun recover(email: String) = Unit
            override suspend fun selectAll(table: String, userId: String, token: String, columns: String) = emptyList<kotlinx.serialization.json.JsonObject>()
            override suspend fun upsert(table: String, rows: List<kotlinx.serialization.json.JsonObject>, token: String) = Unit
            override suspend fun deleteIn(table: String, ids: List<String>, userId: String, token: String) = Unit
            override suspend fun rpc(function: String, token: String) = Unit
            override suspend fun signInWithIdToken(provider: String, idToken: String, nonce: String): Session {
                idTokenCalls++
                return Session("at", "rt", 9999999999L, "u-google", "g@test.it", listOf("google"))
            }
        }
        class FakeGateway : GoogleSignInGateway {
            var nextAction: (String) -> String = { throw GoogleSignInFailure.Unavailable() }
            var clearCount = 0
            override suspend fun requestIdToken(activity: Activity?, hashedNonce: String) = nextAction(hashedNonce)
            override suspend fun clearCredentialState() { clearCount++ }
        }

        val api = FakeApi()
        val store = MemStore()
        val auth = AuthManager(api, store) { 1000L }.apply { bootstrap() }
        val gateway = FakeGateway()
        val lastStore = MemoryLastLoginMethodStore()
        val pair = NonceFactory.generate()
        val coord = SocialSignInCoordinator(auth, gateway, lastStore) { pair }

        // 1. Google unavailable -> AuthMessage.GoogleUnavailable, zero API calls (L13)
        assertEquals(AuthMessage.GoogleUnavailable, coord.signInWithGoogle(null))
        assertEquals(0, api.idTokenCalls)

        // 2. Cancelled -> null (silent)
        gateway.nextAction = { throw GoogleSignInFailure.Cancelled() }
        assertNull(coord.signInWithGoogle(null))
        assertEquals(0, api.idTokenCalls)

        // 3. Cached token with wrong nonce -> SocialRetry, zero API calls (§4.1)
        gateway.nextAction = { makeJwt("""{"sub":"g1","nonce":"stale-nonce"}""") }
        assertEquals(AuthMessage.SocialRetry, coord.signInWithGoogle(null))
        assertEquals(0, api.idTokenCalls)

        // 4. Matching nonce -> sets session & saves lastMethod = GOOGLE
        gateway.nextAction = { hashed -> makeJwt("""{"sub":"g1","nonce":"$hashed"}""") }
        assertNull(coord.signInWithGoogle(null))
        assertEquals(1, api.idTokenCalls)
        assertEquals("u-google", auth.userId)
        assertEquals(LoginMethod.GOOGLE, lastStore.get())

        // 5. Logout keeps lastMethod, clears Credential Manager
        coord.onSignOut()
        assertEquals(1, gateway.clearCount)
        assertEquals(LoginMethod.GOOGLE, lastStore.get())

        // 6. Account deletion clears both Credential Manager and lastMethod
        coord.onAccountDeleted()
        assertEquals(2, gateway.clearCount)
        assertNull(lastStore.get())

        // 7. Error mapping checks
        assertEquals(AuthMessage.AccountBanned, AuthErrors.social(ApiException(ErrorKind.Unauthorized, 403, "user_banned")))
        assertEquals(AuthMessage.ProviderDisabled, AuthErrors.social(ApiException(ErrorKind.Client, 400, "Unsupported provider")))
        assertEquals(AuthMessage.RateLimit, AuthErrors.social(ApiException(ErrorKind.RateLimit, 429, "too many")))
        assertEquals(AuthMessage.Offline, AuthErrors.social(ApiException(ErrorKind.Network, 0, "down")))
        assertFalse(SocialAuthConfig.isGoogleConfigured("[DA COMPLETARE]"))
        assertTrue(SocialAuthConfig.isGoogleConfigured("12345.apps.googleusercontent.com"))
    }

    @Test
    fun androidManifestHasOnlyTheAppleAuthCallback() {
        // Decisione di Matteo (15/12): «Continua con Apple» anche su Android, con ritorno dal browser su bucktrail://auth-callback.
        // Google resta nativo (Credential Manager): nessun altro ritorno web ammesso.
        val manifest = File("src/main/AndroidManifest.xml").readText()
        assertEquals(1, Regex("auth-callback").findAll(manifest).count() - Regex("<!--[^>]*auth-callback[^>]*-->").findAll(manifest).count())
        assertFalse("nessun ritorno web per Google", manifest.contains("google-callback"))
    }
}
