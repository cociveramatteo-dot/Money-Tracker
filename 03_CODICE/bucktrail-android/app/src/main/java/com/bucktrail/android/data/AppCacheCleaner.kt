package com.bucktrail.android.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.nio.file.Files
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToLong

/** Esito della pulizia cache (S-93b): byte realmente liberati e residuo ancora presente. */
data class CacheCleanupResult(
    val freedBytes: Long,
    val remainingBytes: Long,
)

/**
 * Formattazione locale dei byte in base 1000 (parità con `ByteCountFormatStyle(.file)` iOS).
 * Pura JVM: usabile sia in UI che negli unit test senza dipendenza Android.
 */
object CacheSizeFormatter {
    fun format(bytes: Long, locale: Locale = Locale.getDefault()): String {
        val clamped = max(0L, bytes)
        val frenchUnits = locale.language.equals("fr", ignoreCase = true)
        return when {
            clamped < 1_000L -> {
                val unit = if (frenchUnits) "o" else "B"
                "$clamped $unit"
            }
            clamped < 1_000_000L -> {
                val kb = (clamped.toDouble() / 1_000.0).roundToLong().coerceAtLeast(1L)
                val unit = if (frenchUnits) "ko" else "KB"
                val fmt = NumberFormat.getIntegerInstance(locale)
                "${fmt.format(kb)} $unit"
            }
            clamped < 1_000_000_000L -> {
                val mb = clamped.toDouble() / 1_000_000.0
                val unit = if (frenchUnits) "Mo" else "MB"
                val fmt = NumberFormat.getNumberInstance(locale).apply {
                    minimumFractionDigits = 0
                    maximumFractionDigits = 1
                }
                "${fmt.format(mb)} $unit"
            }
            else -> {
                val gb = clamped.toDouble() / 1_000_000_000.0
                val unit = if (frenchUnits) "Go" else "GB"
                val fmt = NumberFormat.getNumberInstance(locale).apply {
                    minimumFractionDigits = 0
                    maximumFractionDigits = 2
                }
                "${fmt.format(gb)} $unit"
            }
        }
    }
}

/**
 * Calcolo e pulizia sicura dei dati temporanei/rigenerabili su Android (S-93b).
 *
 * Pulisce SOLO le cartelle cache dell'app (`cacheDir`, `externalCacheDir`), compresi file di
 * esportazione PDF/CSV/JSON residui (`cacheDir/exports/`), anteprime/immagini temporanee e
 * residui di rete/diagnostica.
 *
 * NON tocca MAI database Room (`databases/`), DataStore/SharedPreferences (`files/datastore/`,
 * `shared_prefs/`), `filesDir` (`audit-log.jsonl`), `noBackupFilesDir` (`bank-inbox-v1.json`,
 * `memory-v1-*.sqlite`, `import/` backup undo, `e2e/` backup), AndroidKeyStore né `codeCacheDir`.
 */
class AppCacheCleaner(
    directories: List<File>,
) {
    private val cacheDirectories: List<File> = deduplicate(directories)

    fun calculateSizeBlocking(): Long {
        var total = 0L
        for (root in cacheDirectories) {
            total += directorySize(root)
        }
        return max(0L, total)
    }

    suspend fun calculateSize(): Long = withContext(Dispatchers.IO) {
        calculateSizeBlocking()
    }

    fun cleanBlocking(): CacheCleanupResult {
        val before = calculateSizeBlocking()
        for (root in cacheDirectories) {
            cleanDirectory(root, isRoot = true)
        }
        val after = calculateSizeBlocking()
        return CacheCleanupResult(
            freedBytes = max(0L, before - after),
            remainingBytes = after,
        )
    }

    suspend fun clean(): CacheCleanupResult = withContext(Dispatchers.IO) {
        cleanBlocking()
    }

    private fun directorySize(dir: File): Long {
        if (!dir.exists() || !dir.isDirectory || isSymlink(dir)) return 0L
        val children = dir.listFiles() ?: return 0L
        var sum = 0L
        for (child in children) {
            if (shouldSkip(child)) continue
            if (isSymlink(child)) continue
            sum += if (child.isDirectory) {
                directorySize(child)
            } else if (child.isFile) {
                max(0L, child.length())
            } else {
                0L
            }
        }
        return sum
    }

    /** Restituisce true se `dir` (non root) è completamente vuota e può essere rimossa. */
    private fun cleanDirectory(dir: File, isRoot: Boolean): Boolean {
        if (!dir.exists() || !dir.isDirectory || isSymlink(dir)) return false
        val children = dir.listFiles() ?: return false
        var hasKeptChildren = false
        for (child in children) {
            if (shouldSkip(child) || isSymlink(child)) {
                hasKeptChildren = true
                continue
            }
            if (child.isDirectory) {
                val cleared = cleanDirectory(child, isRoot = false)
                if (cleared) {
                    if (!child.delete()) hasKeptChildren = true
                } else {
                    hasKeptChildren = true
                }
            } else {
                if (!child.delete()) hasKeptChildren = true
            }
        }
        return !isRoot && !hasKeptChildren
    }

    private fun shouldSkip(file: File): Boolean {
        val name = file.name
        if (name in PROTECTED_NAMES) return true
        if (PROTECTED_PREFIXES.any { name.startsWith(it) }) return true
        return false
    }

    private fun isSymlink(file: File): Boolean = runCatching {
        Files.isSymbolicLink(file.toPath())
    }.getOrDefault(false)

    companion object {
        private val PROTECTED_NAMES = setOf(
            "bank-inbox-v1.json",
            "bank-inbox-v1.json.corrupt",
            "audit-log.jsonl",
            "bucktrail.db",
            "bucktrail.db-wal",
            "bucktrail.db-shm",
        )

        private val PROTECTED_PREFIXES = listOf(
            "memory-v1-",
        )

        fun forContext(context: Context): AppCacheCleaner {
            val app = context.applicationContext
            val dirs = buildList {
                app.cacheDir?.let(::add)
                app.externalCacheDir?.let(::add)
            }
            return AppCacheCleaner(dirs)
        }

        private fun deduplicate(dirs: List<File>): List<File> {
            val seen = LinkedHashSet<String>()
            val out = mutableListOf<File>()
            for (dir in dirs) {
                val canonical = runCatching { dir.canonicalFile }.getOrElse { dir.absoluteFile }
                if (seen.add(canonical.path)) {
                    out.add(canonical)
                }
            }
            return out
        }
    }
}
