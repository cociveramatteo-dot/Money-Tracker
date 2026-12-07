package com.bucktrail.android.banknotif

import com.bucktrail.android.data.AccountEntity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.sync.withLock
import java.util.UUID

// MARK: - Strato 4 · Transfer Pairing Actions (§28, S-83g2)

internal fun BankInboxStore.dissolveActivePairsContaining(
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
internal suspend fun BankInboxStore.reconcileTransferPairsImpl(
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
internal suspend fun BankInboxStore.promoteTransferPairImpl(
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
internal suspend fun BankInboxStore.promoteDraftsAsTransferPairImpl(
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
internal suspend fun BankInboxStore.rejectTransferPairImpl(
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
internal suspend fun BankInboxStore.markTransferPairConfirmedImpl(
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
internal suspend fun BankInboxStore.revertDraftToPendingImpl(draftId: String, undoEventId: String? = null) = mutex.withLock {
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

internal suspend fun BankInboxStore.recordSelfNameImpl(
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

internal suspend fun BankInboxStore.recordPersonAliasImpl(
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

internal suspend fun BankInboxStore.recordLearnedTransferPairImpl(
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

