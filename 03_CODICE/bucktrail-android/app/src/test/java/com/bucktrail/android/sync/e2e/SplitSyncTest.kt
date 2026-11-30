package com.bucktrail.android.sync.e2e

import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.sync.A1
import com.bucktrail.android.sync.ApiException
import com.bucktrail.android.sync.AuthManager
import com.bucktrail.android.sync.ErrorKind
import com.bucktrail.android.sync.FixedAuth
import com.bucktrail.android.sync.LocalStore
import com.bucktrail.android.sync.MemorySyncState
import com.bucktrail.android.sync.PullOutcome
import com.bucktrail.android.sync.Snapshot
import com.bucktrail.android.sync.SupabaseApi
import com.bucktrail.android.sync.SyncEngine
import com.bucktrail.android.sync.SyncMapper
import com.bucktrail.android.sync.SyncPlan
import com.bucktrail.android.sync.SyncService
import com.bucktrail.android.sync.T1
import com.bucktrail.android.sync.USER
import com.bucktrail.android.sync.account
import com.bucktrail.android.sync.tx
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.JsonUnquotedLiteral
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.math.RoundingMode
import java.nio.file.Files
import java.util.UUID
import kotlin.coroutines.CoroutineContext

/**
 * Sync Android delle spese divise (S-80f), equivalente a `SplitSyncTests` iOS: incassi paralleli, cancellazione incrociata con
 * incasso orfano, tabella mancante (A15) con base dimenticata, vault (attivazione/disattivazione), due pull di fila (I8),
 * caso 51 con due dispositivi in E2E, incasso che arriva prima del suo split, participantsJson scritto da iOS mai ricodificato.
 */
class SplitSyncTest {
    // ---- casi 34, 36: due dispositivi, sync in chiaro ------------------------------------------------------------------

    @Test
    fun parallelPaymentsFromTwoDevicesAreBothKept() = runBlocking {
        val server = SplitServer()
        val a = Device(server, start())
        a.sync()
        val b = Device(server)
        b.sync()
        assertEquals(listOf(S1), b.store.snap.splits.map { it.id })

        // Due incassi registrati offline sui due telefoni (caso 34): righe distinte, entrambe tenute.
        a.add(payment(P1, S1, "10.00"), income(I1))
        b.add(payment(P2, S1, "15.00"), income(I2))
        a.sync(); b.sync(); a.sync()

        for (device in listOf(a, b)) {
            assertEquals(setOf(P1, P2), device.store.snap.splitPayments.map { it.id }.toSet())
            assertEquals(listOf(S1), device.store.snap.splits.map { it.id })
            val result = checkNotNull(device.index().result(UUID.fromString(S1)))
            assertNotNull(result)
        }
        assertEquals(2, server.base.plain.rows("mt_split_payments").size)
    }

    /** S-80s: gli incassi non cambiano mai: ogni sync manda solo quelli che mancano al server. */
    @Test
    fun paymentsAreUploadedOnlyOnce() = runBlocking {
        val server = SplitServer()
        val a = Device(server, start())
        a.add(payment(P1, S1, "10.00"), income(I1))
        a.sync()
        assertEquals(1, server.upsertedRows["mt_split_payments"])
        a.sync(); a.sync()
        assertEquals(1, server.upsertedRows["mt_split_payments"])

        val b = Device(server)
        b.add(payment(P2, S1, "15.00"), income(I2))
        b.sync()
        assertEquals(2, server.upsertedRows["mt_split_payments"])
        a.sync()
        assertEquals(setOf(P1, P2), a.store.snap.splitPayments.map { it.id }.toSet())
        assertEquals(2, server.base.plain.rows("mt_split_payments").size)
    }

