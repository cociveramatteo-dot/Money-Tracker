package com.bucktrail.android.data.importer

import com.bucktrail.android.domain.SplitLimits
import com.bucktrail.android.domain.SplitParticipantCodec
import com.bucktrail.android.domain.SplitParticipantSnapshot
import com.bucktrail.android.domain.SplitPaymentSnapshot
import com.bucktrail.android.domain.SplitSnapshot
import com.bucktrail.android.domain.importer.ImportAccountSnapshot
import com.bucktrail.android.domain.importer.ImportBudgetSnapshot
import com.bucktrail.android.domain.importer.ImportCategorySnapshot
import com.bucktrail.android.domain.importer.ImportDefaultCategories
import com.bucktrail.android.domain.importer.ImportDeterministicUuid
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportFormat
import com.bucktrail.android.domain.importer.ImportGoalSnapshot
import com.bucktrail.android.domain.importer.ImportInvalidRow
import com.bucktrail.android.domain.importer.ImportInvalidRow.EntityKind
import com.bucktrail.android.domain.importer.ImportInvalidRow.Reason
import com.bucktrail.android.domain.importer.ImportLimits
import com.bucktrail.android.domain.importer.ImportReadError
import com.bucktrail.android.domain.importer.ImportRecurringRuleSnapshot
import com.bucktrail.android.domain.importer.ImportTextNormalizer
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.domain.importer.ImportWarning
import com.bucktrail.android.domain.importer.parseUuidOrNull
import com.bucktrail.android.domain.importer.swiftDescription
import com.bucktrail.android.domain.importer.trimSpacesOnly
import com.bucktrail.android.domain.importer.trimSwift
import com.bucktrail.android.domain.importer.uuidString
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.math.BigDecimal
import java.nio.ByteBuffer
import java.nio.CharBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.UUID

/**
 * Lettore puro dell'import (§4, §5, §8, §9): riconosce backup v2, export v1 e CSV Bucktrail nelle 7 lingue,
 * valida riga per riga (le righe non valide sono scartate e contate). Traduzione 1:1 di `ImportReader` iOS.
 * Nessun accesso a Room; nessun dato del file nei log.
 */
object ImportReader {
    private val knownRootKeys = setOf(
        "formatVersion", "app", "platform", "exportedAt", "userEmail", "currencyCode",
        "accounts", "categories", "transactions", "recurringRules", "budgets", "goals",
        "splits", "splitPayments",
    )

    // S-88: spese divise (backup v2, chiavi opzionali `splits`/`splitPayments`).
    private val collectionKeys = listOf(
        "accounts", "categories", "transactions", "recurringRules", "budgets", "goals", "splits", "splitPayments",
    )
    private val attachmentFeatureKeys = setOf("attachments", "archiveItems")

    /** Nome canonico italiano della categoria predefinita -> icona. */
    val defaultCategoryIcons: Map<String, String> get() = ImportDefaultCategories.icons

    /** Legge e valida fuori dal main thread (§5). */
    suspend fun readAsync(
        data: ByteArray,
        zone: ZoneId = ZoneId.systemDefault(),
        maxBytes: Int = ImportLimits.MAX_FILE_BYTES,
        enforceRowLimits: Boolean = true,
    ): ImportFile = withContext(Dispatchers.Default) { read(data, zone, maxBytes, enforceRowLimits) }

    /** Lettore sincrono: riconosce il formato e valida riga per riga. */
    /**
     * [maxBytes] ed [enforceRowLimits]: limiti dei file scelti dall'utente; l'Annulla li toglie per il backup automatico,
     * scritto dall'app stessa (un Sostituisci su 50.000 movimenti produce 50.001 righe: senza questo l'Annulla falliva).
     */
    fun read(
        data: ByteArray,
        zone: ZoneId = ZoneId.systemDefault(),
        maxBytes: Int = ImportLimits.MAX_FILE_BYTES,
        enforceRowLimits: Boolean = true,
    ): ImportFile {
        if (data.size > maxBytes) {
            throw ImportReadError.FileTooLarge(data.size, maxBytes)
        }
        if (data.isEmpty()) throw ImportReadError.EmptyFile

        val hasBom = data.size >= 3 && data[0] == 0xEF.toByte() && data[1] == 0xBB.toByte() && data[2] == 0xBF.toByte()
        val clean = if (hasBom) data.copyOfRange(3, data.size) else data
        // S-71s2: UTF-8 controllato a blocchi; il testo intero si crea solo per il CSV (il JSON si legge dai byte),
        // così un backup grande nell'Annulla non occupa in memoria anche due copie del testo.
        val first = firstNonWhitespaceUtf8(clean) ?: throw ImportReadError.EmptyFile
        return if (first == '{' || first == '[') {
            val root = ExactJsonParser.parse(clean).objectValue ?: throw ImportReadError.UnrecognizedFormat
            readJson(root, enforceRowLimits)
        } else {
            val text = decodeUtf8(clean) ?: throw ImportReadError.UnreadableEncoding
            readCsv(text, zone)
        }
    }

    /**
     * Primo carattere non spazio (stesso criterio di [trimSwift]) o null se il testo è vuoto o solo spazi.
     * Controlla tutto il file come UTF-8 valido senza tenerlo in memoria come testo.
     */
    private fun firstNonWhitespaceUtf8(bytes: ByteArray): Char? {
        val decoder = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        val input = ByteBuffer.wrap(bytes)
        val chunk = CharBuffer.allocate(UTF8_SCAN_CHUNK_CHARS)
        var first: Char? = null
        fun takeFirst() {
            chunk.flip()
            while (first == null && chunk.hasRemaining()) {
                val ch = chunk.get()
                if (!ch.isWhitespace()) first = ch
            }
            chunk.clear()
        }
        while (true) {
            val result = decoder.decode(input, chunk, true)
            if (result.isError) throw ImportReadError.UnreadableEncoding
            takeFirst()
            if (result.isUnderflow) break
        }
        if (decoder.flush(chunk).isError) throw ImportReadError.UnreadableEncoding
        takeFirst()
        return first
    }

