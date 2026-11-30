package com.bucktrail.android.data.importer

import android.content.Context
import com.bucktrail.android.domain.importer.ImportAccountSnapshot
import com.bucktrail.android.domain.importer.ImportBudgetSnapshot
import com.bucktrail.android.domain.importer.ImportCategorySnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.importer.ImportEntityCounts
import com.bucktrail.android.domain.importer.ImportGoalSnapshot
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportRecurringRuleSnapshot
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.domain.importer.parseUuidOrNull
import com.bucktrail.android.domain.importer.uuidString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.OutputStreamWriter
import java.io.Writer
import java.math.BigDecimal
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.time.Instant
import java.util.UUID
import java.util.logging.Logger
import kotlin.math.abs

// MARK: - Storage Constants (I7, I8, Q1, Q4, §5, §9)

object ImportStorageConstants {
    /** Q1: Annulla disponibile per 7 giorni. */
    const val UNDO_RETENTION_DAYS: Int = 7
    const val UNDO_RETENTION_MILLIS: Long = UNDO_RETENTION_DAYS * 86_400_000L

    /** I7: Tenuti gli ultimi 3 backup automatici, cancellati dopo 30 giorni. */
    const val MAX_RETAINED_BACKUPS: Int = 3
    const val BACKUP_RETENTION_DAYS: Int = 30
    const val BACKUP_RETENTION_MILLIS: Long = BACKUP_RETENTION_DAYS * 86_400_000L

    /** Margine minimo su disco per scrivere la copia di sicurezza atomica (caso 27). */
    const val MINIMUM_BACKUP_HEADROOM_BYTES: Long = 1_048_576L
    const val MINIMUM_REQUIRED_FREE_BYTES: Long = 2L * 1_048_576L

    /** Q4 & §5: Solo nella memoria privata dell'app (`noBackupFilesDir/import/`), esclusa da backup di sistema e condivisione. */
    fun defaultBaseDirectory(context: Context): File = File(context.applicationContext.noBackupFilesDir, "import")
}

// MARK: - Apply & Undo Errors (I7–I10, casi 21–28)

sealed class ImportApplyError : Exception() {
    /** Caso 22: import non disponibile in modalità demo. */
    data object DemoModeNotAllowed : ImportApplyError()

    /** Store effimero in-memory di emergenza. */
    data object VolatileStoreNotAllowed : ImportApplyError()

    /** Caso 21: Protezione avanzata bloccata (serve sblocco / chiave). */
    data object AdvancedProtectionLocked : ImportApplyError()

    /** Caso 21: Protezione avanzata in attivazione o disattivazione. */
    data object AdvancedProtectionTransitionInProgress : ImportApplyError()

    /** Chiusura/eliminazione account in corso. */
    data object AccountClosing : ImportApplyError()

    /** Caso 24: sync in corso oltre il limite di attesa (30 s) → «Riprova tra poco». */
    data object SyncInProgressTimeout : ImportApplyError()

    /** Un'altra operazione di import o annullamento è già in corso. */
    data object OperationAlreadyInProgress : ImportApplyError()

    /** Caso 27: spazio disco insufficiente per il backup automatico. */
    data object InsufficientDiskSpace : ImportApplyError()

    /** Impossibile scrivere la copia di sicurezza automatica. */
    data object BackupWriteFailed : ImportApplyError()

    /** Copia di sicurezza mancante o non leggibile durante Annulla di «Sostituisci». */
    data object BackupMissing : ImportApplyError()

    /** Salvataggio atomico Room fallito (rollback eseguito, nulla è cambiato). */
    data object PersistenceFailed : ImportApplyError()

    /** Nessuna importazione recente da annullare. */
    data object NoUndoAvailable : ImportApplyError()

    /** Finestra di 7 giorni per Annulla scaduta (Q1). */
    data object UndoExpired : ImportApplyError()
}

// MARK: - Applied Counts

data class ImportAppliedCounts(
    val created: ImportEntityCounts = ImportEntityCounts(),
    val updated: ImportEntityCounts = ImportEntityCounts(),
    val deleted: ImportEntityCounts = ImportEntityCounts(),
) {
    val hasAnyChanges: Boolean
        get() = created.total > 0 || updated.total > 0 || deleted.total > 0

    companion object {
        val ZERO = ImportAppliedCounts()
    }
}

// MARK: - Import Journal (I8, Q1, caso 25, caso 28; BigDecimal sempre come stringa)

