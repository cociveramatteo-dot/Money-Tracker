package com.bucktrail.android.domain

import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.DemoData
import com.bucktrail.android.data.JsonExport
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.toData
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID

/** Export JSON/CSV/PDF e demo delle spese divise (S-80o, progetto §8 «Export», casi 46 e 49), parità con iOS `SplitExportTests`. */
class SplitExportTest {
    private val zone = ZoneId.of("Europe/Rome")
    private fun uuid(suffix: String) = UUID.fromString("00000000-0000-0000-0000-0000000000$suffix")
    private fun ms(iso: String) = Instant.parse(iso).toEpochMilli()

    // Id in minuscolo come li salva Room: l'export li porta in maiuscolo come iOS.
    private val expenseId = uuid("e1").toString()
    private val refundId = uuid("e2").toString()
    private val marco = uuid("b1")
    private val anna = uuid("b2")

    private fun vectorSplit(settleAnna: Boolean) = SplitEntity.fromParticipants(
        expenseId,
        listOf(
            SplitParticipantSnapshot(marco, "Marco", BigDecimal("26.66"), null, 0),
            SplitParticipantSnapshot(anna, "Anna", BigDecimal("26.66"), if (settleAnna) Instant.parse("2026-11-20T11:00:00Z") else null, 1),
        ),
        id = uuid("a1").toString(), mode = SplitLimits.MODE_CUSTOM, createdAt = ms("2026-11-09T11:00:00Z"),
    )
    private val vectorPayment = SplitPaymentEntity(
        id = uuid("c1").toString(), splitId = uuid("a1").toString(), participantId = marco.toString(), amount = "30.00",
        transactionId = refundId, date = ms("2026-11-12T11:00:00Z"), createdAt = ms("2026-11-12T11:00:00Z"),
    )
    private val account = AccountEntity("acc-1", "Conto", "Conto Bancario", 0, createdAt = 0)
    private val expense = TransactionEntity(expenseId, "acc-1", "Cena", 8_000, "Uscita", "Svago", date = ms("2026-11-09T11:00:00Z"), isDone = true, createdAt = 0)
    private val refund = TransactionEntity(refundId, "acc-1", "Rimborso", 3_000, "Entrata", "Altro", date = ms("2026-11-12T11:00:00Z"), isDone = true, createdAt = 0)
    private fun vectorIndex() = LedgerState(transactions = listOf(expense, refund), splits = listOf(vectorSplit(false)), splitPayments = listOf(vectorPayment)).splitIndex("EUR")

    // MARK: - JSON

    @Test fun jsonWithoutSplitsIsUnchanged() {
        val at = Instant.parse("2026-11-23T10:00:00Z")
        val before = JsonExport.build(listOf(account), listOf(expense), emptyList(), emptyList(), at)
        assertEquals(before, JsonExport.build(listOf(account), listOf(expense), emptyList(), emptyList(), at, null, emptyList(), emptyList()))
        val root = Json.parseToJsonElement(before) as JsonObject
        assertFalse("splits" in root || "splitPayments" in root)
    }

