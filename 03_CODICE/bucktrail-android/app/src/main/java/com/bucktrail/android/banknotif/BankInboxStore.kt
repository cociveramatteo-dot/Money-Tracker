package com.bucktrail.android.banknotif

import android.content.Context
import com.bucktrail.android.banknotif.engine.BankProfile
import com.bucktrail.android.banknotif.engine.BankProfilesLoader
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.EvidenceKind
import com.bucktrail.android.memory.MemoryEvent
import com.bucktrail.android.memory.MemoryIdentity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.bucktrail.android.banknotif.engine.BankFormatConfirmation
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Locale
import java.util.UUID

/**
 * Cassetta locale Android per notifiche bancarie (S-83f + S-83n).
 * Salvata in `noBackupFilesDir/bank-inbox-v1.json` con scrittura atomica + `Mutex`.
 * Mai in sync, mai nei backup (§6.3).
 */
class BankInboxStore internal constructor(
    internal val file: File,
    internal val clearLegacyConnections: suspend () -> Unit = {},
    internal val memory: BankMemoryAdapter? = null,
    internal val profilesProvider: () -> List<BankProfile>
) {
    internal val mutex = Mutex()
    internal var persisted = loadInitial()
    internal var visibleScope: String? = null
    internal val _state = MutableStateFlow(if (memory == null) persisted else withoutLegacy(persisted))
    val state: StateFlow<BankInboxSnapshot> = _state.asStateFlow()

    internal val _lastTransferPairing = MutableStateFlow<BankTransferPairingResult?>(null)
    val lastTransferPairing: StateFlow<BankTransferPairingResult?> = _lastTransferPairing.asStateFlow()

    companion object {
        internal const val MAX_ACTIVE_DRAFTS = 200
        internal const val AUTHORIZATION_WINDOW_SECONDS = 7 * 86400L
        internal const val MAX_TEACH_ITEMS = 20
        internal const val MAX_MERCHANT_MEMORY = 500
        internal const val CONFIRMED_TTL_SEC = 35L * 86_400L
        internal const val TEACH_TTL_SEC = 7L * 86_400L
        internal const val PENDING_TTL_SEC = 60L * 86_400L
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

    internal fun loadInitial(): BankInboxSnapshot {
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

    internal fun withoutLegacy(snapshot: BankInboxSnapshot) =
        snapshot.copy(
            drafts = emptyList(), accountLinks = emptyList(), cardLinks = emptyList(),
            associationEdges = emptyList(), sourceScopes = emptyMap(), sourceUsage = emptyMap(),
            merchantMemory = emptyList(), userRules = emptyList(),
            memorySelfNames = emptySet(), memoryPersonAliases = emptySet(),
            memoryTransferPairs = emptyList(), memoryNormalHistoryCounterparties = emptySet(),
        )

    internal fun currentLocked(identity: MemoryIdentity?): BankInboxSnapshot =
        if (memory == null) persisted else if (identity?.scope != null && identity.scope == visibleScope) {
            _state.value
        } else withoutLegacy(persisted)

    internal fun publishLocked(identity: MemoryIdentity?) {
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

    internal fun writeLocked(snapshot: BankInboxSnapshot, view: BankInboxSnapshot = snapshot) {
        val disk = if (memory == null) snapshot else snapshot.copy(
            accountLinks = persisted.accountLinks, cardLinks = persisted.cardLinks,
            merchantMemory = persisted.merchantMemory, userRules = persisted.userRules,
            drafts = persisted.drafts.filterNot { persisted.ownsDraft(it, visibleScope) } + snapshot.drafts,
        )
        writeDisk(disk)
        _state.value = view
    }

    internal fun writeDisk(snapshot: BankInboxSnapshot) {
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

    internal suspend fun suggestedAccount(
        description: String, direction: String, activeAccountIds: Set<String>,
        expected: MemoryIdentity? = memoryIdentity(),
    ): String? {
        val party = com.bucktrail.android.memory.MemoryReuse.counterparty(description) ?: return null
        return readReuse(expected) {
            com.bucktrail.android.memory.MemoryReuse.account(it, party, direction, activeAccountIds)
        }
    }

    internal suspend fun suggestedRecurringAmountCents(
        description: String, direction: String, minCount: Int = 2,
        expected: MemoryIdentity? = memoryIdentity(),
    ): Long? {
        val party = com.bucktrail.android.memory.MemoryReuse.counterparty(description) ?: return null
        return readReuse(expected) {
            com.bucktrail.android.memory.MemoryReuse.recurringAmountCents(it, party, direction, minCount)
        }
    }

    internal suspend fun recordManualMovement(
        name: String, direction: String, categoryId: String, accountId: String?,
        amountCents: Long, atEpochSeconds: Long,
        expected: MemoryIdentity? = memoryIdentity(),
    ) = withContext(Dispatchers.IO) {
        val adapter = memory ?: return@withContext
        if (expected == null || expected.demo || adapter.identity() != expected) return@withContext
        val party = com.bucktrail.android.memory.MemoryReuse.counterparty(name) ?: return@withContext
        if (amountCents <= 0L) return@withContext
        adapter.write(expected) { graph ->
            graph.recordManualMovement(party, direction, categoryId, accountId.orEmpty(), amountCents, atEpochSeconds)
        }
        adapter.invalidateHistory()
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
            if (available) {
                adapter.rebuildHistory(expected, entries)
                if (!expected.demo && persisted.walletMigrationVersion < 1) {
                    val activeIds = ledger.accounts.filterNot { it.isArchived }.map { it.id }.toSet()
                    migrateWalletAssociationsIfNeeded(activeAccountIds = activeIds)
                }
            }
        }

    internal fun initializeMemoryLocked(identity: MemoryIdentity): Boolean {
        val adapter = memory ?: return false
        val scope = identity.scope ?: return false
        if (adapter.identity() != identity) return false
        if (persisted.memoryLegacyScope == null) {
            writeDisk(persisted.copy(memoryLegacyScope = scope))
        }
        return adapter.initialize(identity, persisted,
            importLegacy = persisted.memoryLegacyScope == scope && scope !in persisted.memoryResetScopes)
    }

    internal fun reconcileSavedDraftsLocked(scope: String, transactionIds: Set<String>, now: Long) {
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

    internal fun flushIgnoreHitsLocked(identity: MemoryIdentity) {
        val scope = identity.scope ?: return
        val adapter = memory ?: return
        val hits = persisted.pendingIgnoreHits.filter { it.scope == scope }
        if (hits.isEmpty()) return
        if (adapter.write(identity) { it.recordBankIgnoreHits(hits) } == null) return
        val ids = hits.map { it.id }.toSet()
        writeDisk(persisted.copy(pendingIgnoreHits = persisted.pendingIgnoreHits.filterNot { it.id in ids }))
    }

    internal fun recoverMemoryLocked(identity: MemoryIdentity, now: Long) {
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
            // Prima la barriera di reset su disco (così nessun vecchio input può essere riapplicato dopo un crash),
            // poi si cancella la memoria; se la cancellazione fallisce la barriera viene annullata.
            val before = persisted
            writeDisk(persisted.copy(
                memoryResetScopes = persisted.memoryResetScopes + scope,
                memoryLinkActivity = if (persisted.memoryActivityScope == scope) emptyMap() else persisted.memoryLinkActivity,
                drafts = persisted.drafts.map {
                    if (it.memoryLearning?.scope == scope) it.copy(memoryLearning = null) else it
                },
            ))
            val forgotten = adapter.service.forgetAll(identity)
            if (!forgotten) writeDisk(before)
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
        allowGenericSources: Boolean = BankFeatureFlags.genericNotificationsEnabled,
    ): BankDraftItem? = ingestImpl(envelope, appCurrency, nowEpochSeconds, fromListener, allowGenericSources)

    suspend fun saveAccountLink(
        link: BankAccountLink,
        requiresEnabled: Boolean = false,
        legacyEnabled: Boolean = false,
    ): Boolean = saveAccountLinkImpl(link, requiresEnabled, legacyEnabled)

    suspend fun markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountForSource: Pair<String, String?>? = null,
        accountId: String? = null,
        learnMerchant: Triple<String, String, String?>? = null,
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
    ) = markConfirmedImpl(
        draftId, linkedTransactionId, rememberAccountForSource, accountId, learnMerchant,
        nowEpochSeconds, observedAccounts, learnedTitle, learnedCategoryId, learnedDirection,
        expectedMemoryScope, reinforceMemory, rememberMerchantMemory,
        rememberIdentifier, linkAccountToSource, contradictedVerifiedAccount,
        reinforcedProbableAccount, contradictedProbableAccount, expectedProbableAccountId,
        formatConfirmation,
    )

    suspend fun accountLinkState(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
    ): String? = accountLinkStateImpl(sourceId, kind, suffix, accountId)

    suspend fun verifyIdentifierLink(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String = "verify:${UUID.randomUUID()}",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = verifyIdentifierLinkImpl(sourceId, kind, suffix, accountId, eventId, nowEpochSeconds)

    suspend fun recordAssumedIdentifierLink(
        sourceId: String,
        kind: BankIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String = "assume:${UUID.randomUUID()}",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = recordAssumedIdentifierLinkImpl(sourceId, kind, suffix, accountId, eventId, nowEpochSeconds)

    suspend fun setWalletEnabled(
        accountId: String,
        enabled: Boolean,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        customLast4: String? = null,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = setWalletEnabledImpl(accountId, enabled, walletSourceId, customLast4, nowEpochSeconds)

    suspend fun setWalletAccountEnabled(
        accountId: String,
        enabled: Boolean,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = setWalletAccountEnabledImpl(accountId, enabled, walletSourceId, nowEpochSeconds)

    suspend fun addWalletDigits(
        rawDigits: String,
        accountId: String,
        activeAccountIds: Set<String>? = null,
        moveFromConflict: Boolean = false,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): WalletDigitMutationResult = addWalletDigitsImpl(
        rawDigits, accountId, activeAccountIds, moveFromConflict, walletSourceId, nowEpochSeconds,
    )

    suspend fun editWalletDigits(
        oldDigits: String,
        newRawDigits: String,
        accountId: String,
        activeAccountIds: Set<String>? = null,
        moveFromConflict: Boolean = false,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): WalletDigitMutationResult = editWalletDigitsImpl(
        oldDigits, newRawDigits, accountId, activeAccountIds, moveFromConflict, walletSourceId, nowEpochSeconds,
    )

    suspend fun removeWalletDigits(
        rawDigits: String,
        accountId: String,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = removeWalletDigitsImpl(rawDigits, accountId, walletSourceId, nowEpochSeconds)

    suspend fun saveWalletAccountConfig(
        accountId: String,
        enabled: Boolean,
        digits: List<String>,
        activeAccountIds: Set<String>? = null,
        moveConflictingDigits: Boolean = false,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): WalletDigitMutationResult = saveWalletAccountConfigImpl(
        accountId, enabled, digits, activeAccountIds, moveConflictingDigits, walletSourceId, nowEpochSeconds,
    )

    suspend fun migrateWalletAssociationsIfNeeded(
        activeAccountIds: Set<String>? = null,
        walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = migrateWalletAssociationsIfNeededImpl(activeAccountIds, walletSourceId, nowEpochSeconds)

    suspend fun reconcileWalletPairs(
        activeAccountIds: Set<String>,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): List<BankWalletPairMatch> = reconcileWalletPairsImpl(activeAccountIds, nowEpochSeconds)

    suspend fun keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: Triple<String, String, String>? = null,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankDraftItem? = keepOneWalletPairImpl(walletDraftId, bankDraftId, verifyDeviceCard, nowEpochSeconds)

    suspend fun separateWalletPair(walletDraftId: String, bankDraftId: String) =
        separateWalletPairImpl(walletDraftId, bankDraftId)

    suspend fun reconcileTransferPairs(
        accounts: List<AccountEntity>,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        extraPersonAliases: Set<String> = emptySet(),
        pruneExpired: Boolean = false,
    ): BankTransferPairingResult = reconcileTransferPairsImpl(accounts, nowEpochSeconds, extraPersonAliases, pruneExpired)

    suspend fun promoteTransferPair(
        pairId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankTransferPair? = promoteTransferPairImpl(pairId, nowEpochSeconds)

    suspend fun promoteDraftsAsTransferPair(
        debitDraftId: String,
        creditDraftId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ): BankTransferPair? = promoteDraftsAsTransferPairImpl(debitDraftId, creditDraftId, nowEpochSeconds)

    suspend fun rejectTransferPair(
        pairId: String,
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    ) = rejectTransferPairImpl(pairId, nowEpochSeconds)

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
    ) = markTransferPairConfirmedImpl(
        pairId, debitDraftId, creditDraftId, debitTransactionId, creditTransactionId,
        debitAccountId, creditAccountId, counterpartyKey, nowEpochSeconds,
    )

    suspend fun revertDraftToPending(draftId: String, undoEventId: String? = null) =
        revertDraftToPendingImpl(draftId, undoEventId)

    suspend fun recordSelfName(
        name: String,
        eventId: String = "self|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = recordSelfNameImpl(name, eventId, at)

    suspend fun recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String?,
        eventId: String = "person|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = recordPersonAliasImpl(counterpartyKey, personId, personLabel, eventId, at)

    suspend fun recordLearnedTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String?,
        eventId: String = "transfer|${UUID.randomUUID()}",
        at: Long = System.currentTimeMillis() / 1000L,
    ): Boolean = recordLearnedTransferPairImpl(debitAccountId, creditAccountId, counterpartyKey, eventId, at)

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


    suspend fun dismissDraft(draftId: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L) = mutex.withLock {
        val cur = _state.value
        val updated = cur.drafts.map {
            if (it.id == draftId) it.copy(status = BankDraftStatus.DISMISSED, resolvedAtEpochSeconds = nowEpochSeconds, maskedText = null, pairId = null) else it
        }
        val (cleanDrafts, cleanPairs) = dissolveActivePairsContaining(updated, cur.transferPairs, draftId)
        writeLocked(cur.copy(drafts = cleanDrafts, transferPairs = cleanPairs))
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

    internal fun normalizeSourceKey(sourceId: String): String = sourceId.lowercase(Locale.ROOT)

    /** §12.4: max [MAX_PER_HOUR]/ora e [MAX_PER_DAY]/giorno per fonte (stessa semantica di iOS, persistita su disco). */
    internal fun isOverSourceLimit(snap: BankInboxSnapshot, sourceId: String, now: Long): Boolean {
        val key = normalizeSourceKey(sourceId)
        val timestamps = snap.acceptedBySource[key].orEmpty()
        val lastHour = timestamps.count { now - it < 3_600L }
        val lastDay = timestamps.count { now - it < 86_400L }
        return lastHour >= MAX_PER_HOUR || lastDay >= MAX_PER_DAY
    }

    internal fun recordAccepted(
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

    internal fun incrementIgnored(health: List<SourceHealth>, sourceId: String): List<SourceHealth> =
        health.map { if (it.sourceId == sourceId) it.copy(ignored = it.ignored + 1) else it }

    internal fun pruneLocked(snap: BankInboxSnapshot, nowEpoch: Long): BankInboxSnapshot {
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
