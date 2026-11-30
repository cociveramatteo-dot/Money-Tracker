package com.bucktrail.android.domain.importer

import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import java.math.BigDecimal
import java.time.Duration
import java.time.Instant
import java.util.UUID

// Traduzione 1:1 di MoneyTracker/Export/Import/ImportTypes.swift (solo i tipi usati da lettore e pianificatore, S-71e1).
// Importi sempre BigDecimal (mai Double); confronti con compareTo. Id come UUID, testo sempre in maiuscolo (`uuidString`).

/** Limiti e costanti (§5, §9). */
object ImportLimits {
    const val MAX_FILE_BYTES: Int = 50 * 1024 * 1024
    const val MAX_TOTAL_ROWS: Int = 50_000
    /** S-88c: tetto separato per le righe delle spese divise (divisioni + incassi insieme). */
    const val MAX_SPLIT_ROWS: Int = 50_000
    val MAX_AMOUNT: BigDecimal = BigDecimal("1000000000")
    const val MAX_NAME_LENGTH: Int = 200
    const val MAX_NOTES_LENGTH: Int = 2_000
    const val MAX_JSON_DEPTH: Int = 64
    const val MIN_YEAR: Int = 1970
    const val MAX_YEAR: Int = 2100
    const val CURRENT_FORMAT_VERSION: Int = 2
    val TRANSFER_RECOMPOSITION_WINDOW: Duration = Duration.ofSeconds(5)

    /** S-71s4: l'app salva in centesimi, quindi un importo positivo che arrotonda a 0,00 non è valido. */
    val MIN_POSITIVE_AMOUNT: BigDecimal = BigDecimal("0.005")

    /** Arrotonda ai centesimi (HALF_UP = metà lontano da zero, come `NSDecimalRound(.plain)` su iOS). */
    fun roundedToCents(value: BigDecimal): BigDecimal = value.setScale(2, java.math.RoundingMode.HALF_UP)

    /** 1970-01-01T00:00:00Z */
    val MIN_DATE: Instant = Instant.ofEpochSecond(0)

    /** 2100-12-31T23:59:59Z */
    val MAX_DATE: Instant = Instant.ofEpochSecond(4_133_980_799)

    val VALID_ACCOUNT_TYPES: Set<String> = setOf("Contanti", "Carta", "Conto Bancario", "Risparmio", "Investimento")
    val VALID_TRANSACTION_TYPES: Set<String> = setOf("Uscita", "Entrata")
    val VALID_FREQUENCIES: Set<String> = setOf("settimanale", "mensile", "annuale")
}

/** Testo dell'id come su iOS (`UUID.uuidString`): maiuscolo. */
val UUID.uuidString: String get() = toString().uppercase()

enum class ImportFormat { BACKUP_V2, LEGACY_V1, CSV }

/** Errori del lettore: il file intero è rifiutato e nulla cambia. */
sealed class ImportReadError : Exception() {
    data class FileTooLarge(val bytes: Int, val limit: Int) : ImportReadError()
    data class TooManyRows(val rows: Int, val limit: Int) : ImportReadError()
    data object EmptyFile : ImportReadError()
    data object UnreadableEncoding : ImportReadError()
    data object MalformedJson : ImportReadError()
    data class UnsupportedFutureVersion(val version: Long) : ImportReadError()
    data object UnrecognizedFormat : ImportReadError()
}

sealed class ImportPlanError : Exception() {
    /** I2: il CSV Bucktrail consente solo la modalità «Aggiungi». */
    data object ReplaceNotSupportedForCsv : ImportPlanError()
}

sealed class ImportWarning {
    data object LegacyFormatIncomplete : ImportWarning()
    data class UnknownFutureFeaturesPresent(val keys: List<String>) : ImportWarning()
    data object AttachmentsNotIncluded : ImportWarning()
    data class DifferentAccount(val fileEmail: String, val currentEmail: String?) : ImportWarning()
    data class DifferentCurrency(val fileCurrency: String, val currentCurrency: String) : ImportWarning()
    data class AmbiguousAccountName(val name: String) : ImportWarning()
    data class OrphanTransferLeg(val transactionId: UUID, val name: String) : ImportWarning()

    /** S-88: spese divise del file non importate (spesa assente, già divisa nell'app, o collegata a un'altra spesa). */
    data class SplitsSkipped(val count: Int) : ImportWarning()

    /** S-88: incassi del file non importati (divisione o movimento di rimborso assenti). */
    data class SplitPaymentsSkipped(val count: Int) : ImportWarning()

    /** S-88: «Sostituisci» rimuove le spese divise dell'app che non sono nel file. */
    data class SplitsWillBeRemoved(val count: Int) : ImportWarning()
}

