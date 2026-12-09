package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.MovementDirection
import com.bucktrail.android.banknotif.engine.MovementKind
import com.bucktrail.android.memory.BankLinkActivity
import com.bucktrail.android.memory.BankMemoryLearning
import com.bucktrail.android.memory.MemoryTransferPairRecord
import com.bucktrail.android.banknotif.engine.BankFormatConfirmation
import com.bucktrail.android.banknotif.engine.BankFormatFeedback
import com.bucktrail.android.banknotif.engine.BankLearnedFormat
import java.math.BigDecimal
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

data class WalletAccountConfig(
    val enabled: Boolean = false,
    val digits: List<String> = emptyList(),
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
    /** S-93a: configurazione Wallet (acceso/spento + ultime 4 cifre) per conto. */
    val walletAccounts: Map<String, WalletAccountConfig> = emptyMap(),
    /** S-93a: versione migrazione una tantum delle associazioni 4 cifre esistenti. */
    val walletMigrationVersion: Int = 0,
) {
    val activeDrafts: List<BankDraftItem>
        get() = drafts.filter { it.status == BankDraftStatus.PENDING || it.status == BankDraftStatus.INCOMPLETE }
            .sortedByDescending { it.eventAtEpochSeconds }

    /** Bozze visibili nella UI: con generico archiviato mostra solo Wallet. */
    val visibleActiveDrafts: List<BankDraftItem>
        get() = if (BankFeatureFlags.genericNotificationsEnabled) activeDrafts
        else activeDrafts.filter { BankWalletPairing.isWalletDraft(it) }

    val activeTransferPairs: List<BankTransferPair>
        get() = transferPairs.filter {
            it.state == BankTransferPairState.FUSED || it.state == BankTransferPairState.PROPOSED
        }

    fun walletConfig(accountId: String): WalletAccountConfig =
        walletAccounts[accountId]
            ?: walletAccounts.entries.firstOrNull { it.key.equals(accountId, ignoreCase = true) }?.value
            ?: WalletAccountConfig()

    fun isWalletEnabled(accountId: String): Boolean = walletConfig(accountId).enabled

    fun walletActiveDigits(accountId: String): List<String> {
        val cfg = walletConfig(accountId)
        return if (cfg.enabled) cfg.digits else emptyList()
    }

    fun walletOwnerAccountId(
        digits: String,
        excluding: String? = null,
        activeAccountIds: Set<String>? = null,
    ): String? {
        val clean = normalizeWalletLast4(digits) ?: return null
        val activeLower = activeAccountIds?.map { it.lowercase() }?.toSet()
        for ((rawId, cfg) in walletAccounts) {
            if (!cfg.enabled) continue
            if (excluding != null && rawId.equals(excluding, ignoreCase = true)) continue
            if (activeLower != null && rawId.lowercase() !in activeLower) continue
            if (clean in cfg.digits) return rawId
        }
        return null
    }
}

fun normalizeWalletLast4(raw: String): String? {
    val trimmed = raw.trim()
    if (trimmed.length != 4) return null
    if (!trimmed.all { it in '0'..'9' }) return null
    return trimmed
}

internal fun BankInboxSnapshot.ownsDraft(draft: BankDraftItem, scope: String?): Boolean =
    scope != null && (draft.memoryScope ?: memoryLegacyScope) == scope

