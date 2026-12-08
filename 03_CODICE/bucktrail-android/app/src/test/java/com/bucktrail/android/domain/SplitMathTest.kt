package com.bucktrail.android.domain

import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toSnapshot
import com.bucktrail.android.data.toSplitTxSnapshot
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.UUID

class SplitMathTest {
    private fun dec(s: String): BigDecimal = BigDecimal(s)
    private fun iso(s: String): Instant = Instant.parse(s)

    private fun assertDecEquals(expected: BigDecimal, actual: BigDecimal, msg: String = "") {
        assertTrue(
            "$msg: expected <${expected.toPlainString()}> but was <${actual.toPlainString()}>",
            expected.compareTo(actual) == 0,
        )
    }

    private fun assertDecEquals(expected: String, actual: BigDecimal, msg: String = "") =
        assertDecEquals(dec(expected), actual, msg)

    private fun isMultiple(value: BigDecimal, scale: Int): Boolean {
        val scaled = value.scaleByPowerOfTen(scale)
        val rounded = scaled.setScale(0, RoundingMode.HALF_UP)
        return scaled.compareTo(rounded) == 0
    }

    private fun JsonObject.strOrNull(key: String): String? {
        val el = this[key] ?: return null
        return if (el is JsonNull) null else el.jsonPrimitive.content
    }

    @Test fun currencyFractionDigitsMatchIosNumberFormatter() {
        val zeroDigitCurrencies = listOf(
            "ADP", "AFN", "ALL", "BIF", "BYR", "CLP", "COP", "DJF", "ESP", "GNF",
            "HUF", "IDR", "IQD", "IRR", "ISK", "ITL", "JPY", "KMF", "KPW", "KRW",
            "LAK", "LBP", "LUF", "MGA", "MGF", "MMK", "MRO", "PKR", "PYG", "RSD",
            "RWF", "SLL", "SOS", "STD", "SYP", "TMM", "TRL", "UGX", "UYI", "VND",
            "VUV", "XAF", "XOF", "XPF", "YER", "ZMK", "ZWD",
        )
        val threeDigitCurrencies = listOf("BHD", "JOD", "KWD", "LYD", "OMR", "TND")
        val fourDigitCurrencies = listOf("CLF", "UYW")
        val twoDigitSampleCurrencies = listOf(
            "AED", "ARS", "AUD", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EGP",
            "EUR", "GBP", "HKD", "ILS", "INR", "MXN", "MYR", "NOK", "NZD", "PHP",
            "PLN", "RON", "RUB", "SAR", "SEK", "SGD", "THB", "TRY", "TWD", "UAH",
            "USD", "ZAR", "XXX", "ZZZ",
        )

        for (code in zeroDigitCurrencies) {
            assertEquals(code, 0, SplitMath.fractionDigits(code))
            assertEquals(code.lowercase(), 0, SplitMath.fractionDigits(code.lowercase()))
        }
        for (code in threeDigitCurrencies) {
            assertEquals(code, 3, SplitMath.fractionDigits(code))
            assertEquals(code.lowercase(), 3, SplitMath.fractionDigits(code.lowercase()))
        }
        for (code in fourDigitCurrencies) {
            assertEquals(code, 4, SplitMath.fractionDigits(code))
            assertEquals(code.lowercase(), 4, SplitMath.fractionDigits(code.lowercase()))
        }
        for (code in twoDigitSampleCurrencies) {
            assertEquals(code, 2, SplitMath.fractionDigits(code))
            assertEquals(code.lowercase(), 2, SplitMath.fractionDigits(code.lowercase()))
        }
        assertDecEquals("1", SplitMath.minorUnit("IQD"))
        assertDecEquals("0.001", SplitMath.minorUnit("KWD"))
        assertDecEquals("0.0001", SplitMath.minorUnit("CLF"))
    }

    @Test fun personNamesUseLocaleIndependentCaseFolding() {
        val cases = mapOf(
            // ß / ẞ
            "Straße" to "strasse",
            "STRASSE" to "strasse",
            "STRAẞE" to "strasse",
            "ß" to "ss",
            "ẞ" to "ss",
            "groß" to "gross",
            "GROẞ" to "gross",
            // İ / I / ı / NFD I + U+0307
            "İpek" to "ipek",
            "I\u0307pek" to "ipek",
            "Ipek" to "ipek",
            "ıpek" to "ıpek",
            "İ" to "i",
            "i\u0307" to "i",
            // Greek sigma (Σ / σ / ς) + accents
            "ΟΣ" to "οσ",
            "ος" to "οσ",
            "οσ" to "οσ",
            "ς" to "σ",
            "ΟΔΟΣ" to "οδοσ",
            "οδός" to "οδοσ",
            "οδο\u0301ς" to "οδοσ",
            // Cyrillic & ligatures & Latin NFD vs NFC
            "ᲂ" to "ᲂ",
            "  Oﬃce\tCafé  " to "office cafe",
            "  Oﬃce\tCafe\u0301  " to "office cafe",
            "Müller" to "muller",
            "Mu\u0308ller" to "muller",
            "Niño" to "nino",
            "Nin\u0303o" to "nino",
            "Åsa" to "asa",
            "A\u030Asa" to "asa",
        )
        for ((name, expected) in cases) {
            assertEquals(name, expected, SplitIndex.normalizePersonName(name))
        }
    }

    @Test fun personNamesPreserveJapaneseVoicingMarks() {
        val kana = listOf(
            Triple("ば", "は", "\u3099"),
            Triple("ぱ", "は", "\u309A"),
            Triple("ガ", "カ", "\u3099"),
        )
        for ((voiced, base, mark) in kana) {
            assertEquals(voiced, SplitIndex.normalizePersonName(voiced))
            assertEquals(voiced, SplitIndex.normalizePersonName(base + mark))
            assertEquals(base, SplitIndex.normalizePersonName(base))
        }
    }

