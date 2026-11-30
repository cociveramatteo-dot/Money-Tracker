package com.bucktrail.android.sync.e2e

import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.sync.SyncMapper
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.JsonUnquotedLiteral
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.util.UUID

/**
 * Vettori E2E condivisi delle spese divise (S-80f), blocco additivo `split_rows` di `e2e-vectors-v1.json`.
 * Il blocco storico `rows` (5 tabelle) resta com'era: i test golden iOS e Android continuano a leggerlo.
 */
class SplitVectorsTest {
    private val owner = "abcdefab-cdef-4abc-8def-abcdefabcdef"
    private val key = ByteArray(32) { (0xA0 + it).toByte() }

    @Test
    fun androidRowsMatchSharedSplitVectors() {
        val cases = fixture()["cases"]!!.jsonArray.associate { it.jsonObject.text("kind") to it.jsonObject }
        for (sample in SplitVectorSamples.cases) {
            val expected = cases.getValue(sample.kind.wire)["android"]!!.jsonObject
            assertEquals(sample.kind.wire, expected.text("plaintext"), SplitVectorSamples.androidRow(sample.kind, owner).toString())
        }
    }

    @Test
    fun bothClientsDecodeSplitVaultRowsWithoutReencodingParticipants() = runBlocking {
        val fixture = fixture()
        assertEquals(owner, fixture.text("user_id"))
        assertEquals(key.joinToString("") { "%02x".format(it) }, fixture.text("key_hex"))
        val cases = fixture["cases"]!!.jsonArray.map { it.jsonObject }
        assertEquals(VaultKind.entries.filter { it.isSplit }.map { it.wire }.sorted(), cases.map { it.text("kind")!! }.sorted())
        val backend = FakeVaultSupabase()
        val vault = VaultSupabaseApi(backend, backend, key, owner)
        val nonces = mutableSetOf<String>()
        for (sample in cases) {
            val kind = VaultKind.entries.single { it.wire == sample.text("kind") }
            val id = checkNotNull(sample.text("id"))
            val expected = sample["expected"]!!.jsonObject
            for (client in listOf("ios", "android")) {
                val label = "${kind.wire}/$client"
                val wire = sample[client]!!.jsonObject
                val sealed = checkNotNull(wire.text("sealed"))
                val nonce = checkNotNull(wire.text("nonce_hex"))
                nonces += nonce
                val aad = VaultCrypto.rowAAD(kind.wire, UUID.fromString(id), UUID.fromString(owner))
                assertArrayEquals(label, nonce.chunked(2).map { it.toInt(16).toByte() }.toByteArray(),
                    VaultCrypto.decodeBase64URL(sealed.removePrefix("bt1.")).copyOf(12))
                assertEquals(label, wire.text("plaintext"), VaultCrypto.open(sealed, key, aad).decodeToString())
                backend.records[id] = JsonObject(mapOf("id" to JsonPrimitive(id), "user_id" to JsonPrimitive(owner),
                    "kind" to JsonPrimitive(kind.wire), "key_id" to JsonPrimitive(VaultCrypto.keyId(key)),
                    "payload" to JsonPrimitive(sealed)))
                val row = vault.selectAll(kind.table, owner, "fake-token").single()
                val reencoded = when (kind) {
                    VaultKind.Split -> {
                        val split = SyncMapper.split(row)
                        // Il testo dei partecipanti scritto da iOS arriva intatto (mai ricodificato).
                        assertEquals(label, expected.text("participants"), split.participantsJson)
                        SyncMapper.splitRow(split, owner)
                    }
                    VaultKind.SplitPayment -> SyncMapper.splitPaymentRow(SyncMapper.splitPayment(row), owner)
                    else -> error("unexpected kind")
                }
                assertEquals(label, expected, SplitVectorSamples.normalize(reencoded))
                // Anche il testo cifrato dall'altro client, rinormalizzato, è identico.
                assertEquals(label, expected, SplitVectorSamples.normalize(Json.parseToJsonElement(wire.text("plaintext")!!).jsonObject))
            }
        }
        assertEquals(4, nonces.size)
    }

    private fun fixture(): JsonObject {
        val path = checkNotNull(System.getProperty("e2eVectors"))
        return Json.parseToJsonElement(File(path).readText()).jsonObject["split_rows"]!!.jsonObject
    }
}

internal object SplitVectorSamples {
    const val NOTE = "S-80f: spese divise (kind split, split_payment), additivo: il blocco rows storico resta a 5 tabelle. " +
        "Il plaintext ios e' ricostruito dal formato di SBSplit/SBSplitPayment + VaultJSON (chiavi ordinate, UUID maiuscoli, " +
        "date ISO con millisecondi, Decimal numerico, null espliciti): da confermare con un test iOS. participants e' lo stesso " +
        "testo (scritto da iOS) per i due client: Android lo inoltra senza ricodificarlo."

    class Case(val kind: VaultKind, val id: String, val expected: JsonObject, val iosPlaintext: String)

    private fun id(index: Int) = "76543210-abcd-4ef0-8123-abcdef00000$index"
    private const val OWNER = "abcdefab-cdef-4abc-8def-abcdefabcdef"
    private const val PARTICIPANT = "0b7e5b0c-1a2b-4c3d-8e9f-001122334455"
    private const val CREATED = 1_700_000_000_125L
    private const val ARCHIVED = 1_700_200_000_500L
    private const val PAID = 1_700_123_456_789L