data class ImportJournal(
    val version: Int,
    val id: UUID,
    val mode: ImportMode,
    val appliedAt: Instant,
    val expiresAt: Instant,
    val backupFileName: String,
    val counts: ImportAppliedCounts,
    val createdAccountIds: List<UUID>,
    val createdCategoryIds: List<UUID>,
    val createdTransactionIds: List<UUID>,
    val createdRecurringRuleIds: List<UUID>,
    val createdBudgetIds: List<UUID>,
    val createdGoalIds: List<UUID>,
    val previousAccounts: List<AccountRecord>,
    val previousCategories: List<CategoryRecord>,
    val previousTransactions: List<TransactionRecord>,
    val previousRecurringRules: List<RecurringRuleRecord>,
    val previousBudgets: List<BudgetRecord>,
    val previousGoals: List<GoalRecord>,
    /**
     * Movimenti aggiornati dall'import nello stato esatto appena scritto (per caso 25).
     * Nel diario versione 1 contiene anche i movimenti creati; dalla versione 2 i creati hanno solo un'impronta.
     */
    val importedTransactions: List<TransactionRecord>,
    /**
     * S-71s2: impronta ([transactionDigest]) di ogni movimento creato, nello stesso ordine di [createdTransactionIds].
     * Basta per il caso 25 (movimento modificato dopo l'import) senza salvare il movimento intero: diario leggero.
     */
    val createdTransactionDigests: List<String> = emptyList(),
    // S-88: campi aggiuntivi (assenti nei diari scritti prima: si leggono come vuoti).
    val createdSplitIds: List<UUID> = emptyList(),
    val createdSplitPaymentIds: List<UUID> = emptyList(),
    val previousSplits: List<SplitRecord> = emptyList(),
) {
    /** S-88: valori precedenti di una spesa divisa aggiornata da «Aggiungi» (per l'Annulla). */
    data class SplitRecord(
        val id: UUID,
        val expenseTransactionId: UUID,
        val direction: String,
        val schemaVersion: Int,
        val mode: String,
        val includeMe: Boolean,
        val participantsJson: String,
        val archivedAt: Instant?,
        val ruleId: UUID?,
        val createdAt: Instant,
    ) {
        constructor(snapshot: SplitSnapshot) : this(
            id = snapshot.id,
            expenseTransactionId = snapshot.expenseTransactionId,
            direction = snapshot.direction,
            schemaVersion = snapshot.schemaVersion,
            mode = snapshot.mode,
            includeMe = snapshot.includeMe,
            participantsJson = snapshot.participantsJson,
            archivedAt = snapshot.archivedAt,
            ruleId = snapshot.ruleId,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): SplitSnapshot = SplitSnapshot(
            id = id,
            expenseTransactionId = expenseTransactionId,
            direction = direction,
            schemaVersion = schemaVersion,
            mode = mode,
            includeMe = includeMe,
            participantsJson = participantsJson,
            archivedAt = archivedAt,
            ruleId = ruleId,
            createdAt = createdAt,
        )
    }

    data class AccountRecord(
        val id: UUID,
        val name: String,
        val type: String,
        val initialBalance: BigDecimal,
        val colorHex: String,
        val isArchived: Boolean,
        val isExcludedFromTotal: Boolean,
        val sortOrder: Int,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportAccountSnapshot) : this(
            id = snapshot.id,
            name = snapshot.name,
            type = snapshot.type,
            initialBalance = snapshot.initialBalance,
            colorHex = snapshot.colorHex,
            isArchived = snapshot.isArchived,
            isExcludedFromTotal = snapshot.isExcludedFromTotal,
            sortOrder = snapshot.sortOrder,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportAccountSnapshot = ImportAccountSnapshot(
            id = id,
            hasExplicitId = true,
            name = name,
            type = type,
            initialBalance = initialBalance,
            colorHex = colorHex,
            isArchived = isArchived,
            isExcludedFromTotal = isExcludedFromTotal,
            sortOrder = sortOrder,
            createdAt = createdAt,
        )
    }

    data class CategoryRecord(
        val id: UUID,
        val name: String,
        val icon: String,
        val isDefault: Boolean,
        val sortOrder: Int,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportCategorySnapshot) : this(
            id = snapshot.id,
            name = snapshot.name,
            icon = snapshot.icon,
            isDefault = snapshot.isDefault,
            sortOrder = snapshot.sortOrder,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportCategorySnapshot = ImportCategorySnapshot(
            id = id,
            hasExplicitId = true,
            name = name,
            icon = icon,
            isDefault = isDefault,
            sortOrder = sortOrder,
            createdAt = createdAt,
        )
    }

    data class TransactionRecord(
        val id: UUID,
        val name: String,
        val amount: BigDecimal,
        val type: String,
        val category: String,
        val categoryIcon: String,
        val date: Instant,
        val isDone: Boolean,
        val isFixed: Boolean,
        val isTransfer: Boolean,
        val transferGroupId: String,
        val notes: String,
        val recurringFrequency: String,
        val templateId: String,
        val accountId: UUID?,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportTransactionSnapshot) : this(
            id = snapshot.id,
            name = snapshot.name,
            amount = snapshot.amount,
            type = snapshot.type,
            category = snapshot.category,
            categoryIcon = snapshot.categoryIcon,
            date = snapshot.date,
            isDone = snapshot.isDone,
            isFixed = snapshot.isFixed,
            isTransfer = snapshot.isTransfer,
            transferGroupId = snapshot.transferGroupId,
            notes = snapshot.notes,
            recurringFrequency = snapshot.recurringFrequency,
            templateId = snapshot.templateId,
            accountId = snapshot.accountId,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportTransactionSnapshot = ImportTransactionSnapshot(
            id = id,
            hasExplicitId = true,
            name = name,
            amount = amount,
            type = type,
            category = category,
            categoryIcon = categoryIcon,
            date = date,
            isDone = isDone,
            isFixed = isFixed,
            isTransfer = isTransfer,
            transferGroupId = transferGroupId,
            notes = notes,
            recurringFrequency = recurringFrequency,
            templateId = templateId,
            accountId = accountId,
            accountName = null,
            createdAt = createdAt,
        )

        /** Confronto usato per il caso 25 (rileva se l'utente ha modificato un movimento importato). */
        fun matchesCurrent(current: ImportTransactionSnapshot): Boolean =
            name == current.name &&
                amount.compareTo(current.amount) == 0 &&
                type == current.type &&
                category == current.category &&
                categoryIcon == current.categoryIcon &&
                abs(date.toEpochMilli() - current.date.toEpochMilli()) < 1_000L &&
                isDone == current.isDone &&
                isFixed == current.isFixed &&
                isTransfer == current.isTransfer &&
                transferGroupId == current.transferGroupId &&
                notes == current.notes &&
                recurringFrequency == current.recurringFrequency &&
                templateId == current.templateId &&
                accountId == current.accountId
    }

    data class RecurringRuleRecord(
        val id: UUID,
        val name: String,
        val type: String,
        val category: String,
        val categoryIcon: String,
        val notes: String,
        val amount: BigDecimal,
        val isFixed: Boolean,
        val accountId: UUID?,
        val frequency: String,
        val startDate: Instant,
        val endDate: Instant?,
        val exceptionsJSON: String,
        val materializedThrough: Instant?,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportRecurringRuleSnapshot) : this(
            id = snapshot.id,
            name = snapshot.name,
            type = snapshot.type,
            category = snapshot.category,
            categoryIcon = snapshot.categoryIcon,
            notes = snapshot.notes,
            amount = snapshot.amount,
            isFixed = snapshot.isFixed,
            accountId = snapshot.accountId,
            frequency = snapshot.frequency,
            startDate = snapshot.startDate,
            endDate = snapshot.endDate,
            exceptionsJSON = snapshot.exceptionsJSON,
            materializedThrough = snapshot.materializedThrough,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportRecurringRuleSnapshot = ImportRecurringRuleSnapshot(
            id = id,
            name = name,
            type = type,
            category = category,
            categoryIcon = categoryIcon,
            notes = notes,
            amount = amount,
            isFixed = isFixed,
            accountId = accountId,
            frequency = frequency,
            startDate = startDate,
            endDate = endDate,
            exceptionsJSON = exceptionsJSON,
            materializedThrough = materializedThrough,
            createdAt = createdAt,
        )
    }

    data class BudgetRecord(
        val id: UUID,
        val category: String,
        val categoryIcon: String,
        val monthlyLimit: BigDecimal,
        val month: Int,
        val year: Int,
        val accountId: UUID?,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportBudgetSnapshot) : this(
            id = snapshot.id,
            category = snapshot.category,
            categoryIcon = snapshot.categoryIcon,
            monthlyLimit = snapshot.monthlyLimit,
            month = snapshot.month,
            year = snapshot.year,
            accountId = snapshot.accountId,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportBudgetSnapshot = ImportBudgetSnapshot(
            id = id,
            category = category,
            categoryIcon = categoryIcon,
            monthlyLimit = monthlyLimit,
            month = month,
            year = year,
            accountId = accountId,
            accountName = null,
            createdAt = createdAt,
        )
    }

    data class GoalRecord(
        val id: UUID,
        val name: String,
        val emoji: String,
        val targetAmount: BigDecimal,
        val currentAmount: BigDecimal,
        val deadline: Instant?,
        val isCompleted: Boolean,
        val createdAt: Instant,
    ) {
        constructor(snapshot: ImportGoalSnapshot) : this(
            id = snapshot.id,
            name = snapshot.name,
            emoji = snapshot.emoji,
            targetAmount = snapshot.targetAmount,
            currentAmount = snapshot.currentAmount,
            deadline = snapshot.deadline,
            isCompleted = snapshot.isCompleted,
            createdAt = snapshot.createdAt,
        )

        fun toSnapshot(): ImportGoalSnapshot = ImportGoalSnapshot(
            id = id,
            name = name,
            emoji = emoji,
            targetAmount = targetAmount,
            currentAmount = currentAmount,
            deadline = deadline,
            isCompleted = isCompleted,
            createdAt = createdAt,
        )
    }

    fun isExpired(now: Instant): Boolean = now.isAfter(expiresAt)

    companion object {
        /** Versione del formato scritto oggi: 2 = movimenti creati salvati solo come id + impronta. */
        const val CURRENT_VERSION: Int = 2

        /**
         * Impronta dei campi confrontati da [TransactionRecord.matchesCurrent] (data al secondo, importo senza zeri finali).
         * Ogni campo è preceduto dalla sua lunghezza, così campi diversi non possono dare lo stesso testo.
         */
        fun transactionDigest(snapshot: ImportTransactionSnapshot): String {
            val amount = if (snapshot.amount.signum() == 0) "0" else snapshot.amount.stripTrailingZeros().toPlainString()
            val fields = listOf(
                snapshot.name, amount, snapshot.type, snapshot.category, snapshot.categoryIcon,
                Math.floorDiv(snapshot.date.toEpochMilli(), 1_000L).toString(),
                snapshot.isDone.toString(), snapshot.isFixed.toString(), snapshot.isTransfer.toString(),
                snapshot.transferGroupId, snapshot.notes, snapshot.recurringFrequency, snapshot.templateId,
                snapshot.accountId?.uuidString.orEmpty(),
            )
            val canonical = StringBuilder()
            for (field in fields) canonical.append(field.length).append(':').append(field)
            val hash = MessageDigest.getInstance("SHA-256").digest(canonical.toString().toByteArray(Charsets.UTF_8))
            val hex = StringBuilder(DIGEST_HEX_LENGTH)
            for (i in 0 until DIGEST_HEX_LENGTH / 2) {
                val b = hash[i].toInt() and 0xFF
                hex.append(HEX[b ushr 4]).append(HEX[b and 0x0F])
            }
            return hex.toString()
        }

        private const val DIGEST_HEX_LENGTH = 16
        private const val HEX = "0123456789abcdef"
    }
}

