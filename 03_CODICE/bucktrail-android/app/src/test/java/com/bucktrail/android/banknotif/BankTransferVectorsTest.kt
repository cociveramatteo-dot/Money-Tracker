package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.data.TransactionOps
import com.bucktrail.android.data.toSplitTxSnapshot
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.ui.TransferPresentation
import java.time.Instant
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.MemoryIdentity
import com.bucktrail.android.memory.MemoryService
import com.bucktrail.android.memory.MemorySqliteTestDatabase
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import javax.xml.parsers.DocumentBuilderFactory

class BankTransferVectorsTest {
    @get:Rule val folder = TemporaryFolder()

    private fun repoRoot(): File {
        var dir: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
        while (dir != null) {
            if (File(dir, "MoneyTrackerTests/Fixtures/bank-transfer-vectors-v1.json").exists()) {
                return dir
            }
            dir = dir.parentFile
        }
        error("Could not locate MoneyTracker repository root from ${System.getProperty("user.dir")}")
    }

    private fun sha256(file: File): String =
        MessageDigest.getInstance("SHA-256").digest(file.readBytes()).joinToString("") { "%02x".format(it) }

    private fun JsonObject.str(key: String): String? =
        this[key]?.jsonPrimitive?.contentOrNull?.takeUnless { it == "null" }

    private fun JsonObject.bool(key: String): Boolean? =
        this[key]?.jsonPrimitive?.booleanOrNull

    private fun JsonObject.long(key: String): Long? =
        this[key]?.jsonPrimitive?.longOrNull

    private fun JsonObject.int(key: String): Int? =
        this[key]?.jsonPrimitive?.intOrNull

    @Test
    fun vectorsFileIdenticalAcrossPlatforms() {
        val root = repoRoot()
        val iosFile = File(root, "MoneyTrackerTests/Fixtures/bank-transfer-vectors-v1.json")
        val androidFile = File(root, "03_CODICE/bucktrail-android/app/src/test/resources/bank-transfer-vectors-v1.json")
        assertTrue("iOS fixture missing", iosFile.exists())
        assertTrue("Android fixture missing", androidFile.exists())
        assertEquals(
            "bank-transfer-vectors-v1.json must remain byte-for-byte identical between iOS and Android",
            sha256(iosFile),
            sha256(androidFile),
        )
    }

    @Test
    fun runAllSharedTransferVectors() = runBlocking {
        val raw = requireNotNull(
            javaClass.classLoader?.getResourceAsStream("bank-transfer-vectors-v1.json")
        ).bufferedReader(Charsets.UTF_8).readText()
        val rootObj = Json.parseToJsonElement(raw).jsonObject
        val scenarios = rootObj["scenarios"]!!.jsonArray.map { it.jsonObject }

        val requiredIds = (1..22).map { "T%02d".format(it) }
        val actualIds = scenarios.mapNotNull { it.str("id") }.toSet()
        for (req in requiredIds) {
            assertTrue("Missing required scenario $req", req in actualIds)
        }

        for (scenario in scenarios) {
            executeScenario(scenario)
        }
    }

