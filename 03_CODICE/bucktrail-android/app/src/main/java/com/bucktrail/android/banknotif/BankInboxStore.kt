package com.bucktrail.android.banknotif

import android.content.Context
import com.bucktrail.android.banknotif.engine.BankNotificationEngine
import com.bucktrail.android.banknotif.engine.BankProfile
import com.bucktrail.android.banknotif.engine.BankProfilesLoader
import com.bucktrail.android.banknotif.engine.DraftSnapshotForDedup
import com.bucktrail.android.banknotif.engine.Fingerprint
import com.bucktrail.android.banknotif.engine.MerchantMemoryRule
import com.bucktrail.android.banknotif.engine.MerchantNameCleaner
import com.bucktrail.android.banknotif.engine.MovementDirection
import com.bucktrail.android.banknotif.engine.MovementKind
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.engine.ParseOutcome
import com.bucktrail.android.banknotif.engine.UserBankRule
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.memory.BankLinkActivity
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.BankMemoryLearning
import com.bucktrail.android.memory.EvidenceKind
import com.bucktrail.android.memory.MemoryEvent
import com.bucktrail.android.memory.MemoryIdentity
import com.bucktrail.android.memory.MemoryTransferPairRecord
import com.bucktrail.android.memory.MemoryLink
import com.bucktrail.android.memory.MemoryNode
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.bucktrail.android.banknotif.engine.BankFormatConfirmation
import com.bucktrail.android.banknotif.engine.BankFormatFeedback
import com.bucktrail.android.banknotif.engine.BankLearnedFormat
import com.bucktrail.android.banknotif.engine.BankNotificationClassifier
import com.bucktrail.android.banknotif.engine.MessageClass
import com.bucktrail.android.banknotif.engine.TextNormalizer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.math.BigDecimal
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Locale
import java.util.UUID

enum class BankDraftStatus {
    PENDING, INCOMPLETE, CONFIRMED, DISMISSED
}

data class BankDraftItem(
    val id: String = UUID.randomUUID().toString(),
    val status: BankDraftStatus,
    val channel: String,
    val sourceId: String,
    val sourceLabel: String,
    val direction: String,
    val kind: String,
    val amountCents: Long? = null,
    val currency: String = "EUR",
    val last4: String? = null,
    val rawMerchant: String? = null,
    val cleanedMerchant: String? = null,
    val merchantKey: String? = null,
    val displayName: String,
    val suggestedCategory: String? = null,
    val suggestedAccountId: String? = null,
    val eventAtEpochSeconds: Long,
    val createdAtEpochSeconds: Long,
    val resolvedAtEpochSeconds: Long? = null,
    val preauthSuspect: Boolean = false,
    val isFromSms: Boolean = false,
    val foreignCurrencyNotice: String? = null,
    val fingerprint: String? = null,
    val deliveryHash: String? = null,
    val operationHash: String? = null,
    val awaitsSettlement: Boolean = false,
    val settledAuthorization: Boolean = false,
    val duplicateCount: Int = 0,
    val possibleDuplicateOfId: String? = null,
    val duplicateOfId: String? = null,
    val walletPairDismissed: Boolean = false,
    val merchantInheritedFromWallet: Boolean = false,
    val amountUpdated: Boolean = false,
    val linkedTransactionId: String? = null,
    /** Vero se l'utente ha detto «È un altro» al confronto con i movimenti già registrati (§8.3). */
    val txMatchDismissed: Boolean = false,
    val suggestsOwnTransfer: Boolean = false,
    val transferReferenceHash: String? = null,
    val accountEvidence: BankAccountEvidence? = null,
    val learnedAt: Long? = null,
    val memoryScope: String? = null,
    val memoryTransactionId: String? = null,
    val memoryLearning: BankMemoryLearning? = null,
    val maskedText: String? = null,
    val formatTitleKey: String? = null,
    val ignoreSignature: String? = null,
    val templateId: Long? = null,
    val templateProvisional: Boolean = false,
    val fieldOrigins: Map<String, String> = emptyMap(),
    val counterpartyRole: String? = null,
    val amountAmbiguous: Boolean = false,
    val formatFeedback: BankFormatFeedback? = null,
    val pairId: String? = null,
    val rejectedPairIds: List<String> = emptyList(),
    val isInstantTransfer: Boolean = false,
    val hasFeeOrFxMarker: Boolean = false,
    val declaredFeeCents: Long? = null,
    val selfTransferPhrase: Boolean = false,
) {
    fun formatFeedbackFor(confirmation: BankFormatConfirmation, at: Long): BankFormatFeedback? {
        val text = maskedText ?: return null
        val title = formatTitleKey ?: return null
        if (at - createdAtEpochSeconds > 604_800L || confirmation.cents <= 0) return null
        val direction = MovementDirection.entries.firstOrNull { it.wireName == confirmation.direction } ?: return null
        val kind = MovementKind.entries.firstOrNull { it.wireName == this.kind } ?: MovementKind.UNKNOWN
        val spec = BankLearnedFormat.learn(text, confirmation.cents, confirmation.currency, direction, kind)
        val amountApplied = fieldOrigins["amount"] == "template"
        if (templateId == null && spec == null) return null
        return BankFormatFeedback(templateId, title, spec,
            amountApplied && (amountCents != confirmation.cents || currency != confirmation.currency ||
                this.direction != confirmation.direction), amountApplied)
    }

    fun foreignAmount(currencyCode: String): String? {
        if (currency.equals(currencyCode, ignoreCase = true)) return null
        return amountCents?.let { "${BigDecimal.valueOf(it, 2).stripTrailingZeros().toPlainString()} $currency" }
    }
}

data class BankTeachItem(
    val id: String = UUID.randomUUID().toString(),
    val sourceId: String,
    val sourceLabel: String,
    val maskedText: String,
    val createdAtEpochSeconds: Long,
    val ignoreSignature: String? = null,
    val suggestsInternalTransfer: Boolean = false,
)

data class BankCardLink(
    val sourceId: String,
    val last4: String? = null,
    val accountId: String
)

data class StoredUserRule(
    val id: String = UUID.randomUUID().toString(),
    val sourceId: String,
    val containsKeyword: String,
    val direction: String,
    val kind: String = "cardPayment",
    val categoryName: String? = null
)

data class StoredMerchantMemory(
    val merchantKey: String,
    val rawExample: String,
    val customName: String,
    val categoryName: String? = null,
    val updatedAtEpochSeconds: Long
)

data class SourceHealth(
    val sourceId: String,
    val sourceLabel: String,
    val lastReceivedEpochSeconds: Long,
    val errorCount: Int = 0,
    /** Notifiche scartate perché la fonte ha superato i limiti orario/giornaliero (§12.4). */
    val ignored: Int = 0
)

data class BankIgnoreHit(val id: String, val scope: String, val source: String, val signature: String, val at: Long)

data class BankInboxSnapshot(
    val version: Int = 1,
    val enabled: Boolean = false,
    val disclosureAccepted: Boolean = false,
    val allowedPackages: List<String> = emptyList(),
    val drafts: List<BankDraftItem> = emptyList(),
    val teachItems: List<BankTeachItem> = emptyList(),
    val cardLinks: List<BankCardLink> = emptyList(),
    val userRules: List<StoredUserRule> = emptyList(),
    val merchantMemory: List<StoredMerchantMemory> = emptyList(),
    val sourceHealth: List<SourceHealth> = emptyList(),
    /** Istanti (epoch s) delle voci accettate nelle ultime 24 h per fonte (chiave lowercase), persistiti su disco (R-00b). */
    val acceptedBySource: Map<String, List<Long>> = emptyMap(),
    val authorizationReleases: Map<String, Long> = emptyMap(),
    val pendingIgnoreHits: List<BankIgnoreHit> = emptyList(),
    val accountLinks: List<BankAccountLink> = emptyList(),
    val associationEdges: List<BankAssociationEdge> = emptyList(),
    val sourceScopes: Map<String, Set<String>> = emptyMap(),
    val sourceUsage: Map<String, List<BankSourceUsageEdge>> = emptyMap(),
    val accountConnections: Map<String, BankNotificationConnection> = emptyMap(),
    val automaticNotificationSources: Set<String> = emptySet(),
    val memoryLegacyScope: String? = null,
    val memoryLegacyFallback: Boolean = false,
    val memoryAvailable: Boolean = false,
    val memoryResetScopes: Set<String> = emptySet(),
    val memoryActivityScope: String? = null,
    val memoryLinkActivity: Map<String, BankLinkActivity> = emptyMap(),
    val transferPairs: List<BankTransferPair> = emptyList(),
    val memorySelfNames: Set<String> = emptySet(),
    val memoryPersonAliases: Set<String> = emptySet(),
    val memoryTransferPairs: List<MemoryTransferPairRecord> = emptyList(),
    val memoryNormalHistoryCounterparties: Set<String> = emptySet(),
) {
    val activeDrafts: List<BankDraftItem>
        get() = drafts.filter { it.status == BankDraftStatus.PENDING || it.status == BankDraftStatus.INCOMPLETE }
            .sortedByDescending { it.eventAtEpochSeconds }

    val activeTransferPairs: List<BankTransferPair>
        get() = transferPairs.filter {
            it.state == BankTransferPairState.FUSED || it.state == BankTransferPairState.PROPOSED
        }
}

internal fun BankInboxSnapshot.ownsDraft(draft: BankDraftItem, scope: String?): Boolean =
    scope != null && (draft.memoryScope ?: memoryLegacyScope) == scope

/**
 * Cassetta locale Android per notifiche bancarie (S-83f + S-83n).
 * Salvata in `noBackupFilesDir/bank-inbox-v1.json` con scrittura atomica + `Mutex`.
 * Mai in sync, mai nei backup (§6.3).
 */
