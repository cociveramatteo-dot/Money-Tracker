import Foundation
import SQLite3

private nonisolated let memorySQLiteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private nonisolated final class MemoryBundleMarker {}

nonisolated enum MemoryStoreError: Error, Equatable, Sendable {
    case unavailable
    case readOnlyViolation
    case busy
    case corrupt
    case sensitiveDataRejected
    case sqliteError(Int32)
}

/// Wrapper SQLite di sistema (`sqlite3`, zero dipendenze esterne) per lo store locale S-83n (§29.1).
/// - Un file per account: `memory-v1-<scope>.sqlite`
/// - Protezione `.completeUntilFirstUserAuthentication` + `isExcludedFromBackup = true`
/// - WAL attivo in scrittura; sola lettura logica (`SQLITE_OPEN_READONLY` + `PRAGMA query_only = ON` + `busy_timeout = 200 ms`) per gli intent
/// - Recupero automatico su file corrotto (`.corrupt`), disattivazione sicura su `user_version` futura.
nonisolated final class MemoryStore {
    static let currentSchemaVersion = 1

    let fileURL: URL
    let scope: String
    let accessMode: MemoryAccessMode
    let limits: MemoryLimits

    private var db: OpaquePointer?
    private(set) var status: MemoryStoreStatus = .readOnlyUnavailable
    private var pendingCorruptionNotice = false
    private var transactionDepth = 0

    var isOpen: Bool { db != nil }
    var isWritable: Bool { db != nil && accessMode == .readWrite && (status == .ready || status == .corruptRecovered) }

    init(
        directoryURL: URL,
        scope: String,
        accessMode: MemoryAccessMode,
        limits: MemoryLimits = MemoryLimits()
    ) {
        self.scope = scope
        self.accessMode = accessMode
        self.limits = limits
        self.fileURL = directoryURL.appendingPathComponent(MemoryScope.fileName(for: scope))
        openDatabase()
    }

    deinit {
        close()
    }

    func close() {
        if let handle = db {
            sqlite3_close_v2(handle)
            db = nil
        }
        transactionDepth = 0
    }

    func consumeCorruptionNotice() -> Bool {
        guard pendingCorruptionNotice else { return false }
        pendingCorruptionNotice = false
        return true
    }

    static func defaultDirectoryURL() -> URL {
        let base: URL
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: MemoryScopeDefaults.appGroupSuite) {
            base = groupURL
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
        }
        return base.appendingPathComponent("BankInbox", isDirectory: true)
    }

    /// Carica lo script SQL condiviso `memory-schema-v1.sql` dal bundle (stesso file copiato da Android).
    static func loadSchemaV1SQL() -> String {
        let bundles = [Bundle.main, Bundle(for: MemoryBundleMarker.self)]
        for bundle in bundles {
            if let url = bundle.url(forResource: "memory-schema-v1", withExtension: "sql"),
               let sql = try? String(contentsOf: url, encoding: .utf8),
               !sql.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return sql
            }
        }
        return fallbackSchemaV1SQL
    }

    static func splitSQLStatements(_ sql: String) -> [String] {
        sql.split(separator: ";").compactMap { chunk in
            let lines = chunk
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("--") }
            let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return joined.isEmpty ? nil : joined
        }
    }

    // MARK: - Open, Versioning, Recovery

    private func openDatabase() {
        switch accessMode {
        case .readOnly:
            openReadOnly()
        case .readWrite:
            openReadWrite(allowCorruptRecovery: true)
        }
    }

    private func openReadOnly() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            status = .readOnlyUnavailable
            return
        }
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(fileURL.path, &handle, flags, nil)
        guard rc == SQLITE_OK, let handle else {
            if let handle { sqlite3_close_v2(handle) }
            status = .readOnlyUnavailable
            return
        }
        db = handle
        sqlite3_busy_timeout(handle, limits.readOnlyBusyTimeoutMs)
        do {
            try execute("PRAGMA query_only = ON;")
            try execute("PRAGMA foreign_keys = ON;")
            let version = try readUserVersion()
            if version > Self.currentSchemaVersion {
                close()
                status = .disabledFutureVersion(version)
                return
            }
            if version != Self.currentSchemaVersion {
                close()
                status = .readOnlyUnavailable
                return
            }
            status = .ready
        } catch {
            close()
            status = .readOnlyUnavailable
        }
    }

    private func openReadWrite(allowCorruptRecovery: Bool) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE
            | SQLITE_OPEN_CREATE
            | SQLITE_OPEN_FULLMUTEX
            | SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION
        let rc = sqlite3_open_v2(fileURL.path, &handle, flags, nil)
        guard rc == SQLITE_OK, let handle else {
            if let handle { sqlite3_close_v2(handle) }
            // Solo un file che non è un database va in quarantena: errori di accesso (telefono bloccato,
            // disco pieno) lasciano il file com'è e la memoria non disponibile fino al prossimo avvio.
            if allowCorruptRecovery, rc == SQLITE_CORRUPT || rc == SQLITE_NOTADB {
                recoverFromCorruption()
            } else {
                status = .readOnlyUnavailable
            }
            return
        }
        db = handle
        sqlite3_busy_timeout(handle, 2_000)

        do {
            // Verifica integrita rapida prima di toccare i dati (M13)
            let checkRows = try query("PRAGMA quick_check(1);") { stmt in
                Self.columnText(stmt, 0) ?? ""
            }
            guard checkRows.first?.lowercased() == "ok" else {
                throw MemoryStoreError.corrupt
            }

            let version = try readUserVersion()
            if version > Self.currentSchemaVersion {
                // M14: schema piu nuovo di quello noto -> apri disattivata senza scrivere ne crashare
                close()
                status = .disabledFutureVersion(version)
                return
            }

            try execute("PRAGMA journal_mode = WAL;")
            try execute("PRAGMA synchronous = NORMAL;")
            try execute("PRAGMA foreign_keys = ON;")

            if status != .corruptRecovered {
                status = .ready
            }

            if version == 0 {
                try applySchemaV1()
            }
            excludeFromBackup()
            ensureCoreMeta()
            try? normalizeEvidenceLimit() // se fallisce la memoria resta usabile: si riprova alla prossima apertura
            repairIfDirty()
        } catch {
            close()
            if allowCorruptRecovery, isCorruptionError(error) {
                recoverFromCorruption()
            } else {
                status = .readOnlyUnavailable
            }
        }
    }

    private func isCorruptionError(_ error: Error) -> Bool {
        if let storeErr = error as? MemoryStoreError {
            switch storeErr {
            case .corrupt:
                return true
            case .sqliteError(let code):
                return code == SQLITE_CORRUPT || code == SQLITE_NOTADB || code == SQLITE_FORMAT
            default:
                return false
            }
        }
        return false
    }

    private func recoverFromCorruption() {
        close()
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            // Quarantene numerate come su Android (`.corrupt`, `.1.corrupt`, …): una seconda corruzione non
            // sovrascrive la prima. WAL e SHM seguono il file, così i dati non ancora consolidati restano.
            let name = fileURL.lastPathComponent
            let dir = fileURL.deletingLastPathComponent()
            var index = 0
            var corruptURL = dir.appendingPathComponent("\(name).corrupt")
            while fm.fileExists(atPath: corruptURL.path) {
                index += 1
                corruptURL = dir.appendingPathComponent("\(name).\(index).corrupt")
            }
            guard (try? fm.moveItem(at: fileURL, to: corruptURL)) != nil else {
                status = .readOnlyUnavailable
                return
            }
            for suffix in ["-wal", "-shm"] {
                let sidecar = URL(fileURLWithPath: fileURL.path + suffix)
                if fm.fileExists(atPath: sidecar.path),
                   (try? fm.moveItem(at: sidecar, to: URL(fileURLWithPath: corruptURL.path + suffix))) == nil {
                    try? fm.removeItem(at: sidecar)
                }
            }
        } else {
            removeSidecarFiles(for: fileURL)
        }
        status = .corruptRecovered
        pendingCorruptionNotice = true
        openReadWrite(allowCorruptRecovery: false)
    }

    /// Cancella le copie in quarantena (`<file>.corrupt`, `<file>.N.corrupt` e i loro WAL/SHM): contengono
    /// dati appresi e devono sparire con «Dimentica tutto», come su Android.
    private func removeQuarantinedCopies() {
        let fm = FileManager.default
        let dir = fileURL.deletingLastPathComponent()
        let name = NSRegularExpression.escapedPattern(for: fileURL.lastPathComponent)
        guard let pattern = try? NSRegularExpression(pattern: "^\(name)(\\.[0-9]+)?\\.corrupt(-wal|-shm)?$"),
              let files = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        for file in files where pattern.firstMatch(in: file, range: NSRange(file.startIndex..., in: file)) != nil {
            try? fm.removeItem(at: dir.appendingPathComponent(file))
        }
    }

    private func removeSidecarFiles(for url: URL) {
        let fm = FileManager.default
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let shm = URL(fileURLWithPath: url.path + "-shm")
        try? fm.removeItem(at: wal)
        try? fm.removeItem(at: shm)
    }

    private func excludeFromBackup() {
        let paths = [fileURL.path, fileURL.path + "-wal", fileURL.path + "-shm"]
        for path in paths where FileManager.default.fileExists(atPath: path) {
            var url = URL(fileURLWithPath: path)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
    }

    private func readUserVersion() throws -> Int {
        let rows = try query("PRAGMA user_version;") { stmt in
            Int(sqlite3_column_int(stmt, 0))
        }
        return rows.first ?? 0
    }

    private func applySchemaV1() throws {
        let statements = Self.splitSQLStatements(Self.loadSchemaV1SQL())
        try inTransaction {
            for statement in statements {
                try execute(statement)
            }
        }
    }

    /// Hook condiviso per migrazioni future (`memory-migration-v1-to-v2.sql`, §29.3).
    func applyMigration(from expectedVersion: Int, to targetVersion: Int, sql: String) throws {
        guard isWritable else { throw MemoryStoreError.readOnlyViolation }
        let current = try readUserVersion()
        guard current == expectedVersion, targetVersion > expectedVersion else { return }
        let statements = Self.splitSQLStatements(sql)
        try inTransaction {
            for statement in statements {
                try execute(statement)
            }
            try execute("PRAGMA user_version = \(targetVersion);")
        }
    }

    private func ensureCoreMeta() {
        guard isWritable else { return }
        let now = String(Int64(Date().timeIntervalSince1970))
        try? setMeta("scope", value: scope)
        if getMeta("created_at") == nil {
            try? setMeta("created_at", value: now)
        }
        try? setMeta("schema_version", value: String(Self.currentSchemaVersion))
    }

    /// Older v1 files only limited active rows. Apply the same cap to void rows on the first write open.
    private func normalizeEvidenceLimit() throws {
        guard getMeta("evidence_payload_v1") == nil else { return }
        try inTransaction {
            let overfull = try query(
                "SELECT edge_id FROM evidence GROUP BY edge_id HAVING COUNT(*) > ?;",
                bind: { sqlite3_bind_int64($0, 1, Int64(limits.maxEvidencesPerEdge)) },
                map: { sqlite3_column_int64($0, 0) }
            )
            for edgeId in overfull {
                try compactEvidencesIfNeeded(edgeId: edgeId)
            }
            try setMeta("evidence_payload_v1", value: "1")
        }
    }

    func edgePayload(edgeId: Int64) throws -> MemoryEdgePayload {
        try query(
            "SELECT payload FROM edge WHERE id = ?;",
            bind: { sqlite3_bind_int64($0, 1, edgeId) },
            map: { MemoryEdgePayload.decode(MemoryStore.columnText($0, 0)) }
        ).first ?? MemoryEdgePayload()
    }

    func compactEvidencesIfNeeded(edgeId: Int64) throws {
        let count = try query(
            "SELECT COUNT(*) FROM evidence WHERE edge_id = ?;",
            bind: { stmt in sqlite3_bind_int64(stmt, 1, edgeId) },
            map: { stmt in Int(sqlite3_column_int(stmt, 0)) }
        ).first ?? 0
        let excess = count - limits.maxEvidencesPerEdge
        guard excess > 0 else { return }

        let oldest = try query(
            "SELECT id, event_id, kind, at, void FROM evidence WHERE edge_id = ? ORDER BY at, id LIMIT ?;",
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, edgeId)
                sqlite3_bind_int(stmt, 2, Int32(excess))
            },
            map: { stmt in
                (id: sqlite3_column_int64(stmt, 0), event: MemoryStore.columnText(stmt, 1) ?? "",
                 kind: MemoryStore.columnText(stmt, 2) ?? "", at: sqlite3_column_int64(stmt, 3),
                 isVoid: sqlite3_column_int(stmt, 4) != 0)
            }
        )
        var payload = try edgePayload(edgeId: edgeId)
        var events = payload.compactedEvents ?? []
        var baseline = payload.evidenceBaseline ?? [:]
        for row in oldest {
            events.append(row.event)
            if !row.isVoid {
                var total = baseline[row.kind] ?? MemoryEvidenceTotal(count: 0, at: row.at, id: row.id)
                total.count += 1
                if total.position < (row.at, row.id) {
                    total.at = row.at
                    total.id = row.id
                }
                baseline[row.kind] = total
            }
            try step("DELETE FROM evidence WHERE id = ?;") { sqlite3_bind_int64($0, 1, row.id) }
        }
        if events.count > limits.maxCompactedEventsPerEdge {
            events.removeFirst(events.count - limits.maxCompactedEventsPerEdge)
        }
        payload.compactedEvents = events
        payload.evidenceBaseline = baseline
        try step("UPDATE edge SET payload = ? WHERE id = ?;") { stmt in
            MemoryStore.bindText(stmt, 1, payload.encode())
            sqlite3_bind_int64(stmt, 2, edgeId)
        }
    }

    /// Riparazione automatica all'apertura se `meta.dirty = 1` (§29.3).
    func repairIfDirty() {
        guard isWritable, getMeta("dirty") == "1" else { return }
        do {
            try inTransaction {
                let edgeRows = try query("SELECT id, payload FROM edge;") { stmt in
                    (sqlite3_column_int64(stmt, 0), Self.columnText(stmt, 1))
                }
                for (edgeId, payloadJson) in edgeRows {
                    try recomputeEdgeCounters(edgeId: edgeId, payloadJson: payloadJson)
                }
                try setMeta("dirty", value: "0")
            }
        } catch {
            // Non bloccare l'avvio se la riparazione fallisce
        }
    }

    func recomputeEdgeCounters(edgeId: Int64, payloadJson: String?) throws {
        let payload = MemoryEdgePayload.decode(payloadJson)
        var confirmations = payload.compactedCount(.confirm)
        var corrections = payload.compactedCount(.correct)
        var contradictions = payload.compactedCount(.contradict)

        let counts = try query(
            "SELECT kind, COUNT(*) FROM evidence WHERE edge_id = ? AND void = 0 GROUP BY kind;",
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, edgeId)
            },
            map: { stmt in
                (Self.columnText(stmt, 0) ?? "", Int(sqlite3_column_int(stmt, 1)))
            }
        )
        for (kind, count) in counts {
            switch kind {
            case MemoryEvidenceKind.confirm.rawValue:
                confirmations += count
            case MemoryEvidenceKind.correct.rawValue:
                corrections += count
            case MemoryEvidenceKind.contradict.rawValue:
                contradictions += count
            default:
                break
            }
        }
        try step(
            "UPDATE edge SET confirmations = ?, corrections = ?, contradictions = ? WHERE id = ?;",
            bind: { stmt in
                sqlite3_bind_int(stmt, 1, Int32(confirmations))
                sqlite3_bind_int(stmt, 2, Int32(corrections))
                sqlite3_bind_int(stmt, 3, Int32(contradictions))
                sqlite3_bind_int64(stmt, 4, edgeId)
            }
        )
    }

    /// Chiude, cancella il file di memoria (e WAL/SHM) e lo ricrea vuoto («Dimentica tutto», §29.6).
    func resetAndRecreateEmpty(markLegacySkipped: Bool = true) {
        guard accessMode == .readWrite else { return }
        close()
        let fm = FileManager.default
        try? fm.removeItem(at: fileURL)
        removeSidecarFiles(for: fileURL)
        removeQuarantinedCopies()
        status = .readOnlyUnavailable
        openReadWrite(allowCorruptRecovery: false)
        if markLegacySkipped && isWritable {
            try? setMeta("legacy_import_v1", value: "forgotten")
        }
    }

    // MARK: - Meta Helpers

    func getMeta(_ key: String) -> String? {
        guard db != nil else { return nil }
        return (try? query("SELECT value FROM meta WHERE key = ?;", bind: { stmt in
            Self.bindText(stmt, 1, key)
        }, map: { stmt in
            Self.columnText(stmt, 0)
        }).first) ?? nil
    }

    func setMeta(_ key: String, value: String) throws {
        guard isWritable else { throw MemoryStoreError.readOnlyViolation }
        try step(
            "INSERT INTO meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
            bind: { stmt in
                Self.bindText(stmt, 1, key)
                Self.bindText(stmt, 2, value)
            }
        )
    }

    // MARK: - SQLite Execution Primitives

    /// Scritture di primo livello non riuscite (occupato, errore SQLite, sola lettura): serve a chi deve sapere
    /// se un apprendimento è stato davvero salvato (§29.4.2).
    private(set) var failedTransactions = 0

    func recordUnavailableWrite() {
        failedTransactions += 1
    }

    func inTransaction<T>(_ body: () throws -> T) throws -> T {
        guard isWritable else {
            recordUnavailableWrite()
            throw MemoryStoreError.readOnlyViolation
        }
        if transactionDepth > 0 {
            let savepoint = "sp_\(transactionDepth)"
            transactionDepth += 1
            try execute("SAVEPOINT \(savepoint);")
            do {
                let result = try body()
                try execute("RELEASE SAVEPOINT \(savepoint);")
                transactionDepth -= 1
                return result
            } catch {
                try? execute("ROLLBACK TO SAVEPOINT \(savepoint);")
                try? execute("RELEASE SAVEPOINT \(savepoint);")
                transactionDepth -= 1
                throw error
            }
        }
        do {
            try execute("BEGIN IMMEDIATE;")
        } catch {
            failedTransactions += 1
            throw error
        }
        transactionDepth = 1
        do {
            let result = try body()
            try execute("COMMIT;")
            transactionDepth = 0
            return result
        } catch {
            try? execute("ROLLBACK;")
            transactionDepth = 0
            failedTransactions += 1
            throw error
        }
    }

    func execute(_ sql: String) throws {
        guard let handle = db else { throw MemoryStoreError.unavailable }
        let rc = sqlite3_exec(handle, sql, nil, nil, nil)
        guard rc == SQLITE_OK else {
            throw mapError(rc)
        }
    }

    func step(_ sql: String, bind: (OpaquePointer) -> Void = { _ in }) throws {
        guard let handle = db else { throw MemoryStoreError.unavailable }
        var stmt: OpaquePointer?
        let prep = sqlite3_prepare_v2(handle, sql, -1, &stmt, nil)
        guard prep == SQLITE_OK, let stmt else {
            throw mapError(prep)
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw mapError(rc)
        }
    }

    func query<T>(_ sql: String, bind: (OpaquePointer) -> Void = { _ in }, map: (OpaquePointer) -> T) throws -> [T] {
        guard let handle = db else { throw MemoryStoreError.unavailable }
        var stmt: OpaquePointer?
        let prep = sqlite3_prepare_v2(handle, sql, -1, &stmt, nil)
        guard prep == SQLITE_OK, let stmt else {
            throw mapError(prep)
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)
        var rows: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                rows.append(map(stmt))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw mapError(rc)
            }
        }
        return rows
    }

    func lastInsertRowID() -> Int64 {
        guard let handle = db else { return 0 }
        return sqlite3_last_insert_rowid(handle)
    }

    func changes() -> Int32 {
        guard let handle = db else { return 0 }
        return sqlite3_changes(handle)
    }

    private func mapError(_ code: Int32) -> MemoryStoreError {
        switch code {
        case SQLITE_BUSY, SQLITE_LOCKED:
            return .busy
        case SQLITE_CORRUPT, SQLITE_NOTADB, SQLITE_FORMAT:
            return .corrupt
        case SQLITE_READONLY:
            return .readOnlyViolation
        default:
            return .sqliteError(code)
        }
    }

    // MARK: - Binding & Column Helpers

    static func bindText(_ stmt: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, memorySQLiteTransient)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    static func bindInt64(_ stmt: OpaquePointer, _ index: Int32, _ value: Int64?) {
        if let value {
            sqlite3_bind_int64(stmt, index, value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    static func columnText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    static func columnInt64(_ stmt: OpaquePointer, _ index: Int32) -> Int64? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(stmt, index)
    }

    // Fallback identico a memory-schema-v1.sql nel caso il bundle test non includa le risorse.
    private static let fallbackSchemaV1SQL = """
    CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS node (id INTEGER PRIMARY KEY, kind TEXT NOT NULL, key TEXT NOT NULL, scope TEXT NOT NULL DEFAULT '', label TEXT, created_at INTEGER NOT NULL, UNIQUE(kind, key, scope));
    CREATE TABLE IF NOT EXISTS edge (id INTEGER PRIMARY KEY, from_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE, to_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE, rel TEXT NOT NULL, context TEXT NOT NULL DEFAULT '', state TEXT NOT NULL, confirmations INTEGER NOT NULL DEFAULT 0, corrections INTEGER NOT NULL DEFAULT 0, contradictions INTEGER NOT NULL DEFAULT 0, first_at INTEGER NOT NULL, last_at INTEGER NOT NULL, origin TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1, payload TEXT, UNIQUE(from_id, rel, context, to_id));
    CREATE INDEX IF NOT EXISTS edge_from ON edge(from_id, rel, state);
    CREATE INDEX IF NOT EXISTS edge_to ON edge(to_id, rel, state);
    CREATE INDEX IF NOT EXISTS edge_state_last ON edge(state, last_at);
    CREATE TABLE IF NOT EXISTS evidence (id INTEGER PRIMARY KEY, edge_id INTEGER NOT NULL REFERENCES edge(id) ON DELETE CASCADE, event_id TEXT NOT NULL, kind TEXT NOT NULL, at INTEGER NOT NULL, void INTEGER NOT NULL DEFAULT 0, UNIQUE(edge_id, event_id));
    CREATE INDEX IF NOT EXISTS evidence_event ON evidence(event_id);
    CREATE INDEX IF NOT EXISTS evidence_edge ON evidence(edge_id, void, at);
    CREATE TABLE IF NOT EXISTS format_template (id INTEGER PRIMARY KEY, source_key TEXT NOT NULL, title_key TEXT NOT NULL, spec TEXT NOT NULL, state TEXT NOT NULL, confirmations INTEGER NOT NULL DEFAULT 0, corrections INTEGER NOT NULL DEFAULT 0, last_applied_at INTEGER, created_at INTEGER NOT NULL, UNIQUE(source_key, title_key, spec));
    CREATE TABLE IF NOT EXISTS ignore_signature (source_key TEXT NOT NULL, signature TEXT NOT NULL, hits INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, PRIMARY KEY(source_key, signature));
    CREATE TABLE IF NOT EXISTS history_index (counterparty_key TEXT NOT NULL, direction TEXT NOT NULL, category_id TEXT NOT NULL DEFAULT '', account_id TEXT NOT NULL DEFAULT '', count INTEGER NOT NULL, last_at INTEGER NOT NULL, amount_mode_cents INTEGER, PRIMARY KEY(counterparty_key, direction, category_id, account_id));
    CREATE INDEX IF NOT EXISTS history_counterparty ON history_index(counterparty_key, direction);
    PRAGMA user_version = 1;
    """
}