    private suspend fun executeScenario(scenario: JsonObject) {
        val scenarioId = scenario.str("id")!!
        val appCurrency = scenario.str("appCurrency") ?: "EUR"
        val workDir = folder.newFolder("s83g-$scenarioId-${UUID.randomUUID()}")
        val db = MemorySqliteTestDatabase(workDir)
        val identity = MemoryIdentity("test-$scenarioId")
        val adapter = BankMemoryAdapter(MemoryService(db), { identity })
        val store = BankInboxStore(
            file = File(workDir, "bank-inbox-v1.json"),
            memory = adapter,
            profilesProvider = { emptyList() },
        )

        val accounts = scenario["accounts"]!!.jsonArray.map { el ->
            val a = el.jsonObject
            val type = when (a.str("type")) {
                "contanti" -> AccountType.Cash.raw
                "carta" -> AccountType.Card.raw
                "risparmio" -> AccountType.Savings.raw
                else -> AccountType.Checking.raw
            }
            AccountEntity(
                id = a.str("id")!!,
                name = a.str("name")!!,
                type = type,
                initialBalanceCents = 100_000L,
                isArchived = a.bool("archived") == true,
            )
        }
        val accountsById = accounts.associateBy { it.id.lowercase(Locale.ROOT) }
        store.refreshMemory(LedgerState(accounts = accounts), identity, indexHistory = false)
        store.setEnabled(true)

        for (connEl in scenario["connections"]!!.jsonArray) {
            val c = connEl.jsonObject
            val ok = store.saveConnection(
                accountId = c.str("accountId")!!,
                connection = BankNotificationConnection(
                    enabled = c.bool("enabled") == true,
                    source = c.str("source")!!,
                ),
                allowReading = true,
            )
            assertTrue("[$scenarioId] saveConnection failed", ok)
        }

        val transactions = mutableListOf<TransactionEntity>()
        val draftIdByAlias = LinkedHashMap<String, String>()
        val txByAlias = LinkedHashMap<String, TransactionEntity>()
        val splitTxIds = mutableSetOf<String>()
        val attachmentTxIds = mutableSetOf<String>()
        val modifiedRemotelyIds = mutableSetOf<String>()
        val undoTokenByDraftAlias = LinkedHashMap<String, BankTransferConversionUndoToken>()
        var lastPairing: BankTransferPairingResult? = null

        fun buildSplitIndex(): SplitIndex {
            if (splitTxIds.isEmpty()) return SplitIndex.EMPTY
            val splits = splitTxIds.mapNotNull { idStr ->
                val tx = transactions.firstOrNull { it.id == idStr } ?: return@mapNotNull null
                SplitSnapshot(
                    id = UUID.randomUUID(),
                    expenseTransactionId = UUID.fromString(tx.id),
                    direction = SplitLimits.CREDIT_DIRECTION,
                    schemaVersion = 1,
                    mode = SplitLimits.MODE_EQUAL,
                    includeMe = true,
                    participantsJson = "[]",
                    archivedAt = null,
                    ruleId = null,
                    createdAt = Instant.ofEpochMilli(tx.createdAt),
                )
            }
            val txSnaps = transactions.mapNotNull { tx ->
                runCatching { tx.toSplitTxSnapshot() }.getOrNull()
            }
            return SplitIndex.build(splits, emptyList(), txSnaps, currencyCode = appCurrency)
        }

        val steps = scenario["steps"]!!.jsonArray
        for ((stepIdx, stepEl) in steps.withIndex()) {
            val step = stepEl.jsonObject
            val op = step.str("op")!!
            val tag = "[$scenarioId#$stepIdx $op]"

            when (op) {
                "seedSelfName" -> {
                    val ok = store.recordSelfName(step.str("name")!!, at = step.long("at") ?: 1733400000L)
                    assertTrue("$tag recordSelfName failed", ok)
                }

                "seedPersonAlias" -> {
                    val ok = store.recordPersonAlias(
                        counterpartyKey = step.str("counterparty")!!,
                        personId = step.str("personId")!!,
                        personLabel = step.str("personName"),
                        at = step.long("at") ?: 1733400000L,
                    )
                    assertTrue("$tag recordPersonAlias failed", ok)
                }

                "seedLearnedTransferPair" -> {
                    val ok = store.recordLearnedTransferPair(
                        debitAccountId = step.str("debitAccountId")!!,
                        creditAccountId = step.str("creditAccountId")!!,
                        counterpartyKey = step.str("counterparty"),
                        at = step.long("at") ?: 1733400000L,
                    )
                    assertTrue("$tag recordLearnedTransferPair failed", ok)
                }

                "seedVerifiedLink" -> {
                    val kind = BankIdentifierKind.fromWire(step.str("kind"))!!
                    val ok = store.verifyIdentifierLink(
                        sourceId = step.str("sourceId")!!,
                        kind = kind,
                        suffix = step.str("suffix")!!,
                        accountId = step.str("accountId")!!,
                        nowEpochSeconds = step.long("at") ?: 1733400000L,
                    )
                    assertTrue("$tag verifyIdentifierLink failed", ok)
                }

                "seedExistingTx" -> {
                    val alias = step.str("txAlias")!!
                    val cents = step.long("amountCents")!!
                    val millis = (step.long("at") ?: 1733500000L) * 1000L
                    val acc = accountsById[step.str("accountId")!!.lowercase(Locale.ROOT)]!!
                    if (step.bool("isTransfer") == true) {
                        val creditAcc = accountsById[step.str("creditAccountId")!!.lowercase(Locale.ROOT)]!!
                        val groupId = step.str("transferGroupId") ?: UUID.randomUUID().toString()
                        val legs = TransactionOps.newTransfer(
                            TransactionOps.TransferInput(acc.id, acc.name, creditAcc.id, creditAcc.name, cents, millis, done = true, notes = ""),
                            groupId = groupId,
                        )
                        transactions += legs
                        txByAlias[alias] = legs.first { it.type == Amounts.TYPE_EXPENSE }
                    } else {
                        val dir = if (step.str("direction") == "in") Amounts.TYPE_INCOME else Amounts.TYPE_EXPENSE
                        val tx = TransactionEntity(
                            id = UUID.randomUUID().toString(),
                            accountId = acc.id,
                            name = step.str("name") ?: "Spesa",
                            amountCents = cents,
                            type = dir,
                            category = "Altro",
                            date = millis,
                            isDone = true,
                            recurringFrequency = if (step.bool("isRecurring") == true) "mensile" else "",
                            templateId = if (step.bool("isRecurring") == true) UUID.randomUUID().toString() else "",
                        )
                        transactions += tx
                        txByAlias[alias] = tx
                        if (step.bool("isSplit") == true) splitTxIds += tx.id
                        if (step.bool("hasAttachments") == true) attachmentTxIds += tx.id
                        if (step.bool("modifiedRemotely") == true) modifiedRemotelyIds += tx.id
                    }
                }

                "ingest" -> {
                    val alias = step.str("draftAlias")!!
                    val ch = NotificationChannel.fromWire(step.str("channel") ?: "iosNotification")
                    val env = NotificationEnvelope(
                        channel = ch,
                        sourceId = step.str("sourceId") ?: "generic",
                        sourceLabel = step.str("sourceLabel") ?: "Banca",
                        title = step.str("title") ?: "",
                        subtitle = "",
                        body = step.str("body") ?: "",
                        postedAtEpochSeconds = step.long("at") ?: 1733500000L,
                        instrumentHint = step.str("instrumentHint"),
                    )
                    val draft = store.ingest(env, appCurrency = appCurrency, nowEpochSeconds = step.long("at") ?: 1733500000L, allowGenericSources = true)
                    assertNotNull("$tag ingest returned null", draft)
                    draftIdByAlias[alias] = draft!!.id
                }

                "reconcilePairs" -> {
                    lastPairing = store.reconcileTransferPairs(accounts, nowEpochSeconds = step.long("now") ?: 1733500200L)
                }

                "assertPair" -> {
                    val debitId = draftIdByAlias[step.str("debitAlias")!!]!!
                    val creditId = draftIdByAlias[step.str("creditAlias")!!]!!
                    val expect = step["expect"]!!.jsonObject
                    val pid = BankTransferPairing.pairId(debitId, creditId)
                    val snap = store.state.value
                    val pair = snap.activeTransferPairs.firstOrNull { it.id == pid }
                    val expPaired = expect.bool("paired")!!
                    assertEquals("$tag expected paired=$expPaired, got $pair", expPaired, pair != null)
                    if (pair != null && expPaired) {
                        expect.str("tier")?.let { assertEquals("$tag tier", it, pair.tier.wire) }
                        expect.str("state")?.let { assertEquals("$tag state", it, pair.state.wire) }
                        expect.str("reason")?.let { assertEquals("$tag reason", it, pair.reason.wire) }
                        expect.long("feeCents")?.let { assertEquals("$tag feeCents", it, pair.feeCents) }
                        val rules = BankDraftAccounts(accounts, snap)
                        expect.str("debitAccountId")?.let { expDebit ->
                            val dDraft = snap.activeDrafts.first { it.id == debitId }
                            assertEquals("$tag debitAccountId", expDebit.lowercase(Locale.ROOT), rules.resolveAssociation(dDraft).accountId?.lowercase(Locale.ROOT))
                        }
                        expect.str("creditAccountId")?.let { expCredit ->
                            val cDraft = snap.activeDrafts.first { it.id == creditId }
                            assertEquals("$tag creditAccountId", expCredit.lowercase(Locale.ROOT), rules.resolveAssociation(cDraft).accountId?.lowercase(Locale.ROOT))
                        }
                        expect.bool("excludedFromConfirmAll")?.let { expExcl ->
                            val actual = debitId in lastPairing!!.excludedFromConfirmAllDraftIds &&
                                creditId in lastPairing!!.excludedFromConfirmAllDraftIds
                            assertEquals("$tag excludedFromConfirmAll", expExcl, actual)
                        }
                    }
                }

                "assertNoPairs" -> {
                    step.int("expectActivePairCount")?.let { expCount ->
                        assertEquals("$tag activePairCount", expCount, store.state.value.activeTransferPairs.size)
                    }
                    step.int("expectAmbiguousCount")?.let { expAmb ->
                        assertEquals("$tag ambiguousCount", expAmb, lastPairing?.ambiguousChoices?.size ?: 0)
                    }
                }

                "assertAmbiguous" -> {
                    val anchorId = draftIdByAlias[step.str("anchorAlias")!!]!!
                    val expectedCandidates = (step["expectCandidateAliases"] as JsonArray)
                        .map { draftIdByAlias[it.jsonPrimitive.content]!! }
                        .toSet()
                    val choice = lastPairing?.ambiguousChoices?.firstOrNull { it.anchorDraftId == anchorId }
                    assertNotNull("$tag ambiguous choice not found for $anchorId", choice)
                    assertEquals("$tag ambiguous candidates", expectedCandidates, choice!!.candidateDraftIds.toSet())
                }

                "promotePair" -> {
                    val debitId = draftIdByAlias[step.str("debitAlias")!!]!!
                    val creditId = draftIdByAlias[step.str("creditAlias")!!]!!
                    val pid = BankTransferPairing.pairId(debitId, creditId)
                    val now = step.long("now") ?: 1733500210L
                    store.promoteTransferPair(pid, now)
                    lastPairing = store.reconcileTransferPairs(accounts, now)
                }

                "promoteDraftsAsPair" -> {
                    val debitId = draftIdByAlias[step.str("debitAlias")!!]!!
                    val creditId = draftIdByAlias[step.str("creditAlias")!!]!!
                    val now = step.long("now") ?: 1733507410L
                    store.promoteDraftsAsTransferPair(debitId, creditId, now)
                }

                "rejectPair" -> {
                    val debitId = draftIdByAlias[step.str("debitAlias")!!]!!
                    val creditId = draftIdByAlias[step.str("creditAlias")!!]!!
                    val pid = BankTransferPairing.pairId(debitId, creditId)
                    store.rejectTransferPair(pid, step.long("now") ?: 1733500210L)
                }

                "confirmPair" -> {
                    val debitId = draftIdByAlias[step.str("debitAlias")!!]!!
                    val creditId = draftIdByAlias[step.str("creditAlias")!!]!!
                    val pid = BankTransferPairing.pairId(debitId, creditId)
                    val snap = store.state.value
                    val pair = snap.transferPairs.first { it.id == pid }
                    val debitAcc = accountsById[step.str("debitAccountId")!!.lowercase(Locale.ROOT)]!!
                    val creditAcc = accountsById[step.str("creditAccountId")!!.lowercase(Locale.ROOT)]!!
                    val debitDraft = snap.drafts.first { it.id == debitId }
                    val creditDraft = snap.drafts.first { it.id == creditId }
                    val transferAmountCents = step.long("transferAmountCents") ?: debitDraft.amountCents!!
                    val recordFee = step.bool("recordFeeAsExpense") ?: true
                    val now = step.long("now") ?: 1733500250L

                    val group = BankTransferPairing.pairGroupId(pair, debitDraft, creditDraft, debitAcc.id, creditAcc.id)
                    val debitLegId = BankTransferDraft.legId(group, credit = false)
                    val creditLegId = BankTransferDraft.legId(group, credit = true)
                    val feeTxId = BankTransferPairing.feeTransactionId(group)
                    val feeCents = pair.feeCents?.takeIf { recordFee && it > 0L }

                    val existingLegs = transactions.filter {
                        it.id.equals(debitLegId, ignoreCase = true) ||
                            it.id.equals(creditLegId, ignoreCase = true) ||
                            it.transferGroupId.equals(group, ignoreCase = true)
                    }
                    val ok: Boolean = if (existingLegs.isEmpty()) {
                        val legs = TransactionOps.newTransfer(
                            TransactionOps.TransferInput(
                                debitAcc.id, debitAcc.name, creditAcc.id, creditAcc.name,
                                transferAmountCents, debitDraft.eventAtEpochSeconds * 1000L, done = true, notes = "",
                            ),
                            groupId = group,
                        ).map { leg ->
                            leg.copy(
                                id = if (leg.type == Amounts.TYPE_EXPENSE) debitLegId else creditLegId,
                                name = TransferPresentation.DEFAULT_STORED_TITLE,
                            )
                        }
                        transactions += legs
                        if (feeCents != null && transactions.none { it.id == feeTxId }) {
                            transactions += TransactionEntity(
                                id = feeTxId,
                                accountId = debitAcc.id,
                                name = "Commissione",
                                amountCents = feeCents,
                                type = Amounts.TYPE_EXPENSE,
                                category = "Altro",
                                date = debitDraft.eventAtEpochSeconds * 1000L,
                                isDone = true,
                            )
                        }
                        true
                    } else {
                        existingLegs.size == 2 && existingLegs.all {
                            it.isTransfer && it.isDone && it.amountCents == transferAmountCents &&
                                it.transferGroupId.equals(group, ignoreCase = true)
                        }
                    }
                    if (ok) {
                        val cpKey = BankTransferPairing.primaryCounterpartyKey(debitDraft, creditDraft)
                        store.markTransferPairConfirmed(
                            pairId = pair.id,
                            debitDraftId = debitDraft.id,
                            creditDraftId = creditDraft.id,
                            debitTransactionId = debitLegId,
                            creditTransactionId = creditLegId,
                            debitAccountId = debitAcc.id,
                            creditAccountId = creditAcc.id,
                            counterpartyKey = cpKey,
                            nowEpochSeconds = now,
                        )
                    }
                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag ok", expect.bool("ok")!!, ok)
                    val transferLegs = transactions.filter { it.isTransfer }
                    val feeTxs = transactions.filterNot { it.isTransfer }
                    assertEquals("$tag transferLegCount", expect.int("transferLegCount")!!, transferLegs.size)
                    if (expect.bool("sameGroupId") == true) {
                        assertEquals("$tag sameGroupId", 1, transferLegs.map { it.transferGroupId.lowercase(Locale.ROOT) }.toSet().size)
                    }
                    expect.bool("usesReferenceGroupId")?.let { usesRef ->
                        val refGroup = BankTransferDraft.groupId(debitDraft, debitAcc.id, creditAcc.id).lowercase(Locale.ROOT)
                        assertEquals("$tag usesReferenceGroupId", usesRef, transferLegs.first().transferGroupId.lowercase(Locale.ROOT) == refGroup)
                    }
                    expect.int("feeExpenseCount")?.let { assertEquals("$tag feeExpenseCount", it, feeTxs.size) }
                    expect.long("feeAmountCents")?.let { assertEquals("$tag feeAmountCents", it, feeTxs.firstOrNull()?.amountCents) }
                    val snapAfter = store.state.value
                    expect.str("debitDraftStatus")?.let {
                        assertEquals("$tag debitDraftStatus", it, snapAfter.drafts.first { d -> d.id == debitId }.status.name.lowercase(Locale.ROOT))
                    }
                    expect.str("creditDraftStatus")?.let {
                        assertEquals("$tag creditDraftStatus", it, snapAfter.drafts.first { d -> d.id == creditId }.status.name.lowercase(Locale.ROOT))
                    }
                    expect.str("pairState")?.let {
                        assertEquals("$tag pairState", it, snapAfter.transferPairs.first { p -> p.id == pid }.state.wire)
                    }
                }

                "assertSingleSideMatch" -> {
                    val draftId = draftIdByAlias[step.str("draftAlias")!!]!!
                    val snap = store.state.value
                    val draft = snap.activeDrafts.first { it.id == draftId }
                    val rules = BankDraftAccounts(accounts, snap)
                    val match = BankTransferPairing.singleSideTransferMatch(
                        draft = draft,
                        resolvedAccountId = rules.resolveAssociation(draft).accountId,
                        appCurrency = appCurrency,
                        transactions = transactions,
                        accounts = accounts,
                        splitIndex = buildSplitIndex(),
                        modifiedRemotelyIds = modifiedRemotelyIds,
                        attachmentTransactionIds = attachmentTxIds,
                    )
                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag matched", expect.bool("matched")!!, match != null)
                    expect.str("txAlias")?.let { assertEquals("$tag txAlias", txByAlias[it]?.id, match?.transaction?.id) }
                    expect.bool("canConvert")?.let { assertEquals("$tag canConvert", it, match?.canConvert) }
                }

                "convertToTransfer" -> {
                    val draftAlias = step.str("draftAlias")!!
                    val draftId = draftIdByAlias[draftAlias]!!
                    val draft = store.state.value.activeDrafts.first { it.id == draftId }
                    val txAlias = step.str("txAlias")!!
                    val existingTx = txByAlias[txAlias]!!
                    val debitAcc = accountsById[step.str("debitAccountId")!!.lowercase(Locale.ROOT)]!!
                    val creditAcc = accountsById[step.str("creditAccountId")!!.lowercase(Locale.ROOT)]!!
                    val now = step.long("now") ?: 1733500250L
                    val splitIdx = buildSplitIndex()
                    val canConvert = !existingTx.isTransfer && existingTx.isDone &&
                        !splitIdx.isSplitExpense(existingTx.id) &&
                        existingTx.templateId.isBlank() && existingTx.recurringFrequency.isBlank() &&
                        existingTx.id !in attachmentTxIds && existingTx.id !in modifiedRemotelyIds &&
                        BankTransferPairing.isSingleSideConversionConsistent(draft, existingTx, debitAcc.id, creditAcc.id)
                    val token: BankTransferConversionUndoToken? = if (canConvert) {
                        val group = BankTransferDraft.stableId(
                            "bank-transfer-convert|${existingTx.id.lowercase(Locale.ROOT)}|${draft.id.lowercase(Locale.ROOT)}|${debitAcc.id.lowercase(Locale.ROOT)}|${creditAcc.id.lowercase(Locale.ROOT)}"
                        )
                        val dLegId = BankTransferDraft.legId(group, credit = false)
                        val cLegId = BankTransferDraft.legId(group, credit = true)
                        val legs = TransactionOps.newTransfer(
                            TransactionOps.TransferInput(debitAcc.id, debitAcc.name, creditAcc.id, creditAcc.name, draft.amountCents!!, existingTx.date, done = true, notes = ""),
                            groupId = group,
                        ).map { leg ->
                            leg.copy(
                                id = if (leg.type == Amounts.TYPE_EXPENSE) dLegId else cLegId,
                                name = TransferPresentation.DEFAULT_STORED_TITLE,
                            )
                        }
                        transactions.removeAll { it.id == existingTx.id }
                        transactions += legs
                        val memEventId = "convert|${draft.id}|${existingTx.id.lowercase(Locale.ROOT)}"
                        store.markConfirmed(
                            draftId = draft.id,
                            linkedTransactionId = if (draft.direction == "in") cLegId else dLegId,
                            expectedMemoryScope = identity.scope,
                            reinforceMemory = false,
                            rememberMerchantMemory = false,
                            nowEpochSeconds = now,
                        )
                        store.recordLearnedTransferPair(debitAcc.id, creditAcc.id, BankTransferPairing.normalizedCounterparty(draft).takeIf { it.isNotEmpty() }, eventId = memEventId, at = now)
                        BankTransferConversionUndoToken(draft.id, memEventId, dLegId, cLegId, existingTx)
                    } else null

                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag ok", expect.bool("ok")!!, token != null)
                    if (token != null) undoTokenByDraftAlias[draftAlias] = token
                    assertEquals("$tag originalDeleted", expect.bool("originalDeleted")!!, transactions.none { it.id == existingTx.id })
                    assertEquals("$tag transferLegCount", expect.int("transferLegCount")!!, transactions.count { it.isTransfer })
                    assertEquals("$tag draftStatus", expect.str("draftStatus")!!, store.state.value.drafts.first { it.id == draftId }.status.name.lowercase(Locale.ROOT))
                }

                "undoConversion" -> {
                    val draftAlias = step.str("draftAlias")!!
                    val draftId = draftIdByAlias[draftAlias]!!
                    val token = undoTokenByDraftAlias[draftAlias]!!
                    val canUndo = BankTransferPairing.canUndoTransferConversion(token, transactions)
                    if (canUndo) {
                        transactions.removeAll { it.id == token.debitLegId || it.id == token.creditLegId }
                        transactions += token.originalTransaction
                        store.revertDraftToPending(token.draftId, undoEventId = token.memoryEventId)
                    }

                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag ok", expect.bool("ok")!!, canUndo)
                    assertEquals("$tag originalRestored", expect.bool("originalRestored")!!, transactions.any { it.id == token.originalTransaction.id })
                    assertEquals("$tag transferLegCount", expect.int("transferLegCount")!!, transactions.count { it.isTransfer })
                    assertEquals("$tag draftStatus", expect.str("draftStatus")!!, store.state.value.drafts.first { it.id == draftId }.status.name.lowercase(Locale.ROOT))
                }

                "assertManualTransferMatch" -> {
                    val draftId = draftIdByAlias[step.str("draftAlias")!!]!!
                    val snap = store.state.value
                    val draft = snap.activeDrafts.first { it.id == draftId }
                    val rules = BankDraftAccounts(accounts, snap)
                    val match = BankTransferPairing.manualTransferMatch(
                        draft = draft,
                        resolvedAccountId = rules.resolveAssociation(draft).accountId,
                        appCurrency = appCurrency,
                        transactions = transactions,
                        accounts = accounts,
                        snapshot = snap,
                    )
                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag matched", expect.bool("matched")!!, match != null)
                    expect.str("debitAccountId")?.let { assertEquals("$tag debitAccountId", it.lowercase(Locale.ROOT), match?.first?.accountId?.lowercase(Locale.ROOT)) }
                    expect.str("creditAccountId")?.let { assertEquals("$tag creditAccountId", it.lowercase(Locale.ROOT), match?.second?.accountId?.lowercase(Locale.ROOT)) }
                }

                "linkNoticeToManualTransfer" -> {
                    val draftId = draftIdByAlias[step.str("draftAlias")!!]!!
                    val snap = store.state.value
                    val draft = snap.activeDrafts.first { it.id == draftId }
                    val rules = BankDraftAccounts(accounts, snap)
                    val match = BankTransferPairing.manualTransferMatch(
                        draft = draft,
                        resolvedAccountId = rules.resolveAssociation(draft).accountId,
                        appCurrency = appCurrency,
                        transactions = transactions,
                        accounts = accounts,
                        snapshot = snap,
                    )
                    assertNotNull("$tag manual match missing", match)
                    val linkedId = if (draft.direction == "in") match!!.second.id else match!!.first.id
                    store.markConfirmed(
                        draftId = draft.id,
                        linkedTransactionId = linkedId,
                        expectedMemoryScope = identity.scope,
                        reinforceMemory = false,
                        rememberMerchantMemory = false,
                        nowEpochSeconds = step.long("now") ?: 1733500250L,
                    )
                    val expect = step["expect"]!!.jsonObject
                    assertEquals("$tag totalTransactionCount", expect.int("totalTransactionCount")!!, transactions.size)
                    assertEquals("$tag draftStatus", expect.str("draftStatus")!!, store.state.value.drafts.first { it.id == draftId }.status.name.lowercase(Locale.ROOT))
                }

                "assertSingleTransferHint" -> {
                    val draftId = draftIdByAlias[step.str("draftAlias")!!]!!
                    val snap = store.state.value
                    val draft = snap.activeDrafts.first { it.id == draftId }
                    val rules = BankDraftAccounts(accounts, snap)
                    val hint = BankTransferPairing.singleDraftHint(
                        draft = draft,
                        resolvedAccountId = rules.resolveAssociation(draft).accountId,
                        activeAccounts = accounts,
                        learnedTransferPairs = snap.memoryTransferPairs,
                    )
                    val expect = step["expect"]!!.jsonObject
                    when (expect.str("kind")) {
                        "learnedPair" -> {
                            assertTrue("$tag expected LearnedPair, got $hint", hint is BankSingleTransferHint.LearnedPair)
                            assertEquals(
                                "$tag targetAccountId",
                                expect.str("targetAccountId")!!.lowercase(Locale.ROOT),
                                (hint as BankSingleTransferHint.LearnedPair).creditAccountId.lowercase(Locale.ROOT),
                            )
                        }
                        "cardSettlement" -> {
                            assertTrue("$tag expected CardSettlement, got $hint", hint is BankSingleTransferHint.CardSettlement)
                            assertEquals(
                                "$tag targetAccountId",
                                expect.str("targetAccountId")!!.lowercase(Locale.ROOT),
                                (hint as BankSingleTransferHint.CardSettlement).creditCardAccountId.lowercase(Locale.ROOT),
                            )
                        }
                        else -> assertNull("$tag expected null hint", hint)
                    }
                }

                "assertExplicitOwnTransfer" -> {
                    val draftId = draftIdByAlias[step.str("draftAlias")!!]!!
                    val draft = store.state.value.activeDrafts.first { it.id == draftId }
                    assertEquals("$tag suggestsOwnTransfer", step.bool("expectSuggestsOwnTransfer") ?: true, draft.suggestsOwnTransfer)
                    assertEquals("$tag pairCount", step.int("expectPairCount") ?: 0, store.state.value.activeTransferPairs.size)
                }

                "pruneAndReconcile" -> {
                    lastPairing = store.reconcileTransferPairs(
                        accounts = accounts,
                        nowEpochSeconds = step.long("now") ?: 1738770400L,
                        pruneExpired = true,
                    )
                    step.int("expectActivePairCount")?.let {
                        assertEquals("$tag activePairCount", it, store.state.value.activeTransferPairs.size)
                    }
                    step.str("expectSurvivingDraftAlias")?.let { alias ->
                        val survivingId = draftIdByAlias[alias]!!
                        val surviving = store.state.value.activeDrafts.firstOrNull { it.id == survivingId }
                        assertNotNull("$tag surviving draft missing", surviving)
                        if (step.bool("expectSurvivingPairIdNil") == true) {
                            assertNull("$tag surviving pairId should be null", surviving!!.pairId)
                        }
                    }
                }

                else -> error("$tag unsupported op $op")
            }
        }
    }