    private const val UTF8_SCAN_CHUNK_CHARS = 64 * 1024

    private fun decodeUtf8(bytes: ByteArray): String? = try {
        Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
            .decode(ByteBuffer.wrap(bytes))
            .toString()
    } catch (_: CharacterCodingException) {
        null
    }

    // region JSON v2 e v1

    private fun readJson(root: Map<String, ExactJsonValue>, enforceRowLimits: Boolean = true): ImportFile {
        val format: ImportFormat
        val formatVersion: Int?
        val versionValue = root["formatVersion"]
        if (versionValue != null && !versionValue.isNull) {
            val v = versionValue.intValue ?: throw ImportReadError.UnrecognizedFormat
            when {
                v > ImportLimits.CURRENT_FORMAT_VERSION -> throw ImportReadError.UnsupportedFutureVersion(v)
                v == ImportLimits.CURRENT_FORMAT_VERSION.toLong() -> { format = ImportFormat.BACKUP_V2; formatVersion = v.toInt() }
                v == 1L -> { format = ImportFormat.LEGACY_V1; formatVersion = 1 }
                else -> throw ImportReadError.UnrecognizedFormat
            }
        } else {
            // §5: JSON con exportedAt + transactions senza formatVersion -> v1
            if (root["exportedAt"] == null || root["transactions"] == null) throw ImportReadError.UnrecognizedFormat
            format = ImportFormat.LEGACY_V1
            formatVersion = null
        }

        // Una collezione nota presente ma né null né array: file malformato.
        for (key in collectionKeys) {
            val v = root[key]
            if (v != null && !v.isNull && v.arrayValue == null) throw ImportReadError.MalformedJson
        }
        val raw = collectionKeys.associateWith { root[it]?.arrayValue ?: emptyList() }
        // S-88c: le spese divise hanno un tetto loro, così non tolgono posto ai movimenti.
        val splitKeys = setOf("splits", "splitPayments")
        val totalRows = raw.filterKeys { it !in splitKeys }.values.sumOf { it.size }
        if (enforceRowLimits && totalRows > ImportLimits.MAX_TOTAL_ROWS) throw ImportReadError.TooManyRows(totalRows, ImportLimits.MAX_TOTAL_ROWS)
        val splitRows = raw.filterKeys { it in splitKeys }.values.sumOf { it.size }
        if (enforceRowLimits && splitRows > ImportLimits.MAX_SPLIT_ROWS) throw ImportReadError.TooManyRows(splitRows, ImportLimits.MAX_SPLIT_ROWS)

        val warnings = mutableListOf<ImportWarning>()
        if (format == ImportFormat.LEGACY_V1) warnings += ImportWarning.LegacyFormatIncomplete

        // Funzioni future e allegati (casi 29 e 30)
        val unknownKeys = root.keys.filter { it !in knownRootKeys && root[it]?.isNonEmptyCollection == true }.sorted()
        if (unknownKeys.isNotEmpty()) {
            warnings += ImportWarning.UnknownFutureFeaturesPresent(unknownKeys)
            if (unknownKeys.any { it in attachmentFeatureKeys }) warnings += ImportWarning.AttachmentsNotIncluded
        }

        val exportedAt = root["exportedAt"]?.let(::parseIsoDate)
        val fallback = exportedAt ?: ImportLimits.MIN_DATE
        val userEmail = root["userEmail"]?.stringValue?.trimSwift()
        val currencyCode = root["currencyCode"]?.stringValue?.trimSwift()
        val platform = root["platform"]?.stringValue?.trimSwift()

        val invalidRows = mutableListOf<ImportInvalidRow>()
        fun <T> parseAll(key: String, kind: EntityKind, parse: (ExactJsonValue, Int, MutableSet<UUID>) -> T): List<T> {
            val seen = HashSet<UUID>()
            val out = ArrayList<T>()
            raw.getValue(key).forEachIndexed { i, item ->
                try {
                    out += parse(item, i, seen)
                } catch (e: InvalidRow) {
                    invalidRows += ImportInvalidRow(kind, i, e.reason)
                }
            }
            return out
        }

        val accounts = parseAll("accounts", EntityKind.ACCOUNT) { v, i, s -> parseAccount(v, i, fallback, s) }
        val categories = parseAll("categories", EntityKind.CATEGORY) { v, i, s -> parseCategory(v, i, fallback, s) }
        val transactions = parseAll("transactions", EntityKind.TRANSACTION) { v, _, s -> parseTransaction(v, fallback, s) }
        val rules = parseAll("recurringRules", EntityKind.RECURRING_RULE) { v, _, s -> parseRecurringRule(v, fallback, s) }
        val budgets = parseAll("budgets", EntityKind.BUDGET) { v, _, s -> parseBudget(v, fallback, s) }
        val goals = parseAll("goals", EntityKind.GOAL) { v, _, s -> parseGoal(v, fallback, s) }
        // S-88: spese divise e incassi, con le regole che la sync usa per accettare una riga.
        val splits = parseAll("splits", EntityKind.SPLIT) { v, _, s -> parseSplit(v, fallback, s) }
        val splitPayments = parseAll("splitPayments", EntityKind.SPLIT_PAYMENT) { v, _, s -> parseSplitPayment(v, fallback, s) }

        return ImportFile(
            format = format,
            formatVersion = formatVersion,
            platform = platform?.ifEmpty { null },
            exportedAt = exportedAt,
            userEmail = userEmail?.ifEmpty { null },
            currencyCode = currencyCode?.ifEmpty { null },
            accounts = accounts,
            categories = categories,
            transactions = transactions,
            recurringRules = rules,
            budgets = budgets,
            goals = goals,
            invalidRows = invalidRows,
            warnings = warnings,
            splits = splits,
            splitPayments = splitPayments,
        )
    }

