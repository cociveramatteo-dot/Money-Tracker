import Foundation
import SQLite3

extension MemoryService {
    // MARK: - Low-level SQL Helpers (Private)

    func rankCandidates(_ rows: [EdgeCandidateRow], now: Int64) -> [RankedCandidate] {
        rows.map { row in
            let confidence: MemoryConfidence = {
                switch row.state {
                case .verified:
                    return .verified
                case .assumed:
                    return .assumed
                case .observed:
                    let age = now - row.lastAt
                    if row.confirmations >= limits.consolidatedMinConfirmations,
                       row.contradictions == 0,
                       age <= limits.consolidatedWindowSeconds {
                        return .consolidated
                    }
                    return .observed
                case .suspended, .revoked, .void:
                    return .observed
                }
            }()
            return RankedCandidate(
                targetKey: row.targetKey,
                targetLabel: row.targetLabel,
                confidence: confidence,
                confirmations: row.confirmations,
                lastAt: row.lastAt
            )
        }.sorted { a, b in
            if a.confidence.rank != b.confidence.rank { return a.confidence.rank > b.confidence.rank }
            if a.lastAt != b.lastAt { return a.lastAt > b.lastAt }
            if a.confirmations != b.confirmations { return a.confirmations > b.confirmations }
            return a.targetKey < b.targetKey
        }
    }

