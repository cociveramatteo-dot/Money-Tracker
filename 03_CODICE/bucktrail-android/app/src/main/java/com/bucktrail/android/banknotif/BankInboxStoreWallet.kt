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

sealed interface WalletDigitMutationResult {
    data object Saved : WalletDigitMutationResult
    data object InvalidDigits : WalletDigitMutationResult
    data object DuplicateInSameAccount : WalletDigitMutationResult
    data class ConflictWithAccount(val accountId: String) : WalletDigitMutationResult
    data object Failed : WalletDigitMutationResult
}

private fun walletMapKey(accountId: String, map: Map<String, WalletAccountConfig>): String =
    map.keys.firstOrNull { it.equals(accountId, ignoreCase = true) } ?: accountId

private suspend fun BankInboxStore.revokeWalletMemoryEdge(
    walletSourceId: String,
    digits: String,
    accountId: String,
    eventId: String,
    nowEpochSeconds: Long,
) {
    val adapter = memory ?: return
    val identity = adapter.identity()
    withContext(Dispatchers.IO) {
        if (!initializeMemoryLocked(identity)) return@withContext
        adapter.write(identity) { graph ->
            val src = BankAccountIdentity.sourceKey(walletSourceId)
            val node = MemoryNode.identifier(src, BankIdentifierKind.WALLET_CARD.wire, digits)
            graph.record(
                MemoryLink(node, MemoryNode.account(accountId), "uses_account", "source=$src"),
                MemoryEvent(eventId, nowEpochSeconds, EvidenceKind.REVOKE),
            )
        }
    }
}

private suspend fun BankInboxStore.verifyWalletMemoryEdge(
    walletSourceId: String,
    digits: String,
    accountId: String,
    eventId: String,
    nowEpochSeconds: Long,
) {
    val adapter = memory ?: return
    val identity = adapter.identity()
    withContext(Dispatchers.IO) {
        if (!initializeMemoryLocked(identity)) return@withContext
        adapter.write(identity) { graph ->
            val src = BankAccountIdentity.sourceKey(walletSourceId)
            val node = MemoryNode.identifier(src, BankIdentifierKind.WALLET_CARD.wire, digits)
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
        }
    }
}

private suspend fun BankInboxStore.disableAllWalletMemoryEdges(
    walletSourceId: String,
    accountId: String,
    eventId: String,
    nowEpochSeconds: Long,
) {
    val adapter = memory ?: return
    val identity = adapter.identity()
    withContext(Dispatchers.IO) {
        if (!initializeMemoryLocked(identity)) return@withContext
        adapter.write(identity) { graph ->
            graph.setWalletEnabled(
                accountId = accountId,
                enabled = false,
                walletSourceKey = walletSourceId,
                cardSuffixes = emptyList(),
                customLast4 = null,
                eventId = eventId,
                at = nowEpochSeconds,
            )
        }
    }
}

/** S-93a regole (c) e (d): spegnendo, le cifre non si applicano; riaccendendo da spento, tutte le 4 cifre si azzerano. */
internal suspend fun BankInboxStore.setWalletAccountEnabledImpl(
    accountId: String,
    enabled: Boolean,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): Boolean = mutex.withLock {
    val identity = memory?.identity()
    val current = currentLocked(identity)
    val map = persisted.walletAccounts.toMutableMap()
    val key = walletMapKey(accountId, map)
    val existing = map[key] ?: WalletAccountConfig()
    val shouldRevoke: Boolean
    if (!enabled) {
        map[key] = WalletAccountConfig(enabled = false, digits = existing.digits)
        shouldRevoke = true
    } else if (!existing.enabled) {
        // Regola (d): riaccensione da spento -> azzera tutte le 4 cifre registrate
        map[key] = WalletAccountConfig(enabled = true, digits = emptyList())
        shouldRevoke = true
    } else {
        return@withLock true
    }
    writeDisk(persisted.copy(walletAccounts = map))
    if (shouldRevoke) {
        disableAllWalletMemoryEdges(
            walletSourceId = walletSourceId,
            accountId = accountId,
            eventId = "wallet-reset|$accountId|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds = nowEpochSeconds,
        )
    }
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map)
    }
    true
}

