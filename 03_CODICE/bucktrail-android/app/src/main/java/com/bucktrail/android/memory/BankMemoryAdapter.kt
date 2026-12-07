package com.bucktrail.android.memory

import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankAccountLink
import com.bucktrail.android.banknotif.BankAssociationEdge
import com.bucktrail.android.banknotif.BankCardLink
import com.bucktrail.android.banknotif.BankIdentifier
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInboxSnapshot
import com.bucktrail.android.banknotif.StoredMerchantMemory
import com.bucktrail.android.banknotif.StoredUserRule
import com.bucktrail.android.banknotif.ownsDraft
import com.bucktrail.android.banknotif.engine.MerchantNameCleaner
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import java.io.IOException
import java.util.Locale

data class BankMemoryLearning(
    val scope: String,
    val links: List<BankAccountLink>,
    val title: String?,
    val categoryId: String?,
    val direction: String,
    val rememberMerchant: Boolean,
    val chosenAccountId: String? = null,
    val sourceId: String? = null,
    val identifiers: List<BankIdentifier> = emptyList(),
    val rememberIdentifier: Boolean = false,
    val linkAccountToSource: Boolean = false,
    val contradictedVerifiedAccount: Boolean = false,
    val reinforcedProbableAccount: Boolean = false,
    val contradictedProbableAccount: Boolean = false,
    val expectedProbableAccountId: String? = null,
)

data class BankLinkActivity(val lastSeen: Long?, val suspended: Boolean)

