package com.bucktrail.android.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.PrimaryKey
import com.bucktrail.android.domain.AccountData
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.Budgeting
import com.bucktrail.android.domain.RuleSnapshot
import com.bucktrail.android.domain.RecurrenceExceptionCodec
import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.SplitTxSnapshot
import com.bucktrail.android.domain.TransactionData
import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

/** Schema Room v3 (§2.2). Importi in centesimi (scala 2); id UUID minuscolo; `templateId`/`transferGroupId` MAIUSCOLI. */
@Entity(tableName = "accounts")
data class AccountEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val type: String = "Conto Bancario",
    val initialBalanceCents: Long = 0,
    val colorHex: String = "000000",
    val createdAt: Long = System.currentTimeMillis(),
    val isArchived: Boolean = false,
    val isExcludedFromTotal: Boolean = false,
)

/** R-14 (Room v5): Configurazione persistente dell'ordinamento dei conti (additiva e opzionale per il sync). */
@Entity(tableName = "account_order_configs")
data class AccountOrderConfigEntity(
    @PrimaryKey val key: String,
    val payloadJson: String,
    val updatedAt: Long = System.currentTimeMillis(),
)

@Entity(
    tableName = "transactions",
    foreignKeys = [ForeignKey(AccountEntity::class, ["id"], ["accountId"], onDelete = ForeignKey.CASCADE)],
    indices = [Index("accountId"), Index("date"), Index("templateId"), Index("transferGroupId")],
)
data class TransactionEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val accountId: String? = null,
    val name: String,
    val amountCents: Long,
    val type: String,
    val category: String = "Altro",
    val categoryIcon: String = "circle.dotted",
    val date: Long,
    @ColumnInfo(defaultValue = "1") val isDone: Boolean = true,
    @ColumnInfo(defaultValue = "0") val isFixed: Boolean = false,
    @ColumnInfo(defaultValue = "0") val isTransfer: Boolean = false,
    @ColumnInfo(defaultValue = "''") val transferGroupId: String = "",
    @ColumnInfo(defaultValue = "''") val notes: String = "",
    @ColumnInfo(defaultValue = "''") val recurringFrequency: String = "",
    @ColumnInfo(defaultValue = "''") val templateId: String = "",
    val createdAt: Long = System.currentTimeMillis(),
)

@Entity(
    tableName = "budgets",
    foreignKeys = [ForeignKey(AccountEntity::class, ["id"], ["accountId"], onDelete = ForeignKey.CASCADE)],
    indices = [Index("accountId")],
)
data class BudgetEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val accountId: String? = null,
    val category: String,
    val categoryIcon: String = "circle.dotted",
    val monthlyLimitCents: Long,
    val month: Int,
    val year: Int,
    val createdAt: Long = System.currentTimeMillis(),
)

@Entity(tableName = "goals")
data class GoalEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val emoji: String = "target",
    val targetCents: Long,
    @ColumnInfo(defaultValue = "0") val currentCents: Long = 0,
    val deadline: Long? = null,
    @ColumnInfo(defaultValue = "0") val isCompleted: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
)

@Entity(tableName = "categories")
data class CategoryEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val icon: String,
    val isDefault: Boolean = false,
    val sortOrder: Int = 0,
    val createdAt: Long = System.currentTimeMillis(),
)

@Entity(tableName = "recurring_rules")
data class RecurringRuleEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val type: String,
    val category: String,
    val categoryIcon: String,
    @ColumnInfo(defaultValue = "''") val notes: String = "",
    val amountCents: Long,
    @ColumnInfo(defaultValue = "0") val isFixed: Boolean = false,
    /** Non è una relazione (come iOS): l'id del conto può non esistere più. */
    val accountId: String? = null,
    val frequency: String,
    val startDate: Long,
    val endDate: Long? = null,
    @ColumnInfo(defaultValue = "'{}'") val exceptionsJson: String = "{}",
    val materializedThrough: Long? = null,
    val createdAt: Long = System.currentTimeMillis(),
)

/** Spesa divisa (progetto S-80 §3.2): nessuna foreign key verso `transactions` (A1/A10); indice non unico (duplicati gestiti dal caso 51). */
@Entity(
    tableName = "splits",
    indices = [Index(value = ["expenseTransactionId"])],
)
data class SplitEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val expenseTransactionId: String,
    @ColumnInfo(defaultValue = "'credit'") val direction: String = SplitLimits.CREDIT_DIRECTION,
    @ColumnInfo(defaultValue = "1") val schemaVersion: Int = SplitLimits.SUPPORTED_SCHEMA_VERSION,
    val mode: String = SplitLimits.MODE_EQUAL,
    @ColumnInfo(defaultValue = "1") val includeMe: Boolean = true,
    /** Codificato esclusivamente tramite `SplitParticipantCodec.encode`. */
    @ColumnInfo(defaultValue = "'[]'") val participantsJson: String = "[]",
    val archivedAt: Long? = null,
    val ruleId: String? = null,
    val createdAt: Long = System.currentTimeMillis(),
) {
    companion object {
        fun fromParticipants(
            expenseTransactionId: String,
            participants: List<SplitParticipantSnapshot>,
            id: String = UUID.randomUUID().toString(),
            direction: String = SplitLimits.CREDIT_DIRECTION,
            schemaVersion: Int = SplitLimits.SUPPORTED_SCHEMA_VERSION,
            mode: String = SplitLimits.MODE_EQUAL,
            includeMe: Boolean = true,
            archivedAt: Long? = null,
            ruleId: String? = null,
            createdAt: Long = System.currentTimeMillis(),
        ): SplitEntity = SplitEntity(
            id = id,
            expenseTransactionId = expenseTransactionId,
            direction = direction,
            schemaVersion = schemaVersion,
            mode = mode,
            includeMe = includeMe,
            participantsJson = SplitParticipantCodec.encode(participants),
            archivedAt = archivedAt,
            ruleId = ruleId,
            createdAt = createdAt,
        )
    }
}