/** S-93a regola (a): aggiunge 4 cifre al conto e accende Wallet. Controlla duplicati tra conti. */
internal suspend fun BankInboxStore.addWalletDigitsImpl(
    rawDigits: String,
    accountId: String,
    activeAccountIds: Set<String>? = null,
    moveFromConflict: Boolean = false,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): WalletDigitMutationResult = mutex.withLock {
    val digits = normalizeWalletLast4(rawDigits) ?: return@withLock WalletDigitMutationResult.InvalidDigits
    val identity = memory?.identity()
    val current = currentLocked(identity)
    val map = persisted.walletAccounts.toMutableMap()
    val targetKey = walletMapKey(accountId, map)
    val existing = map[targetKey] ?: WalletAccountConfig()

    if (existing.enabled && digits in existing.digits) {
        return@withLock WalletDigitMutationResult.DuplicateInSameAccount
    }
    val conflictId = persisted.walletOwnerAccountId(digits, excluding = accountId, activeAccountIds = activeAccountIds)
    if (conflictId != null) {
        if (!moveFromConflict) return@withLock WalletDigitMutationResult.ConflictWithAccount(conflictId)
        val cKey = walletMapKey(conflictId, map)
        map[cKey]?.let { cCfg ->
            map[cKey] = cCfg.copy(digits = cCfg.digits.filterNot { it == digits })
        }
    }

    val wasOff = !existing.enabled
    val nextDigits = (if (wasOff) emptyList() else existing.digits).let { list ->
        if (digits in list) list else (list + digits).sorted()
    }
    map[targetKey] = WalletAccountConfig(enabled = true, digits = nextDigits)
    writeDisk(persisted.copy(walletAccounts = map))

    if (conflictId != null) {
        revokeWalletMemoryEdge(
            walletSourceId, digits, conflictId,
            "wallet-move-revoke|$conflictId|$digits|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds,
        )
    }
    if (wasOff) {
        disableAllWalletMemoryEdges(
            walletSourceId, accountId,
            "wallet-clear-before-add|$accountId|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds,
        )
    }
    verifyWalletMemoryEdge(
        walletSourceId, digits, accountId,
        "wallet-add|$accountId|$digits|$nowEpochSeconds|${UUID.randomUUID()}",
        nowEpochSeconds,
    )
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map)
    }
    WalletDigitMutationResult.Saved
}

/** Modifica una coppia di 4 cifre esistente per `accountId`. */
internal suspend fun BankInboxStore.editWalletDigitsImpl(
    oldDigits: String,
    newRawDigits: String,
    accountId: String,
    activeAccountIds: Set<String>? = null,
    moveFromConflict: Boolean = false,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): WalletDigitMutationResult = mutex.withLock {
    val cleanOld = normalizeWalletLast4(oldDigits) ?: return@withLock WalletDigitMutationResult.InvalidDigits
    val newDigits = normalizeWalletLast4(newRawDigits) ?: return@withLock WalletDigitMutationResult.InvalidDigits
    if (cleanOld == newDigits) return@withLock WalletDigitMutationResult.Saved

    val identity = memory?.identity()
    val current = currentLocked(identity)
    val map = persisted.walletAccounts.toMutableMap()
    val targetKey = walletMapKey(accountId, map)
    val existing = map[targetKey] ?: return@withLock WalletDigitMutationResult.Failed
    if (!existing.enabled || cleanOld !in existing.digits) return@withLock WalletDigitMutationResult.Failed
    if (newDigits in existing.digits) return@withLock WalletDigitMutationResult.DuplicateInSameAccount

    val conflictId = persisted.walletOwnerAccountId(newDigits, excluding = accountId, activeAccountIds = activeAccountIds)
    if (conflictId != null) {
        if (!moveFromConflict) return@withLock WalletDigitMutationResult.ConflictWithAccount(conflictId)
        val cKey = walletMapKey(conflictId, map)
        map[cKey]?.let { cCfg ->
            map[cKey] = cCfg.copy(digits = cCfg.digits.filterNot { it == newDigits })
        }
    }

    val nextDigits = (existing.digits.filterNot { it == cleanOld } + newDigits).distinct().sorted()
    map[targetKey] = existing.copy(digits = nextDigits)
    writeDisk(persisted.copy(walletAccounts = map))

    if (conflictId != null) {
        revokeWalletMemoryEdge(
            walletSourceId, newDigits, conflictId,
            "wallet-edit-move-revoke|$conflictId|$newDigits|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds,
        )
    }
    revokeWalletMemoryEdge(
        walletSourceId, cleanOld, accountId,
        "wallet-edit-revoke|$accountId|$cleanOld|$nowEpochSeconds|${UUID.randomUUID()}",
        nowEpochSeconds,
    )
    verifyWalletMemoryEdge(
        walletSourceId, newDigits, accountId,
        "wallet-edit-add|$accountId|$newDigits|$nowEpochSeconds|${UUID.randomUUID()}",
        nowEpochSeconds,
    )
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map)
    }
    WalletDigitMutationResult.Saved
}