    @Test fun personNamesMatchFoundationDiacriticFolding() {
        val cases = mapOf(
            "José" to "jose",
            "jose" to "jose",
            "Jose\u0301" to "jose",
            "Μάϊος" to "μαιοσ",
            "Фёдор" to "федор",
            "שָׁלוֹם" to "שָׁלוֹם",
            "أحمد" to "أحمد",
            "क्" to "क्",
            "☀\uFE0F" to "☀\uFE0F",
            "a\u0897" to "a",
            "a\u20DD" to "a",
            "は\u0301\u3099" to "ば",
            "は\u3099\u0301" to "ば\u0301",
        )
        for ((name, expected) in cases) {
            assertEquals(name, expected, SplitIndex.normalizePersonName(name))
        }
    }

    // MARK: - 1. All Shared Vectors (30 vectors: V01..V30)

    @Test fun executesAllSharedSplitVectors() {
        val stream = checkNotNull(javaClass.classLoader?.getResourceAsStream("split-vectors.json")) {
            "Missing split-vectors.json in test resources"
        }
        val text = stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
        val root = Json.parseToJsonElement(text).jsonObject
        assertEquals(1, root["version"]!!.jsonPrimitive.int)
        val vectors = root["vectors"]!!.jsonArray
        assertTrue("Expected at least 30 vectors, got ${vectors.size}", vectors.size >= 30)

        for (vEl in vectors) {
            val v = vEl.jsonObject
            val id = v["id"]!!.jsonPrimitive.content
            val currencyCode = v["currencyCode"]!!.jsonPrimitive.content
            val scale = SplitMath.fractionDigits(currencyCode)

            val txs = v["transactions"]!!.jsonArray.map { tEl ->
                val t = tEl.jsonObject
                SplitTxSnapshot(
                    id = UUID.fromString(t["id"]!!.jsonPrimitive.content),
                    amount = dec(t["amount"]!!.jsonPrimitive.content),
                    type = t["type"]!!.jsonPrimitive.content,
                    date = iso(t["date"]!!.jsonPrimitive.content),
                    isDone = t["isDone"]!!.jsonPrimitive.boolean,
                    isTransfer = t["isTransfer"]!!.jsonPrimitive.boolean,
                    templateId = t["templateId"]!!.jsonPrimitive.content,
                    recurringFrequency = t["recurringFrequency"]!!.jsonPrimitive.content,
                    accountId = t.strOrNull("accountId")?.let(UUID::fromString),
                )
            }

            val splits = v["splits"]!!.jsonArray.map { sEl ->
                val s = sEl.jsonObject
                SplitSnapshot(
                    id = UUID.fromString(s["id"]!!.jsonPrimitive.content),
                    expenseTransactionId = UUID.fromString(s["expenseTransactionId"]!!.jsonPrimitive.content),
                    direction = s["direction"]!!.jsonPrimitive.content,
                    schemaVersion = s["schemaVersion"]!!.jsonPrimitive.int,
                    mode = s["mode"]!!.jsonPrimitive.content,
                    includeMe = s["includeMe"]!!.jsonPrimitive.boolean,
                    participantsJson = s["participantsJSON"]!!.jsonPrimitive.content,
                    archivedAt = s.strOrNull("archivedAt")?.let(::iso),
                    createdAt = iso(s["createdAt"]!!.jsonPrimitive.content),
                )
            }

            val payments = v["payments"]!!.jsonArray.map { pEl ->
                val p = pEl.jsonObject
                SplitPaymentSnapshot(
                    id = UUID.fromString(p["id"]!!.jsonPrimitive.content),
                    splitId = UUID.fromString(p["splitId"]!!.jsonPrimitive.content),
                    participantId = p.strOrNull("participantId")?.let(UUID::fromString),
                    kind = p["kind"]!!.jsonPrimitive.content,
                    amount = dec(p["amount"]!!.jsonPrimitive.content),
                    transactionId = p.strOrNull("transactionId")?.let(UUID::fromString),
                    date = iso(p["date"]!!.jsonPrimitive.content),
                    createdAt = iso(p["createdAt"]!!.jsonPrimitive.content),
                )
            }

            val index = SplitIndex.build(
                splits = splits,
                payments = payments,
                transactions = txs,
                currencyCode = currencyCode,
            )

            val expected = v["expected"]!!.jsonObject
            val splitById = splits.associateBy { it.id }

            val expSplits = expected["splits"]!!.jsonObject
            for ((splitIdStr, expEl) in expSplits) {
                val splitId = UUID.fromString(splitIdStr)
                val exp = expEl.jsonObject
                val res = index.result(splitId)
                assertNotNull("[$id] missing result for $splitIdStr", res)
                res!!

                assertEquals("[$id] isValid", exp["isValid"]!!.jsonPrimitive.boolean, res.isValid)
                exp.strOrNull("invalidReason")?.let { assertEquals("[$id] invalidReason", it, res.invalidReason?.raw) }
                exp.strOrNull("status")?.let { assertEquals("[$id] status", it, res.status.raw) }
                exp.strOrNull("totalOwed")?.let { assertDecEquals(it, res.totalOwed, "[$id] totalOwed") }
                exp.strOrNull("userShare")?.let { assertDecEquals(it, res.userShare, "[$id] userShare") }
                exp.strOrNull("totalReceived")?.let { assertDecEquals(it, res.totalReceived, "[$id] totalReceived") }
                exp.strOrNull("totalMoneyEffective")?.let { assertDecEquals(it, res.totalMoneyEffective, "[$id] totalMoneyEffective") }
                exp.strOrNull("totalOffsetApplied")?.let { assertDecEquals(it, res.totalOffsetApplied, "[$id] totalOffsetApplied") }
                exp.strOrNull("totalForgiven")?.let { assertDecEquals(it, res.totalForgiven, "[$id] totalForgiven") }
                exp.strOrNull("totalExcess")?.let { assertDecEquals(it, res.totalExcess, "[$id] totalExcess") }
                exp.strOrNull("openCredit")?.let { assertDecEquals(it, res.openCredit, "[$id] openCredit") }
                exp.strOrNull("countedExpense")?.let { assertDecEquals(it, res.countedExpense, "[$id] countedExpense") }

                (exp["participants"] as? JsonObject)?.let { expParts ->
                    val byId = res.participants.associateBy { it.id }
                    for ((pidStr, epEl) in expParts) {
                        val pid = UUID.fromString(pidStr)
                        val ep = epEl.jsonObject
                        val actual = byId[pid]
                        assertNotNull("[$id] missing participant $pidStr", actual)
                        actual!!
                        assertDecEquals(ep["owed"]!!.jsonPrimitive.content, actual.owed, "[$id] owed $pidStr")
                        assertDecEquals(ep["received"]!!.jsonPrimitive.content, actual.received, "[$id] received $pidStr")
                        assertDecEquals(ep["remaining"]!!.jsonPrimitive.content, actual.remaining, "[$id] remaining $pidStr")
                    }
                }

                if (res.isValid) {
                    assertInvariantsI2I3I4(res, splitById[splitId]!!, scale, id)
                }
            }

            (expected["statsAmounts"] as? JsonObject)?.let { expStats ->
                val txById = txs.associateBy { it.id }
                for ((txIdStr, expAmtEl) in expStats) {
                    val tx = txById[UUID.fromString(txIdStr)]
                    assertNotNull("[$id] missing tx $txIdStr", tx)
                    assertDecEquals(expAmtEl.jsonPrimitive.content, index.statsAmount(tx!!), "[$id] statsAmount $txIdStr")
                }
            }

            val expOpen = expected.strOrNull("openCredits")
            val projDayStr = v.strOrNull("projectionDay")
            val accArr = v["includedAccountIds"] as? JsonArray
            if (expOpen != null && projDayStr != null && accArr != null) {
                val includedIds = accArr.map { UUID.fromString(it.jsonPrimitive.content) }.toSet()
                val projDay = LocalDate.ofInstant(iso(projDayStr), ZoneOffset.UTC)
                val actualOpen = index.openCredits(includedIds, projDay, ZoneOffset.UTC)
                assertDecEquals(expOpen, actualOpen, "[$id] openCredits")
            }
        }
    }

