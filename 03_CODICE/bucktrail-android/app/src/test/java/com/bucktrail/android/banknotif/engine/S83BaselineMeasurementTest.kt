package com.bucktrail.android.banknotif.engine

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.ZoneId

class S83BaselineMeasurementTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun repoRoot(): File {
        val userDir = requireNotNull(System.getProperty("user.dir"))
        var directory = File(userDir).canonicalFile
        repeat(8) {
            if (File(directory, "MoneyTrackerTests/Fixtures/s83f0-baseline-v1.json").isFile) {
                return directory
            }
            directory = directory.parentFile ?: error("Repository root not found")
        }
        error("Repository root not found from $userDir")
    }

    private fun fixtureBytes(): ByteArray =
        requireNotNull(javaClass.classLoader?.getResourceAsStream("s83f0-baseline-v1.json")) {
            "Missing s83f0-baseline-v1.json"
        }.use { it.readBytes() }

    private fun loadProfiles(): List<BankProfile> {
        val file = listOf(
            File("src/main/assets/bank-profiles-v1.json"),
            File("app/src/main/assets/bank-profiles-v1.json")
        ).first { it.exists() }
        return BankProfilesLoader.parseJson(file.readText())
    }

    private fun comparison(expected: String, actual: String?, contains: Boolean = false): JsonObject {
        val matches = if (contains) actual?.contains(expected, ignoreCase = true) == true else actual == expected
        return buildJsonObject {
            put("expected", JsonPrimitive(expected))
            put("actual", JsonPrimitive(actual ?: "<missing>"))
            put("status", JsonPrimitive(if (actual == null) "missing" else if (matches) "correct" else "wrong"))
        }
    }

    @Test
    fun iosAndAndroidMeasurementFixtureBytesAreIdentical() {
        val android = fixtureBytes()
        val ios = File(repoRoot(), "MoneyTrackerTests/Fixtures/s83f0-baseline-v1.json").readBytes()
        assertArrayEquals(ios, android)
    }

    @Test
    fun measureCurrentParserWithoutAssertingBaselineAccuracy() {
        val corpus = json.parseToJsonElement(fixtureBytes().decodeToString()).jsonObject
        val samples = corpus["samples"]!!.jsonArray
        assertEquals(27, samples.size)
        assertEquals(19, samples.count { it.jsonObject["group"]!!.jsonPrimitive.content == "movement" })
        assertEquals(8, samples.count { it.jsonObject["group"]!!.jsonPrimitive.content == "negative" })
        val profiles = loadProfiles()

        for (element in samples) {
            val sample = element.jsonObject
            val id = sample["id"]!!.jsonPrimitive.content
            val envelope = NotificationEnvelope(
                channel = NotificationChannel.fromWire(sample["channel"]!!.jsonPrimitive.content),
                sourceId = sample["sourceId"]!!.jsonPrimitive.content,
                sourceLabel = sample["sourceLabel"]!!.jsonPrimitive.content,
                title = sample["title"]!!.jsonPrimitive.content,
                subtitle = sample["subtitle"]!!.jsonPrimitive.content,
                body = sample["body"]!!.jsonPrimitive.content,
                postedAtEpochSeconds = sample["postedAtEpochSeconds"]!!.jsonPrimitive.long
            )
            val result = BankNotificationEngine.parse(
                envelope = envelope,
                profiles = profiles,
                appCurrency = "EUR",
                zone = ZoneId.of("UTC")
            )
            val merchant = result.cleanedMerchant ?: result.displayName.takeIf { it.isNotEmpty() }
            val expected = sample["expected"]?.jsonObject
            val comparisons = buildJsonObject {
                expected?.forEach { (field, value) ->
                    val expectedValue = value.jsonPrimitive.content
                    when (field) {
                        "outcome" -> put(field, comparison(expectedValue, result.outcome.wireName))
                        "amountCents" -> put(field, comparison(expectedValue, result.amount?.cents?.toString()))
                        "currency" -> put(field, comparison(expectedValue, result.amount?.currency))
                        "direction" -> put(field, comparison(expectedValue, result.direction.wireName))
                        "kind" -> put(field, comparison(expectedValue, result.kind.wireName))
                        "last4" -> put(field, comparison(expectedValue, result.last4))
                        "merchantContains" -> put(field, comparison(expectedValue, merchant, contains = true))
                    }
                }
            }
            val requiredFields = sample["requiredFields"]!!.jsonArray.map { it.jsonPrimitive.content }
            val actualFields = mapOf(
                "amount" to (result.amount != null),
                "currency" to (result.amount?.currency?.isNotEmpty() == true),
                "direction" to (result.direction != MovementDirection.UNKNOWN),
                "last4" to (result.last4?.isNotEmpty() == true),
                "merchant" to (merchant?.isNotEmpty() == true)
            )
            val complete = sample["group"]!!.jsonPrimitive.content == "movement" &&
                result.outcome == ParseOutcome.DRAFT &&
                requiredFields.all { actualFields[it] == true }
            val record = buildJsonObject {
                    put("platform", JsonPrimitive("Android"))
                    put("id", JsonPrimitive(id))
                    put("outcome", JsonPrimitive(result.outcome.wireName))
                put("amountCents", result.amount?.cents?.let { JsonPrimitive(it) } ?: JsonNull)
                put("currency", result.amount?.currency?.let { JsonPrimitive(it) } ?: JsonNull)
                    put("direction", JsonPrimitive(result.direction.wireName))
                    put("kind", JsonPrimitive(result.kind.wireName))
                put("last4", result.last4?.let { JsonPrimitive(it) } ?: JsonNull)
                put("merchant", merchant?.let { JsonPrimitive(it) } ?: JsonNull)
                    put("completeDraft", JsonPrimitive(complete))
                put("fieldComparisons", comparisons)
            }
            println("S83F0_RESULT $record")
        }
    }
}