    @Test
    fun t11ExtendedBlocksRecurringAttachmentsAndRemoteEdit() {
        val accA = AccountEntity("20000000-0000-4000-8000-000000000001", "UniCredit", AccountType.Checking.raw, 50_000L)
        val accB = AccountEntity("20000000-0000-4000-8000-000000000002", "Revolut", AccountType.Checking.raw, 50_000L)
        val accounts = listOf(accA, accB)
        val baseEpoch = 1_733_500_000L
        val draft = BankDraftItem(
            status = BankDraftStatus.PENDING,
            channel = NotificationChannel.ANDROID_NOTIFICATION.wireName,
            sourceId = "com.revolut.revolut",
            sourceLabel = "Revolut",
            direction = "in",
            kind = "transferIn",
            amountCents = 10_000L,
            currency = "EUR",
            displayName = "Bonifico",
            eventAtEpochSeconds = baseEpoch + 120L,
            createdAtEpochSeconds = baseEpoch + 120L,
        )

        val recTx = TransactionEntity(
            id = UUID.randomUUID().toString(), accountId = accA.id, name = "Affitto",
            amountCents = 10_000L, type = Amounts.TYPE_EXPENSE, date = baseEpoch * 1000L,
            isDone = true, recurringFrequency = "mensile", templateId = UUID.randomUUID().toString(),
        )
        val recMatch = BankTransferPairing.singleSideTransferMatch(draft, accB.id, "EUR", listOf(recTx), accounts)
        assertNotNull(recMatch)
        assertFalse(recMatch!!.canConvert)
        assertEquals(BankExistingSingleSideTransferMatch.BlockReason.RECURRING, recMatch.blockReason)

        val attTx = TransactionEntity(
            id = UUID.randomUUID().toString(), accountId = accA.id, name = "Fattura",
            amountCents = 10_000L, type = Amounts.TYPE_EXPENSE, date = baseEpoch * 1000L, isDone = true,
        )
        val attMatch = BankTransferPairing.singleSideTransferMatch(
            draft, accB.id, "EUR", listOf(attTx), accounts, attachmentTransactionIds = setOf(attTx.id)
        )
        assertNotNull(attMatch)
        assertFalse(attMatch!!.canConvert)
        assertEquals(BankExistingSingleSideTransferMatch.BlockReason.ATTACHMENTS, attMatch.blockReason)

        val remTx = TransactionEntity(
            id = UUID.randomUUID().toString(), accountId = accA.id, name = "Bonifico",
            amountCents = 10_000L, type = Amounts.TYPE_EXPENSE, date = baseEpoch * 1000L, isDone = true,
        )
        val remMatch = BankTransferPairing.singleSideTransferMatch(
            draft, accB.id, "EUR", listOf(remTx), accounts, modifiedRemotelyIds = setOf(remTx.id)
        )
        assertNotNull(remMatch)
        assertFalse(remMatch!!.canConvert)
        assertEquals(BankExistingSingleSideTransferMatch.BlockReason.MODIFIED_REMOTELY, remMatch.blockReason)
    }