    // MARK: - 2. Exact Match with Approved S-80m Mockup Numbers

    @Test fun matchesApprovedS80mMockupNumbersExactly() {
        val accMain = UUID.randomUUID()
        val accRevolut = UUID.randomUUID()
        val day = LocalDate.of(2026, 11, 29)

        val txCena = SplitTxSnapshot(UUID.randomUUID(), dec("80.00"), "Uscita", iso("2026-11-28T20:00:00Z"), accountId = accMain)
        val txReimbMarco = SplitTxSnapshot(UUID.randomUUID(), dec("30.00"), "Entrata", iso("2026-11-28T21:00:00Z"), accountId = accRevolut)
        val pMarco1 = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", order = 0)
        val pAnna1 = SplitParticipantSnapshot(UUID.randomUUID(), "Anna", order = 1)
        val splitCena = SplitSnapshot(UUID.randomUUID(), txCena.id, mode = "equal", includeMe = true, participantsJson = SplitParticipantCodec.encode(listOf(pMarco1, pAnna1)))
        val payMarco = SplitPaymentSnapshot(UUID.randomUUID(), splitCena.id, pMarco1.id, "money", dec("30.00"), txReimbMarco.id, txReimbMarco.date)

        val txConcerto = SplitTxSnapshot(UUID.randomUUID(), dec("40.00"), "Uscita", iso("2026-11-24T12:00:00Z"), accountId = accMain)
        val pAnna2 = SplitParticipantSnapshot(UUID.randomUUID(), " anna ", order = 0)
        val splitConcerto = SplitSnapshot(UUID.randomUUID(), txConcerto.id, mode = "equal", includeMe = true, participantsJson = SplitParticipantCodec.encode(listOf(pAnna2)))

        val txRegalo = SplitTxSnapshot(UUID.randomUUID(), dec("75.00"), "Uscita", iso("2026-11-18T12:00:00Z"), accountId = accMain)
        val txReimbSara = SplitTxSnapshot(UUID.randomUUID(), dec("25.00"), "Entrata", iso("2026-11-19T12:00:00Z"), accountId = accMain)
        val pLuca = SplitParticipantSnapshot(UUID.randomUUID(), "Luca", order = 0)
        val pSara = SplitParticipantSnapshot(UUID.randomUUID(), "Sara", order = 1)
        val splitRegalo = SplitSnapshot(UUID.randomUUID(), txRegalo.id, mode = "equal", includeMe = true, participantsJson = SplitParticipantCodec.encode(listOf(pLuca, pSara)))
        val paySara = SplitPaymentSnapshot(UUID.randomUUID(), splitRegalo.id, pSara.id, "money", dec("25.00"), txReimbSara.id, txReimbSara.date)

        val txSpesa = SplitTxSnapshot(UUID.randomUUID(), dec("30.00"), "Uscita", iso("2026-11-15T12:00:00Z"), accountId = accMain)
        val pUnnamed = SplitParticipantSnapshot(UUID.randomUUID(), "", order = 0)
        val splitSpesa = SplitSnapshot(UUID.randomUUID(), txSpesa.id, mode = "equal", includeMe = true, participantsJson = SplitParticipantCodec.encode(listOf(pUnnamed)))

        val index = SplitIndex.build(
            splits = listOf(splitCena, splitConcerto, splitRegalo, splitSpesa),
            payments = listOf(payMarco, paySara),
            transactions = listOf(txCena, txReimbMarco, txConcerto, txRegalo, txReimbSara, txSpesa),
            currencyCode = "EUR",
        )

        val resCena = index.result(splitCena.id)!!
        assertDecEquals("53.32", resCena.totalOwed)
        assertDecEquals("26.68", resCena.userShare)
        assertDecEquals("26.66", resCena.totalReceived)
        assertDecEquals("3.34", resCena.totalExcess)
        assertDecEquals("26.66", resCena.openCredit)
        assertDecEquals("26.68", index.statsAmount(txCena))
        assertDecEquals("3.34", index.statsAmount(txReimbMarco))
        assertDecEquals("0", index.statsAmount(txReimbSara))

        val openTotal = index.openCredits(setOf(accMain, accRevolut), day, ZoneOffset.UTC)
        assertDecEquals("86.66", openTotal)

        val summaries = index.personSummaries()
        assertEquals(3, summaries.size)
        assertEquals("Anna", summaries[0].displayName)
        assertDecEquals("46.66", summaries[0].totalRemaining)
        assertEquals(2, summaries[0].items.size)
        assertEquals("Luca", summaries[1].displayName)
        assertDecEquals("25.00", summaries[1].totalRemaining)
        assertEquals(1, summaries[1].items.size)
        assertFalse(summaries[2].isNamed)
        assertDecEquals("15.00", summaries[2].totalRemaining)
    }

