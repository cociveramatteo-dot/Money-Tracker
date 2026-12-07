package com.bucktrail.android.memory

import android.content.Context
import android.database.DatabaseErrorHandler
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteDatabaseCorruptException
import android.database.sqlite.SQLiteException
import android.database.sqlite.SQLiteOpenHelper
import java.io.File
import java.io.IOException
import java.security.MessageDigest

internal const val SCHEMA_NAME = "memory-schema-v1.sql"
internal const val SCHEMA_VERSION = 1

internal fun memoryScope(userId: String?): String {
    val id = userId?.trim()?.takeIf(String::isNotEmpty) ?: return "local"
    return MessageDigest.getInstance("SHA-256").digest("bucktrail-memory|$id".toByteArray())
        .take(8).joinToString("") { "%02x".format(it) }
}

internal fun schemaStatements(schema: String) =
    schema.lineSequence().filterNot { it.trimStart().startsWith("--") }.joinToString("\n")
        .split(';').map(String::trim).filter(String::isNotEmpty)

internal interface MemorySql {
    fun execute(sql: String, vararg args: String?)
    fun rows(sql: String, vararg args: String): List<List<String?>>

    fun long(sql: String, vararg args: String): Long = rows(sql, *args).firstOrNull()?.first()?.toLong() ?: 0
}

internal interface MemoryDatabase {
    fun <T> read(scope: String, action: (MemorySql) -> T): T?
    fun <T> write(scope: String, action: (MemorySql) -> T): T?
    fun delete(scope: String)
    fun quarantine(scope: String)
}

internal class UnsupportedMemoryVersion : IOException()
internal class CorruptMemoryFile(cause: Throwable? = null) : IOException(cause)

/** Owns the private database files. Listener reads never go through SQLiteOpenHelper. */
internal class MemoryStore(private val context: Context) : MemoryDatabase {
    private val errorHandler = DatabaseErrorHandler { /* The foreground writer quarantines the file. */ }

    private fun file(scope: String) = File(context.noBackupFilesDir, "memory-v1-$scope.sqlite")

    fun panelBytes(scope: String): Long {
        val path = file(scope).path
        return listOf("", "-wal", "-shm").sumOf { suffix -> File(path + suffix).length() }
    }

    private fun helper(file: File) = object : SQLiteOpenHelper(
        context, file.absolutePath, null, SCHEMA_VERSION, errorHandler,
    ) {
        override fun onConfigure(db: SQLiteDatabase) {
            db.setForeignKeyConstraintsEnabled(true)
        }

        override fun onCreate(db: SQLiteDatabase) {
            val schema = context.assets.open(SCHEMA_NAME).bufferedReader().use { it.readText() }
            schemaStatements(schema).forEach { db.execSQL(it) }
        }

        override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
            throw UnsupportedMemoryVersion()
        }

        override fun onDowngrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
            throw UnsupportedMemoryVersion()
        }
    }.apply { setWriteAheadLoggingEnabled(true) }

    override fun <T> read(scope: String, action: (MemorySql) -> T): T? = sqlite {
        val file = file(scope)
        if (!file.isFile) return@sqlite null
        openReader(file).use { db ->
            if (db.version != SCHEMA_VERSION) throw UnsupportedMemoryVersion()
            action(AndroidSql(db))
        }
    }

    private fun openReader(file: File): SQLiteDatabase {
        val db = SQLiteDatabase.openDatabase(
            file.path, null, SQLiteDatabase.OPEN_READONLY or SQLiteDatabase.NO_LOCALIZED_COLLATORS, errorHandler,
        )
        try {
            db.rawQuery("PRAGMA busy_timeout = 200", null).use { it.moveToFirst() }
        } catch (error: RuntimeException) {
            db.close()
            throw error
        }
        return db
    }

    override fun <T> write(scope: String, action: (MemorySql) -> T): T = sqlite {
        val file = file(scope)
        if (file.isFile) {
            openReader(file).use { db ->
                if (db.version > SCHEMA_VERSION) throw UnsupportedMemoryVersion()
            }
        }
        val helper = helper(file)
        try {
            val db = helper.writableDatabase
            db.beginTransactionNonExclusive()
            try {
                action(AndroidSql(db)).also { db.setTransactionSuccessful() }
            } finally {
                db.endTransaction()
            }
        } finally {
            helper.close()
        }
    }

    private inline fun <T> sqlite(action: () -> T): T =
        try {
            action()
        } catch (error: SQLiteDatabaseCorruptException) {
            throw CorruptMemoryFile(error)
        } catch (error: SQLiteException) {
            throw IOException(error)
        }

    override fun delete(scope: String) {
        val file = file(scope)
        if (file.exists() && !SQLiteDatabase.deleteDatabase(file)) throw IOException("Memory deletion failed")
        val archived = Regex(Regex.escape(file.name) + """(?:\.\d+)?\.corrupt(?:-wal|-shm|-journal)?""")
        file.parentFile?.listFiles()?.filter { archived.matches(it.name) }?.forEach {
            if (!it.delete()) throw IOException("Archived memory deletion failed")
        }
    }

    override fun quarantine(scope: String) = quarantineMemory(file(scope))

    private class AndroidSql(private val db: SQLiteDatabase) : MemorySql {
        override fun execute(sql: String, vararg args: String?) {
            if (args.isEmpty()) db.execSQL(sql) else db.execSQL(sql, args)
        }

        override fun rows(sql: String, vararg args: String): List<List<String?>> =
            db.rawQuery(sql, args).use { cursor ->
                buildList {
                    while (cursor.moveToNext()) add(List(cursor.columnCount) { cursor.getString(it) })
                }
            }
    }
}

internal fun quarantineMemory(file: File) {
    val stem = generateSequence(0) { it + 1 }.map { index ->
        File(file.parentFile, if (index == 0) "${file.name}.corrupt" else "${file.name}.$index.corrupt")
    }.first { !it.exists() }
    if (!file.renameTo(stem)) throw IOException("Memory quarantine failed")
    for (suffix in listOf("-wal", "-shm", "-journal")) {
        val sidecar = File(file.path + suffix)
        if (sidecar.exists() && !sidecar.renameTo(File(stem.path + suffix))) {
            if (!sidecar.delete()) throw IOException("Memory sidecar quarantine failed")
        }
    }
}