    @Test
    fun crossDeletionLeavesTheOfflinePaymentAsHarmlessOrphan() = runBlocking {
        val server = SplitServer()
        val a = Device(server, start(payments = listOf(payment(P1, S1, "10.00")), incomes = listOf(income(I1))))
        a.sync()
        val b = Device(server)
        b.sync()

        // A elimina la spesa (A9: split e incassi eliminati, il rimborso resta entrata); B incassa offline (caso 36).
        a.store.snap = a.store.snap.copy(
            transactions = a.store.snap.transactions.filter { it.id != T1 }, splits = emptyList(), splitPayments = emptyList(),
        )
        b.add(payment(P2, S1, "15.00"), income(I2))
        a.sync(); b.sync(); a.sync()

        for (device in listOf(a, b)) {
            val snap = device.store.snap
            assertTrue(snap.splits.isEmpty())
            assertEquals(listOf(P2), snap.splitPayments.map { it.id })
            assertTrue(snap.transactions.any { it.id == I2 })
            assertTrue(snap.transactions.none { it.id == T1 })
            // L'incasso orfano è ignorato dai conti, nessun crash.
            assertFalse(device.index().isReimbursement(UUID.fromString(I2)))
        }
        assertTrue(server.base.plain.rows("mt_splits").isEmpty())
        assertEquals(1, server.base.plain.rows("mt_split_payments").size)
    }

    // ---- A15: server senza tabelle nuove ---------------------------------------------------------------------------------

    @Test
    fun missingTablesAreSkippedAndTheirBaseIsForgotten() = runBlocking {
        val server = SplitServer().apply { noSplits = true }
        val a = Device(server, start(payments = listOf(payment(P1, S1, "10.00"))))
        a.sync()
        // Il resto è sincronizzato, le spese divise restano solo in locale e senza base.
        assertEquals(1, server.base.plain.rows("mt_transactions").size)
        assertSplitsIntact(a)
        assertNull(a.state.baseline?.tables?.get("split"))
        assertNull(a.state.baseline?.tables?.get("split_payment"))

        // Lo script viene eseguito: tabelle vuote. Senza base il pull non cancella nulla e il push carica.
        server.noSplits = false
        a.sync()
        assertSplitsIntact(a)
        assertEquals(1, server.base.plain.rows("mt_splits").size)
        assertEquals(setOf(S1), a.state.baseline?.tables?.get("split"))

        // Ritorno A.3 (tabelle tolte) e poi script rieseguito (tabelle vuote): la base vecchia non deve cancellare il locale.
        server.noSplits = true
        a.sync()
        assertNull(a.state.baseline?.tables?.get("split"))
        server.base.plain.tables.remove("mt_splits"); server.base.plain.tables.remove("mt_split_payments")
        server.noSplits = false
        assertEquals(PullOutcome.Done, a.engine.pull())
        assertSplitsIntact(a)
        assertTrue(a.engine.push())
        assertEquals(1, server.base.plain.rows("mt_splits").size)
        assertEquals(1, server.base.plain.rows("mt_split_payments").size)
    }

    // ---- participantsJson scritto da iOS, I8 -----------------------------------------------------------------------------

    @Test
    fun iosParticipantsJsonIsReadAndSentBackWithoutReencoding() = runBlocking {
        val server = SplitServer()
        server.base.plain.put("mt_accounts", SyncMapper.accountRow(account(A1), USER))
        server.base.plain.put("mt_transactions", SyncMapper.transactionRow(expense(), USER))
        server.base.plain.put("mt_splits", iosSplitRow())
        server.base.plain.put("mt_split_payments", iosPaymentRow())
        val b = Device(server)
        b.sync()

        val split = b.store.snap.splits.single()
        assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, split.participantsJson)
        assertEquals(2, SplitParticipantCodec.decode(split.participantsJson)?.size)
        assertEquals(0, BigDecimal("26.6").compareTo(BigDecimal(b.store.snap.splitPayments.single().amount)))