internal class BankMemoryAdapter(
    val service: MemoryService,
    val identity: () -> MemoryIdentity,
    val recovered: () -> Unit = {},
) {
    private var categories: List<CategoryEntity> = emptyList()
    private var directoryScope: String? = null
    private var latestHistory: Pair<MemoryIdentity, List<MemoryHistoryEntry>>? = null
    private val historyLock = Any()
    private var indexedHistory: Pair<MemoryIdentity, List<MemoryHistoryEntry>>? = null

    fun <T> write(expected: MemoryIdentity, action: (MemoryGraph) -> T): T? = service.write(expected) { graph ->
        if (identity() != expected) throw IOException("Memory scope changed")
        action(graph).also {
            if (identity() != expected) throw IOException("Memory scope changed")
        }
    }

    fun initialize(identity: MemoryIdentity, legacy: BankInboxSnapshot, importLegacy: Boolean): Boolean {
        val scope = identity.scope ?: return false
        val available = write(identity) { graph ->
            if (graph.meta("legacy_import_v1") == null) {
                if (importLegacy) {
                    importLegacy(graph, legacy, if (directoryScope == scope) categories else emptyList())
                    graph.prune()
                }
                graph.putMeta("legacy_import_v1", "1")
            }
            val showNotice = graph.meta("recovered") == "1"
            if (showNotice) graph.putMeta("recovered", "0")
            showNotice
        } ?: return false
        if (available) {
            invalidateHistory()
            recovered()
        }
        return true
    }

    private fun importLegacy(graph: MemoryGraph, legacy: BankInboxSnapshot, categories: List<CategoryEntity>) {
        val legacyCards = legacy.cardLinks.mapNotNull { card ->
            BankAccountLink(
                id = "legacy-card:${card.sourceId}:${card.last4}:${card.accountId}",
                sourceId = card.sourceId,
                kind = if (card.last4 == null) BankIdentifierKind.SOURCE_ONLY else BankIdentifierKind.CARD,
                suffix = card.last4, accountId = card.accountId, verified = true,
            ).validated()
        }
        val typed = legacy.accountLinks.mapNotNull(BankAccountLink::validated)
        val links = (typed + legacyCards).distinctBy(::accountEdge)
        for (link in links) {
            graph.record(accountEdge(link), MemoryEvent("legacy:${link.id}", link.updatedAtEpochSeconds, when {
                link.suspended -> EvidenceKind.LEGACY_SUSPENDED
                link.verified -> EvidenceKind.LEGACY_VERIFIED
                else -> EvidenceKind.LEGACY
            }), link.payload())
        }
        for (merchant in legacy.merchantMemory) {
            val party = safeParty(merchant.merchantKey) ?: continue
            val event = MemoryEvent("legacy:title:${party.key}", merchant.updatedAtEpochSeconds, EvidenceKind.LEGACY_VERIFIED)
            safeTitle(merchant.customName)?.let { graph.record(MemoryLink(party, MemoryNode.title(it), "titled"), event) }
            val target = legacyCategory(merchant.categoryName, categories) ?: continue
            for (direction in listOf("in", "out")) {
                graph.record(MemoryLink(party, target, "categorized", "dir=$direction"), event)
            }
        }
        for (rule in legacy.userRules) {
            val keyword = safeTitle(rule.containsKeyword) ?: continue
            val source = BankAccountIdentity.sourceKey(rule.sourceId)
            if (source.isBlank()) continue
            val key = MemoryNode("phrase", keyword, source)
            val target = legacyCategory(rule.categoryName, categories) ?: MemoryNode("rule", rule.kind)
            val payload = buildJsonObject { put("id", rule.id); put("kind", rule.kind) }.toString()
            graph.record(MemoryLink(key, target, "source_rule", rule.direction),
                MemoryEvent("legacy:${rule.id}", 0, EvidenceKind.LEGACY_VERIFIED), payload)
        }
    }

    private fun legacyCategory(name: String?, categories: List<CategoryEntity>): MemoryNode? {
        val safeName = name?.let(::safeTitle) ?: return null
        return categories.singleOrNull { it.name == safeName }?.let { MemoryNode.category(it.id) }
            ?: MemoryNode("legacy_category", safeName)
    }

    private fun categoryName(node: MemoryNode, byId: Map<String, String>, names: Set<String>): String? =
        if (node.kind == "legacy_category") node.key.takeIf { it in names } else byId[node.key]

    fun snapshot(identity: MemoryIdentity, current: BankInboxSnapshot): BankInboxSnapshot {
        val scope = identity.scope
        val visible = current.copy(drafts = current.drafts.filter { current.ownsDraft(it, scope) })
        val empty = visible.copy(
            accountLinks = emptyList(), cardLinks = emptyList(),
            associationEdges = emptyList(), sourceScopes = emptyMap(), sourceUsage = emptyMap(),
            merchantMemory = emptyList(), userRules = emptyList(),
            memorySelfNames = emptySet(), memoryPersonAliases = emptySet(),
            memoryTransferPairs = emptyList(), memoryNormalHistoryCounterparties = emptySet(),
        )
        if (scope == null) return empty
        // Capture the category directory once so a scope change cannot mix names.
        val categoryNames = if (directoryScope == scope) categories.associate { it.id to it.name } else emptyMap()
        val knownNames = categoryNames.values.toSet()
        var corrupt = false
        return service.read(identity, onCorruption = { corrupt = true }) { graph ->
            val activity = current.memoryLinkActivity.takeIf { current.memoryActivityScope == scope }.orEmpty()
            val identifierEdges = graph.edges(relation = "uses_account")
                .filter { it.link.from.kind == "identifier" && it.link.to.kind == "ledger_account" }
            val links = identifierEdges.mapNotNull { edge ->
                val link = edge.bankLink() ?: return@mapNotNull null
                val seen = activity[link.id]
                link.copy(suspended = link.suspended || (seen?.suspended == true),
                    lastSeenAtEpochSeconds = listOfNotNull(link.lastSeenAtEpochSeconds, seen?.lastSeen).maxOrNull())
            }
            val associationEdges = identifierEdges.mapNotNull { edge ->
                val assoc = edge.associationEdge() ?: return@mapNotNull null
                val seen = assoc.linkId?.let { activity[it] }
                if (seen?.suspended == true) assoc.copy(state = "suspended") else assoc
            }
            val sourceScopes = graph.loadAllSourceScopes()
            val sourceUsage = graph.loadAllSourceUsage()
            val categoriesByParty = graph.edges(relation = "categorized", context = "dir=out")
                .filter { it.state == "verified" }.associateBy { it.link.from.key }
            val titles = graph.edges(relation = "titled").filter { it.state == "verified" }.associateBy { it.link.from.key }
            val merchants = (titles.keys + categoriesByParty.keys).sorted().mapNotNull { key ->
                val title = titles[key]
                val category = categoriesByParty[key]?.let { categoryName(it.link.to, categoryNames, knownNames) }
                if (title == null && category == null) return@mapNotNull null
                StoredMerchantMemory(key, key, title?.link?.to?.label ?: key, category,
                    maxOf(title?.lastAt ?: 0, categoriesByParty[key]?.lastAt ?: 0))
            }.sortedByDescending { it.updatedAtEpochSeconds }
            val rules = graph.edges(relation = "source_rule").filter { it.state == "verified" }.mapNotNull { edge ->
                val payload = edge.payload?.let(::jsonObject) ?: return@mapNotNull null
                StoredUserRule(payload.str("id").orEmpty(), edge.link.from.scope, edge.link.from.key,
                    edge.link.context, payload.str("kind") ?: "cardPayment",
                    categoryName(edge.link.to, categoryNames, knownNames))
            }
            empty.copy(
                memoryAvailable = true,
                accountLinks = links,
                associationEdges = associationEdges,
                sourceScopes = sourceScopes,
                sourceUsage = sourceUsage,
                merchantMemory = merchants,
                userRules = rules,
                cardLinks = links.filter { it.id.startsWith("legacy-card:") && it.enabled && !it.suspended }
                    .map { BankCardLink(it.sourceId, it.suffix, it.accountId) },
                memorySelfNames = graph.loadSelfNames(),
                memoryPersonAliases = graph.loadPersonAliases(),
                memoryTransferPairs = graph.loadTransferPairs(),
                memoryNormalHistoryCounterparties = graph.loadNormalHistoryCounterparties(),
            )
        } ?: if (corrupt && scope == current.memoryLegacyScope && scope !in current.memoryResetScopes) {
            visible.copy(memoryLegacyFallback = true)
        } else empty
    }

    fun applyMerchant(identity: MemoryIdentity, party: String, direction: String): Pair<String?, String?>? {
        if (identity.scope == null) return null
        val names = if (identity.scope == directoryScope) categories.associate { it.id to it.name } else emptyMap()
        return service.read(identity) { graph ->
            val node = MemoryNode.party(party)
            val title = graph.suggestTitle(party, System.currentTimeMillis() / 1000)
                .firstOrNull { it.state == "verified" }?.key
            val category = graph.edges(node, "categorized", "dir=$direction")
                .firstOrNull { it.state == "verified" }?.let { categoryName(it.link.to, names, names.values.toSet()) }
            title to category
        }
    }

    fun learn(graph: MemoryGraph, draftId: String, at: Long, party: String?, learning: BankMemoryLearning) {
        val event = MemoryEvent("$draftId|confirm", at, EvidenceKind.CONFIRM)
        for (link in learning.links) {
            val kind = if (link.verified) EvidenceKind.CORRECT else EvidenceKind.CONFIRM
            graph.record(accountEdge(link), event.copy(kind = kind), link.payload())
        }
        val chosen = learning.chosenAccountId
        val src = learning.sourceId?.let(BankAccountIdentity::sourceKey)?.takeIf { BankAccountIdentity.isConcreteSource(it) }
        if (chosen != null && src != null) {
            if (learning.contradictedVerifiedAccount) {
                for (id in learning.identifiers) {
                    val node = runCatching { MemoryNode.identifier(src, id.kind.wire, id.suffix) }.getOrNull() ?: continue
                    graph.contradictAccount(node, chosen, MemoryEvent("$draftId|contradict|${id.kind.wire}:${id.suffix}", at, EvidenceKind.CONTRADICT))
                }
            }
            if (learning.rememberIdentifier) {
                val payload = buildJsonObject {
                    put("enabled", true)
                    put("updatedAt", at)
                }.toString()
                for (id in learning.identifiers) {
                    val node = runCatching { MemoryNode.identifier(src, id.kind.wire, id.suffix) }.getOrNull() ?: continue
                    graph.verifyAccountAndRevokeSuspended(
                        identifier = node,
                        accountId = chosen,
                        event = MemoryEvent("$draftId|verify|${id.kind.wire}:${id.suffix}", at, EvidenceKind.CORRECT),
                        payload = payload,
                    )
                }
            } else if (learning.reinforcedProbableAccount && learning.identifiers.isNotEmpty()) {
                for (id in learning.identifiers) {
                    val node = runCatching { MemoryNode.identifier(src, id.kind.wire, id.suffix) }.getOrNull() ?: continue
                    val link = MemoryLink(node, MemoryNode.account(chosen), "uses_account", "source=${node.scope}")
                    graph.record(link, MemoryEvent("$draftId|reinforce|${id.kind.wire}:${id.suffix}", at, EvidenceKind.CONFIRM))
                }
            }
            if (learning.linkAccountToSource) {
                graph.recordSourceScope(src, chosen, MemoryEvent("$draftId|scope", at, EvidenceKind.CORRECT))
            }
            if (learning.identifiers.isEmpty()) {
                graph.confirmSourceUsage(src, chosen, MemoryEvent("$draftId|usage", at, EvidenceKind.CONFIRM))
            }
            if (learning.contradictedProbableAccount && !learning.expectedProbableAccountId.isNullOrBlank()) {
                graph.contradictSourceUsage(
                    src, learning.expectedProbableAccountId,
                    MemoryEvent("$draftId|usage-contradict", at, EvidenceKind.CONTRADICT),
                )
            }
        }
        if (!learning.rememberMerchant) return
        val node = party?.let(::safeParty) ?: return
        val correction = event.copy(kind = EvidenceKind.CORRECT)
        val title = learning.title?.let(::safeTitle)
        val categoryId = learning.categoryId
        if (title != null) {
            graph.record(MemoryLink(node, MemoryNode.title(title), "titled"), correction)
        } else {
            graph.edges(node, "titled").firstOrNull { it.state == "verified" }?.let { graph.record(it.link, event) }
        }
        val context = "dir=${learning.direction}"
        if (categoryId != null) {
            graph.record(MemoryLink(node, MemoryNode.category(categoryId), "categorized", context), correction)
        } else {
            graph.edges(node, "categorized", context).firstOrNull { it.state == "verified" }?.let { graph.record(it.link, event) }
        }
    }

    fun saveLink(graph: MemoryGraph, link: BankAccountLink) {
        val edge = accountEdge(link)
        // The editing UI replaces a row by ID, even when its identifier or account changes.
        val old = graph.edges(relation = "uses_account").filter {
            it.state != "revoked" && it.link != edge &&
                (it.bankLink()?.id == link.id || (it.link.from == edge.from && it.link.to == edge.to))
        }
        val at = link.updatedAtEpochSeconds
        val event = MemoryEvent("bank-link:${java.util.UUID.randomUUID()}", at, EvidenceKind.REVOKE)
        old.forEach { graph.record(it.link, event) }
        graph.record(edge, event.copy(kind = when {
            link.suspended -> EvidenceKind.CONTRADICT
            link.verified -> EvidenceKind.CORRECT
            else -> EvidenceKind.CONFIRM
        }), link.payload())
    }

    fun historyEntries(transactions: List<TransactionEntity>, categories: List<CategoryEntity>): List<MemoryHistoryEntry> {
        val ids = categories.groupBy { it.name.lowercase(Locale.ROOT) }.mapValues { (_, rows) -> rows.singleOrNull()?.id }
        return transactions.mapNotNull { tx ->
            if (!tx.isDone || tx.isTransfer) return@mapNotNull null
            val key = MerchantNameCleaner.memoryKey(tx.name)?.let(::safeParty) ?: return@mapNotNull null
            val direction = when (tx.type) {
                Amounts.TYPE_EXPENSE -> "out"
                Amounts.TYPE_INCOME -> "in"
                else -> return@mapNotNull null
            }
            MemoryHistoryEntry(key.key, direction, ids[tx.category.lowercase(Locale.ROOT)], tx.accountId, tx.amountCents, tx.date / 1000L)
        }
    }

    fun setDirectory(identity: MemoryIdentity, categories: List<CategoryEntity>, entries: List<MemoryHistoryEntry>) {
        directoryScope = identity.scope
        this.categories = categories
        latestHistory = identity to entries
    }

    fun rebuildHistory(expected: MemoryIdentity, entries: List<MemoryHistoryEntry>) {
        val revision = expected to entries
        synchronized(historyLock) {
            if (identity() != expected || indexedHistory == revision) return
            if (write(expected) { it.rebuildHistory(entries) } != null) indexedHistory = revision
        }
    }

    fun rebuildCurrentHistory(expected: MemoryIdentity) {
        latestHistory?.takeIf { it.first == expected }?.let { rebuildHistory(it.first, it.second) }
    }

    fun invalidateHistory() { synchronized(historyLock) { indexedHistory = null } }

    companion object {
        internal fun safeTitle(value: String): String? =
            BankAccountIdentity.safeAlias(value)?.takeUnless {
                Regex("""\[\p{L}+\]|\d{5,}|••••""").containsMatchIn(it)
            }

        internal fun safeParty(value: String) = safeTitle(value)?.let(MemoryNode::party)

        private fun accountEdge(link: BankAccountLink) = MemoryLink(
            MemoryNode.identifier(link.sourceId, link.kind.wire, link.suffix.orEmpty()), MemoryNode.account(link.accountId),
            "uses_account", "source=${link.sourceId}",
        )

        private fun BankAccountLink.payload() = buildJsonObject {
            put("id", id)
            put("label", label)
            put("enabled", enabled)
            put("updatedAt", updatedAtEpochSeconds)
            put("lastSeenAt", lastSeenAtEpochSeconds)
        }.toString()

        private fun MemoryEdge.bankLink(): BankAccountLink? {
            if (state == "void" || state == "revoked") return null
            val identifier = link.from
            val info = payload?.let(::jsonObject)
            val kind = BankIdentifierKind.fromWire(identifier.key.substringBefore(':')) ?: return null
            return BankAccountLink(
                id = info?.str("id") ?: "memory:$id",
                sourceId = identifier.scope, kind = kind, suffix = identifier.key.substringAfter(':'),
                accountId = link.to.key, label = info?.str("label"),
                verified = state == "verified" || state == "suspended",
                enabled = info?.get("enabled")?.jsonPrimitive?.booleanOrNull ?: true,
                updatedAtEpochSeconds = info?.get("updatedAt")?.jsonPrimitive?.longOrNull ?: lastAt,
                suspended = state == "suspended",
                lastSeenAtEpochSeconds = info?.get("lastSeenAt")?.jsonPrimitive?.longOrNull,
            ).validated()
        }

        private fun MemoryEdge.associationEdge(): BankAssociationEdge? {
            if (state == "void" || state == "revoked") return null
            val identifier = link.from
            val info = payload?.let(::jsonObject)
            val kind = BankIdentifierKind.fromWire(identifier.key.substringBefore(':')) ?: return null
            val suffix = identifier.key.substringAfter(':')
            return BankAssociationEdge(
                sourceId = BankAccountIdentity.sourceKey(identifier.scope),
                kind = kind,
                suffix = suffix,
                accountId = link.to.key,
                state = state,
                enabled = info?.get("enabled")?.jsonPrimitive?.booleanOrNull ?: (state != "suspended"),
                confirmations = confirmations,
                contradictions = contradictions,
                lastAtEpochSeconds = lastAt,
                linkId = info?.str("id") ?: "memory:$id",
                label = info?.str("label")?.takeIf { it.isNotEmpty() },
            )
        }

        private fun jsonObject(value: String) = Json.parseToJsonElement(value) as? JsonObject
        internal fun JsonObject.str(key: String) = get(key)?.jsonPrimitive?.content?.takeUnless { it == "null" }
    }
}