    // MARK: - 3. Codec, 50/51 Limit, UUID String Tie-Breaking & Zero-Split Invariant (I5)

    @Test fun participantCodecRoundTripsDecimalsAndRejectsBrokenOrOversizedPayload() {
        val p1 = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", dec("123456789.12"), iso("2026-11-29T10:00:00Z"), 0)
        val p2 = SplitParticipantSnapshot(UUID.randomUUID(), "Anna", dec("0.1"), null, 1)
        val encoded = SplitParticipantCodec.encode(listOf(p1, p2))
        val decoded = SplitParticipantCodec.decode(encoded)
        assertNotNull(decoded)
        assertEquals(2, decoded!!.size)
        assertEquals(p1.id, decoded[0].id)
        assertDecEquals(p1.owed!!, decoded[0].owed!!)
        assertEquals(p1.settledAt, decoded[0].settledAt)
        assertDecEquals(p2.owed!!, decoded[1].owed!!)

        // Raw JSON numeric lexeme preserved without Double precision loss
        val highPrecId = UUID.randomUUID()
        val rawNumJson = """[{"id":"$highPrecId","name":"Prec","order":0,"owed":123456789012345678.12}]"""
        val decodedNum = SplitParticipantCodec.decode(rawNumJson)
        assertNotNull(decodedNum)
        assertDecEquals("123456789012345678.12", decodedNum!![0].owed!!)

        assertNull(SplitParticipantCodec.decode("{not-an-array}"))
        assertNull(SplitParticipantCodec.decode("""[{"id":"bad"}]"""))
        val huge = "[" + " ".repeat(SplitLimits.MAX_PARTICIPANTS_JSON_BYTES + 10) + "]"
        assertNull(SplitParticipantCodec.decode(huge))
    }

    @Test fun accepts50ParticipantsAndRejects51() {
        val txId = UUID.randomUUID()
        val tx = SplitTxSnapshot(txId, dec("100.00"), "Uscita", iso("2026-11-28T12:00:00Z"), accountId = UUID.randomUUID())

        val fifty = (0 until 50).map { idx -> SplitParticipantSnapshot(UUID.randomUUID(), "P${idx + 1}", order = idx) }
        val encoded50 = SplitParticipantCodec.encode(fifty)
        assertEquals(50, SplitParticipantCodec.decode(encoded50)?.size)
        val split50 = SplitSnapshot(UUID.randomUUID(), txId, mode = SplitLimits.MODE_EQUAL, includeMe = false, participantsJson = encoded50, createdAt = tx.date)
        val res50 = SplitMath.evaluate(split50, emptyList(), mapOf(txId to tx), currencyCode = "EUR")
        assertTrue(res50.isValid)
        assertEquals(50, res50.participants.size)
        assertDecEquals("100.00", res50.totalOwed)
        assertDecEquals("0", res50.userShare)
        assertTrue(res50.participants.all { it.owed.compareTo(dec("2.00")) == 0 })
        assertInvariantsI2I3I4(res50, split50, 2, "50-participants")

        val fiftyOne = (0 until 51).map { idx -> SplitParticipantSnapshot(UUID.randomUUID(), "P${idx + 1}", order = idx) }
        val encoded51 = SplitParticipantCodec.encode(fiftyOne)
        assertNull(SplitParticipantCodec.decode(encoded51))
        val split51 = SplitSnapshot(UUID.randomUUID(), txId, mode = SplitLimits.MODE_EQUAL, includeMe = false, participantsJson = encoded51, createdAt = tx.date)
        val res51 = SplitMath.evaluate(split51, emptyList(), mapOf(txId to tx), currencyCode = "EUR")
        assertFalse(res51.isValid)
        assertEquals(SplitInvalidReason.MALFORMED_PARTICIPANTS, res51.invalidReason)
    }