        // Il push (upsert completo) rimanda lo stesso testo byte per byte.
        assertTrue(b.engine.push())
        assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, server.base.plain.rows("mt_splits").single().text("participants"))

        // I8: due pull di fila senza cambi non scrivono nulla.
        val applied = b.store.applyCount
        assertEquals(PullOutcome.Done, b.engine.pull())
        assertEquals(PullOutcome.Done, b.engine.pull())
        assertEquals(applied, b.store.applyCount)
    }

    @Test
    fun equivalentAmountTextFromTheServerIsNotRewritten() = runBlocking {
        val server = SplitServer()
        // In locale "26.6", il server (numeric(15,2)) risponde 26.60: stesso importo, nessuna scrittura (I8).
        val a = Device(server, start(payments = listOf(payment(P1, S1, "26.6"))))
        a.sync()
        val applied = a.store.applyCount
        assertEquals(PullOutcome.Done, a.engine.pull())
        assertEquals(PullOutcome.Done, a.engine.pull())
        assertEquals(applied, a.store.applyCount)
        assertEquals("26.6", a.store.snap.splitPayments.single().amount)
    }

    // ---- caso 37 e caso 51, anche in E2E ----------------------------------------------------------------------------------

    @Test
    fun paymentArrivingBeforeItsSplitIsKeptAndLightsUpLater() = runBlocking {
        for (encrypted in listOf(false, true)) {
            val server = SplitServer()
            val dek = VaultCrypto.randomBytes(32)
            fun api(): SupabaseApi = if (encrypted) VaultSupabaseApi(server, server, dek, USER) else server
            val a = Device(api(), start(payments = listOf(payment(P1, S1, "10.00")), incomes = listOf(income(I1))))
            // Il telefono A carica solo conto, movimenti e incasso: lo split arriva dopo (A10).
            val withoutSplit = a.store.snap.copy(splits = emptyList())
            val full = a.store.snap
            a.store.snap = withoutSplit
            a.sync()
            val b = Device(api())
            b.sync()
            assertEquals(listOf(P1), b.store.snap.splitPayments.map { it.id })
            assertTrue(b.store.snap.splits.isEmpty())
            assertFalse("$encrypted", b.index().isReimbursement(UUID.fromString(I1)))

            a.store.snap = full
            a.sync(); b.sync()
            assertEquals(listOf(S1), b.store.snap.splits.map { it.id })
            assertTrue("$encrypted", b.index().isReimbursement(UUID.fromString(I1)))
        }
    }

    @Test
    fun case51TwoSplitsOnTheSameExpenseFromTwoEncryptedDevices() = runBlocking {
        val server = SplitServer()
        val dek = VaultCrypto.randomBytes(32)
        val a = Device(VaultSupabaseApi(server, server, dek, USER), start(splits = emptyList()))
        a.sync()
        val b = Device(VaultSupabaseApi(server, server, dek, USER))
        b.sync()

        // Entrambi dividono la stessa spesa offline: vince lo split più vecchio, l'altro resta (mai cancellato dalla push).
        a.add(split(S1, createdAt = 1_000))
        b.add(split(S2, createdAt = 2_000))
        a.sync(); b.sync(); a.sync()

        for (device in listOf(a, b)) {
            assertEquals(setOf(S1, S2), device.store.snap.splits.map { it.id }.toSet())
            val index = device.index()
            assertTrue(index.hasDuplicateSplits(UUID.fromString(T1)))
            assertEquals(UUID.fromString(S1), index.primarySplitIdByExpenseId[UUID.fromString(T1)])
        }
        assertEquals(2, server.base.records.values.count { it.text("kind") == "split" })
        assertTrue(server.base.plain.rows("mt_splits").isEmpty())
    }

    @Test
    fun encryptedPushToAVaultWithoutTheNewKindsSkipsThemAndForgetsTheBase() = runBlocking {
        val server = SplitServer().apply { noSplits = true }
        val a = Device(VaultSupabaseApi(server, server, VaultCrypto.randomBytes(32), USER), start(payments = listOf(payment(P1, S1, "10.00"))))
        a.sync()
        assertSplitsIntact(a)
        assertEquals(0, server.base.records.values.count { it.text("kind") in setOf("split", "split_payment") })
        assertEquals(1, server.base.records.values.count { it.text("kind") == "transaction" })
        // Il vault filtrato per kind risponde vuoto (non 404): la base resta vuota, quindi non può cancellare nulla.
        assertTrue(a.state.baseline?.tables?.get("split").orEmpty().isEmpty())
        a.sync()
        assertSplitsIntact(a)
        // Script eseguito: il kind viene accettato e le righe locali salgono.
        server.noSplits = false
        a.sync()
        assertSplitsIntact(a)
        assertEquals(1, server.base.records.values.count { it.text("kind") == "split" })
        assertEquals(1, server.base.records.values.count { it.text("kind") == "split_payment" })
    }

    // ---- S-80f1: 23514 «non disponibile» solo nel vault -----------------------------------------------------------------

    @Test
    fun plainCheckViolationFailsTheSyncAndKeepsTheBase() = runBlocking {
        val server = SplitServer()
        val a = Device(server, start())
        a.sync()
        assertEquals(setOf(S1), a.state.baseline?.tables?.get("split"))

        // Riga fuori limite in chiaro (23514): errore normale, la tabella non si salta e la base resta.
        a.add(split(S2, createdAt = 2_000))
        server.plainSplitRowRejected = true
        assertFalse(a.engine.push())
        assertEquals(setOf(S1), a.state.baseline?.tables?.get("split"))
        assertEquals(1, server.base.plain.rows("mt_splits").size)

        server.plainSplitRowRejected = false
        a.sync()
        assertEquals(setOf(S1, S2), a.state.baseline?.tables?.get("split"))
        assertEquals(2, server.base.plain.rows("mt_splits").size)
    }

    @Test
    fun checkViolationIsUnavailableOnlyWhenTheVaultRejectsTheKind() = runBlocking {
        val plain = ApiException(ErrorKind.Client, 400, "violates check constraint", "23514")
        assertFalse(VaultKind.Split.isUnavailable(plain))
        assertFalse(VaultKind.SplitPayment.isUnavailable(plain))

        val server = SplitServer().apply { noSplits = true }
        val vault = VaultSupabaseApi(server, server, VaultCrypto.randomBytes(32), USER)
        val error = runCatching { vault.upsert("mt_splits", listOf(SyncMapper.splitRow(split(S1), USER)), "token") }.exceptionOrNull()
        assertTrue("$error", error != null && VaultKind.Split.isUnavailable(error))
        assertFalse(VaultKind.Transaction.isUnavailable(error!!))
    }

    // ---- casi 33 e 35, caso 42 (gemelli di SplitSyncTests iOS) -----------------------------------------------------------

    @Test
    fun parallelSplitEditsLastWinsAndPaymentsSurvive() = runBlocking {
        for (encrypted in listOf(false, true)) {
            val server = SplitServer()
            val dek = VaultCrypto.randomBytes(32)
            fun api(): SupabaseApi = if (encrypted) VaultSupabaseApi(server, server, dek, USER) else server
            val a = Device(api(), start(payments = listOf(payment(P1, S1, "10.00"))))
            a.sync()
            val b = Device(api())
            b.sync()

            // Due telefoni cambiano le persone in parallelo: vince l'ultimo che sincronizza (riga intera).
            fun Device.setParticipants(json: String) {
                store.snap = store.snap.copy(splits = store.snap.splits.map { it.copy(participantsJson = json) })
            }
            a.setParticipants("""[{"id":"$PARTICIPANT","name":"Anna","order":0}]""")
            val winner = """[{"id":"$PARTICIPANT","name":"Luca","order":0},""" +
                """{"id":"0b7e5b0c-1a2b-4c3d-8e9f-001122334466","name":"Sara","order":1}]"""
            b.setParticipants(winner)
            assertTrue(a.engine.push())
            assertTrue(b.engine.push())
            assertEquals(PullOutcome.Done, a.engine.pull())
            assertEquals(PullOutcome.Done, b.engine.pull())

            val rows = api().selectAll("mt_splits", USER, "token", "*")
            assertEquals("$encrypted", listOf(winner), rows.map { it.text("participants") })
            for (device in listOf(a, b)) {
                assertEquals("$encrypted", listOf(winner), device.store.snap.splits.map { it.participantsJson })
                assertEquals("$encrypted", listOf(P1), device.store.snap.splitPayments.map { it.id })
            }
        }
    }

    @Test
    fun futureSchemaSplitTravelsUntouched() = runBlocking {
        for (encrypted in listOf(false, true)) {
            val server = SplitServer()
            val dek = VaultCrypto.randomBytes(32)
            fun api(): SupabaseApi = if (encrypted) VaultSupabaseApi(server, server, dek, USER) else server
            val json = """{"v":2,"people":[{"who":"Marco","debt":"12.00"}]}"""
            val future = SplitEntity(
                id = S1, expenseTransactionId = UUID.randomUUID().toString(), direction = "debt", schemaVersion = 2,
                mode = "future-mode", participantsJson = json, createdAt = 1_790_000_000_000,
            )
            api().upsert("mt_splits", listOf(SyncMapper.splitRow(future, USER)), "token")

            val a = Device(api())
            assertEquals(PullOutcome.Done, a.engine.pull())
            val local = a.store.snap.splits.single()
            assertEquals("$encrypted", 2, local.schemaVersion)
            assertEquals("$encrypted", "debt", local.direction)
            assertEquals("$encrypted", json, local.participantsJson)

            a.sync()
            val rows = api().selectAll("mt_splits", USER, "token", "*")
            assertEquals("$encrypted", 1, rows.size)
            val row = rows.single()
            assertEquals("$encrypted", 2, row["schema_version"]?.let { (it as JsonPrimitive).content.toInt() })
            assertEquals("$encrypted", "debt", row.text("direction"))
            assertEquals("$encrypted", "future-mode", row.text("mode"))
            assertEquals("$encrypted", json, row.text("participants"))
        }
    }

    // ---- Protezione avanzata: migratore ---------------------------------------------------------------------------------

    @Test
    fun enableAndDisableCopySplitsAndPayments() = runBlocking {
        val server = SplitServer()
        ProtectedDevice(coroutineContext, server, server, start(payments = listOf(payment(P1, S1, "26.6")))).use { d ->
            val original = d.store.snap
            d.enable()
            assertEquals("active", server.base.keys[USER]?.text("state"))
            assertTrue(server.base.plain.rows("mt_splits").isEmpty())
            assertTrue(server.base.plain.rows("mt_split_payments").isEmpty())
            assertEquals(1, server.base.records.values.count { it.text("kind") == "split" })
            assertEquals(1, server.base.records.values.count { it.text("kind") == "split_payment" })
            assertEquals(1, server.lastCounts?.get("split"))
            assertEquals(1, server.lastCounts?.get("split_payment"))
            assertEquals(original.splits, d.store.snap.splits)

            d.disable()
            assertNull(server.base.keys[USER])
            assertTrue(server.base.records.isEmpty())
            assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, server.base.plain.rows("mt_splits").single().text("participants"))
            assertEquals(1, server.base.plain.rows("mt_split_payments").size)
            assertEquals(original.splits, d.store.snap.splits)
            assertEquals(original.splitPayments.map { it.id }, d.store.snap.splitPayments.map { it.id })
        }
    }

    @Test
    fun activationAlwaysSendsSplitCountsEvenAtZero() = runBlocking {
        val server = SplitServer()
        ProtectedDevice(coroutineContext, server, server, start(splits = emptyList())).use { d ->
            d.enable()
            assertEquals(0, server.lastCounts?.get("split"))
            assertEquals(0, server.lastCounts?.get("split_payment"))
        }
    }

    @Test
    fun activationWithSplitsOnAServerWithoutTablesFailsWithoutLosingData() = runBlocking {
        val server = SplitServer().apply { noSplits = true }
        ProtectedDevice(coroutineContext, server, server, start(payments = listOf(payment(P1, S1, "10.00")))).use { d ->
            val before = d.store.snap
            val failure = runCatching { d.enable() }.exceptionOrNull()
            assertNotNull("activation must fail", failure)
            assertTrue(server.base.keys[USER]?.text("state") != "active")
            assertEquals(before.splits, d.store.snap.splits)
            assertEquals(before.splitPayments, d.store.snap.splitPayments)
            assertEquals(before.transactions.size, server.base.plain.rows("mt_transactions").size)
            assertTrue(server.base.records.isEmpty())
        }
    }

    @Test
    fun activationWithoutSplitsStillWorksOnAServerWithoutTables() = runBlocking {
        val server = SplitServer().apply { noSplits = true }
        ProtectedDevice(coroutineContext, server, server, start(splits = emptyList())).use { d ->
            d.enable()
            assertEquals("active", server.base.keys[USER]?.text("state"))
            d.disable()
            assertNull(server.base.keys[USER])
            assertEquals(1, server.base.plain.rows("mt_transactions").size)
        }
    }

    @Test
    fun splitPendingIsAStateChangeAndOldBackupsReadAsEmpty() {
        assertTrue(ApiException(ErrorKind.Client, 400, "bt_e2e_split_pending", "P0001").e2eStateChanged())
        val old = JsonObject(listOf("account", "transaction", "budget", "goal", "rule").associateWith { kotlinx.serialization.json.JsonArray(emptyList()) })
        val rows = E2EVerifier.backupRows(old)
        assertTrue(rows.getValue(VaultKind.Split).isEmpty())
        assertTrue(rows.getValue(VaultKind.SplitPayment).isEmpty())
    }

    @Test
    fun mapperReadsSplitRowsLikePostgrestReturnsThem() {
        val split = SyncMapper.split(SplitServer.likePostgres("mt_splits", iosSplitRow()))
        assertEquals(S1, split.id)
        assertEquals(T1, split.expenseTransactionId)
        assertEquals(SplitVectorSamples.IOS_PARTICIPANTS, split.participantsJson)
        // Una colonna jsonb (mai usata, Q1) arriverebbe come array: il testo resta leggibile.
        val asJson = JsonObject(iosSplitRow() + ("participants" to kotlinx.serialization.json.Json.parseToJsonElement(SplitVectorSamples.IOS_PARTICIPANTS)))
        assertNotNull(SplitParticipantCodec.decode(SyncMapper.split(asJson).participantsJson))
        val payment = SyncMapper.splitPayment(SplitServer.likePostgres("mt_split_payments", iosPaymentRow()))
        assertEquals("26.60", payment.amount)
        assertEquals(PARTICIPANT, payment.participantId)
        // Importo assurdo: riga ignorata (SyncFormatException), mai un numero sbagliato.
        @OptIn(ExperimentalSerializationApi::class)
        val absurd = JsonObject(iosPaymentRow() + ("amount" to JsonUnquotedLiteral("1e20")))
        assertTrue(runCatching { SyncMapper.splitPayment(absurd) }.isFailure)
    }

    // ---- appoggi --------------------------------------------------------------------------------------------------------

    private fun assertSplitsIntact(device: Device) {
        assertEquals(listOf(S1), device.store.snap.splits.map { it.id })
        assertEquals(listOf(P1), device.store.snap.splitPayments.map { it.id })
    }

    internal class Device(api: SupabaseApi, snap: Snapshot = Snapshot(), auth: SyncEngine.AuthGateway = FixedAuth()) {
        val store = SplitStore(snap)
        val state = MemorySyncState().apply { lastUserId = auth.userId; syncedUserId = auth.userId }
        val engine = SyncEngine(api, store, state, auth)

        // Movimenti creati prima del primo scambio: come `syncOnLogin` con cloud vuoto, vanno caricati.
        init { state.markDirty(snap.transactions.map { it.id }, 1) }

        suspend fun sync() {
            assertTrue("push", engine.push())
            assertEquals(PullOutcome.Done, engine.pull())
        }

        fun add(vararg items: Any) {
            var s = store.snap
            for (item in items) s = when (item) {
                is SplitEntity -> s.copy(splits = s.splits + item)
                is SplitPaymentEntity -> s.copy(splitPayments = s.splitPayments + item)
                is TransactionEntity -> s.copy(transactions = s.transactions + item).also { state.markDirty(listOf(item.id), 1) }
                else -> error("unexpected item")
            }
            store.snap = s
        }

        fun index(): SplitIndex = SplitIndex.build(
            store.snap.splits.mapNotNull { it.toSnapshot() }, store.snap.splitPayments.mapNotNull { it.toSnapshot() },
            store.snap.transactions.mapNotNull { it.toSplitTxSnapshot() },
        )
    }

    internal class ProtectedDevice(
        context: CoroutineContext, remote: SupabaseApi, vault: VaultApi, original: Snapshot,
        session: com.bucktrail.android.sync.Session = e2eTestSession(USER),
    ) : AutoCloseable {
        val store = SplitStore(original)
        val state = MemorySyncState().apply { lastUserId = session.userId; syncedUserId = session.userId }
        private val secrets: MigrationSecrets = object : MigrationSecrets, E2ESecrets by MemoryE2ESecrets() {
            override fun clearMarker(userId: String) {
                val key = load(userId)
                clear(userId)
                if (key != null) save(userId, key.bytes)
            }
        }
        private val backup = Files.createTempDirectory("bucktrail-split-e2e").toFile()
        private val recovery = RecoveryKey.format(RecoveryKey.generate())
        private val auth = AuthManager(remote, E2ETestSession(session)).apply { bootstrap() }
        private lateinit var controller: E2EController
        private val engine = SyncEngine(remote, store, state, auth, onClear = { controller.clearLocalData(state.lastUserId) })
        private val scope = CoroutineScope(context + SupervisorJob())
        private val service: SyncService

        init {
            controller = E2EController(remote, vault, secrets, enabled = true, backupDirectory = backup)
            service = SyncService(scope, auth, engine, state, store, syncEnabled = { true }, sleep = { awaitCancellation() }, e2e = controller)
        }

        suspend fun enable() = service.withE2EMigrator { it.enable(PHRASE, recovery, recovery.substringAfterLast('-').lowercase()) }
        suspend fun disable() = service.withE2EMigrator { it.disable { true } }

        override fun close() {
            scope.cancel()
            backup.deleteRecursively()
        }
    }

    companion object {
        const val S1 = "dddddddd-0000-4000-8000-000000000001"
        const val S2 = "dddddddd-0000-4000-8000-000000000002"
        const val P1 = "eeeeeeee-0000-4000-8000-000000000001"
        const val P2 = "eeeeeeee-0000-4000-8000-000000000002"
        const val I1 = "ffffffff-0000-4000-8000-000000000001"
        const val I2 = "ffffffff-0000-4000-8000-000000000002"
        const val PARTICIPANT = "0b7e5b0c-1a2b-4c3d-8e9f-001122334455"

        fun expense() = tx(T1, A1, cents = 80_00)
        fun income(id: String) = tx(id, A1, cents = 10_00, name = "Rimborso").copy(type = "Entrata")
        fun split(id: String, createdAt: Long = 1_700_000_000_000) = SplitEntity(
            id = id, expenseTransactionId = T1, mode = "custom", includeMe = true,
            participantsJson = SplitVectorSamples.IOS_PARTICIPANTS, createdAt = createdAt,
        )
        fun payment(id: String, splitId: String, amount: String) = SplitPaymentEntity(
            id = id, splitId = splitId, participantId = PARTICIPANT, kind = "money", amount = amount,
            transactionId = when (id) { P1 -> I1; P2 -> I2; else -> null }, date = 1_763_000_000_000, createdAt = 1_763_000_000_000,
        )

        fun start(
            splits: List<SplitEntity> = listOf(split(S1)), payments: List<SplitPaymentEntity> = emptyList(),
            incomes: List<TransactionEntity> = emptyList(),
        ) = Snapshot(accounts = listOf(account(A1)), transactions = listOf(expense()) + incomes, splits = splits, splitPayments = payments)

        /** Riga come la scrive iOS (`SBSplit`): UUID maiuscoli, testo dei partecipanti del suo encoder. */
        fun iosSplitRow() = JsonObject(sortedMapOf(
            "id" to JsonPrimitive(S1.uppercase()), "user_id" to JsonPrimitive(USER.uppercase()),
            "expense_transaction_id" to JsonPrimitive(T1.uppercase()), "direction" to JsonPrimitive("credit"),
            "schema_version" to JsonPrimitive(1), "mode" to JsonPrimitive("custom"), "include_me" to JsonPrimitive(true),
            "participants" to JsonPrimitive(SplitVectorSamples.IOS_PARTICIPANTS), "archived_at" to JsonNull, "rule_id" to JsonNull,
            "created_at" to JsonPrimitive("2026-11-29T18:00:00.123Z"),
        ))

        @OptIn(ExperimentalSerializationApi::class)
        fun iosPaymentRow() = JsonObject(sortedMapOf(
            "id" to JsonPrimitive(P1.uppercase()), "user_id" to JsonPrimitive(USER.uppercase()),
            "split_id" to JsonPrimitive(S1.uppercase()), "participant_id" to JsonPrimitive(PARTICIPANT.uppercase()),
            "kind" to JsonPrimitive("money"), "amount" to JsonUnquotedLiteral("26.6"), "transaction_id" to JsonNull,
            "date" to JsonPrimitive("2026-11-29T18:05:00.000Z"), "created_at" to JsonPrimitive("2026-11-29T18:05:00.000Z"),
        ))
    }
}