    /** Stesso testo del vettore iOS `SplitExportTests.jsonVectorIsStable` (stesso livello di rientro nella radice). */
    @Test fun jsonVectorMatchesIos() {
        val json = JsonExport.build(emptyList(), emptyList(), emptyList(), emptyList(), Instant.parse("2026-11-23T10:00:00Z"),
            splits = listOf(vectorSplit(true)), splitPayments = listOf(vectorPayment))
        val expected = """
  "splitPayments" : [
    {
      "amount" : 30,
      "createdAt" : "2026-11-12T11:00:00Z",
      "date" : "2026-11-12T11:00:00Z",
      "id" : "00000000-0000-0000-0000-0000000000C1",
      "kind" : "money",
      "participantId" : "00000000-0000-0000-0000-0000000000B1",
      "splitId" : "00000000-0000-0000-0000-0000000000A1",
      "transactionId" : "00000000-0000-0000-0000-0000000000E2"
    }
  ],
  "splits" : [
    {
      "createdAt" : "2026-11-09T11:00:00Z",
      "direction" : "credit",
      "expenseTransactionId" : "00000000-0000-0000-0000-0000000000E1",
      "id" : "00000000-0000-0000-0000-0000000000A1",
      "includeMe" : true,
      "mode" : "custom",
      "participants" : [
        {
          "id" : "00000000-0000-0000-0000-0000000000B1",
          "name" : "Marco",
          "order" : 0,
          "owed" : 26.66
        },
        {
          "id" : "00000000-0000-0000-0000-0000000000B2",
          "name" : "Anna",
          "order" : 1,
          "owed" : 26.66,
          "settledAt" : "2026-11-20T11:00:00Z"
        }
      ],
      "schemaVersion" : 1
    }
  ]""".trimStart('\n')
        assertTrue(json, json.contains(expected))
    }

    @Test fun brokenParticipantsKeepRawJson() {
        val broken = SplitEntity(id = uuid("a2").toString(), expenseTransactionId = expenseId, participantsJson = "{rotto", createdAt = 0)
        val json = JsonExport.build(emptyList(), emptyList(), emptyList(), emptyList(), Instant.EPOCH, splits = listOf(broken))
        assertTrue(json.contains("\"participantsJSON\" : \"{rotto\""))
        assertFalse(json.contains("\"participants\" :"))
        assertFalse(json.contains("\"splitPayments\""))
    }

    // MARK: - CSV

    private val labels = CsvExport.Labels(
        listOf("Data", "Descrizione", "Importo", "Tipo", "Categoria", "Conto", "Fatto", "Ricorrenza"), "Uscita", "Entrata", "Sì", "No",
        splitHeaders = listOf("Divisione", "Tua quota"), splitExpense = "Spesa divisa", reimbursement = "Rimborso",
    ) { it }

    @Test fun csvWithoutSplitsIsUnchanged() {
        val txs = listOf(expense, refund).map { it.toData() }
        assertEquals(CsvExport.build(txs, mapOf("acc-1" to "Conto"), zone, labels), CsvExport.build(txs, mapOf("acc-1" to "Conto"), zone, labels, SplitIndex.EMPTY))
        assertEquals(8, CsvExport.build(txs, emptyMap(), zone, labels).lines().first().split(",").size)
    }

    @Test fun csvAppendsRoleAndPersonalShare() {
        val txs = listOf(expense, refund).map { it.toData() }
        val lines = CsvExport.build(txs, mapOf("acc-1" to "Conto"), zone, labels, vectorIndex()).split("\n")
        assertEquals("\"Data\",\"Descrizione\",\"Importo\",\"Tipo\",\"Categoria\",\"Conto\",\"Fatto\",\"Ricorrenza\",\"Divisione\",\"Tua quota\"", lines[0])
        assertEquals("\"12/11/2026\",\"Rimborso\",\"30.00\",\"Entrata\",\"Altro\",\"Conto\",\"Sì\",\"\",\"Rimborso\",\"3.34\"", lines[1])
        assertEquals("\"09/11/2026\",\"Cena\",\"80.00\",\"Uscita\",\"Svago\",\"Conto\",\"Sì\",\"\",\"Spesa divisa\",\"26.68\"", lines[2])
        assertEquals(listOf("", ""), CsvExport.splitValues(UUID.randomUUID().toString(), vectorIndex(), labels))
        assertEquals(listOf("", ""), CsvExport.splitValues("non-un-uuid", vectorIndex(), labels))
    }

    // MARK: - PDF

    private val pdfLabels = PdfReport.Labels("Bucktrail", "Uscite", "Entrate", "Netto", "rispetto al mese precedente", "Uscite per categoria", "Movimenti",
        openCredits = "Crediti da recuperare") { it }