// MARK: - Journal JSON Codec (BigDecimal sempre serializzato come stringa decimale POSIX, mai Double)

internal object ImportJournalCodec {
    private fun decimalString(value: BigDecimal): String =
        if (value.signum() == 0) "0" else value.stripTrailingZeros().toPlainString()

    private fun modeWire(mode: ImportMode): String = when (mode) {
        ImportMode.ADD -> "add"
        ImportMode.REPLACE -> "replace"
    }

    private fun parseMode(raw: String): ImportMode = when (raw) {
        "add" -> ImportMode.ADD
        "replace" -> ImportMode.REPLACE
        else -> throw IllegalArgumentException("Unknown import mode")
    }

    private fun encodeCounts(counts: ImportEntityCounts): JsonObject = buildJsonObject {
        put("accounts", JsonPrimitive(counts.accounts))
        put("budgets", JsonPrimitive(counts.budgets))
        put("categories", JsonPrimitive(counts.categories))
        put("goals", JsonPrimitive(counts.goals))
        put("recurringRules", JsonPrimitive(counts.recurringRules))
        put("transactions", JsonPrimitive(counts.transactions))
        // S-88: solo se diversi da zero, così i diari senza spese divise restano identici a prima.
        if (counts.splits != 0) put("splits", JsonPrimitive(counts.splits))
        if (counts.splitPayments != 0) put("splitPayments", JsonPrimitive(counts.splitPayments))
    }

