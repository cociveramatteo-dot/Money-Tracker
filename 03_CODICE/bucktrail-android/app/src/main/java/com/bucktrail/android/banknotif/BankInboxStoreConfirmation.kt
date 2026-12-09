package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.MerchantNameCleaner
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.BankMemoryLearning
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.bucktrail.android.banknotif.engine.BankFormatConfirmation
import kotlinx.coroutines.sync.withLock
import java.util.Locale

internal suspend fun BankInboxStore.saveAccountLinkImpl(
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


internal fun BankInboxStore.suspendIncompatibleSourceOnly(links: List<BankAccountLink>, draft: BankDraftItem): List<BankAccountLink> {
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

internal fun BankInboxStore.trackAccountEvidence(links: List<BankAccountLink>, draft: BankDraftItem): List<BankAccountLink> {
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

internal fun BankInboxStore.observeAccounts(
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

internal fun BankInboxStore.learningFor(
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

internal suspend fun BankInboxStore.markConfirmedImpl(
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
    // S-93a regola 2(b): bozza Wallet associata a un conto -> accende Wallet sul conto e salva le 4 cifre
    var nextWalletAccounts = persisted.walletAccounts
    if (rememberIdentifier && !accountId.isNullOrBlank() && BankWalletPairing.isWalletDraft(current)) {
        val rawLast4 = current.accountEvidence?.localIdentifiers
            ?.firstOrNull { it.kind == BankIdentifierKind.WALLET_CARD }?.suffix
            ?: current.last4
        val cleanDigits = rawLast4?.let(::normalizeWalletLast4)
        if (cleanDigits != null) {
            val map = persisted.walletAccounts.toMutableMap()
            for ((otherKey, otherCfg) in map.toMap()) {
                if (!otherKey.equals(accountId, ignoreCase = true) && cleanDigits in otherCfg.digits) {
                    map[otherKey] = otherCfg.copy(digits = otherCfg.digits.filterNot { it == cleanDigits })
                }
            }
            val targetKey = map.keys.firstOrNull { it.equals(accountId, ignoreCase = true) } ?: accountId
            val existingCfg = map[targetKey] ?: WalletAccountConfig()
            val baseDigits = if (existingCfg.enabled) existingCfg.digits else emptyList()
            val updatedDigits = (baseDigits + cleanDigits).distinct().sorted()
            map[targetKey] = WalletAccountConfig(enabled = true, digits = updatedDigits)
            nextWalletAccounts = map
        }
    }
    if (memory != null) {
        withContext(Dispatchers.IO) {
            writeDisk(persisted.copy(drafts = dissolvedDrafts, transferPairs = dissolvedPairs, walletAccounts = nextWalletAccounts))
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
            nextMemory = (listOf(rule) + nextMemory.filterNot { it.merchantKey == key }).take(BankInboxStore.MAX_MERCHANT_MEMORY)
        }
    }
    writeLocked(cur.copy(drafts = updatedDrafts, cardLinks = nextLinks, merchantMemory = nextMemory,
        walletAccounts = nextWalletAccounts,
        accountLinks = observeAccounts(cur.accountLinks, current, observedAccounts, nowEpochSeconds)))
}