/**
 * Server finto delle spese divise sopra `FakeVaultSupabase` (stesse regole di `fake-supabase.py` S-80d):
 * `noSplits` = script non eseguito (`FAKE_NO_SPLITS`): tabelle 404 `PGRST205`, vault con kind nuovi 400 `23514`.
 * In lettura le tabelle nuove si comportano come Postgres: UUID minuscoli, `amount` a 2 decimali, `participants` intatto.
 */
internal class SplitServer(val base: FakeVaultSupabase = FakeVaultSupabase()) : SupabaseApi by base, VaultApi by base {
    var noSplits = false
    /** S-80f1: le tabelle in chiaro rifiutano la riga con un vincolo violato (23514). */
    var plainSplitRowRejected = false
    var lastCounts: Map<String, Int>? = null
    /** S-80s: righe inviate per tabella, per misurare cosa rimanda ogni sync. */
    val upsertedRows = HashMap<String, Int>()

    private fun requireTable(table: String) {
        if (noSplits && table in TABLES) {
            throw ApiException(ErrorKind.Client, 404, "Could not find the table 'public.$table' in the schema cache", "PGRST205")
        }
    }

    override suspend fun selectAll(table: String, userId: String, token: String, columns: String): List<JsonObject> {
        requireTable(table)
        return base.selectAll(table, userId, token, columns).map { likePostgres(table, it) }
    }

