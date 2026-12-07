package com.bucktrail.android.banknotif.engine

import java.math.BigDecimal

enum class NotificationChannel(val wireName: String) {
    IOS_NOTIFICATION("iosNotification"),
    IOS_WALLET("iosWallet"),
    IOS_SMS("iosSms"),
    ANDROID_NOTIFICATION("androidNotification");

    companion object {
        fun fromWire(raw: String): NotificationChannel =
            entries.firstOrNull { it.wireName == raw } ?: ANDROID_NOTIFICATION
    }
}

enum class MovementDirection(val wireName: String) {
    IN("in"),
    OUT("out"),
    UNKNOWN("unknown")
}

enum class MovementKind(val wireName: String) {
    CARD_PAYMENT("cardPayment"),
    TRANSFER_IN("transferIn"),
    TRANSFER_OUT("transferOut"),
    WITHDRAWAL("withdrawal"),
    DIRECT_DEBIT("directDebit"),
    REFUND("refund"),
    INCOME_OTHER("incomeOther"),
    FEE("fee"),
    INTEREST("interest"),
    TOP_UP("topUp"),
    UNKNOWN("unknown")
}

enum class ParseOutcome(val wireName: String) {
    DROP("drop"),
    DRAFT("draft"),
    INCOMPLETE("incomplete"),
    TEACH("teach")
}

data class NotificationEnvelope(
    val channel: NotificationChannel,
    val sourceId: String,
    val sourceLabel: String,
    val title: String,
    val subtitle: String,
    val body: String,
    val postedAtEpochSeconds: Long,
    val deliveryIdentity: String? = null,
    val instrumentHint: String? = null,
)

data class ParsedAmount(
    val value: BigDecimal,
    val cents: Long,
    val currency: String,
    val explicitSign: Int // -1, 0, +1
)

data class BankProfile(
    val id: String,
    val iosAppNames: List<String>,
    val androidPackages: List<String>,
    val titleContainsAll: List<String> = emptyList(),
    val bodyContainsAll: List<String> = emptyList(),
    val kind: MovementKind,
    val direction: MovementDirection,
    val amountAfter: String? = null,
    val merchantAfter: String? = null,
    val merchantUntil: List<String> = emptyList(),
    val last4After: String? = null,
    val samples: List<String> = emptyList()
)

data class UserBankRule(
    val id: String,
    val sourceId: String,
    val containsKeyword: String,
    val direction: MovementDirection,
    val kind: MovementKind = MovementKind.CARD_PAYMENT,
    val categoryName: String? = null
)

/** S-83n: memoria esercente pulito -> nome personalizzato + categoria (riutilizzabile da PSD2). */
data class MerchantMemoryRule(
    val merchantKey: String,
    val rawExample: String,
    val customName: String,
    val categoryName: String?,
    val updatedAtEpochSeconds: Long
)

data class ParseResult(
    val outcome: ParseOutcome,
    val direction: MovementDirection = MovementDirection.UNKNOWN,
    val kind: MovementKind = MovementKind.UNKNOWN,
    val amount: ParsedAmount? = null,
    val last4: String? = null,
    val rawMerchant: String? = null,
    val cleanedMerchant: String? = null,
    val merchantKey: String? = null,
    val displayName: String = "",
    val memoryAppliedName: String? = null,
    val memoryAppliedCategory: String? = null,
    val ruleAppliedCategory: String? = null,
    val eventAtEpochSeconds: Long = 0L,
    val preauthSuspect: Boolean = false,
    val isAmountUpdate: Boolean = false,
    val matchedProfileId: String? = null,
    val fingerprint: String? = null,
    val foreignCurrencyNotice: String? = null,
    val maskedTextForTeach: String? = null,
    val awaitsSettlement: Boolean = false,
    val releasesAuthorization: Boolean = false,
    val explicitSettlement: Boolean = false,
    val operationHash: String? = null,
    /** S-83f1: classe del messaggio (§25.1) e segnatura per «Ignora messaggi come questo» (§25.4). */
    val messageClass: MessageClass = MessageClass.MOVEMENT,
    val ignoreSignature: String? = null,
    /** Due importi in valute diverse senza ancora «addebitato»: l'importo va chiesto (§26.3). */
    val amountAmbiguous: Boolean = false,
    val counterpartyRole: CounterpartyRole? = null,
    val templateId: Long? = null,
    val templateProvisional: Boolean = false,
    val amountFromTemplate: Boolean = false,
    val previousAmountCents: Long? = null,
) {
    val suggestsInternalTransfer: Boolean get() = messageClass == MessageClass.INTERNAL
}

data class DraftSnapshotForDedup(
    val id: String,
    val sourceId: String,
    val channel: NotificationChannel,
    val direction: MovementDirection,
    val amountCents: Long,
    val currency: String,
    val last4: String?,
    val eventAtEpochSeconds: Long
)

data class ExistingTxForDedup(
    val id: String,
    val name: String,
    val direction: MovementDirection,
    val amountCents: Long,
    val accountId: String?,
    val dateEpochSeconds: Long,
    val isDone: Boolean,
    val isTransfer: Boolean
)