/** Incasso o compensazione di una spesa divisa (§3.2): `amount` salvato come stringa decimale esatta. */
@Entity(
    tableName = "split_payments",
    indices = [Index("splitId")],
)
data class SplitPaymentEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val splitId: String,
    val participantId: String? = null,
    val kind: String = SplitLimits.PAYMENT_KIND_MONEY,
    val amount: String,
    val transactionId: String? = null,
    val date: Long = System.currentTimeMillis(),
    val createdAt: Long = System.currentTimeMillis(),
)

fun AccountEntity.toData() = AccountData(id, name, type, Amounts.fromCents(initialBalanceCents), isArchived, isExcludedFromTotal)

fun TransactionEntity.toData() = TransactionData(
    id, accountId, name, Amounts.fromCents(amountCents), type, category, categoryIcon, Instant.ofEpochMilli(date),
    isDone, isFixed, isTransfer, transferGroupId, notes, recurringFrequency, templateId, Instant.ofEpochMilli(createdAt),
)

fun BudgetEntity.toData() = Budgeting.BudgetData(id, accountId, category, Amounts.fromCents(monthlyLimitCents), month, year)
fun GoalEntity.toData() = Budgeting.GoalData(id, Amounts.fromCents(targetCents), Amounts.fromCents(currentCents))

fun RecurringRuleEntity.toSnapshot() = RuleSnapshot(
    id = UUID.fromString(id), name = name, amount = Amounts.fromCents(amountCents), type = type, category = category,
    categoryIcon = categoryIcon, notes = notes, isFixed = isFixed, accountId = accountId?.let { runCatching { UUID.fromString(it) }.getOrNull() },
    frequency = frequency, startDate = Instant.ofEpochMilli(startDate), endDate = endDate?.let(Instant::ofEpochMilli),
    exceptions = RecurrenceExceptionCodec.decode(exceptionsJson),
)

private fun parseUuidOrNull(raw: String?): UUID? =
    raw?.trim()?.takeIf { it.isNotEmpty() }?.let { runCatching { UUID.fromString(it) }.getOrNull() }

fun TransactionEntity.toSplitTxSnapshot(): SplitTxSnapshot? {
    val txId = parseUuidOrNull(id) ?: return null
    return SplitTxSnapshot(
        id = txId,
        amount = Amounts.fromCents(amountCents),
        type = type,
        date = Instant.ofEpochMilli(date),
        isDone = isDone,
        isTransfer = isTransfer,
        templateId = templateId,
        recurringFrequency = recurringFrequency,
        accountId = parseUuidOrNull(accountId),
    )
}

fun TransactionData.toSplitTxSnapshot(): SplitTxSnapshot? {
    val txId = parseUuidOrNull(id) ?: return null
    return SplitTxSnapshot(
        id = txId,
        amount = amount,
        type = type,
        date = date,
        isDone = isDone,
        isTransfer = isTransfer,
        templateId = templateId,
        recurringFrequency = recurringFrequency,
        accountId = parseUuidOrNull(accountId),
    )
}

fun SplitEntity.toSnapshot(): SplitSnapshot? {
    val splitId = parseUuidOrNull(id) ?: return null
    val expenseId = parseUuidOrNull(expenseTransactionId) ?: return null
    return SplitSnapshot(
        id = splitId,
        expenseTransactionId = expenseId,
        direction = direction,
        schemaVersion = schemaVersion,
        mode = mode,
        includeMe = includeMe,
        participantsJson = participantsJson,
        archivedAt = archivedAt?.let(Instant::ofEpochMilli),
        ruleId = parseUuidOrNull(ruleId),
        createdAt = Instant.ofEpochMilli(createdAt),
    )
}

fun SplitPaymentEntity.toSnapshot(): SplitPaymentSnapshot? {
    val payId = parseUuidOrNull(id) ?: return null
    val splitUuid = parseUuidOrNull(splitId) ?: return null
    val dec = runCatching { BigDecimal(amount.trim()) }.getOrNull() ?: return null
    return SplitPaymentSnapshot(
        id = payId,
        splitId = splitUuid,
        participantId = parseUuidOrNull(participantId),
        kind = kind,
        amount = dec,
        transactionId = parseUuidOrNull(transactionId),
        date = Instant.ofEpochMilli(date),
        createdAt = Instant.ofEpochMilli(createdAt),
    )
}