    override suspend fun upsert(table: String, rows: List<JsonObject>, token: String) {
        requireTable(table)
        if (plainSplitRowRejected && table in TABLES) {
            throw ApiException(ErrorKind.Client, 400, "new row for relation \"$table\" violates check constraint", "23514")
        }
        upsertedRows[table] = (upsertedRows[table] ?: 0) + rows.size
        base.upsert(table, rows, token)
    }

    override suspend fun deleteIn(table: String, ids: List<String>, userId: String, token: String) {
        requireTable(table)
        base.deleteIn(table, ids, userId, token)
    }

    override suspend fun upsertVault(rows: List<JsonObject>, token: String) {
        if (noSplits && rows.any { it.text("kind") in setOf("split", "split_payment") }) {
            throw ApiException(ErrorKind.Client, 400,
                "new row for relation \"mt_vault\" violates check constraint \"mt_vault_kind_check\"", "23514")
        }
        base.upsertVault(rows, token)
    }

    override suspend fun activateE2e(row: JsonObject, generation: String, counts: Map<String, Int>, token: String) {
        lastCounts = counts
        base.activateE2e(row, generation, counts, token)
    }

    companion object {
        val TABLES = setOf("mt_splits", "mt_split_payments")
        private val UUIDS = setOf("expense_transaction_id", "split_id", "participant_id", "transaction_id", "rule_id")

        @OptIn(ExperimentalSerializationApi::class)
        fun likePostgres(table: String, row: JsonObject): JsonObject {
            if (table !in TABLES) return row
            return JsonObject(row.mapValues { (key, value) ->
                when {
                    value !is JsonPrimitive || value == JsonNull -> value
                    key in UUIDS || key == "id" || key == "user_id" -> JsonPrimitive(value.content.lowercase())
                    key == "amount" -> JsonUnquotedLiteral(BigDecimal(value.content).setScale(2, RoundingMode.HALF_UP).toPlainString())
                    else -> value
                }
            })
        }
    }
}

