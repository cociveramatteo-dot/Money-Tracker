package com.bucktrail.android.memory

import java.io.File
import java.io.IOException
import java.sql.Connection
import java.sql.DriverManager
import java.sql.SQLException

internal class MemorySqliteTestDatabase(private val directory: File) : MemoryDatabase {
    var failNextWrite = false
    var writeCount = 0

    fun file(scope: String) = File(directory, "memory-v1-$scope.sqlite")

    private fun connect(scope: String, readOnly: Boolean): Connection {
        val path = file(scope).toURI()
        return DriverManager.getConnection("jdbc:sqlite:$path" + if (readOnly) "?mode=ro" else "")
    }

    override fun <T> read(scope: String, action: (MemorySql) -> T): T? {
        if (!file(scope).isFile) return null
        return try {
            connect(scope, readOnly = true).use { connection ->
                val sql = JdbcSql(connection)
                sql.execute("PRAGMA busy_timeout=200")
                if (sql.long("PRAGMA user_version") != SCHEMA_VERSION.toLong()) null else action(sql)
            }
        } catch (error: SQLException) {
            if (error.errorCode == 11 || error.errorCode == 26) throw CorruptMemoryFile(error)
            null
        }
    }

    override fun <T> write(scope: String, action: (MemorySql) -> T): T {
        if (failNextWrite) {
            failNextWrite = false
            throw IOException("Injected interruption")
        }
        try {
            return connect(scope, readOnly = false).use { connection ->
                val sql = JdbcSql(connection)
                val version = sql.long("PRAGMA user_version")
                if (version !in 0..SCHEMA_VERSION.toLong()) throw UnsupportedMemoryVersion()
                sql.execute("PRAGMA foreign_keys=ON")
                sql.rows("PRAGMA journal_mode=WAL")
                connection.autoCommit = false
                try {
                    if (version == 0L) schemaStatements(resource(SCHEMA_NAME).decodeToString()).forEach { sql.execute(it) }
                    val result = action(sql)
                    connection.commit()
                    writeCount++
                    result
                } catch (error: Throwable) {
                    runCatching { connection.rollback() }
                    throw error
                }
            }
        } catch (error: SQLException) {
            if (error.errorCode == 11 || error.errorCode == 26) throw CorruptMemoryFile(error)
            throw IOException(error)
        }
    }

    fun raw(scope: String, action: (MemorySql) -> Unit) =
        connect(scope, readOnly = false).use { action(JdbcSql(it)) }

    override fun delete(scope: String) {
        if (!file(scope).delete() && file(scope).exists()) throw IOException("Test memory deletion failed")
    }

    override fun quarantine(scope: String) = quarantineMemory(file(scope))

    private class JdbcSql(private val connection: Connection) : MemorySql {
        override fun execute(sql: String, vararg args: String?) {
            connection.prepareStatement(sql).use { statement ->
                args.forEachIndexed { index, arg -> statement.setString(index + 1, arg) }
                statement.execute()
            }
        }

        override fun rows(sql: String, vararg args: String): List<List<String?>> =
            connection.prepareStatement(sql).use { statement ->
                args.forEachIndexed { index, arg -> statement.setString(index + 1, arg) }
                statement.executeQuery().use { result ->
                    buildList {
                        while (result.next()) add(List(result.metaData.columnCount) { result.getString(it + 1) })
                    }
                }
            }
    }
}

internal fun resource(name: String): ByteArray =
    checkNotNull(MemorySqliteTestDatabase::class.java.getResourceAsStream("/$name")) { name }.use { it.readBytes() }