/** Rimuove una coppia di 4 cifre dal conto. */
internal suspend fun BankInboxStore.removeWalletDigitsImpl(
    rawDigits: String,
    accountId: String,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): Boolean = mutex.withLock {
    val digits = normalizeWalletLast4(rawDigits) ?: return@withLock false
    val identity = memory?.identity()
    val current = currentLocked(identity)
    val map = persisted.walletAccounts.toMutableMap()
    val key = walletMapKey(accountId, map)
    val existing = map[key]
    if (existing != null) {
        map[key] = existing.copy(digits = existing.digits.filterNot { it == digits })
        writeDisk(persisted.copy(walletAccounts = map))
    }
    revokeWalletMemoryEdge(
        walletSourceId, digits, accountId,
        "wallet-remove|$accountId|$digits|$nowEpochSeconds|${UUID.randomUUID()}",
        nowEpochSeconds,
    )
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map)
    }
    true
}

/** Salvataggio atomico della configurazione Wallet da «Modifica conto» / «Nuovo conto». */
internal suspend fun BankInboxStore.saveWalletAccountConfigImpl(
    accountId: String,
    enabled: Boolean,
    rawDigits: List<String>,
    activeAccountIds: Set<String>? = null,
    moveConflictingDigits: Boolean = false,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): WalletDigitMutationResult = mutex.withLock {
    val cleanDigits = if (enabled) {
        val out = mutableListOf<String>()
        for (raw in rawDigits) {
            val clean = normalizeWalletLast4(raw) ?: return@withLock WalletDigitMutationResult.InvalidDigits
            if (clean !in out) out.add(clean)
        }
        out.sorted()
    } else emptyList()

    val identity = memory?.identity()
    val current = currentLocked(identity)
    val map = persisted.walletAccounts.toMutableMap()
    val targetKey = walletMapKey(accountId, map)
    val previous = map[targetKey] ?: WalletAccountConfig()

    val removedFromOwners = mutableListOf<Pair<String, String>>()
    val removedFromTarget: List<String>

    if (enabled) {
        for (d in cleanDigits) {
            val conflictId = persisted.walletOwnerAccountId(d, excluding = accountId, activeAccountIds = activeAccountIds)
            if (conflictId != null) {
                if (!moveConflictingDigits) return@withLock WalletDigitMutationResult.ConflictWithAccount(conflictId)
                val cKey = walletMapKey(conflictId, map)
                map[cKey]?.let { cCfg ->
                    map[cKey] = cCfg.copy(digits = cCfg.digits.filterNot { it == d })
                }
                removedFromOwners.add(conflictId to d)
            }
        }
        removedFromTarget = previous.digits.filterNot { it in cleanDigits }
        map[targetKey] = WalletAccountConfig(enabled = true, digits = cleanDigits)
    } else {
        removedFromTarget = previous.digits
        map[targetKey] = WalletAccountConfig(enabled = false, digits = previous.digits)
    }

    writeDisk(persisted.copy(walletAccounts = map))

    for ((ownerId, d) in removedFromOwners) {
        revokeWalletMemoryEdge(
            walletSourceId, d, ownerId,
            "wallet-save-move|$ownerId|$d|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds,
        )
    }
    if (!enabled) {
        disableAllWalletMemoryEdges(
            walletSourceId, accountId,
            "wallet-save-off|$accountId|$nowEpochSeconds|${UUID.randomUUID()}",
            nowEpochSeconds,
        )
    } else {
        for (old in removedFromTarget) {
            revokeWalletMemoryEdge(
                walletSourceId, old, accountId,
                "wallet-save-revoke|$accountId|$old|$nowEpochSeconds|${UUID.randomUUID()}",
                nowEpochSeconds,
            )
        }
        for (d in cleanDigits) {
            verifyWalletMemoryEdge(
                walletSourceId, d, accountId,
                "wallet-save-verify|$accountId|$d|$nowEpochSeconds|${UUID.randomUUID()}",
                nowEpochSeconds,
            )
        }
    }
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map)
    }
    WalletDigitMutationResult.Saved
}

