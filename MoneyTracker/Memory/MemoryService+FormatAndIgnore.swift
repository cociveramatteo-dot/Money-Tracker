import Foundation
import SQLite3

extension MemoryService {
    // MARK: - Format Templates (S6) & Ignore Signatures (S7)

    @discardableResult
    func upsertFormatTemplate(
        sourceKey: String,
        titleKey: String,
        spec: String,
        state: String,
        confirmations: Int,
        corrections: Int,
        lastAppliedAt: Int64?,
        createdAt: Int64
    ) -> Int64? {
        let src = MemoryScope.normalizedKey(sourceKey)
        let title = MemoryScope.normalizedKey(titleKey)
        guard !src.isEmpty, !spec.isEmpty, !isSensitive(src), !isSensitive(spec) else { return nil }
        guard let store = writableStore else { return nil }
        do {
            return try store.inTransaction {
                try store.step(
                    """
                    INSERT INTO format_template(source_key, title_key, spec, state, confirmations, corrections, last_applied_at, created_at)
                    VALUES(?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(source_key, title_key, spec) DO UPDATE SET
                        state = excluded.state,
                        confirmations = excluded.confirmations,
                        corrections = excluded.corrections,
                        last_applied_at = excluded.last_applied_at;
                    """,
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, src)
                        MemoryStore.bindText(stmt, 2, title)
                        MemoryStore.bindText(stmt, 3, spec)
                        MemoryStore.bindText(stmt, 4, state)
                        sqlite3_bind_int(stmt, 5, Int32(confirmations))
                        sqlite3_bind_int(stmt, 6, Int32(corrections))
                        MemoryStore.bindInt64(stmt, 7, lastAppliedAt)
                        sqlite3_bind_int64(stmt, 8, createdAt)
                    }
                )
                let id = try store.query(
                    "SELECT id FROM format_template WHERE source_key = ? AND title_key = ? AND spec = ?;",
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, src)
                        MemoryStore.bindText(stmt, 2, title)
                        MemoryStore.bindText(stmt, 3, spec)
                    },
                    map: { stmt in sqlite3_column_int64(stmt, 0) }
                ).first
                let total = try countTable(store, "format_template")
                if total > limits.maxFormats {
                    try store.step(
                        """
                        DELETE FROM format_template
                        WHERE id IN (
                            SELECT id FROM format_template
                            ORDER BY COALESCE(last_applied_at, created_at) ASC, id ASC
                            LIMIT ?
                        );
                        """,
                        bind: { stmt in sqlite3_bind_int(stmt, 1, Int32(total - limits.maxFormats)) }
                    )
                }
                return id
            }
        } catch {
            return nil
        }
    }

    func loadFormatTemplates(sourceKey: String) -> [MemoryFormatTemplate] {
        guard let store = readableStore else { return [] }
        let src = MemoryScope.normalizedKey(sourceKey)
        do {
            return try store.query(
                """
                SELECT id, source_key, title_key, spec, state, confirmations, corrections, last_applied_at, created_at
                FROM format_template
                WHERE source_key = ?
                ORDER BY confirmations DESC, COALESCE(last_applied_at, created_at) DESC, id ASC;
                """,
                bind: { stmt in MemoryStore.bindText(stmt, 1, src) },
                map: { stmt in
                    MemoryFormatTemplate(
                        id: sqlite3_column_int64(stmt, 0),
                        sourceKey: MemoryStore.columnText(stmt, 1) ?? "",
                        titleKey: MemoryStore.columnText(stmt, 2) ?? "",
                        spec: MemoryStore.columnText(stmt, 3) ?? "",
                        state: MemoryStore.columnText(stmt, 4) ?? "",
                        confirmations: Int(sqlite3_column_int(stmt, 5)),
                        corrections: Int(sqlite3_column_int(stmt, 6)),
                        lastAppliedAt: MemoryStore.columnInt64(stmt, 7),
                        createdAt: sqlite3_column_int64(stmt, 8)
                    )
                }
            )
        } catch {
            return []
        }
    }

    @discardableResult
    func recordIgnoreSignature(sourceKey: String, signature: String, at: Int64) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let sig = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !src.isEmpty, !sig.isEmpty, !isSensitive(src), !isSensitive(sig) else { return false }
        guard let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                try store.step(
                    """
                    INSERT INTO ignore_signature(source_key, signature, hits, created_at)
                    VALUES(?, ?, 0, ?)
                    ON CONFLICT(source_key, signature) DO NOTHING;
                    """,
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, src)
                        MemoryStore.bindText(stmt, 2, sig)
                        sqlite3_bind_int64(stmt, 3, at)
                    }
                )
                let total = try countTable(store, "ignore_signature")
                if total > limits.maxIgnoreSignatures {
                    try store.step(
                        """
                        DELETE FROM ignore_signature
                        WHERE rowid IN (
                            SELECT rowid FROM ignore_signature
                            ORDER BY created_at ASC, hits ASC
                            LIMIT ?
                        );
                        """,
                        bind: { stmt in sqlite3_bind_int(stmt, 1, Int32(total - limits.maxIgnoreSignatures)) }
                    )
                }
                return true
            }
        } catch {
            return false
        }
    }

    func isIgnoredSignature(sourceKey: String, signature: String) -> Bool {
        guard let store = readableStore else { return false }
        let src = MemoryScope.normalizedKey(sourceKey)
        let sig = signature.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !src.isEmpty, !sig.isEmpty else { return false }
        do {
            let rows = try store.query(
                "SELECT 1 FROM ignore_signature WHERE source_key = ? AND signature = ? LIMIT 1;",
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, src)
                    MemoryStore.bindText(stmt, 2, sig)
                },
                map: { _ in 1 }
            )
            return !rows.isEmpty
        } catch {
            return false
        }
    }

    /// Applica una conferma una volta sola. Il journal della cassetta può ripeterla dopo un arresto.
    func learnBankFormat(sourceKey: String, feedback: BankFormatFeedback, eventId: String, at: Int64) -> Bool {
        let source = MemoryScope.normalizedKey(sourceKey)
        let title = MemoryScope.normalizedKey(feedback.titleKey)
        guard !source.isEmpty, !isSensitive(source), !isSensitive(title) else { return true }
        guard let store = writableStore else { return false }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let spec = feedback.spec.flatMap { try? encoder.encode($0) }.flatMap { String(data: $0, encoding: .utf8) }
        let safeSpec = spec.flatMap { isSensitive($0) ? nil : $0 }
        let eventKey = "bankFormatEvent:" + eventId
        do {
            return try store.inTransaction {
                let seen = try store.query("SELECT 1 FROM meta WHERE key = ?;",
                                           bind: { MemoryStore.bindText($0, 1, eventKey) }, map: { _ in true })
                guard seen.isEmpty else { return true }
                if let id = feedback.templateId, feedback.amountApplied {
                    if feedback.correctedAmount {
                        try store.step(
                            """
                            UPDATE format_template
                            SET corrections = MIN(2, corrections + 1), confirmations = 0,
                                state = 'provisional', last_applied_at = ?
                            WHERE id = ? AND source_key = ?;
                            """,
                            bind: {
                                sqlite3_bind_int64($0, 1, at)
                                sqlite3_bind_int64($0, 2, id)
                                MemoryStore.bindText($0, 3, source)
                            }
                        )
                    } else {
                        try store.step(
                            """
                            UPDATE format_template
                            SET confirmations = confirmations + 1, corrections = 0,
                                state = CASE WHEN confirmations >= 1 THEN 'consolidated' ELSE 'provisional' END,
                                last_applied_at = ?
                            WHERE id = ? AND source_key = ? AND corrections < 2;
                            """,
                            bind: {
                                sqlite3_bind_int64($0, 1, at)
                                sqlite3_bind_int64($0, 2, id)
                                MemoryStore.bindText($0, 3, source)
                            }
                        )
                    }
                } else if let safeSpec {
                    try store.step(
                        """
                        INSERT INTO format_template(source_key, title_key, spec, state, confirmations, created_at)
                        VALUES(?, ?, ?, 'provisional', 1, ?)
                        ON CONFLICT(source_key, title_key, spec) DO NOTHING;
                        """,
                        bind: {
                            MemoryStore.bindText($0, 1, source)
                            MemoryStore.bindText($0, 2, title)
                            MemoryStore.bindText($0, 3, safeSpec)
                            sqlite3_bind_int64($0, 4, at)
                        }
                    )
                    try store.step(
                        """
                        DELETE FROM format_template WHERE id IN (
                          SELECT id FROM format_template WHERE source_key = ?
                          ORDER BY state = 'consolidated' DESC, COALESCE(last_applied_at, created_at) DESC, id DESC
                          LIMIT -1 OFFSET 20
                        );
                        """, bind: { MemoryStore.bindText($0, 1, source) }
                    )
                    try store.step(
                        """
                        DELETE FROM format_template WHERE id IN (
                          SELECT id FROM format_template
                          ORDER BY state = 'consolidated' DESC, COALESCE(last_applied_at, created_at) DESC, id DESC
                          LIMIT -1 OFFSET ?
                        );
                        """, bind: { sqlite3_bind_int64($0, 1, Int64(limits.maxFormats)) }
                    )
                }
                try store.step("INSERT INTO meta(key,value) VALUES (?, ?);", bind: {
                    MemoryStore.bindText($0, 1, eventKey)
                    MemoryStore.bindText($0, 2, String(at))
                })
                try store.step("DELETE FROM meta WHERE key GLOB 'bankFormatEvent:*' AND CAST(value AS INTEGER) < ?;",
                               bind: { sqlite3_bind_int64($0, 1, at - 90 * 86_400) })
                return true
            }
        } catch {
            return false
        }
    }

    func touchBankFormat(sourceKey: String, id: Int64, at: Int64) {
        try? writableStore?.step(
            "UPDATE format_template SET last_applied_at = MAX(COALESCE(last_applied_at, 0), ?) WHERE id = ? AND source_key = ?;",
            bind: {
                sqlite3_bind_int64($0, 1, at)
                sqlite3_bind_int64($0, 2, id)
                MemoryStore.bindText($0, 3, MemoryScope.normalizedKey(sourceKey))
            }
        )
    }

    /// Registra gli scarti dal journal della cassetta. Gli Intent possono restare in sola lettura.
    func recordBankIgnoreHits(_ hits: [BankIgnoreHit], scope expectedScope: String) -> Bool {
        guard scope == expectedScope, let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                for hit in hits where hit.scope == expectedScope {
                    let event = "bankIgnoreEvent:" + hit.id
                    let seen = try store.query("SELECT 1 FROM meta WHERE key = ?;",
                                               bind: { MemoryStore.bindText($0, 1, event) }, map: { _ in true })
                    if !seen.isEmpty { continue }
                    try store.step("UPDATE ignore_signature SET hits = hits + 1 WHERE source_key = ? AND signature = ?;",
                                   bind: {
                                       MemoryStore.bindText($0, 1, MemoryScope.normalizedKey(hit.source))
                                       MemoryStore.bindText($0, 2, hit.signature)
                                   })
                    try store.step("INSERT INTO meta(key,value) VALUES (?, ?);", bind: {
                        MemoryStore.bindText($0, 1, event)
                        MemoryStore.bindText($0, 2, String(hit.at))
                    })
                }
                if let latest = hits.map(\.at).max() {
                    try store.step("DELETE FROM meta WHERE key GLOB 'bankIgnoreEvent:*' AND CAST(value AS INTEGER) < ?;",
                                   bind: { sqlite3_bind_int64($0, 1, latest - 90 * 86_400) })
                }
                return true
            }
        } catch {
            return false
        }
    }

    func ignoreHits(sourceKey: String, signature: String) -> Int? {
        guard let store = readableStore else { return nil }
        return (try? store.query("SELECT hits FROM ignore_signature WHERE source_key = ? AND signature = ?;",
                                 bind: {
                                     MemoryStore.bindText($0, 1, MemoryScope.normalizedKey(sourceKey))
                                     MemoryStore.bindText($0, 2, signature)
                                 }, map: { Int(sqlite3_column_int64($0, 0)) }))?.first
    }

    @discardableResult
    func removeIgnoreSignature(sourceKey: String, signature: String) -> Bool {
        guard let store = writableStore else { return false }
        do {
            try store.step("DELETE FROM ignore_signature WHERE source_key = ? AND signature = ?;", bind: {
                MemoryStore.bindText($0, 1, MemoryScope.normalizedKey(sourceKey))
                MemoryStore.bindText($0, 2, signature)
            })
            return true
        } catch {
            return false
        }
    }

}
