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
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.math.BigDecimal
import java.io.File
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
    val linkedTransactionId: String? = null,
    /** Vero se l'utente ha detto «È un altro» al confronto con i movimenti già registrati (§8.3). */
    val txMatchDismissed: Boolean = false,
    val suggestsOwnTransfer: Boolean = false,
    val transferReferenceHash: String? = null,
    val accountEvidence: BankAccountEvidence? = null,
) {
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
    val createdAtEpochSeconds: Long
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
    val accountLinks: List<BankAccountLink> = emptyList(),
    val accountConnections: Map<String, BankNotificationConnection> = emptyMap(),
    val automaticNotificationSources: Set<String> = emptySet(),
) {
    val activeDrafts: List<BankDraftItem>
        get() = drafts.filter { it.status == BankDraftStatus.PENDING || it.status == BankDraftStatus.INCOMPLETE }
            .sortedByDescending { it.eventAtEpochSeconds }
}

/**
 * Cassetta locale Android per notifiche bancarie (S-83f + S-83n).
 * Salvata in `noBackupFilesDir/bank-inbox-v1.json` con scrittura atomica + `Mutex`.
 * Mai in sync, mai nei backup (§6.3).
 */
class BankInboxStore(
    private val file: File,
    private val clearLegacyConnections: suspend () -> Unit = {},
    private val profilesProvider: () -> List<BankProfile>
) {
    private val mutex = Mutex()
    private val _state = MutableStateFlow(loadInitial())
    val state: StateFlow<BankInboxSnapshot> = _state.asStateFlow()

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

        fun loadBundledProfiles(context: Context): List<BankProfile> = runCatching {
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

    private fun writeLocked(snapshot: BankInboxSnapshot) {
        file.parentFile?.mkdirs()
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeText(BankInboxCodec.encode(snapshot), Charsets.UTF_8)
        if (!tmp.renameTo(file)) {
            file.writeText(BankInboxCodec.encode(snapshot), Charsets.UTF_8)
            tmp.delete()
        }
        _state.value = snapshot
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
        val current = _state.value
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
        writeLocked(current.copy(
            accountConnections = current.accountConnections + (accountId.lowercase(Locale.ROOT) to connection),
            allowedPackages = if (needsPermission) (current.allowedPackages + connection.source).sorted() else current.allowedPackages,
            accountLinks = updatedLinks,
        ))
        true
    }

    suspend fun ingest(
        envelope: NotificationEnvelope,
        appCurrency: String = "EUR",
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        fromListener: Boolean = false,
    ): BankDraftItem? = mutex.withLock {
        val current = _state.value
        if (fromListener && (!current.enabled || envelope.sourceId !in current.allowedPackages ||
                envelope.channel != NotificationChannel.ANDROID_NOTIFICATION)) return@withLock null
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
        val mem = cur.merchantMemory.map {
            MerchantMemoryRule(it.merchantKey, it.rawExample, it.customName, it.categoryName, it.updatedAtEpochSeconds)
        }

        val parsed = BankNotificationEngine.parse(
            envelope = envelope,
            profiles = profiles,
            userRules = rules,
            merchantMemory = mem,
            appCurrency = appCurrency
        )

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
        when (parsed.outcome) {
            ParseOutcome.DROP -> {
                val releaseHash = releaseKey?.takeIf { parsed.releasesAuthorization }
                val match = waiting.singleOrNull()
                val drafts = if (releaseHash != null && match != null) {
                    cur.drafts.map {
                        if (it.id == match.id) it.copy(status = BankDraftStatus.DISMISSED, resolvedAtEpochSeconds = nowEpochSeconds)
                        else it
                    }
                } else cur.drafts
                val releases = if (releaseHash != null) {
                    (cur.authorizationReleases + (releaseHash to nowEpochSeconds)).entries
                        .sortedByDescending { it.value }.take(MAX_ACTIVE_DRAFTS).associate { it.toPair() }
                } else cur.authorizationReleases
                writeLocked(cur.copy(drafts = drafts, sourceHealth = updatedHealth, authorizationReleases = releases))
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
                    createdAtEpochSeconds = nowEpochSeconds
                )
                val nextTeach = (listOf(teach) + cur.teachItems).take(MAX_TEACH_ITEMS)
                val nextAccepted = recordAccepted(cur.acceptedBySource, envelope.sourceId, nowEpochSeconds)
                writeLocked(cur.copy(teachItems = nextTeach, sourceHealth = updatedHealth, acceptedBySource = nextAccepted))
                return@withLock null
            }
            ParseOutcome.DRAFT, ParseOutcome.INCOMPLETE -> {
                val amt = parsed.amount
                if (parsed.awaitsSettlement) {
                    val wasReleased = releaseKey?.let { it in cur.authorizationReleases } == true ||
                        parsed.operationHash?.let { it in cur.authorizationReleases } == true
                    if (wasReleased || related.any { it.settledAuthorization }) {
                        writeLocked(cur.copy(sourceHealth = updatedHealth))
                        return@withLock null
                    }
                    val matching = waiting.firstOrNull {
                        it.amountCents == amt?.cents && it.currency == (amt?.currency ?: appCurrency) &&
                            it.direction == parsed.direction.wireName && it.last4 == parsed.last4 && it.merchantKey == parsed.merchantKey
                    }
                    if (matching != null) {
                        val drafts = cur.drafts.map {
                            if (it.id == matching.id) it.copy(duplicateCount = it.duplicateCount + 1) else it
                        }
                        writeLocked(cur.copy(drafts = drafts, sourceHealth = updatedHealth))
                        return@withLock null
                    }
                }
                val settlesAuthorization = parsed.explicitSettlement && parsed.outcome == ParseOutcome.DRAFT &&
                    parsed.direction == MovementDirection.OUT && parsed.kind == MovementKind.CARD_PAYMENT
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

                if (replaces == null && isOverSourceLimit(cur, envelope.sourceId, nowEpochSeconds)) {
                    writeLocked(cur.copy(sourceHealth = incrementIgnored(updatedHealth, envelope.sourceId)))
                    return@withLock null
                }

                // Abbinamento conto via CardLink (§9.2)
                val linkedAccountId = parsed.last4?.let { last4 ->
                    cur.cardLinks.firstOrNull {
                        it.sourceId.equals(envelope.sourceId, ignoreCase = true) && it.last4 == last4
                    }?.accountId
                }

                val status = if (parsed.outcome == ParseOutcome.INCOMPLETE) BankDraftStatus.INCOMPLETE else BankDraftStatus.PENDING
                val (explicitTransfer, reference) = BankTransferDraft.signals(listOf(envelope.title, envelope.subtitle, envelope.body).joinToString("\n"))
                val transferReference = reference.takeIf {
                    explicitTransfer || parsed.kind == MovementKind.TRANSFER_IN || parsed.kind == MovementKind.TRANSFER_OUT
                }
                val newDraft = BankDraftItem(
                    id = replaces?.id ?: UUID.randomUUID().toString(),
                    status = status,
                    channel = envelope.channel.wireName,
                    sourceId = envelope.sourceId,
                    sourceLabel = envelope.sourceLabel,
                    direction = parsed.direction.wireName,
                    kind = parsed.kind.wireName,
                    amountCents = amt?.cents,
                    currency = amt?.currency ?: appCurrency,
                    last4 = parsed.last4,
                    rawMerchant = parsed.rawMerchant,
                    cleanedMerchant = parsed.cleanedMerchant,
                    merchantKey = parsed.merchantKey,
                    displayName = parsed.displayName,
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
                    accountEvidence = BankAccountIdentity.capture(
                        envelope, parsed.kind.wireName, parsed.direction.wireName, explicitTransfer,
                    ),
                    awaitsSettlement = parsed.awaitsSettlement,
                    settledAuthorization = settlesAuthorization,
                )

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
                            existing.direction == parsed.direction.wireName && existing.amountCents == amt.cents &&
                            existing.currency == amt.currency && existing.last4 == parsed.last4 &&
                            existing.merchantKey == parsed.merchantKey &&
                            isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, 600)
                    }
                    similar?.id ?: BankNotificationEngine.findCrossSourceDuplicate(
                        DraftSnapshotForDedup(
                            id = newDraft.id,
                            sourceId = newDraft.sourceId,
                            channel = envelope.channel,
                            direction = parsed.direction,
                            amountCents = amt.cents,
                            currency = amt.currency,
                            last4 = parsed.last4,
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
                writeLocked(cur.copy(
                    drafts = nextDrafts, sourceHealth = updatedHealth, acceptedBySource = nextAccepted,
                    accountLinks = trackAccountEvidence(suspendIncompatibleSourceOnly(cur.accountLinks, finalDraft), finalDraft),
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
        val current = _state.value
        if (requiresEnabled && (!current.enabled ||
                normalized.enabled && !current.connection(normalized.accountId, legacyEnabled).enabled)
        ) return@withLock false
        val links = current.accountLinks.filterNot { it.id == normalized.id }
        if (links.size >= 1000) return@withLock false
        writeLocked(current.copy(accountLinks = links + normalized))
        true
    }

    /** Keep account-link mutations and the actual ledger write in a single confirmation order. */
    suspend fun <T> withAccountSnapshot(action: suspend (BankInboxSnapshot) -> T): T =
        mutex.withLock { action(_state.value) }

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
        val keys = setOfNotNull(evidence.local, evidence.debit, evidence.credit)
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
        val allowed = setOfNotNull(evidence.local, evidence.debit, evidence.credit)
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

    suspend fun markConfirmed(
        draftId: String,
        linkedTransactionId: String?,
        rememberAccountForSource: Pair<String, String?>? = null,
        accountId: String? = null,
        learnMerchant: Triple<String, String, String?>? = null, // (rawCleaned, customName, categoryName)
        nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
        observedAccounts: List<Pair<BankIdentifier, String>> = emptyList(),
    ) = mutex.withLock {
        val cur = _state.value
        val current = cur.activeDrafts.firstOrNull { it.id == draftId && !it.awaitsSettlement } ?: return@withLock
        val updatedDrafts = cur.drafts.map {
            if (it.id == draftId) it.copy(
                status = BankDraftStatus.CONFIRMED,
                resolvedAtEpochSeconds = nowEpochSeconds,
                linkedTransactionId = linkedTransactionId
            ) else it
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

    suspend fun dismissDraft(draftId: String, nowEpochSeconds: Long = System.currentTimeMillis() / 1000L) = mutex.withLock {
        val cur = _state.value
        val updated = cur.drafts.map {
            if (it.id == draftId) it.copy(status = BankDraftStatus.DISMISSED, resolvedAtEpochSeconds = nowEpochSeconds) else it
        }
        writeLocked(cur.copy(drafts = updated))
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
        writeLocked(cur.copy(merchantMemory = cur.merchantMemory.filterNot { it.merchantKey == merchantKey }))
    }

    suspend fun dismissTeachItem(id: String) = mutex.withLock {
        val cur = _state.value
        writeLocked(cur.copy(teachItems = cur.teachItems.filterNot { it.id == id }))
    }

    /** Svuota completamente la cassetta (logout, elimina account, «Cancella tutto», §6.3). */
    suspend fun clearAll() = mutex.withLock {
        clearLegacyConnections()
        writeLocked(BankInboxSnapshot())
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
        val keptTeach = snap.teachItems.filter { (nowEpoch - it.createdAtEpochSeconds) <= TEACH_TTL_SEC }
        val keptAccepted = snap.acceptedBySource.mapNotNull { (k, list) ->
            val fresh = list.filter { nowEpoch - it < 86_400L }
            if (fresh.isEmpty()) null else k to fresh
        }.toMap()
        val releases = snap.authorizationReleases.filterValues {
            isNear(nowEpoch, it, AUTHORIZATION_WINDOW_SECONDS)
        }
        return snap.copy(drafts = keptDrafts, teachItems = keptTeach, acceptedBySource = keptAccepted, authorizationReleases = releases)
    }
}
