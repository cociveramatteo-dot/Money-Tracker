package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.BankNotificationEngine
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
import com.bucktrail.android.memory.BankLinkActivity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.bucktrail.android.banknotif.engine.BankNotificationClassifier
import com.bucktrail.android.banknotif.engine.MessageClass
import com.bucktrail.android.banknotif.engine.TextNormalizer
import kotlinx.coroutines.sync.withLock
import java.util.UUID

internal suspend fun BankInboxStore.ingestImpl(
    envelope: NotificationEnvelope,
    appCurrency: String = "EUR",
    nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
    fromListener: Boolean = false,
    allowGenericSources: Boolean = BankFeatureFlags.genericNotificationsEnabled,
): BankDraftItem? = mutex.withLock {
    val identity = memory?.identity()
    if (identity?.demo == true) return@withLock null
    val isWalletSource = BankAccountIdentity.isWalletSource(envelope.sourceId, envelope.channel)
    if (!allowGenericSources && !isWalletSource) return@withLock null
    val packageAllowed = if (!allowGenericSources) {
        envelope.sourceId in BankFeatureFlags.androidWalletPackages
    } else {
        envelope.sourceId in persisted.allowedPackages
    }
    if (fromListener && (!persisted.enabled || !packageAllowed ||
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
                isNear(it.eventAtEpochSeconds, envelope.postedAtEpochSeconds, BankInboxStore.AUTHORIZATION_WINDOW_SECONDS)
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
                    .sortedByDescending { it.value }.take(BankInboxStore.MAX_ACTIVE_DRAFTS).associate { it.toPair() }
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
            val nextTeach = (listOf(teach) + cur.teachItems).take(BankInboxStore.MAX_TEACH_ITEMS)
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
                        isNear(existing.eventAtEpochSeconds, parsed.eventAtEpochSeconds, BankInboxStore.AUTHORIZATION_WINDOW_SECONDS)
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
            } else if (activeCount >= BankInboxStore.MAX_ACTIVE_DRAFTS) {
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

internal fun BankInboxStore.isNear(first: Long, second: Long, within: Long): Boolean =
    runCatching { Math.subtractExact(first, second) in -within..within }.getOrDefault(false)

