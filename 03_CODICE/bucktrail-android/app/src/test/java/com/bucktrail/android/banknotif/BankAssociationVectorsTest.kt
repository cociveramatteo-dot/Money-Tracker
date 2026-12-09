package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.domain.AccountType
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
import java.util.UUID

class BankAssociationVectorsTest {
    @get:Rule val folder = TemporaryFolder()

    private fun repoRoot(): File {
        var dir: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
        while (dir != null) {
            if (File(dir, "MoneyTrackerTests/Fixtures/bank-association-vectors-v1.json").exists()) {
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

    @Test
    fun vectorsFileIdenticalAcrossPlatforms() {
        val root = repoRoot()
        val iosFile = File(root, "MoneyTrackerTests/Fixtures/bank-association-vectors-v1.json")
        val androidFile = File(root, "03_CODICE/bucktrail-android/app/src/test/resources/bank-association-vectors-v1.json")
        assertTrue("iOS fixture missing", iosFile.exists())
        assertTrue("Android fixture missing", androidFile.exists())
        assertEquals(
            "bank-association-vectors-v1.json must remain byte-for-byte identical between iOS and Android",
            sha256(iosFile),
            sha256(androidFile),
        )
    }

    @Test
    fun runAllSharedAssociationAndWalletVectors() = runBlocking {
        val raw = requireNotNull(
            javaClass.classLoader?.getResourceAsStream("bank-association-vectors-v1.json")
        ).bufferedReader(Charsets.UTF_8).readText()
        val rootObj = Json.parseToJsonElement(raw).jsonObject
        val scenarios = rootObj["scenarios"]!!.jsonArray.map { it.jsonObject }

        val requiredIds = (1..15).map { "A%02d".format(it) } + (1..11).map { "W%02d".format(it) }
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
        val workDir = folder.newFolder("s83w-$scenarioId-${UUID.randomUUID()}")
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
                initialBalanceCents = 0L,
                isArchived = a.bool("archived") == true,
            )
        }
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

        val draftIdsByAlias = mutableMapOf<String, String>()
        val activeDigitalIds = BankAccountIdentity.eligible(accounts).filterNot { it.isArchived }.map { it.id }.toSet()
        val steps = scenario["steps"]!!.jsonArray.map { it.jsonObject }

        steps.forEachIndexed { idx, step ->
            val op = step.str("op")!!
            val tag = "[$scenarioId step $idx $op]"
            when (op) {
                "saveLink" -> {
                    val src = step.str("sourceId")!!
                    val kind = BankIdentifierKind.fromWire(step.str("kind"))!!
                    val suffix = step.str("suffix").orEmpty()
                    val accId = step.str("accountId")!!
                    val at = step.long("at") ?: 1_733_500_000L
                    when (step.str("state") ?: "verified") {
                        "verified" -> {
                            val ok = store.saveAccountLink(
                                BankAccountLink(
                                    id = UUID.randomUUID().toString(),
                                    sourceId = src,
                                    kind = kind,
                                    suffix = suffix.takeUnless { kind == BankIdentifierKind.SOURCE_ONLY },
                                    accountId = accId,
                                    verified = true,
                                    enabled = step.bool("enabled") ?: true,
                                    updatedAtEpochSeconds = at,
                                )
                            )
                            assertTrue("$tag saveAccountLink verified failed", ok)
                        }
                        "assumed" -> {
                            val ok = store.recordAssumedIdentifierLink(
                                sourceId = src,
                                kind = kind,
                                suffix = suffix,
                                accountId = accId,
                                eventId = "seed|$scenarioId|$idx",
                                nowEpochSeconds = at,
                            )
                            assertTrue("$tag recordAssumedIdentifierLink failed", ok)
                        }
                        else -> {
                            val ok = store.saveAccountLink(
                                BankAccountLink(
                                    id = UUID.randomUUID().toString(),
                                    sourceId = src,
                                    kind = kind,
                                    suffix = suffix.takeUnless { kind == BankIdentifierKind.SOURCE_ONLY },
                                    accountId = accId,
                                    verified = false,
                                    enabled = step.bool("enabled") ?: true,
                                    updatedAtEpochSeconds = at,
                                )
                            )
                            assertTrue("$tag saveAccountLink observed failed", ok)
                        }
                    }
                }

                "setWalletEnabled" -> {
                    val ok = store.setWalletEnabled(
                        accountId = step.str("accountId")!!,
                        enabled = step.bool("enabled") ?: true,
                        walletSourceId = step.str("walletSourceId") ?: BankAccountIdentity.APPLE_WALLET_SOURCE_ID,
                        customLast4 = step.str("customLast4"),
                        nowEpochSeconds = step.long("at") ?: 1_733_500_000L,
                    )
                    assertTrue("$tag setWalletEnabled failed", ok)
                }

                "ingest" -> {
                    val channel = NotificationChannel.fromWire(step.str("channel") ?: "androidNotification")
                    val sourceId = step.str("sourceId")!!
                    val env = NotificationEnvelope(
                        channel = channel,
                        sourceId = sourceId,
                        sourceLabel = step.str("sourceLabel") ?: sourceId,
                        title = step.str("title").orEmpty(),
                        subtitle = "",
                        body = step.str("body").orEmpty(),
                        postedAtEpochSeconds = step.long("at") ?: 1_733_500_000L,
                        instrumentHint = step.str("instrumentHint"),
                    )
                    val draft = store.ingest(
                        envelope = env,
                        appCurrency = "EUR",
                        nowEpochSeconds = step.long("at") ?: 1_733_500_000L, allowGenericSources = true
                    )
                    assertNotNull("$tag ingest returned null", draft)
                    step.str("draftAlias")?.let { draftIdsByAlias[it] = draft!!.id }
                    step.str("expectStatus")?.let { expStatus ->
                        assertEquals("$tag status mismatch", expStatus, draft!!.status.name.lowercase())
                    }
                    if ("expectAmountCents" in step) {
                        assertEquals("$tag amountCents mismatch", step.long("expectAmountCents"), draft!!.amountCents)
                    }
                    (step["expectIdentifiers"] as? JsonArray)?.let { expArr ->
                        val expected = expArr.map { el ->
                            val o = el.jsonObject
                            o.str("kind")!! to o.str("suffix")!!
                        }
                        val actual = draft!!.accountEvidence?.localIdentifiers.orEmpty().map { it.kind.wire to it.suffix }
                        assertEquals("$tag identifiers mismatch", expected, actual)
                    }
                }

                "resolve" -> {
                    val alias = step.str("draftAlias")!!
                    val draftId = draftIdsByAlias[alias]!!
                    val snap = store.state.value
                    val draft = snap.drafts.first { it.id == draftId }
                    val now = step.long("now") ?: 1_733_500_000L
                    val rules = BankDraftAccounts(accounts, snap)
                    val assoc = rules.resolveAssociation(draft, nowEpochSeconds = now)
                    val exp = step["expect"]!!.jsonObject
                    assertEquals("$tag state mismatch", exp.str("state"), assoc.state.wire)
                    if ("accountId" in exp) {
                        assertEquals("$tag accountId mismatch", exp.str("accountId"), assoc.accountId)
                    }
                    exp.bool("locked")?.let { assertEquals("$tag locked mismatch", it, assoc.locked) }
                    exp.bool("consolidated")?.let { assertEquals("$tag consolidated mismatch", it, assoc.consolidated) }
                    exp.bool("eligibleForConfirmAll")?.let {
                        assertEquals("$tag eligibleForConfirmAll mismatch", it, !rules.isExcludedFromConfirmAll(draft, now))
                    }
                    exp.str("reason")?.let { assertEquals("$tag reason mismatch", it, assoc.reason?.wire) }
                    (exp["candidates"] as? JsonArray)?.let { arr ->
                        assertEquals("$tag candidates mismatch", arr.map { it.jsonPrimitive.content }, assoc.candidates)
                    }
                    exp.bool("scopeEmpty")?.let { assertEquals("$tag scopeEmpty mismatch", it, assoc.scopeEmpty) }
                    exp.bool("suggestLinkToSource")?.let {
                        assertEquals("$tag suggestLinkToSource mismatch", it, assoc.suggestLinkToSource)
                    }
                    exp.str("inlineQuestionKind")?.let { qKind ->
                        assertEquals("confirmIdentifier", qKind)
                        val q = assoc.inlineQuestion
                        assertNotNull("$tag expected inlineQuestion", q)
                        assertEquals("$tag question suffix mismatch", exp.str("inlineQuestionSuffix"), q!!.identifier.suffix)
                        assertEquals("$tag question accountId mismatch", exp.str("inlineQuestionAccountId"), q.accountId)
                    }
                }

                "confirm" -> {
                    val alias = step.str("draftAlias")!!
                    val draftId = draftIdsByAlias[alias]!!
                    val chosenId = step.str("accountId")!!
                    val at = step.long("at") ?: 1_733_500_000L
                    val snap = store.state.value
                    val draft = snap.drafts.first { it.id == draftId }
                    val rules = BankDraftAccounts(accounts, snap)
                    val assoc = rules.resolveAssociation(draft, nowEpochSeconds = at)
                    val contradictedVerified = step.bool("allowOverrideVerified") == true &&
                        assoc.state == BankAssociationState.VERIFIED && assoc.accountId != chosenId
                    val reinforcedProbable = assoc.state == BankAssociationState.PROBABLE && assoc.accountId == chosenId
                    val contradictedProbable = assoc.state == BankAssociationState.PROBABLE &&
                        assoc.accountId != null && assoc.accountId != chosenId
                    store.markConfirmed(
                        draftId = draftId,
                        linkedTransactionId = UUID.randomUUID().toString(),
                        accountId = chosenId,
                        nowEpochSeconds = at,
                        rememberMerchantMemory = false,
                        rememberIdentifier = step.bool("rememberIdentifier") == true,
                        linkAccountToSource = step.bool("linkAccountToSource") == true,
                        contradictedVerifiedAccount = contradictedVerified,
                        reinforcedProbableAccount = reinforcedProbable,
                        contradictedProbableAccount = contradictedProbable,
                        expectedProbableAccountId = assoc.accountId.takeIf { contradictedProbable },
                    )
                }

                "answerInlineQuestion" -> {
                    val accept = step.bool("accept") == true
                    val at = step.long("at") ?: 1_733_500_000L
                    val snap = store.state.value
                    val rules = BankDraftAccounts(accounts, snap)
                    val bankAlias = step.str("bankAlias")
                    val draftAlias = step.str("draftAlias")
                    if (bankAlias != null && draftAlias != null) {
                        val wId = draftIdsByAlias[draftAlias]!!
                        val bId = draftIdsByAlias[bankAlias]!!
                        val pair = rules.walletPairs().first { it.walletDraftId == wId && it.bankDraftId == bId }
                        val q = requireNotNull(pair.deviceCardQuestion)
                        if (accept) {
                            val ok = store.verifyIdentifierLink(
                                sourceId = q.walletSourceId,
                                kind = BankIdentifierKind.WALLET_CARD,
                                suffix = q.walletSuffix,
                                accountId = q.bankAccountId,
                                eventId = "w04|$wId|$bId",
                                nowEpochSeconds = at,
                            )
                            assertTrue("$tag W04 verifyIdentifierLink failed", ok)
                        }
                    } else if (draftAlias != null) {
                        val draftId = draftIdsByAlias[draftAlias]!!
                        val draft = snap.drafts.first { it.id == draftId }
                        val q = requireNotNull(rules.resolveAssociation(draft, nowEpochSeconds = at).inlineQuestion)
                        if (accept) {
                            val ok = store.verifyIdentifierLink(
                                sourceId = draft.sourceId,
                                kind = q.identifier.kind,
                                suffix = q.identifier.suffix,
                                accountId = q.accountId,
                                eventId = "a05|$draftId",
                                nowEpochSeconds = at,
                            )
                            assertTrue("$tag A05 verifyIdentifierLink failed", ok)
                        }
                    }
                }

                "checkWalletPair" -> {
                    val wId = draftIdsByAlias[step.str("walletAlias")!!]!!
                    val bId = draftIdsByAlias[step.str("bankAlias")!!]!!
                    val now = step.long("now") ?: 1_733_500_000L
                    val pairs = store.reconcileWalletPairs(activeDigitalIds, nowEpochSeconds = now)
                    val pair = pairs.firstOrNull { it.walletDraftId == wId && it.bankDraftId == bId }
                    val exp = step["expect"]!!.jsonObject
                    assertEquals("$tag paired mismatch", exp.bool("paired") == true, pair != null)
                    if (pair != null) {
                        exp.str("kind")?.let { assertEquals("$tag pair kind mismatch", it, pair.kind.wire) }
                        exp.bool("walletCardAutoVerified")?.let {
                            assertEquals("$tag autoVerify mismatch", it, pair.autoVerifyWalletSuffix != null)
                        }
                        exp.str("questionKind")?.let { qKind ->
                            assertEquals("linkDeviceCard", qKind)
                            val q = pair.deviceCardQuestion
                            assertNotNull("$tag expected deviceCardQuestion", q)
                            assertEquals("$tag walletSuffix mismatch", exp.str("walletSuffix"), q!!.walletSuffix)
                            assertEquals("$tag bankSuffix mismatch", exp.str("bankSuffix"), q.bankSuffix)
                            assertEquals("$tag bankAccountId mismatch", exp.str("bankAccountId"), q.bankAccountId)
                        }
                        exp.bool("conflictOnBoth")?.let {
                            assertEquals("$tag conflictOnBoth mismatch", it, pair.conflictOnBoth)
                        }
                        exp.bool("excludedFromConfirmAll")?.let { excluded ->
                            val snap = store.state.value
                            val rules = BankDraftAccounts(accounts, snap)
                            val wDraft = snap.drafts.first { it.id == wId }
                            val bDraft = snap.drafts.first { it.id == bId }
                            assertEquals("$tag wallet excluded mismatch", excluded, rules.isExcludedFromConfirmAll(wDraft, now))
                            assertEquals("$tag bank excluded mismatch", excluded, rules.isExcludedFromConfirmAll(bDraft, now))
                        }
                    }
                }

                "keepOneWalletPair" -> {
                    val wId = draftIdsByAlias[step.str("walletAlias")!!]!!
                    val bId = draftIdsByAlias[step.str("bankAlias")!!]!!
                    val kept = store.keepOneWalletPair(wId, bId, nowEpochSeconds = step.long("at") ?: 1_733_500_000L)
                    assertNotNull("$tag keepOneWalletPair returned null", kept)
                    step.str("expectKeptAlias")?.let { assertEquals(draftIdsByAlias[it], kept!!.id) }
                    step.str("expectKeptDisplayName")?.let { expName ->
                        assertEquals("$tag inherited displayName mismatch", expName, kept!!.displayName)
                        assertTrue("$tag expected merchantInheritedFromWallet", kept.merchantInheritedFromWallet)
                    }
                    val snap = store.state.value
                    val walletDraft = snap.drafts.first { it.id == wId }
                    step.str("expectWalletStatus")?.let {
                        assertEquals("$tag wallet status mismatch", it, walletDraft.status.name.lowercase())
                    }
                    step.str("expectWalletDuplicateOfAlias")?.let {
                        assertEquals("$tag wallet duplicateOfId mismatch", draftIdsByAlias[it], walletDraft.duplicateOfId)
                    }
                }

                "checkMemoryLink" -> {
                    val src = step.str("sourceId")!!
                    val kind = BankIdentifierKind.fromWire(step.str("kind"))!!
                    val suffix = step.str("suffix").orEmpty()
                    val accId = step.str("accountId")!!
                    val actual = store.accountLinkState(src, kind, suffix, accId)
                    val expected = step.str("expectState") ?: "none"
                    if (expected == "none") {
                        assertNull("$tag expected no link, got $actual", actual)
                    } else {
                        assertEquals("$tag link state mismatch", expected, actual)
                    }
                }

                "checkScope" -> {
                    val src = step.str("sourceId")!!
                    val rules = BankDraftAccounts(accounts, store.state.value)
                    val actual = rules.scopeAccountIds(src)
                    val expected = (step["expectAccountIds"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content }.toSet()
                    assertEquals("$tag scope mismatch", expected, actual)
                }

                "checkDraft" -> {
                    val alias = step.str("draftAlias")!!
                    val draftId = draftIdsByAlias[alias]!!
                    val draft = store.state.value.drafts.first { it.id == draftId }
                    step.str("expectStatus")?.let {
                        assertEquals("$tag draft status mismatch", it, draft.status.name.lowercase())
                    }
                    if ("expectAmountCents" in step) {
                        assertEquals("$tag draft amountCents mismatch", step.long("expectAmountCents"), draft.amountCents)
                    }
                    step.bool("expectAmountUpdated")?.let {
                        assertEquals("$tag amountUpdated mismatch", it, draft.amountUpdated)
                    }
                }

                else -> error("Unknown step op: $op")
            }
        }
    }

    @Test
    fun walletInstrumentHintParsingAndTransferExclusion() = runBlocking {
        assertEquals(
            BankIdentifier(BankIdentifierKind.WALLET_CARD, "1234"),
            BankAccountIdentity.walletIdentifier("UniCredit ••1234"),
        )
        assertEquals(
            BankIdentifier(BankIdentifierKind.ALIAS, "REVOLUT"),
            BankAccountIdentity.walletIdentifier("Revolut"),
        )
        assertNull(BankAccountIdentity.walletIdentifier("IT60X0542811101000000123456"))

        val workDir = folder.newFolder("s83w-tr-${UUID.randomUUID()}")
        val store = BankInboxStore(File(workDir, "inbox.json")) { emptyList() }
        val a = AccountEntity(id = "a", name = "UniCredit")
        val b = AccountEntity(id = "b", name = "Revolut")
        val now = 1_733_500_000L
        val w = store.ingest(
            NotificationEnvelope(
                channel = NotificationChannel.IOS_WALLET,
                sourceId = "wallet",
                sourceLabel = "Apple Wallet",
                title = "Apple Pay",
                subtitle = "",
                body = "Pagamento 100,00 EUR presso Revolut",
                postedAtEpochSeconds = now,
                instrumentHint = "UniCredit ••1234",
            ),
            nowEpochSeconds = now, allowGenericSources = true
        )
        assertNotNull(w)
        assertNull(BankAccountIdentity.reciprocal(w!!, store.state.value, listOf(a, b)))
    }

    @Test
    fun all35NewLocalizationKeysExistInAll7AndroidLanguages() {
        val root = repoRoot()
        val dirs = listOf("values", "values-en", "values-de", "values-es", "values-fr", "values-ja", "values-b+zh+Hans")
        val keys = listOf(
            "bank_accounts_wallet_card", "bank_accounts_wallet_alias", "bank_accounts_assumed",
            "bank_notif_probable_badge", "bank_notif_probable_progress", "bank_notif_probable_unique_source",
            "bank_notif_probable_wallet_assumed", "bank_notif_probable_observed", "bank_notif_inline_card_question",
            "bank_notif_inline_alias_question", "bank_notif_inline_yes_remember", "bank_notif_inline_change_account",
            "bank_notif_confirm_all_excluded", "bank_notif_other_account", "bank_notif_link_account_to_source",
            "bank_notif_remember_card_suffix", "bank_notif_remember_alias", "bank_notif_amount_updated",
            "bank_wallet_toggle_title", "bank_wallet_toggle_hint", "bank_wallet_linked_digits",
            "bank_wallet_custom_last4", "bank_wallet_pair_excluded_banner", "bank_wallet_pair_title",
            "bank_wallet_pair_possible_title", "bank_wallet_pair_keep_badge", "bank_wallet_pair_merchant_inherited",
            "bank_wallet_pair_dup_subtitle", "bank_wallet_pair_dup_verified_subtitle", "bank_wallet_pair_keep_one",
            "bank_wallet_pair_separate", "bank_wallet_device_question", "bank_wallet_device_yes_keep",
            "bank_wallet_device_no", "bank_wallet_pair_conflict",
        )
        for (dir in dirs) {
            val file = File(root, "03_CODICE/bucktrail-android/app/src/main/res/$dir/strings.xml")
            assertTrue("Missing $dir/strings.xml", file.exists())
            val xml = file.readText(Charsets.UTF_8)
            for (key in keys) {
                val pattern = Regex("""<string name="$key">([^<]+)</string>""")
                val m = pattern.find(xml)
                assertNotNull("Missing key '$key' in $dir/strings.xml", m)
                assertFalse("Empty key '$key' in $dir/strings.xml", m!!.groupValues[1].isBlank())
            }
        }
    }
}