data class ImportInvalidRow(val entity: EntityKind, val index: Int, val reason: Reason) {
    enum class EntityKind { ACCOUNT, CATEGORY, TRANSACTION, RECURRING_RULE, BUDGET, GOAL, SPLIT, SPLIT_PAYMENT }

    enum class Reason {
        INVALID_ID, DUPLICATE_ID_IN_FILE, MISSING_NAME, INVALID_AMOUNT, INVALID_DATE, INVALID_TYPE,
        INVALID_ACCOUNT_TYPE, INVALID_FREQUENCY, INVALID_MONTH_OR_YEAR, INVALID_FIELDS,
    }
}

// Istantanee pure (file e app). Gli importi conservano la scala del file: per confrontarli usare compareTo.

data class ImportAccountSnapshot(
    val id: UUID,
    val hasExplicitId: Boolean = true,
    val name: String,
    val type: String,
    val initialBalance: BigDecimal,
    val colorHex: String = "000000",
    val isArchived: Boolean = false,
    val isExcludedFromTotal: Boolean = false,
    val sortOrder: Int = 0,
    val createdAt: Instant,
)

data class ImportCategorySnapshot(
    val id: UUID,
    val hasExplicitId: Boolean = true,
    val name: String,
    val icon: String,
    val isDefault: Boolean = false,
    val sortOrder: Int = 0,
    val createdAt: Instant,
)

data class ImportTransactionSnapshot(
    val id: UUID,
    val hasExplicitId: Boolean = true,
    val name: String,
    val amount: BigDecimal,
    val type: String,
    val category: String = "Altro",
    val categoryIcon: String = "circle.dotted",
    val date: Instant,
    val isDone: Boolean = true,
    val isFixed: Boolean = false,
    val isTransfer: Boolean = false,
    val transferGroupId: String = "",
    val notes: String = "",
    val recurringFrequency: String = "",
    val templateId: String = "",
    val accountId: UUID? = null,
    val accountName: String? = null,
    val createdAt: Instant,
)

data class ImportRecurringRuleSnapshot(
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
)

data class ImportBudgetSnapshot(
    val id: UUID,
    val category: String,
    val categoryIcon: String,
    val monthlyLimit: BigDecimal,
    val month: Int,
    val year: Int,
    val accountId: UUID?,
    val accountName: String?,
    val createdAt: Instant,
)

data class ImportGoalSnapshot(
    val id: UUID,
    val name: String,
    val emoji: String,
    val targetAmount: BigDecimal,
    val currentAmount: BigDecimal,
    val deadline: Instant?,
    val isCompleted: Boolean,
    val createdAt: Instant,
)

/** File letto e validato (nessun accesso a Room). */
data class ImportFile(
    val format: ImportFormat,
    val formatVersion: Int?,
    val platform: String?,
    val exportedAt: Instant?,
    val userEmail: String?,
    val currencyCode: String?,
    val accounts: List<ImportAccountSnapshot>,
    val categories: List<ImportCategorySnapshot>,
    val transactions: List<ImportTransactionSnapshot>,
    val recurringRules: List<ImportRecurringRuleSnapshot>,
    val budgets: List<ImportBudgetSnapshot>,
    val goals: List<ImportGoalSnapshot>,
    val invalidRows: List<ImportInvalidRow>,
    val warnings: List<ImportWarning>,
    /** S-88: spese divise e incassi del backup v2 (vuoti se il file non ha le chiavi `splits`/`splitPayments`). */
    val splits: List<SplitSnapshot> = emptyList(),
    val splitPayments: List<SplitPaymentSnapshot> = emptyList(),
)

/** Istantanea dei dati dell'app, costruita da chi chiama (l'applicatore la legge da Room). */
data class ImportAppSnapshot(
    val accounts: List<ImportAccountSnapshot> = emptyList(),
    val categories: List<ImportCategorySnapshot> = emptyList(),
    val transactions: List<ImportTransactionSnapshot> = emptyList(),
    val recurringRules: List<ImportRecurringRuleSnapshot> = emptyList(),
    val budgets: List<ImportBudgetSnapshot> = emptyList(),
    val goals: List<ImportGoalSnapshot> = emptyList(),
    val userEmail: String? = null,
    val currencyCode: String = "EUR",
    /** S-88: spese divise e incassi dell'app (stesso significato di iOS `ImportAppSnapshot.splits`). */
    val splits: List<SplitSnapshot> = emptyList(),
    val splitPayments: List<SplitPaymentSnapshot> = emptyList(),
    /** S-88: false se l'archivio non ha le spese divise (le divisioni del file si saltano). */
    val supportsSplits: Boolean = true,
) {
    val isEmpty: Boolean
        get() = accounts.isEmpty() && transactions.isEmpty() && recurringRules.isEmpty() && budgets.isEmpty() && goals.isEmpty()
}