    private fun decodeCounts(obj: JsonObject): ImportEntityCounts = ImportEntityCounts(
        accounts = obj.reqInt("accounts"),
        categories = obj.reqInt("categories"),
        transactions = obj.reqInt("transactions"),
        recurringRules = obj.reqInt("recurringRules"),
        budgets = obj.reqInt("budgets"),
        goals = obj.reqInt("goals"),
        splits = obj["splits"]?.jsonPrimitive?.intOrNull ?: 0,
        splitPayments = obj["splitPayments"]?.jsonPrimitive?.intOrNull ?: 0,
    )

    private fun encodeSplit(r: ImportJournal.SplitRecord): JsonObject = buildJsonObject {
        put("archivedAt", r.archivedAt?.let { JsonPrimitive(it.toString()) } ?: JsonNull)
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("direction", JsonPrimitive(r.direction))
        put("expenseTransactionId", JsonPrimitive(r.expenseTransactionId.uuidString))
        put("id", JsonPrimitive(r.id.uuidString))
        put("includeMe", JsonPrimitive(r.includeMe))
        put("mode", JsonPrimitive(r.mode))
        put("participantsJSON", JsonPrimitive(r.participantsJson))
        put("ruleId", r.ruleId?.let { JsonPrimitive(it.uuidString) } ?: JsonNull)
        put("schemaVersion", JsonPrimitive(r.schemaVersion))
    }