    @Test fun pdfUsesCountedAmountsAndShowsOpenCredit() {
        val all = listOf(expense, refund).map { it.toData() }
        val month = YearMonth.of(2026, 11)
        val index = vectorIndex()
        val txs = PdfReport.transactionsOf(all, month, zone, index)
        val credit = PdfReport.openCreditOf(all, month, zone, index)
        assertEquals(0, BigDecimal("26.66").compareTo(credit))
        val texts = PdfReport.layout(month, "Novembre 2026", txs, BigDecimal.ZERO, pdfLabels, { "€" + it.toPlainString() }, { "${it.dayOfMonth} nov" }, credit)
            .flatten().filterIsInstance<PdfReport.Text>().map { it.text }
        assertTrue(texts.toString(), texts.containsAll(listOf("€26.68", "€3.34", "Crediti da recuperare: €26.66", "−€80.00", "+€30.00")))
    }

    @Test fun pdfWithoutSplitsIsUnchanged() {
        val all = listOf(expense, refund).map { it.toData() }
        val month = YearMonth.of(2026, 11)
        val plain = PdfReport.transactionsOf(all, month, zone)
        assertTrue(plain.all { it.countedAmount == null })
        assertEquals(BigDecimal.ZERO, PdfReport.openCreditOf(all, month, zone, SplitIndex.EMPTY))
        val a = PdfReport.layout(month, "N", plain, BigDecimal.ZERO, pdfLabels, { it.toPlainString() }, { "$it" })
        val b = PdfReport.layout(month, "N", plain, BigDecimal.ZERO, pdfLabels, { it.toPlainString() }, { "$it" }, BigDecimal.ZERO)
        assertEquals(a, b)
        assertFalse(a.flatten().filterIsInstance<PdfReport.Text>().any { it.text.startsWith("Crediti") })
    }

    @Test fun pdfSkipsFullyRecoveredSplitCategory() {
        val tx = PdfReport.Tx("Cena", BigDecimal("80"), LocalDate.of(2026, 11, 9), false, true, false, "Svago", BigDecimal.ZERO)
        val texts = PdfReport.layout(YearMonth.of(2026, 11), "N", listOf(tx), BigDecimal.ZERO, pdfLabels, { it.toPlainString() }, { "$it" })
            .flatten().filterIsInstance<PdfReport.Text>()
        assertTrue(texts.none { it.size == 13f })
    }

    // MARK: - Demo (caso 49)

    @Test fun demoHasOneOpenAndOneSettledSplit() {
        val d = DemoData.build(Instant.parse("2026-11-23T10:30:00Z"), zone, { it })
        assertEquals(201, d.transactions.size)
        assertEquals(2, d.splits.size)
        assertEquals(2, d.splitPayments.size)
        assertEquals(listOf("tx.rimborso_cena", "tx.rimborso_regalo"), d.splitTransactions.map { it.name })
        assertTrue(d.splitTransactions.all { it.isDone && it.type == Amounts.TYPE_INCOME && !it.isTransfer })
        val index = LedgerState(transactions = d.transactions + d.splitTransactions, splits = d.splits, splitPayments = d.splitPayments).splitIndex("EUR")
        val results = index.resultsBySplitId.values.sortedBy { it.expenseAmount }
        assertTrue(results.all { it.isValid })
        val dinner = results.first()
        assertEquals(0, BigDecimal("80").compareTo(dinner.expenseAmount))
        assertEquals(SplitStatus.OPEN, dinner.status)
        assertEquals(0, BigDecimal("26.66").compareTo(dinner.openCredit))
        assertEquals(0, BigDecimal("26.68").compareTo(dinner.countedExpense))
        val gift = results.last()
        assertEquals(0, BigDecimal("240").compareTo(gift.expenseAmount))
        assertEquals(SplitStatus.SETTLED, gift.status)
        assertEquals(0, BigDecimal("120").compareTo(gift.countedExpense))
        assertNull(d.splits.firstOrNull { it.ruleId != null })
    }
}
