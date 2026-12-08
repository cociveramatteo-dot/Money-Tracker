package com.bucktrail.android.banknotif

import com.bucktrail.android.memory.EvidenceKind
import com.bucktrail.android.memory.MemoryEvent
import com.bucktrail.android.memory.MemoryLink
import com.bucktrail.android.memory.MemoryNode
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.sync.withLock
import java.util.UUID

// MARK: - Strato 3 & Wallet Store Operations (§27, S-83w2)

internal suspend fun BankInboxStore.accountLinkStateImpl(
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

internal suspend fun BankInboxStore.verifyIdentifierLinkImpl(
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

internal suspend fun BankInboxStore.recordAssumedIdentifierLinkImpl(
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
internal suspend fun BankInboxStore.setWalletEnabledImpl(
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
internal suspend fun BankInboxStore.reconcileWalletPairsImpl(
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
internal suspend fun BankInboxStore.keepOneWalletPairImpl(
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
internal suspend fun BankInboxStore.separateWalletPairImpl(walletDraftId: String, bankDraftId: String) = mutex.withLock {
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