enum class ImportMode { ADD, REPLACE }

enum class ImportConflictResolution { KEEP_APP, USE_FILE }

sealed class ImportAccountMappingTarget {
    data class Existing(val accountId: UUID) : ImportAccountMappingTarget()
    data object CreateNew : ImportAccountMappingTarget()
}

data class ImportOptions(
    val mode: ImportMode = ImportMode.ADD,
    val conflictResolution: ImportConflictResolution = ImportConflictResolution.KEEP_APP,
    val importPossibleDuplicates: Boolean = false,
    val accountMappingOverrides: Map<UUID, ImportAccountMappingTarget> = emptyMap(),
    val fallbackAccountId: UUID? = null,
    val fallbackAccountName: String? = null,
    /** Solo per l'Annulla di un Sostituisci (I8): i movimenti senza conto nel backup restano senza conto
     *  invece di finire sul conto di ripiego, così il ripristino è esatto. L'import normale lo lascia `false`. */
    val preservesMissingTransactionAccounts: Boolean = false,
)

data class ImportAccountMapping(
    val fileAccountId: UUID,
    val fileAccountName: String,
    val targetAccountId: UUID,
    val createsNewAccount: Boolean,
)

data class ImportEntityCounts(
    val accounts: Int = 0,
    val categories: Int = 0,
    val transactions: Int = 0,
    val recurringRules: Int = 0,
    val budgets: Int = 0,
    val goals: Int = 0,
    /** S-88: spese divise e incassi (assenti nei diari scritti prima: si leggono come 0). */
    val splits: Int = 0,
    val splitPayments: Int = 0,
) {
    val total: Int get() = accounts + categories + transactions + recurringRules + budgets + goals + splits + splitPayments
}

data class ImportPlan(
    val mode: ImportMode,
    val format: ImportFormat,
    val isAppEmpty: Boolean,
    val accountMappings: List<ImportAccountMapping>,
    val fallbackAccountId: UUID?,
    val accountsToCreate: List<ImportAccountSnapshot>,
    val accountsToUpdate: List<ImportAccountSnapshot>,
    val accountsToDelete: List<UUID>,
    val categoriesToCreate: List<ImportCategorySnapshot>,
    val categoriesToUpdate: List<ImportCategorySnapshot>,
    val categoriesToDelete: List<UUID>,
    val transactionsToCreate: List<ImportTransactionSnapshot>,
    val transactionsToUpdate: List<ImportTransactionSnapshot>,
    val transactionsToDelete: List<UUID>,
    val recurringRulesToCreate: List<ImportRecurringRuleSnapshot>,
    val recurringRulesToUpdate: List<ImportRecurringRuleSnapshot>,
    val recurringRulesToDelete: List<UUID>,
    val budgetsToCreate: List<ImportBudgetSnapshot>,
    val budgetsToUpdate: List<ImportBudgetSnapshot>,
    val budgetsToDelete: List<UUID>,
    val goalsToCreate: List<ImportGoalSnapshot>,
    val goalsToUpdate: List<ImportGoalSnapshot>,
    val goalsToDelete: List<UUID>,
    val alreadyPresent: ImportEntityCounts,
    val possibleDuplicates: ImportEntityCounts,
    val conflictsKeptApp: ImportEntityCounts,
    val invalidRows: List<ImportInvalidRow>,
    val warnings: List<ImportWarning>,
    // S-88: spese divise e incassi. Gli incassi non si aggiornano mai (immutabili): solo creati o eliminati.
    val splitsToCreate: List<SplitSnapshot> = emptyList(),
    val splitsToUpdate: List<SplitSnapshot> = emptyList(),
    val splitsToDelete: List<UUID> = emptyList(),
    val splitPaymentsToCreate: List<SplitPaymentSnapshot> = emptyList(),
    val splitPaymentsToDelete: List<UUID> = emptyList(),
) {
    val totalToCreate: Int
        get() = accountsToCreate.size + categoriesToCreate.size + transactionsToCreate.size +
            recurringRulesToCreate.size + budgetsToCreate.size + goalsToCreate.size +
            splitsToCreate.size + splitPaymentsToCreate.size

    val totalToUpdate: Int
        get() = accountsToUpdate.size + categoriesToUpdate.size + transactionsToUpdate.size +
            recurringRulesToUpdate.size + budgetsToUpdate.size + goalsToUpdate.size + splitsToUpdate.size

    val totalToDelete: Int
        get() = accountsToDelete.size + categoriesToDelete.size + transactionsToDelete.size +
            recurringRulesToDelete.size + budgetsToDelete.size + goalsToDelete.size +
            splitsToDelete.size + splitPaymentsToDelete.size

    val hasAnyChanges: Boolean get() = totalToCreate > 0 || totalToUpdate > 0 || totalToDelete > 0
}