    @Test fun uuidTieBreakingUsesUnsignedStringOrderNotSignedCompareTo() {
        // In Java UUID.compareTo, 80000000-... has negative mostSigBits and sorts BEFORE 7fffffff-...!
        // String order (matching Swift uuidString) puts "7fffffff-..." BEFORE "80000000-...".
        val uuidLowHex = UUID.fromString("7fffffff-0000-4000-8000-000000000001")
        val uuidHighHex = UUID.fromString("80000000-0000-4000-8000-000000000001")
        assertTrue("Precondition: Java UUID.compareTo flips signed order", uuidHighHex.compareTo(uuidLowHex) < 0)

        val txId = UUID.randomUUID()
        val tx = SplitTxSnapshot(txId, dec("10.00"), "Uscita", iso("2026-11-28T12:00:00Z"), accountId = UUID.randomUUID())
        val p1 = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", order = 0)
        val json = SplitParticipantCodec.encode(listOf(p1))

        val splitLow = SplitSnapshot(uuidLowHex, txId, participantsJson = json, createdAt = tx.date)
        val splitHigh = SplitSnapshot(uuidHighHex, txId, participantsJson = json, createdAt = tx.date)

        val index = SplitIndex.build(listOf(splitHigh, splitLow), emptyList(), listOf(tx))
        assertTrue("7fffffff-... must win tie-break over 80000000-...", index.result(uuidLowHex)!!.isValid)
        assertEquals(SplitInvalidReason.DUPLICATE_SPLIT_FOR_EXPENSE, index.result(uuidHighHex)!!.invalidReason)
    }

    @Test fun zeroSplitsPreservesOriginalAmounts() {
        val tx = SplitTxSnapshot(UUID.randomUUID(), dec("42.50"), "Uscita", iso("2026-11-28T12:00:00Z"), accountId = UUID.randomUUID())
        val index = SplitIndex.build(emptyList(), emptyList(), listOf(tx), currencyCode = "EUR")
        assertTrue(index.isEmpty)
        assertDecEquals(tx.amount, index.statsAmount(tx))
        assertFalse(index.isSplitExpense(tx.id))
        assertFalse(index.isReimbursement(tx.id))
    }

    // MARK: - 4. Room Entity → Snapshot Adapters

    @Test fun roomEntityAdaptersMapAllFieldsExactly() {
        val accId = UUID.randomUUID()
        val txId = UUID.randomUUID()
        val reimbId = UUID.randomUUID()
        val splitId = UUID.randomUUID()
        val payId = UUID.randomUUID()
        val baseMillis = 1_764_300_000_000L

        val txExp = TransactionEntity(
            id = txId.toString(),
            accountId = accId.toString(),
            name = "Cena",
            amountCents = 8000L,
            type = "Uscita",
            date = baseMillis,
            isDone = true,
            isTransfer = false,
            templateId = "",
            recurringFrequency = "",
            createdAt = baseMillis,
        )
        val txReimb = TransactionEntity(
            id = reimbId.toString(),
            accountId = accId.toString(),
            name = "Rimborso",
            amountCents = 3000L,
            type = "Entrata",
            date = baseMillis + 3_600_000L,
            isDone = true,
            isTransfer = false,
            createdAt = baseMillis + 3_600_000L,
        )
        val pMarco = SplitParticipantSnapshot(UUID.randomUUID(), "Marco", order = 0)
        val pAnna = SplitParticipantSnapshot(UUID.randomUUID(), "Anna", order = 1)
        val splitEnt = SplitEntity.fromParticipants(
            id = splitId.toString(),
            expenseTransactionId = txId.toString(),
            participants = listOf(pMarco, pAnna),
            mode = SplitLimits.MODE_EQUAL,
            includeMe = true,
            createdAt = baseMillis,
        )
        val payEnt = SplitPaymentEntity(
            id = payId.toString(),
            splitId = splitId.toString(),
            participantId = pMarco.id.toString(),
            kind = SplitLimits.PAYMENT_KIND_MONEY,
            amount = "30.00",
            transactionId = reimbId.toString(),
            date = baseMillis + 3_600_000L,
            createdAt = baseMillis + 3_600_000L,
        )

        val expSnap = txExp.toSplitTxSnapshot()!!
        assertEquals("Uscita", expSnap.type)
        assertDecEquals("80.00", expSnap.amount)
        assertEquals(accId, expSnap.accountId)
        assertTrue(expSnap.isDone)
        assertFalse(expSnap.isTransfer)

        val splitSnap = splitEnt.toSnapshot()!!
        assertEquals(Instant.ofEpochMilli(baseMillis), splitSnap.createdAt)
        val paySnap = payEnt.toSnapshot()!!
        assertDecEquals("30.00", paySnap.amount)
        assertEquals(Instant.ofEpochMilli(baseMillis + 3_600_000L), paySnap.createdAt)

        val index = SplitIndex.build(
            splits = listOf(splitSnap),
            payments = listOf(paySnap),
            transactions = listOf(expSnap, txReimb.toSplitTxSnapshot()!!),
            currencyCode = "EUR",
        )
        val res = index.result(splitId)!!
        assertTrue(res.isValid)
        assertDecEquals("26.68", res.userShare)
        assertDecEquals("3.34", res.totalExcess)
        assertDecEquals("26.66", res.openCredit)
    }

    // MARK: - 5. Property Tests — 1000 Fixed-Seed Cases (I2, I3, I4, I7, I9)