    /** Testo dell'encoder iOS (`SplitParticipantCodec.encode`): UUID maiuscoli, `owed` "26.6", date senza frazioni. */
    const val IOS_PARTICIPANTS = """[{"id":"0B7E5B0C-1A2B-4C3D-8E9F-001122334455","name":"Marco 🍕","order":0,"owed":"26.6"},""" +
        """{"id":"0B7E5B0C-1A2B-4C3D-8E9F-001122334466","name":"","order":1,"owed":"53.4","settledAt":"2023-11-20T10:00:00Z"}]"""

    val split = SplitEntity(
        id = id(6), expenseTransactionId = id(2), direction = "credit", schemaVersion = 1, mode = "custom", includeMe = false,
        participantsJson = IOS_PARTICIPANTS, archivedAt = ARCHIVED, ruleId = null, createdAt = CREATED,
    )
    val payment = SplitPaymentEntity(
        id = id(7), splitId = id(6), participantId = PARTICIPANT, kind = "money", amount = "26.60",
        transactionId = id(8), date = PAID, createdAt = CREATED,
    )

    fun androidRow(kind: VaultKind, owner: String): JsonObject = when (kind) {
        VaultKind.Split -> SyncMapper.splitRow(split, owner)
        VaultKind.SplitPayment -> SyncMapper.splitPaymentRow(payment, owner)
        else -> error("unexpected kind")
    }

    @OptIn(ExperimentalSerializationApi::class)
    private fun ios(vararg fields: Pair<String, JsonElement>) = JsonObject(sortedMapOf(*fields)).toString()

    private fun up(value: String) = JsonPrimitive(value.uppercase())

    @OptIn(ExperimentalSerializationApi::class)
    val cases = listOf(
        Case(VaultKind.Split, id(6), JsonObject(linkedMapOf(
            "id" to JsonPrimitive(id(6)), "user_id" to JsonPrimitive(OWNER), "expense_transaction_id" to JsonPrimitive(id(2)),
            "direction" to JsonPrimitive("credit"), "schema_version" to JsonPrimitive(1), "mode" to JsonPrimitive("custom"),
            "include_me" to JsonPrimitive(false), "participants" to JsonPrimitive(IOS_PARTICIPANTS),
            "archived_at" to JsonPrimitive(ARCHIVED), "rule_id" to JsonNull, "created_at" to JsonPrimitive(CREATED),
        )), ios(
            "id" to up(id(6)), "user_id" to up(OWNER), "expense_transaction_id" to up(id(2)),
            "direction" to JsonPrimitive("credit"), "schema_version" to JsonPrimitive(1), "mode" to JsonPrimitive("custom"),
            "include_me" to JsonPrimitive(false), "participants" to JsonPrimitive(IOS_PARTICIPANTS),
            "archived_at" to JsonPrimitive(SyncMapper.iso(ARCHIVED)), "rule_id" to JsonNull,
            "created_at" to JsonPrimitive(SyncMapper.iso(CREATED)),
        )),
        Case(VaultKind.SplitPayment, id(7), JsonObject(linkedMapOf(
            "id" to JsonPrimitive(id(7)), "user_id" to JsonPrimitive(OWNER), "split_id" to JsonPrimitive(id(6)),
            "participant_id" to JsonPrimitive(PARTICIPANT), "kind" to JsonPrimitive("money"), "amount" to JsonPrimitive("26.6"),
            "transaction_id" to JsonPrimitive(id(8)), "date" to JsonPrimitive(PAID), "created_at" to JsonPrimitive(CREATED),
        )), ios(
            "id" to up(id(7)), "user_id" to up(OWNER), "split_id" to up(id(6)), "participant_id" to up(PARTICIPANT),
            "kind" to JsonPrimitive("money"), "amount" to JsonUnquotedLiteral("26.6"), "transaction_id" to up(id(8)),
            "date" to JsonPrimitive(SyncMapper.iso(PAID)), "created_at" to JsonPrimitive(SyncMapper.iso(CREATED)),
        )),
    )

    private val uuids = setOf("id", "user_id", "expense_transaction_id", "rule_id", "split_id", "participant_id", "transaction_id")
    private val dates = setOf("created_at", "date", "archived_at")

    /** Stessa normalizzazione di `RowInteropTest`, estesa ai campi nuovi; l'ordine dei campi è quello di `expected`. */
    fun normalize(row: JsonObject): JsonObject {
        val order = cases.first { it.kind.wire == (if ("split_id" in row) "split_payment" else "split") }.expected.keys
        return JsonObject(order.associateWith { field ->
            val value = row[field] ?: JsonNull
            if (value == JsonNull) return@associateWith JsonNull
            val primitive = value as JsonPrimitive
            when (field) {
                in uuids -> JsonPrimitive(primitive.content.lowercase())
                "amount" -> JsonPrimitive(BigDecimal(primitive.content).stripTrailingZeros().toPlainString())
                in dates -> JsonPrimitive(SyncMapper.parseDate(primitive.content))
                else -> primitive
            }
        })
    }
}