    // endregion

    // region Parser delle entità JSON

    /** Riga scartata: eccezione leggera (senza stack) usata solo dentro il lettore. */
    private class InvalidRow(val reason: Reason) : Exception(null, null, false, false)

    private fun fail(reason: Reason): Nothing = throw InvalidRow(reason)

    private fun objectOf(value: ExactJsonValue): Map<String, ExactJsonValue> = value.objectValue ?: fail(Reason.INVALID_FIELDS)

    private fun requiredId(obj: Map<String, ExactJsonValue>, seen: MutableSet<UUID>): UUID {
        val id = obj["id"]?.stringValue?.let { parseUuidOrNull(it.trimSpacesOnly()) } ?: fail(Reason.INVALID_ID)
        if (!seen.add(id)) fail(Reason.DUPLICATE_ID_IN_FILE)
        return id
    }

    private fun requiredName(obj: Map<String, ExactJsonValue>, key: String = "name"): String {
        val rawName = obj[key]?.stringValue ?: fail(Reason.MISSING_NAME)
        val name = ImportTextNormalizer.truncate(rawName.trimSwift(), ImportLimits.MAX_NAME_LENGTH)
        if (name.isEmpty()) fail(Reason.MISSING_NAME)
        return name
    }

    private fun positiveAmount(obj: Map<String, ExactJsonValue>, key: String): BigDecimal {
        val amount = parseDecimal(obj[key]) ?: fail(Reason.INVALID_AMOUNT)
        if (amount < ImportLimits.MIN_POSITIVE_AMOUNT || amount > ImportLimits.MAX_AMOUNT) fail(Reason.INVALID_AMOUNT)
        return amount
    }

    /** Data facoltativa: assente o null -> `fallback`; presente ma non valida -> riga non valida. */
    private fun optionalDate(obj: Map<String, ExactJsonValue>, key: String): Instant? {
        val value = obj[key]
        if (value == null || value.isNull) return null
        return parseIsoDate(value) ?: fail(Reason.INVALID_DATE)
    }

    private fun requiredDate(obj: Map<String, ExactJsonValue>, key: String): Instant =
        obj[key]?.let(::parseIsoDate) ?: fail(Reason.INVALID_DATE)

    /** `accountId` facoltativo: null o vuoto -> null; non stringa o non UUID -> riga non valida. */
    private fun optionalAccountId(obj: Map<String, ExactJsonValue>): UUID? {
        val value = obj["accountId"]
        if (value == null || value.isNull) return null
        val text = (value.stringValue ?: fail(Reason.INVALID_ID)).trimSwift()
        if (text.isEmpty()) return null
        return parseUuidOrNull(text) ?: fail(Reason.INVALID_ID)
    }

    private fun optionalAccountName(obj: Map<String, ExactJsonValue>): String? {
        val trimmed = obj["accountName"]?.stringValue?.trimSwift() ?: return null
        return if (trimmed.isEmpty()) null else ImportTextNormalizer.truncate(trimmed, ImportLimits.MAX_NAME_LENGTH)
    }

    private fun categoryOf(obj: Map<String, ExactJsonValue>): String {
        val rawCat = obj["category"]?.stringValue?.trimSwift() ?: ""
        return if (rawCat.isEmpty()) "Altro" else ImportTextNormalizer.truncate(rawCat, ImportLimits.MAX_NAME_LENGTH)
    }

    private fun iconOf(obj: Map<String, ExactJsonValue>, key: String, categoryName: String): String {
        val rawIcon = obj[key]?.stringValue?.trimSwift() ?: ""
        return if (rawIcon.isEmpty()) defaultCategoryIcons[categoryName] ?: "circle.dotted" else ImportTextNormalizer.truncate(rawIcon, 64)
    }

    private fun notesOf(obj: Map<String, ExactJsonValue>): String =
        ImportTextNormalizer.truncate(obj["notes"]?.stringValue ?: "", ImportLimits.MAX_NOTES_LENGTH)

    /** Id facoltativo testuale (gruppo del trasferimento, regola): vuoto -> "", altrimenti UUID maiuscolo. */
    private fun optionalUuidText(obj: Map<String, ExactJsonValue>, key: String): String {
        val raw = obj[key]?.stringValue?.trimSwift() ?: ""
        if (raw.isEmpty()) return ""
        return parseUuidOrNull(raw)?.uuidString ?: fail(Reason.INVALID_ID)
    }

    private fun sortOrderOf(obj: Map<String, ExactJsonValue>, index: Int): Int =
        obj["sortOrder"]?.intValue?.takeIf { it in Int.MIN_VALUE.toLong()..Int.MAX_VALUE.toLong() }?.toInt() ?: index