    @Test fun propertyTests1000CasesVerifyInvariantsI2I3I4I7I9() {
        val rng = SplitMix64(0x5EED_80A0_2026_1129L)
        val scales = intArrayOf(2, 2, 2, 0, 3)
        val baseEpoch = 1_760_000_000L

        for (caseIdx in 0 until 1000) {
            val scale = scales[(rng.nextUnsigned() % scales.size.toULong()).toInt()]
            val unit = SplitMath.minorUnit(scale)

            val includeMe = (rng.nextUnsigned() and 1UL) == 0UL
            val mode = if ((rng.nextUnsigned() and 1UL) == 0UL) SplitLimits.MODE_EQUAL else SplitLimits.MODE_CUSTOM
            val minP = if (includeMe) 1 else 2
            val pCount = minP + (rng.nextUnsigned() % 7UL).toInt()

            val totalParts = pCount + if (includeMe) 1 else 0
            val minorCount = totalParts.toULong() + (rng.nextUnsigned() % 200_000UL)
            val expenseAmount = BigDecimal(minorCount.toString()).multiply(unit)

            val accId = rng.nextUUID()
            val expenseId = rng.nextUUID()
            val expenseTx = SplitTxSnapshot(
                id = expenseId,
                amount = expenseAmount,
                type = "Uscita",
                date = Instant.ofEpochSecond(baseEpoch + (rng.nextUnsigned() % (86400UL * 10UL)).toLong()),
                isDone = true,
                accountId = accId,
            )

            val participants = ArrayList<SplitParticipantSnapshot>(pCount)
            if (mode == SplitLimits.MODE_EQUAL) {
                for (order in 0 until pCount) {
                    val settled = if ((rng.nextUnsigned() % 5UL) == 0UL) Instant.ofEpochSecond(baseEpoch + 5000 + order) else null
                    participants.add(
                        SplitParticipantSnapshot(
                            id = rng.nextUUID(),
                            name = if ((rng.nextUnsigned() % 4UL) == 0UL) "" else "P$order",
                            owed = null,
                            settledAt = settled,
                            order = order,
                        ),
                    )
                }
            } else {
                var budgetMinor = minorCount
                val assigned = LongArray(pCount)
                val firstShare = 1UL + (rng.nextUnsigned() % budgetMinor)
                assigned[0] = firstShare.toLong()
                budgetMinor -= firstShare
                for (i in 1 until pCount) {
                    if (budgetMinor == 0UL) break
                    val share = rng.nextUnsigned() % (budgetMinor + 1UL)
                    assigned[i] = share.toLong()
                    budgetMinor -= share
                }
                for (order in 0 until pCount) {
                    val settled = if ((rng.nextUnsigned() % 5UL) == 0UL) Instant.ofEpochSecond(baseEpoch + 5000 + order) else null
                    participants.add(
                        SplitParticipantSnapshot(
                            id = rng.nextUUID(),
                            name = if ((rng.nextUnsigned() % 4UL) == 0UL) "" else "P$order",
                            owed = BigDecimal.valueOf(assigned[order]).multiply(unit),
                            settledAt = settled,
                            order = order,
                        ),
                    )
                }
            }

            val splitId = rng.nextUUID()
            val archivedAt = if ((rng.nextUnsigned() % 6UL) == 0UL) Instant.ofEpochSecond(baseEpoch + 90_000) else null
            val splitSnap = SplitSnapshot(
                id = splitId,
                expenseTransactionId = expenseId,
                mode = mode,
                includeMe = includeMe,
                participantsJson = SplitParticipantCodec.encode(participants),
                archivedAt = archivedAt,
                createdAt = Instant.ofEpochSecond(baseEpoch),
            )

            val txs = mutableListOf(expenseTx)
            val payments = ArrayList<SplitPaymentSnapshot>()
            val payCount = (rng.nextUnsigned() % 11UL).toInt()
            for (k in 0 until payCount) {
                val kind = if ((rng.nextUnsigned() % 3UL) == 0UL) SplitLimits.PAYMENT_KIND_OFFSET else SplitLimits.PAYMENT_KIND_MONEY
                val targetRoll = rng.nextUnsigned() % 5UL
                val pid = when (targetRoll) {
                    0UL -> null
                    1UL -> rng.nextUUID()
                    else -> participants[(rng.nextUnsigned() % participants.size.toULong()).toInt()].id
                }
                val amtMinor = rng.nextUnsigned() % (minorCount + 50UL)
                val amt = BigDecimal(amtMinor.toString()).multiply(unit)
                val pDate = Instant.ofEpochSecond(baseEpoch + ((rng.nextUnsigned() % 50UL) * 60UL).toLong())
                val pCreated = Instant.ofEpochSecond(baseEpoch + ((rng.nextUnsigned() % 50UL) * 60UL + k.toULong()).toLong())

                var linkedTxId: UUID? = null
                if (kind == SplitLimits.PAYMENT_KIND_MONEY) {
                    val txId = rng.nextUUID()
                    linkedTxId = txId
                    val txRoll = rng.nextUnsigned() % 6UL
                    if (txRoll != 0UL) {
                        txs.add(
                            SplitTxSnapshot(
                                id = txId,
                                amount = amt,
                                type = if (txRoll != 1UL) "Entrata" else "Uscita",
                                date = pDate,
                                isDone = txRoll != 2UL,
                                isTransfer = txRoll == 3UL,
                                accountId = accId,
                            ),
                        )
                    }
                }
                payments.add(
                    SplitPaymentSnapshot(
                        id = rng.nextUUID(),
                        splitId = splitId,
                        participantId = pid,
                        kind = kind,
                        amount = amt,
                        transactionId = linkedTxId,
                        date = pDate,
                        createdAt = pCreated,
                    ),
                )
            }

            val baseIndex = SplitIndex.build(listOf(splitSnap), payments, txs, scale)
            val res = baseIndex.result(splitId)!!
            assertTrue("case-$caseIdx expected valid", res.isValid)

            assertInvariantsI2I3I4(res, splitSnap, scale, "case-$caseIdx")

            // I7: determinism under permutation
            val shuffledParticipants = participants.toMutableList().also { rng.shuffle(it) }
            val shuffledSplit = splitSnap.copy(participantsJson = SplitParticipantCodec.encode(shuffledParticipants))
            val shuffledPayments = payments.toMutableList().also { rng.shuffle(it) }
            val shuffledTxs = txs.toMutableList().also { rng.shuffle(it) }

            val permIndex = SplitIndex.build(listOf(shuffledSplit), shuffledPayments, shuffledTxs, scale)
            assertSplitResultNumericallyEqual(res, permIndex.result(splitId)!!, "case-$caseIdx I7")
            for (tx in txs) {
                assertDecEquals(baseIndex.statsAmount(tx), permIndex.statsAmount(tx), "case-$caseIdx I7 statsAmount")
            }

            // I9: orphans / duplicates / future-version do not alter valid split
            val orphanSplit = SplitSnapshot(
                id = rng.nextUUID(),
                expenseTransactionId = rng.nextUUID(),
                participantsJson = SplitParticipantCodec.encode(participants),
                createdAt = Instant.ofEpochSecond(baseEpoch + 100),
            )
            val orphanPayment = SplitPaymentSnapshot(
                id = rng.nextUUID(),
                splitId = rng.nextUUID(),
                kind = "money",
                amount = dec("999"),
                transactionId = rng.nextUUID(),
                date = Instant.ofEpochSecond(baseEpoch + 200),
            )
            val duplicateNewerSplit = SplitSnapshot(
                id = rng.nextUUID(),
                expenseTransactionId = expenseId,
                participantsJson = SplitParticipantCodec.encode(participants),
                createdAt = Instant.ofEpochSecond(baseEpoch + 500),
            )
            val futureSplit = SplitSnapshot(
                id = rng.nextUUID(),
                expenseTransactionId = rng.nextUUID(),
                direction = "debt",
                schemaVersion = 2,
                participantsJson = "[]",
                createdAt = Instant.ofEpochSecond(baseEpoch + 600),
            )

            val noisySplits = mutableListOf(splitSnap, orphanSplit, duplicateNewerSplit, futureSplit).also { rng.shuffle(it) }
            val noisyPayments = (payments + orphanPayment).toMutableList().also { rng.shuffle(it) }

            val noisyIndex = SplitIndex.build(noisySplits, noisyPayments, txs, scale)
            assertSplitResultNumericallyEqual(res, noisyIndex.result(splitId)!!, "case-$caseIdx I9")
            assertFalse(noisyIndex.result(orphanSplit.id)!!.isValid)
            assertEquals(SplitInvalidReason.DUPLICATE_SPLIT_FOR_EXPENSE, noisyIndex.result(duplicateNewerSplit.id)!!.invalidReason)
            assertTrue(noisyIndex.result(futureSplit.id)!!.isReadOnlyFuture)
            for (tx in txs) {
                assertDecEquals(baseIndex.statsAmount(tx), noisyIndex.statsAmount(tx), "case-$caseIdx I9 statsAmount")
            }
            val projDay = LocalDate.ofInstant(Instant.ofEpochSecond(baseEpoch), ZoneOffset.UTC)
            assertDecEquals(
                baseIndex.openCredits(setOf(accId), projDay, ZoneOffset.UTC),
                noisyIndex.openCredits(setOf(accId), projDay, ZoneOffset.UTC),
                "case-$caseIdx I9 openCredits",
            )
        }
    }