class BankInboxStore internal constructor(
    private val file: File,
    private val clearLegacyConnections: suspend () -> Unit = {},
    private val memory: BankMemoryAdapter? = null,
    private val profilesProvider: () -> List<BankProfile>
) {
    private val mutex = Mutex()
    private var persisted = loadInitial()
    private var visibleScope: String? = null
    private val _state = MutableStateFlow(if (memory == null) persisted else withoutLegacy(persisted))
    val state: StateFlow<BankInboxSnapshot> = _state.asStateFlow()

    private val _lastTransferPairing = MutableStateFlow<BankTransferPairingResult?>(null)
    val lastTransferPairing: StateFlow<BankTransferPairingResult?> = _lastTransferPairing.asStateFlow()

    companion object {
        private const val MAX_ACTIVE_DRAFTS = 200
        private const val AUTHORIZATION_WINDOW_SECONDS = 7 * 86400L
        private const val MAX_TEACH_ITEMS = 20
        private const val MAX_MERCHANT_MEMORY = 500
        private const val CONFIRMED_TTL_SEC = 35L * 86_400L
        private const val TEACH_TTL_SEC = 7L * 86_400L
        private const val PENDING_TTL_SEC = 60L * 86_400L
        /** Limiti anti-inondazione per fonte (§12.4). */
        const val MAX_PER_HOUR = 30
        const val MAX_PER_DAY = 200

        fun defaultFile(context: Context): File = File(context.noBackupFilesDir, "bank-inbox-v1.json")

        /** S-83f1: installa una volta il lessico del classificatore dagli asset (§25.3). */
        fun installLexicon(context: Context) {
            if (com.bucktrail.android.banknotif.engine.BankLexicon.shared !== com.bucktrail.android.banknotif.engine.BankLexicon.EMPTY) return
            runCatching {
                context.assets.open("bank-lexicon-v1.json").bufferedReader(Charsets.UTF_8).use {
                    com.bucktrail.android.banknotif.engine.BankLexicon.shared =
                        com.bucktrail.android.banknotif.engine.BankLexicon.parseJson(it.readText())
                }
            }
        }

        fun loadBundledProfiles(context: Context): List<BankProfile> = runCatching {
            installLexicon(context)
            context.assets.open("bank-profiles-v1.json").bufferedReader(Charsets.UTF_8).use {
                BankProfilesLoader.parseJson(it.readText())
            }
        }.getOrDefault(emptyList())
    }

    private fun loadInitial(): BankInboxSnapshot {
        if (!file.exists()) return BankInboxSnapshot()
        return runCatching {
            val raw = file.readText(Charsets.UTF_8)
            BankInboxCodec.decode(raw)
        }.getOrElse {
            // Recovery da file corrotto (§6.3): sposta in .corrupt e riparte pulito
            runCatching { file.renameTo(File(file.parentFile, "${file.name}.corrupt")) }
            BankInboxSnapshot()
        }
    }

    private fun withoutLegacy(snapshot: BankInboxSnapshot) =
        snapshot.copy(
            drafts = emptyList(), accountLinks = emptyList(), cardLinks = emptyList(),
            associationEdges = emptyList(), sourceScopes = emptyMap(), sourceUsage = emptyMap(),
            merchantMemory = emptyList(), userRules = emptyList(),
            memorySelfNames = emptySet(), memoryPersonAliases = emptySet(),
            memoryTransferPairs = emptyList(), memoryNormalHistoryCounterparties = emptySet(),
        )

    private fun currentLocked(identity: MemoryIdentity?): BankInboxSnapshot =
        if (memory == null) persisted else if (identity?.scope != null && identity.scope == visibleScope) {
            _state.value
        } else withoutLegacy(persisted)

    private fun publishLocked(identity: MemoryIdentity?) {
        val scope = identity?.scope
        val projected = if (memory == null || identity == null) persisted else memory.snapshot(identity, persisted)
        if (memory != null && memory.identity().scope != scope) {
            visibleScope = null
            _state.value = withoutLegacy(persisted)
        } else {
            visibleScope = scope
            _state.value = projected
        }
    }

    private fun writeLocked(snapshot: BankInboxSnapshot, view: BankInboxSnapshot = snapshot) {
        val disk = if (memory == null) snapshot else snapshot.copy(
            accountLinks = persisted.accountLinks, cardLinks = persisted.cardLinks,
            merchantMemory = persisted.merchantMemory, userRules = persisted.userRules,
            drafts = persisted.drafts.filterNot { persisted.ownsDraft(it, visibleScope) } + snapshot.drafts,
        )
        writeDisk(disk)
        _state.value = view
    }

    private fun writeDisk(snapshot: BankInboxSnapshot) {
        file.parentFile?.mkdirs()
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeText(BankInboxCodec.encode(snapshot), Charsets.UTF_8)
        Files.move(tmp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        persisted = snapshot
    }

    internal fun memoryIdentity(): MemoryIdentity? = memory?.identity()

    internal suspend fun <T> readReuse(
        expected: MemoryIdentity?, read: (com.bucktrail.android.memory.MemoryGraph) -> T,
    ): T? = withContext(Dispatchers.IO) {
        val adapter = memory ?: return@withContext null
        if (expected == null || adapter.identity() != expected) return@withContext null
        val result = adapter.service.read(expected, action = read)
        result.takeIf { adapter.identity() == expected }
    }

    internal suspend fun suggestedCategory(
        description: String, direction: String, catalog: List<com.bucktrail.android.data.CategoryEntity>,
        expected: MemoryIdentity? = memoryIdentity(),
    ): com.bucktrail.android.data.CategoryEntity? {
        val party = com.bucktrail.android.memory.MemoryReuse.counterparty(description) ?: return null
        return readReuse(expected) {
            com.bucktrail.android.memory.MemoryReuse.category(it, party, direction, catalog, System.currentTimeMillis() / 1000)
        }
    }

    internal suspend fun refreshMemory(ledger: LedgerState, expected: MemoryIdentity, indexHistory: Boolean) =
        withContext(Dispatchers.IO) {
            val adapter = memory ?: return@withContext
            if (adapter.identity() != expected || ledger.demo != expected.demo) return@withContext
            val categories = if (indexHistory) ledger.categories else emptyList()
            val entries = if (indexHistory && !expected.demo) adapter.historyEntries(ledger.transactions, categories) else emptyList()
            val available = mutex.withLock {
                if (adapter.identity() != expected) return@withLock false
                val scope = expected.scope
                if (scope == null) {
                    publishLocked(expected)
                    return@withLock false
                }
                adapter.setDirectory(expected, categories, entries)
                val now = System.currentTimeMillis() / 1000
                if (indexHistory) reconcileSavedDraftsLocked(scope, ledger.transactions.map { it.id }.toSet(), now)
                val initialized = initializeMemoryLocked(expected)
                if (initialized) flushIgnoreHitsLocked(expected)
                if (initialized) recoverMemoryLocked(expected, now)
                publishLocked(expected)
                initialized
            }
            // WAL readers can continue while the ledger index is rebuilt.
            if (available) adapter.rebuildHistory(expected, entries)
        }

    private fun initializeMemoryLocked(identity: MemoryIdentity): Boolean {
        val adapter = memory ?: return false
        val scope = identity.scope ?: return false
        if (adapter.identity() != identity) return false
        if (persisted.memoryLegacyScope == null) {
            writeDisk(persisted.copy(memoryLegacyScope = scope))
        }
        return adapter.initialize(identity, persisted,
            importLegacy = persisted.memoryLegacyScope == scope && scope !in persisted.memoryResetScopes)
    }

    private fun reconcileSavedDraftsLocked(scope: String, transactionIds: Set<String>, now: Long) {
        val drafts = persisted.drafts.map { draft ->
            val transactionId = draft.memoryTransactionId
            if (draft.status in setOf(BankDraftStatus.PENDING, BankDraftStatus.INCOMPLETE) &&
                draft.memoryScope == scope && transactionId != null && transactionId in transactionIds) {
                draft.copy(status = BankDraftStatus.CONFIRMED, linkedTransactionId = transactionId,
                    memoryTransactionId = null, resolvedAtEpochSeconds = now, maskedText = null)
            } else draft
        }
        if (drafts != persisted.drafts) writeDisk(persisted.copy(drafts = drafts))
    }

    private fun flushIgnoreHitsLocked(identity: MemoryIdentity) {
        val scope = identity.scope ?: return
        val adapter = memory ?: return
        val hits = persisted.pendingIgnoreHits.filter { it.scope == scope }
        if (hits.isEmpty()) return
        if (adapter.write(identity) { it.recordBankIgnoreHits(hits) } == null) return
        val ids = hits.map { it.id }.toSet()
        writeDisk(persisted.copy(pendingIgnoreHits = persisted.pendingIgnoreHits.filterNot { it.id in ids }))
    }

    private fun recoverMemoryLocked(identity: MemoryIdentity, now: Long) {
        val adapter = memory ?: return
        val scope = identity.scope ?: return
        if (adapter.identity() != identity) return
        val pending = persisted.drafts.filter {
            it.status == BankDraftStatus.CONFIRMED && it.learnedAt == null && it.memoryScope == scope &&
                (it.memoryLearning?.scope == scope || it.formatFeedback != null)
        }
        if (pending.isEmpty()) return
        val saved = adapter.write(identity) { graph ->
            for (draft in pending.sortedBy { it.resolvedAtEpochSeconds }) {
                val at = draft.resolvedAtEpochSeconds ?: now
                draft.memoryLearning?.let { adapter.learn(graph, draft.id, at, draft.merchantKey, it) }
                draft.formatFeedback?.let { graph.learnBankFormat(draft.sourceId, it, "${draft.id}|confirm", at) }
            }
            graph.prune()
        }
        if (saved != null) {
            val ids = pending.map { it.id }.toSet()
            writeDisk(persisted.copy(drafts = persisted.drafts.map {
                if (it.id in ids) it.copy(learnedAt = now, memoryLearning = null, formatFeedback = null, maskedText = null) else it
            }))
        }
    }

    internal suspend fun panelSnapshot(expected: MemoryIdentity) = withContext(Dispatchers.IO) {
        val adapter = memory ?: return@withContext null
        if (adapter.identity() != expected) return@withContext null
        adapter.service.panelSnapshot(expected).takeIf { adapter.identity() == expected }
    }

    internal suspend fun updateMemoryPanel(
        expected: MemoryIdentity,
        entry: com.bucktrail.android.memory.MemoryPanelEntry,
        restore: Boolean,
    ): Boolean = withContext(Dispatchers.IO) {
        mutex.withLock {
            val adapter = memory ?: return@withLock false
            if (adapter.identity() != expected) return@withLock false
            val changed = adapter.write(expected) { graph ->
                if (restore) graph.panel().restore(entry) else graph.panel().delete(entry)
            } == true
            if (changed) publishLocked(expected)
            changed
        }
    }

    suspend fun forgetMemory(): Boolean = forgetMemoryFor(null)

    internal suspend fun forgetMemoryFor(expected: MemoryIdentity?): Boolean = withContext(Dispatchers.IO) {
        mutex.withLock {
            val adapter = memory ?: return@withLock false
            val identity = adapter.identity()
            if (expected != null && identity != expected) return@withLock false
            val scope = identity.scope ?: return@withLock false
            if (!initializeMemoryLocked(identity)) return@withLock false
            // Persist the reset barrier before deleting the DB so neither old input can be replayed.
            writeDisk(persisted.copy(
                memoryResetScopes = persisted.memoryResetScopes + scope,
                memoryLinkActivity = if (persisted.memoryActivityScope == scope) emptyMap() else persisted.memoryLinkActivity,
                drafts = persisted.drafts.map {
                    if (it.memoryLearning?.scope == scope) it.copy(memoryLearning = null) else it
                },
            ))
            val forgotten = adapter.service.forgetAll(identity)
            adapter.invalidateHistory()
            if (forgotten && initializeMemoryLocked(identity)) adapter.rebuildCurrentHistory(identity)
            publishLocked(identity)
            forgotten
        }
    }

    /** Called by an immediate confirmation undo, after the ledger operation is reversed. */
    suspend fun undoMemoryConfirmation(draftId: String): Boolean = withContext(Dispatchers.IO) {
        mutex.withLock {
            val adapter = memory ?: return@withLock false
            val identity = adapter.identity()
            if (identity.scope == null) return@withLock false
            val draft = persisted.drafts.firstOrNull { it.id == draftId && it.status == BankDraftStatus.CONFIRMED }
                ?: return@withLock false
            if (draft.memoryScope != identity.scope) return@withLock false
            val saved = adapter.write(identity) { it.undo("$draftId|confirm") } != null
            if (saved) {
                writeDisk(persisted.copy(drafts = persisted.drafts.map {
                    if (it.id == draftId) it.copy(memoryLearning = null) else it
                }))
                publishLocked(identity)
            }
            saved
        }
    }

    suspend fun setEnabled(enabled: Boolean, clearDraftsOnDisable: Boolean = false) = mutex.withLock {
        val cur = _state.value
        val next = if (!enabled && clearDraftsOnDisable) {
            cur.copy(enabled = false, drafts = emptyList(), teachItems = emptyList())
        } else {
            cur.copy(enabled = enabled)
        }
        writeLocked(next)
    }

    suspend fun setDisclosureAccepted(accepted: Boolean) = mutex.withLock {
        writeLocked(_state.value.copy(disclosureAccepted = accepted))
    }

    suspend fun setAllowedPackages(packages: Set<String>) = mutex.withLock {
        writeLocked(_state.value.copy(allowedPackages = packages.sorted()))
    }

    suspend fun saveConnection(
        accountId: String,
        connection: BankNotificationConnection,
        allowReading: Boolean = false,
        links: List<BankAccountLink> = emptyList(),
    ): Boolean = mutex.withLock {
        val identity = memory?.identity()
        val current = currentLocked(identity)
        if (!current.enabled || (connection.enabled || connection.source.isNotEmpty()) && !connection.hasBank) {
            return@withLock false
        }
        val needsPermission = connection.enabled && connection.source !in current.allowedPackages
        if (needsPermission && !allowReading) return@withLock false
        var updatedLinks = current.accountLinks
        for (link in links) {
            val normalized = link.validated() ?: return@withLock false
            if (normalized.accountId != accountId || normalized.enabled && !connection.enabled) return@withLock false
            updatedLinks = updatedLinks.filterNot {
                it.id == normalized.id || it.accountId == accountId && it.sourceId == normalized.sourceId &&
                    it.kind == normalized.kind && it.suffix == normalized.suffix
            } + normalized
            if (updatedLinks.size > 1000) return@withLock false
        }
        if (memory != null && identity != null && links.isNotEmpty()) {
            val saved = withContext(Dispatchers.IO) {
                if (!initializeMemoryLocked(identity)) false
                else memory.write(identity) { graph ->
                    for (link in links) memory.saveLink(graph, link.validated()!!)
                } != null
            }
            if (!saved) return@withLock false
            if (persisted.memoryActivityScope == identity.scope) {
                val changed = links.map { it.id }.toSet()
                writeDisk(persisted.copy(memoryLinkActivity = persisted.memoryLinkActivity - changed))
            }
            // La proiezione legge tutto il grafo (fino a 50k archi): mai sul thread principale.
            withContext(Dispatchers.IO) { publishLocked(identity) }
        }
        writeLocked((if (identity == null) current else _state.value).copy(
            accountConnections = current.accountConnections + (accountId.lowercase(Locale.ROOT) to connection),
            allowedPackages = if (needsPermission) (current.allowedPackages + connection.source).sorted() else current.allowedPackages,
            accountLinks = if (identity == null) updatedLinks else _state.value.accountLinks,
        ))
        true
    }

    suspend fun ingest(
        envelope: NotificationEnvelope,
        appCurrency: String = "EUR",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        fromListener: Boolean = false,
    ): BankDraftItem? = mutex.withLock {
        val identity = memory?.identity()
        if (identity?.demo == true) return@withLock null
        if (fromListener && (!persisted.enabled || envelope.sourceId !in persisted.allowedPackages ||
                envelope.channel != NotificationChannel.ANDROID_NOTIFICATION)) return@withLock null
        val current = if (memory != null && identity != null) memory.snapshot(identity, persisted) else _state.value
        val received = if (fromListener) current.copy(
            automaticNotificationSources = current.automaticNotificationSources + envelope.sourceId
        ) else current
        val cur = pruneLocked(received, nowEpochSeconds)
        val profiles = profilesProvider()
        val rules = cur.userRules.map {
            UserBankRule(
                id = it.id,
                sourceId = it.sourceId,
                containsKeyword = it.containsKeyword,
                direction = MovementDirection.entries.firstOrNull { d -> d.wireName == it.direction } ?: MovementDirection.OUT,
                kind = MovementKind.entries.firstOrNull { k -> k.wireName == it.kind } ?: MovementKind.CARD_PAYMENT,
                categoryName = it.categoryName
            )
        }
        val mem = cur.merchantMemory.takeIf {
            memory == null || cur.memoryLegacyFallback
        }.orEmpty().map {
            MerchantMemoryRule(it.merchantKey, it.rawExample, it.customName, it.categoryName, it.updatedAtEpochSeconds)
        }

        val signature = BankNotificationClassifier.ignoreSignature(envelope)
        val remembered = if (memory != null && identity != null && cur.memoryAvailable) withContext(Dispatchers.IO) {
            memory.service.read(identity) { graph ->
                val ignored = signature?.takeIf { graph.ignoreHits(envelope.sourceId, it) != null }
                listOfNotNull(ignored).toSet() to graph.loadBankFormats(envelope.sourceId)
            }
        } else null
        val parsedBase = BankNotificationEngine.parse(
            envelope = envelope,
            profiles = profiles,
            userRules = rules,
            merchantMemory = mem,
            appCurrency = appCurrency,
            ignoredSignatures = remembered?.first.orEmpty(),
            learnedFormats = remembered?.second.orEmpty(),
        )
        if (parsedBase.messageClass == MessageClass.SECURITY) return@withLock null

        val learned = if (memory != null && identity != null && cur.memoryAvailable) parsedBase.merchantKey?.let {
            memory.applyMerchant(identity, it, parsedBase.direction.wireName)
        } else null
        val parsed = if (learned == null) parsedBase else parsedBase.copy(
            displayName = learned.first ?: parsedBase.displayName,
            memoryAppliedName = learned.first,
            memoryAppliedCategory = learned.second,
        )
        if (memory != null && memory.identity() != identity) return@withLock null
        visibleScope = identity?.scope
        val prevHealth = cur.sourceHealth.firstOrNull { it.sourceId == envelope.sourceId }
        val updatedHealth = cur.sourceHealth.filterNot { it.sourceId == envelope.sourceId } +
            SourceHealth(envelope.sourceId, envelope.sourceLabel, nowEpochSeconds, prevHealth?.errorCount ?: 0, prevHealth?.ignored ?: 0)

        val releaseKey = parsed.operationHash?.let { hash -> hash + (parsed.last4?.let { ":$it" } ?: "") }
        val related = parsed.operationHash?.let { hash ->
            cur.drafts.filter {
                it.operationHash == hash &&
                    (it.last4 == null || parsed.last4 == null || it.last4 == parsed.last4) &&
                    isNear(it.eventAtEpochSeconds, envelope.postedAtEpochSeconds, AUTHORIZATION_WINDOW_SECONDS)
            }
        }.orEmpty()
        val waiting = related.filter { it.awaitsSettlement && it.status == BankDraftStatus.INCOMPLETE }
        val isWallet = BankAccountIdentity.isWalletSource(envelope.sourceId, envelope.channel)
        var effectiveOutcome = parsed.outcome
        var effectiveDirection = parsed.direction
        var effectiveKind = parsed.kind
        var effectiveAmount = parsed.amount
        var effectiveCleanedMerchant = parsed.cleanedMerchant
        var effectiveRawMerchant = parsed.rawMerchant
        var effectiveMerchantKey = parsed.merchantKey
        var effectiveDisplayName = parsed.displayName

        if (isWallet) {
            // §27.4 / W09: Wallet importo 0 o vuoto -> incomplete (mai teach o drop silenzioso)
            if (effectiveOutcome == ParseOutcome.TEACH || (effectiveAmount != null && effectiveAmount.cents <= 0L)) {
                effectiveOutcome = ParseOutcome.INCOMPLETE
                effectiveAmount = null
                if (effectiveDirection == MovementDirection.UNKNOWN) effectiveDirection = MovementDirection.OUT
                if (effectiveKind == MovementKind.UNKNOWN) effectiveKind = MovementKind.CARD_PAYMENT
                if (effectiveDisplayName.isEmpty()) {
                    effectiveDisplayName = envelope.sourceLabel.ifEmpty { "Google Wallet" }
                }
            } else if (effectiveOutcome == ParseOutcome.INCOMPLETE && effectiveAmount != null && effectiveAmount.cents > 0L &&
                effectiveDirection == MovementDirection.UNKNOWN && !parsed.awaitsSettlement
            ) {
                // §27.4 / W10: Google Wallet «€5.00 at Bar · Visa ••1234» senza verbo di verso -> uscita pagamento carta
                effectiveDirection = MovementDirection.OUT
                effectiveKind = MovementKind.CARD_PAYMENT
                val isForeign = !effectiveAmount.currency.equals(appCurrency, ignoreCase = true)
                effectiveOutcome = if (isForeign) ParseOutcome.INCOMPLETE else ParseOutcome.DRAFT
                if (effectiveCleanedMerchant == null) {
                    val bodyText = listOf(envelope.title, envelope.subtitle, envelope.body).joinToString("\n")
                    val m = Regex("""(?i)\b(?:at|presso)\s+([^\n·|]+)""").find(bodyText)
                    if (m != null) {
                        val raw = m.groupValues[1].trim()
                        val cleaned = MerchantNameCleaner.clean(raw)
                        if (cleaned.isNotEmpty()) {
                            effectiveRawMerchant = raw
                            effectiveCleanedMerchant = cleaned
                            effectiveMerchantKey = MerchantNameCleaner.memoryKey(cleaned)
                            effectiveDisplayName = cleaned
                        }
                    }
                }
            }
        }

        when (effectiveOutcome) {
            ParseOutcome.DROP -> {
                val releaseHash = releaseKey?.takeIf { parsed.releasesAuthorization }
                val match = waiting.singleOrNull()
                val drafts = if (releaseHash != null && match != null) {
                    cur.drafts.map {
                        if (it.id == match.id) it.copy(status = BankDraftStatus.DISMISSED, resolvedAtEpochSeconds = nowEpochSeconds, maskedText = null)
                        else it
                    }
                } else cur.drafts
                val releases = if (releaseHash != null) {
                    (cur.authorizationReleases + (releaseHash to nowEpochSeconds)).entries
                        .sortedByDescending { it.value }.take(MAX_ACTIVE_DRAFTS).associate { it.toPair() }
                } else cur.authorizationReleases
                val ignored = parsed.messageClass == MessageClass.LEARNED_IGNORE
                val scope = identity?.scope
                val hits = if (ignored && scope != null && signature != null) {
                    val hit = BankIgnoreHit(UUID.randomUUID().toString(), scope, envelope.sourceId, signature, nowEpochSeconds)
                    (cur.pendingIgnoreHits + hit).takeLast(500)
                } else cur.pendingIgnoreHits
                val health = if (ignored) incrementIgnored(updatedHealth, envelope.sourceId) else updatedHealth
                writeLocked(cur.copy(drafts = drafts, sourceHealth = health, authorizationReleases = releases,
                    pendingIgnoreHits = hits))
                if (ignored && !fromListener && identity != null) withContext(Dispatchers.IO) {
                    flushIgnoreHitsLocked(identity)
                }
                return@withLock null
            }
            ParseOutcome.TEACH -> {
                if (isOverSourceLimit(cur, envelope.sourceId, nowEpochSeconds)) {
                    writeLocked(cur.copy(sourceHealth = incrementIgnored(updatedHealth, envelope.sourceId)))
                    return@withLock null
                }
                val teach = BankTeachItem(
                    sourceId = envelope.sourceId,
                    sourceLabel = envelope.sourceLabel,
                    maskedText = parsed.maskedTextForTeach.orEmpty(),
                    createdAtEpochSeconds = nowEpochSeconds,
                    ignoreSignature = parsed.ignoreSignature,
                    suggestsInternalTransfer = parsed.suggestsInternalTransfer,
                )
                val nextTeach = (listOf(teach) + cur.teachItems).take(MAX_TEACH_ITEMS)
                val nextAccepted = recordAccepted(cur.acceptedBySource, envelope.sourceId, nowEpochSeconds)
                writeLocked(cur.copy(teachItems = nextTeach, sourceHealth = updatedHealth, acceptedBySource = nextAccepted))
                return@withLock null
            }
            ParseOutcome.DRAFT, ParseOutcome.INCOMPLETE -> {
                val amt = effectiveAmount
                if (parsed.awaitsSettlement) {
                    val wasReleased = releaseKey?.let { it in cur.authorizationReleases } == true ||
                        parsed.operationHash?.let { it in cur.authorizationReleases } == true
                    if (wasReleased || related.any { it.settledAuthorization }) {
                        writeLocked(cur.copy(sourceHealth = updatedHealth))
                        return@withLock null
                    }
                    val matching = waiting.firstOrNull {
                        it.amountCents == amt?.cents && it.currency == (amt?.currency ?: appCurrency) &&
                            it.direction == effectiveDirection.wireName && it.last4 == parsed.last4 && it.merchantKey == effectiveMerchantKey
                    }
                    if (matching != null) {
                        val drafts = cur.drafts.map {
                            if (it.id == matching.id) it.copy(duplicateCount = it.duplicateCount + 1) else it
                        }
                        writeLocked(cur.copy(drafts = drafts, sourceHealth = updatedHealth))
                        return@withLock null
                    }
                }
                val settlesAuthorization = parsed.explicitSettlement && effectiveOutcome == ParseOutcome.DRAFT &&
                    effectiveDirection == MovementDirection.OUT && effectiveKind == MovementKind.CARD_PAYMENT
                val replaces = waiting.singleOrNull()?.takeIf { settlesAuthorization }
                val deliveryHash = Fingerprint.deliveryHash(envelope)
                val duplicate = deliveryHash?.let { hash -> cur.drafts.firstOrNull { it.deliveryHash == hash } }
                if (duplicate != null) {
                    val updated = cur.drafts.map {
                        if (it.id == duplicate.id) it.copy(duplicateCount = it.duplicateCount + 1) else it
                    }
                    writeLocked(cur.copy(drafts = updated, sourceHealth = updatedHealth))
                    return@withLock null
                }

                // §27.4 / W06: aggiornamento importo (es. preautorizzazione carburante -> importo definitivo)
                if (!isWallet && parsed.isAmountUpdate && amt != null && amt.cents > 0L) {
                    val matches = cur.drafts.indices.filter { index ->
                        val existing = cur.drafts[index]
                        (existing.status == BankDraftStatus.PENDING || existing.status == BankDraftStatus.INCOMPLETE) &&
                            !BankWalletPairing.isWalletDraft(existing) &&
                            existing.sourceId.equals(envelope.sourceId, ignoreCase = true) &&
                            existing.direction == effectiveDirection.wireName &&
                            existing.currency.equals(amt.currency, ignoreCase = true) &&
                            (existing.last4 == null || parsed.last4 == null || existing.last4 == parsed.last4) &&
                            (parsed.previousAmountCents == null || parsed.previousAmountCents == existing.amountCents) &&
                            ((existing.merchantKey != null && existing.merchantKey == effectiveMerchantKey) ||
                                (parsed.previousAmountCents == null && existing.preauthSuspect) ||
                                (parsed.operationHash != null && parsed.operationHash == existing.operationHash)) &&
                            isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, AUTHORIZATION_WINDOW_SECONDS)
                    }
                    val targetIdx = matches.singleOrNull()
                    if (targetIdx != null) {
                        val existing = cur.drafts[targetIdx]
                        val nextStatus = if (existing.currency.equals(appCurrency, ignoreCase = true) && existing.direction != "unknown") {
                            BankDraftStatus.PENDING
                        } else existing.status
                        val updatedItem = existing.copy(
                            amountCents = amt.cents,
                            preauthSuspect = false,
                            amountUpdated = true,
                            maskedText = null,
                            status = nextStatus,
                        )
                        val updatedList = cur.drafts.toMutableList().apply { set(targetIdx, updatedItem) }
                        writeLocked(cur.copy(drafts = updatedList, sourceHealth = updatedHealth))
                        return@withLock updatedItem
                    }
                }

                if (replaces == null && isOverSourceLimit(cur, envelope.sourceId, nowEpochSeconds)) {
                    writeLocked(cur.copy(sourceHealth = incrementIgnored(updatedHealth, envelope.sourceId)))
                    return@withLock null
                }

                val status = if (effectiveOutcome == ParseOutcome.INCOMPLETE) BankDraftStatus.INCOMPLETE else BankDraftStatus.PENDING
                val transferSignals = BankTransferDraft.extendedSignals(listOf(envelope.title, envelope.subtitle, envelope.body).joinToString("\n"))
                val explicitTransfer = transferSignals.explicit
                val reference = transferSignals.referenceHash
                val transferReference = reference.takeIf {
                    explicitTransfer || effectiveKind == MovementKind.TRANSFER_IN || effectiveKind == MovementKind.TRANSFER_OUT
                }
                val accountEvidence = BankAccountIdentity.capture(
                    envelope, effectiveKind.wireName, effectiveDirection.wireName, explicitTransfer,
                )
                val effectiveLast4 = if (isWallet) {
                    accountEvidence.localIdentifiers.firstOrNull { it.kind == BankIdentifierKind.WALLET_CARD }?.suffix ?: parsed.last4
                } else parsed.last4

                // Abbinamento conto via CardLink (§9.2)
                val linkedAccountId = effectiveLast4?.let { last4 ->
                    cur.cardLinks.firstOrNull {
                        it.sourceId.equals(envelope.sourceId, ignoreCase = true) && it.last4 == last4
                    }?.accountId
                }

                val maskedText = if (parsed.matchedProfileId == null && !isWallet) {
                    TextNormalizer.maskForTeach(TextNormalizer.normalizeWorkingText(envelope.title, envelope.subtitle, envelope.body))
                } else null
                val newDraft = BankDraftItem(
                    id = replaces?.id ?: UUID.randomUUID().toString(),
                    status = status,
                    memoryScope = identity?.scope,
                    channel = envelope.channel.wireName,
                    sourceId = envelope.sourceId,
                    sourceLabel = envelope.sourceLabel,
                    direction = effectiveDirection.wireName,
                    kind = effectiveKind.wireName,
                    amountCents = amt?.cents,
                    currency = amt?.currency ?: appCurrency,
                    last4 = effectiveLast4,
                    rawMerchant = effectiveRawMerchant,
                    cleanedMerchant = effectiveCleanedMerchant,
                    merchantKey = effectiveMerchantKey,
                    displayName = effectiveDisplayName,
                    suggestedCategory = parsed.ruleAppliedCategory ?: parsed.memoryAppliedCategory,
                    suggestedAccountId = linkedAccountId,
                    eventAtEpochSeconds = parsed.eventAtEpochSeconds,
                    createdAtEpochSeconds = nowEpochSeconds,
                    preauthSuspect = parsed.preauthSuspect,
                    isFromSms = envelope.channel == NotificationChannel.IOS_SMS,
                    foreignCurrencyNotice = parsed.foreignCurrencyNotice,
                    fingerprint = parsed.fingerprint,
                    deliveryHash = deliveryHash,
                    operationHash = parsed.operationHash,
                    suggestsOwnTransfer = explicitTransfer,
                    transferReferenceHash = transferReference,
                    accountEvidence = accountEvidence,
                    awaitsSettlement = parsed.awaitsSettlement,
                    settledAuthorization = settlesAuthorization,
                    maskedText = maskedText,
                    formatTitleKey = maskedText?.let { BankNotificationClassifier.titleKey(envelope) },
                    ignoreSignature = parsed.ignoreSignature,
                    templateId = parsed.templateId,
                    templateProvisional = parsed.templateProvisional,
                    fieldOrigins = if (parsed.amountFromTemplate) mapOf("amount" to "template", "currency" to "template") else emptyMap(),
                    counterpartyRole = parsed.counterpartyRole?.wireName,
                    amountAmbiguous = parsed.amountAmbiguous,
                    isInstantTransfer = transferSignals.isInstant,
                    hasFeeOrFxMarker = transferSignals.hasFeeOrFxMarker,
                    declaredFeeCents = transferSignals.declaredFeeCents,
                    selfTransferPhrase = transferSignals.selfTransferPhrase,
                )
                val templateId = parsed.templateId
                if (templateId != null && !fromListener && memory != null && identity != null) withContext(Dispatchers.IO) {
                    memory.write(identity) { it.touchBankFormat(envelope.sourceId, templateId, nowEpochSeconds) }
                }

                // Rilevamento doppione tra sorgenti diverse (§8.2)
                val possibleDup = if (amt != null) {
                    val existingSnapshots = cur.activeDrafts.mapNotNull { d ->
                        if (d.awaitsSettlement) return@mapNotNull null
                        val c = d.amountCents ?: return@mapNotNull null
                        DraftSnapshotForDedup(
                            id = d.id,
                            sourceId = d.sourceId,
                            channel = NotificationChannel.fromWire(d.channel),
                            direction = MovementDirection.entries.firstOrNull { it.wireName == d.direction } ?: MovementDirection.UNKNOWN,
                            amountCents = c,
                            currency = d.currency,
                            last4 = d.last4,
                            eventAtEpochSeconds = d.eventAtEpochSeconds
                        )
                    }
                    val similar = cur.activeDrafts.firstOrNull { existing ->
                        !existing.awaitsSettlement && existing.channel == envelope.channel.wireName &&
                            existing.sourceId.equals(envelope.sourceId, ignoreCase = true) &&
                            existing.direction == effectiveDirection.wireName && existing.amountCents == amt.cents &&
                            existing.currency == amt.currency && existing.last4 == effectiveLast4 &&
                            existing.merchantKey == effectiveMerchantKey &&
                            isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, 600)
                    }
                    similar?.id ?: BankNotificationEngine.findCrossSourceDuplicate(
                        DraftSnapshotForDedup(
                            id = newDraft.id,
                            sourceId = newDraft.sourceId,
                            channel = envelope.channel,
                            direction = effectiveDirection,
                            amountCents = amt.cents,
                            currency = amt.currency,
                            last4 = effectiveLast4,
                            eventAtEpochSeconds = parsed.eventAtEpochSeconds
                        ),
                        existingSnapshots
                    )
                } else null

                val finalDraft = newDraft.copy(possibleDuplicateOfId = possibleDup)
                val activeCount = cur.activeDrafts.size
                val nextDrafts = if (replaces != null) {
                    cur.drafts.filterNot { it.id == replaces.id } + finalDraft
                } else if (activeCount >= MAX_ACTIVE_DRAFTS) {
                    val oldestActiveId = cur.activeDrafts.lastOrNull()?.id
                    cur.drafts.filterNot { it.id == oldestActiveId } + finalDraft
                } else {
                    cur.drafts + finalDraft
                }
                val nextAccepted = recordAccepted(cur.acceptedBySource, envelope.sourceId, nowEpochSeconds)
                val updatedLinks = trackAccountEvidence(suspendIncompatibleSourceOnly(cur.accountLinks, finalDraft), finalDraft)
                val changes = cur.accountLinks.zip(updatedLinks).mapNotNull { (old, updated) ->
                    val seen = updated.lastSeenAtEpochSeconds.takeIf { it != old.lastSeenAtEpochSeconds }
                    val suspended = updated.suspended && !old.suspended
                    if (seen == null && !suspended) null else updated.id to BankLinkActivity(updated.lastSeenAtEpochSeconds, updated.suspended)
                }.toMap()
                val scope = identity?.scope
                writeLocked(cur.copy(
                    drafts = nextDrafts, sourceHealth = updatedHealth, acceptedBySource = nextAccepted,
                    accountLinks = updatedLinks,
                    memoryActivityScope = if (changes.isEmpty() || scope == null) cur.memoryActivityScope else scope,
                    memoryLinkActivity = if (changes.isEmpty() || scope == null) cur.memoryLinkActivity else {
                        val activeIds = updatedLinks.map { it.id }.toSet()
                        cur.memoryLinkActivity.takeIf { cur.memoryActivityScope == scope }.orEmpty()
                            .filterKeys { it in activeIds } + changes
                    },
                ))
                return@withLock finalDraft
            }
        }
    }

    private fun isNear(first: Long, second: Long, within: Long): Boolean =
        runCatching { Math.subtractExact(first, second) in -within..within }.getOrDefault(false)

    suspend fun saveAccountLink(
        link: BankAccountLink,
        requiresEnabled: Boolean = false,
        legacyEnabled: Boolean = false,
    ): Boolean = mutex.withLock {
        val normalized = link.validated() ?: return@withLock false
        val identity = memory?.identity()
        val current = currentLocked(identity)
        if (requiresEnabled && (!current.enabled ||
                normalized.enabled && !current.connection(normalized.accountId, legacyEnabled).enabled)
        ) return@withLock false
        val links = current.accountLinks.filterNot { it.id == normalized.id }
        if (links.size >= 1000) return@withLock false
        if (identity == null) {
            writeLocked(current.copy(accountLinks = links + normalized))
        } else {
            val saved = withContext(Dispatchers.IO) {
                if (!initializeMemoryLocked(identity)) false
                else memory.write(identity) { memory.saveLink(it, normalized) } != null
            }
            if (!saved) return@withLock false
            if (persisted.memoryActivityScope == identity.scope) {
                writeDisk(persisted.copy(memoryLinkActivity = persisted.memoryLinkActivity - normalized.id))
            }
            // La proiezione legge tutto il grafo (fino a 50k archi): mai sul thread principale.
            withContext(Dispatchers.IO) { publishLocked(identity) }
        }
        true
    }

    internal inner class BankConfirmationScope {
        /** Persist the intent before Room, so a saved movement can be reconciled after process death. */
        suspend fun stageLearning(
            draft: BankDraftItem,
            transactionId: String,
            scope: String?,
            observedAccounts: List<Pair<BankIdentifier, String>>,
            title: String?,
            categoryId: String?,
            direction: String,
            remember: Boolean = true,
            rememberMerchant: Boolean = true,
            chosenAccountId: String? = null,
            rememberIdentifier: Boolean = false,
            linkAccountToSource: Boolean = false,
            contradictedVerifiedAccount: Boolean = false,
            reinforcedProbableAccount: Boolean = false,
            contradictedProbableAccount: Boolean = false,
            expectedProbableAccountId: String? = null,
            formatConfirmation: BankFormatConfirmation? = null,
        ) = withContext(Dispatchers.IO) {
            val identity = memory?.identity()
            if (scope == null || scope != identity?.scope) return@withContext
            val now = System.currentTimeMillis() / 1000
            val learning = if (remember) learningFor(
                current = currentLocked(identity),
                draft = draft,
                scope = scope,
                accounts = observedAccounts,
                title = title,
                categoryId = categoryId,
                direction = direction,
                now = now,
                rememberMerchant = rememberMerchant,
                chosenAccountId = chosenAccountId,
                rememberIdentifier = rememberIdentifier,
                linkAccountToSource = linkAccountToSource,
                contradictedVerifiedAccount = contradictedVerifiedAccount,
                reinforcedProbableAccount = reinforcedProbableAccount,
                contradictedProbableAccount = contradictedProbableAccount,
                expectedProbableAccountId = expectedProbableAccountId,
            ) else null
            try {
                writeDisk(persisted.copy(drafts = persisted.drafts.map {
                    if (it.id == draft.id) it.copy(memoryScope = scope, memoryTransactionId = transactionId,
                        memoryLearning = learning, formatFeedback = formatConfirmation?.let { confirmation ->
                            draft.formatFeedbackFor(confirmation, now)
                        }) else it
                }))
            } catch (_: IOException) {
                // A failed memory journal must not prevent the authoritative ledger save.
            }
        }
    }

    /** Keep account-link mutations and the actual ledger write in a single confirmation order. */
    internal suspend fun <T> withAccountSnapshot(action: suspend BankConfirmationScope.(BankInboxSnapshot) -> T): T =
        mutex.withLock { BankConfirmationScope().action(currentLocked(memory?.identity())) }

    private fun suspendIncompatibleSourceOnly(links: List<BankAccountLink>, draft: BankDraftItem): List<BankAccountLink> {
        val evidence = draft.accountEvidence ?: return links
        val key = evidence.local
        val source = BankAccountIdentity.sourceKey(draft.sourceId)
        val outsideScope = evidence.settlement || draft.suggestsOwnTransfer ||
            draft.kind in setOf("transferOut", "transferIn", "directDebit", "incomeOther", "withdrawal")
        if (!outsideScope && (!evidence.cardPayment || draft.kind != "cardPayment")) return links
        return links.map { link ->
            if (link.kind != BankIdentifierKind.SOURCE_ONLY || link.sourceId != source || !link.verified || !link.enabled)
                return@map link
            val exact = key?.let { identifier ->
                links.filter { candidate ->
                    candidate.sourceId == source && candidate.kind == identifier.kind &&
                        candidate.suffix == identifier.suffix && candidate.verified && candidate.enabled
                }.map { candidate -> candidate.accountId.lowercase(Locale.ROOT) }.toSet()
            }
            if (outsideScope || evidence.ambiguous ||
                (key != null && exact != setOf(link.accountId.lowercase(Locale.ROOT)))) {
                link.copy(suspended = true)
            } else link
        }
    }

    private fun trackAccountEvidence(links: List<BankAccountLink>, draft: BankDraftItem): List<BankAccountLink> {
        val evidence = draft.accountEvidence ?: return links
        if (evidence.ambiguous || evidence.settlement) return links
        val keys = (evidence.localIdentifiers + listOfNotNull(evidence.debit, evidence.credit)).toSet()
        val source = BankAccountIdentity.sourceKey(draft.sourceId)
        if (keys.isEmpty()) return links
        return links.map { link ->
            if (link.sourceId == source && keys.any { it.kind == link.kind && it.suffix == link.suffix }) {
                link.copy(lastSeenAtEpochSeconds = maxOf(link.lastSeenAtEpochSeconds ?: 0L, draft.eventAtEpochSeconds))
            } else link
        }
    }

    private fun observeAccounts(
        links: List<BankAccountLink>,
        draft: BankDraftItem,
        selected: List<Pair<BankIdentifier, String>>,
        now: Long,
    ): List<BankAccountLink> {
        val evidence = draft.accountEvidence ?: return links
        if (evidence.ambiguous || evidence.settlement) return links
        val source = BankAccountIdentity.sourceKey(draft.sourceId)
        val allowed = (evidence.localIdentifiers + listOfNotNull(evidence.debit, evidence.credit)).toSet()
        var updated = links
        for ((key, accountId) in selected) {
            if (key !in allowed) continue
            val existing = updated.firstOrNull {
                it.kind == key.kind && it.suffix == key.suffix && it.sourceId == source &&
                    it.accountId.equals(accountId, ignoreCase = true)
            }
            if (existing != null || updated.size >= 1000) continue
            val observation = BankAccountLink(
                sourceId = source, kind = key.kind, suffix = key.suffix, accountId = accountId,
                updatedAtEpochSeconds = now, lastSeenAtEpochSeconds = draft.eventAtEpochSeconds,
            ).validated() ?: continue
            updated = updated + observation
        }
        return updated
    }

    private fun learningFor(
        current: BankInboxSnapshot,
        draft: BankDraftItem,
        scope: String,
        accounts: List<Pair<BankIdentifier, String>>,
        title: String?,
        categoryId: String?,
        direction: String,
        now: Long,
        rememberMerchant: Boolean,
        chosenAccountId: String? = null,
        rememberIdentifier: Boolean = false,
        linkAccountToSource: Boolean = false,
        contradictedVerifiedAccount: Boolean = false,
        reinforcedProbableAccount: Boolean = false,
        contradictedProbableAccount: Boolean = false,
        expectedProbableAccountId: String? = null,
    ): BankMemoryLearning {
        val observed = observeAccounts(emptyList(), draft, accounts, now).map { link ->
            val prior = current.accountLinks.firstOrNull {
                it.sourceId == link.sourceId && it.kind == link.kind && it.suffix == link.suffix && it.accountId == link.accountId
            }
            prior?.copy(verified = false) ?: link
        }.filterNot { it.suspended || !it.enabled }
        val identifiers = if (draft.accountEvidence?.ambiguous == true || draft.accountEvidence?.settlement == true) {
            emptyList()
        } else {
            draft.accountEvidence?.localIdentifiers.orEmpty()
        }
        return BankMemoryLearning(
            scope = scope,
            links = observed,
            title = title?.let(BankMemoryAdapter::safeTitle),
            categoryId = categoryId,
            direction = direction,
            rememberMerchant = rememberMerchant,
            chosenAccountId = chosenAccountId,
            sourceId = draft.sourceId,
            identifiers = identifiers,
            rememberIdentifier = rememberIdentifier,
            linkAccountToSource = linkAccountToSource,
            contradictedVerifiedAccount = contradictedVerifiedAccount,
            reinforcedProbableAccount = reinforcedProbableAccount,
            contradictedProbableAccount = contradictedProbableAccount,
            expectedProbableAccountId = expectedProbableAccountId,
        )
    }

    suspend fun markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountForSource: Pair<String, String?>? = null,
        accountId: String? = null,
        learnMerchant: Triple<String, String, String?>? = null, // (rawCleaned, customName, categoryName)
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        observedAccounts: List<Pair<BankIdentifier, String>> = emptyList(),
        learnedTitle: String? = null,
        learnedCategoryId: String? = null,
        learnedDirection: String? = null,
        expectedMemoryScope: String? = memory?.identity()?.scope,
        reinforceMemory: Boolean = true,
        rememberMerchantMemory: Boolean = true,
        rememberIdentifier: Boolean = false,
        linkAccountToSource: Boolean = false,
        contradictedVerifiedAccount: Boolean = false,
        reinforcedProbableAccount: Boolean = false,
        contradictedProbableAccount: Boolean = false,
        expectedProbableAccountId: String? = null,
        formatConfirmation: BankFormatConfirmation? = null,
    ) = mutex.withLock {
        val identity = memory?.identity()
        if (identity?.scope != expectedMemoryScope) return@withLock
        val cur = currentLocked(identity)
        val current = cur.activeDrafts.firstOrNull { it.id == draftId && !it.awaitsSettlement } ?: return@withLock
        val scope = identity?.scope
        val learning = if (scope != null && linkedTransactionId != null) {
            val staged = persisted.drafts.firstOrNull {
                it.id == draftId && it.memoryScope == scope && it.memoryTransactionId == linkedTransactionId
            }?.memoryLearning
            if (staged != null || !reinforceMemory) staged else {
                val fields = learningFor(
                    current = cur,
                    draft = current,
                    scope = scope,
                    accounts = observedAccounts,
                    title = learnedTitle,
                    categoryId = learnedCategoryId,
                    direction = learnedDirection ?: current.direction,
                    now = nowEpochSeconds,
                    rememberMerchant = rememberMerchantMemory,
                    chosenAccountId = accountId,
                    rememberIdentifier = rememberIdentifier,
                    linkAccountToSource = linkAccountToSource,
                    contradictedVerifiedAccount = contradictedVerifiedAccount,
                    reinforcedProbableAccount = reinforcedProbableAccount,
                    contradictedProbableAccount = contradictedProbableAccount,
                    expectedProbableAccountId = expectedProbableAccountId,
                )
                val explicit = if (rememberAccountForSource != null && accountId != null) {
                    val (source, suffix) = rememberAccountForSource
                    BankAccountLink(sourceId = source, kind = if (suffix == null) BankIdentifierKind.SOURCE_ONLY else BankIdentifierKind.CARD,
                        suffix = suffix, accountId = accountId, verified = true, updatedAtEpochSeconds = nowEpochSeconds).validated()
                } else null
                fields.copy(links = fields.links + listOfNotNull(explicit))
            }
        } else null
        val stagedFormat = persisted.drafts.firstOrNull {
            it.id == draftId && it.memoryScope == scope && it.memoryTransactionId == linkedTransactionId
        }?.formatFeedback
        val feedback = stagedFormat ?: formatConfirmation?.takeIf { scope != null && linkedTransactionId != null }
            ?.let { current.formatFeedbackFor(it, nowEpochSeconds) }
        val updatedDrafts = persisted.drafts.map {
            if (it.id == draftId) it.copy(
                status = BankDraftStatus.CONFIRMED,
                resolvedAtEpochSeconds = nowEpochSeconds,
                linkedTransactionId = linkedTransactionId,
                memoryScope = scope,
                memoryTransactionId = null,
                memoryLearning = learning,
                maskedText = null,
                pairId = null,
                formatFeedback = feedback,
            ) else it
        }
        val (dissolvedDrafts, dissolvedPairs) = dissolveActivePairsContaining(updatedDrafts, persisted.transferPairs, draftId)
        if (memory != null) {
            withContext(Dispatchers.IO) {
                writeDisk(persisted.copy(drafts = dissolvedDrafts, transferPairs = dissolvedPairs))
                if (identity != null && (learning != null || feedback != null) && initializeMemoryLocked(identity)) {
                    recoverMemoryLocked(identity, nowEpochSeconds)
                }
                publishLocked(identity)
            }
            return@withLock
        }
        var nextLinks = cur.cardLinks
        if (rememberAccountForSource != null && accountId != null) {
            val (src, l4) = rememberAccountForSource
            nextLinks = nextLinks.filterNot { it.sourceId.equals(src, ignoreCase = true) && it.last4 == l4 } +
                BankCardLink(src, l4, accountId)
        }
        var nextMemory = cur.merchantMemory
        if (learnMerchant != null) {
            val (rawCleaned, customName, categoryName) = learnMerchant
            val key = MerchantNameCleaner.memoryKey(rawCleaned)
            if (key != null && customName.isNotBlank()) {
                val rule = StoredMerchantMemory(key, rawCleaned, customName.trim(), categoryName, nowEpochSeconds)
                nextMemory = (listOf(rule) + nextMemory.filterNot { it.merchantKey == key }).take(MAX_MERCHANT_MEMORY)
            }
        }
        writeLocked(cur.copy(drafts = updatedDrafts, cardLinks = nextLinks, merchantMemory = nextMemory,
            accountLinks = observeAccounts(cur.accountLinks, current, observedAccounts, nowEpochSeconds)))
    }

    // MARK: - Strato 3 & Wallet Store Operations (§27, S-83w2)

    suspend fun accountLinkState(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
    ): String? = mutex.withLock {
        val adapter = memory ?: return@withLock null
        val identity = adapter.identity()
        withContext(Dispatchers.IO) {
            adapter.service.read(identity) { graph ->
                graph.accountLinkState(BankAccountIdentity.sourceKey(sourceId), kind.wire, suffix, accountId)
            }
        }
    }

    suspend fun verifyIdentifierLink(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String = "verify:${UUID.randomUUID()}",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val src = BankAccountIdentity.sourceKey(sourceId)
        val cleanSuffix = if (kind == BankIdentifierKind.SOURCE_ONLY) "" else (kind.suffix(suffix) ?: return@withLock false)
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) false
            else adapter.write(identity) { graph ->
                val node = MemoryNode.identifier(src, kind.wire, cleanSuffix)
                val payload = buildJsonObject {
                    put("enabled", true)
                    put("updatedAt", nowEpochSeconds)
                }.toString()
                graph.verifyAccountAndRevokeSuspended(
                    identifier = node,
                    accountId = accountId,
                    event = MemoryEvent(eventId, nowEpochSeconds, EvidenceKind.CORRECT),
                    payload = payload,
                )
            } != null
        }
        if (ok) withContext(Dispatchers.IO) { publishLocked(identity) }
        ok
    }

    suspend fun recordAssumedIdentifierLink(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String = "assume:${UUID.randomUUID()}",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val src = BankAccountIdentity.sourceKey(sourceId)
        val cleanSuffix = kind.suffix(suffix) ?: return@withLock false
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) false
            else adapter.write(identity) { graph ->
                val node = MemoryNode.identifier(src, kind.wire, cleanSuffix)
                val payload = buildJsonObject {
                    put("enabled", true)
                    put("updatedAt", nowEpochSeconds)
                }.toString()
                graph.record(
                    MemoryLink(node, MemoryNode.account(accountId), "uses_account", "source=$src"),
                    MemoryEvent(eventId, nowEpochSeconds, EvidenceKind.ASSUME),
                    payload,
                )
            } != null
        }
        if (ok) withContext(Dispatchers.IO) { publishLocked(identity) }
        ok
    }

    /** §27.4 / W01: interruttore «Pagamenti col telefono (Wallet)» in Conti. */
    suspend fun setWalletEnabled(
        accountId: String,
        enabled: Boolean,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        customLast4: String? = null,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val current = currentLocked(identity)
        val verifiedCards = current.associationEdges
            .filter { it.accountId.equals(accountId, ignoreCase = true) && it.kind == BankIdentifierKind.CARD && it.state == "verified" && it.enabled }
            .map { it.suffix }
            .distinct()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) false
            else adapter.write(identity) { graph ->
                graph.setWalletEnabled(
                    accountId = accountId,
                    enabled = enabled,
                    walletSourceKey = walletSourceId,
                    cardSuffixes = verifiedCards,
                    customLast4 = customLast4,
                    eventId = "wallet-toggle:${UUID.randomUUID()}",
                    at = nowEpochSeconds,
                )
            } != null
        }
        if (ok) withContext(Dispatchers.IO) { publishLocked(identity) }
        ok
    }

    /** §27.4 / W03: rileva coppie Wallet + banca e promuove automaticamente i `walletCard` `assumed` verso lo stesso conto verificato. */
    suspend fun reconcileWalletPairs(
        activeAccountIds: Set<String>,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): List<BankWalletPairMatch> = mutex.withLock {
        val adapter = memory
        val identity = adapter?.identity()
        val current = currentLocked(identity)
        val pairs = BankWalletPairing.pairs(current.activeDrafts, current.activeAssociationEdges, activeAccountIds)
        if (adapter != null && identity != null) {
            var promoted = false
            withContext(Dispatchers.IO) {
                for (pair in pairs) {
                    val suffix = pair.autoVerifyWalletSuffix ?: continue
                    val bankAccountId = pair.bankAccountId ?: continue
                    val wallet = current.activeDrafts.firstOrNull { it.id == pair.walletDraftId } ?: continue
                    if (initializeMemoryLocked(identity)) {
                        val did = adapter.write(identity) { graph ->
                            graph.promoteAssumedWalletCard(
                                walletSourceKey = wallet.sourceId,
                                suffix = suffix,
                                accountId = bankAccountId,
                                eventId = "wallet-autoverify|${wallet.id}|${pair.bankDraftId}",
                                at = nowEpochSeconds,
                            )
                        } == true
                        if (did) promoted = true
                    }
                }
                if (promoted) publishLocked(identity)
            }
        }
        pairs
    }

    /** §27.4 / W08: «Tieni uno solo» -> resta la bozza banca (eredita esercente del Wallet se vuoto); Wallet diventa `duplicateOfId`. */
    suspend fun keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: Triple<String, String, String>? = null, // (walletSourceId, walletSuffix, bankAccountId)
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankDraftItem? = mutex.withLock {
        val adapter = memory
        val identity = adapter?.identity()
        val current = currentLocked(identity)
        val wallet = current.activeDrafts.firstOrNull { it.id == walletDraftId } ?: return@withLock null
        val bank = current.activeDrafts.firstOrNull { it.id == bankDraftId } ?: return@withLock null

        val bankHasNoMerchant = bank.cleanedMerchant.isNullOrBlank()
        val walletHasMerchant = !wallet.cleanedMerchant.isNullOrBlank()
        val updatedBank = if (bankHasNoMerchant && walletHasMerchant) {
            bank.copy(
                rawMerchant = wallet.rawMerchant,
                cleanedMerchant = wallet.cleanedMerchant,
                merchantKey = wallet.merchantKey,
                displayName = wallet.displayName,
                merchantInheritedFromWallet = true,
                possibleDuplicateOfId = if (bank.possibleDuplicateOfId == wallet.id) null else bank.possibleDuplicateOfId,
            )
        } else {
            bank.copy(
                possibleDuplicateOfId = if (bank.possibleDuplicateOfId == wallet.id) null else bank.possibleDuplicateOfId,
            )
        }
        val updatedWallet = wallet.copy(
            status = BankDraftStatus.DISMISSED,
            resolvedAtEpochSeconds = nowEpochSeconds,
            duplicateOfId = bank.id,
            maskedText = null,
        )
        val nextDrafts = current.drafts.map {
            when (it.id) {
                bank.id -> updatedBank
                wallet.id -> updatedWallet
                else -> it
            }
        }
        writeLocked(current.copy(drafts = nextDrafts))

        if (verifyDeviceCard != null && adapter != null && identity != null) {
            val (wSource, wSuffix, bAccId) = verifyDeviceCard
            withContext(Dispatchers.IO) {
                if (initializeMemoryLocked(identity)) {
                    adapter.write(identity) { graph ->
                        val node = MemoryNode.identifier(BankAccountIdentity.sourceKey(wSource), "walletCard", wSuffix)
                        val payload = buildJsonObject {
                            put("enabled", true)
                            put("updatedAt", nowEpochSeconds)
                        }.toString()
                        graph.verifyAccountAndRevokeSuspended(
                            identifier = node,
                            accountId = bAccId,
                            event = MemoryEvent("wallet-device|$walletDraftId|$bankDraftId", nowEpochSeconds, EvidenceKind.CORRECT),
                            payload = payload,
                        )
                    }
                    publishLocked(identity)
                }
            }
        }
        updatedBank
    }

    /** §27.4: «Sono due pagamenti» -> separa la coppia Wallet + banca. */
    suspend fun separateWalletPair(walletDraftId: String, bankDraftId: String) = mutex.withLock {
        val current = currentLocked(memory?.identity())
        val updated = current.drafts.map { d ->
            when (d.id) {
                walletDraftId -> d.copy(
                    walletPairDismissed = true,
                    possibleDuplicateOfId = if (d.possibleDuplicateOfId == bankDraftId) null else d.possibleDuplicateOfId,
                )
                bankDraftId -> d.copy(
                    walletPairDismissed = true,
                    possibleDuplicateOfId = if (d.possibleDuplicateOfId == walletDraftId) null else d.possibleDuplicateOfId,
                )
                else -> d
            }
        }
        writeLocked(current.copy(drafts = updated))
    }

    suspend fun dismissDraft(draftId: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L) = mutex.withLock {
        val cur = _state.value
        val updated = cur.drafts.map {
            if (it.id == draftId) it.copy(status = BankDraftStatus.DISMISSED, resolvedAtEpochSeconds = nowEpochSeconds, maskedText = null, pairId = null) else it
        }
        val (cleanDrafts, cleanPairs) = dissolveActivePairsContaining(updated, cur.transferPairs, draftId)
        writeLocked(cur.copy(drafts = cleanDrafts, transferPairs = cleanPairs))
    }

    // MARK: - Strato 4 · Transfer Pairing Actions (§28, S-83g2)

    private fun dissolveActivePairsContaining(
        drafts: List<BankDraftItem>,
        pairs: List<BankTransferPair>,
        draftId: String,
    ): Pair<List<BankDraftItem>, List<BankTransferPair>> {
        val cleared = mutableSetOf<String>()
        val kept = pairs.filterNot { p ->
            val remove = (p.state == BankTransferPairState.PROPOSED || p.state == BankTransferPairState.FUSED) &&
                (p.debitDraftId == draftId || p.creditDraftId == draftId)
            if (remove) {
                cleared += p.debitDraftId
                cleared += p.creditDraftId
            }
            remove
        }
        val nextDrafts = if (cleared.isEmpty()) drafts else drafts.map {
            if (it.id in cleared) it.copy(pairId = null) else it
        }
        return nextDrafts to kept
    }

    /** §28.5: calcola l'abbinamento trasferimenti ad app aperta (mai nel listener). Idempotente. */
    suspend fun reconcileTransferPairs(
        accounts: List<AccountEntity>,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        extraPersonAliases: Set<String> = emptySet(),
        pruneExpired: Boolean = false,
    ): BankTransferPairingResult = mutex.withLock {
        val identity = memory?.identity()
        if (identity != null) {
            withContext(Dispatchers.IO) { publishLocked(identity) }
        }
        var current = currentLocked(identity)
        if (pruneExpired) {
            current = pruneLocked(current, nowEpochSeconds)
        }
        val rules = BankDraftAccounts(accounts, current)
        val eligibleIds = BankAccountIdentity.eligible(accounts).map { it.id }.toSet()
        val edges = current.associationEdges.filter { it.accountId in eligibleIds }
        val walletPairs = rules.walletPairs()
        val walletPairedIds = walletPairs.flatMap { listOf(it.walletDraftId, it.bankDraftId) }.toSet()

        val resolvedAccounts = LinkedHashMap<String, BankTransferSideAccount>()
        for (draft in current.activeDrafts) {
            val assoc = rules.resolveAssociation(draft, nowEpochSeconds = nowEpochSeconds)
            val resolvedId = if (assoc.state == BankAssociationState.VERIFIED || assoc.state == BankAssociationState.PROBABLE) {
                assoc.accountId
            } else null
            resolvedAccounts[draft.id] = BankTransferSideAccount(
                accountId = resolvedId,
                isVerified = assoc.state == BankAssociationState.VERIFIED,
                scopeAccountIds = rules.scopeAccountIds(draft.sourceId),
            )
        }

        val allPersonAliases = current.memoryPersonAliases + extraPersonAliases
        val evaluated = BankTransferPairing.evaluate(
            activeDrafts = current.activeDrafts,
            existingPairs = current.transferPairs,
            resolvedAccounts = resolvedAccounts,
            verifiedLinks = edges,
            selfNames = current.memorySelfNames,
            personAliases = allPersonAliases,
            normalHistoryCounterparties = current.memoryNormalHistoryCounterparties,
            learnedTransferPairs = current.memoryTransferPairs,
            walletPairedDraftIds = walletPairedIds,
            nowEpochSeconds = nowEpochSeconds,
        )

        val activePairByDraft = LinkedHashMap<String, String>()
        for (pair in evaluated.activePairs) {
            activePairByDraft[pair.debitDraftId] = pair.id
            activePairByDraft[pair.creditDraftId] = pair.id
        }
        val updatedDrafts = current.drafts.map { d ->
            val expected = if (d.status == BankDraftStatus.PENDING || d.status == BankDraftStatus.INCOMPLETE) {
                activePairByDraft[d.id]
            } else null
            if (d.pairId != expected) d.copy(pairId = expected) else d
        }
        val next = current.copy(drafts = updatedDrafts, transferPairs = evaluated.pairs)
        if (next != current || pruneExpired) {
            writeLocked(next)
        }
        _lastTransferPairing.value = evaluated
        evaluated
    }

    /** T02: promuove una coppia T2 a T1 fusa (`USER_PROMOTED`). */
    suspend fun promoteTransferPair(
        pairId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankTransferPair? = mutex.withLock {
        val current = currentLocked(memory?.identity())
        val idx = current.transferPairs.indexOfFirst { it.id == pairId && it.state == BankTransferPairState.PROPOSED }
        if (idx < 0) return@withLock null
        val promoted = current.transferPairs[idx].copy(
            tier = BankTransferPairTier.FUSED,
            state = BankTransferPairState.FUSED,
            reason = BankTransferPairReason.USER_PROMOTED,
        )
        val nextPairs = current.transferPairs.toMutableList().apply { set(idx, promoted) }
        val nextDrafts = current.drafts.map { d ->
            if (d.id == promoted.debitDraftId || d.id == promoted.creditDraftId) d.copy(pairId = promoted.id) else d
        }
        writeLocked(current.copy(drafts = nextDrafts, transferPairs = nextPairs))
        promoted
    }

    /** T05: crea una coppia T1 fusa da una scelta esplicita nella lista «Quale di questi?». */
    suspend fun promoteDraftsAsTransferPair(
        debitDraftId: String,
        creditDraftId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankTransferPair? = mutex.withLock {
        val current = currentLocked(memory?.identity())
        val debit = current.activeDrafts.firstOrNull { it.id == debitDraftId } ?: return@withLock null
        val credit = current.activeDrafts.firstOrNull { it.id == creditDraftId } ?: return@withLock null
        val pid = BankTransferPairing.pairId(debit.id, credit.id)
        val fee = if (debit.amountCents != null && credit.amountCents != null && debit.amountCents > credit.amountCents) {
            debit.amountCents - credit.amountCents
        } else null
        val pair = BankTransferPair(
            id = pid,
            debitDraftId = debit.id,
            creditDraftId = credit.id,
            tier = BankTransferPairTier.FUSED,
            reason = BankTransferPairReason.USER_PROMOTED,
            state = BankTransferPairState.FUSED,
            createdAtEpochSeconds = nowEpochSeconds,
            feeCents = fee,
        )
        val nextPairs = current.transferPairs.filterNot { it.id == pid && it.state != BankTransferPairState.CONFIRMED } + pair
        val nextDrafts = current.drafts.map { d ->
            if (d.id == debit.id || d.id == credit.id) d.copy(pairId = pid) else d
        }
        writeLocked(current.copy(drafts = nextDrafts, transferPairs = nextPairs))
        pair
    }

    /** T03 / T18 / T24: «No, sono due movimenti» oppure «Separa» -> coppia `REJECTED`. */
    suspend fun rejectTransferPair(
        pairId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ) = mutex.withLock {
        val current = currentLocked(memory?.identity())
        val idx = current.transferPairs.indexOfFirst { it.id == pairId }
        if (idx < 0) return@withLock
        val pair = current.transferPairs[idx]
        val debitDraft = current.drafts.firstOrNull { it.id == pair.debitDraftId }
        val creditDraft = current.drafts.firstOrNull { it.id == pair.creditDraftId }
        val cpKey = if (debitDraft != null && creditDraft != null) {
            BankTransferPairing.primaryCounterpartyKey(debitDraft, creditDraft)
        } else null
        val rejected = pair.copy(
            state = BankTransferPairState.REJECTED,
            rejectedAtEpochSeconds = nowEpochSeconds,
            rejectedCounterpartyKey = cpKey,
        )
        val nextPairs = current.transferPairs.toMutableList().apply { set(idx, rejected) }
        val nextDrafts = current.drafts.map { d ->
            if (d.id == pair.debitDraftId || d.id == pair.creditDraftId) {
                d.copy(
                    pairId = null,
                    rejectedPairIds = if (pairId in d.rejectedPairIds) d.rejectedPairIds else d.rejectedPairIds + pairId,
                )
            } else d
        }
        writeLocked(current.copy(drafts = nextDrafts, transferPairs = nextPairs))
    }

    /** Marca una coppia trasferimento e le due bozze come confermate e apprende S9 `transfer_pair` (§28.5). */
    suspend fun markTransferPairConfirmed(
        pairId: String,
        debitDraftId: String,
        creditDraftId: String,
        debitTransactionId: String,
        creditTransactionId: String,
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ) = mutex.withLock {
        val identity = memory?.identity()
        val current = currentLocked(identity)
        val nextPairs = current.transferPairs.map { p ->
            if (p.id == pairId) p.copy(state = BankTransferPairState.CONFIRMED) else p
        }
        val nextDrafts = current.drafts.map { d ->
            when (d.id) {
                debitDraftId -> d.copy(
                    status = BankDraftStatus.CONFIRMED,
                    resolvedAtEpochSeconds = nowEpochSeconds,
                    linkedTransactionId = debitTransactionId,
                    maskedText = null,
                    pairId = pairId,
                    learnedAt = nowEpochSeconds,
                )
                creditDraftId -> d.copy(
                    status = BankDraftStatus.CONFIRMED,
                    resolvedAtEpochSeconds = nowEpochSeconds,
                    linkedTransactionId = creditTransactionId,
                    maskedText = null,
                    pairId = pairId,
                    learnedAt = nowEpochSeconds,
                )
                else -> d
            }
        }
        writeLocked(current.copy(drafts = nextDrafts, transferPairs = nextPairs))
        val adapter = memory
        if (adapter != null && identity != null && initializeMemoryLocked(identity)) {
            withContext(Dispatchers.IO) {
                adapter.write(identity) { graph ->
                    graph.recordTransferPair(
                        debitAccountId = debitAccountId,
                        creditAccountId = creditAccountId,
                        counterpartyKey = counterpartyKey,
                        eventId = "transfer-pair|$pairId|confirm",
                        at = nowEpochSeconds,
                        explicit = false,
                        origin = "transfer_pair",
                    )
                }
                publishLocked(identity)
            }
        }
    }

    /** T10 Annulla: riporta una bozza confermata a `PENDING` e invalida l'evidenza in memoria (§29.4.6). */
    suspend fun revertDraftToPending(draftId: String, undoEventId: String? = null) = mutex.withLock {
        val identity = memory?.identity()
        val current = currentLocked(identity)
        if (current.drafts.none { it.id == draftId }) return@withLock
        val nextDrafts = current.drafts.map { d ->
            if (d.id == draftId) d.copy(
                status = BankDraftStatus.PENDING,
                linkedTransactionId = null,
                resolvedAtEpochSeconds = null,
                learnedAt = null,
                memoryLearning = null,
            ) else d
        }
        writeLocked(current.copy(drafts = nextDrafts))
        val adapter = memory
        if (adapter != null && identity != null && initializeMemoryLocked(identity)) {
            withContext(Dispatchers.IO) {
                adapter.write(identity) { graph ->
                    if (!undoEventId.isNullOrBlank()) graph.undo(undoEventId)
                    graph.undo("$draftId|confirm")
                }
                publishLocked(identity)
            }
        }
    }

    suspend fun recordSelfName(
        name: String,
        eventId: String = "self|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) return@withContext false
            val res = adapter.write(identity) { it.recordSelfName(name, eventId, at) } == true
            publishLocked(identity)
            res
        }
        ok
    }

    suspend fun recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String?,
        eventId: String = "person|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) return@withContext false
            val res = adapter.write(identity) { it.recordPersonAlias(counterpartyKey, personId, personLabel, eventId, at) } == true
            publishLocked(identity)
            res
        }
        ok
    }

    suspend fun recordLearnedTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String = "transfer-learn|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = mutex.withLock {
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val ok = withContext(Dispatchers.IO) {
            if (!initializeMemoryLocked(identity)) return@withContext false
            val res = adapter.write(identity) {
                it.recordTransferPair(debitAccountId, creditAccountId, counterpartyKey, eventId, at, explicit = true, origin = "transfer")
            } == true
            publishLocked(identity)
            res
        }
        ok
    }

    /** «È un altro»: l'utente esclude il confronto con i movimenti già registrati (§8.3). */
    suspend fun dismissTransactionMatch(draftId: String) = mutex.withLock {
        val cur = _state.value
        writeLocked(cur.copy(drafts = cur.drafts.map { if (it.id == draftId) it.copy(txMatchDismissed = true) else it }))
    }

    suspend fun clearPossibleDuplicateFlag(draftId: String) = mutex.withLock {
        val cur = _state.value
        val updated = cur.drafts.map {
            if (it.id == draftId) it.copy(possibleDuplicateOfId = null) else it
        }
        writeLocked(cur.copy(drafts = updated))
    }

    suspend fun deleteMerchantMemory(merchantKey: String) = mutex.withLock {
        val cur = _state.value
        val adapter = memory
        if (adapter == null) {
            writeLocked(cur.copy(merchantMemory = cur.merchantMemory.filterNot { it.merchantKey == merchantKey }))
        } else withContext(Dispatchers.IO) {
            val identity = adapter.identity()
            if (!initializeMemoryLocked(identity)) return@withContext
            adapter.write(identity) { graph ->
                BankMemoryAdapter.safeParty(merchantKey)?.let { party ->
                    val event = MemoryEvent("forget:${UUID.randomUUID()}", System.currentTimeMillis() / 1000, EvidenceKind.REVOKE)
                    graph.edges(party).filter { it.link.relation in setOf("titled", "categorized") }
                        .forEach { graph.record(it.link, event) }
                }
            }
            publishLocked(identity)
        }
    }

    /** Operazione del motore per bozze e voci «Da insegnare». */
    suspend fun ignoreMessages(like: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L): Boolean = mutex.withLock {
        val adapter = memory ?: return@withLock false
        val identity = adapter.identity()
        val current = currentLocked(identity)
        val draft = current.activeDrafts.firstOrNull { it.id == like }
        val teach = current.teachItems.firstOrNull { it.id == like }
        val source = draft?.sourceId ?: teach?.sourceId ?: return@withLock false
        val signature = draft?.ignoreSignature ?: teach?.ignoreSignature ?: return@withLock false
        val saved = withContext(Dispatchers.IO) {
            adapter.write(identity) { it.recordIgnoreSignature(source, signature, nowEpochSeconds) }
        }
        if (saved != true || adapter.identity() != identity) return@withLock false
        writeLocked(current.copy(drafts = current.drafts.filterNot { it.id == like },
            teachItems = current.teachItems.filterNot { it.id == like }))
        true
    }

    suspend fun dismissTeachItem(id: String) = mutex.withLock {
        val cur = _state.value
        writeLocked(cur.copy(teachItems = cur.teachItems.filterNot { it.id == id }))
    }

    /** Svuota completamente la cassetta (logout, elimina account, «Cancella tutto», §6.3). */
    suspend fun clearAll() = clearAllForAccount(memory?.identity(), deleteMemory = true)

    internal suspend fun clearAllForAccount(identity: MemoryIdentity?, deleteMemory: Boolean) = withContext(Dispatchers.IO) {
        mutex.withLock {
            clearLegacyConnections()
            if (deleteMemory && identity != null) memory?.service?.deleteAccount(identity)
            memory?.invalidateHistory()
            writeDisk(BankInboxSnapshot())
            publishLocked(memory?.identity())
        }
    }

    private fun normalizeSourceKey(sourceId: String): String = sourceId.lowercase(Locale.ROOT)

    /** §12.4: max [MAX_PER_HOUR]/ora e [MAX_PER_DAY]/giorno per fonte (stessa semantica di iOS, persistita su disco). */
    private fun isOverSourceLimit(snap: BankInboxSnapshot, sourceId: String, now: Long): Boolean {
        val key = normalizeSourceKey(sourceId)
        val timestamps = snap.acceptedBySource[key].orEmpty()
        val lastHour = timestamps.count { now - it < 3_600L }
        val lastDay = timestamps.count { now - it < 86_400L }
        return lastHour >= MAX_PER_HOUR || lastDay >= MAX_PER_DAY
    }

    private fun recordAccepted(
        current: Map<String, List<Long>>,
        sourceId: String,
        now: Long
    ): Map<String, List<Long>> {
        val key = normalizeSourceKey(sourceId)
        val next = current.toMutableMap()
        val kept = next[key].orEmpty().filter { now - it < 86_400L } + now
        next[key] = kept
        return next
    }

    private fun incrementIgnored(health: List<SourceHealth>, sourceId: String): List<SourceHealth> =
        health.map { if (it.sourceId == sourceId) it.copy(ignored = it.ignored + 1) else it }

    private fun pruneLocked(snap: BankInboxSnapshot, nowEpoch: Long): BankInboxSnapshot {
        val keptDrafts = snap.drafts.filter { d ->
            if (d.status == BankDraftStatus.PENDING || d.status == BankDraftStatus.INCOMPLETE) (nowEpoch - d.createdAtEpochSeconds) <= PENDING_TTL_SEC
            else (nowEpoch - (d.resolvedAtEpochSeconds ?: d.createdAtEpochSeconds)) <= CONFIRMED_TTL_SEC
        }
        val retainedDrafts = keptDrafts.map {
            if (it.maskedText != null && nowEpoch - it.createdAtEpochSeconds > 604_800L) it.copy(maskedText = null) else it
        }
        val keptTeach = snap.teachItems.filter { (nowEpoch - it.createdAtEpochSeconds) <= TEACH_TTL_SEC }
        val keptAccepted = snap.acceptedBySource.mapNotNull { (k, list) ->
            val fresh = list.filter { nowEpoch - it < 86_400L }
            if (fresh.isEmpty()) null else k to fresh
        }.toMap()
        val releases = snap.authorizationReleases.filterValues {
            isNear(nowEpoch, it, AUTHORIZATION_WINDOW_SECONDS)
        }
        val activeIds = retainedDrafts
            .filter { it.status == BankDraftStatus.PENDING || it.status == BankDraftStatus.INCOMPLETE }
            .map { it.id }
            .toSet()
        val allIds = retainedDrafts.map { it.id }.toSet()
        val dissolvedDraftIds = mutableSetOf<String>()
        val keptPairs = snap.transferPairs.filter { pair ->
            when (pair.state) {
                BankTransferPairState.PROPOSED, BankTransferPairState.FUSED -> {
                    val stillValid = pair.debitDraftId in activeIds && pair.creditDraftId in activeIds
                    if (!stillValid) {
                        dissolvedDraftIds += pair.debitDraftId
                        dissolvedDraftIds += pair.creditDraftId
                    }
                    stillValid
                }
                BankTransferPairState.REJECTED -> {
                    val eitherActive = pair.debitDraftId in activeIds || pair.creditDraftId in activeIds
                    val refTime = pair.rejectedAtEpochSeconds ?: pair.createdAtEpochSeconds
                    eitherActive || (nowEpoch - refTime) <= BankTransferPairing.REJECTED_COUNTERPARTY_COOLDOWN_SECONDS
                }
                BankTransferPairState.CONFIRMED ->
                    pair.debitDraftId in allIds || pair.creditDraftId in allIds
            }
        }
        val finalDrafts = if (dissolvedDraftIds.isEmpty()) retainedDrafts else retainedDrafts.map {
            if (it.id in dissolvedDraftIds) it.copy(pairId = null) else it
        }
        return snap.copy(drafts = finalDrafts, teachItems = keptTeach, acceptedBySource = keptAccepted,
            authorizationReleases = releases, transferPairs = keptPairs,
            pendingIgnoreHits = snap.pendingIgnoreHits.filter { nowEpoch - it.at <= 90 * 86_400L })
    }
}