/** Migrazione una tantum sicura (S-93a): conserva le associazioni 4 cifre esistenti, ignora profili/banche. */
internal suspend fun BankInboxStore.migrateWalletAssociationsIfNeededImpl(
    activeAccountIds: Set<String>? = null,
    walletSourceId: String = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
): Boolean = mutex.withLock {
    val identity = memory?.identity()
    if (identity?.demo == true) return@withLock false
    if (persisted.walletMigrationVersion >= 1) return@withLock false

    if (memory != null && identity != null) {
        withContext(Dispatchers.IO) {
            if (initializeMemoryLocked(identity)) {
                publishLocked(identity)
            }
        }
    }
    val current = currentLocked(identity)
    val activeLower = activeAccountIds?.map { it.lowercase() }?.toSet()
    fun eligible(id: String): Boolean = id.isNotBlank() && (activeLower == null || id.lowercase() in activeLower)

    data class Candidate(val accountId: String, val digits: String, val priority: Int, val updatedAt: Long)

    val candidates = mutableListOf<Candidate>()
    for (edge in current.associationEdges) {
        if (!edge.enabled) continue
        if (edge.state !in setOf("verified", "assumed")) continue
        if (!eligible(edge.accountId)) continue
        if (edge.kind !in setOf(BankIdentifierKind.WALLET_CARD, BankIdentifierKind.CARD, BankIdentifierKind.ACCOUNT)) continue
        val digits = normalizeWalletLast4(edge.suffix) ?: continue
        val prio = when {
            edge.kind == BankIdentifierKind.WALLET_CARD && edge.state == "verified" -> 5
            edge.kind == BankIdentifierKind.CARD && edge.state == "verified" -> 4
            edge.kind == BankIdentifierKind.WALLET_CARD && edge.state == "assumed" -> 3
            edge.kind == BankIdentifierKind.ACCOUNT && edge.state == "verified" -> 2
            else -> 1
        }
        candidates.add(Candidate(edge.accountId, digits, prio, edge.lastAtEpochSeconds))
    }
    for (link in (current.accountLinks + persisted.accountLinks)) {
        if (!link.enabled || link.suspended || !eligible(link.accountId)) continue
        if (link.kind !in setOf(BankIdentifierKind.WALLET_CARD, BankIdentifierKind.CARD, BankIdentifierKind.ACCOUNT)) continue
        val digits = link.suffix?.let(::normalizeWalletLast4) ?: continue
        val prio = when {
            link.kind == BankIdentifierKind.WALLET_CARD && link.verified -> 5
            link.kind == BankIdentifierKind.CARD && link.verified -> 4
            link.kind == BankIdentifierKind.WALLET_CARD -> 2
            else -> 1
        }
        candidates.add(Candidate(link.accountId, digits, prio, link.updatedAtEpochSeconds))
    }
    for (legacy in (current.cardLinks + persisted.cardLinks)) {
        if (!eligible(legacy.accountId)) continue
        val digits = legacy.last4?.let(::normalizeWalletLast4) ?: continue
        candidates.add(Candidate(legacy.accountId, digits, 1, 0L))
    }

    val winnerByDigits = linkedMapOf<String, Candidate>()
    for (c in candidates) {
        val prev = winnerByDigits[c.digits]
        val better = prev == null ||
            c.priority > prev.priority ||
            (c.priority == prev.priority && c.updatedAt > prev.updatedAt) ||
            (c.priority == prev.priority && c.updatedAt == prev.updatedAt && c.accountId < prev.accountId)
        if (better) winnerByDigits[c.digits] = c
    }

    val map = persisted.walletAccounts.toMutableMap()
    val newlyVerified = mutableListOf<Pair<String, String>>()
    for ((digits, winner) in winnerByDigits) {
        val key = walletMapKey(winner.accountId, map)
        val cfg = map[key] ?: WalletAccountConfig(enabled = true, digits = emptyList())
        val nextDigits = (cfg.digits + digits).distinct().sorted()
        map[key] = WalletAccountConfig(enabled = true, digits = nextDigits)
        newlyVerified.add(winner.accountId to digits)
    }

    writeDisk(persisted.copy(walletAccounts = map, walletMigrationVersion = 1))
    for ((accId, digits) in newlyVerified) {
        verifyWalletMemoryEdge(
            walletSourceId, digits, accId,
            "wallet-migrate-v1|$accId|$digits",
            nowEpochSeconds,
        )
    }
    if (memory != null) {
        withContext(Dispatchers.IO) { publishLocked(identity) }
    } else {
        _state.value = current.copy(walletAccounts = map, walletMigrationVersion = 1)
    }
    true
}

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