    // MARK: - Non-Tautological Invariant Assertions (I2, I3, I4)

    private fun assertInvariantsI2I3I4(result: SplitResult, split: SplitSnapshot, scale: Int, label: String) {
        var sumOwed = BigDecimal.ZERO
        for (p in result.participants) sumOwed = sumOwed.add(p.owed)
        assertDecEquals(result.totalOwed, sumOwed, "[$label] I2 sumOwed")
        assertDecEquals(result.expenseAmount, sumOwed.add(result.userShare), "[$label] I2 sum + userShare == A")
        assertTrue("[$label] I2 userShare >= 0", result.userShare.signum() >= 0)

        if (split.mode == SplitLimits.MODE_EQUAL) {
            val u = SplitMath.minorUnit(scale)
            val totalParts = result.participants.size + if (split.includeMe) 1 else 0
            val n = BigDecimal.valueOf(totalParts.toLong())
            val q = result.expenseAmount.divide(n, scale, RoundingMode.DOWN)

            assertTrue("[$label] I2 q multiple of u", isMultiple(q, scale))
            assertTrue("[$label] I2 q*N <= A", q.multiply(n).compareTo(result.expenseAmount) <= 0)
            assertTrue("[$label] I2 (q+u)*N > A", q.add(u).multiply(n).compareTo(result.expenseAmount) > 0)

            for (p in result.participants) {
                assertTrue("[$label] I2 participant owed multiple of u", isMultiple(p.owed, scale))
            }

            val amountIsMultipleOfU = isMultiple(result.expenseAmount, scale)
            if (split.includeMe) {
                for (p in result.participants) {
                    assertDecEquals(q, p.owed, "[$label] I2 includeMe owed == q")
                }
                val diff = result.userShare.subtract(q)
                assertTrue("[$label] I2 0 <= M - q < N*u", diff.signum() >= 0 && diff.compareTo(n.multiply(u)) < 0)
                if (amountIsMultipleOfU) {
                    assertTrue("[$label] I2 M multiple of u", isMultiple(result.userShare, scale))
                }
            } else {
                val shares = result.participants.map { it.owed }
                val qPlusU = q.add(u)
                for (s in shares) {
                    assertTrue("[$label] I2 !includeMe share in {q, q+u}", s.compareTo(q) == 0 || s.compareTo(qPlusU) == 0)
                }
                for (i in 0 until shares.size - 1) {
                    assertTrue("[$label] I2 !includeMe non-increasing", shares[i].compareTo(shares[i + 1]) >= 0)
                }
                if (shares.isNotEmpty()) {
                    assertTrue("[$label] I2 !includeMe spread <= u", shares.first().subtract(shares.last()).compareTo(u) <= 0)
                }
                if (amountIsMultipleOfU) {
                    assertTrue("[$label] I2 !includeMe M == 0", result.userShare.signum() == 0)
                } else {
                    assertTrue(
                        "[$label] I2 !includeMe sub-unit remainder on M",
                        result.userShare.signum() > 0 && result.userShare.compareTo(u) < 0,
                    )
                }
            }
        }

        // I3: bounds
        for (p in result.participants) {
            assertTrue("[$label] I3 R_p bounds", p.received.signum() >= 0 && p.received.compareTo(p.owed) <= 0)
            assertTrue("[$label] I3 remaining >= 0", p.remaining.signum() >= 0)
            assertTrue("[$label] I3 forgiven >= 0", p.forgiven.signum() >= 0)
            assertTrue("[$label] I3 excess >= 0", p.excess.signum() >= 0)
        }
        assertTrue("[$label] I3 E >= 0", result.totalExcess.signum() >= 0)
        assertTrue("[$label] I3 C >= 0", result.openCredit.signum() >= 0)
        assertTrue(
            "[$label] I3 0 <= S <= A",
            result.countedExpense.signum() >= 0 && result.countedExpense.compareTo(result.expenseAmount) <= 0,
        )

        // I4: conservation
        val lhs = result.expenseAmount.subtract(result.totalMoneyEffective)
            .subtract(result.countedExpense.subtract(result.totalExcess))
        val rhs = result.openCredit.add(result.totalOffsetApplied)
        assertDecEquals(rhs, lhs, "[$label] I4 conservation")

        var sumApplied = BigDecimal.ZERO
        for (o in result.paymentOutcomes) sumApplied = sumApplied.add(o.applied)
        assertDecEquals(result.totalReceived, sumApplied, "[$label] I4 sumApplied == totalReceived")
        assertDecEquals(
            result.totalMoneyEffective.add(result.totalOffsetApplied),
            sumApplied.add(result.totalExcess),
            "[$label] I4 applied + E == money + offset",
        )
    }