    private fun parseAccount(value: ExactJsonValue, index: Int, fallback: Instant, seen: MutableSet<UUID>): ImportAccountSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val name = requiredName(obj)
        val type = obj["type"]?.stringValue?.takeIf { it in ImportLimits.VALID_ACCOUNT_TYPES } ?: fail(Reason.INVALID_ACCOUNT_TYPE)
        val initialBalance = parseDecimal(obj["initialBalance"]) ?: fail(Reason.INVALID_AMOUNT)
        if (initialBalance < ImportLimits.MAX_AMOUNT.negate() || initialBalance > ImportLimits.MAX_AMOUNT) fail(Reason.INVALID_AMOUNT)
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        val colorHex = ImportTextNormalizer.truncate(obj["colorHex"]?.stringValue?.trimSwift() ?: "000000", 16)
        return ImportAccountSnapshot(
            id = id,
            hasExplicitId = true,
            name = name,
            type = type,
            initialBalance = initialBalance,
            colorHex = colorHex.ifEmpty { "000000" },
            isArchived = obj["isArchived"]?.boolValue ?: false,
            isExcludedFromTotal = obj["isExcludedFromTotal"]?.boolValue ?: false,
            sortOrder = sortOrderOf(obj, index),
            createdAt = createdAt,
        )
    }

    private fun parseCategory(value: ExactJsonValue, index: Int, fallback: Instant, seen: MutableSet<UUID>): ImportCategorySnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val name = requiredName(obj)
        val icon = iconOf(obj, "icon", name)
        val isDefault = obj["isDefault"]?.boolValue ?: false
        val sortOrder = sortOrderOf(obj, index)
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        return ImportCategorySnapshot(id, true, name, icon, isDefault, sortOrder, createdAt)
    }

    private fun parseTransaction(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): ImportTransactionSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val name = requiredName(obj)
        val amount = positiveAmount(obj, "amount")
        val type = obj["type"]?.stringValue?.takeIf { it in ImportLimits.VALID_TRANSACTION_TYPES } ?: fail(Reason.INVALID_TYPE)
        val date = requiredDate(obj, "date")
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        val category = categoryOf(obj)
        val categoryIcon = iconOf(obj, "categoryIcon", category)
        val notes = notesOf(obj)
        val isDone = obj["isDone"]?.boolValue ?: true
        val isFixed = obj["isFixed"]?.boolValue ?: false
        val isTransfer = obj["isTransfer"]?.boolValue ?: false
        val transferGroupId = optionalUuidText(obj, "transferGroupId")
        val recurringFrequency = obj["recurringFrequency"]?.stringValue?.trimSwift() ?: ""
        if (recurringFrequency.isNotEmpty() && recurringFrequency !in ImportLimits.VALID_FREQUENCIES) fail(Reason.INVALID_FREQUENCY)
        val templateId = optionalUuidText(obj, "templateId")
        val accountId = optionalAccountId(obj)
        return ImportTransactionSnapshot(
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
            accountName = optionalAccountName(obj),
            createdAt = createdAt,
        )
    }

    private fun parseRecurringRule(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): ImportRecurringRuleSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val name = requiredName(obj)
        val amount = positiveAmount(obj, "amount")
        val type = obj["type"]?.stringValue?.takeIf { it in ImportLimits.VALID_TRANSACTION_TYPES } ?: fail(Reason.INVALID_TYPE)
        val frequency = obj["frequency"]?.stringValue?.takeIf { it in ImportLimits.VALID_FREQUENCIES } ?: fail(Reason.INVALID_FREQUENCY)
        val startDate = requiredDate(obj, "startDate")
        val endDate = optionalDate(obj, "endDate")
        val materializedThrough = optionalDate(obj, "materializedThrough")
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        val accountId = optionalAccountId(obj)
        val category = categoryOf(obj)
        return ImportRecurringRuleSnapshot(
            id = id,
            name = name,
            type = type,
            category = category,
            categoryIcon = iconOf(obj, "categoryIcon", category),
            notes = notesOf(obj),
            amount = amount,
            isFixed = obj["isFixed"]?.boolValue ?: false,
            accountId = accountId,
            frequency = frequency,
            startDate = startDate,
            endDate = endDate,
            exceptionsJSON = obj["exceptionsJSON"]?.stringValue ?: "{}",
            materializedThrough = materializedThrough,
            createdAt = createdAt,
        )
    }

    private fun parseBudget(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): ImportBudgetSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val category = requiredName(obj, "category")
        val monthlyLimit = positiveAmount(obj, "monthlyLimit")
        val month = obj["month"]?.intValue?.takeIf { it in 1L..12L }
        val year = obj["year"]?.intValue?.takeIf { it in ImportLimits.MIN_YEAR.toLong()..ImportLimits.MAX_YEAR.toLong() }
        if (month == null || year == null) fail(Reason.INVALID_MONTH_OR_YEAR)
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        val accountId = optionalAccountId(obj)
        return ImportBudgetSnapshot(
            id = id,
            category = category,
            categoryIcon = iconOf(obj, "categoryIcon", category),
            monthlyLimit = monthlyLimit,
            month = month.toInt(),
            year = year.toInt(),
            accountId = accountId,
            accountName = optionalAccountName(obj),
            createdAt = createdAt,
        )
    }

    private fun parseGoal(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): ImportGoalSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val name = requiredName(obj)
        val targetAmount = positiveAmount(obj, "targetAmount")
        val currentAmount = parseDecimal(obj["currentAmount"]) ?: fail(Reason.INVALID_AMOUNT)
        if (currentAmount.signum() < 0 || currentAmount > ImportLimits.MAX_AMOUNT) fail(Reason.INVALID_AMOUNT)
        val deadline = optionalDate(obj, "deadline")
        val createdAt = optionalDate(obj, "createdAt") ?: fallback
        val rawEmoji = obj["emoji"]?.stringValue?.trimSwift() ?: ""
        return ImportGoalSnapshot(
            id = id,
            name = name,
            emoji = if (rawEmoji.isEmpty()) "target" else ImportTextNormalizer.truncate(rawEmoji, 32),
            targetAmount = targetAmount,
            currentAmount = currentAmount,
            deadline = deadline,
            isCompleted = obj["isCompleted"]?.boolValue ?: false,
            createdAt = createdAt,
        )
    }

    // region Spese divise (S-88): controlli di forma e limiti di SplitLimits (partecipanti <= 64 KiB,
    // nomi <= 40 caratteri, importi entro MAX_AMOUNT, almeno 0,000001, al massimo 38 cifre significative)

    private fun uuidField(value: ExactJsonValue?): UUID? = value?.stringValue?.let { parseUuidOrNull(it.trimSpacesOnly()) }

    /** UUID facoltativo: assente o null -> null; presente ma non valido -> riga non valida. */
    private fun optionalUuid(obj: Map<String, ExactJsonValue>, key: String): UUID? {
        val value = obj[key]
        if (value == null || value.isNull) return null
        return uuidField(value) ?: fail(Reason.INVALID_ID)
    }

    private fun parseSplit(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): SplitSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val expenseId = uuidField(obj["expenseTransactionId"]) ?: fail(Reason.INVALID_ID)
        val mode = obj["mode"]?.stringValue
        if (obj["direction"]?.stringValue != SplitLimits.CREDIT_DIRECTION ||
            obj["schemaVersion"]?.intValue != SplitLimits.SUPPORTED_SCHEMA_VERSION.toLong() ||
            (mode != SplitLimits.MODE_EQUAL && mode != SplitLimits.MODE_CUSTOM)
        ) {
            fail(Reason.INVALID_FIELDS)
        }
        val includeMeValue = obj["includeMe"]
        val includeMe = if (includeMeValue == null || includeMeValue.isNull) true else includeMeValue.boolValue ?: fail(Reason.INVALID_FIELDS)

        // Partecipanti leggibili -> codifica SOLO con `SplitParticipantCodec.encode`; JSON grezzo -> copiato così com'è.
        val participantsValue = obj["participants"]
        val participantsJson = if (participantsValue != null && !participantsValue.isNull) {
            SplitParticipantCodec.encode(parseParticipants(participantsValue) ?: fail(Reason.INVALID_FIELDS))
        } else {
            obj["participantsJSON"]?.stringValue ?: fail(Reason.INVALID_FIELDS)
        }
        if (participantsJson.toByteArray(Charsets.UTF_8).size > SplitLimits.MAX_PARTICIPANTS_JSON_BYTES) {
            fail(Reason.INVALID_FIELDS)
        }
        return SplitSnapshot(
            id = id,
            expenseTransactionId = expenseId,
            direction = SplitLimits.CREDIT_DIRECTION,
            schemaVersion = SplitLimits.SUPPORTED_SCHEMA_VERSION,
            mode = mode!!,
            includeMe = includeMe,
            participantsJson = participantsJson,
            archivedAt = optionalDate(obj, "archivedAt"),
            ruleId = optionalUuid(obj, "ruleId"),
            createdAt = optionalDate(obj, "createdAt") ?: fallback,
        )
    }

    private fun parseParticipants(value: ExactJsonValue): List<SplitParticipantSnapshot>? {
        val items = value.arrayValue ?: return null
        if (items.size > SplitLimits.MAX_PARTICIPANTS) return null
        val result = ArrayList<SplitParticipantSnapshot>(items.size)
        for (item in items) {
            val obj = item.objectValue ?: return null
            val id = uuidField(obj["id"]) ?: return null
            val order = obj["order"]?.intValue?.takeIf { it in Int.MIN_VALUE..Int.MAX_VALUE }?.toInt() ?: return null
            val nameValue = obj["name"]
            val name = if (nameValue == null || nameValue.isNull) {
                ""
            } else {
                (nameValue.stringValue ?: return null).take(SplitLimits.MAX_PARTICIPANT_NAME_LENGTH) // come l'editor
            }
            val owedValue = obj["owed"]
            val owed = if (owedValue == null || owedValue.isNull) null else parseSplitAmount(owedValue) ?: return null
            val settledValue = obj["settledAt"]
            val settledAt = if (settledValue == null || settledValue.isNull) null else parseIsoDate(settledValue) ?: return null
            result += SplitParticipantSnapshot(id = id, name = name, owed = owed, settledAt = settledAt, order = order)
        }
        return result
    }

    private fun parseSplitPayment(value: ExactJsonValue, fallback: Instant, seen: MutableSet<UUID>): SplitPaymentSnapshot {
        val obj = objectOf(value)
        val id = requiredId(obj, seen)
        val splitId = uuidField(obj["splitId"]) ?: fail(Reason.INVALID_ID)
        val participantId = optionalUuid(obj, "participantId")
        val kind = obj["kind"]?.stringValue
        if (kind != SplitLimits.PAYMENT_KIND_MONEY && kind != SplitLimits.PAYMENT_KIND_OFFSET) fail(Reason.INVALID_FIELDS)
        val transactionId = optionalUuid(obj, "transactionId")
        // «money» richiede il movimento di rimborso, «offset» non deve averlo.
        if ((kind == SplitLimits.PAYMENT_KIND_MONEY) != (transactionId != null)) fail(Reason.INVALID_FIELDS)
        val amount = parseSplitAmount(obj["amount"]) ?: fail(Reason.INVALID_AMOUNT)
        if (amount.abs() > SplitLimits.MAX_AMOUNT) fail(Reason.INVALID_AMOUNT)
        return SplitPaymentSnapshot(
            id = id,
            splitId = splitId,
            participantId = participantId,
            kind = kind!!,
            amount = amount,
            transactionId = transactionId,
            date = requiredDate(obj, "date"),
            createdAt = optionalDate(obj, "createdAt") ?: fallback,
        )
    }

    // endregion

    // region Importi e date esatti (mai Double)

    private val numericPattern = Regex("^[+-]?(?:[0-9]+(?:\\.[0-9]+)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$")

    /** Numero JSON o stringa numerica -> BigDecimal dal testo grezzo; altrimenti null. */
    fun parseDecimal(value: ExactJsonValue?): BigDecimal? {
        val raw = when (value) {
            is ExactJsonValue.Num -> value.lexeme
            is ExactJsonValue.Str -> value.value.trimSwift()
            else -> return null
        }
        if (raw.isEmpty()) return null
        return parseNumericText(raw)
    }

    private val minSplitAmount = BigDecimal("0.000001")
    private const val MAX_SPLIT_SIGNIFICANT_DIGITS = 38

    /**
     * Importo di una spesa divisa con le stesse regole di iOS (parità dei backup): rifiuta i valori diversi da zero
     * sotto 0,000001 e quelli con più di 38 cifre significative (oltre la precisione di `Decimal`).
     */
    fun parseSplitAmount(value: ExactJsonValue?): BigDecimal? {
        val dec = parseDecimal(value) ?: return null
        if (dec.signum() == 0) return dec
        if (dec.stripTrailingZeros().precision() > MAX_SPLIT_SIGNIFICANT_DIGITS) return null
        if (dec.abs() < minSplitAmount) return null
        return dec
    }

    /** Esponenti fuori scala (es. `1e999999999999`) -> null, come `Decimal(string:)` che li rifiuta. */
    private fun parseNumericText(raw: String): BigDecimal? {
        if (!numericPattern.matches(raw)) return null
        return try {
            BigDecimal(raw)
        } catch (_: NumberFormatException) {
            null
        } catch (_: ArithmeticException) {
            null
        }
    }

    private val isoPattern = Regex(
        "^(\\d{4})-(\\d{1,2})-(\\d{1,2})T(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d+))?(Z|[+-]\\d{2}(?::?\\d{2})?)$",
    )

    /**
     * ISO 8601 con fuso (frazioni accettate, troncate al millesimo). Stesse tolleranze di `ISO8601DateFormatter` iOS:
     * mese/giorno a una cifra, giorno fino a 31 che scavalca il mese (30/02 -> 02/03), ora 24 = giorno dopo,
     * fuso `+01`, `+0100` o `+01:00`. Fuori dall'intervallo 1970–2100 -> null.
     */
    private fun parseIsoDate(value: ExactJsonValue): Instant? {
        val raw = value.stringValue?.trimSwift()?.takeIf { it.isNotEmpty() } ?: return null
        val g = isoPattern.matchEntire(raw)?.groupValues ?: return null
        val year = g[1].toInt()
        val month = g[2].toInt()
        val day = g[3].toInt()
        val hour = g[4].toInt()
        val minute = g[5].toInt()
        val second = g[6].toInt()
        if (month !in 1..12 || day !in 1..31 || hour !in 0..24 || minute !in 0..59 || second !in 0..59) return null
        val millis = g[7].take(3).padEnd(3, '0').toLong()
        val date = try {
            val offset = if (g[8] == "Z") {
                ZoneOffset.UTC
            } else {
                val digits = g[8].substring(1).replace(":", "")
                val sign = if (g[8][0] == '-') -1 else 1
                val minutes = digits.substring(0, 2).toInt() * 60 + (if (digits.length == 4) digits.substring(2).toInt() else 0)
                ZoneOffset.ofTotalSeconds(sign * minutes * 60)
            }
            LocalDate.of(year, month, 1).plusDays(day - 1L).atStartOfDay()
                .plusHours(hour.toLong()).plusMinutes(minute.toLong()).plusSeconds(second.toLong())
                .toInstant(offset).plusMillis(millis)
        } catch (_: DateTimeException) {
            return null
        }
        if (date < ImportLimits.MIN_DATE || date > ImportLimits.MAX_DATE) return null
        return date
    }

    // endregion

    // region CSV Bucktrail (7 lingue, F4, casi 7 e 8)

    private val csvHeadersByLanguage: List<List<String>> = listOf(
        listOf("Data", "Descrizione", "Importo", "Tipo", "Categoria", "Conto", "Fatto", "Ricorrenza"),
        listOf("Date", "Description", "Amount", "Type", "Category", "Account", "Done", "Recurrence"),
        listOf("Datum", "Beschreibung", "Betrag", "Typ", "Kategorie", "Konto", "Erledigt", "Wiederholung"),
        listOf("Fecha", "Descripción", "Importe", "Tipo", "Categoría", "Cuenta", "Hecho", "Recurrencia"),
        listOf("Date", "Description", "Montant", "Type", "Catégorie", "Compte", "Fait", "Récurrence"),
        listOf("日付", "説明", "金額", "種類", "カテゴリ", "口座", "完了", "繰り返し"),
        listOf("日期", "描述", "金额", "类型", "类别", "账户", "完成", "重复"),
    )

    private val normalizedCsvHeaders: Set<List<String>> =
        csvHeadersByLanguage.map { row -> row.map(ImportTextNormalizer::normalizeKey) }.toSet()

    private fun tokens(vararg values: String): Set<String> = values.map(ImportTextNormalizer::normalizeKey).toSet()

    private val csvExpenseTokens = tokens("uscita", "expense", "ausgabe", "gasto", "dépense", "depense", "支出")
    private val csvIncomeTokens = tokens("entrata", "income", "einnahme", "ingreso", "revenu", "収入", "收入")
    private val csvYesTokens = tokens("sì", "si", "yes", "ja", "sí", "oui", "はい", "是", "true", "1")
    private val csvNoTokens = tokens("no", "nein", "non", "いいえ", "否", "false", "0")

    private val csvFrequencyMap: Map<String, String> = listOf(
        "settimanale" to "settimanale", "weekly" to "settimanale", "wöchentlich" to "settimanale",
        "semanal" to "settimanale", "hebdomadaire" to "settimanale", "毎週" to "settimanale", "每周" to "settimanale",
        "mensile" to "mensile", "monthly" to "mensile", "monatlich" to "mensile",
        "mensual" to "mensile", "mensuel" to "mensile", "毎月" to "mensile", "每月" to "mensile",
        "annuale" to "annuale", "annual" to "annuale", "jährlich" to "annuale",
        "anual" to "annuale", "annuel" to "annuale", "毎年" to "annuale", "每年" to "annuale",
    ).associate { (k, v) -> ImportTextNormalizer.normalizeKey(k) to v }

    /** Nomi tradotti (7 lingue) delle categorie predefinite -> chiave canonica italiana. */
    private val localizedDefaultCategoryMap: Map<String, String> = buildMap {
        val groups = listOf(
            "Cibo" to listOf("Cibo", "Food", "Essen", "Comida", "Alimentation", "食費", "食物"),
            "Trasporti" to listOf("Trasporti", "Transport", "Transporte", "Transports", "交通"),
            "Svago" to listOf("Svago", "Entertainment", "Freizeit", "Ocio", "Loisirs", "娯楽", "娱乐"),
            "Shopping" to listOf("Shopping", "Einkaufen", "Compras", "ショッピング", "购物"),
            "Salute" to listOf("Salute", "Health", "Gesundheit", "Salud", "Santé", "健康"),
            "Casa" to listOf("Casa", "Home", "Zuhause", "Hogar", "Maison", "住居", "家庭"),
            "Abbonamenti" to listOf("Abbonamenti", "Subscriptions", "Abonnements", "Suscripciones", "サブスク", "订阅"),
            "Lavoro" to listOf("Lavoro", "Work", "Arbeit", "Trabajo", "Travail", "仕事", "工作"),
            "Istruzione" to listOf("Istruzione", "Education", "Bildung", "Educación", "Éducation", "教育"),
            "Viaggi" to listOf("Viaggi", "Travel", "Reisen", "Viajes", "Voyages", "旅行"),
            "Regali" to listOf("Regali", "Gifts", "Geschenke", "Regalos", "Cadeaux", "ギフト", "礼物"),
            "Giroconto" to listOf(
                "Giroconto", "Internal Transfer", "Interne Überweisung", "Transferencia interna",
                "Virement interne", "内部振替", "内部转账",
            ),
            "Risparmio" to listOf("Risparmio", "Savings", "Sparkonto", "Ahorro", "Épargne", "貯蓄", "储蓄"),
            "Altro" to listOf("Altro", "Other", "Sonstiges", "Otro", "Autre", "その他", "其他"),
        )
        for ((canonical, aliases) in groups) for (alias in aliases) put(ImportTextNormalizer.normalizeKey(alias), canonical)
    }

    private val csvDatePattern = Regex("^(\\d{1,2})/(\\d{1,2})/(\\d{1,4})$")

    /** Data CSV `dd/MM/yyyy` nel fuso del dispositivo, a mezzanotte; date impossibili (31/02) -> null. */
    private fun parseCsvDate(raw: String, zone: ZoneId): Instant? {
        val match = csvDatePattern.matchEntire(raw) ?: return null
        val (day, month, year) = match.destructured
        return try {
            LocalDate.of(year.toInt(), month.toInt(), day.toInt()).atStartOfDay(zone).toInstant()
        } catch (_: DateTimeException) {
            null
        }
    }

    private fun readCsv(text: String, zone: ZoneId): ImportFile {
        val firstLineEnd = text.indexOfFirst { it == '\r' || it == '\n' }.let { if (it < 0) text.length else it }
        val firstLine = text.substring(0, firstLineEnd)
        val delimiter = listOf(',', ';', '\t').firstOrNull { candidate ->
            val header = parseCsvRows(firstLine, candidate).firstOrNull()
            header != null && header.size >= 8 &&
                header.take(8).map { ImportTextNormalizer.normalizeKey(unescapeCsvFormula(it)) } in normalizedCsvHeaders
        } ?: throw ImportReadError.UnrecognizedFormat

        val dataRows = parseCsvRows(text, delimiter).drop(1).filter { row -> row.any { it.trimSwift().isNotEmpty() } }
        if (dataRows.size > ImportLimits.MAX_TOTAL_ROWS) throw ImportReadError.TooManyRows(dataRows.size, ImportLimits.MAX_TOTAL_ROWS)

        val transactions = mutableListOf<ImportTransactionSnapshot>()
        val invalidRows = mutableListOf<ImportInvalidRow>()
        val accountByNormName = LinkedHashMap<String, ImportAccountSnapshot>()

        for ((offset, rawRow) in dataRows.withIndex()) {
            val rowNumber = offset + 1 // indice 1-based delle righe di dati
            fun invalid(reason: Reason) { invalidRows += ImportInvalidRow(EntityKind.TRANSACTION, rowNumber, reason) }
            if (rawRow.size < 8) { invalid(Reason.INVALID_FIELDS); continue }
            val f = rawRow.take(8).map { unescapeCsvFormula(it).trimSwift() }
            val (dateStr, nameRaw, amountStr, typeStr) = f
            val catStr = f[4]
            val accStr = f[5]
            val doneStr = f[6]
            val recStr = f[7]

            val date = parseCsvDate(dateStr, zone)
            if (date == null || date < ImportLimits.MIN_DATE || date > ImportLimits.MAX_DATE) { invalid(Reason.INVALID_DATE); continue }

            val name = ImportTextNormalizer.truncate(nameRaw, ImportLimits.MAX_NAME_LENGTH)
            if (name.isEmpty()) { invalid(Reason.MISSING_NAME); continue }

            val amount = parseCsvAmount(amountStr)
            if (amount == null || amount < ImportLimits.MIN_POSITIVE_AMOUNT || amount > ImportLimits.MAX_AMOUNT) { invalid(Reason.INVALID_AMOUNT); continue }

            val normType = ImportTextNormalizer.normalizeKey(typeStr)
            val canonicalType = when (normType) {
                in csvExpenseTokens -> "Uscita"
                in csvIncomeTokens -> "Entrata"
                else -> { invalid(Reason.INVALID_TYPE); continue }
            }

            val isDone = when (ImportTextNormalizer.normalizeKey(doneStr)) {
                in csvYesTokens -> true
                in csvNoTokens -> false
                else -> { invalid(Reason.INVALID_FIELDS); continue }
            }

            val recurringFrequency = if (recStr.isEmpty()) {
                ""
            } else {
                val mapped = csvFrequencyMap[ImportTextNormalizer.normalizeKey(recStr)]
                if (mapped == null) { invalid(Reason.INVALID_FREQUENCY); continue }
                mapped
            }

            val trimmedCat = ImportTextNormalizer.truncate(catStr, ImportLimits.MAX_NAME_LENGTH)
            val canonicalCategory = when {
                trimmedCat.isEmpty() -> "Altro"
                else -> localizedDefaultCategoryMap[ImportTextNormalizer.normalizeKey(trimmedCat)] ?: trimmedCat
            }
            val categoryIcon = defaultCategoryIcons[canonicalCategory] ?: "circle.dotted"

            var accountName: String? = null
            var accountId: UUID? = null
            if (accStr.isNotEmpty()) {
                val truncAcc = ImportTextNormalizer.truncate(accStr, ImportLimits.MAX_NAME_LENGTH)
                val normAcc = ImportTextNormalizer.normalizeKey(truncAcc)
                val account = accountByNormName.getOrPut(normAcc) {
                    ImportAccountSnapshot(
                        id = ImportDeterministicUuid.make("csv-account", normAcc),
                        hasExplicitId = false,
                        name = truncAcc,
                        type = "Conto Bancario",
                        initialBalance = BigDecimal.ZERO,
                        colorHex = "000000",
                        isArchived = false,
                        isExcludedFromTotal = false,
                        sortOrder = accountByNormName.size,
                        createdAt = date,
                    )
                }
                accountName = account.name
                accountId = account.id
            }

            val syntheticTxId = ImportDeterministicUuid.make(
                "csv-tx",
                "$rowNumber|$dateStr|$name|${amount.swiftDescription()}|$canonicalType",
            )
            transactions += ImportTransactionSnapshot(
                id = syntheticTxId,
                hasExplicitId = false,
                name = name,
                amount = amount,
                type = canonicalType,
                category = canonicalCategory,
                categoryIcon = categoryIcon,
                date = date,
                isDone = isDone,
                isFixed = false,
                isTransfer = false,
                transferGroupId = "",
                notes = "",
                recurringFrequency = recurringFrequency,
                templateId = "",
                accountId = accountId,
                accountName = accountName,
                createdAt = date,
            )
        }

        return ImportFile(
            format = ImportFormat.CSV,
            formatVersion = null,
            platform = null,
            exportedAt = null,
            userEmail = null,
            currencyCode = null,
            accounts = accountByNormName.values.toList(),
            categories = emptyList(),
            transactions = transactions,
            recurringRules = emptyList(),
            budgets = emptyList(),
            goals = emptyList(),
            invalidRows = invalidRows,
            warnings = listOf(ImportWarning.LegacyFormatIncomplete),
        )
    }

    /** F4: toglie l'apostrofo iniziale aggiunto dall'export davanti a `= + - @ \t \r \n`. */
    fun unescapeCsvFormula(field: String): String {
        if (field.length < 2 || field[0] != '\'') return field
        return if (field[1] in "=+-@\t\r\n") field.substring(1) else field
    }

    /** Importo CSV con `.` o `,` decimale (ed eventuale separatore delle migliaia). */
    fun parseCsvAmount(raw: String): BigDecimal? {
        val stripped = raw.trimSwift().replace(" ", "").replace(" ", "")
        if (stripped.isEmpty()) return null
        val hasComma = stripped.contains(',')
        val hasDot = stripped.contains('.')
        val normalized = when {
            hasComma && hasDot ->
                if (stripped.lastIndexOf(',') > stripped.lastIndexOf('.')) {
                    stripped.replace(".", "").replace(",", ".")
                } else {
                    stripped.replace(",", "")
                }
            hasComma -> if (stripped.split(',').size == 2) stripped.replace(",", ".") else stripped.replace(",", "")
            else -> if (stripped.split('.').size <= 2) stripped else stripped.replace(".", "")
        }
        return parseNumericText(normalized)
    }

    /** CSV RFC 4180: campi tra virgolette, virgolette raddoppiate, a capo dentro i campi. */
    private fun parseCsvRows(text: String, delimiter: Char): List<List<String>> {
        val rows = mutableListOf<List<String>>()
        var currentRow = mutableListOf<String>()
        val field = StringBuilder()
        var inQuotes = false
        var i = 0
        while (i < text.length) {
            val c = text[i]
            val hasNext = i + 1 < text.length
            if (inQuotes) {
                if (c == '"') {
                    if (hasNext && text[i + 1] == '"') { field.append('"'); i += 2 } else { inQuotes = false; i += 1 }
                } else {
                    field.append(c); i += 1
                }
            } else {
                when {
                    c == '"' && field.isEmpty() -> { inQuotes = true; i += 1 }
                    c == delimiter -> { currentRow += field.toString(); field.setLength(0); i += 1 }
                    c == '\r' || c == '\n' -> {
                        currentRow += field.toString()
                        rows += currentRow
                        currentRow = mutableListOf()
                        field.setLength(0)
                        i += if (c == '\r' && hasNext && text[i + 1] == '\n') 2 else 1
                    }
                    else -> { field.append(c); i += 1 }
                }
            }
        }
        if (field.isNotEmpty() || currentRow.isNotEmpty()) {
            currentRow += field.toString()
            rows += currentRow
        }
        return rows
    }

    // endregion
}