    @Test
    fun transferStringsPresentInAllSevenLanguages() {
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val requiredKeys = listOf(
            "bank_notif_transfer_pair_title",
            "bank_notif_transfer_pair_badge",
            "bank_notif_transfer_separate",
            "bank_notif_transfer_suggested_banner",
            "bank_notif_transfer_yes_cta",
            "bank_notif_transfer_no_cta",
            "bank_notif_transfer_which_title",
            "bank_notif_transfer_convert_cta",
            "bank_notif_transfer_manual_match",
            "bank_notif_transfer_link_notice_cta",
            "bank_notif_transfer_last_time_hint",
            "bank_notif_transfer_record_fee_toggle",
        )
        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val factory = DocumentBuilderFactory.newInstance()
        for (f in folders) {
            val file = File(resDir, "$f/strings.xml")
            assertTrue("Missing ${file.path}", file.exists())
            val doc = factory.newDocumentBuilder().parse(file)
            val nodes = doc.getElementsByTagName("string")
            val found = mutableMapOf<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val name = n.attributes?.getNamedItem("name")?.nodeValue ?: continue
                found[name] = n.textContent.trim()
            }
            for (key in requiredKeys) {
                assertTrue("Missing or empty '$key' in $f", !found[key].isNullOrBlank())
            }
        }
    }

    @Test
    fun b1UserPromotedPairSurvivesReconcileAndUnblocksOtherUniquePair() = runBlocking {
        val workDir = folder.newFolder("s83g-b1-${UUID.randomUUID()}")
        val db = MemorySqliteTestDatabase(workDir)
        val identity = MemoryIdentity("test-b1")
        val adapter = BankMemoryAdapter(MemoryService(db), { identity })
        val store = BankInboxStore(File(workDir, "bank-inbox-v1.json"), memory = adapter, profilesProvider = { emptyList() })

        val acc1 = AccountEntity("20000000-0000-4000-8000-000000000001", "UniCredit", AccountType.Checking.raw, 100_000L)
        val acc2 = AccountEntity("20000000-0000-4000-8000-000000000002", "Fineco", AccountType.Checking.raw, 100_000L)
        val acc3 = AccountEntity("20000000-0000-4000-8000-000000000003", "Revolut", AccountType.Checking.raw, 100_000L)
        val acc4 = AccountEntity("20000000-0000-4000-8000-000000000004", "N26", AccountType.Checking.raw, 100_000L)
        val accounts = listOf(acc1, acc2, acc3, acc4)
        store.refreshMemory(LedgerState(accounts = accounts), identity, indexHistory = false)
        store.setEnabled(true)
        assertTrue(store.saveConnection(acc1.id, BankNotificationConnection(true, "com.unicredit"), allowReading = true))
        assertTrue(store.saveConnection(acc2.id, BankNotificationConnection(true, "com.fineco"), allowReading = true))
        assertTrue(store.saveConnection(acc3.id, BankNotificationConnection(true, "com.revolut.revolut"), allowReading = true))
        assertTrue(store.saveConnection(acc4.id, BankNotificationConnection(true, "de.number26.n26"), allowReading = true))

        val base = 1_733_500_000L
        val d1 = store.ingest(NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, "com.unicredit", "UniCredit", "Bonifico disposto", "", "Bonifico disposto di 50,00 EUR", base), appCurrency = "EUR", nowEpochSeconds = base, allowGenericSources = true)!!
        val d2 = store.ingest(NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, "com.fineco", "Fineco", "Bonifico disposto", "", "Bonifico disposto di 50,00 EUR", base + 7_200), appCurrency = "EUR", nowEpochSeconds = base + 7_200, allowGenericSources = true)!!
        val d3 = store.ingest(NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, "com.revolut.revolut", "Revolut", "Bonifico ricevuto", "", "Hai ricevuto un bonifico di 50,00 EUR", base + 120), appCurrency = "EUR", nowEpochSeconds = base + 120, allowGenericSources = true)!!
        val d4 = store.ingest(NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, "de.number26.n26", "N26", "Bonifico ricevuto", "", "Hai ricevuto un bonifico di 50,00 EUR", base + 7_320), appCurrency = "EUR", nowEpochSeconds = base + 7_320, allowGenericSources = true)!!

        val initial = store.reconcileTransferPairs(accounts, nowEpochSeconds = base + 7_400)
        assertTrue(initial.activePairs.isEmpty())
        assertTrue(initial.ambiguousChoices.isNotEmpty())

        store.promoteDraftsAsTransferPair(d1.id, d3.id, nowEpochSeconds = base + 7_410)
        val after = store.reconcileTransferPairs(accounts, nowEpochSeconds = base + 7_420)
        val pid13 = BankTransferPairing.pairId(d1.id, d3.id)
        val pid24 = BankTransferPairing.pairId(d2.id, d4.id)
        val p13 = after.activePairs.firstOrNull { it.id == pid13 }
        assertNotNull(p13)
        assertEquals(BankTransferPairState.FUSED, p13!!.state)
        assertEquals(BankTransferPairReason.USER_PROMOTED, p13.reason)
        val p24 = after.activePairs.firstOrNull { it.id == pid24 }
        assertNotNull(p24)
        assertEquals(BankTransferPairState.PROPOSED, p24!!.state)
        assertTrue(after.ambiguousChoices.isEmpty())

        store.dismissDraft(d1.id)
        val afterDismiss = store.reconcileTransferPairs(accounts, nowEpochSeconds = base + 230)
        assertNull(afterDismiss.activePairs.firstOrNull { it.id == pid13 })
    }

    @Test
    fun b2CanUndoTransferConversionRequiresBothLegsAndNoOriginal() {
        val accA = "20000000-0000-4000-8000-000000000001"
        val accB = "20000000-0000-4000-8000-000000000002"
        val orig = TransactionEntity(
            id = "10000000-0000-4000-8000-000000000001",
            accountId = accA,
            name = "Bonifico",
            amountCents = 10_000L,
            type = Amounts.TYPE_EXPENSE,
            category = "Altro",
            date = 1_733_500_000_000L,
            isDone = true,
        )
        val debitLeg = TransactionEntity(
            id = "10000000-0000-4000-8000-000000000002",
            accountId = accA,
            name = TransferPresentation.DEFAULT_STORED_TITLE,
            amountCents = 10_000L,
            type = Amounts.TYPE_EXPENSE,
            category = "Giroconto",
            date = 1_733_500_000_000L,
            isDone = true,
            isTransfer = true,
            transferGroupId = "grp-1",
        )
        val creditLeg = TransactionEntity(
            id = "10000000-0000-4000-8000-000000000003",
            accountId = accB,
            name = TransferPresentation.DEFAULT_STORED_TITLE,
            amountCents = 10_000L,
            type = Amounts.TYPE_INCOME,
            category = "Giroconto",
            date = 1_733_500_000_000L,
            isDone = true,
            isTransfer = true,
            transferGroupId = "grp-1",
        )
        val token = BankTransferConversionUndoToken(
            draftId = "draft-1",
            memoryEventId = "ev-1",
            debitLegId = debitLeg.id,
            creditLegId = creditLeg.id,
            originalTransaction = orig,
        )

        // Entrambi i lati presenti e originale assente -> true
        assertTrue(BankTransferPairing.canUndoTransferConversion(token, listOf(debitLeg, creditLeg)))
        // Dopo il primo Annulla (lati rimossi, originale presente) -> false (idempotente)
        assertFalse(BankTransferPairing.canUndoTransferConversion(token, listOf(orig)))
        // Solo un lato presente -> false
        assertFalse(BankTransferPairing.canUndoTransferConversion(token, listOf(debitLeg)))
        assertFalse(BankTransferPairing.canUndoTransferConversion(token, listOf(creditLeg)))
        // Originale già presente insieme ai 2 lati -> false
        assertFalse(BankTransferPairing.canUndoTransferConversion(token, listOf(debitLeg, creditLeg, orig)))
        // Lista vuota -> false
        assertFalse(BankTransferPairing.canUndoTransferConversion(token, emptyList()))
    }

    @Test
    fun m2SingleSideConversionConsistentValidatesTypeAndAccount() {
        val accA = "20000000-0000-4000-8000-000000000001"
        val accB = "20000000-0000-4000-8000-000000000002"
        val inDraft = BankDraftItem(
            status = BankDraftStatus.PENDING,
            channel = NotificationChannel.ANDROID_NOTIFICATION.wireName,
            sourceId = "com.revolut.revolut",
            sourceLabel = "Revolut",
            direction = "in",
            kind = "transferIn",
            amountCents = 8_000L,
            currency = "EUR",
            displayName = "Bonifico",
            eventAtEpochSeconds = 1_733_500_060L,
            createdAtEpochSeconds = 1_733_500_060L,
        )
        val outDraft = inDraft.copy(sourceId = "com.unicredit", sourceLabel = "UniCredit", direction = "out", kind = "transferOut")

        val expenseOnA = TransactionEntity(id = "tx-1", accountId = accA, name = "Uscita", amountCents = 8_000L, type = Amounts.TYPE_EXPENSE, date = 1_733_500_000_000L, isDone = true)
        val expenseOnB = expenseOnA.copy(id = "tx-2", accountId = accB)
        val incomeOnA = expenseOnA.copy(id = "tx-3", type = Amounts.TYPE_INCOME)
        val incomeOnB = expenseOnB.copy(id = "tx-4", type = Amounts.TYPE_INCOME)
        val noAccount = expenseOnA.copy(id = "tx-5", accountId = null)

        // Draft IN: richiede E = EXPENSE su debit (accA)
        assertTrue(BankTransferPairing.isSingleSideConversionConsistent(inDraft, expenseOnA, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(inDraft, incomeOnA, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(inDraft, expenseOnB, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(inDraft, noAccount, accA, accB))

        // Draft OUT: richiede E = INCOME su credit (accB)
        assertTrue(BankTransferPairing.isSingleSideConversionConsistent(outDraft, incomeOnB, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(outDraft, expenseOnB, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(outDraft, incomeOnA, accA, accB))
        assertFalse(BankTransferPairing.isSingleSideConversionConsistent(outDraft, noAccount, accA, accB))
    }

    @Test
    fun m3FeeStringsPresentInAllSevenLanguagesAndCategoryCoherent() {
        val folders = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val resDir = listOf(File("src/main/res"), File("app/src/main/res")).first { it.isDirectory }
        val factory = DocumentBuilderFactory.newInstance()
        for (f in folders) {
            val file = File(resDir, "$f/strings.xml")
            val doc = factory.newDocumentBuilder().parse(file)
            val nodes = doc.getElementsByTagName("string")
            val found = mutableMapOf<String, String>()
            for (i in 0 until nodes.length) {
                val n = nodes.item(i)
                val name = n.attributes?.getNamedItem("name")?.nodeValue ?: continue
                found[name] = n.textContent.trim()
            }
            assertTrue("Missing bank_notif_transfer_fee_name in $f", !found["bank_notif_transfer_fee_name"].isNullOrBlank())
            assertTrue("Missing bank_notif_transfer_fee_category in $f", !found["bank_notif_transfer_fee_category"].isNullOrBlank())
        }

        val defaultCategories = listOf(
            CategoryEntity(id = "c1", name = "Cibo", icon = "fork.knife", isDefault = true, sortOrder = 0),
            CategoryEntity(id = "c2", name = "Altro", icon = "tray.fill", isDefault = true, sortOrder = 13),
        )
        // Senza categoria Commissioni -> ripiega su "Altro" (coerente con le categorie esistenti)
        val (fallbackName, fallbackIcon) = BankTransferPairing.resolveFeeCategory(defaultCategories, "Commissioni", "Fees")
        assertEquals("Altro", fallbackName)
        assertEquals("tray.fill", fallbackIcon)

        // Con categoria personalizzata "Commissioni" -> usa quella esistente
        val withItalianFee = defaultCategories + CategoryEntity(id = "c3", name = "Commissioni", icon = "percent", isDefault = false, sortOrder = 20)
        val (itName, itIcon) = BankTransferPairing.resolveFeeCategory(withItalianFee, "Commissioni", "Fees")
        assertEquals("Commissioni", itName)
        assertEquals("percent", itIcon)

        // Con categoria personalizzata localizzata "Fees" -> usa quella esistente
        val withEnglishFee = defaultCategories + CategoryEntity(id = "c4", name = "Fees", icon = "percent", isDefault = false, sortOrder = 21)
        val (enName, enIcon) = BankTransferPairing.resolveFeeCategory(withEnglishFee, "Commissioni", "Fees")
        assertEquals("Fees", enName)
        assertEquals("percent", enIcon)
    }

    @Test
    fun m5PairForConfirmationRejectsRejectedAndMissingPairs() {
        val activePair = BankTransferPair(
            id = "p1",
            debitDraftId = "d1",
            creditDraftId = "d2",
            tier = BankTransferPairTier.FUSED,
            reason = BankTransferPairReason.SELF_COUNTERPARTY,
            state = BankTransferPairState.FUSED,
            createdAtEpochSeconds = 1_733_500_000L,
        )
        val rejectedPair = activePair.copy(state = BankTransferPairState.REJECTED, rejectedAtEpochSeconds = 1_733_500_100L)
        val confirmedPair = activePair.copy(state = BankTransferPairState.CONFIRMED)

        // Coppia attiva nello snapshot -> consentita
        val snapActive = BankInboxSnapshot(transferPairs = listOf(activePair))
        assertNotNull(BankTransferPairing.pairForConfirmation(snapActive, activePair, hasExistingLegs = false))

        // Coppia rifiutata nello snapshot (chiamata con copia stale activePair) -> rifiutata
        val snapRejected = BankInboxSnapshot(transferPairs = listOf(rejectedPair))
        assertNull(BankTransferPairing.pairForConfirmation(snapRejected, activePair, hasExistingLegs = false))
        assertNull(BankTransferPairing.pairForConfirmation(snapRejected, activePair, hasExistingLegs = true))

        // Coppia assente dallo snapshot -> rifiutata
        val snapEmpty = BankInboxSnapshot(transferPairs = emptyList())
        assertNull(BankTransferPairing.pairForConfirmation(snapEmpty, activePair, hasExistingLegs = false))

        // Coppia già confermata: ammessa solo per idempotenza T21 con existingLegs presenti
        val snapConfirmed = BankInboxSnapshot(transferPairs = listOf(confirmedPair))
        assertNull(BankTransferPairing.pairForConfirmation(snapConfirmed, activePair, hasExistingLegs = false))
        assertNotNull(BankTransferPairing.pairForConfirmation(snapConfirmed, activePair, hasExistingLegs = true))
    }
}