    private fun assertSplitResultNumericallyEqual(expected: SplitResult, actual: SplitResult, label: String) {
        assertEquals("$label splitId", expected.splitId, actual.splitId)
        assertEquals("$label isValid", expected.isValid, actual.isValid)
        assertEquals("$label invalidReason", expected.invalidReason, actual.invalidReason)
        assertEquals("$label status", expected.status, actual.status)
        assertDecEquals(expected.expenseAmount, actual.expenseAmount, "$label expenseAmount")
        assertDecEquals(expected.totalOwed, actual.totalOwed, "$label totalOwed")
        assertDecEquals(expected.userShare, actual.userShare, "$label userShare")
        assertDecEquals(expected.totalReceived, actual.totalReceived, "$label totalReceived")
        assertDecEquals(expected.totalMoneyEffective, actual.totalMoneyEffective, "$label totalMoneyEffective")
        assertDecEquals(expected.totalOffsetApplied, actual.totalOffsetApplied, "$label totalOffsetApplied")
        assertDecEquals(expected.totalForgiven, actual.totalForgiven, "$label totalForgiven")
        assertDecEquals(expected.totalExcess, actual.totalExcess, "$label totalExcess")
        assertDecEquals(expected.openCredit, actual.openCredit, "$label openCredit")
        assertDecEquals(expected.countedExpense, actual.countedExpense, "$label countedExpense")
        assertEquals("$label participants.size", expected.participants.size, actual.participants.size)
        for (i in expected.participants.indices) {
            val ep = expected.participants[i]
            val ap = actual.participants[i]
            assertEquals("$label p[$i].id", ep.id, ap.id)
            assertDecEquals(ep.owed, ap.owed, "$label p[$i].owed")
            assertDecEquals(ep.received, ap.received, "$label p[$i].received")
            assertDecEquals(ep.remaining, ap.remaining, "$label p[$i].remaining")
            assertDecEquals(ep.forgiven, ap.forgiven, "$label p[$i].forgiven")
            assertDecEquals(ep.excess, ap.excess, "$label p[$i].excess")
        }
    }

    // MARK: - Deterministic PRNG (SplitMix64, identical to Swift SplitMathTests)

    private class SplitMix64(private var state: Long) {
        fun nextUnsigned(): ULong {
            state += -7046029254386353131L // 0x9E3779B97F4A7C15
            var z = state.toULong()
            z = (z xor (z shr 30)) * 0xBF58_476D_1CE4_E5B9UL
            z = (z xor (z shr 27)) * 0x94D0_49BB_1331_11EBUL
            return z xor (z shr 31)
        }

        fun nextUUID(): UUID {
            val hi = nextUnsigned()
            val lo = nextUnsigned()
            val msb = (hi and 0xFFFF_FFFF_FFFF_0FFFUL) or 0x0000_0000_0000_4000UL
            val lsb = (lo and 0x3FFF_FFFF_FFFF_FFFFUL) or 0x8000_0000_0000_0000UL
            return UUID(msb.toLong(), lsb.toLong())
        }

        fun <T> shuffle(list: MutableList<T>) {
            if (list.size <= 1) return
            for (i in list.size - 1 downTo 1) {
                val j = (nextUnsigned() % (i + 1).toULong()).toInt()
                val tmp = list[i]
                list[i] = list[j]
                list[j] = tmp
            }
        }
    }
}