/** Database locale finto che conserva anche le spese divise (il `FakeLocalStore` storico ne ricostruisce solo 5 tabelle). */
internal class SplitStore(var snap: Snapshot = Snapshot()) : LocalStore {
    var applyCount = 0
    override suspend fun snapshot() = snap
    override suspend fun apply(plan: SyncPlan) {
        applyCount++
        fun <T> merge(list: List<T>, add: List<T>, del: List<String>, id: (T) -> String) =
            list.filter { id(it) !in del }.filter { x -> add.none { id(it) == id(x) } } + add
        val accounts = merge(snap.accounts, plan.accounts, plan.deleteAccountIds) { it.id }
        val alive = accounts.map { it.id }.toSet()
        snap = Snapshot(
            accounts,
            merge(snap.transactions, plan.transactions, plan.deleteTransactionIds) { it.id }.filter { it.accountId == null || it.accountId in alive },
            merge(snap.budgets, plan.budgets, plan.deleteBudgetIds) { it.id }.filter { it.accountId == null || it.accountId in alive },
            merge(snap.goals, plan.goals, plan.deleteGoalIds) { it.id },
            merge(snap.rules, plan.rules, plan.deleteRuleIds) { it.id },
            merge(snap.splits, plan.splits, plan.deleteSplitIds) { it.id },
            merge(snap.splitPayments, plan.splitPayments, plan.deleteSplitPaymentIds) { it.id },
        )
    }
    override suspend fun clear() { snap = Snapshot() }
}