    private fun decodeSplit(obj: JsonObject): ImportJournal.SplitRecord = ImportJournal.SplitRecord(
        id = obj.reqUuid("id"),
        expenseTransactionId = obj.reqUuid("expenseTransactionId"),
        direction = obj.reqStr("direction"),
        schemaVersion = obj.reqInt("schemaVersion"),
        mode = obj.reqStr("mode"),
        includeMe = obj.reqBool("includeMe"),
        participantsJson = obj.reqStr("participantsJSON"),
        archivedAt = obj.optInstant("archivedAt"),
        ruleId = obj.optUuid("ruleId"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun decodeUuids(arr: JsonArray): List<UUID> = arr.map { elem ->
        parseUuidOrNull(elem.jsonPrimitive.content) ?: throw IllegalArgumentException("Invalid UUID")
    }

    private fun encodeAccount(r: ImportJournal.AccountRecord): JsonObject = buildJsonObject {
        put("colorHex", JsonPrimitive(r.colorHex))
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("id", JsonPrimitive(r.id.uuidString))
        put("initialBalance", JsonPrimitive(decimalString(r.initialBalance)))
        put("isArchived", JsonPrimitive(r.isArchived))
        put("isExcludedFromTotal", JsonPrimitive(r.isExcludedFromTotal))
        put("name", JsonPrimitive(r.name))
        put("sortOrder", JsonPrimitive(r.sortOrder))
        put("type", JsonPrimitive(r.type))
    }

    private fun decodeAccount(obj: JsonObject): ImportJournal.AccountRecord = ImportJournal.AccountRecord(
        id = obj.reqUuid("id"),
        name = obj.reqStr("name"),
        type = obj.reqStr("type"),
        initialBalance = obj.reqDecimalString("initialBalance"),
        colorHex = obj.reqStr("colorHex"),
        isArchived = obj.reqBool("isArchived"),
        isExcludedFromTotal = obj.reqBool("isExcludedFromTotal"),
        sortOrder = obj.reqInt("sortOrder"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun encodeCategory(r: ImportJournal.CategoryRecord): JsonObject = buildJsonObject {
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("icon", JsonPrimitive(r.icon))
        put("id", JsonPrimitive(r.id.uuidString))
        put("isDefault", JsonPrimitive(r.isDefault))
        put("name", JsonPrimitive(r.name))
        put("sortOrder", JsonPrimitive(r.sortOrder))
    }

    private fun decodeCategory(obj: JsonObject): ImportJournal.CategoryRecord = ImportJournal.CategoryRecord(
        id = obj.reqUuid("id"),
        name = obj.reqStr("name"),
        icon = obj.reqStr("icon"),
        isDefault = obj.reqBool("isDefault"),
        sortOrder = obj.reqInt("sortOrder"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun encodeTransaction(r: ImportJournal.TransactionRecord): JsonObject = buildJsonObject {
        put("accountId", r.accountId?.let { JsonPrimitive(it.uuidString) } ?: JsonNull)
        put("amount", JsonPrimitive(decimalString(r.amount)))
        put("category", JsonPrimitive(r.category))
        put("categoryIcon", JsonPrimitive(r.categoryIcon))
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("date", JsonPrimitive(r.date.toString()))
        put("id", JsonPrimitive(r.id.uuidString))
        put("isDone", JsonPrimitive(r.isDone))
        put("isFixed", JsonPrimitive(r.isFixed))
        put("isTransfer", JsonPrimitive(r.isTransfer))
        put("name", JsonPrimitive(r.name))
        put("notes", JsonPrimitive(r.notes))
        put("recurringFrequency", JsonPrimitive(r.recurringFrequency))
        put("templateId", JsonPrimitive(r.templateId))
        put("transferGroupId", JsonPrimitive(r.transferGroupId))
        put("type", JsonPrimitive(r.type))
    }

    private fun decodeTransaction(obj: JsonObject): ImportJournal.TransactionRecord = ImportJournal.TransactionRecord(
        id = obj.reqUuid("id"),
        name = obj.reqStr("name"),
        amount = obj.reqDecimalString("amount"),
        type = obj.reqStr("type"),
        category = obj.reqStr("category"),
        categoryIcon = obj.reqStr("categoryIcon"),
        date = obj.reqInstant("date"),
        isDone = obj.reqBool("isDone"),
        isFixed = obj.reqBool("isFixed"),
        isTransfer = obj.reqBool("isTransfer"),
        transferGroupId = obj.reqStr("transferGroupId"),
        notes = obj.reqStr("notes"),
        recurringFrequency = obj.reqStr("recurringFrequency"),
        templateId = obj.reqStr("templateId"),
        accountId = obj.optUuid("accountId"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun encodeRule(r: ImportJournal.RecurringRuleRecord): JsonObject = buildJsonObject {
        put("accountId", r.accountId?.let { JsonPrimitive(it.uuidString) } ?: JsonNull)
        put("amount", JsonPrimitive(decimalString(r.amount)))
        put("category", JsonPrimitive(r.category))
        put("categoryIcon", JsonPrimitive(r.categoryIcon))
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("endDate", r.endDate?.let { JsonPrimitive(it.toString()) } ?: JsonNull)
        put("exceptionsJSON", JsonPrimitive(r.exceptionsJSON))
        put("frequency", JsonPrimitive(r.frequency))
        put("id", JsonPrimitive(r.id.uuidString))
        put("isFixed", JsonPrimitive(r.isFixed))
        put("materializedThrough", r.materializedThrough?.let { JsonPrimitive(it.toString()) } ?: JsonNull)
        put("name", JsonPrimitive(r.name))
        put("notes", JsonPrimitive(r.notes))
        put("startDate", JsonPrimitive(r.startDate.toString()))
        put("type", JsonPrimitive(r.type))
    }

    private fun decodeRule(obj: JsonObject): ImportJournal.RecurringRuleRecord = ImportJournal.RecurringRuleRecord(
        id = obj.reqUuid("id"),
        name = obj.reqStr("name"),
        type = obj.reqStr("type"),
        category = obj.reqStr("category"),
        categoryIcon = obj.reqStr("categoryIcon"),
        notes = obj.reqStr("notes"),
        amount = obj.reqDecimalString("amount"),
        isFixed = obj.reqBool("isFixed"),
        accountId = obj.optUuid("accountId"),
        frequency = obj.reqStr("frequency"),
        startDate = obj.reqInstant("startDate"),
        endDate = obj.optInstant("endDate"),
        exceptionsJSON = obj.reqStr("exceptionsJSON"),
        materializedThrough = obj.optInstant("materializedThrough"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun encodeBudget(r: ImportJournal.BudgetRecord): JsonObject = buildJsonObject {
        put("accountId", r.accountId?.let { JsonPrimitive(it.uuidString) } ?: JsonNull)
        put("category", JsonPrimitive(r.category))
        put("categoryIcon", JsonPrimitive(r.categoryIcon))
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("id", JsonPrimitive(r.id.uuidString))
        put("month", JsonPrimitive(r.month))
        put("monthlyLimit", JsonPrimitive(decimalString(r.monthlyLimit)))
        put("year", JsonPrimitive(r.year))
    }

    private fun decodeBudget(obj: JsonObject): ImportJournal.BudgetRecord = ImportJournal.BudgetRecord(
        id = obj.reqUuid("id"),
        category = obj.reqStr("category"),
        categoryIcon = obj.reqStr("categoryIcon"),
        monthlyLimit = obj.reqDecimalString("monthlyLimit"),
        month = obj.reqInt("month"),
        year = obj.reqInt("year"),
        accountId = obj.optUuid("accountId"),
        createdAt = obj.reqInstant("createdAt"),
    )

    private fun encodeGoal(r: ImportJournal.GoalRecord): JsonObject = buildJsonObject {
        put("createdAt", JsonPrimitive(r.createdAt.toString()))
        put("currentAmount", JsonPrimitive(decimalString(r.currentAmount)))
        put("deadline", r.deadline?.let { JsonPrimitive(it.toString()) } ?: JsonNull)
        put("emoji", JsonPrimitive(r.emoji))
        put("id", JsonPrimitive(r.id.uuidString))
        put("isCompleted", JsonPrimitive(r.isCompleted))
        put("name", JsonPrimitive(r.name))
        put("targetAmount", JsonPrimitive(decimalString(r.targetAmount)))
    }

    private fun decodeGoal(obj: JsonObject): ImportJournal.GoalRecord = ImportJournal.GoalRecord(
        id = obj.reqUuid("id"),
        name = obj.reqStr("name"),
        emoji = obj.reqStr("emoji"),
        targetAmount = obj.reqDecimalString("targetAmount"),
        currentAmount = obj.reqDecimalString("currentAmount"),
        deadline = obj.optInstant("deadline"),
        isCompleted = obj.reqBool("isCompleted"),
        createdAt = obj.reqInstant("createdAt"),
    )

    fun encode(journal: ImportJournal): String = buildString { encodeTo(journal, this) }

    /**
     * S-71s2: scrive il diario un elemento alla volta (JSON compatto, chiavi in ordine alfabetico come prima),
     * senza costruire in memoria l'albero JSON di tutto il diario.
     */
    fun encodeTo(journal: ImportJournal, out: Appendable) {
        var first = true
        fun key(name: String) {
            if (!first) out.append(',')
            first = false
            out.append(JsonPrimitive(name).toString()).append(':')
        }
        fun <T> array(items: List<T>, element: (T) -> String) {
            out.append('[')
            items.forEachIndexed { index, item ->
                if (index > 0) out.append(',')
                out.append(element(item))
            }
            out.append(']')
        }
        fun string(value: String) = JsonPrimitive(value).toString()
        fun uuid(value: UUID) = string(value.uuidString)

        out.append('{')
        key("appliedAt"); out.append(string(journal.appliedAt.toString()))
        key("backupFileName"); out.append(string(journal.backupFileName))
        key("counts")
        out.append(
            buildJsonObject {
                put("created", encodeCounts(journal.counts.created))
                put("deleted", encodeCounts(journal.counts.deleted))
                put("updated", encodeCounts(journal.counts.updated))
            }.toString(),
        )
        key("createdAccountIds"); array(journal.createdAccountIds, ::uuid)
        key("createdBudgetIds"); array(journal.createdBudgetIds, ::uuid)
        key("createdCategoryIds"); array(journal.createdCategoryIds, ::uuid)
        key("createdGoalIds"); array(journal.createdGoalIds, ::uuid)
        key("createdRecurringRuleIds"); array(journal.createdRecurringRuleIds, ::uuid)
        // S-88: chiavi scritte solo se servono (diari senza spese divise identici a prima).
        if (journal.createdSplitIds.isNotEmpty()) { key("createdSplitIds"); array(journal.createdSplitIds, ::uuid) }
        if (journal.createdSplitPaymentIds.isNotEmpty()) { key("createdSplitPaymentIds"); array(journal.createdSplitPaymentIds, ::uuid) }
        key("createdTransactionDigests"); array(journal.createdTransactionDigests, ::string)
        key("createdTransactionIds"); array(journal.createdTransactionIds, ::uuid)
        key("expiresAt"); out.append(string(journal.expiresAt.toString()))
        key("id"); out.append(uuid(journal.id))
        key("importedTransactions"); array(journal.importedTransactions) { encodeTransaction(it).toString() }
        key("mode"); out.append(string(modeWire(journal.mode)))
        key("previousAccounts"); array(journal.previousAccounts) { encodeAccount(it).toString() }
        key("previousBudgets"); array(journal.previousBudgets) { encodeBudget(it).toString() }
        key("previousCategories"); array(journal.previousCategories) { encodeCategory(it).toString() }
        key("previousGoals"); array(journal.previousGoals) { encodeGoal(it).toString() }
        key("previousRecurringRules"); array(journal.previousRecurringRules) { encodeRule(it).toString() }
        if (journal.previousSplits.isNotEmpty()) { key("previousSplits"); array(journal.previousSplits) { encodeSplit(it).toString() } }
        key("previousTransactions"); array(journal.previousTransactions) { encodeTransaction(it).toString() }
        key("version"); out.append(journal.version.toString())
        out.append('}')
    }

    fun decode(text: String): ImportJournal {
        val root = Json.parseToJsonElement(text).jsonObject
        val countsObj = root.getValue("counts").jsonObject
        val counts = ImportAppliedCounts(
            created = decodeCounts(countsObj.getValue("created").jsonObject),
            updated = decodeCounts(countsObj.getValue("updated").jsonObject),
            deleted = decodeCounts(countsObj.getValue("deleted").jsonObject),
        )
        return ImportJournal(
            version = root.reqInt("version"),
            id = root.reqUuid("id"),
            mode = parseMode(root.reqStr("mode")),
            appliedAt = root.reqInstant("appliedAt"),
            expiresAt = root.reqInstant("expiresAt"),
            backupFileName = root.reqStr("backupFileName"),
            counts = counts,
            createdAccountIds = decodeUuids(root.getValue("createdAccountIds").jsonArray),
            createdCategoryIds = decodeUuids(root.getValue("createdCategoryIds").jsonArray),
            createdTransactionIds = decodeUuids(root.getValue("createdTransactionIds").jsonArray),
            createdRecurringRuleIds = decodeUuids(root.getValue("createdRecurringRuleIds").jsonArray),
            createdBudgetIds = decodeUuids(root.getValue("createdBudgetIds").jsonArray),
            createdGoalIds = decodeUuids(root.getValue("createdGoalIds").jsonArray),
            previousAccounts = root.getValue("previousAccounts").jsonArray.map { decodeAccount(it.jsonObject) },
            previousCategories = root.getValue("previousCategories").jsonArray.map { decodeCategory(it.jsonObject) },
            previousTransactions = root.getValue("previousTransactions").jsonArray.map { decodeTransaction(it.jsonObject) },
            previousRecurringRules = root.getValue("previousRecurringRules").jsonArray.map { decodeRule(it.jsonObject) },
            previousBudgets = root.getValue("previousBudgets").jsonArray.map { decodeBudget(it.jsonObject) },
            previousGoals = root.getValue("previousGoals").jsonArray.map { decodeGoal(it.jsonObject) },
            importedTransactions = root.getValue("importedTransactions").jsonArray.map { decodeTransaction(it.jsonObject) },
            // Diario versione 1 (prima di S-71s2): campo assente, i creati stanno in importedTransactions.
            createdTransactionDigests = root["createdTransactionDigests"]?.jsonArray?.map { element ->
                val primitive = element.jsonPrimitive
                require(primitive.isString) { "Expected string digest" }
                primitive.content
            } ?: emptyList(),
            createdSplitIds = root["createdSplitIds"]?.jsonArray?.let(::decodeUuids) ?: emptyList(),
            createdSplitPaymentIds = root["createdSplitPaymentIds"]?.jsonArray?.let(::decodeUuids) ?: emptyList(),
            previousSplits = root["previousSplits"]?.jsonArray?.map { decodeSplit(it.jsonObject) } ?: emptyList(),
        )
    }

    private fun JsonObject.reqStr(key: String): String {
        val p = getValue(key).jsonPrimitive
        require(p.isString) { "Expected string for $key" }
        return p.content
    }

    private fun JsonObject.reqInt(key: String): Int =
        getValue(key).jsonPrimitive.intOrNull ?: throw IllegalArgumentException("Expected int for $key")

    private fun JsonObject.reqBool(key: String): Boolean =
        getValue(key).jsonPrimitive.booleanOrNull ?: throw IllegalArgumentException("Expected bool for $key")

    private fun JsonObject.reqUuid(key: String): UUID =
        parseUuidOrNull(reqStr(key)) ?: throw IllegalArgumentException("Invalid UUID for $key")

    private fun JsonObject.optUuid(key: String): UUID? {
        val el = this[key] ?: return null
        if (el is JsonNull) return null
        val raw = el.jsonPrimitive.takeIf { it.isString }?.contentOrNull ?: return null
        return parseUuidOrNull(raw) ?: throw IllegalArgumentException("Invalid UUID for $key")
    }

    private fun JsonObject.reqInstant(key: String): Instant = Instant.parse(reqStr(key))

    private fun JsonObject.optInstant(key: String): Instant? {
        val el = this[key] ?: return null
        if (el is JsonNull) return null
        val raw = el.jsonPrimitive.takeIf { it.isString }?.contentOrNull ?: return null
        return Instant.parse(raw)
    }

    private fun JsonObject.reqDecimalString(key: String): BigDecimal {
        val p = getValue(key).jsonPrimitive
        require(p.isString) { "Expected decimal string for $key" }
        return BigDecimal(p.content)
    }
}

// MARK: - Private Backup & Journal File Store (I7, I8, Q4, §9)

class ImportBackupStorage(
    val baseDirectory: File,
    private val diskSpaceProvider: (File) -> Long? = ::defaultAvailableDiskSpace,
) {
    private val logger = Logger.getLogger(ImportBackupStorage::class.java.name)

    val backupsDirectory: File get() = File(baseDirectory, "backups")
    val journalFile: File get() = File(baseDirectory, "journal.json")

    fun backupFile(fileName: String): File? {
        if (fileName.isEmpty() ||
            fileName.contains("/") ||
            fileName.contains("\\") ||
            fileName.contains("..") ||
            !fileName.startsWith("backup-") ||
            !fileName.endsWith(".json")
        ) {
            return null
        }
        return File(backupsDirectory, fileName)
    }

    // MARK: Automatic Backup (I7, Q4, caso 27)

    fun writeAutomaticBackup(data: ByteArray, now: Instant): String =
        writeAutomaticBackup(now = now, estimatedBytes = data.size.toLong()) { out -> out.write(String(data, Charsets.UTF_8)) }

    /**
     * S-71s2: il backup viene scritto da [write] direttamente nel file temporaneo (poi rinominato in modo atomico),
     * senza tenere in memoria l'intero testo. [estimatedBytes] serve solo per il controllo dello spazio libero.
     */
    fun writeAutomaticBackup(now: Instant, estimatedBytes: Long, write: (Writer) -> Unit): String {
        val requiredBytes = maxOf(
            estimatedBytes * 2L + ImportStorageConstants.MINIMUM_BACKUP_HEADROOM_BYTES,
            ImportStorageConstants.MINIMUM_REQUIRED_FREE_BYTES,
        )
        val available = runCatching { diskSpaceProvider(baseDirectory) }.getOrNull()
        if (available != null && available < requiredBytes) {
            logger.warning("ImportStorage: backup blocked for low disk space (requiredBytes=$requiredBytes)")
            throw ImportApplyError.InsufficientDiskSpace
        }

        ensurePrivateDirectory(baseDirectory)
        ensurePrivateDirectory(backupsDirectory)

        val millis = now.toEpochMilli()
        val suffix = UUID.randomUUID().toString().take(8).lowercase()
        val fileName = "backup-$millis-$suffix.json"
        val destination = File(backupsDirectory, fileName)

        writeAtomically(destination, write)
        logger.info("ImportStorage: automatic backup written (bytes=${destination.length()})")
        return fileName
    }

    fun readBackupData(fileName: String): ByteArray {
        val file = backupFile(fileName) ?: throw ImportApplyError.BackupMissing
        if (!file.isFile) throw ImportApplyError.BackupMissing
        return try {
            file.readBytes()
        } catch (_: IOException) {
            throw ImportApplyError.BackupMissing
        }
    }

    fun removeBackup(fileName: String) {
        val file = backupFile(fileName) ?: return
        runCatching { file.delete() }
    }

    fun listBackupFileNames(): List<String> = backupEntries().map { it.fileName }

    /** I7: mantiene gli ultimi 3 backup e cancella quelli più vecchi di 30 giorni. */
    fun pruneBackups(now: Instant, keeping: String? = null) {
        val entries = backupEntries()
        if (entries.isEmpty()) return

        var keptCount = 0
        var removedCount = 0
        val nowMillis = now.toEpochMilli()
        for (entry in entries) {
            val isProtected = entry.fileName == keeping
            val isExpired = (nowMillis - entry.timestampMillis) > ImportStorageConstants.BACKUP_RETENTION_MILLIS

            if (isProtected) {
                keptCount += 1
                continue
            }
            if (isExpired || keptCount >= ImportStorageConstants.MAX_RETAINED_BACKUPS) {
                if (runCatching { entry.file.delete() }.getOrDefault(false)) {
                    removedCount += 1
                }
            } else {
                keptCount += 1
            }
        }
        if (removedCount > 0) {
            logger.info("ImportStorage: pruned old backups (removed=$removedCount, kept=$keptCount)")
        }
    }

    // MARK: Journal (I8, Q1, caso 28)

    fun writeJournal(journal: ImportJournal) {
        ensurePrivateDirectory(baseDirectory)
        writeAtomically(journalFile) { out -> ImportJournalCodec.encodeTo(journal, out) }
    }

    fun loadJournal(): ImportJournal? {
        if (!journalFile.isFile) return null
        return runCatching {
            val text = journalFile.readText(Charsets.UTF_8)
            ImportJournalCodec.decode(text)
        }.getOrNull()
    }

    fun loadActiveJournal(now: Instant): ImportJournal? {
        val journal = loadJournal() ?: return null
        if (journal.isExpired(now)) {
            clearJournal()
            return null
        }
        return journal
    }

    fun clearJournal() {
        runCatching { journalFile.delete() }
    }

    /** Diario dell'import precedente messo da parte durante un nuovo import (S-71s4). */
    val parkedJournalFile: File get() = File(baseDirectory, "journal-parked.json")

    /**
     * S-71s4: prima della transazione di un nuovo import il diario precedente si mette da parte. Se l'app viene chiusa
     * tra la transazione e la scrittura del nuovo diario, non resta un diario che descrive un altro stato (annullare un
     * vecchio «Sostituisci» cancellerebbe l'import appena fatto): si perde solo l'Annulla.
     */
    fun parkJournal() {
        runCatching { parkedJournalFile.delete() }
        if (journalFile.isFile) runCatching { journalFile.renameTo(parkedJournalFile) }
    }

    /** Transazione fallita, nulla è cambiato: il diario precedente torna valido. */
    fun restoreParkedJournal() {
        if (parkedJournalFile.isFile && !journalFile.exists()) runCatching { parkedJournalFile.renameTo(journalFile) }
    }

    /** Transazione riuscita: il diario precedente non descrive più lo stato attuale. */
    fun discardParkedJournal() {
        runCatching { parkedJournalFile.delete() }
    }

    // MARK: Helpers

    private data class BackupEntry(
        val file: File,
        val fileName: String,
        val timestampMillis: Long,
    )

    private fun backupEntries(): List<BackupEntry> {
        val files = backupsDirectory.listFiles() ?: return emptyList()
        return files.mapNotNull { file ->
            val name = file.name
            if (!file.isFile || name.startsWith(".") || !name.startsWith("backup-") || !name.endsWith(".json")) {
                return@mapNotNull null
            }
            val timestamp = parseBackupTimestampMillis(name) ?: file.lastModified()
            BackupEntry(file = file, fileName = name, timestampMillis = timestamp)
        }.sortedWith(
            compareByDescending<BackupEntry> { it.timestampMillis }.thenByDescending { it.fileName },
        )
    }

    private fun ensurePrivateDirectory(dir: File) {
        if (dir.isDirectory) return
        if (!dir.mkdirs() && !dir.isDirectory) {
            throw ImportApplyError.BackupWriteFailed
        }
    }

    /**
     * Scrive su un file temporaneo nella stessa cartella e poi lo rinomina sopra [destination] (atomico).
     * Il file temporaneo viene tolto in ogni caso di fallimento, anche per un errore grave (es. memoria esaurita),
     * che però non viene catturato né trasformato: arriva intatto a chi ha chiamato.
     */
    private fun writeAtomically(destination: File, write: (Writer) -> Unit) {
        val parent = destination.parentFile ?: throw ImportApplyError.BackupWriteFailed
        val temp = File(parent, ".tmp-${UUID.randomUUID()}.part")
        var moved = false
        try {
            FileOutputStream(temp).use { fos ->
                val writer = OutputStreamWriter(fos, Charsets.UTF_8).buffered(WRITE_BUFFER_CHARS)
                write(writer)
                writer.flush()
                fos.fd.sync()
            }
            try {
                Files.move(
                    temp.toPath(),
                    destination.toPath(),
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: AtomicMoveNotSupportedException) {
                Files.move(
                    temp.toPath(),
                    destination.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                )
            }
            moved = true
        } catch (e: ImportApplyError) {
            throw e
        } catch (e: IOException) {
            throw mapWriteError(e)
        } catch (_: Exception) {
            throw ImportApplyError.BackupWriteFailed
        } finally {
            if (!moved) {
                try {
                    temp.delete()
                } catch (_: SecurityException) {
                    // Il file temporaneo resta nascosto (`.tmp-…`): non è un backup e non viene mai letto.
                }
            }
        }
    }

    private fun mapWriteError(error: IOException): ImportApplyError {
        val msg = error.message?.lowercase().orEmpty()
        if (msg.contains("no space") || msg.contains("enospc") || msg.contains("not enough space") || msg.contains("disk full")) {
            return ImportApplyError.InsufficientDiskSpace
        }
        return ImportApplyError.BackupWriteFailed
    }

    companion object {
        private const val WRITE_BUFFER_CHARS = 64 * 1024

        internal fun parseBackupTimestampMillis(fileName: String): Long? {
            if (!fileName.startsWith("backup-") || !fileName.endsWith(".json")) return null
            val body = fileName.removePrefix("backup-").removeSuffix(".json")
            val millisToken = body.substringBefore('-', body)
            return millisToken.toLongOrNull()
        }

        fun defaultAvailableDiskSpace(dir: File): Long? {
            var probe: File? = dir
            while (probe != null && !probe.exists()) {
                probe = probe.parentFile
            }
            val usable = probe?.usableSpace ?: return null
            return usable.takeIf { it >= 0L }
        }
    }
}