    func queryEdgeCandidates(
        _ store: MemoryStore,
        fromId: Int64,
        rel: MemoryRelation,
        context: String
    ) throws -> [EdgeCandidateRow] {
        try store.query(
            """
            SELECT tn.key, tn.label, e.state, e.confirmations, e.contradictions, e.last_at
            FROM edge e
            JOIN node tn ON tn.id = e.to_id
            WHERE e.from_id = ? AND e.rel = ? AND e.context = ? AND e.state != 'void';
            """,
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, fromId)
                MemoryStore.bindText(stmt, 2, rel.rawValue)
                MemoryStore.bindText(stmt, 3, context)
            },
            map: { stmt in
                EdgeCandidateRow(
                    targetKey: MemoryStore.columnText(stmt, 0) ?? "",
                    targetLabel: MemoryStore.columnText(stmt, 1),
                    state: MemoryEdgeState(rawValue: MemoryStore.columnText(stmt, 2) ?? "") ?? .observed,
                    confirmations: Int(sqlite3_column_int(stmt, 3)),
                    contradictions: Int(sqlite3_column_int(stmt, 4)),
                    lastAt: sqlite3_column_int64(stmt, 5)
                )
            }
        )
    }

    func findNodeId(_ store: MemoryStore, kind: MemoryNodeKind, key: String, scope: String) throws -> Int64? {
        try store.query(
            "SELECT id FROM node WHERE kind = ? AND key = ? AND scope = ? LIMIT 1;",
            bind: { stmt in
                MemoryStore.bindText(stmt, 1, kind.rawValue)
                MemoryStore.bindText(stmt, 2, key)
                MemoryStore.bindText(stmt, 3, scope)
            },
            map: { stmt in sqlite3_column_int64(stmt, 0) }
        ).first
    }

    func upsertNode(
        _ store: MemoryStore,
        kind: MemoryNodeKind,
        key: String,
        scope: String,
        label: String?,
        at: Int64
    ) throws -> Int64 {
        if let existing = try findNodeId(store, kind: kind, key: key, scope: scope) {
            if let label, !label.isEmpty {
                try store.step("UPDATE node SET label = ? WHERE id = ?;") { stmt in
                    MemoryStore.bindText(stmt, 1, label)
                    sqlite3_bind_int64(stmt, 2, existing)
                }
            }
            return existing
        }
        try store.step(
            "INSERT INTO node(kind, key, scope, label, created_at) VALUES(?, ?, ?, ?, ?);",
            bind: { stmt in
                MemoryStore.bindText(stmt, 1, kind.rawValue)
                MemoryStore.bindText(stmt, 2, key)
                MemoryStore.bindText(stmt, 3, scope)
                MemoryStore.bindText(stmt, 4, label)
                sqlite3_bind_int64(stmt, 5, at)
            }
        )
        return store.lastInsertRowID()
    }

    func findEdge(
        _ store: MemoryStore,
        fromId: Int64,
        rel: MemoryRelation,
        context: String,
        toId: Int64
    ) throws -> EdgeRecord? {
        try store.query(
            """
            SELECT id, state, confirmations, corrections, contradictions, first_at, last_at, payload
            FROM edge
            WHERE from_id = ? AND rel = ? AND context = ? AND to_id = ?
            LIMIT 1;
            """,
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, fromId)
                MemoryStore.bindText(stmt, 2, rel.rawValue)
                MemoryStore.bindText(stmt, 3, context)
                sqlite3_bind_int64(stmt, 4, toId)
            },
            map: { stmt in
                EdgeRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    state: MemoryEdgeState(rawValue: MemoryStore.columnText(stmt, 1) ?? "") ?? .observed,
                    confirmations: Int(sqlite3_column_int(stmt, 2)),
                    corrections: Int(sqlite3_column_int(stmt, 3)),
                    contradictions: Int(sqlite3_column_int(stmt, 4)),
                    firstAt: sqlite3_column_int64(stmt, 5),
                    lastAt: sqlite3_column_int64(stmt, 6),
                    payloadJson: MemoryStore.columnText(stmt, 7)
                )
            }
        ).first
    }

    func insertEdge(
        _ store: MemoryStore,
        fromId: Int64,
        toId: Int64,
        rel: MemoryRelation,
        context: String,
        state: MemoryEdgeState,
        confirmations: Int,
        corrections: Int,
        contradictions: Int,
        firstAt: Int64,
        lastAt: Int64,
        origin: String,
        payload: MemoryEdgePayload?
    ) throws -> Int64 {
        try store.step(
            """
            INSERT INTO edge(from_id, to_id, rel, context, state, confirmations, corrections, contradictions, first_at, last_at, origin, revision, payload)
            VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?);
            """,
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, fromId)
                sqlite3_bind_int64(stmt, 2, toId)
                MemoryStore.bindText(stmt, 3, rel.rawValue)
                MemoryStore.bindText(stmt, 4, context)
                MemoryStore.bindText(stmt, 5, state.rawValue)
                sqlite3_bind_int(stmt, 6, Int32(confirmations))
                sqlite3_bind_int(stmt, 7, Int32(corrections))
                sqlite3_bind_int(stmt, 8, Int32(contradictions))
                sqlite3_bind_int64(stmt, 9, firstAt)
                sqlite3_bind_int64(stmt, 10, lastAt)
                MemoryStore.bindText(stmt, 11, origin)
                MemoryStore.bindText(stmt, 12, payload?.encode())
            }
        )
        return store.lastInsertRowID()
    }

    func demoteVerifiedSiblings(
        _ store: MemoryStore,
        fromId: Int64,
        rel: MemoryRelation,
        context: String,
        exceptEdgeId: Int64?
    ) throws {
        if let exceptEdgeId {
            try store.step(
                """
                UPDATE edge
                SET state = ?, revision = revision + 1
                WHERE from_id = ? AND rel = ? AND context = ? AND state = ? AND id != ?;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryEdgeState.observed.rawValue)
                    sqlite3_bind_int64(stmt, 2, fromId)
                    MemoryStore.bindText(stmt, 3, rel.rawValue)
                    MemoryStore.bindText(stmt, 4, context)
                    MemoryStore.bindText(stmt, 5, MemoryEdgeState.verified.rawValue)
                    sqlite3_bind_int64(stmt, 6, exceptEdgeId)
                }
            )
        } else {
            try store.step(
                """
                UPDATE edge
                SET state = ?, revision = revision + 1
                WHERE from_id = ? AND rel = ? AND context = ? AND state = ?;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryEdgeState.observed.rawValue)
                    sqlite3_bind_int64(stmt, 2, fromId)
                    MemoryStore.bindText(stmt, 3, rel.rawValue)
                    MemoryStore.bindText(stmt, 4, context)
                    MemoryStore.bindText(stmt, 5, MemoryEdgeState.verified.rawValue)
                }
            )
        }
    }

    func evidenceExists(_ store: MemoryStore, edgeId: Int64, eventId: String) throws -> Bool {
        let rows = try store.query(
            "SELECT 1 FROM evidence WHERE edge_id = ? AND event_id = ? LIMIT 1;",
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, edgeId)
                MemoryStore.bindText(stmt, 2, eventId)
            },
            map: { _ in 1 }
        )
        if !rows.isEmpty { return true }
        return try store.edgePayload(edgeId: edgeId).compactedEvents?.contains(eventId) == true
    }

    func insertEvidence(
        _ store: MemoryStore,
        edgeId: Int64,
        eventId: String,
        kind: MemoryEvidenceKind,
        at: Int64
    ) throws {
        try store.step(
            "INSERT OR IGNORE INTO evidence(edge_id, event_id, kind, at, void) VALUES(?, ?, ?, ?, 0);",
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, edgeId)
                MemoryStore.bindText(stmt, 2, eventId)
                MemoryStore.bindText(stmt, 3, kind.rawValue)
                sqlite3_bind_int64(stmt, 4, at)
            }
        )
    }

    func countTable(_ store: MemoryStore, _ table: String) throws -> Int {
        try store.query("SELECT COUNT(*) FROM \(table);") { stmt in
            Int(sqlite3_column_int(stmt, 0))
        }.first ?? 0
    }

    func parseIdentifierKey(_ idKey: String) -> (MemoryIdentifierKind, String)? {
        guard let colon = idKey.firstIndex(of: ":") else { return nil }
        let kindStr = String(idKey[..<colon])
        let suffix = String(idKey[idKey.index(after: colon)...])
        guard let kind = MemoryIdentifierKind(rawValue: kindStr) else { return nil }
        return (kind, suffix)
    }

    func mergePayload(existing: String?, incoming: MemoryEdgePayload?) -> MemoryEdgePayload? {
        guard let incoming else {
            let current = MemoryEdgePayload.decode(existing)
            return current == MemoryEdgePayload() ? nil : current
        }
        var merged = MemoryEdgePayload.decode(existing)
        if let v = incoming.linkId { merged.linkId = v }
        if let v = incoming.label { merged.label = v }
        if let v = incoming.enabled { merged.enabled = v }
        if let v = incoming.wasVerified { merged.wasVerified = v }
        if let v = incoming.identifierKind { merged.identifierKind = v }
        if let v = incoming.identifierSuffix { merged.identifierSuffix = v }
        if let v = incoming.sourceId { merged.sourceId = v }
        return merged == MemoryEdgePayload() ? nil : merged
    }

    func isSensitive(_ value: String?) -> Bool {
        guard let value, !value.isEmpty else { return false }
        return BankAccountDirectory.containsSensitiveIdentifier(value)
    }

    func isOrderAfter(_ lhs: (Int64, Int64), _ rhs: (Int64, Int64)?) -> Bool {
        guard let rhs else { return true }
        if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
        return lhs.1 >= rhs.1
    }
}
